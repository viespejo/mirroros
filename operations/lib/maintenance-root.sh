#!/usr/bin/bash

# Read the shipped boot layout without parsing or changing its configuration.
maintenance_boot_layout() {
  local root="$1" mode="$2" systemd_boot=false limine=false marker loader_status
  for marker in /boot/loader/loader.conf /boot/loader/entries/mirroros.conf; do
    if [[ -e "$root$marker" || -L "$root$marker" ]]; then systemd_boot=true; fi
  done
  for marker in /etc/default/limine /boot/limine.conf; do
    if [[ -e "$root$marker" || -L "$root$marker" ]]; then limine=true; fi
  done
  if [[ "$mode" == plan && "$systemd_boot" == false && -z "$root" ]]; then
    loader_status=$(LC_ALL=C bootctl status --no-pager 2>/dev/null) || :
    if awk '
      /^Current Boot Loader:/ { current=1; next }
      current && NF == 0 { current=0 }
      current && $1 == "Product:" && $2 == "systemd-boot" { found=1 }
      END { exit !found }' <<< "$loader_status"; then systemd_boot=true; fi
  fi
  if [[ "$systemd_boot" == true && "$limine" == true ]]; then printf '%s\n' ambiguous; return; fi
  if [[ "$mode" == apply ]] && ! mountpoint -q -- "$root/boot"; then printf '%s\n' unknown; return; fi
  if [[ "$systemd_boot" == true ]]; then
    if [[ "$mode" == plan ]] || { [[ -f "$root/boot/loader/loader.conf" ]] &&
      maintenance_trusted_path "$root/boot/loader/loader.conf"; }; then printf '%s\n' systemd-boot; return; fi
  elif [[ "$limine" == true && -f "$root/etc/default/limine" && ! -L "$root/etc/default/limine" ]]; then
    if [[ "$mode" == plan ]] || { [[ -f "$root/boot/limine.conf" ]] &&
      maintenance_trusted_path "$root/etc/default/limine" && maintenance_trusted_path "$root/boot/limine.conf"; }; then
      printf '%s\n' limine; return
    fi
  fi
  printf '%s\n' unknown
}

# Callers supply a trusted installation root and serialize revision changes.
maintenance_valid_revision() {
  [[ "$1" =~ ^([0-9a-f]{40}|(legacy|installer)-[a-zA-Z0-9]{10})$ ]]
}

maintenance_revision_commit() {
  [[ -f "$1" && ! -L "$1" ]] || return 1
  jq -ers 'select(length == 1) | .[0] | select(.dirty == false) |
    .commit | strings | select(test("^[0-9a-f]{40}$"))' -- "$1"
}

maintenance_copy_configure_payload() {
  local source="$1" destination="$2" path
  for path in operations/configure operations/lib/lifecycle-discovery.sh operations/lib/timing.sh; do
    [[ -f "$source/$path" && ! -L "$source/$path" ]] || return 1
  done
  [[ -d "$source/capabilities" && ! -L "$source/capabilities" ]] || return 1
  install -d -m 0755 -- "$destination/operations/lib" &&
    install -m 0755 -- "$source/operations/configure" "$destination/operations/configure" &&
    install -m 0644 -- "$source/operations/lib/lifecycle-discovery.sh" "$source/operations/lib/timing.sh" "$destination/operations/lib/" &&
    cp -R -- "$source/capabilities" "$destination/" || return 1
  if [[ -e "$source/operations/maintenance" || -L "$source/operations/maintenance" ]]; then
    [[ -f "$source/operations/maintenance" && ! -L "$source/operations/maintenance" &&
      -d "$source/operations/lib/maintenance" && ! -L "$source/operations/lib/maintenance" ]] || return 1
    [[ -f "$source/operations/lib/maintenance-root.sh" && ! -L "$source/operations/lib/maintenance-root.sh" ]] || return 1
    install -m 0755 -- "$source/operations/maintenance" "$destination/operations/maintenance" &&
      install -m 0644 -- "$source/operations/lib/maintenance-root.sh" "$destination/operations/lib/" &&
      cp -R -- "$source/operations/lib/maintenance" "$destination/operations/lib/" || return 1
  fi
  if [[ -f "$source/identity.json" && ! -L "$source/identity.json" ]]; then
    install -m 0644 -- "$source/identity.json" "$destination/identity.json" || return 1
  fi
  find "$destination" -type d -exec chmod 0755 {} + &&
    find "$destination" -type f ! -perm /111 -exec chmod 0644 {} + &&
    find "$destination" -type f -perm /111 -exec chmod 0755 {} + &&
    chown -R 0:0 -- "$destination"
}

maintenance_stage_configure() (
  local base="$1" source="$2" fallback="$3" stage revision revision_path
  [[ "$fallback" == installer || "$fallback" == legacy ]] || return 1
  [[ ! -L "$base/revisions" ]] || return 1
  install -d -m 0755 -- "$base/revisions" || return 1
  stage="$(mktemp -d -- "$base/revisions/.stage.XXXXXXXXXX")" || return 1
  trap 'rm -rf -- "$stage"' EXIT
  mkdir -- "$stage/payload" && maintenance_copy_configure_payload "$source" "$stage/payload" || return 1
  if [[ "$fallback" == legacy ]]; then
    revision="$(maintenance_revision_commit "$stage/payload/identity.json" 2>/dev/null)" || revision=''
  else
    revision="${4:-}"
    [[ -z "$revision" || "$revision" =~ ^[0-9a-f]{40}$ ]] || return 1
    [[ -f "$stage/payload/identity.json" ]] || return 1
  fi
  revision="${revision:-$fallback-${stage##*.}}"
  maintenance_valid_revision "$revision" || return 1
  revision_path="$base/revisions/$revision"
  [[ ! -e "$revision_path" && ! -L "$revision_path" ]] || return 1
  mv -T -- "$stage/payload" "$revision_path" || return 1
  printf '%s\n' "$revision"
)

maintenance_replace_link() (
  local link_target="$1" link="$2" stage
  [[ ! -e "$link" || -L "$link" ]] || return 1
  stage="$(mktemp -d -- "${link%/*}/.link.XXXXXXXXXX")" || return 1
  trap 'rm -rf -- "$stage"' EXIT
  ln -s -- "$link_target" "$stage/link" && chown -h 0:0 -- "$stage/link" && mv -Tf -- "$stage/link" "$link"
)

maintenance_activate_revision() {
  local base="$1" revision="$2" path
  maintenance_valid_revision "$revision" || return 1
  path="$base/revisions/$revision"
  [[ -d "$path" && ! -L "$path" && -x "$path/operations/configure" ]] || return 1
  maintenance_replace_link "revisions/$revision" "$base/current"
}

maintenance_install_configure_launcher() {
  maintenance_replace_link /usr/local/lib/mirroros/current/operations/configure "${1%/}/usr/local/bin/mirroros-configure"
}

maintenance_migrate_legacy_configure() {
  local root="${1%/}" base launcher revision
  base="$root/usr/local/lib/mirroros"
  launcher="$root/usr/local/bin/mirroros-configure"
  [[ ! -e "$base/current" && ! -L "$base/current" && -L "$launcher" ]] || return 1
  [[ "$(readlink -- "$launcher")" == /usr/local/lib/mirroros/operations/configure ]] || return 1
  [[ ! -L "$base/operations" && ! -L "$base/operations/lib" ]] || return 1
  revision="$(maintenance_stage_configure "$base" "$base" legacy)" || return 1
  if ! "$base/revisions/$revision/operations/configure" --help >&2 ||
    ! maintenance_activate_revision "$base" "$revision"; then
    rm -rf -- "$base/revisions/$revision"
    return 1
  fi
  if ! maintenance_install_configure_launcher "$root"; then
    rm -f -- "$base/current"
    rm -rf -- "$base/revisions/$revision"
    return 1
  fi
  # The launcher switch commits migration. A cleanup error does not undo that switch.
  if ! rm -f -- "$base/operations/configure" "$base/operations/lib/lifecycle-discovery.sh" "$base/operations/lib/timing.sh" \
    "$base/identity.json" || ! rm -rf -- "$base/capabilities"; then
    printf '%s\n' 'MirrorOS: legacy configure migrated, but old payload cleanup was incomplete.' >&2
  fi
  printf '%s\n' "$revision"
}

maintenance_configure_and_activate() {
  local base="$1" revision="$2"
  shift 2
  maintenance_valid_revision "$revision" && [[ -d "$base/revisions/$revision" && ! -L "$base/revisions/$revision" ]] || return 6
  "$base/revisions/$revision/operations/configure" "$@" || return "$?"
  maintenance_activate_revision "$base" "$revision" || return 6
}

# Call after successful activation and under the same lock. Print retired IDs for the attempt record.
maintenance_prune_revisions() {
  local base="$1" active="$2" previous="$3" protected directory revision
  shift 3
  maintenance_valid_revision "$active" && [[ "$(readlink -- "$base/current")" == "revisions/$active" ]] || return 1
  [[ -z "$previous" ]] || maintenance_valid_revision "$previous" || return 1
  for protected in "$@"; do maintenance_valid_revision "$protected" || return 1; done
  for directory in "$base/revisions/"*; do
    [[ -d "$directory" && ! -L "$directory" ]] || continue
    revision="${directory##*/}"
    maintenance_valid_revision "$revision" || continue
    [[ "$revision" != "$active" && "$revision" != "$previous" ]] || continue
    for protected in "$@"; do [[ "$revision" != "$protected" ]] || continue 2; done
    rm -rf -- "$directory" || return 1
    printf '%s\n' "$revision"
  done
}

maintenance_limine_recipe_hash() (
  local builder="$1" path sum identity=$'mirroros-limine-package-set-v1\n'
  for path in arch-image-signature.conf aur/limine-tools.json \
    aur/limine-mkinitcpio-hook.verification-metadata.xml aur/limine-snapper-sync.verification-metadata.xml \
    build-documents.mjs lib/aur-build.sh lib/build-documents-core.mjs lib/container.sh; do
    [[ -s "$builder/$path" && ! -L "$builder/$path" ]] || return 1
    sum=$(maintenance_digest "$builder/$path") || return 1
    identity+="$sum  $path"$'\n'
  done
  sum=$(printf '%s' "$identity" | sha256sum) || return 1
  printf '%s\n' "${sum%% *}"
)

maintenance_limine_import() {
  local plan="$1" private="$2" builder="$3" candidate="$4" resume="$5" action directory digest recipe manifest file name version sha
  local store="$private/limine"
  action=$(jq -c '.actions[] | select(.kind == "limine-update")' -- "$plan") || return 1
  [[ -n "$action" ]] || return 0
  directory=$(jq -er .directory <<< "$action") && digest=$(jq -er .manifest_sha256 <<< "$action") &&
    recipe=$(maintenance_limine_recipe_hash "$builder") || return 1
  [[ "$recipe" == "$(jq -er .recipe_sha256 <<< "$action")" ]] || return 1
  manifest="$store/packages.json"
  if [[ "$resume" == false ]]; then
    mkdir -m 0700 -- "$store" && maintenance_import "$directory/packages.json" "$manifest" 1048576 || return 1
  fi
  [[ -f "$manifest" && ! -L "$manifest" && "$(maintenance_digest "$manifest")" == "$digest" ]] || return 1
  jq -ser --arg revision "$candidate" --arg recipe "$recipe" --argjson action "$action" \
    --slurpfile pins "$builder/aur/limine-tools.json" '
    def hash: type == "string" and test("\\A[0-9a-f]{64}\\z");
    select(length == 1) | .[0] | select(keys == ["package_set","packages","schema_version"] and .schema_version == 1) |
    select(.package_set | keys == ["provenance","recipe_sha256","revision","schema_version"] and .schema_version == 1 and
      .revision == $revision and .recipe_sha256 == $recipe and
      (.provenance | keys == ["builder","image_digest"] and .builder == "rootless-podman" and
        (.image_digest | type == "string" and test("\\Asha256:[0-9a-f]{64}\\z")))) |
    select(($pins | length == 1) and ($pins[0] | .schema_version == 1 and .package_set_version == 1) and
      (.packages | map({name,version})) == $action.packages and
      (.packages | map({name,aur_commit,upstream_commit})) == $pins[0].packages and
      (.packages | map(.file) | unique | length) == 2 and
      all(.packages[]; .name as $name | keys == ["aur_commit","file","name","sha256","upstream_commit","version"] and
        (.file | type == "string" and startswith($name + "-") and test("\\A[A-Za-z0-9@._+-]+\\.pkg\\.tar\\.zst\\z")) and
        (.sha256 | hash))) | .packages[] | [.file,.name,.version,.sha256] | @tsv
  ' -- "$manifest" > "$private/limine.tsv" || return 1
  while IFS=$'\t' read -r file name version sha; do
    if [[ "$resume" == false ]]; then
      maintenance_import "$directory/$file" "$store/$file" 134217728 || return 1
    fi
    [[ -f "$store/$file" && ! -L "$store/$file" && "$(maintenance_digest "$store/$file")" == "$sha" ]] &&
      [[ "$(pacman -Qp -- "$store/$file")" == "$name $version" ]] || return 1
  done < "$private/limine.tsv"
}

maintenance_limine_install() {
  local private="$1" file name version sha
  local -a archives=()
  [[ -f "$private/limine.tsv" ]] || return 6
  while IFS=$'\t' read -r file name version sha; do
    [[ "$(maintenance_digest "$private/limine/$file")" == "$sha" ]] || return 6
    archives+=("$private/limine/$file")
  done < "$private/limine.tsv"
  [[ "${#archives[@]}" -eq 2 ]] || return 6
  pacman -U -- "${archives[@]}" || return 5
}
