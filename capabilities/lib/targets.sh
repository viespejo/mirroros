#!/usr/bin/bash
# Per-target settings (ADR 0055): targets/<id>/configure.json declares typed settings from a closed list, and only a
# machine whose DMI values equal the identity in targets/<id>/target.json receives them.
# jq is not available when configure validates a new installation, so both files are read by strict line readers.
declare -A CFG_TARGET_SETTINGS=()
CFG_TARGET_ID=''
CFG_TARGETS_AVAILABLE=0

# Reads one flat JSON object with one key per line into the associative array named by the third argument.
# Any other layout, an unknown or repeated key and an invalid value are validation problems.
cfg_target_settings_read() {
  local file="$1" shown="$2" index last key value comma
  local -n settings_out="$3"
  local lines=() entry='^[[:space:]]*"([a-z_]+)": ([^,[:space:]]+)(,?)$'
  if [[ -L "$file" || ! -f "$file" || ! -r "$file" ]]; then
    cfg_problem "$shown must be a readable regular file."
    return 0
  fi
  mapfile -t lines < "$file"
  last=$(( ${#lines[@]} - 1 ))
  if (( last < 1 )) || [[ "${lines[0]}" != '{' || "${lines[last]}" != '}' ]]; then
    cfg_problem "$shown must be one flat JSON object with one key per line."
    return 0
  fi
  for (( index = 1; index < last; index++ )); do
    if [[ ! "${lines[index]}" =~ $entry ]]; then
      cfg_problem "$shown line $((index + 1)) is malformed; write one \"key\": value pair per line."
      continue
    fi
    key="${BASH_REMATCH[1]}" value="${BASH_REMATCH[2]}" comma="${BASH_REMATCH[3]}"
    if [[ ( "$comma" == , && "$index" == "$((last - 1))" ) || ( -z "$comma" && "$index" != "$((last - 1))" ) ]]; then
      cfg_problem "$shown line $((index + 1)) has a missing or extra comma."
    fi
    if [[ -n "${settings_out[$key]:-}" ]]; then
      cfg_problem "$shown repeats the key $key."
      continue
    fi
    case "$key=$value" in
      pm_async=0) ;;
      pm_async=*) cfg_problem "$shown has an invalid value for $key; the only accepted value is 0." ;;
      'hibernate_mode="shutdown"') ;;
      hibernate_mode=*) cfg_problem "$shown has an invalid value for $key; the only accepted value is \"shutdown\"." ;;
      'hibernation="disabled"') ;;
      hibernation=*) cfg_problem "$shown has an invalid value for $key; the only accepted value is \"disabled\"." ;;
      'charge_control="standard"') ;;
      charge_control=*) cfg_problem "$shown has an invalid value for $key; the only accepted value is \"standard\"." ;;
      *) cfg_problem "$shown has an unknown key: $key." ;;
    esac
    settings_out["$key"]="$value"
  done
}

# The DMI values of the running machine. In target context they come from the live medium's /sys, because the mounted
# system has none; MIRROROS_DISCOVERY_ROOT redirects that read in tests, as it does for discovery.
cfg_machine_dmi() {
  local file value=''
  if [[ "$CONFIGURE_CONTEXT" == target ]]; then
    file="${MIRROROS_DISCOVERY_ROOT:-}/sys/class/dmi/id/$1"
  else
    file="$(cfg_path "/sys/class/dmi/id/$1")"
  fi
  [[ -r "$file" ]] || return 1
  IFS= read -r value < "$file" || [[ -n "$value" ]] || return 1
  value="${value#"${value%%[![:space:]]*}"}"
  printf '%s' "${value%"${value##*[![:space:]]}"}"
}

# True only when the identity is defined and every DMI value it declares equals the machine's.
cfg_target_matches() {
  local file="$1" shown="$2" line actual inside=0 defined=0 invalid=0 fields=0 equal=1
  local section='^[[:space:]]*"dmi": \{$' section_end='^[[:space:]]*\},?$'
  local status='^[[:space:]]*"status": "defined",?$'
  local field='^[[:space:]]*"(sys_vendor|product_name)": "([^"\\]+)",?$'
  if [[ -L "$file" || ! -f "$file" || ! -r "$file" ]]; then
    cfg_problem "$shown must be a readable regular file."
    return 1
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    if (( inside )); then
      if [[ "$line" =~ $section_end ]]; then
        inside=0
      elif [[ "$line" =~ $field ]]; then
        fields=$((fields + 1))
        actual="$(cfg_machine_dmi "${BASH_REMATCH[1]}")" || actual=''
        [[ "$actual" == "${BASH_REMATCH[2]}" ]] || equal=0
      else
        invalid=1
      fi
    elif [[ "$line" =~ $section ]]; then
      inside=1
    elif [[ "$line" =~ $status ]]; then
      defined=1
    fi
  done < "$file"
  if (( ! defined || invalid || inside || ! fields )); then
    cfg_problem "$shown must declare a defined identity with its DMI values, one per line, to use configure.json."
    return 1
  fi
  (( equal ))
}

# Checks every declaration, also those of other machines, and selects the settings of the matching target.
cfg_targets_validate() {
  local directory="$CODE_ROOT/targets" file id key
  local -A declared=()
  cfg_context
  if [[ ! -d "$directory" ]]; then
    cfg_log 'MirrorOS configure: targets/ is missing; per-target settings are neither applied nor removed.'
    return 0
  fi
  CFG_TARGETS_AVAILABLE=1
  for file in "$directory"/*/configure.json; do
    [[ -e "$file" || -L "$file" ]] || continue
    id="${file%/configure.json}"
    id="${id##*/}"
    declared=()
    cfg_target_settings_read "$file" "targets/$id/configure.json" declared
    cfg_target_matches "$directory/$id/target.json" "targets/$id/target.json" || continue
    if [[ -n "$CFG_TARGET_ID" ]]; then
      cfg_problem "Targets $CFG_TARGET_ID and $id both match this machine; make their identities distinguishable."
      continue
    fi
    CFG_TARGET_ID="$id"
    for key in "${!declared[@]}"; do CFG_TARGET_SETTINGS["$key"]="${declared[$key]}"; done
  done
}

# Delivers <src> at <path> while the matching target declares <key>; otherwise withdraws an earlier delivery.
# Optional SHA256 arguments name contents shipped before tracking, for both adoption and withdrawal.
cfg_target_file() {
  local key="$1" src="$2" path="$3"
  cfg_context
  if (( ! CFG_TARGETS_AVAILABLE )); then
    cfg_log "targets/ is missing; $path left unchanged"
  elif [[ -n "${CFG_TARGET_SETTINGS[$key]:-}" ]]; then
    cfg_log "$path: $key declared by target $CFG_TARGET_ID"
    cfg_tracked_file "$src" "$path" 0644 "${@:4}"
    cfg_require cfg_tracked_file_present "$path"
  else
    cfg_tracked_file_remove "$path" "${@:4}"
  fi
}

cfg_kernel_value_is() {
  local value=''
  [[ -r "$(cfg_path "$1")" ]] || return 1
  read -r value < "$(cfg_path "$1")" || [[ -n "$value" ]] || return 1
  [[ "$value" == "$2" ]]
}

# Applies the delivered tmpfiles.d <path> at once when <kernel-file> does not hold the declared value yet.
# Target context does nothing: /sys there belongs to the live system.
cfg_target_tmpfiles_apply() {
  local key="$1" path="$2" kernel_file="$3" want
  cfg_context
  want="${CFG_TARGET_SETTINGS[$key]:-}"
  if [[ "$CONFIGURE_CONTEXT" == target || -z "$want" ]]; then return 0; fi
  if ! cfg_kernel_value_is "$kernel_file" "$want"; then
    cfg_run systemd-tmpfiles --create "$(cfg_path "$path")"
    cfg_changed
  fi
  cfg_require cfg_kernel_value_is "$kernel_file" "$want"
}
