#!/usr/bin/bash
cfg_unit_enabled() {
  cfg_context
  cfg_exec systemctl is-enabled --quiet "$1"
}

cfg_unit_enable() {
  cfg_context
  if ! cfg_unit_enabled "$1"; then
    cfg_run systemctl enable "$1"
    cfg_changed
  fi
}

cfg_unit_start() {
  local unit="$1"
  cfg_context
  [[ "$unit" =~ ^[a-z0-9@._-]+$ && "$unit" != -* && "$unit" != *..* ]] || exit 6
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then return 0; fi
  if ! cfg_exec systemctl is-active --quiet "$unit"; then
    cfg_run systemctl start "$unit"
    cfg_changed
  fi
}

cfg_unit_reload() {
  local unit="$1" path="$2"
  cfg_context
  [[ "$unit" =~ ^[a-z0-9@._-]+$ && "$unit" != -* && "$unit" != *..* &&
    "$path" == /* && "$path" != *..* ]] || exit 6
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then return 0; fi
  if [[ "${CFG_FILES_CHANGED[$path]:-0}" == 1 ]]; then
    cfg_run systemctl reload "$unit"
    cfg_changed
  fi
}

# Enables a user unit for the selected user only, offline: the user creates the same wants link that
# `systemctl --user enable` would, so no user manager or bus is needed (also inside arch-chroot), nothing is started
# and no other user is affected. A user's own unit, mask or different link is user-owned and left untouched.
# shellcheck disable=SC2016 # HOME is resolved by the user's Bash, never by root.
cfg_user_unit_enable() {
  local unit="$1" path="$2" target="$3" result
  cfg_context
  [[ "$unit" =~ ^[a-z0-9@._-]+\.(service|socket|timer)$ && "$path" =~ ^/[a-z0-9@._/-]+$ && "$path" != *..* &&
    "$target" =~ ^[a-z0-9._-]+\.target$ ]] || exit 6
  result="$(cfg_exec runuser -u "$TARGET_USER" -- bash -c '
    set -Eeuo pipefail
    unit=$1 path=$2 target=$3
    dir="$HOME/.config/systemd/user"
    link="$dir/$target.wants/$unit"
    if [[ -e "$dir/$unit" || -L "$dir/$unit" ]]; then
      printf "user-owned: .config/systemd/user/%s; left untouched\n" "$unit"
      exit 0
    fi
    if [[ -L "$link" && "$(readlink -- "$link")" == "$path" ]]; then exit 0; fi
    if [[ -e "$link" || -L "$link" ]]; then
      printf "user-owned: .config/systemd/user/%s.wants/%s; left untouched\n" "$target" "$unit"
      exit 0
    fi
    mkdir -p -- "$dir/$target.wants"
    ln -s -- "$path" "$link"
    printf "changed\n"
  ' bash "$unit" "$path" "$target")"
  if [[ "$result" == changed ]]; then cfg_changed; elif [[ -n "$result" ]]; then cfg_log "$result"; fi
}

# shellcheck disable=SC2016 # HOME is resolved by the user's Bash, never by root.
cfg_user_unit_enabled() {
  cfg_context
  cfg_exec runuser -u "$TARGET_USER" -- bash -c '
    dir="$HOME/.config/systemd/user"
    [[ -e "$dir/$1" || -L "$dir/$1" || -e "$dir/$2.wants/$1" || -L "$dir/$2.wants/$1" ]]
  ' bash "$1" "$2"
}

# shellcheck disable=SC2016 # Resolve the state path as the selected user in either configure context.
cfg_user_unit_marked() {
  local marker="$1"
  cfg_context
  [[ "$marker" =~ ^[a-z0-9-]+$ ]] || exit 6
  cfg_exec runuser -u "$TARGET_USER" -- bash -c '
    [[ -e "${XDG_STATE_HOME:-$HOME/.local/state}/mirroros/$1" ]]
  ' bash "$marker"
}

cfg_user_unit_enable_until_marked() {
  if ! cfg_user_unit_marked "$4"; then cfg_user_unit_enable "$1" "$2" "$3"; fi
}

cfg_user_unit_enabled_or_marked() {
  cfg_user_unit_marked "$3" || cfg_user_unit_enabled "$1" "$2"
}

cfg_subordinate_ids_require() {
  local file missing=()
  cfg_context
  for file in /etc/subuid /etc/subgid; do
    if ! awk -F: -v user="$TARGET_USER" '
      $1 == user && NF == 3 && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $3 > 0 { found = 1 }
      END { exit !found }
    ' "$(cfg_path "$file")" 2>/dev/null; then missing+=("$file"); fi
  done
  if (( ${#missing[@]} )); then
    printf 'Podman: missing subordinate IDs for %s in %s. Have an administrator select unused ranges with usermod --add-subuids/--add-subgids; then run podman system migrate as the selected user and retry.\n' \
      "$TARGET_USER" "${missing[*]}" >&2
    exit 4
  fi
}

cfg_podman_fail() { printf 'Podman: %s\n' "$1" >&2; exit 4; }

# Check the selected user's standard unit paths without following symlinked configuration directories.
# Only the target route creates a link here; the running route also checks the manager's effective units.
# shellcheck disable=SC2016 # HOME is resolved after dropping privileges.
cfg_podman_user_links() {
  local result
  result="$(cfg_exec runuser -u "$TARGET_USER" -- bash -c '
    set -Eeuo pipefail
    conflict() { printf "Podman: conflicting user unit path %s; review it and retry. Left untouched.\n" "$1" >&2; exit 4; }
    dir="$HOME/.config/systemd/user"
    wants="$dir/sockets.target.wants"
    link="$wants/podman.socket"
    unit=/usr/lib/systemd/user/podman.socket
    for path in "$HOME/.config" "$HOME/.config/systemd" "$dir" "$wants"; do
      if [[ -L "$path" || ( -e "$path" && ! -d "$path" ) ]]; then conflict "$path"; fi
    done
    for base in "$dir" "$HOME/.local/share/systemd/user"; do
      for name in podman.socket podman.service podman.socket.d podman.service.d socket.d service.d; do
        path="$base/$name"
        if [[ -e "$path" || -L "$path" ]]; then conflict "$path"; fi
      done
      for path in "$base"/*.wants/podman.service "$base"/*.requires/podman.service; do
        if [[ -e "$path" || -L "$path" ]]; then conflict "$path"; fi
      done
    done
    if [[ -L "$link" && "$(readlink -- "$link")" == "$unit" ]]; then exit 0; fi
    if [[ -e "$link" || -L "$link" ]]; then conflict "$link"; fi
    if [[ "$1" == target ]]; then
      mkdir -p -- "$wants"
      ln -sT -- "$unit" "$link" || conflict "$link"
      [[ -L "$link" && "$(readlink -- "$link")" == "$unit" ]] || conflict "$link"
      printf "changed\n"
    fi
  ' bash "$CONFIGURE_CONTEXT")" || exit 4
  if [[ "$result" == changed ]]; then cfg_changed; fi
}

cfg_podman_user_systemctl() {
  local uid="$1"
  [[ "$CONFIGURE_CONTEXT" == running ]] || exit 6
  shift
  cfg_exec runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="/run/user/$uid" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" systemctl --user "$@"
}

cfg_podman_socket_apply() {
  local name uid fragment dropins state
  cfg_context
  for name in podman.socket podman.service; do
    [[ -f "$(cfg_path "/usr/lib/systemd/user/$name")" ]] ||
      cfg_podman_fail "missing packaged user unit /usr/lib/systemd/user/$name; restore the Arch podman package and retry."
  done
  cfg_podman_user_links
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then return 0; fi

  uid="$(cfg_exec id -u -- "$TARGET_USER")"
  cfg_podman_user_systemctl "$uid" show --property=Version --value >/dev/null 2>&1 ||
    cfg_podman_fail 'selected user manager is unavailable; log in as the selected user and retry.'
  for name in podman.socket podman.service; do
    fragment="$(cfg_podman_user_systemctl "$uid" show --property=FragmentPath --value "$name")"
    dropins="$(cfg_podman_user_systemctl "$uid" show --property=DropInPaths --value "$name")"
    if [[ "$fragment" != "/usr/lib/systemd/user/$name" || -n "$dropins" ]]; then
      cfg_podman_fail "conflicting effective unit $name (fragment: ${fragment:-missing}; drop-ins: ${dropins:-none}); review the unit and retry. Left untouched."
    fi
  done
  state="$(cfg_podman_user_systemctl "$uid" is-enabled podman.socket)" || :
  case "$state" in
    enabled) ;;
    disabled)
      cfg_podman_user_systemctl "$uid" enable podman.socket
      cfg_changed ;;
    *) cfg_podman_fail "unexpected podman.socket enablement (${state:-unknown}); review the user unit and retry." ;;
  esac
  state="$(cfg_podman_user_systemctl "$uid" show --property=SubState --value podman.socket)"
  if [[ "$state" != listening ]]; then
    cfg_podman_user_systemctl "$uid" start podman.socket
    cfg_changed
  fi
  [[ "$(cfg_podman_user_systemctl "$uid" is-enabled podman.socket)" == enabled &&
    "$(cfg_podman_user_systemctl "$uid" show --property=SubState --value podman.socket)" == listening ]] ||
    cfg_podman_fail 'podman.socket is not enabled and listening; review the selected user socket and retry.'
  state="$(cfg_podman_user_systemctl "$uid" show --property=ActiveState --value podman.service)"
  [[ "$state" == inactive ]] ||
    cfg_podman_fail "podman.service is $state, not inactive; close API clients, wait for idle exit, and retry."
}

cfg_default_target_is() {
  cfg_context
  [[ "$(cfg_exec systemctl get-default)" == "$1" ]]
}

cfg_default_target() {
  cfg_context
  if ! cfg_default_target_is "$1"; then
    cfg_run systemctl set-default "$1"
    cfg_changed
  fi
}

cfg_display_manager_is() {
  local resolved
  cfg_context
  resolved="$(readlink -- "$(cfg_path /etc/systemd/system/display-manager.service)")"
  [[ "${resolved##*/}" == "$1" ]]
}

cfg_only_display_manager() {
  local unit state rest service units
  cfg_context
  units="$(cfg_exec systemctl list-unit-files --type=service --no-legend --no-pager)" || return 1
  # Inspect enabled units by their native display-manager alias, not by a fixed provider list.
  while read -r unit state rest; do
    [[ "$state" == enabled || "$state" == enabled-runtime ]] || continue
    [[ "$unit" != "$1" ]] || continue
    service="$(cfg_exec systemctl cat "$unit")" || return 1
    if grep -Eq '^[[:space:]]*Alias=.*display-manager\.service' <<< "$service"; then return 1; fi
  done <<< "$units"
}
