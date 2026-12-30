#!/usr/bin/bash
# shellcheck disable=SC2034 # BS_* results are consumed by the system/boot-splash apply that sources this file.
# shellcheck disable=SC2015 # "checks && checks || report" deliberately reports when any of the checks fails.
# Boot-splash helpers local to the system/boot-splash step and sourced by its apply. They recognize the shipped
# MirrorOS boot configuration, derive the bounded Plymouth overlay (a mkinitcpio hook drop-in and the quiet and splash
# kernel parameters), regenerate through the installed native tools, and verify the generated boot artifacts.
#
# Inspected configuration is parsed as data and never sourced. Paths are read and written on the live side through
# cfg_path, so both contexts behave alike; writes go through cfg_run_host. Commands of the installed system (image
# regeneration and listing, tool lookup) go through cfg_run or cfg_exec, inside arch-chroot in target context.
# Nothing here reads /proc/cmdline, restarts a service, reboots, or replaces a boot loader.

readonly BS_THEME=/usr/share/plymouth/themes/mirroros
readonly BS_DAEMON=/etc/plymouth/plymouthd.conf
readonly BS_IMAGE=/usr/share/mirroros/branding/mirroros-symbol.png
readonly BS_MKINITCPIO=/etc/mkinitcpio.conf
readonly BS_DROPINS=/etc/mkinitcpio.conf.d
readonly BS_HOOKS_DROPIN=/etc/mkinitcpio.conf.d/90-mirroros-plymouth.conf
readonly BS_STATE=/var/lib/mirroros/configure/boot-splash.state
# Delivered or withdrawn by system/memory, which runs earlier; the modconf hook copies it into the images.
readonly BS_GPU_LIMIT=/usr/lib/modprobe.d/60-mirroros-gpu-memory.conf
# systemd-boot structures written by the installation engine (contracts/installation-engine.md, "Boot").
readonly BS_LOADER=/boot/loader/loader.conf
readonly BS_ENTRY=/boot/loader/entries/mirroros.conf
readonly BS_FALLBACK=/boot/loader/entries/mirroros-fallback.conf
readonly BS_PRESET=/etc/mkinitcpio.d/linux.preset
readonly BS_PRESET_CONTENT='ALL_kver="/boot/vmlinuz-linux"
PRESETS=("default" "fallback")
default_image="/boot/initramfs-linux.img"
fallback_image="/boot/initramfs-linux-fallback.img"
fallback_options="-S autodetect"'
# Entries that only exist in an initramfs built by the plymouth hook with this theme selected.
readonly BS_IMAGE_ENTRIES=(
  usr/lib/plymouth/script.so
  etc/plymouth/plymouthd.conf
  usr/share/plymouth/themes/mirroros/mirroros.plymouth
  usr/share/plymouth/themes/mirroros/mirroros.script
  usr/share/mirroros/branding/mirroros-symbol.png
)

BS_SCHEME=''
BS_HOOKS_LINE=''
BS_CMDLINE=''
BS_NEW_CMDLINE=''

bs_conflict() {
  printf 'Conflict: %s\n' "$*" >&2
  exit 4
}

bs_exists() { [[ -e "$(cfg_path "$1")" || -L "$(cfg_path "$1")" ]]; }
bs_regular() { [[ -f "$(cfg_path "$1")" && ! -L "$(cfg_path "$1")" ]]; }
bs_digest() { sha256sum < "$(cfg_path "$1")" | cut -d' ' -f1; }

# Kernel parameters MirrorOS writes are plain tokens; anything else is not a recognized MirrorOS command line.
bs_tokens_valid() { [[ "$1" =~ ^[A-Za-z0-9_.,:=@/+\ -]+$ ]]; }

bs_count() {
  local words=() word count=0
  read -ra words <<< "$1"
  for word in "${words[@]}"; do [[ "$word" != "$2" ]] || count=$((count + 1)); done
  printf '%s\n' "$count"
}

bs_has_prefix() {
  local words=() word
  read -ra words <<< "$1"
  for word in "${words[@]}"; do [[ "$word" != "$2"* ]] || return 0; done
  return 1
}

# The command line with each missing overlay token appended; every other token keeps its value and position.
bs_with_splash() {
  local tokens="$1" word
  for word in quiet splash; do
    case "$(bs_count "$tokens" "$word")" in
      0) tokens+=" $word" ;;
      1) ;;
      *) return 1 ;;
    esac
  done
  printf '%s\n' "$tokens"
}

bs_without_splash() {
  local words=() word kept=()
  read -ra words <<< "$1"
  for word in "${words[@]}"; do [[ "$word" == quiet || "$word" == splash ]] || kept+=("$word"); done
  printf '%s\n' "${kept[*]}"
}

bs_has_splash() { [[ "$(bs_count "$1" quiet)" == 1 && "$(bs_count "$1" splash)" == 1 ]]; }

bs_scheme() {
  bs_exists "$BS_ENTRY" || bs_exists "$BS_LOADER" ||
    bs_conflict "no MirrorOS boot configuration ($BS_ENTRY) was found; configure supports only the shipped MirrorOS boot layouts."
  BS_SCHEME=systemd-boot
}

# shellcheck disable=SC2016 # The installed system's Bash resolves its own tool path from the positional argument.
bs_tool() { cfg_exec bash -c 'command -v "$1"' bash "$1" > /dev/null 2>&1; }

bs_require_tools() {
  local tool tools=(mkinitcpio lsinitcpio)
  for tool in "${tools[@]}"; do
    bs_tool "$tool" || bs_conflict "$tool is not installed in the configured system; it is required to rebuild and inspect the boot images."
  done
}

# The ESP holds every boot image and entry; it must be mounted and writable before anything reads or rebuilds them.
bs_esp_ready() {
  local esp
  esp="$(cfg_path /boot)"
  if ! mountpoint -q -- "$esp" || [[ ! -d "$esp" || ! -w "$esp" ]]; then
    printf 'The ESP is not mounted and writable at %s; mount it, then rerun configure.\n' "$esp" >&2
    return 1
  fi
}

# One systemd-boot entry with exactly the engine's four lines; BS_CMDLINE receives its options.
bs_entry_read() {
  local path="$1" title="$2" initrd="$3" lines=()
  bs_regular "$path" || return 1
  mapfile -t lines < "$(cfg_path "$path")"
  (( ${#lines[@]} == 4 )) && [[ "${lines[0]}" == "title $title" && "${lines[1]}" == 'linux /vmlinuz-linux' &&
    "${lines[2]}" == "initrd $initrd" && "${lines[3]}" == options\ * ]] || return 1
  BS_CMDLINE="${lines[3]#options }"
  bs_tokens_valid "$BS_CMDLINE" && bs_has_prefix "$BS_CMDLINE" root=UUID=
}

bs_systemd_boot_inspect() {
  local options
  bs_regular "$BS_LOADER" && grep -qxF 'default mirroros.conf' "$(cfg_path "$BS_LOADER")" ||
    bs_conflict "$BS_LOADER does not select mirroros.conf; it differs from the shipped MirrorOS loader configuration."
  bs_entry_read "$BS_ENTRY" MirrorOS /initramfs-linux.img ||
    bs_conflict "$BS_ENTRY differs from the shipped MirrorOS entry structure; restore it or apply the splash manually."
  options="$BS_CMDLINE"
  BS_NEW_CMDLINE="$(bs_with_splash "$options")" ||
    bs_conflict "$BS_ENTRY repeats quiet or splash; remove the duplicates, then rerun configure."
  if bs_exists "$BS_FALLBACK"; then
    bs_entry_read "$BS_FALLBACK" 'MirrorOS (fallback initramfs)' /initramfs-linux-fallback.img ||
      bs_conflict "$BS_FALLBACK differs from the shipped MirrorOS fallback entry structure."
    # The fallback entry keeps the base command line: it is the menu path that boots without the splash.
    [[ "$BS_CMDLINE" == "$(bs_without_splash "$options")" ]] ||
      bs_conflict "$BS_FALLBACK options differ from the normal entry beyond quiet and splash; restore them, then rerun configure."
  fi
  bs_regular "$BS_PRESET" && [[ "$(< "$(cfg_path "$BS_PRESET")")" == "$BS_PRESET_CONTENT" ]] ||
    bs_conflict "$BS_PRESET differs from the preset written by the MirrorOS installer; restore it, then rerun configure."
  BS_CMDLINE="$options"
}

# A configuration file's single-line HOOKS=(...) assignment, in BS_FOUND (count in BS_FOUND_COUNT). Any other form
# mentioning HOOKS (append, multi-line, expansion) is not recognized.
bs_conf_hooks() {
  local line assignment='^HOOKS=\(([a-z0-9_ -]*)\)[[:space:]]*$'
  BS_FOUND=''
  BS_FOUND_COUNT=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -n "$line" && "$line" != \#* && "$line" == *HOOKS* ]] || continue
    [[ "$line" =~ $assignment ]] || return 1
    BS_FOUND="${BASH_REMATCH[1]}"
    BS_FOUND_COUNT=$((BS_FOUND_COUNT + 1))
  done < "$1"
  (( BS_FOUND_COUNT <= 1 ))
}

# The recognized effective hook sequence with plymouth inserted after systemd (or udev) and before filesystems.
bs_hooks_inspect() {
  local base='' file name words=() word anchor='' placed=0 out=()
  bs_regular "$BS_MKINITCPIO" && bs_conf_hooks "$(cfg_path "$BS_MKINITCPIO")" && (( BS_FOUND_COUNT == 1 )) ||
    bs_conflict "$BS_MKINITCPIO has no single-line HOOKS=(...) assignment; configure does not guess a hook sequence."
  base="$BS_FOUND"
  if [[ -e "$(cfg_path "$BS_DROPINS")" || -L "$(cfg_path "$BS_DROPINS")" ]]; then
    [[ -d "$(cfg_path "$BS_DROPINS")" && ! -L "$(cfg_path "$BS_DROPINS")" ]] ||
      bs_conflict "$BS_DROPINS is not a directory."
    while IFS= read -r -d '' file; do
      name="${file##*/}"
      [[ "$BS_DROPINS/$name" != "$BS_HOOKS_DROPIN" ]] || continue
      [[ -f "$file" && ! -L "$file" ]] || bs_conflict "$BS_DROPINS/$name is not a regular file."
      bs_conf_hooks "$file" && (( BS_FOUND_COUNT == 0 )) ||
        bs_conflict "$BS_DROPINS/$name overrides HOOKS; configure does not combine unknown hook overrides."
    done < <(find "$(cfg_path "$BS_DROPINS")" -mindepth 1 -maxdepth 1 -name '*.conf' -print0 | sort -z)
  fi
  read -ra words <<< "$base"
  [[ "${words[0]:-}" == base ]] || bs_conflict "the hook sequence does not start with base: ${base}"
  for word in "${words[@]}"; do
    [[ "$word" != plymouth ]] || bs_conflict "the hook sequence already lists plymouth outside $BS_HOOKS_DROPIN: ${base}"
    if [[ "$word" == systemd ]]; then anchor=systemd; elif [[ "$word" == udev && -z "$anchor" ]]; then anchor=udev; fi
  done
  [[ -n "$anchor" ]] || bs_conflict "the hook sequence has neither systemd nor udev: ${base}"
  for word in "${words[@]}"; do
    [[ "$word" != filesystems ]] || (( placed )) || bs_conflict "filesystems precedes $anchor in the hook sequence: ${base}"
    out+=("$word")
    if [[ "$word" == "$anchor" ]] && (( ! placed )); then out+=(plymouth); placed=1; fi
  done
  BS_HOOKS_LINE="HOOKS=(${out[*]})"
}

bs_inspect() {
  bs_scheme
  bs_esp_ready || exit 4
  bs_require_tools
  bs_systemd_boot_inspect
  bs_hooks_inspect
}

bs_hooks_dropin() {
  printf '# managed by MirrorOS configure\n# The recognized MirrorOS hook sequence with plymouth added for the boot splash (system/boot-splash).\n%s\n' \
    "$BS_HOOKS_LINE" > "$1"
}

# Adds only the missing overlay tokens to the authoritative boot setting; nothing is written when both are present.
bs_cmdline_apply() {
  local file new="$CFG_OUTPUT/.boot-splash-cmdline"
  [[ "$BS_NEW_CMDLINE" != "$BS_CMDLINE" ]] || return 0
  file="$(cfg_path "$BS_ENTRY")"
  printf 'title MirrorOS\nlinux /vmlinuz-linux\ninitrd /initramfs-linux.img\noptions %s\n' "$BS_NEW_CMDLINE" > "$new"
  # The ESP is VFAT: no mode or owner is applied; the replacement is renamed over the entry.
  cfg_run_host cp -- "$new" "$file.mirroros-new"
  cfg_run_host mv -f -- "$file.mirroros-new" "$file"
  rm -f -- "$new"
  BS_CMDLINE="$BS_NEW_CMDLINE"
  cfg_changed
}

# The identity of every managed regeneration input, as delivered. Without a GPU memory limit there is no line for it, so
# its delivery and its withdrawal both change the identity, and systems that never had one keep theirs.
bs_identity() {
  local path
  {
    printf 'scheme %s\n' "$BS_SCHEME"
    for path in "$BS_THEME/mirroros.plymouth" "$BS_THEME/mirroros.script" "$BS_DAEMON" "$BS_HOOKS_DROPIN" "$BS_IMAGE"; do
      printf '%s %s\n' "$path" "$(bs_digest "$path")"
    done
    if bs_regular "$BS_GPU_LIMIT"; then printf '%s %s\n' "$BS_GPU_LIMIT" "$(bs_digest "$BS_GPU_LIMIT")"; fi
    printf 'cmdline %s\n' "$BS_NEW_CMDLINE"
  } | sha256sum | cut -d' ' -f1
}

bs_state_is() {
  bs_regular "$BS_STATE" && [[ "$(< "$(cfg_path "$BS_STATE")")" == "$1 $2" ]]
}

bs_state_write() {
  local file="$CFG_OUTPUT/.boot-splash-state"
  printf '%s %s\n' "$1" "$2" > "$file"
  cfg_run_host install -d -m 0755 -- "$(dirname -- "$(cfg_path "$BS_STATE")")"
  cfg_run_host install -o "$(stat -c %u -- "$(cfg_path /)")" -g "$(stat -c %g -- "$(cfg_path /)")" -m 0644 -- \
    "$file" "$(cfg_path "$BS_STATE")"
  rm -f -- "$file"
}

bs_regenerate() {
  # The engine's preset regenerates the default image and its existing fallback image. The exit status alone is not
  # trusted: bs_verify inspects the result.
  cfg_run mkinitcpio -p linux
}

# The boot images that the normal boot path uses, one absolute installed-system path per line.
bs_images() {
  printf '%s\n' /boot/initramfs-linux.img
  if bs_exists "$BS_FALLBACK"; then printf '%s\n' /boot/initramfs-linux-fallback.img; fi
}

bs_image_has_theme() {
  local image="$1" listing entry
  listing="$(cfg_exec lsinitcpio -l -- "$image" | sed 's#^\./##')" || return 1
  for entry in "${BS_IMAGE_ENTRIES[@]}"; do
    grep -qxF -- "$entry" <<< "$listing" || { printf 'The boot image %s lacks %s.\n' "$image" "$entry" >&2; return 1; }
  done
}

bs_verify_cmdline() {
  bs_entry_read "$BS_ENTRY" MirrorOS /initramfs-linux.img && bs_has_splash "$BS_CMDLINE" ||
    { printf '%s does not carry quiet and splash exactly once.\n' "$BS_ENTRY" >&2; return 1; }
  if bs_exists "$BS_FALLBACK"; then
    bs_entry_read "$BS_FALLBACK" 'MirrorOS (fallback initramfs)' /initramfs-linux-fallback.img &&
      [[ "$(bs_count "$BS_CMDLINE" splash)" == 0 ]] ||
      { printf '%s is not the no-splash fallback entry.\n' "$BS_FALLBACK" >&2; return 1; }
  fi
  [[ -s "$(cfg_path /boot/vmlinuz-linux)" ]] || { printf 'The kernel /boot/vmlinuz-linux is missing.\n' >&2; return 1; }
}

# Effective parameters, referenced boot files and the theme inside every normal boot image.
bs_verify() {
  local images=() image
  bs_verify_cmdline || return 1
  mapfile -t images < <(bs_images) && (( ${#images[@]} )) ||
    { printf 'No initramfs of the normal boot entry was found.\n' >&2; return 1; }
  for image in "${images[@]}"; do
    [[ -s "$(cfg_path "$image")" ]] || { printf 'The boot image %s is missing.\n' "$image" >&2; return 1; }
    bs_image_has_theme "$image" || return 1
  done
}
