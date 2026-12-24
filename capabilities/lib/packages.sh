#!/usr/bin/bash
# shellcheck disable=SC2034 # The last read field deliberately consumes unused declaration columns.
cfg_hyprland_ocr_languages() {
  local locale_file status=0
  locale_file="$(cfg_path /etc/locale.conf)"
  # The installer writes a regular file; do not follow a link out of a target root.
  [[ ! -L "$locale_file" && ( ! -e "$locale_file" || -f "$locale_file" ) ]] || return 1
  if [[ -f "$locale_file" ]]; then
    grep -Eq "^[[:space:]]*(LANG|LC_TIME|LC_NUMERIC|LC_MONETARY|LC_MEASUREMENT)=(es_ES\.UTF-8|\"es_ES\.UTF-8\"|'es_ES\.UTF-8')[[:space:]]*$" \
      "$locale_file" || status=$?
    case "$status" in
      0) printf 'eng+spa\n'; return ;;
      1) ;;
      *) return 1 ;;
    esac
  fi
  printf 'eng\n'
}

cfg_effective_packages() {
  local manifest="$1"
  cat -- "$manifest" || return
  if [[ "$manifest" == "$CAPABILITIES_DIR/desktop/compositor/providers/hyprland/packages" &&
    "${CFG_HYPRLAND_OCR_LANGUAGES:-eng}" == eng+spa ]]; then
    printf '\ntesseract-data-spa extra\n'
  fi
}

cfg_packages_present() {
  local name repository extra effective
  cfg_context
  effective="$(cfg_effective_packages "$1")" || return 1
  while read -r name repository extra || [[ -n "$name" ]]; do
    [[ -n "$name" && "$name" != \#* ]] || continue
    [[ "${CFG_INSTALLED[$name]:-0}" == 1 ]] || return 1
  done <<< "$effective"
}

# Run a repository transaction, up to three times when pacman could not download every file. One stalled mirror can
# cause that failure while others work. Pacman installs nothing in that case, and keeps the files it completed in its
# cache. Any other failure returns at once. The fixed locale keeps the message recognizable.
cfg_run_download() {
  local attempt=1 log="$CFG_OUTPUT/configure.log" start status
  while true; do
    start="$(stat -c %s -- "$log" 2>/dev/null)" || start=0
    status=0
    LC_ALL=C.UTF-8 cfg_run "$@" || status=$?
    (( status != 0 )) || return 0
    if (( attempt == 3 )) ||
      ! tail -c "+$((start + 1))" -- "$log" | grep -F 'failed to retrieve some files' > /dev/null; then
      return "$status"
    fi
    attempt=$((attempt + 1))
    cfg_log "package download failed; attempt $attempt of 3"
  done
}

cfg_packages_ensure() {
  local name repository extra mode=-S installed_version effective
  local missing=()
  cfg_context
  effective="$(cfg_effective_packages "$1")" || return 5
  while read -r name repository extra || [[ -n "$name" ]]; do
    [[ -n "$name" && "$name" != \#* ]] || continue
    if [[ "${CFG_INSTALLED[$name]:-0}" != 1 ]]; then missing+=("$repository/$name"); fi
  done <<< "$effective"
  if (( ${#missing[@]} )); then
    if (( CFG_REFRESH )) && [[ ! -e "$CFG_OUTPUT/.transaction" ]]; then mode=-Syu; fi
    if [[ "$CONFIGURE_CONTEXT" == target ]]; then
      cfg_run_download env SNAP_PAC_SKIP=y pacman "$mode" --needed --noconfirm -- "${missing[@]}"
    else
      cfg_run_download pacman "$mode" --needed --noconfirm -- "${missing[@]}"
    fi
    : > "$CFG_OUTPUT/.transaction"
    cfg_changed
    while read -r name repository extra || [[ -n "$name" ]]; do
      [[ -n "$name" && "$name" != \#* ]] || continue
      installed_version="$(cfg_exec pacman -Q -- "$name")"
      [[ "$installed_version" == "$name "* ]] || return 5
      CFG_INSTALLED["$name"]=1
      # Record the installed version, including after a refresh, not the preflight candidate.
      cfg_package_record "$name" "${installed_version#* }" "$repository"
    done <<< "$effective"
  fi
}

# A reviewed local recipe is parsed as data by root, built by the selected user, and only the resulting package is
# installed with privileges. Maintenance may also explicitly request a same-version rebuild.
cfg_recipe_version() {
  local version release
  version="$(awk -F= '$1 == "pkgver" { print $2; exit }' "$1")" || return 1
  release="$(awk -F= '$1 == "pkgrel" { print $2; exit }' "$1")" || return 1
  [[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ && "$release" =~ ^[0-9]+(\.[0-9]+)*$ ]] || return 1
  printf '%s-%s\n' "$version" "$release"
}

# The identity of a local recipe: its PKGBUILD, patches and install scriptlet. The ISO build uses this function too
# (ADR 0053).
cfg_recipe_digest() (
  cd -- "${1%/*}" || return 1
  shopt -s nullglob
  LC_ALL=C
  set -o pipefail
  sha256sum -- PKGBUILD *.patch *.install | sha256sum | cut -d' ' -f1
)

# Select a package that the ISO build compiled from this same recipe, and copy it into the target.
# CFG_PREBUILT_PACKAGE is its path inside the target, or empty when the caller must build it: outside an installation,
# or when the recipe or an exact dependency version differs. A listed package that is damaged fails with 6.
cfg_prebuilt_package() {
  local name="$1" recipe="$2" packages="$CODE_ROOT/packages" staging=/var/tmp/mirroros-packages
  local listed version file sum digest requires requirement found='' actual
  local -a required=()
  CFG_PREBUILT_PACKAGE=''
  cfg_context
  [[ "$CONFIGURE_CONTEXT" == target && -f "$packages/prebuilt.tsv" ]] || return 0
  while IFS=$'\t' read -r listed version file sum digest requires; do
    [[ "$listed" != "$name" ]] || { found=1; break; }
  done < "$packages/prebuilt.tsv"
  [[ -n "$found" ]] || return 0
  if [[ ! "$file" =~ ^[A-Za-z0-9@._+-]+\.pkg\.tar\.zst$ || ! "$sum" =~ ^[a-f0-9]{64}$ || -z "$requires" ]]; then
    printf 'The prebuilt package list has an invalid entry for %s.\n' "$name" >&2
    return 6
  fi
  if [[ "$version" != "$(cfg_recipe_version "$recipe")" || "$digest" != "$(cfg_recipe_digest "$recipe")" ]]; then
    cfg_log "prebuilt $name does not match this recipe; building it"
    return 0
  fi
  IFS=, read -r -a required <<< "$requires"
  for requirement in "${required[@]}"; do
    actual="$(cfg_exec pacman -Q -- "${requirement%%=*}" 2>/dev/null)" || actual=''
    if [[ "$actual" != "${requirement%%=*} ${requirement#*=}" ]]; then
      cfg_log "prebuilt $name needs ${requirement/=/ }, found ${actual:-none}; building it"
      return 0
    fi
  done
  cfg_run_host install -D -m 0644 -- "$packages/$file" "$(cfg_path "$staging/$file")" || return 6
  # Check the copy that pacman installs.
  if ! actual="$(sha256sum < "$(cfg_path "$staging/$file")")" || [[ "${actual%% *}" != "$sum" ]]; then
    printf 'The prebuilt package %s does not match its recorded SHA-256.\n' "$file" >&2
    return 6
  fi
  cfg_log "using prebuilt $name $version"
  CFG_PREBUILT_PACKAGE="$staging/$file"
}

cfg_prebuilt_cleanup() {
  [[ -z "$CFG_PREBUILT_PACKAGE" ]] || rm -f -- "$(cfg_path "$CFG_PREBUILT_PACKAGE")"
}

cfg_local_package_present() {
  local version
  cfg_context
  version="$(cfg_recipe_version "$2")" || return 1
  [[ "$(cfg_exec pacman -Q -- "$1" 2>/dev/null)" == "$1 $version" ]]
}

cfg_local_recipe_evidence() {
  local sum
  sum=$(sha256sum < "$2") || return 6
  cfg_record "$1" "$3" "${sum%% *}" >> "$CFG_OUTPUT/local-rebuilds.tsv"
}

# An installation uses the package embedded in the ISO when it matches (ADR 0053). The builder receives the recipe as
# base64 plus, when the recipe has an install scriptlet, a base64 tar.gz with that file.
cfg_local_package_ensure() {
  local name="$1" recipe="$2" builder="$3" version path installed
  local -a build_args=()
  local -a install_flags=(--needed --noconfirm)
  if [[ " ${MIRROROS_MAINTENANCE_RECIPES-} " == *" $name "* ]]; then install_flags=(--noconfirm); fi
  cfg_context
  version="$(cfg_recipe_version "$recipe")" || { printf 'Invalid package recipe: %s\n' "$recipe" >&2; exit 6; }
  if (( ${#install_flags[@]} == 1 )) || ! cfg_local_package_present "$name" "$recipe"; then
    [[ ! -v MIRROROS_MAINTENANCE_RECIPES || ${#install_flags[@]} == 1 ]] || return 4
    cfg_prebuilt_package "$name" "$recipe" || exit "$?"
    path="$CFG_PREBUILT_PACKAGE"
    if [[ -z "$path" ]]; then
      build_args=("$(base64 -w0 -- "$recipe")")
      if compgen -G "${recipe%/*}/*.install" > /dev/null; then
        build_args+=("$(cd -- "${recipe%/*}" && tar -czf - -- ./*.install | base64 -w0)")
      fi
      cfg_user_script "$builder" build "${build_args[@]}"
      read -r _ path <<< "$CFG_USER_SCRIPT_RESULT"
      [[ "$path" == /* ]] || { printf 'The package build did not report a package file.\n' >&2; return 5; }
    fi
    if [[ "$CONFIGURE_CONTEXT" == target ]]; then
      cfg_run env SNAP_PAC_SKIP=y pacman -U "${install_flags[@]}" -- "$path"
    else
      cfg_run pacman -U "${install_flags[@]}" -- "$path"
    fi
    cfg_changed
    cfg_prebuilt_cleanup
    installed="$(cfg_exec pacman -Q -- "$name")"
    [[ "$installed" == "$name $version" ]] || return 5
    if [[ -v MIRROROS_MAINTENANCE_RECIPES ]]; then cfg_local_recipe_evidence "$name" "$recipe" "$version" || return 6; fi
  fi
  cfg_package_record "$name" "$version" local
}

# Build, or select the package embedded in the ISO, before removing an official package, preserving its protected file
# and attempting recovery on install failure.
# The builder receives the recipe as base64 plus a base64 tar.gz of its directory for reviewed local sources.
cfg_local_package_replace() {
  local official="$1" name="$2" recipe="$3" builder="$4" protected="$5" version sources path installed checked
  local -a pacman_command=(pacman) install_flags=(--needed --noconfirm)
  if [[ " ${MIRROROS_MAINTENANCE_RECIPES-} " == *" $name "* ]]; then install_flags=(--noconfirm); fi
  cfg_context
  version="$(cfg_recipe_version "$recipe")" || { printf 'Invalid package recipe: %s\n' "$recipe" >&2; exit 6; }
  if (( ${#install_flags[@]} == 1 )) || ! cfg_local_package_present "$name" "$recipe"; then
    [[ ! -v MIRROROS_MAINTENANCE_RECIPES || ${#install_flags[@]} == 1 ]] || return 4
    cfg_prebuilt_package "$name" "$recipe" || exit "$?"
    path="$CFG_PREBUILT_PACKAGE"
    if [[ -z "$path" ]]; then
      sources="$(tar -czf - -C "$(dirname -- "$recipe")" . | base64 -w0)" || return $?
      cfg_user_script "$builder" build "$(base64 -w0 -- "$recipe")" "$sources" || return $?
      read -r _ path <<< "$CFG_USER_SCRIPT_RESULT"
      [[ "$path" == /* ]] || { printf 'The package build did not report a package file.\n' >&2; return 5; }
    fi
    if [[ "$CONFIGURE_CONTEXT" == target ]]; then pacman_command=(env SNAP_PAC_SKIP=y pacman); fi
    # A query can resolve a provider; remove only an installed package with the exact official name.
    if installed="$(cfg_exec pacman -Q -- "$official" 2>/dev/null)" && [[ "$installed" == "$official "* ]]; then
      # Backup-file mismatches are printed by -Qkk but do not make its exit status non-zero.
      if ! checked="$(cfg_exec env LC_ALL=C pacman -Qkk -- "$official" 2>&1)" ||
        [[ "$checked" == *"$protected"* || "$checked" == *'no mtree file'* ]]; then
        printf 'Cannot replace %s: %s is modified or could not be verified; left unchanged.\n' "$official" "$protected" >&2
        printf '%s\n' "$checked" >&2
        exit 4
      fi
      cfg_run "${pacman_command[@]}" -Rdd --noconfirm -- "$official" || return $?
    fi
    if ! cfg_run "${pacman_command[@]}" -U "${install_flags[@]}" -- "$path"; then
      printf 'Local package installation failed; attempting to reinstall %s.\n' "$official" >&2
      if ! cfg_run "${pacman_command[@]}" -S --noconfirm -- "$official"; then
        printf 'Recovery failed: reinstall %s before locking the session.\n' "$official" >&2
      fi
      return 5
    fi
    cfg_changed
    cfg_prebuilt_cleanup
    installed="$(cfg_exec pacman -Q -- "$name")" || return $?
    [[ "$installed" == "$name $version" ]] || return 5
    if [[ -v MIRROROS_MAINTENANCE_RECIPES ]]; then cfg_local_recipe_evidence "$name" "$recipe" "$version" || return 6; fi
  fi
  cfg_package_record "$name" "$version" local
}
