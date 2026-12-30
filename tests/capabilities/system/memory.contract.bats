#!/usr/bin/env bats
# system/memory through the configure entry point, in both contexts, with systemd-sysctl and systemctl doubles.
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(system/memory)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  install -m 0755 "$CFG_SOURCE_ROOT/tests/capabilities/system/doubles/systemctl" "$CFG_TEST_DIR/bin/systemctl"
  memory_paths "$MIRROROS_CONFIGURE_ROOT"
  mkdir -p "$ROOT/proc/sys/vm" "$ROOT/usr/lib/systemd"
  memory_kernel 180 125
  memory_total 15562848
  # Like the real tool: a file in /etc hides the one of the same name, files sort by name and the last value wins.
  cat > "$ROOT/usr/lib/systemd/systemd-sysctl" <<'SYSCTL'
#!/usr/bin/bash
set -Eeuo pipefail
root="$(cd -- "$(dirname -- "$0")/../../.." && pwd -P)"
config() {
  local name
  for name in $(cd "$root" && find usr/lib/sysctl.d etc/sysctl.d -name '*.conf' -printf '%f\n' 2>/dev/null | sort -u); do
    if [[ -e "$root/etc/sysctl.d/$name" ]]; then cat "$root/etc/sysctl.d/$name"; else cat "$root/usr/lib/sysctl.d/$name"; fi
  done
}
if [[ "$1" == --cat-config ]]; then config; exit 0; fi
printf 'systemd-sysctl %s\n' "$*" >> "$CFG_TEST_CALLS"
[[ "${MEMORY_TEST_SYSCTL_INERT:-0}" != 1 ]] || exit 0
while IFS=' =' read -r key value; do
  [[ " $* " != *" --prefix=$key "* ]] || printf '%s\n' "$value" > "$root/proc/sys/vm/${key#vm.}"
done < <(config | grep '^vm\.')
SYSCTL
  chmod 0755 "$ROOT/usr/lib/systemd/systemd-sysctl"
}
teardown() { cfg_test_teardown; }

memory_paths() {
  ROOT="$1"
  ZRAM="$ROOT/usr/lib/systemd/zram-generator.conf.d/60-mirroros.conf"
  SYSCTL="$ROOT/usr/lib/sysctl.d/60-mirroros-memory.conf"
  HUGE="$ROOT/usr/lib/tmpfiles.d/60-mirroros-huge-pages.conf"
  UNITS="$ROOT/usr/lib/systemd"
  CAP="$UNITS/user/app-graphical.slice.d/60-mirroros-memory-cap.conf"
  GPU="$ROOT/usr/lib/modprobe.d/60-mirroros-gpu-memory.conf"
  RECORDS="$ROOT/var/lib/mirroros/configure/delivered"
}

memory_total() { printf 'MemTotal:       %s kB\nMemFree:        1024 kB\n' "$1" > "$ROOT/proc/meminfo"; }

# <swappiness> <watermark scale>
memory_kernel() {
  printf '%s\n' "$1" > "$ROOT/proc/sys/vm/swappiness"
  printf '%s\n' "$2" > "$ROOT/proc/sys/vm/watermark_scale_factor"
  printf '0\n' > "$ROOT/proc/sys/vm/page-cluster"
  printf '0\n' > "$ROOT/proc/sys/vm/watermark_boost_factor"
}

# <root> <PCI address> <vendor> <driver> [in1_label]: one display device.
memory_gpu() {
  local device="$1/sys/bus/pci/devices/$2"
  mkdir -p "$device"
  printf '0x038000\n' > "$device/class"
  printf '%s\n' "$3" > "$device/vendor"
  ln -s "../../../../bus/pci/drivers/$4" "$device/driver"
  if [[ -n "${5:-}" ]]; then
    mkdir -p "$device/hwmon/hwmon5"
    printf '%s\n' "$5" > "$device/hwmon/hwmon5/in1_label"
  fi
}

# <evidence name>: a run that must succeed.
memory_run() {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/$1"
  [ "$status" -eq 0 ]
}

# The exact files that the installer delivered before configure owned them, without delivery records.
memory_installer_files() {
  mkdir -p "${ZRAM%/*}" "${SYSCTL%/*}"
  printf '%s\n' '# MirrorOS zram swap policy (docs/adr/0007-zram-and-hibernation-policy.md).' \
    '# Administrators override it with a drop-in under /etc/systemd/zram-generator.conf.d/.' \
    '[zram0]' 'zram-size = ram' 'compression-algorithm = zstd' 'swap-priority = 100' > "$ZRAM"
  printf '%s\n' '# MirrorOS memory reclaim policy (docs/adr/0007-zram-and-hibernation-policy.md).' \
    '# These are global settings, an initial baseline and not a claim of optimality.' \
    '# Administrators override them with a file under /etc/sysctl.d/.' \
    'vm.swappiness = 180' 'vm.page-cluster = 0' 'vm.watermark_scale_factor = 125' \
    'vm.watermark_boost_factor = 0' > "$SYSCTL"
}

@test "every RAM limit and one KiB above it select the ADR 0057 values" {
  local total algorithm swappiness watermark
  while read -r total algorithm swappiness watermark; do
    memory_total "$total"
    memory_run "tier-$total"
    grep -qxF 'zram-size = min(ram, 16384)' "$ZRAM"
    grep -qxF "compression-algorithm = $algorithm" "$ZRAM"
    grep -qxF 'swap-priority = 100' "$ZRAM"
    grep -qxF 'options = discard=pages' "$ZRAM"
    grep -qxF "vm.swappiness = $swappiness" "$SYSCTL"
    grep -qxF "vm.watermark_scale_factor = $watermark" "$SYSCTL"
    [ "$(< "$ROOT/proc/sys/vm/swappiness")" = "$swappiness" ]
    [ "$(< "$ROOT/proc/sys/vm/watermark_scale_factor")" = "$watermark" ]
  done <<'TIERS'
17825792 zstd 100 125
17825793 lzo-rle 60 50
35651584 lzo-rle 60 50
35651585 lzo-rle 60 25
71303168 lzo-rle 60 25
71303169 lzo-rle 60 10
TIERS
}

@test "the huge page values are delivered for the next boot only" {
  memory_run first
  cmp "$CFG_SOURCE_ROOT/capabilities/system/memory/60-mirroros-huge-pages.conf" "$HUGE"
  [ "$(grep -vc '^#' "$HUGE")" -eq 3 ]
  [ "$(grep -c '^w! /sys/kernel/mm/transparent_hugepage/' "$HUGE")" -eq 3 ]
  [ ! -e "$ROOT/sys/kernel/mm" ]
}

@test "the installer's unmodified files are adopted" {
  memory_installer_files
  [ "$(sha256sum < "$ZRAM")" = 'b6aa35ad3b4ee26a9296a50a45f215fd7e008fff05ad2fdbde67ba2a7f55f9cd  -' ]
  [ "$(sha256sum < "$SYSCTL")" = 'efa0ad6cc81d44518d21a8c9eca61635ca7dbacc55463d01ae74cded970ac678  -' ]
  memory_run adoption
  grep -qxF 'zram-size = min(ram, 16384)' "$ZRAM"
  grep -qxF 'vm.swappiness = 100' "$SYSCTL"
  [ -f "$RECORDS/usr/lib/systemd/zram-generator.conf.d/60-mirroros.conf.sha256" ]
  [ -f "$RECORDS/usr/lib/sysctl.d/60-mirroros-memory.conf.sha256" ]
}

@test "a locally edited file is kept and reported as a conflict" {
  local file
  for file in ZRAM SYSCTL; do
    memory_installer_files
    rm -rf -- "$RECORDS"
    printf '# local change\n' >> "${!file}"
    cp "${!file}" "$CFG_TEST_DIR/edited"
    run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/conflict-$file"
    [ "$status" -eq 4 ]
    grep -q "Conflict: ${!file#"$ROOT"} differs" "$CFG_TEST_DIR/conflict-$file/configure.log"
    cmp "$CFG_TEST_DIR/edited" "${!file}"
  done
}

@test "a missing or malformed MemTotal fails before any change" {
  local content
  for content in '' 'MemFree: 1024 kB' 'MemTotal: 0 kB' 'MemTotal: unknown kB'; do
    printf '%s\n' "$content" > "$ROOT/proc/meminfo"
    rm -rf -- "$CFG_TEST_DIR/no-total"
    run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/no-total"
    [ "$status" -eq 4 ]
    grep -q 'MemTotal could not be read' "$CFG_TEST_DIR/no-total/configure.log"
    [ ! -e "$ZRAM" ]
    [ ! -e "$SYSCTL" ]
    [ ! -e "$HUGE" ]
    cfg_test_no_install
  done
}

@test "an unchanged rerun changes nothing, and different RAM selects new values" {
  memory_run first
  [[ "$output" == *'system/memory: changed'* ]]
  : > "$CFG_TEST_CALLS"
  memory_run second
  [[ "$output" == *'system/memory: unchanged'* ]]
  run grep -q '^systemd-sysctl ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  memory_total 65096200
  memory_run upgraded
  [[ "$output" == *'system/memory: changed'* ]]
  grep -qxF 'compression-algorithm = lzo-rle' "$ZRAM"
  [ "$(< "$ROOT/proc/sys/vm/watermark_scale_factor")" = 25 ]
}

@test "an administrator's sysctl file keeps precedence" {
  mkdir -p "$ROOT/etc/sysctl.d"
  printf 'vm.swappiness = 30\n' > "$ROOT/etc/sysctl.d/90-local.conf"
  memory_run first
  [ "$(< "$ROOT/proc/sys/vm/swappiness")" = 30 ]
  grep -qxF 'vm.swappiness = 100' "$SYSCTL"
  memory_run second
  [[ "$output" == *'system/memory: unchanged'* ]]
}

@test "reclaim values that do not take effect fail the step" {
  MEMORY_TEST_SYSCTL_INERT=1 run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/inert"
  [ "$status" -eq 4 ]
}

@test "target context uses the live medium's RAM and leaves its kernel unchanged" {
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/proc"
  printf 'MemTotal:       65096200 kB\n' > "$MIRROROS_DISCOVERY_ROOT/proc/meminfo"
  cfg_test_target_context
  memory_paths "$CFG_TEST_TARGET_ROOT"
  memory_installer_files
  run "$CFG_TEST_ENTRY" --target-root "$ROOT" --user alice --output "$CFG_TEST_DIR/target"
  [ "$status" -eq 0 ]
  grep -qxF 'compression-algorithm = lzo-rle' "$ZRAM"
  grep -qxF 'vm.watermark_scale_factor = 25' "$SYSCTL"
  [ -f "$HUGE" ]
  [ "$(< "$ROOT/proc/sys/vm/swappiness")" = 180 ]
  run grep -q '^systemd-sysctl ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  [ -f "$CAP" ]
  [ -f "$UNITS/user/app.slice.d/60-mirroros-oomd.conf" ]
  [ -e "$ROOT/etc/systemd/system/.systemd-oomd.service-enabled" ]
}

@test "the systemd drop-ins protect the session and leave only applications to systemd-oomd" {
  local source="$CFG_SOURCE_ROOT/capabilities/system/memory/systemd" file unit
  memory_run first
  while IFS= read -r file; do
    cmp "$source/$file" "$UNITS/$file"
  done < <(cd "$source" && find . -type f)
  [ "$(cd "$source" && find . -type f | wc -l)" -eq "$(cd "$UNITS" && find system user -type f | wc -l)" ]
  for unit in system/user.slice system/user-.slice system/user@.service user/session.slice; do
    grep -qxF 'MemoryMin=1G' "$UNITS/$unit.d/60-mirroros-memory.conf"
  done
  for unit in gnome-keyring-daemon gcr-ssh-agent gpg-agent xdg-desktop-portal-gtk; do
    grep -qxF 'Slice=session.slice' "$UNITS/user/$unit.service.d/60-mirroros-slice.conf"
  done
  grep -qxF 'OOMScoreAdjust=100' "$UNITS/user/wayland-wm@.service.d/60-mirroros-oom-score.conf"
  grep -qxF 'Slice=app-graphical.slice' "$UNITS/user/app-.scope.d/60-mirroros-slice.conf"
  for unit in app-Hyprland-foot- tmux-spawn-; do
    grep -qxF 'OOMPolicy=continue' "$UNITS/user/$unit.scope.d/60-mirroros-oom-policy.conf"
  done
  [ "$(grep -rl '^ManagedOOM' "$UNITS")" = "$UNITS/user/app.slice.d/60-mirroros-oomd.conf" ]
  [ "$(grep '^ManagedOOM' "$UNITS/user/app.slice.d/60-mirroros-oomd.conf")" = 'ManagedOOMMemoryPressure=kill
ManagedOOMMemoryPressureLimit=60%
ManagedOOMMemoryPressureDurationSec=10s' ]
}

@test "the owned session services run outside app.slice" {
  local file
  for file in desktop/shell/systemd/mirroros-shell.service system/power/mirroros-power-watch.service \
    system/bluetooth/mirroros-bt-agent.service desktop/clipboard/mirroros-clipboard-text.service \
    desktop/clipboard/mirroros-clipboard-image.service desktop/lock/systemd/10-mirroros.conf \
    system/memory/mirroros-crash-watch.service; do
    [ "$(grep '^Slice=' "$CFG_SOURCE_ROOT/capabilities/$file")" = 'Slice=session.slice' ]
  done
  for file in desktop/shell/systemd/mirroros-shell.service desktop/lock/systemd/10-mirroros.conf; do
    [ "$(grep '^OOMScoreAdjust=' "$CFG_SOURCE_ROOT/capabilities/$file")" = 'OOMScoreAdjust=100' ]
  done
}

@test "the notice service is delivered and enabled for the next login" {
  local source="$CFG_SOURCE_ROOT/capabilities/system/memory"
  memory_run first
  cmp "$source/crash-watch" "$ROOT/usr/share/mirroros/hardware/crash-watch"
  [ "$(stat -c %a "$ROOT/usr/share/mirroros/hardware/crash-watch")" = 755 ]
  cmp "$source/mirroros-crash-watch.service" "$ROOT/etc/systemd/user/mirroros-crash-watch.service"
  [ -L "$CFG_TEST_HOME/.config/systemd/user/graphical-session.target.wants/mirroros-crash-watch.service" ]
}

@test "the application cap exists only from 58720256 KiB and is withdrawn below" {
  memory_total 58720255
  memory_run below
  [ ! -e "$CAP" ]
  memory_total 58720256
  memory_run threshold
  grep -qxF 'MemoryMax=46080M' "$CAP"
  grep -qxF 'MemorySwapMax=8192M' "$CAP"
  memory_run repeated
  [[ "$output" == *'system/memory: unchanged'* ]]
  memory_total 58720255
  memory_run withdrawn
  [[ "$output" == *'system/memory: changed'* ]]
  [ ! -e "$CAP" ]
}

@test "an edited cap is kept and reported, also when it would be withdrawn" {
  memory_total 65096200
  memory_run first
  printf '# local change\n' >> "$CAP"
  cp "$CAP" "$CFG_TEST_DIR/edited"
  local total
  for total in 65096200 15562848; do
    memory_total "$total"
    run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/edited-$total"
    [ "$status" -eq 4 ]
    cmp "$CFG_TEST_DIR/edited" "$CAP"
  done
}

@test "integrated graphics get the GPU limit only when it exceeds the kernel default" {
  local total pages
  memory_gpu "$ROOT" 0000:c1:00.0 0x1002 amdgpu vddnb
  while read -r total pages; do
    memory_total "$total"
    memory_run "gpu-$total"
    if [ "$pages" = none ]; then
      [ ! -e "$GPU" ]
    else
      [ "$(grep -v '^#' "$GPU")" = "options ttm pages_limit=$pages" ]
    fi
  done <<'LIMITS'
15562848 none
32505856 6029312
65096208 14155776
LIMITS
}

@test "a small MemTotal change keeps the GPU limit file, and less RAM withdraws it" {
  memory_gpu "$ROOT" 0000:c1:00.0 0x1002 amdgpu vddnb
  memory_total 65096208
  memory_run first
  cp "$GPU" "$CFG_TEST_DIR/delivered"
  memory_total 65088016
  memory_run smaller
  cmp "$CFG_TEST_DIR/delivered" "$GPU"
  memory_total 15562848
  memory_run withdrawn
  [[ "$output" == *'system/memory: changed'* ]]
  [ ! -e "$GPU" ]
}

@test "only recognized integrated graphics raise the GPU limit" {
  local name address vendor driver label expected
  memory_total 65096208
  while read -r name address vendor driver label expected; do
    rm -rf -- "$ROOT/sys/bus/pci"
    [ "$label" != - ] || label=''
    memory_gpu "$ROOT" "$address" "$vendor" "$driver" "$label"
    memory_run "$name"
    if [ "$expected" = raised ]; then [ -f "$GPU" ]; else [ ! -e "$GPU" ]; fi
  done <<'DEVICES'
amd-apu 0000:c1:00.0 0x1002 amdgpu vddnb raised
amd-discrete 0000:03:00.0 0x1002 amdgpu - default
intel-xe 0000:00:02.0 0x8086 xe - raised
intel-i915 0000:00:02.0 0x8086 i915 - default
intel-discrete 0000:03:00.0 0x8086 xe - default
unknown 0000:00:01.0 0x1af4 virtio-pci - default
DEVICES
  # A second device that is not integrated keeps the default, whatever the order.
  rm -rf -- "$ROOT/sys/bus/pci"
  memory_gpu "$ROOT" 0000:c1:00.0 0x1002 amdgpu vddnb
  memory_run integrated
  [ -f "$GPU" ]
  memory_gpu "$ROOT" 0000:03:00.0 0x1002 amdgpu
  memory_run added-discrete
  [ ! -e "$GPU" ]
  rm -rf -- "$ROOT/sys/bus/pci"
  memory_run no-device
  [ ! -e "$GPU" ]
}

@test "target context detects the GPU on the live medium" {
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/proc"
  printf 'MemTotal:       65096208 kB\n' > "$MIRROROS_DISCOVERY_ROOT/proc/meminfo"
  memory_gpu "$MIRROROS_DISCOVERY_ROOT" 0000:c1:00.0 0x1002 amdgpu vddnb
  cfg_test_target_context
  memory_paths "$CFG_TEST_TARGET_ROOT"
  run "$CFG_TEST_ENTRY" --target-root "$ROOT" --user alice --output "$CFG_TEST_DIR/target"
  [ "$status" -eq 0 ]
  grep -qxF 'options ttm pages_limit=14155776' "$GPU"
}

@test "systemd-oomd is enabled last and never started" {
  local edited="$UNITS/user/app.slice.d/60-mirroros-oomd.conf" step last
  mkdir -p "${edited%/*}"
  printf '# local file\n' > "$edited"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/conflict"
  [ "$status" -eq 4 ]
  run grep -q 'systemctl enable' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  rm -- "$edited"
  memory_run enabled
  grep -qxF 'systemctl enable systemd-oomd.service' "$CFG_TEST_CALLS"
  run grep -Eq 'systemctl .*(start|--now|restart|daemon-reload)' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  source "$CFG_SOURCE_ROOT/capabilities/configure-steps"
  last="$(printf '%s\n' "${CFG_STEPS[@]}" | grep -nxF system/memory | cut -d: -f1)"
  for step in system/bluetooth system/power desktop/clipboard desktop/shell desktop/lock; do
    [ "$(printf '%s\n' "${CFG_STEPS[@]}" | grep -nxF "$step" | cut -d: -f1)" -lt "$last" ]
  done
}
