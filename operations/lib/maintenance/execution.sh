#!/usr/bin/bash

maintenance_run_id() {
  [[ "$1" =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]]
}

maintenance_atomic_json() (
  local target="$1" temporary
  temporary=$(mktemp -- "${target%/*}/.json.XXXXXXXXXX") || return 1
  trap 'rm -f -- "$temporary"' EXIT
  head -c 4194305 > "$temporary" && jq -es 'length == 1 and (.[0] | type == "object")' -- "$temporary" >/dev/null &&
    chmod 0644 -- "$temporary" && sync -d -- "$temporary" &&
    mv -Tf -- "$temporary" "$target" && sync -f -- "${target%/*}"
)

maintenance_publish_summary() {
  local phase="$1" code="$2" retry="$3" detail="$4"
  jq -n --arg run "$run" --arg candidate "$candidate" --arg revision "$revision" --arg phase "$phase" \
    --argjson status "$code" --arg step "$step" --argjson closed "$index" --argjson retry "$retry" \
    --arg detail "$detail" --slurpfile plan "$plan" '
      {schema_version:1, run_id:$run, candidate:$candidate, active_revision:($revision | select(length > 0) // null),
       phase:$phase, status:$status, step:$step, completed:($plan[0].actions[:$closed] | map(.kind)),
       pending:($plan[0].actions[$closed:] | map(.kind)), safe_retry:$retry, detail:$detail,
       evidence:["private/plan.json","private/commands.log"]}' | maintenance_atomic_json "$summary"
}

maintenance_publish_state() {
  local phase="$1" previous
  previous=$(jq -r '.previous_success // empty' -- "$state" 2>/dev/null) || previous=''
  if [[ "$activation_from" != "$revision" && -n "$activation_from" ]]; then previous="$activation_from"; fi
  jq --argjson iso "$iso" --arg previous "$previous" --arg phase "$phase" '
    . + {iso:$iso, previous_success:($previous | select(length > 0) // null),
      verification:(if $phase == "success" then "verified" elif $phase == "pending" then "pending" else "not-complete" end)}
  ' -- "$summary" | maintenance_atomic_json "$state"
}

maintenance_close() {
  maintenance_publish_summary "$@" && maintenance_publish_state "$1"
}

maintenance_current() {
  local link identity
  revision='' commit='' exact=false legacy=false identity=null
  if [[ -L "$base/current" ]]; then
    link=$(readlink -- "$base/current") && [[ "$link" == revisions/* ]] || return 6
    revision="${link#revisions/}"
    maintenance_valid_revision "$revision" && [[ -d "$base/$link" && ! -L "$base/$link" ]] || return 6
    identity="$base/$link/identity.json"
    if [[ "$revision" =~ ^[0-9a-f]{40}$ ]]; then commit="$revision" exact=true; fi
  elif [[ ! -e "$base/current" && -x "$base/operations/configure" ]]; then
    legacy=true identity="$base/identity.json"
    if commit=$(maintenance_revision_commit "$identity" 2>/dev/null); then exact=true; fi
  else
    return 6
  fi
  if [[ -z "$commit" && -f "$identity" && ! -L "$identity" ]]; then
    commit=$(jq -r '.commit // empty' -- "$identity") || return 6
  fi
  iso=null
  if [[ -f "$state" ]]; then iso=$(jq -c '.iso' -- "$state") || return 6; fi
  if [[ "$iso" == null && -f "$identity" && ! -L "$identity" ]]; then iso=$(jq -c . -- "$identity") || return 6; fi
}

maintenance_baseline() {
  local recorded=null
  if [[ -f "$state" ]]; then recorded=$(jq -c . -- "$state") || return 6; fi
  if [[ "$legacy" == true ]] && ! maintenance_trusted_path "$base/operations/configure"; then return 6; fi
  jq -e --arg rev "$revision" --arg commit "$commit" --argjson exact "$exact" --argjson legacy "$legacy" \
    --argjson iso "$iso" --argjson state "$recorded" '
    (.active.revision // "") == $rev and (.active.commit // "") == $commit and
    .active.exact == $exact and .active.legacy == $legacy and .iso == $iso and .state == $state
  ' -- "$plan" >/dev/null
}

maintenance_boot_layout_bound() {
  local expected observed
  expected=$(jq -r '.boot_layout // (if any(.actions[]; .kind == "limine-update") then "limine" else empty end)' -- "$plan") || return 1
  [[ -n "$expected" ]] || return 0
  observed=$(maintenance_boot_layout "$root" apply) || return 1
  if [[ "$observed" != "$expected" ]]; then
    printf 'Maintenance boot layout does not match the plan (expected %s, observed %s).\n' "$expected" "$observed" >&2
    return 1
  fi
}

maintenance_arch() {
  local expected="$private/arch.expected" found="$private/arch.found" name installed target
  jq -r '.arch.updates[] | [.name,.installed,.candidate] | @tsv' -- "$plan" > "$private/arch.versions" || return 6
  while IFS=$'\t' read -r name installed target; do
    [[ "$(pacman -Q -- "$name")" == "$name $installed" ]] || return 2
  done < "$private/arch.versions"
  # Synchronize once, then compare the resolved full upgrade before allowing an installation.
  pacman -Sy || return 5
  cut -f 1,3 -- "$private/arch.versions" | tr '\t' ' ' | sort > "$expected" || return 6
  pacman -Sup --print-format '%n %v' > "$found" || return 5
  sort -o "$found" "$found" && cmp -s -- "$expected" "$found" || return 2
  if [[ -s "$expected" ]]; then
    pacman -Su || return 5
    while IFS=$'\t' read -r name installed target; do
      [[ "$(pacman -Q -- "$name")" == "$name $target" ]] || return 5
    done < "$private/arch.versions"
  fi
}

maintenance_arch_additions() (
  local workspace db baseline name installed target repo
  set -o pipefail
  export LC_ALL=C
  workspace=$(mktemp -d -- "$private/arch-additions.XXXXXXXXXX") || return 6
  db=$(pacman-conf DBPath) && [[ "$db" == /* && "$db" != *$'\n'* ]] || return 6
  jq -er '.arch.updates[] | [.name,.installed,.candidate] | @tsv' -- "$plan" > "$workspace/versions" &&
    jq -er '.arch.additions[] | [.repo,.name,.candidate] | @tsv' -- "$plan" > "$workspace/additions" &&
    jq -er '.arch | [.updates[], .additions[]] | {packages:.}' -- "$plan" > "$workspace/targets.json" || return 6
  pacman -Sy || return 5
  baseline=$(maintenance_hyprlock_db_digest "$db") || return 2
  while IFS=$'\t' read -r name installed target; do
    [[ "$(pacman -Q -- "$name")" == "$name $installed" ]] || return 2
  done < "$workspace/versions"
  pacman -Qq > "$workspace/installed" || return 2
  pacman -Qqe | sort > "$workspace/explicit" || return 2
  pacman -Sup --print-format '%r %n %v' > "$workspace/resolved" || return 2
  while IFS=$'\t' read -r repo name target; do
    ! grep -Fxq -- "$name" "$workspace/installed" &&
      grep -Fxq -- "$repo $name $target" "$workspace/resolved" || return 2
  done < "$workspace/additions"
  jq -er '.packages[] | "\(.name) \(.candidate)"' -- "$workspace/targets.json" | sort > "$workspace/expected" || return 6
  cut -d ' ' -f 2- -- "$workspace/resolved" | sort | cmp -s -- "$workspace/expected" - || return 2
  maintenance_hyprlock_guard "$workspace" "$db" "$baseline" "$workspace/targets.json" || return 6
  pacman-conf | awk -v hooks="$workspace/hooks" '
    { print }
    $0 == "[options]" { seen++; print "HookDir = " hooks }
    END { if (seen != 1) exit 1 }
  ' > "$workspace/pacman.conf" || return 6
  [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] || return 2
  pacman --config "$workspace/pacman.conf" -Su || return 5
  if [[ ! -f "$workspace/guard-passed" ]]; then
    [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] && return 3
    return 5
  fi
  while read -r name target; do
    [[ "$(pacman -Q -- "$name")" == "$name $target" ]] || return 5
  done < "$workspace/expected"
  pacman -Qqe | sort | cmp -s -- "$workspace/explicit" - || return 5
  maintenance_verify_arch_additions || return 5
)

maintenance_verify_arch_additions() {
  local additions name version
  additions=$(jq -r '.actions[] | select(.kind == "arch-upgrade-additions") | .additions[] | [.name,.candidate] | @tsv' -- "$plan") || return 4
  if [[ -n "$additions" ]]; then
    while IFS=$'\t' read -r name version; do
      [[ "$(pacman -Q -- "$name")" == "$name $version" && "$(pacman -Qqd -- "$name")" == "$name" ]] || return 4
    done <<< "$additions"
  fi
}

maintenance_hyprlock_context() (
  local recipe='capabilities/desktop/lock/hyprlock/PKGBUILD' identity version
  jq -e --arg recipe "$recipe" '
    [.packages[] | select(.name == "hyprlock-mirroros")] | length == 1 and
    (.[0] | .owner == "capabilities/desktop/lock" and .source == $recipe and .action == "configure" and
      (.identity | sort) == ["capabilities/desktop/lock/apply","capabilities/desktop/lock/build-hyprlock","capabilities/desktop/lock/hyprlock"])
  ' -- "$registry" >/dev/null || return 1
  maintenance_verify_candidate "$configure_tree" "$private/hyprlock.recipe-tree" &&
    [[ -s "$private/hyprlock.recipe-tree" && -f "$configure_tree/$recipe" && ! -L "$configure_tree/$recipe" ]] || return 1
  identity=$(maintenance_digest "$private/hyprlock.recipe-tree") || return 1
  version=$(jq -eRrs '
    def literal($key): [split("\n")[] | match("^" + $key + "=[\u0027\u0022]?([a-zA-Z0-9_.+]+)[\u0027\u0022]?$") | .captures[0].string];
    literal("pkgver") as $ver | literal("pkgrel") as $rel | literal("epoch") as $epoch |
    select(($ver | length) == 1 and ($rel | length) == 1 and ($epoch | length) <= 1) |
    (if $epoch == [] then "" else $epoch[0] + ":" end) + $ver[0] + "-" + $rel[0]
  ' -- "$configure_tree/$recipe") || return 1
  jq -e --arg candidate "$candidate" --arg identity "$identity" --arg version "$version" '
    {candidate:$candidate,registry_identity:$identity,version:$version,updates:.arch.updates}
  ' -- "$plan"
)

maintenance_hyprlock_guard() {
  local workspace="$1" db="$2" baseline="$3" action="$4" hook
  mkdir -- "$workspace/hooks" || return 1
  jq -er '.packages[].name' -- "$action" > "$workspace/targets" &&
    sort -o "$workspace/targets" -- "$workspace/targets" || return 1
  # The command substitution is evaluated by the generated hook, not the runner.
  # shellcheck disable=SC2016
  {
    printf '#!/usr/bin/bash\nset -euo pipefail\nexport PATH=/usr/bin LC_ALL=C\n' &&
      declare -f maintenance_hyprlock_db_digest maintenance_hyprlock_db_lock &&
      printf '[[ "$(maintenance_hyprlock_db_digest %q locked)" == %q ]]\n' "$db" "$baseline" &&
      printf 'sort | cmp -s -- %q -\n' "$workspace/targets" &&
      printf 'touch -- %q\n' "$workspace/guard-passed"
  } > "$workspace/check-transaction" || return 1
  hook="$workspace/hooks/00-mirroros-${workspace##*/}.hook"
  printf '%s\n' '[Trigger]' 'Operation = Install' 'Operation = Upgrade' \
    'Type = Package' 'Target = *' '[Action]' 'When = PreTransaction' 'AbortOnFail' 'NeedsTargets' \
    "Exec = /usr/bin/bash $workspace/check-transaction" > "$hook" &&
    printf '%s\n' '[Trigger]' 'Operation = Remove' 'Type = Package' 'Target = *' \
      '[Action]' 'When = PreTransaction' 'AbortOnFail' 'Exec = /usr/bin/false' \
      > "$workspace/hooks/00-mirroros-no-removals-${workspace##*/}.hook"
}

maintenance_hyprlock_attended() {
  [[ -t 0 && -t 1 ]]
}

maintenance_hyprlock_arch() (
  local action="$private/hyprlock.action.json" context="$private/hyprlock.context.json"
  local directory approved workspace db baseline file repo inventory rows status=0
  local -a archives=()
  set -o pipefail
  maintenance_hyprlock_attended || return 2
  directory=$(jq -er --argjson index "$index" '.actions[$index].directory' -- "$plan") &&
    jq -e --argjson index "$index" '.actions[$index] | del(.directory) | .candidate = $candidate' \
      --arg candidate "$candidate" -- "$plan" > "$action" && approved=$(maintenance_digest "$action") || return 6
  maintenance_hyprlock_context > "$context" 2>> "$private/commands.log" || return 2
  workspace=$(maintenance_hyprlock_prepare "$action" "$approved" "$directory" "$private" "$context" 2>> "$private/commands.log") &&
    maintenance_hyprlock_verify "$action" "$approved" "$workspace/expected.json" "$workspace/archives" "$workspace" \
      >> "$private/commands.log" 2>&1 || return 2
  db=$(<"$workspace/live-db") baseline=$(<"$workspace/db.sha256")
  [[ "$db" == /* && "$baseline" =~ ^[0-9a-f]{64}$ && -f "$db/sync/core.db" ]] || return 2
  maintenance_hyprlock_guard "$workspace" "$db" "$baseline" "$action" || return 6
  # Preserve configured options and hooks, but do not expose any repository as a source of targets.
  pacman-conf | awk -v hooks="$workspace/hooks" '
    /^\[/ { options = ($0 == "[options]"); if (options) seen++ }
    options { print; if ($0 == "[options]") print "HookDir = " hooks }
    END { if (seen != 1) exit 1; print "[core]\nUsage = Sync" }
  ' > "$workspace/transaction.conf" || return 6
  rows=$(jq -er '.packages[] | [.file, (.repo // "")] | @tsv' -- "$action") || return 6
  while IFS=$'\t' read -r file repo; do
    archives+=("$workspace/archives/$file")
    if [[ -n "$repo" ]]; then
      cp -- "$workspace/signatures/$file.sig" "$workspace/archives/$file.sig" || return 6
    fi
  done <<< "$rows"
  [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] || return 2
  pacman --dbpath "$db" -Qqe | sort > "$workspace/explicit.before" || return 6
  [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] || return 2
  pactrans --config="$workspace/transaction.conf" --dbpath="$db" --root=/ \
    --resolve-conflicts=none --resolve-replacements=none --skip-unresolvable=no \
    --import-pgp-keys=no --install-ignored-packages=no --delete-corrupt-files=no --use-first-provider=no \
    --file "${archives[@]}" || status=$?
  (( status == 0 )) || return 5
  if [[ ! -f "$workspace/guard-passed" ]]; then
    [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] && return 3
    return 5
  fi
  inventory=$(pacman --dbpath "$db" -Q | sort) || return 5
  jq -er --slurpfile action "$action" '
    . + ($action[0].packages | map({key:.name,value:.version}) | from_entries) |
    to_entries[] | "\(.key) \(.value)"
  ' -- "$workspace/installed.json" | sort | cmp -s - <(printf '%s\n' "$inventory") || return 5
  pacman --dbpath "$db" -Qqe | sort | cmp -s -- "$workspace/explicit.before" - || return 5
  jq -e '.packages[] | select(.name == "hyprlock-mirroros")' -- "$action" > "$private/hyprlock-installed.json" || return 6
)

maintenance_hyprlock_additions_config() {
  local workspace="$1" action="$2" repos
  repos=$(jq -er '[.sync[].repo] | join(" ")' -- "$action") || return 1
  awk -v work="$workspace" -v repos="$repos" '
    BEGIN { count = split(repos, wanted, " "); for (i = 1; i <= count; i++) allowed[wanted[i]] = 1 }
    /^\[/ {
      section = substr($0, 2, length($0) - 2)
      if (section == "options") { options++; print; print "HookDir = " work "/hooks\nCacheDir = " work "/cache" }
      else if (section in allowed) {
        seen[section]++; print; print "Usage = Install\nServer = file://" work "/served/" section
      }
      next
    }
    section == "options" && !/^CacheDir[[:space:]]*=/ { print }
    (section in allowed) && /^SigLevel[[:space:]]*=/ { print }
    END { if (options != 1) exit 1; for (repo in allowed) if (seen[repo] != 1) exit 1 }
  '
}

maintenance_hyprlock_additions_postcheck() (
  local action="$1" db="$2" workspace="$3" additions
  set -o pipefail
  export LC_ALL=C
  jq -er '.packages[] | "\(.name) \(.version)"' -- "$action" > "$workspace/versions" || return 1
  awk '{ version[$1] = $2 } END { for (name in version) print name, version[name] }' \
    "$workspace/inventory.before" "$workspace/versions" | sort > "$workspace/inventory.expected" || return 1
  pacman --dbpath "$db" -Q | sort | cmp -s -- "$workspace/inventory.expected" - || return 1
  pacman --dbpath "$db" -Qqe | sort | cmp -s -- "$workspace/explicit.before" - || return 1
  additions=$(jq -er '.packages[] | select(.installed == null) | .name' -- "$action" | sort) || return 1
  local -a names
  mapfile -t names <<< "$additions"
  pacman --dbpath "$db" -Qqd -- "${names[@]}" | sort | cmp -s -- - <(printf '%s\n' "$additions") || return 1
  pacman --dbpath "$db" -Dk
)

maintenance_hyprlock_additions_namespace() (
  local action="$1" db="$2" workspace="$3" snapshot="$4" baseline inventory_sha explicit_sha status=0
  shift 4
  set -o pipefail
  export LC_ALL=C
  [[ "$(findmnt -n -o PROPAGATION /)" == private ]] || return 6
  mount --bind "$snapshot/sync" "$db/sync" && mount -o remount,bind,ro "$db/sync" || return 6
  [[ ",$(findmnt -n -o VFS-OPTIONS --mountpoint "$db/sync")," == *,ro,* ]] || return 6
  baseline=$(maintenance_hyprlock_db_digest "$snapshot") || return 6
  [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] || return 2
  pacman --dbpath "$db" -Q | sort > "$workspace/inventory.before" &&
    pacman --dbpath "$db" -Qqe | sort > "$workspace/explicit.before" || return 6
  inventory_sha=$(maintenance_digest "$workspace/inventory.before") &&
    explicit_sha=$(maintenance_digest "$workspace/explicit.before") || return 6
  jq -e --arg inventory "$inventory_sha" --arg explicit "$explicit_sha" '
    .inventory_sha256 == $inventory and .explicit_sha256 == $explicit
  ' -- "$action" >/dev/null || return 2
  [[ ! -e "$workspace/guard-passed" && ! -L "$workspace/guard-passed" ]] || return 6
  maintenance_hyprlock_guard "$workspace" "$db" "$baseline" "$action" || return 6
  jq -er '.packages[] | "\(.name) \(.version)"' -- "$action" | sort > "$workspace/targets.versions" || return 6
  pacman --config "$workspace/transaction.conf" --dbpath "$db" -Up --print-format '%n %v' -- "$@" |
    sort | cmp -s -- "$workspace/targets.versions" - || return 2
  [[ "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]] || return 2
  pacman --config "$workspace/transaction.conf" --dbpath "$db" -U -- "$@" || status=$?
  if [[ ! -f "$workspace/guard-passed" && "$(maintenance_hyprlock_db_digest "$db")" == "$baseline" ]]; then
    if (( status == 0 )); then return 3; fi
    return 5
  fi
  (( status == 0 )) && [[ -f "$workspace/guard-passed" ]] &&
    maintenance_hyprlock_additions_postcheck "$action" "$db" "$workspace" || return 5
)

# The caller must supply a protected independent resolution and the snapshot it used.
maintenance_hyprlock_additions_commit() (
  local action="$1" approved="$2" expected="$3" bundle="$4" workspace="$5" snapshot="$6" db="$7"
  local rows sync file name version repo sum installed path configured_db
  local -a targets=()
  set -o pipefail
  umask 077
  export LC_ALL=C
  maintenance_hyprlock_attended || return 2
  [[ "$workspace" =~ ^/[a-zA-Z0-9._/-]+$ && "$workspace" != *//* ]] || return 6
  for path in "$action" "$expected" "$bundle" "$workspace" "$snapshot" "$db"; do
    maintenance_trusted_path "$path" || return 6
  done
  configured_db=$(pacman-conf DBPath) && [[ "$db" == "${configured_db%/}" && "$db" == /* &&
    "$(pacman-conf RootDir)" == / ]] || return 2
  maintenance_hyprlock_additions_verify_archives "$action" "$approved" "$expected" "$bundle" "$workspace" || return 2
  sync=$(jq -er '.sync[] | [.repo,.sha256] | @tsv' -- "$action") || return 6
  mkdir -- "$workspace/transaction-archives" "$workspace/cache" "$workspace/served" || return 6
  while IFS=$'\t' read -r repo sum; do
    [[ "$(maintenance_digest "$snapshot/sync/$repo.db")" == "$sum" ]] || return 2
    mkdir -- "$workspace/served/$repo" || return 6
  done <<< "$sync"
  local -a sync_files=("$snapshot/sync/"*)
  [[ ${#sync_files[@]} == "$(jq -r '.sync | length' -- "$action")" ]] || return 2
  pacman-conf | maintenance_hyprlock_additions_config "$workspace" "$action" > "$workspace/transaction.conf" || return 6
  rows=$(jq -er '.packages[] | [.file,.name,.version,(.repo // "-"),.sha256,(.installed // "-")] | @tsv' -- "$action") || return 6
  while IFS=$'\t' read -r file name version repo sum installed; do
    path="$workspace/transaction-archives/$file"
    if [[ "$installed" == - ]]; then path="$workspace/cache/$file"; fi
    cp --reflink=auto -- "$bundle/$file" "$path" && [[ "$(maintenance_digest "$path")" == "$sum" ]] || return 6
    if [[ "$repo" != - ]]; then
      maintenance_hyprlock_sync_signature "$bundle" "$repo" "$name" "$version" "$file" "$sum" > "$path.sig" &&
        [[ -s "$path.sig" ]] || return 6
    fi
    if [[ "$installed" == - ]]; then
      ln -- "$path" "$path.sig" "$workspace/served/$repo/" || return 6
    else
      targets+=("$path")
    fi
  done <<< "$rows"
  export -f maintenance_hyprlock_additions_namespace maintenance_hyprlock_additions_postcheck \
    maintenance_hyprlock_guard maintenance_hyprlock_db_digest maintenance_hyprlock_db_lock maintenance_digest
  unshare --mount --propagation private -- /usr/bin/bash -c 'maintenance_hyprlock_additions_namespace "$@"' \
    bash "$action" "$db" "$workspace" "$snapshot" "${targets[@]}"
)

maintenance_hyprlock_additions_arch() (
  local action="$private/hyprlock-additions.action.json" context="$private/hyprlock-additions.context.json"
  local source approved workspace status=0
  maintenance_hyprlock_attended || return 2
  source=$(jq -er --argjson index "$index" '.actions[$index].directory' -- "$plan") &&
    jq -e --argjson index "$index" --arg candidate "$candidate" \
      '.actions[$index] | del(.directory) | .candidate = $candidate' -- "$plan" > "$action" &&
    approved=$(maintenance_digest "$action") || return 6
  maintenance_hyprlock_context > "$context" 2>> "$private/commands.log" || return 2
  workspace=$(maintenance_hyprlock_additions_prepare "$action" "$approved" "$source" "$private" "$context" \
    2>> "$private/commands.log") || return 2
  maintenance_hyprlock_additions_commit "$action" "$approved" "$workspace/expected.json" "$workspace/archives" \
    "$workspace" "$workspace/db" "$(<"$workspace/live-db")" || status=$?
  case "$status" in
    0) ;;
    2|3|5|6) return "$status" ;;
    *) return 5 ;;
  esac
  jq -e '.packages[] | select(.name == "hyprlock-mirroros")' -- "$action" > "$private/hyprlock-installed.json" || return 6
)

maintenance_configure_namespace() {
  local sync_dir="$1" db="$2"
  shift 2
  if ! [[ "$(findmnt -n -o PROPAGATION /)" == private ]] ||
    ! mount --bind "$sync_dir" "$db/sync" || ! mount -o remount,bind,ro "$db/sync" ||
    [[ ",$(findmnt -n -o VFS-OPTIONS --mountpoint "$db/sync")," != *,ro,* ]]; then
    printf '%s\n' 'MirrorOS maintenance: could not mount the reviewed configure catalog read-only.' >&2
    return 6
  fi
  MIRROROS_MAINTENANCE_REVIEWED_CATALOG=1 "$@"
}

maintenance_configure_catalog_copy() {
  local source="$1" target="$2" rows repo sum file
  local -a files=("$source"/*)
  rows=$(jq -er '.actions[] | select(.kind == "arch-upgrade-hyprlock-additions") | .sync[] | [.repo,.sha256] | @tsv' -- "$plan") || return 1
  [[ ${#files[@]} -eq $(printf '%s\n' "$rows" | wc -l) ]] || return 1
  install -d -m 0755 -- "$target" || return 1
  while IFS=$'\t' read -r repo sum; do
    [[ "$repo" =~ ^(core|extra|multilib)$ && "$sum" =~ ^[a-f0-9]{64}$ ]] || return 1
    file="$source/$repo.db"
    [[ -f "$file" && ! -e "$target/$repo.db" ]] && maintenance_trusted_path "$file" &&
      [[ "$(maintenance_digest "$file")" == "$sum" ]] && install -m 0644 -- "$file" "$target/$repo.db" &&
      [[ "$(maintenance_digest "$target/$repo.db")" == "$sum" ]] || return 1
  done <<< "$rows"
}

maintenance_configure_catalog_inputs() {
  local workspace source
  local -a workspaces=("$private"/hyprlock-additions.??????????)
  jq -e --arg run "$run" --arg candidate "$candidate" '
    .run_id == $run and .candidate == $candidate and .step == "configure" and
    (.completed | index("arch-upgrade-hyprlock-additions") != null)
  ' -- "$summary" >/dev/null && [[ ${#workspaces[@]} -eq 1 ]] || return 1
  workspace="${workspaces[0]}"
  source="$workspace/db/sync"
  [[ -d "$source" && -f "$workspace/live-db" ]] && maintenance_trusted_path "$source" &&
    maintenance_trusted_path "$workspace/live-db" || return 1
  db=$(pacman-conf DBPath) || return 1
  db="${db%/}"
  [[ "$db" == /* && "$db" == "$(<"$workspace/live-db")" && "$(pacman-conf RootDir)" == / && -d "$db/sync" ]] &&
    maintenance_trusted_path "$db/sync" && maintenance_configure_catalog_copy "$source" "$view/sync"
}

maintenance_configure_catalog() (
  local db view
  shopt -s nullglob dotglob
  view=$(mktemp -d -- "$private/configure-catalog.XXXXXXXXXX") || return 6
  trap 'rm -rf -- "$view"' EXIT
  if ! maintenance_configure_catalog_inputs; then
    printf '%s\n' 'MirrorOS maintenance: the reviewed configure catalog is missing, untrusted, or does not match the approved plan.' >&2
    return 6
  fi
  export -f maintenance_configure_namespace
  unshare --mount --propagation private -- /usr/bin/bash -c 'maintenance_configure_namespace "$@"' \
    bash "$view/sync" "$db" "$@"
)

maintenance_chrome() (
  local installed version hash handoff browser="$configure_tree/capabilities/desktop/browser" file status=0
  IFS=$'\t' read -r installed version hash < <(jq -r '.actions[] | select(.kind == "chrome-update") | [.installed,.version,.sha256] | @tsv' -- "$plan") || return 6
  [[ "$(pacman -Q -- google-chrome)" == "google-chrome $installed" ]] || return 2
  handoff=$(mktemp -d -- "$base/.chrome.XXXXXXXXXX") || return 6
  trap 'rm -rf -- "$handoff"' EXIT
  mkdir -m 0755 -- "$handoff/google-chrome" || return 6
  for file in chrome-update chrome-channel build-chrome google-chrome/{PKGBUILD,eula_text.html,google-chrome-stable.sh}; do
    [[ -f "$browser/$file" && ! -L "$browser/$file" ]] || return 6
    cp --preserve=mode -- "$browser/$file" "$handoff/$file" || return 6
  done
  chmod 0755 -- "$handoff" "$handoff/"{chrome-update,chrome-channel,build-chrome} || return 6
  # Keep the ADR 0032 transaction attended; its own sudo handles only pacman -U.
  runuser -u "$operator" -- "$handoff/chrome-update" --approved "$installed" "$version" "$hash" || status=$?
  case "$status" in 0) ;; 2|3) return "$status" ;; *) return 5 ;; esac
  [[ "$(pacman -Q -- google-chrome)" == "google-chrome $version" ]] || return 5
)

maintenance_verify_packages() {
  local package source record version sum command_line chrome_version info artifact additions
  local -a check
  maintenance_verify_arch_additions || return 4
  while IFS= read -r package; do
    source=$(jq -er --arg name "$package" '.packages[] | select(.name == $name and .action == "configure") | .source' -- "$registry") || return 4
    sum=$(maintenance_digest "$configure_tree/$source") || return 4
    record=$(pacman -Q -- "$package") && [[ "$record" == "$package "* ]] || return 4
    version="${record#* }"
    grep -Fxq -- "$package"$'\t'"$version"$'\t'"$sum" "$output/local-rebuilds.tsv" || return 4
    command_line=$(jq -er --arg name "$package" '.packages[] | select(.name == $name) | .check | @tsv' -- "$registry") || return 4
    IFS=$'\t' read -r -a check <<< "$command_line"
    runuser -u "$operator" -- timeout 30 "${check[@]}" >> "$private/commands.log" 2>&1 || return 4
  done < <(jq -r '.actions[] | select(.kind == "configure") | .packages[]' -- "$plan")
  if [[ -f "$private/hyprlock-installed.json" ]]; then
    version=$(jq -er .version -- "$private/hyprlock-installed.json") || return 4
    [[ "$(pacman -Q -- hyprlock-mirroros)" == "hyprlock-mirroros $version" ]] &&
      runuser -u "$operator" -- timeout 30 pacman -Qk -- hyprlock-mirroros >> "$private/commands.log" 2>&1 || return 4
  fi
  additions=$(jq -r '.actions[] | select(.kind == "arch-upgrade-hyprlock-additions") |
    .packages[] | select(.installed == null) | [.name,.version] | @tsv' -- "$plan") || return 4
  if [[ -n "$additions" ]]; then
    while IFS=$'\t' read -r package version; do
      [[ "$(pacman -Q -- "$package")" == "$package $version" && "$(pacman -Qqd -- "$package")" == "$package" ]] || return 4
    done <<< "$additions"
  fi
  chrome_version=$(jq -r '.actions[] | select(.kind == "chrome-update") | .version' -- "$plan") || return 4
  if [[ -n "$chrome_version" ]]; then
    [[ "$(pacman -Q -- google-chrome)" == "google-chrome $chrome_version" ]] || return 4
    info=$(pacman -Qi -- google-chrome) && grep -Eq '^Packager[[:space:]]*:[[:space:]]*MirrorOS Browser$' <<< "$info" || return 4
    runuser -u "$operator" -- timeout 30 google-chrome-stable --version >> "$private/commands.log" 2>&1 || return 4
  fi
  if [[ -f "$private/limine.tsv" ]]; then
    while IFS=$'\t' read -r artifact package version sum; do
      [[ -n "$artifact" && -n "$sum" && "$(pacman -Q -- "$package")" == "$package $version" ]] &&
        runuser -u "$operator" -- timeout 30 pacman -Qk -- "$package" >> "$private/commands.log" 2>&1 || return 4
    done < "$private/limine.tsv"
  fi
}

maintenance_apply_step() {
  local result recipes
  case "$step" in
    prepare-pacman-contrib)
      ! command -v checkupdates >/dev/null || return 2
      pacman -S --needed pacman-contrib || return 5
      command -v checkupdates >/dev/null || return 5 ;;
    prepare-pacutils)
      ! command -v pactrans >/dev/null && ! pacman -Qq -- pacutils >/dev/null 2>&1 || return 2
      local version preview
      version=$(jq -er --argjson index "$index" '.actions[$index].version' -- "$plan") || return 6
      preview=$(pacman -Sp --needed --print-format '%r/%n %v' -- extra/pacutils) || return 2
      [[ "$preview" == "extra/pacutils $version" ]] || return 2
      pacman -S --needed -- extra/pacutils || return 5
      [[ "$(pacman -Q -- pacutils)" == "pacutils $version" ]] && command -v pactrans >/dev/null || return 5 ;;
    migrate-legacy-configure) revision=$(maintenance_migrate_legacy_configure "$root") || return 5 ;;
    arch-upgrade) maintenance_arch ;;
    arch-upgrade-additions) maintenance_arch_additions ;;
    arch-upgrade-hyprlock) maintenance_hyprlock_arch ;;
    arch-upgrade-hyprlock-additions) maintenance_hyprlock_additions_arch ;;
    chrome-update) maintenance_chrome ;;
    limine-update) maintenance_boot_layout_bound || return 2; maintenance_limine_install "$private" ;;
    configure)
      maintenance_installed_recipe_scope || return 2
      recipes=$(jq -er --argjson index "$index" '.actions[$index].packages | join(" ")' -- "$plan") || return 6
      output=$(mktemp -d -- "$private/configure.XXXXXXXXXX") || return 6
      printf 'Configure evidence: %s\n' "${output##*/}" >> "$private/commands.log" || return 6
      result=0
      if jq -e 'any(.actions[]; .kind == "arch-upgrade-hyprlock-additions")' -- "$plan" >/dev/null; then
        (umask 022; export MIRROROS_MAINTENANCE_RECIPES="$recipes";
          maintenance_configure_catalog "$configure_tree/operations/configure" --user "$operator" --output "$output") >> "$private/commands.log" 2>&1 || result=$?
      else
        (umask 022; MIRROROS_MAINTENANCE_RECIPES="$recipes" "$configure_tree/operations/configure" --user "$operator" --output "$output") >> "$private/commands.log" 2>&1 || result=$?
      fi
      if (( result != 0 )); then
        # A normal configure failure permits a full rerun; an interrupted process does not.
        if (( result == 6 )); then return 6; fi
        if (( result < 128 )); then retry=true; fi
        return 5
      fi
      printf '%s\n' "${output##*/}" > "$private/configure-output" || return 6 ;;
    activate)
      if [[ "$revision" == "$candidate" ]]; then return 0; fi
      activation_from="$revision"
      maintenance_activate_revision "$base" "$candidate" || return 6
      revision="$candidate" ;;
    verify)
      [[ "$(readlink -- "$base/current")" == "revisions/$candidate" &&
        "$(readlink -f -- "$root/usr/local/bin/mirroros-configure")" == "$base/revisions/$candidate/operations/configure" ]] || return 4
      maintenance_verify_packages || return 4
      [[ "$(jq -r .restart -- "$plan")" == none ]] || return 4 ;;
    *) return 6 ;;
  esac
}

maintenance_retain() {
  local file protected=()
  [[ -n "$activation_from" ]] || return 0
  for file in "$logs/"*/summary.json; do
    [[ -f "$file" && "$file" != "$summary" ]] || continue
    if jq -e '.phase | IN("failed","running","pending")' -- "$file" >/dev/null; then
      protected+=("$(jq -er .candidate -- "$file")") || return 1
    fi
  done
  maintenance_prune_revisions "$base" "$revision" "$activation_from" "${protected[@]}" >> "$private/commands.log"
}

maintenance_execute() {
  local count status retry
  count=$(jq -er '.actions | length' -- "$plan") || return 6
  while (( index < count )); do
    step=$(jq -er --argjson index "$index" '.actions[$index].kind' -- "$plan") || return 6
    maintenance_publish_summary running null false 'Step started.' || return 6
    trap 'maintenance_close failed 5 false "Interrupted; reconcile the open step before further changes."; exit 5' INT TERM HUP
    printf 'Step %s started.\n' "$step" >> "$private/commands.log" || return 6
    status=0 retry=false
    maintenance_apply_step || status=$?
    printf 'Step %s returned %s.\n' "$step" "$status" >> "$private/commands.log" || return 6
    if (( status != 0 )); then
      if (( status == 4 )); then
        maintenance_close pending 4 false 'Changes applied; verification remains pending or failed.' || return 6
      elif (( status == 3 )); then
        maintenance_close cancelled 3 false 'Cancelled at the recorded step; earlier completed changes were not rolled back.' || return 6
      else
        maintenance_close failed "$status" "$retry" 'Stopped at the recorded step; inspect the evidence before proceeding.' || return 6
      fi
      return "$status"
    fi
    index=$((index + 1))
    if [[ "$step" == activate ]]; then maintenance_retain || return 6; fi
    if (( index < count )); then maintenance_close running null false 'Step completed.' || return 6; fi
  done
  maintenance_close success 0 false 'Approved actions completed and verified.' || return 6
}

maintenance_installed_recipe_scope() {
  local packages name
  packages=$(jq -r --slurpfile approved "$plan" '
    [$approved[0].actions[] | select(.kind == "configure") | .packages[]] as $requested |
    .packages[] | .name as $name | select(.action == "configure" and .scope == "installed" and ($requested | index($name))) | .name
  ' -- "$registry") || return 1
  if [[ -n "$packages" ]]; then
    while IFS= read -r name; do
      [[ "$(pacman -Qq -- "$name" 2>/dev/null)" == "$name" ]] || return 1
    done <<< "$packages"
  fi
}

maintenance_candidate_entrypoints() {
  local tree="$1" path
  for path in operations/configure operations/maintenance operations/lib/maintenance-root.sh \
    operations/lib/maintenance/{approved-input.sh,execution.sh,main.mjs} \
    capabilities/system/maintenance/external-packages.json; do
    [[ -f "$tree/$path" && ! -L "$tree/$path" ]] || return 1
  done
  [[ -x "$tree/operations/configure" && -x "$tree/operations/maintenance" ]]
}

maintenance_inputs() {
  local staged manifest manifest_digest name source target="$private/candidate" installed="$base/revisions/$candidate"
  [[ "$(jq -r .mode -- "$plan")" == maintenance ]] || return 0
  manifest_digest=$(jq -er .staged.sha256 -- "$plan") || return 1
  if [[ "$resume" == false ]]; then
    staged=$(jq -er .staged.directory -- "$plan") && manifest=$(jq -er .staged.manifest -- "$plan") || return 1
    maintenance_import "$manifest" "$private/manifest.json" 8388608 || return 1
    for name in commit.object root.tree image.tree; do
      source="${manifest%/*}/$name"
      maintenance_import "$source" "$private/$name" 8388608 || return 1
    done
  fi
  [[ "$(maintenance_digest "$private/manifest.json")" == "$manifest_digest" ]] &&
    maintenance_manifest_list "$private/manifest.json" > "$private/manifest.tsv" || return 1
  if [[ "$resume" == false ]]; then
    maintenance_copy_candidate "$staged" "$target" && maintenance_verify_candidate "$target" &&
      maintenance_candidate_entrypoints "$target" || return 1
  fi
  configure_tree="$installed"
  if [[ "$revision" == "$candidate" || ( "$legacy" == true && "$exact" == true && "$commit" == "$candidate" ) ]]; then
    # An installer revision may contain only the delivered subset of this exact commit.
    configure_tree="$target"
    if [[ "$resume" == true ]]; then maintenance_verify_candidate "$target" || return 1; fi
  elif [[ -e "$installed" || -L "$installed" ]]; then
    [[ -d "$installed" && ! -L "$installed" ]] && maintenance_verify_candidate "$installed" || return 1
  elif [[ "$resume" == false ]]; then
    # Rename within the revision filesystem even when /var and /usr are separate filesystems.
    (
      local temporary
      temporary=$(mktemp -d -- "$base/revisions/.stage.XXXXXXXXXX") || return 1
      trap 'rm -rf -- "$temporary"' EXIT
      cp -R --preserve=mode -- "$target" "$temporary/payload" && mv -T -- "$temporary/payload" "$installed"
    ) || return 1
  else
    return 1
  fi
  registry="$configure_tree/capabilities/system/maintenance/external-packages.json"
  maintenance_candidate_entrypoints "$configure_tree" && jq -e --slurpfile approved "$plan" '
    .packages as $entries | all($approved[0].actions[];
      if .kind == "configure" then all(.packages[]; . as $name |
        [$entries[] | select(.name == $name and .action == "configure" and
          ((if has("scope") then .scope else "configured" end) | IN("configured","installed")) and
          (.source | test("\\Acapabilities/([a-zA-Z0-9_+-]+/)+PKGBUILD\\z")) and
          (.check | type == "array" and length > 0 and all(.[]; type == "string" and test("\\A[A-Za-z0-9@._+-]+\\z"))))] | length == 1)
      elif .kind == "chrome-update" then any($entries[]; .name == "google-chrome" and .action == "chrome" and
        (if has("scope") then .scope == "installed" else true end))
      elif .kind == "limine-update" then all(.packages[]; .name as $name |
        any($entries[]; .name == $name and .action == "limine" and .source == "image/builder/aur/limine-tools.json" and
          (if has("scope") then .scope == "boot-limine" else true end)))
      else true end)
  ' -- "$registry" >/dev/null && maintenance_installed_recipe_scope &&
    maintenance_limine_import "$plan" "$private" "$configure_tree/image/builder" "$candidate" "$resume"
}

maintenance_trusted_path() {
  local path="$1" attributes
  while [[ -n "$path" ]]; do
    [[ ! -L "$path" ]] || return 1
    attributes=$(stat -c '%u %a' -- "$path") && [[ "$attributes" =~ ^0\ ([0-7]{3,4})$ ]] &&
      (( (8#${BASH_REMATCH[1]} & 0022) == 0 )) || return 1
    path="${path%/*}"
  done
}

maintenance_prepare_dir() {
  local directory="$1" ancestor="$1"
  while [[ ! -e "$ancestor" && ! -L "$ancestor" ]]; do ancestor="${ancestor%/*}"; done
  [[ -d "$ancestor" ]] && maintenance_trusted_path "$ancestor" &&
    install -d -m 0755 -- "$directory" && maintenance_trusted_path "$directory"
}

maintenance_recovery_authorized() {
  local manifest="$1" loaded="$2" prefix="$root/run/mirroros-recovery."
  [[ "$manifest" == "$prefix"??????????/manifest.json && -f "$manifest" ]] &&
    maintenance_trusted_path "$manifest" && [[ "$legacy" == false && "$exact" == true ]] &&
    jq -e --arg run "$run" --arg revision "$revision" --arg operator "$operator" \
      --arg plan "$(maintenance_digest "$plan")" --arg payload "$(maintenance_digest "$loaded")" '
      .run_id == $run and .active_revision == $revision and .operator == $operator and
      .plan_sha256 == $plan and .replacement_sha256 == $payload
    ' -- "$manifest" >/dev/null &&
    jq -e --slurpfile summary "$summary" --slurpfile state "$state" --argjson index "$index" '
      def attempt: {run_id, candidate, active_revision, phase, status, step, completed, pending, safe_retry};
      .candidate == $summary[0].candidate and .active.revision == $summary[0].active_revision and
      ($state[0] | attempt) == ($summary[0] | attempt) and
      (.actions[:$index] | map(.kind)) == $summary[0].completed and
      (.actions[:$index] | any(.kind == "arch-upgrade-hyprlock-additions"))
    ' -- "$plan" >/dev/null
}

# Only an independently authenticated launcher may supply this protected manifest.
# The caller of this helper holds the ordinary maintenance writer lock.
maintenance_bridge_bound() {
  local manifest="$1" installed="$2" release runner_hash
  [[ "$manifest" == "$root/run/mirroros-runner-bridge."??????????/manifest.json && -f "$manifest" && -f "$installed" ]] &&
    maintenance_trusted_path "$manifest" && maintenance_trusted_path "$installed" &&
    release=$(maintenance_digest "$manifest") && runner_hash=$(maintenance_digest "$installed") || return 1
  jq -es --arg revision "$revision" --arg runner "$runner_hash" --arg candidate "$candidate" \
    --arg operator "$operator" --arg release "$release" --slurpfile approved "$plan" '
      length == 1 and ($approved[0].runner_bridge.manifest_sha256 == $release) and (.[0] |
        keys == ["action","active_revision","candidate","files","installed_runner_sha256","operator",
                 "plan_schema_version","schema_version","source_revision"] and
        .schema_version == 1 and .plan_schema_version == $approved[0].schema_version and
        .action == "arch-upgrade-additions" and .active_revision == $revision and
        .installed_runner_sha256 == $runner and .candidate == $candidate and .operator == $operator and
        (.source_revision | type == "string" and test("\\A[0-9a-f]{40}\\z")) and
        (.files | keys == ["approved-input.sh","execution.sh","maintenance-root.sh"] and
          all(.[]; type == "string" and test("\\A[0-9a-f]{64}\\z"))))
    ' -- "$manifest" >/dev/null
}

maintenance_apply() (
  local root="$1" resume="$2" input="$3" approved="$4" runner="$5" bridge="${6:-}" operator run='' candidate='' index=0 step=inputs
  local base="$root/usr/local/lib/mirroros" logs="$root/var/log/mirroros/maintenance" store="$root/var/lib/mirroros/maintenance"
  local state="$store/state.json" private plan summary revision commit exact legacy iso activation_from='' temporary status configure_tree registry output
  export LC_ALL=C
  umask 077
  operator="${SUDO_USER:-}"
  [[ "$operator" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ && "${SUDO_UID:-}" =~ ^[1-9][0-9]*$ &&
    "$(id -u -- "$operator")" == "$SUDO_UID" ]] || return 2
  if [[ "$resume" == true ]]; then [[ -z "$bridge" ]] && maintenance_run_id "$input" || return 2
  else [[ "$input" == /* && "$approved" =~ ^[0-9a-f]{64}$ ]] || return 2; fi
  maintenance_prepare_dir "$store" && maintenance_prepare_dir "$logs" || return 6
  if [[ ! -e "$store/lock" && ! -L "$store/lock" ]]; then (umask 022; touch -- "$store/lock") || return 6; fi
  [[ -f "$store/lock" ]] && maintenance_trusted_path "$store/lock" && exec 9<"$store/lock" || return 6
  flock -n -x 9 || return 2
  maintenance_current || return 6
  if [[ "$legacy" == true ]]; then
    [[ "$runner" == "$base/operations/maintenance" ]] || return 2
  else
    [[ "$runner" == "$base/revisions/$revision/operations/maintenance" ]] || return 2
  fi
  trap 'exit 3' INT
  trap 'exit 5' TERM HUP
  if [[ "$resume" == false ]]; then
    temporary=$(mktemp -d -- "$logs/.inputs.XXXXXXXXXX") || return 6
    trap 'rm -rf -- "$temporary"' EXIT
    plan="$temporary/plan.json"
    maintenance_import "$input" "$plan" 8388608 && [[ "$(maintenance_digest "$plan")" == "$approved" ]] &&
      maintenance_plan_valid "$plan" && maintenance_baseline && maintenance_boot_layout_bound || return 2
    run=$(jq -er .run_id -- "$plan") && candidate=$(jq -er .candidate -- "$plan") || return 6
    if [[ -n "$bridge" ]]; then
      [[ "$legacy" == false ]] && maintenance_bridge_bound "$bridge" "$runner" || return 2
      if [[ -e "$state" || -L "$state" ]]; then
        [[ -f "$state" ]] && maintenance_trusted_path "$state" && jq -e '.phase == "success"' -- "$state" >/dev/null || return 2
      fi
    elif jq -e 'has("runner_bridge")' -- "$plan" >/dev/null; then
      return 2
    fi
    if [[ -f "$state" ]] && ! jq -e '(.phase != "running") and (.phase != "failed" or .safe_retry or .status == 2)' -- "$state" >/dev/null; then
      printf '%s\n' 'The recorded maintenance attempt blocks a new apply. Use maintenance recover before starting another run.' >&2
      return 2
    fi
    # A run can have an open journal even when state.json has not yet been published.
    local journal previous_bridge
    if [[ -n "$bridge" ]]; then
      for previous_bridge in "$logs/"*/private/runner-bridge.json; do
        [[ -e "$previous_bridge" || -L "$previous_bridge" ]] || continue
        journal="${previous_bridge%/private/runner-bridge.json}/summary.json"
        maintenance_trusted_path "$previous_bridge" && [[ -f "$journal" ]] && maintenance_trusted_path "$journal" &&
          jq -e '.phase == "success"' -- "$journal" >/dev/null || return 2
      done
    fi
    for journal in "$logs/"*/summary.json; do
      [[ -f "$journal" ]] || continue
      jq -e '.phase != "running"' -- "$journal" >/dev/null || return 2
    done
    mkdir -m 0755 -- "$logs/$run" || return 2
    private="$logs/$run/private"
    mv -T -- "$temporary" "$private" || return 6
    trap - EXIT
    plan="$private/plan.json" summary="$logs/$run/summary.json"
    printf '%s\n' "$approved" > "$private/plan.sha256" && printf '%s\n' "$operator" > "$private/operator" || return 6
    if [[ -n "$bridge" ]]; then cp -- "$bridge" "$private/runner-bridge.json" || return 6; fi
    maintenance_prepare_dir "$base/revisions" || return 6
    trap 'maintenance_close cancelled 3 false "Cancelled before execution."; exit 3' INT
    status=0
    maintenance_inputs >> "$private/commands.log" 2>&1 || status=2
    if (( status != 0 )); then maintenance_close failed 2 false 'Candidate verification failed.' || return 6; return 2; fi
  else
    run="$input" private="$logs/$input/private" summary="$logs/$input/summary.json"
    plan="$private/plan.json"
    [[ -f "$state" && -f "$summary" && -f "$plan" ]] || return 2
    jq -e --arg run "$run" --arg revision "$revision" '
      .run_id == $run and .active_revision == $revision and .phase == "failed" and .status == 5 and
      .safe_retry == true and .step == "configure"
    ' -- "$summary" >/dev/null && jq -e --arg run "$run" '.run_id == $run' -- "$state" >/dev/null || return 2
    [[ "$(maintenance_digest "$plan")" == "$(< "$private/plan.sha256")" && "$operator" == "$(< "$private/operator")" ]] &&
      maintenance_plan_valid "$plan" || return 6
    jq -e 'has("runner_bridge") | not' -- "$plan" >/dev/null && maintenance_boot_layout_bound || return 2
    candidate=$(jq -er .candidate -- "$plan") && index=$(jq -er '.completed | length' -- "$summary") &&
      [[ "$(jq -er --argjson index "$index" '.actions[$index].kind' -- "$plan")" == configure ]] || return 6
    if [[ -v MIRROROS_RECOVERY_MANIFEST ]]; then
      if ! maintenance_recovery_authorized "$MIRROROS_RECOVERY_MANIFEST" "${BASH_SOURCE[0]}"; then
        printf '%s\n' 'MirrorOS recovery: the release does not match the recorded attempt.' >&2
        return 2
      fi
      unset MIRROROS_RECOVERY_MANIFEST
    fi
    maintenance_inputs >> "$private/commands.log" 2>&1 || return 6
  fi
  printf 'Maintenance run %s. Monitor with wait --run %s.\n' "$run" "$run"
  maintenance_execute
)

maintenance_verify_run() (
  local root="$1" run="$2" runner="$3" operator="${SUDO_USER:-}"
  local base="$root/usr/local/lib/mirroros" store="$root/var/lib/mirroros/maintenance"
  local state="$store/state.json" attempt="$root/var/log/mirroros/maintenance/$run"
  local summary="$attempt/summary.json" private="$attempt/private" plan="$attempt/private/plan.json"
  local revision commit exact legacy iso configure_tree registry output evidence completed restart rows name version
  local pending recorded attestation closed path journal activation_from=''
  export LC_ALL=C
  umask 077
  maintenance_run_id "$run" && [[ "$operator" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ &&
    "${SUDO_UID:-}" =~ ^[1-9][0-9]*$ && "$(id -u -- "$operator")" == "$SUDO_UID" ]] || return 2
  for path in "$store/lock" "$state" "$summary" "$plan" "$private/plan.sha256" "$private/operator"; do
    [[ -f "$path" ]] && maintenance_trusted_path "$path" || return 2
  done
  exec 9<"$store/lock" || return 6
  flock -n -x 9 || return 2
  for journal in "${attempt%/*}/"*/summary.json; do
    [[ -f "$journal" ]] || continue
    jq -e '.phase != "running"' -- "$journal" >/dev/null || return 2
  done
  maintenance_current || return 6
  [[ "$legacy" == false && "$exact" == true && "$runner" == "$base/revisions/$revision/operations/maintenance" &&
    "$operator" == "$(< "$private/operator")" ]] || return 2
  [[ "$(maintenance_digest "$plan")" == "$(< "$private/plan.sha256")" ]] && maintenance_plan_valid "$plan" || return 6
  jq -e --arg run "$run" --arg rev "$revision" '.mode == "maintenance" and .run_id == $run and .candidate == $rev' \
    -- "$plan" >/dev/null || return 2
  completed=$(jq -ec '[.actions[:-1][].kind]' -- "$plan") && restart=$(jq -er .restart -- "$plan") || return 6
  pending=$(jq -ecS --arg run "$run" --arg rev "$revision" --argjson completed "$completed" '
    select(.schema_version == 1 and .run_id == $run and .candidate == $rev and .active_revision == $rev and
      .phase == "pending" and .status == 4 and .step == "verify" and .verification == "pending" and
      .safe_retry == false and .completed == $completed and .pending == ["verify"]) |
    del(.iso, .previous_success, .verification)
  ' -- "$state") || return 2
  recorded=$(jq -ecS . -- "$summary") || return 6
  if [[ "$recorded" == "$pending" ]]; then
    configure_tree="$base/revisions/$revision"
    registry="$configure_tree/capabilities/system/maintenance/external-packages.json"
    [[ "$(readlink -f -- "$root/usr/local/bin/mirroros-configure")" == "$configure_tree/operations/configure" ]] || return 4
    rows=$(jq -r '.arch.updates[] | [.name,.candidate] | @tsv' -- "$plan") || return 6
    if [[ -n "$rows" ]]; then
      while IFS=$'\t' read -r name version; do
        [[ "$(pacman -Q -- "$name")" == "$name $version" ]] || return 4
      done <<< "$rows"
    fi
    if jq -e '.actions[] | select(.kind == "configure") | .packages | length > 0' -- "$plan" >/dev/null; then
      maintenance_trusted_path "$registry" || return 4
      if [[ -f "$private/configure-output" ]]; then
        evidence=$(< "$private/configure-output")
        [[ "$evidence" =~ ^configure\.[a-zA-Z0-9]{10}$ ]] || return 6
        output="$private/$evidence"
      else
        # Older runners did not record the successful output separately.
        local outputs=("$private/"configure.*/)
        [[ ${#outputs[@]} == 1 && -d "${outputs[0]}" ]] || return 4
        output="${outputs[0]%/}"
      fi
      maintenance_trusted_path "$output/local-rebuilds.tsv" || return 4
    fi
    for path in limine-update:limine.tsv arch-upgrade-hyprlock:hyprlock-installed.json \
      arch-upgrade-hyprlock-additions:hyprlock-installed.json; do
      if jq -e --arg kind "${path%:*}" 'any(.actions[]; .kind == $kind)' -- "$plan" >/dev/null; then
        [[ -s "$private/${path#*:}" ]] && maintenance_trusted_path "$private/${path#*:}" || return 4
      fi
    done
    maintenance_verify_packages || return 4
    attestation=$(jq -nc --arg operator "$operator" --arg restart "$restart" --arg at "$(date -u +%FT%TZ)" \
      '{operator:$operator,restart:$restart,confirmed_at:$at}') || return 6
  else
    # A previous invocation may have closed the summary but not yet replaced state.json.
    attestation=$(jq -ec --arg operator "$operator" --arg restart "$restart" '
      .verification_attestation | select(keys == ["confirmed_at","operator","restart"] and
        .operator == $operator and .restart == $restart and (.confirmed_at | test("^[0-9TZ:-]+$")))
    ' <<< "$recorded") || return 2
  fi
  closed=$(jq -cS --argjson attestation "$attestation" '
    .phase = "success" | .status = 0 | .completed += ["verify"] | .pending = [] |
    .detail = "Automatic checks passed and the operator confirmed required follow-up checks." |
    .verification_attestation = $attestation
  ' <<< "$pending") || return 6
  if [[ "$recorded" == "$pending" ]]; then
    maintenance_atomic_json "$summary" <<< "$closed" || return 6
  else
    [[ "$recorded" == "$closed" ]] || return 2
  fi
  maintenance_publish_state success || return 6
  maintenance_report "$summary" || return 6
)

maintenance_report() {
  jq -c '{run_id,phase,status,step,completed,pending,safe_retry,detail}' -- "$1"
}

maintenance_wait() {
  local root="$1" run="$2" timeout_seconds="$3" interval="$4" summary lock snapshot='' last='' since="$SECONDS" status
  maintenance_run_id "$run" || return 2
  summary="$root/var/log/mirroros/maintenance/$run/summary.json"
  lock="$root/var/lib/mirroros/maintenance/lock"
  while :; do
    if [[ -f "$summary" ]]; then
      snapshot=$(maintenance_report "$summary") || return 6
      status=$(jq -r .status <<< "$snapshot") || return 6
      case "$status" in
        0|2|3|4|5|6) printf '%s\n' "$snapshot"; return "$status" ;;
        null) ;;
        *) return 6 ;;
      esac
      if [[ -f "$lock" ]] && (flock -n -s 9) 9< "$lock"; then
        # The writer may have closed the attempt after we read the snapshot.
        if [[ "$(maintenance_report "$summary")" == "$snapshot" ]]; then
          printf '%s\n' '{"status":5,"detail":"Writer stopped with an open step. Reconcile state before retrying."}'
          return 5
        fi
        continue
      fi
    fi
    if [[ "$snapshot" != "$last" ]]; then since="$SECONDS"; last="$snapshot"; fi
    if (( SECONDS - since >= timeout_seconds )); then
      printf '%s\n' '{"status":5,"detail":"No progress observed; outcome unknown. The attempt was not cancelled."}'
      return 5
    fi
    sleep "$interval"
  done
}
