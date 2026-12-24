#!/usr/bin/bash
# Prebuilt local packages for the ISO (ADR 0053). Each package is cached under
# ${XDG_CACHE_HOME:-~/.cache}/mirroros/iso-prebuilt/<name>/<key>/, shared by every checkout. The key covers the recipe,
# its patches and scriptlet, the build script and the exact versions of the direct dependencies.

# shellcheck disable=SC2034 # Consumed by publication.sh metadata collection.
PREBUILT_MANIFEST_PATH=''
PREBUILT_TIMEOUT_BUILD=3600

prebuilt_cache_valid() {
  local directory="$1" file="$2"
  [[ -d "$directory" && ! -L "$directory" && -f "$directory/$file" && ! -L "$directory/$file" ]] &&
    [[ -f "$directory/SHA256SUMS" && "$(wc -l < "$directory/SHA256SUMS")" -eq 1 ]] &&
    grep -qE "^[a-f0-9]{64}  ${file//./\\.}\$" "$directory/SHA256SUMS" &&
    (cd -- "$directory" && sha256sum --status --check SHA256SUMS)
}

prebuilt_cache_store() (
  local directory="$1" package="$2" temporary
  mkdir -p -- "${directory%/*}" || return 1
  temporary=$(mktemp -d -- "${directory%/*}/.publish.XXXXXXXXXX") || return 1
  trap 'rm -rf -- "$temporary"' EXIT
  install -m 0644 -- "$package" "$temporary/${package##*/}" &&
    (cd -- "$temporary" && sha256sum -- "${package##*/}" > SHA256SUMS) || return 1
  # An entry that reaches this point is missing, damaged, or deliberately ignored by --no-cache.
  rm -rf -- "$directory" && mv -T -- "$temporary" "$directory"
)

prebuilt_prepare_packages() {
  local list="${BUILDER_DIR}/prebuilt-packages" script="${BUILDER_DIR}/lib/prebuilt-build.sh"
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/mirroros/iso-prebuilt" staging="${BUILD_RUN_DIR}/prebuilt"
  local code="/profile/airootfs${SOURCE_CAPTURE_EMBEDDED_ISO_PATH}"
  local destination="${SOURCE_CAPTURE_PROFILE_PATH}/airootfs${SOURCE_CAPTURE_EMBEDDED_ISO_PATH}/packages"
  local container_script=/usr/local/bin/mirroros-prebuilt-build container_list=/usr/local/share/mirroros-prebuilt-packages
  local container_output=/var/tmp/mirroros-prebuilt-packages
  local name version key digest requires file entry sum status
  local -a entries=() missing=()

  if [[ ! -f "$list" || ! -f "$script" ]]; then
    printf '%s\n' 'MirrorOS build: the prebuilt package list or build script is missing.' >&2
    container_set_failure prebuilt-inputs 6 ''
    return 6
  fi
  if container_run_stage prebuilt-copy "$CONTAINER_TIMEOUT_PODMAN" \
    "${CONTAINER_PODMAN[@]}" cp "$script" "${CONTAINER_ID}:${container_script}" &&
    container_run_stage prebuilt-copy-list "$CONTAINER_TIMEOUT_PODMAN" \
      "${CONTAINER_PODMAN[@]}" cp "$list" "${CONTAINER_ID}:${container_list}"; then
    :
  else
    status=$?
    container_set_failure prebuilt-copy 5 "$status"
    return 5
  fi
  if container_run_capture_stage prebuilt-keys "$CONTAINER_TIMEOUT_PODMAN" \
    "${CONTAINER_PODMAN[@]}" exec --user=0:0 "$CONTAINER_ID" bash "$container_script" keys "$code" "$container_list"; then
    :
  else
    status=$?
    container_set_failure prebuilt-keys 5 "$status"
    return 5
  fi
  while IFS=$'\t' read -r name version key digest requires; do
    if [[ ! "$name" =~ ^[a-z0-9@._+-]+$ || ! "$version" =~ ^[0-9.]+-[0-9.]+$ || ! "$key" =~ ^[a-f0-9]{64}$ ||
      ! "$digest" =~ ^[a-f0-9]{64}$ || ! "$requires" =~ ^[A-Za-z0-9@._+:=,-]+$ ]]; then
      printf '%s\n' 'MirrorOS build: invalid prebuilt package identity.' >&2
      container_set_failure prebuilt-keys 6 ''
      return 6
    fi
    entries+=("$name $version $key $digest $requires")
    if [[ "$BUILD_NO_CACHE" -eq 0 ]] &&
      prebuilt_cache_valid "$cache/$name/$key" "$name-$version-x86_64.pkg.tar.zst"; then
      printf 'MirrorOS build: reusing prebuilt %s %s.\n' "$name" "$version"
    else
      printf 'MirrorOS build: compiling %s %s.\n' "$name" "$version"
      missing+=("$name")
    fi
  done <<< "$CONTAINER_CAPTURE_OUTPUT"

  if (( ${#missing[@]} )); then
    if container_run_stage prebuilt-build "$PREBUILT_TIMEOUT_BUILD" \
      "${CONTAINER_PODMAN[@]}" exec --user=0:0 "$CONTAINER_ID" bash "$container_script" build "$code" "$container_list" \
      "$container_output" "${missing[@]}"; then
      :
    else
      status=$?
      container_set_failure prebuilt-build 5 "$status"
      return 5
    fi
    if container_run_stage prebuilt-export "$CONTAINER_TIMEOUT_EXPORT" \
      "${CONTAINER_PODMAN[@]}" cp "${CONTAINER_ID}:${container_output}" "$staging"; then
      :
    else
      status=$?
      container_set_failure prebuilt-export 5 "$status"
      return 5
    fi
  fi

  if ! (umask 022 && mkdir -p -- "$destination"); then
    container_set_failure prebuilt-placement 5 ''
    return 5
  fi
  for entry in "${entries[@]}"; do
    read -r name version key digest requires <<< "$entry"
    file="$name-$version-x86_64.pkg.tar.zst"
    if [[ " ${missing[*]} " == *" $name "* ]] && ! prebuilt_cache_store "$cache/$name/$key" "$staging/$file"; then
      printf 'MirrorOS build: could not store the prebuilt package %s.\n' "$name" >&2
      container_set_failure prebuilt-placement 5 ''
      return 5
    fi
    if ! prebuilt_cache_valid "$cache/$name/$key" "$file" ||
      ! install -m 0644 -- "$cache/$name/$key/$file" "$destination/$file"; then
      printf 'MirrorOS build: could not place the prebuilt package %s.\n' "$name" >&2
      container_set_failure prebuilt-placement 5 ''
      return 5
    fi
    read -r sum _ < "$cache/$name/$key/SHA256SUMS"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$version" "$file" "$sum" "$digest" "$requires"
  done > "$destination/prebuilt.tsv" || return "$?"
  chmod 0644 -- "$destination/prebuilt.tsv" || return 5
  # shellcheck disable=SC2034 # Consumed by publication.sh metadata collection.
  PREBUILT_MANIFEST_PATH="$destination/prebuilt.tsv"
}
