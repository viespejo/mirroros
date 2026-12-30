#!/usr/bin/bash
# shellcheck disable=SC2034 # The delivery paths are consumed by the system/memory apply that sources this file.
# Memory-policy helpers local to the system/memory step and sourced by its apply. They resolve the ADR 0057 values from
# the installed RAM and check the reclaim settings that the running kernel uses.

readonly MEM_ZRAM=/usr/lib/systemd/zram-generator.conf.d/60-mirroros.conf
readonly MEM_SYSCTL=/usr/lib/sysctl.d/60-mirroros-memory.conf
readonly MEM_HUGE_PAGES=/usr/lib/tmpfiles.d/60-mirroros-huge-pages.conf
readonly MEM_APP_CAP=/usr/lib/systemd/user/app-graphical.slice.d/60-mirroros-memory-cap.conf
readonly MEM_GPU_LIMIT=/usr/lib/modprobe.d/60-mirroros-gpu-memory.conf
readonly MEM_CRASH_WATCH=/usr/share/mirroros/hardware/crash-watch
readonly MEM_CRASH_UNIT=/etc/systemd/user/mirroros-crash-watch.service
# Drop-ins delivered as they are, relative to systemd/ here and to /usr/lib/systemd on the system.
readonly MEM_UNITS=(
  system/user.slice.d/60-mirroros-memory.conf
  system/user-.slice.d/60-mirroros-memory.conf
  system/user@.service.d/60-mirroros-memory.conf
  user/session.slice.d/60-mirroros-memory.conf
  user/gnome-keyring-daemon.service.d/60-mirroros-slice.conf
  user/gcr-ssh-agent.service.d/60-mirroros-slice.conf
  user/gpg-agent.service.d/60-mirroros-slice.conf
  user/xdg-desktop-portal-gtk.service.d/60-mirroros-slice.conf
  user/wayland-wm@.service.d/60-mirroros-oom-score.conf
  user/app-.scope.d/60-mirroros-slice.conf
  user/app-Hyprland-foot-.scope.d/60-mirroros-oom-policy.conf
  user/tmux-spawn-.scope.d/60-mirroros-oom-policy.conf
  user/app.slice.d/60-mirroros-oomd.conf
)
readonly MEM_HIBERNATION_SWAP=/usr/share/mirroros/hardware/hibernation-swap
readonly MEM_HIBERNATION_UNIT=/usr/lib/systemd/system/mirroros-hibernation-swap.service
readonly MEM_HIBERNATION_LOGIND=/usr/lib/systemd/system/systemd-logind.service.d/60-mirroros-hibernation-swap.conf
readonly MEM_HIBERNATION_REQUIRES=(
  /usr/lib/systemd/system/systemd-hibernate.service.d/60-mirroros-hibernation-swap.conf
  /usr/lib/systemd/system/systemd-hybrid-sleep.service.d/60-mirroros-hibernation-swap.conf
  /usr/lib/systemd/system/systemd-suspend-then-hibernate.service.d/60-mirroros-hibernation-swap.conf
)
readonly MEM_FSTAB=/etc/fstab
readonly MEM_FSTAB_COPY=/etc/fstab.mirroros-backup
readonly MEM_SYSCTL_TOOL=/usr/lib/systemd/systemd-sysctl
readonly MEM_SYSCTL_KEYS=(swappiness page-cluster watermark_scale_factor watermark_boost_factor)

# The installed RAM in KiB. In target context it comes from the live medium's /proc, because the mounted system has none;
# MIRROROS_DISCOVERY_ROOT redirects that read in tests, as it does for discovery.
mem_total_kib() {
  local file
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then
    file="${MIRROROS_DISCOVERY_ROOT:-}/proc/meminfo"
  else
    file="$(cfg_path /proc/meminfo)"
  fi
  [[ -r "$file" ]] || return 1
  awk '$1 == "MemTotal:" && $2 ~ /^[1-9][0-9]*$/ && $3 == "kB" { print $2; found = 1; exit } END { exit !found }' "$file"
}

mem_zram_config() {
  local algorithm=lzo-rle
  if (( $1 <= 17825792 )); then algorithm=zstd; fi
  printf '%s\n' '# managed by MirrorOS configure' \
    '# MirrorOS zram swap policy (docs/adr/0057-memory-policy-by-installed-ram.md).' \
    '# Administrators override it with a drop-in under /etc/systemd/zram-generator.conf.d/.' \
    '[zram0]' 'zram-size = min(ram, 16384)' "compression-algorithm = $algorithm" 'swap-priority = 100' \
    'options = discard=pages'
}

mem_sysctl_config() {
  local swappiness=60 watermark=10
  if (( $1 <= 17825792 )); then
    swappiness=100 watermark=125
  elif (( $1 <= 35651584 )); then
    watermark=50
  elif (( $1 <= 71303168 )); then
    watermark=25
  fi
  printf '%s\n' '# managed by MirrorOS configure' \
    '# MirrorOS memory reclaim policy (docs/adr/0057-memory-policy-by-installed-ram.md).' \
    '# Administrators override it with a file under /etc/sysctl.d/.' \
    "vm.swappiness = $swappiness" 'vm.page-cluster = 0' "vm.watermark_scale_factor = $watermark" \
    'vm.watermark_boost_factor = 0'
}

# Only machines with at least this much RAM have an application cap.
mem_app_cap_applies() { (( $1 >= 58720256 )); }

mem_app_cap_config() {
  printf '%s\n' '# managed by MirrorOS configure' \
    '# MirrorOS application memory cap (docs/adr/0057-memory-policy-by-installed-ram.md).' \
    '# Administrators override it with a drop-in under /etc/systemd/user/app-graphical.slice.d/.' \
    '[Slice]' "MemoryMax=$(( $1 / 1024 - 11264 ))M" 'MemorySwapMax=8192M'
}

# True when every display device is integrated graphics that takes its memory from the installed RAM: an AMD APU, which
# amdgpu gives a northbridge voltage sensor labelled vddnb, or Intel graphics at 0000:00:02.0 on the xe driver. Any other
# device, or one whose driver is not loaded, keeps the kernel default. Target context reads the live medium's /sys.
mem_gpu_integrated() {
  local devices device label found=1
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then
    devices="${MIRROROS_DISCOVERY_ROOT:-}/sys/bus/pci/devices"
  else
    devices="$(cfg_path /sys/bus/pci/devices)"
  fi
  for device in "$devices"/*; do
    [[ -r "$device/class" && "$(< "$device/class")" == 0x03* ]] || continue
    [[ -r "$device/vendor" ]] || return 1
    case "$(< "$device/vendor")" in
      0x1002)
        label="$(cat -- "$device"/hwmon/hwmon*/in1_label 2> /dev/null)" || return 1
        [[ "$label" == vddnb ]] || return 1
        ;;
      0x8086)
        [[ "${device##*/}" == 0000:00:02.0 && "$(readlink -- "$device/driver")" == */xe ]] || return 1
        ;;
      *) return 1 ;;
    esac
    found=0
  done
  return "$found"
}

# The GPU memory limit in whole GiB: MemTotal minus 8 GiB, rounded down so that a small MemTotal change keeps the file.
mem_gpu_limit_gib() { printf '%s\n' "$(( ($1 - 8388608) / 1048576 ))"; }

# The kernel default is half of MemTotal. It is computed, because /sys shows the raised limit after the first boot with it.
mem_gpu_limit_applies() { (( $(mem_gpu_limit_gib "$1") * 1048576 > $1 / 2 )) && mem_gpu_integrated; }

# ttm counts pages of 4 KiB, the only page size on x86_64.
mem_gpu_limit_config() {
  printf '%s\n' '# managed by MirrorOS configure' \
    '# MirrorOS GPU memory limit (docs/adr/0057-memory-policy-by-installed-ram.md). It is a limit, not a reservation.' \
    '# Administrators override it with the same file name under /etc/modprobe.d/, then rebuild the boot image.' \
    "options ttm pages_limit=$(( $(mem_gpu_limit_gib "$1") * 262144 ))"
}

# True when the kernel holds the configured values, where an administrator's file in /etc takes precedence.
mem_sysctl_effective() {
  local configured key want
  configured="$(cfg_exec "$(cfg_path "$MEM_SYSCTL_TOOL")" --cat-config --no-pager)" || return 1
  for key in "${MEM_SYSCTL_KEYS[@]}"; do
    want="$(awk -F= -v key="vm.$key" '
      /^[[:space:]]*([#;]|$)/ { next }
      {
        name = $1; value = $2
        gsub(/^[[:space:]]*-?|[[:space:]]+$/, "", name); gsub(/\//, ".", name)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
        if (name == key) last = value
      }
      END { print last }
    ' <<< "$configured")"
    [[ -n "$want" ]] && cfg_kernel_value_is "/proc/sys/vm/$key" "$want" || return 1
  done
}

# Applies the reclaim settings at once. Target context does nothing: /proc there belongs to the live system.
mem_sysctl_apply() {
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then return 0; fi
  if ! mem_sysctl_effective; then
    cfg_run "$(cfg_path "$MEM_SYSCTL_TOOL")" "${MEM_SYSCTL_KEYS[@]/#/--prefix=vm.}"
    cfg_changed
  fi
  cfg_require mem_sysctl_effective
}

# The state of the MirrorOS swapfile in fstab:
#   none       no swap line for it, or no such file
#   installer  the exact line that the installer wrote
#   noauto     the exact line that configure leaves
#   edited     any other line, more than one, or an fstab that is not a regular file
mem_swapfile_state() {
  local fstab path lines
  fstab="$(cfg_path "$MEM_FSTAB")"
  [[ -f "$fstab" ]] || { printf 'none\n'; return 0; }
  lines="$(awk '($1 == "/swapfile" || $1 == "/swap/swapfile") && $3 == "swap"' "$fstab")"
  path="$(awk '{ print $1; exit }' <<< "$lines")"
  if [[ -z "$path" || ! -f "$(cfg_path "$path")" ]]; then
    printf 'none\n'
  elif [[ -L "$fstab" ]]; then
    printf 'edited\n'
  elif [[ "$lines" == "$path none swap defaults,pri=0 0 0" ]]; then
    printf 'installer\n'
  elif [[ "$lines" == "$path none swap defaults,noauto,pri=0 0 0" ]]; then
    printf 'noauto\n'
  else
    printf 'edited\n'
  fi
}

mem_swapfile_state_is() { [[ "$(mem_swapfile_state)" == "$1" ]]; }

# Adds noauto to the installer's line, with a copy of the previous file. The rename makes the change atomic.
mem_fstab_noauto() {
  local fstab new
  fstab="$(cfg_path "$MEM_FSTAB")"
  new="$fstab.mirroros-new"
  cfg_run_host cp -a -- "$fstab" "$(cfg_path "$MEM_FSTAB_COPY")"
  cfg_run_host cp -a -- "$fstab" "$new"
  awk '
    $0 == "/swapfile none swap defaults,pri=0 0 0" || $0 == "/swap/swapfile none swap defaults,pri=0 0 0" {
      sub(/defaults,/, "defaults,noauto,")
    }
    { print }
  ' "$fstab" > "$new"
  cfg_run_host sync -- "$new"
  cfg_run_host mv -T -- "$new" "$fstab"
  cfg_changed
}

# Keeps the swapfile for hibernation only. fstab changes last, so an earlier failure leaves the swapfile on at boot.
# The running system does not change: its swapfile stays on, and logind reads its drop-in at the next boot.
mem_hibernation_swap_apply() {
  local state path
  state="$(mem_swapfile_state)"
  if [[ "$state" == none ]]; then
    for path in "${MEM_HIBERNATION_REQUIRES[@]}" "$MEM_HIBERNATION_LOGIND" "$MEM_HIBERNATION_UNIT" "$MEM_HIBERNATION_SWAP"; do
      cfg_tracked_file_remove "$path"
    done
    return 0
  fi
  cfg_tracked_file "$STEP_DIR/hibernation/hibernation-swap" "$MEM_HIBERNATION_SWAP" 0755
  cfg_tracked_file "$STEP_DIR/hibernation/mirroros-hibernation-swap.service" "$MEM_HIBERNATION_UNIT" 0644
  for path in "${MEM_HIBERNATION_REQUIRES[@]}"; do
    cfg_tracked_file "$STEP_DIR/hibernation/60-mirroros-hibernation-swap.conf" "$path" 0644
  done
  cfg_tracked_file "$STEP_DIR/hibernation/60-mirroros-logind.conf" "$MEM_HIBERNATION_LOGIND" 0644
  for path in "$MEM_HIBERNATION_SWAP" "$MEM_HIBERNATION_UNIT" "${MEM_HIBERNATION_REQUIRES[@]}" "$MEM_HIBERNATION_LOGIND"; do
    cfg_require cfg_tracked_file_present "$path"
  done
  case "$state" in
    installer)
      mem_fstab_noauto
      cfg_require mem_swapfile_state_is noauto
      ;;
    edited)
      cfg_log "Notice: the swapfile line in $MEM_FSTAB was edited and stays unchanged. Add noauto to its options to use the swapfile only for hibernation."
      ;;
  esac
}
