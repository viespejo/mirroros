#!/usr/bin/bash

# The input-verification helpers use the attempt context local to maintenance_apply.
# shellcheck disable=SC2154

maintenance_digest() {
  local sum
  sum=$(sha256sum < "$1") || return 1
  printf '%s\n' "${sum%% *}"
}

maintenance_import() {
  local path="$1" destination="$2" limit="$3" bytes
  [[ "$path" == /* ]] || return 1
  timeout 60 runuser -u "$operator" -- head -c "$((limit + 1))" -- "$path" > "$destination" || return 1
  bytes=$(stat -c %s -- "$destination") && (( bytes <= limit ))
}

maintenance_plan_valid() {
  jq -es '
    def oid: type == "string" and test("\\A[0-9a-f]{40}\\z");
    def token: type == "string" and test("\\A[A-Za-z0-9@._+:-]+\\z");
    def digest: type == "string" and test("\\A[0-9a-f]{64}\\z");
    def absolute: type == "string" and startswith("/") and (test("[[:cntrl:]]") | not);
    def named: type == "array" and all(.[]; token) and length == (unique | length);
    def update: keys == ["candidate","installed","name"] and (.name | token) and (.installed | token) and (.candidate | token);
    def addition: keys == ["candidate","name","repo","required_by"] and (.name | token) and (.candidate | token) and
      (.repo | IN("core","extra","multilib")) and (.required_by | named and length > 0);
    length == 1 and (.[0] |
      .schema_version == 1 and .ready == true and .blockers == [] and
      (.risks | type == "array" and all(.[]; .accepted == true)) and
      (.run_id | type == "string" and test("\\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\\z")) and
      (.candidate | oid) and (.active.exact | type == "boolean") and (.active.legacy | type == "boolean") and
      (if has("boot_layout") then .mode == "maintenance" and (.boot_layout | IN("systemd-boot","limine")) else true end) and
      (if has("runner_bridge") then
        .mode == "maintenance" and .active.legacy == false and .actions[0].kind == "arch-upgrade-additions" and
        (.runner_bridge | keys == ["manifest_sha256"] and (.manifest_sha256 | digest))
      else true end) and
      (if .mode == "preparation" then
        .staged == null and .restart == "none" and
        (if .arch.available == false then .actions == [{kind:"prepare-pacman-contrib"}]
         elif .arch.available == true then
           (.actions | length == 1 and (.[0] | keys == ["kind","version"] and .kind == "prepare-pacutils" and (.version | token)))
         else false end)
      elif .mode == "maintenance" then
        . as $p | (.staged | keys == ["directory","manifest","sha256"] and
          (.directory | absolute) and (.manifest | absolute) and
          (.sha256 | type == "string" and test("\\A[0-9a-f]{64}\\z"))) and
        (.arch | .available == true and .blockers == [] and
          (.updates | type == "array" and all(.[]; update) and length == (map(.name) | unique | length))) and
        (.packages.user_managed | type == "array" and all(.[]; (.name | token))) and
        (([.arch.updates[].name] - [.packages.user_managed[].name]) | length == ($p.arch.updates | length)) and
        (if .arch | has("additions") then
          (.arch.additions | type == "array" and length > 0 and all(.[]; addition)) and
          ([$p.arch.updates[].name, $p.arch.additions[].name] | named) and
          ([$p.arch.additions[].name] - [$p.packages.user_managed[].name] == [$p.arch.additions[].name]) and
          all(.arch.additions[]; (.required_by - [$p.arch.updates[].name, $p.arch.additions[].name]) == [])
        else true end) and
        (.restart | IN("none","reboot-required","reboot-recommended","graphical-session-review","service-restart-review")) and
        (.actions | type == "array" and
          (map(.kind) == ((if $p.active.legacy then ["migrate-legacy-configure"] else [] end) +
            (if any(.[]; .kind == "arch-upgrade-hyprlock-additions") then ["arch-upgrade-hyprlock-additions"]
             elif any(.[]; .kind == "arch-upgrade-hyprlock") then ["arch-upgrade-hyprlock"]
             elif $p.arch | has("additions") then ["arch-upgrade-additions"] else ["arch-upgrade"] end) +
            (if any(.[]; .kind == "chrome-update") then ["chrome-update"] else [] end) +
            (if any(.[]; .kind == "limine-update") then ["limine-update"] else [] end) +
            ["configure","activate","verify"])) and
          all(.[]; if .kind == "arch-upgrade" then . == {kind:"arch-upgrade",updates:$p.arch.updates}
            elif .kind == "arch-upgrade-additions" then ($p.active.legacy == false) and
              ($p.arch.updates | length > 0) and . == {kind:"arch-upgrade-additions",updates:$p.arch.updates,additions:$p.arch.additions}
            elif .kind == "arch-upgrade-hyprlock" then
              keys == ["directory","kind","manifest_sha256","packages"] and (.directory | absolute) and
              (.manifest_sha256 | type == "string" and test("\\A[0-9a-f]{64}\\z")) and
              ($p.active.legacy == false) and ($p.restart != "none") and
              (.packages | type == "array" and length > 1 and length <= 2048 and all(.[]; (.name | token))) and
              ([.packages[].name] - [$p.packages.user_managed[].name] == [.packages[].name]) and
              ([$p.actions[] | select(.kind == "configure") | .packages[]] | index("hyprlock-mirroros") == null)
            elif .kind == "arch-upgrade-hyprlock-additions" then
              keys == ["directory","explicit_sha256","inventory_sha256","kind","manifest_sha256","packages","sync"] and
              (.directory | absolute) and ($p.active.legacy == false) and $p.restart == "reboot-required" and
              all(.explicit_sha256,.inventory_sha256,.manifest_sha256; type == "string" and test("\\A[0-9a-f]{64}\\z")) and
              (.sync | type == "array" and length > 0) and
              (.packages | type == "array" and length >= 3 and length <= 2048 and
                all(.[]; (.name | token) and has("installed") and (.installed == null or (.installed | token)))) and
              ([.packages[].name] - [$p.packages.user_managed[].name] == [.packages[].name]) and
              ([$p.actions[] | select(.kind == "configure") | .packages[]] | index("hyprlock-mirroros") == null)
            elif .kind == "chrome-update" then keys == ["installed","kind","sha256","version"] and
              (.installed | token) and (.version | type == "string" and test("\\A[0-9]+(\\.[0-9]+){3}-[1-9][0-9]*\\.1\\z")) and
              (.sha256 | type == "string" and test("\\A[0-9a-f]{64}\\z")) and
              ([$p.packages.user_managed[].name] | index("google-chrome") == null) and
              . == ($p.chrome | {kind:"chrome-update",installed,version,sha256}) and $p.chrome.state == "update"
            elif .kind == "limine-update" then keys == ["directory","kind","manifest_sha256","packages","recipe_sha256"] and
              (($p.boot_layout // "limine") == "limine") and (.directory | absolute) and $p.restart == "reboot-required" and
              all(.manifest_sha256,.recipe_sha256; type == "string" and test("\\A[0-9a-f]{64}\\z")) and
              (.packages | type == "array" and all(.[]; keys == ["name","version"] and (.version | token))) and
              ([.packages[].name] == ["limine-mkinitcpio-hook","limine-snapper-sync"]) and
              ([.packages[].name] - [$p.packages.user_managed[].name] == [.packages[].name])
            elif .kind == "configure" then keys == ["kind","packages","revision"] and
              .revision == $p.candidate and (.packages | named) and
              ((.packages - [$p.packages.user_managed[].name]) == .packages)
            elif .kind == "activate" then . == {kind:"activate",revision:$p.candidate}
            else keys == ["kind"] end))
      else false end))' -- "$1" >/dev/null
}

# Isolated ADR 0040 input check. This does not authorize or resolve a transaction.
maintenance_hyprlock_input_valid() (
  local action="$1" approved="$2" expected="$3" directory="$4" manifest file sum listing
  local -a entries
  [[ "$approved" =~ ^[0-9a-f]{64}$ && -f "$action" && ! -L "$action" &&
    -d "$directory" && ! -L "$directory" ]] || return 1
  [[ "$(maintenance_digest "$action")" == "$approved" ]] || return 1
  manifest="$directory/hyprlock-set.json"
  [[ -f "$manifest" && ! -L "$manifest" ]] || return 1
  jq -es --slurpfile expected "$expected" --slurpfile manifest "$manifest" \
    --arg manifest_sha256 "$(maintenance_digest "$manifest")" '
    def oid: type == "string" and test("\\A[0-9a-f]{40}\\z");
    def digest: type == "string" and test("\\A[0-9a-f]{64}\\z");
    def name: type == "string" and test("\\A[a-z0-9@._+-]+\\z");
    def version: type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9+.~:_-]*\\z");
    def archive: type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9@+.~:_-]*\\.pkg\\.tar\\.zst\\z");
    def locker: "hyprlock-mirroros";
    length == 1 and ($expected | length == 1) and ($manifest | length == 1) and
    ($expected[0] as $e | .[0] |
      keys == ["candidate","kind","manifest_sha256","packages"] and .kind == "arch-upgrade-hyprlock" and
      (.candidate | oid) and .candidate == $e.candidate and
      (.manifest_sha256 | digest) and .manifest_sha256 == $manifest_sha256 and
      (.packages | type == "array" and length > 1 and length == (map(.name) | unique | length) and
        length == (map(.file) | unique | length) and all(.[];
          (.name | name) and (.installed | version) and (.version | version) and
          .installed != .version and .installed == $e.installed[.name] and
          (.file | archive) and (.sha256 | digest) and
          (if .name == locker then
            keys == ["build_image","file","installed","name","registry_identity","sha256","version"] and
            (.registry_identity | digest) and .registry_identity == $e.registry_identity and .version == $e.version and
            (.build_image | type == "string" and test("\\Asha256:[0-9a-f]{64}\\z"))
          else keys == ["file","installed","name","repo","sha256","version"] and
            (.repo | IN("core","extra","multilib")) end))) and
      ([.packages[] | select(.name != locker) | {name,installed,candidate:.version}] | sort_by(.name)) ==
        ($e.updates | sort_by(.name)) and
      ([.packages[] | select(.name == locker)] | length == 1) and
      $manifest[0] == {schema_version:1,candidate:.candidate,
        hyprlock:(.packages[] | select(.name == locker) | {file,sha256,registry_identity,build_image})})' \
    -- "$action" >/dev/null || return 1
  listing=$(jq -er '.packages[] | [.file,.sha256] | @tsv' -- "$action") || return 1
  unset GLOBIGNORE
  shopt -s dotglob nullglob
  entries=("$directory"/*)
  local count=1
  while IFS=$'\t' read -r file sum; do
    [[ -f "$directory/$file" && ! -L "$directory/$file" &&
      "$(maintenance_digest "$directory/$file")" == "$sum" ]] || return 1
    count=$((count + 1))
  done <<< "$listing"
  [[ "${#entries[@]}" == "$count" ]]
)

# Isolated ADR 0041 input check. Expected data must come from the runner's own
# protected snapshot and resolution, never from the action or its manifest.
maintenance_hyprlock_additions_input_valid() (
  local action="$1" approved="$2" expected="$3" directory="$4" manifest file sum repo rows
  local -a entries
  [[ "$approved" =~ ^[0-9a-f]{64}$ && -f "$action" && ! -L "$action" &&
    -f "$expected" && ! -L "$expected" && -d "$directory" && ! -L "$directory" &&
    -d "$directory/sync" && ! -L "$directory/sync" ]] || return 1
  [[ "$(maintenance_digest "$action")" == "$approved" ]] || return 1
  manifest="$directory/hyprlock-set.json"
  [[ -f "$manifest" && ! -L "$manifest" ]] || return 1
  jq -es --slurpfile expected "$expected" --slurpfile manifest "$manifest" \
    --arg manifest_sha256 "$(maintenance_digest "$manifest")" '
    def oid: type == "string" and test("\\A[0-9a-f]{40}\\z");
    def digest: type == "string" and test("\\A[0-9a-f]{64}\\z");
    def name: type == "string" and test("\\A[a-z0-9@._+-]+\\z");
    def version: type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9+.~:_-]*\\z");
    def archive: type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9@+.~:_-]*\\.pkg\\.tar\\.zst\\z");
    def repo: IN("core","extra","multilib");
    def locker: "hyprlock-mirroros";
    length == 1 and ($expected | length == 1) and ($manifest | length == 1) and
    ($expected[0] as $e | .[0] as $a | $a |
      keys == ["candidate","explicit_sha256","inventory_sha256","kind","manifest_sha256","packages","sync"] and
      .kind == "arch-upgrade-hyprlock-additions" and (.candidate | oid) and .candidate == $e.candidate and
      (.manifest_sha256 | digest) and .manifest_sha256 == $manifest_sha256 and
      (.inventory_sha256 | digest) and .inventory_sha256 == $e.inventory_sha256 and
      (.explicit_sha256 | digest) and .explicit_sha256 == $e.explicit_sha256 and
      (.sync | type == "array" and length > 0 and length == (map(.repo) | unique | length) and
        all(.[]; keys == ["repo","sha256"] and (.repo | repo) and (.sha256 | digest))) and
      (.sync | sort_by(.repo)) == ($e.sync | sort_by(.repo)) and
      (.packages | type == "array" and length >= 3 and length <= 2048 and
        length == (map(.name) | unique | length) and length == (map(.file) | unique | length)) and
      any(.packages[]; .name != locker and .installed != null) and
      any(.packages[]; .installed == null) and
      all(.packages[]; (.name | name) and (.file | archive) and (.sha256 | digest) and (.version | version) and
        .installed != .version and .installed == $e.installed[.name] and
        (if .name == locker then
          keys == ["build_image","file","installed","name","registry_identity","sha256","version"] and
          (.installed | version) and (.registry_identity | digest) and .registry_identity == $e.registry_identity and
          .version == $e.version and (.build_image | type == "string" and test("\\Asha256:[0-9a-f]{64}\\z"))
        else keys == ["file","installed","name","repo","sha256","version"] and
          (if .installed == null then .name as $n | ($e.installed | has($n)) == false else (.installed | version) end) and
          (.repo as $r | $a.sync | map(.repo) | index($r) != null) end)) and
      ([.packages[] | select(.name != locker and .installed != null) | {name,installed,candidate:.version}] | sort_by(.name)) ==
        ($e.updates | sort_by(.name)) and
      ([.packages[] | select(.name != locker) | {name,installed,version,repo}] | sort_by(.name)) ==
        ($e.resolved | sort_by(.name)) and
      ([.packages[] | select(.name == locker)] | length == 1) and
      $manifest[0] == {schema_version:1,candidate:.candidate,
        hyprlock:(.packages[] | select(.name == locker) | {file,sha256,registry_identity,build_image})})' \
    -- "$action" >/dev/null || return 1
  unset GLOBIGNORE
  shopt -s dotglob nullglob
  entries=("$directory"/*)
  local count=2
  rows=$(jq -er '.packages[] | [.file,.sha256] | @tsv' -- "$action") || return 1
  while IFS=$'\t' read -r file sum; do
    [[ -f "$directory/$file" && ! -L "$directory/$file" &&
      "$(maintenance_digest "$directory/$file")" == "$sum" ]] || return 1
    count=$((count + 1))
  done <<< "$rows"
  [[ "${#entries[@]}" == "$count" ]] || return 1
  entries=("$directory/sync"/*)
  count=0
  rows=$(jq -er '.sync[] | [.repo,.sha256] | @tsv' -- "$action") || return 1
  while IFS=$'\t' read -r repo sum; do
    [[ -f "$directory/sync/$repo.db" && ! -L "$directory/sync/$repo.db" &&
      "$(maintenance_digest "$directory/sync/$repo.db")" == "$sum" ]] || return 1
    count=$((count + 1))
  done <<< "$rows"
  [[ "${#entries[@]}" == "$count" ]]
)

maintenance_hyprlock_db_digest() (
  set -o pipefail
  local lock="${2:-unlocked}"
  cd -- "$1" && [[ -d local && -d sync && ! -L local && ! -L sync ]] || return 1
  maintenance_hyprlock_db_lock "$lock" || return 1
  local unexpected sum
  unexpected=$(find -P local sync ! -type d ! -type f -print -quit) && [[ -z "$unexpected" ]] || return 1
  sum=$( { find -P local sync -type d -print0 | LC_ALL=C sort -z &&
    find -P local sync -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum --; } | sha256sum) || return 1
  maintenance_hyprlock_db_lock "$lock" || return 1
  printf '%s\n' "${sum%% *}"
)

maintenance_hyprlock_db_lock() {
  [[ ! -L db.lck ]] || return 1
  case "$1" in
    unlocked) [[ ! -e db.lck ]] ;;
    locked) [[ -f db.lck ]] ;;
    *) return 1 ;;
  esac
}

maintenance_hyprlock_sync_signature() (
  local db="$1" repo="$2" name="$3" version="$4" file="$5" sum="$6" signature
  set -o pipefail
  signature=$(bsdtar -xOf "$db/sync/$repo.db" -- "$name-$version/desc" | awk \
    -v name="$name" -v version="$version" -v file="$file" -v sum="$sum" '
      /^%(NAME|VERSION|FILENAME|SHA256SUM|PGPSIG)%$/ {
        key = $0; count[key]++; if (getline != 1 || $0 == "") exit 1; field[key] = $0
      }
      END {
        if (count["%NAME%"] != 1 || count["%VERSION%"] != 1 || count["%FILENAME%"] != 1 ||
            count["%SHA256SUM%"] != 1 || count["%PGPSIG%"] != 1 || field["%NAME%"] != name ||
            field["%VERSION%"] != version || field["%FILENAME%"] != file || field["%SHA256SUM%"] != sum) exit 1
        print field["%PGPSIG%"]
      }') || return 1
  [[ "$signature" =~ ^[A-Za-z0-9+/]+={0,2}$ ]] || return 1
  printf '%s' "$signature" | base64 --decode
)

# Prepare inputs only. The caller owns a protected attempt directory and B context.
maintenance_hyprlock_prepare() (
  local action="$1" approved="$2" source="$3" parent="$4" context="$5"
  local config db keyring workspace before copied after rows file sum repo name version key
  set -o pipefail
  umask 077
  [[ "$source" == /* && "$parent" == /* && "$approved" =~ ^[0-9a-f]{64}$ && -f "$action" && ! -L "$action" ]] || return 1
  [[ "$(maintenance_digest "$action")" == "$approved" ]] || return 1
  rows=$(jq -ser '
    select(length == 1) | .[0] | .packages |
    select(type == "array" and length > 1 and length <= 2048 and length == (map(.file) | unique | length) and
      all(.[]; .file | type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9@+.~:_-]*\\.pkg\\.tar\\.zst\\z"))) | .[].file
  ' -- "$action") || return 1
  config=$(LC_ALL=C pacman-conf) || return 1
  db=$(awk '/^DBPath = / { count++; print substr($0,10) } END { if (count != 1) exit 1 }' <<< "$config") &&
    keyring=$(awk '/^GPGDir = / { count++; print substr($0,10) } END { if (count != 1) exit 1 }' <<< "$config") || return 1
  [[ "$db" == /* && "$keyring" == /* ]] || return 1
  workspace=$(mktemp -d -- "$parent/hyprlock-input.XXXXXXXXXX") || return 1
  trap 'rm -rf -- "$workspace"' EXIT
  mkdir -- "$workspace/archives" "$workspace/db" "$workspace/gnupg" "$workspace/signatures" || return 1
  before=$(maintenance_hyprlock_db_digest "$db") &&
    cp -a -- "$db/local" "$db/sync" "$workspace/db/" &&
    copied=$(maintenance_hyprlock_db_digest "$workspace/db") &&
    after=$(maintenance_hyprlock_db_digest "$db") && [[ "$before" == "$copied" && "$before" == "$after" ]] || return 1
  printf '%s\n' "$before" > "$workspace/db.sha256" && printf '%s\n' "$db" > "$workspace/live-db" || return 1
  for key in pubring.gpg pubring.kbx trustdb.gpg; do
    [[ -e "$keyring/$key" || -L "$keyring/$key" ]] || continue
    [[ -f "$keyring/$key" && ! -L "$keyring/$key" ]] &&
      cp -- "$keyring/$key" "$workspace/gnupg/$key" && cmp -s -- "$keyring/$key" "$workspace/gnupg/$key" || return 1
  done
  [[ -s "$workspace/gnupg/trustdb.gpg" && ( -s "$workspace/gnupg/pubring.gpg" || -s "$workspace/gnupg/pubring.kbx" ) ]] || return 1
  awk -v db="$workspace/db" -v keys="$workspace/gnupg" '
    /^DBPath = / { print "DBPath = " db; next }
    /^GPGDir = / { print "GPGDir = " keys; next }
    { print }
  ' <<< "$config" > "$workspace/pacman.conf" || return 1
  pacman --config "$workspace/pacman.conf" --dbpath "$workspace/db" -Q | jq -Rn '
    [inputs | split(" ") | if length == 2 and all(.[]; length > 0) then {key:.[0],value:.[1]} else error("Invalid inventory") end] |
    if length > 0 and length == (map(.key) | unique | length) then from_entries else error("Invalid inventory") end
  ' > "$workspace/installed.json" || return 1
  jq -e --slurpfile installed "$workspace/installed.json" '.installed = $installed[0]' -- "$context" > "$workspace/expected.json" || return 1
  maintenance_import "$source/hyprlock-set.json" "$workspace/archives/hyprlock-set.json" 65536 || return 1
  while IFS= read -r file; do
    maintenance_import "$source/$file" "$workspace/archives/$file" 2147483648 || return 1
  done <<< "$rows"
  maintenance_hyprlock_input_valid "$action" "$approved" "$workspace/expected.json" "$workspace/archives" || return 1
  rows=$(jq -er '.packages[] | select(has("repo")) | [.file,.sha256,.repo,.name,.version] | @tsv' -- "$action") || return 1
  while IFS=$'\t' read -r file sum repo name version; do
    maintenance_hyprlock_sync_signature "$workspace/db" "$repo" "$name" "$version" "$file" "$sum" \
      > "$workspace/signatures/$file.sig" && [[ -s "$workspace/signatures/$file.sig" ]] || return 1
  done <<< "$rows"
  trap - EXIT
  printf '%s\n' "$workspace"
)

maintenance_hyprlock_official_signature() {
  local keyring="$1" signature="$2" archive="$3" status
  status=$(gpg --no-options --homedir "$keyring" --batch --no-tty --no-auto-key-retrieve --no-auto-key-import \
    --status-fd 1 --verify "$signature" "$archive") || return 1
  awk '
    $1 != "[GNUPG:]" { bad = 1 }
    $2 == "VALIDSIG" { valid++ }
    $2 ~ /^TRUST_/ { trust++; if ($2 !~ /^TRUST_(FULLY|ULTIMATE)$/) bad = 1 }
    $2 ~ /^(BADSIG|ERRSIG|EXPSIG|EXPKEYSIG|REVKEYSIG|NO_PUBKEY|KEYREVOKED|SIGEXPIRED|NODATA|FAILURE)$/ { bad = 1 }
    END { exit !(valid == 1 && trust == 1 && !bad) }
  ' <<< "$status"
}

# Verify ADR 0041 archives against protected sync metadata and a copied keyring.
maintenance_hyprlock_additions_verify_archives() (
  local action="$1" approved="$2" expected="$3" directory="$4" workspace="$5"
  local scratch rows file name version repo sum archive signature
  set -o pipefail
  umask 077
  export LC_ALL=C
  maintenance_hyprlock_additions_input_valid "$action" "$approved" "$expected" "$directory" || return 1
  [[ -d "$workspace" && ! -L "$workspace" && -d "$workspace/gnupg" && ! -L "$workspace/gnupg" ]] || return 1
  scratch=$(mktemp -d -- "$workspace/.hyprlock-additions.XXXXXXXXXX") || return 1
  trap 'rm -rf -- "$scratch"' EXIT
  rows=$(jq -er '.packages[] | [.file,.name,.version,(.repo // "-"),.sha256] | @tsv' -- "$action") || return 1
  while IFS=$'\t' read -r file name version repo sum; do
    archive="$directory/$file"
    if [[ "$repo" != - ]]; then
      signature="$scratch/$file.sig"
      maintenance_hyprlock_sync_signature "$directory" "$repo" "$name" "$version" "$file" "$sum" > "$signature" &&
        [[ -s "$signature" ]] && maintenance_hyprlock_official_signature "$workspace/gnupg" "$signature" "$archive" || return 1
    fi
    bsdtar -xOf "$archive" -- .PKGINFO | awk -F ' = ' -v name="$name" -v version="$version" '
      $1 == "pkgname" { names++; if (NF != 2 || $2 != name) bad = 1 }
      $1 == "pkgver" { versions++; if (NF != 2 || $2 != version) bad = 1 }
      END { exit !(names == 1 && versions == 1 && !bad) }
    ' || return 1
  done <<< "$rows"
)

# Prove the required-dependency chain using protected official sync metadata.
# Ambiguous virtual providers are not inferred from the package names in a plan.
maintenance_hyprlock_additions_required() (
  local resolved="$1" db="$2" graph="$3" rows repo name version metadata
  set -o pipefail
  rows=$(jq -er '.[] | [.repo,.name,.version] | @tsv' -- "$resolved") || return 1
  while IFS=$'\t' read -r repo name version; do
    metadata=$(bsdtar -xOf "$db/sync/$repo.db" -- "$name-$version/desc") || return 1
    awk -v owner="$name" '
      /^%DEPENDS%$/ { if (++section > 1) exit 1; reading = 1; next }
      /^$/ || /^%[^%]+%$/ { reading = 0 }
      reading { split($0, dependency, /[<>=]/); if (dependency[1] !~ /^[A-Za-z0-9@._+-]+$/) exit 1; print owner "\t" dependency[1] }
    ' <<< "$metadata" || return 1
  done <<< "$rows" > "$graph"
  jq -en --slurpfile resolved "$resolved" --rawfile graph "$graph" '
    $resolved[0] as $rows | ($rows | map(select(.installed == null) | .name)) as $additions |
    ($graph | split("\n") | map(select(length > 0) | split("\t")) |
      map(select(.[1] as $name | $additions | index($name) != null)) | group_by(.[0]) |
      map({key:.[0][0],value:map(.[1])}) | from_entries) as $edges |
    def walk($graph; $seen):
      ([ $seen[] | $graph[.][]? ] + $seen | unique) as $next |
      if $next == $seen then $seen else walk($graph; $next) end;
    ($rows | map(select(.installed != null) | .name) | sort) as $roots |
    ($additions | length) > 0 and ($roots | length) > 0 and
      (($additions - walk($edges; $roots)) | length == 0)
  ' >/dev/null
)

maintenance_hyprlock_additions_resolve() (
  local action="$1" context="$2" bundle="$3" workspace="$4" locker file sha preview result=0 version from
  local blocker="^error: missing dependency 'libhyprgraphics\.so=[0-9]+-64' for package 'hyprlock-mirroros'$"
  local -a resolver
  set -o pipefail
  export LC_ALL=C
  file=$(jq -er '.packages | map(select(.name == "hyprlock-mirroros")) | select(length == 1) | .[0].file' -- "$action") &&
    sha=$(jq -er '.packages[] | select(.name == "hyprlock-mirroros") | .sha256' -- "$action") || return 1
  [[ "$file" =~ ^[a-zA-Z0-9][a-zA-Z0-9@+.~:_-]*\.pkg\.tar\.zst$ ]] || return 1
  locker="$bundle/$file"
  [[ -f "$locker" && ! -L "$locker" && "$(maintenance_digest "$locker")" == "$sha" ]] || return 1
  version=$(jq -er .version -- "$context") && from=$(jq -er '.["hyprlock-mirroros"]' -- "$workspace/installed.json") || return 1
  [[ "$version" != "$from" ]] || return 1
  mkdir -- "$workspace/resolver-root" || return 1
  resolver=(pactrans --print-only --no-confirm --config="$workspace/pacman.conf" --dbpath="$workspace/db"
    --root="$workspace/resolver-root" --logfile=/dev/null --resolve-conflicts=none --resolve-replacements=all
    --skip-unresolvable=no --import-pgp-keys=no)
  preview=$("${resolver[@]}" --sysupgrade </dev/null 2>"$workspace/official.stderr") || result=$?
  [[ "$result" == 1 && "$(<"$workspace/official.stderr")" =~ $blocker ]] || return 1
  [[ -z "$(maintenance_hyprlock_preview_targets <<< "$preview")" ]] || return 1
  preview=$("${resolver[@]}" --sysupgrade --file "$locker" </dev/null 2>"$workspace/joint.stderr") || return 1
  [[ ! -s "$workspace/joint.stderr" ]] || return 1
  maintenance_hyprlock_preview_targets <<< "$preview" | jq -eRn --arg expected "installing $locker (hyprlock-mirroros) ($from -> $version)" '
    def official:
      [capture("\\Ainstalling (?<repo>core|extra|multilib)/(?<name>[a-z0-9@._+-]+) \\((?:(?<installed>[A-Za-z0-9][A-Za-z0-9+.~:_-]*) -> )?(?<version>[A-Za-z0-9][A-Za-z0-9+.~:_-]*)\\)\\z")] |
      if length == 1 and .[0].name != "hyprlock-mirroros" then .[0] else error("Unexpected resolver target") end;
    [inputs] | select(length >= 3 and length <= 2048 and ([.[] | select(. == $expected)] | length == 1)) |
    map(select(. != $expected) | official) | select(length == (map(.name) | unique | length))
  ' > "$workspace/resolved.json" || return 1
  maintenance_hyprlock_additions_required "$workspace/resolved.json" "$workspace/db" "$workspace/dependency-edges.tsv"
)

# Import under the operator identity; resolve only over protected copies.
maintenance_hyprlock_additions_prepare() (
  local action="$1" approved="$2" source="$3" parent="$4" context="$5"
  local workspace db keyring config files repos configured before file repo key inventory_sha explicit_sha sync_sha
  set -o pipefail
  umask 077
  export LC_ALL=C
  [[ "$source" == /* && "$parent" == /* && "$approved" =~ ^[0-9a-f]{64}$ && -f "$action" && ! -L "$action" &&
    "$(maintenance_digest "$action")" == "$approved" ]] || return 1
  files=$(jq -ser 'select(length == 1) | .[0] | select(.kind == "arch-upgrade-hyprlock-additions") | .packages |
    select(type == "array" and length >= 3 and length <= 2048 and length == (map(.file) | unique | length) and
      all(.[]; .file | type == "string" and test("\\A[A-Za-z0-9][A-Za-z0-9@+.~:_-]*\\.pkg\\.tar\\.zst\\z"))) | .[].file' \
    -- "$action") || return 1
  repos=$(jq -er '.sync | select(type == "array" and length > 0 and length == (map(.repo) | unique | length) and
    all(.[]; .repo | IN("core","extra","multilib"))) | sort_by(.repo) | .[].repo' -- "$action") || return 1
  configured=$(pacman-conf --repo-list | sort) && [[ "$repos" == "$configured" ]] || return 1
  db=$(pacman-conf DBPath) && keyring=$(pacman-conf GPGDir) && config=$(pacman-conf) || return 1
  db="${db%/}"
  [[ "$db" == /* && "$keyring" == /* ]] || return 1
  workspace=$(mktemp -d -- "$parent/hyprlock-additions.XXXXXXXXXX") || return 1
  trap 'rm -rf -- "$workspace"' EXIT
  mkdir -- "$workspace/archives" "$workspace/archives/sync" "$workspace/db" "$workspace/gnupg" || return 1
  before=$(maintenance_hyprlock_db_digest "$db") && cp -a -- "$db/local" "$workspace/db/" &&
    [[ "$(maintenance_hyprlock_db_digest "$db")" == "$before" ]] && diff -qr -- "$db/local" "$workspace/db/local" >/dev/null &&
    [[ "$(maintenance_hyprlock_db_digest "$db")" == "$before" ]] || return 1
  for key in pubring.gpg pubring.kbx trustdb.gpg; do
    [[ -e "$keyring/$key" || -L "$keyring/$key" ]] || continue
    [[ -f "$keyring/$key" && ! -L "$keyring/$key" ]] && cp -- "$keyring/$key" "$workspace/gnupg/$key" &&
      cmp -s -- "$keyring/$key" "$workspace/gnupg/$key" || return 1
  done
  [[ -s "$workspace/gnupg/trustdb.gpg" && ( -s "$workspace/gnupg/pubring.gpg" || -s "$workspace/gnupg/pubring.kbx" ) ]] || return 1
  maintenance_import "$source/hyprlock-set.json" "$workspace/archives/hyprlock-set.json" 65536 || return 1
  while IFS= read -r file; do
    maintenance_import "$source/$file" "$workspace/archives/$file" 2147483648 || return 1
  done <<< "$files"
  while IFS= read -r repo; do
    maintenance_import "$source/sync/$repo.db" "$workspace/archives/sync/$repo.db" 134217728 || return 1
    sync_sha=$(jq -er --arg repo "$repo" '.sync[] | select(.repo == $repo) | .sha256' -- "$action") &&
      [[ "$(maintenance_digest "$workspace/archives/sync/$repo.db")" == "$sync_sha" ]] || return 1
  done <<< "$repos"
  cp -al -- "$workspace/archives/sync" "$workspace/db/sync" || return 1
  awk -v db="$workspace/db" -v keys="$workspace/gnupg" '
    /^DBPath = / { print "DBPath = " db; next }
    /^GPGDir = / { print "GPGDir = " keys; next }
    { print }
  ' <<< "$config" > "$workspace/pacman.conf" || return 1
  pacman --config "$workspace/pacman.conf" --dbpath "$workspace/db" -Q | sort > "$workspace/inventory" &&
    pacman --config "$workspace/pacman.conf" --dbpath "$workspace/db" -Qqe | sort > "$workspace/explicit" || return 1
  jq -eRn '[inputs | split(" ") | if length == 2 and all(.[]; length > 0) then {key:.[0],value:.[1]} else error("Invalid inventory") end] |
    select(length > 0 and length == (map(.key) | unique | length)) | from_entries' \
    < "$workspace/inventory" > "$workspace/installed.json" || return 1
  jq -e --slurpfile action "$action" --slurpfile context "$context" --arg manifest \
    "$(maintenance_digest "$workspace/archives/hyprlock-set.json")" '
    $action[0] as $a | $context[0] as $c |
    [$a.packages[] | select(.name == "hyprlock-mirroros")] as $local |
    ($local | length == 1) and $a.manifest_sha256 == $manifest and $a.candidate == $c.candidate and
    $local[0].registry_identity == $c.registry_identity and $local[0].version == $c.version and
    . == {schema_version:1,candidate:$c.candidate,hyprlock:($local[0] | {file,sha256,registry_identity,build_image})}
  ' -- "$workspace/archives/hyprlock-set.json" >/dev/null || return 1
  maintenance_hyprlock_additions_resolve "$action" "$context" "$workspace/archives" "$workspace" || return 1
  inventory_sha=$(maintenance_digest "$workspace/inventory") && explicit_sha=$(maintenance_digest "$workspace/explicit") || return 1
  jq -e --arg inventory "$inventory_sha" --arg explicit "$explicit_sha" --slurpfile installed "$workspace/installed.json" \
    --slurpfile resolved "$workspace/resolved.json" --argjson sync "$(while IFS= read -r repo; do
      jq -nc --arg repo "$repo" --arg sha "$(maintenance_digest "$workspace/db/sync/$repo.db")" '{repo:$repo,sha256:$sha}'
    done <<< "$repos" | jq -cs .)" '
    select((.updates | sort_by(.name)) == ($resolved[0] | map(select(.installed != null) | {name,installed,candidate:.version}) | sort_by(.name))) |
    . + {installed:$installed[0],resolved:$resolved[0],inventory_sha256:$inventory,explicit_sha256:$explicit,sync:$sync}
  ' -- "$context" > "$workspace/expected.json" || return 1
  maintenance_hyprlock_additions_input_valid "$action" "$approved" "$workspace/expected.json" "$workspace/archives" || return 1
  printf '%s\n' "$db" > "$workspace/live-db" || return 1
  trap - EXIT
  printf '%s\n' "$workspace"
)

maintenance_hyprlock_preview_targets() {
  awk '
    /^[[:space:]]*$/ || /^(Resolving dependencies|Checking package conflicts)\.\.\.$/ { next }
    /^(Download Size|Installed Size|Size Delta):[[:space:]]+-?[0-9]+(\.[0-9]+)? [A-Z]+$/ { next }
    { print }
  ' | sort
}

# Verify protected archives and read-only resolutions, without authorizing apply.
maintenance_hyprlock_verify() (
  local action="$1" approved="$2" expected="$3" directory="$4" workspace="$5"
  local scratch rows file name installed version repo archive signature preview actual wanted locker
  local resolver_status=0 blocker="^error: missing dependency 'libhyprgraphics\.so=[0-9]+-64' for package 'hyprlock-mirroros'$"
  local -a archives=() archive_targets=() joint_targets=() resolver
  set -o pipefail
  export LC_ALL=C
  maintenance_hyprlock_input_valid "$action" "$approved" "$expected" "$directory" || return 1
  workspace=$(realpath -e -- "$workspace") || return 1
  [[ -f "$workspace/pacman.conf" && -d "$workspace/db/local" && -d "$workspace/gnupg" ]] || return 1
  scratch=$(mktemp -d -- "$workspace/.hyprlock.XXXXXXXXXX") || return 1
  trap 'rm -rf -- "$scratch"' EXIT
  mkdir -- "$scratch/root" || return 1
  rows=$(jq -er '.packages[] | [.file,.name,.installed,.version,(.repo // "-")] | @tsv' -- "$action") || return 1
  while IFS=$'\t' read -r file name installed version repo; do
    archive="$scratch/$file"
    cp --reflink=auto -- "$directory/$file" "$archive" || return 1
    if [[ "$repo" != - ]]; then
      signature="$workspace/signatures/$file.sig"
      [[ -f "$signature" && ! -L "$signature" ]] || return 1
      cp -- "$signature" "$archive.sig" &&
        maintenance_hyprlock_official_signature "$workspace/gnupg" "$archive.sig" "$archive" || return 1
      joint_targets+=("installing $repo/$name ($installed -> $version)")
    else
      locker="$archive"
      joint_targets+=("installing $archive ($name) ($installed -> $version)")
    fi
    bsdtar -xOf "$archive" -- .PKGINFO | awk -F ' = ' -v name="$name" -v version="$version" '
      $1 == "pkgname" { names++; if (NF != 2 || $2 != name) bad = 1 }
      $1 == "pkgver" { versions++; if (NF != 2 || $2 != version) bad = 1 }
      END { exit !(names == 1 && versions == 1 && !bad) }
    ' || return 1
    archives+=("$archive")
    archive_targets+=("installing $archive ($name) ($installed -> $version)")
  done <<< "$rows"
  resolver=(pactrans --print-only --no-confirm --config="$workspace/pacman.conf" --dbpath="$workspace/db"
    --root="$scratch/root" --logfile=/dev/null --resolve-conflicts=none --resolve-replacements=all
    --skip-unresolvable=no --import-pgp-keys=no)
  preview=$("${resolver[@]}" --sysupgrade </dev/null 2>"$scratch/resolver.stderr") || resolver_status=$?
  [[ "$resolver_status" -eq 1 && "$(<"$scratch/resolver.stderr")" =~ $blocker ]] || return 1
  actual=$(maintenance_hyprlock_preview_targets <<< "$preview") && [[ -z "$actual" ]] || return 1

  preview=$("${resolver[@]}" --sysupgrade --file "$locker" </dev/null 2>"$scratch/resolver.stderr") || return 1
  [[ ! -s "$scratch/resolver.stderr" ]] || return 1
  actual=$(maintenance_hyprlock_preview_targets <<< "$preview") &&
    wanted=$(printf '%s\n' "${joint_targets[@]}" | sort) && [[ "$actual" == "$wanted" ]] || return 1

  preview=$("${resolver[@]}" --file "${archives[@]}" </dev/null 2>"$scratch/resolver.stderr") || return 1
  [[ ! -s "$scratch/resolver.stderr" ]] || return 1
  actual=$(maintenance_hyprlock_preview_targets <<< "$preview") &&
    wanted=$(printf '%s\n' "${archive_targets[@]}" | sort) && [[ "$actual" == "$wanted" ]]
)

maintenance_manifest_list() {
  jq -ser --arg commit "$candidate" '
    def path: type == "string" and test("\\A[A-Za-z0-9_.@+/-]+\\z") and
      (split("/") | all(.[]; length > 0 and . != "." and . != ".."));
    select(length == 1) | .[0] | select(keys == ["commit","entries","paths","schema_version"] and
      .schema_version == 1 and .commit == $commit and .paths == ["operations","capabilities","image/builder"] and
      (.entries | type == "array" and length > 0 and length <= 20000 and
        length == (map(.path) | unique | length) and all(.[];
          (.path | path and (. == "image" or test("\\A(operations|capabilities|image/builder)(/|\\z)"))) and
          (if .type == "directory" then keys == ["path","type"]
           elif .type == "file" then keys == ["executable","path","sha256","type"] and
             (.executable | type == "boolean") and (.sha256 | type == "string" and test("\\A[0-9a-f]{64}\\z"))
           elif .type == "symlink" then keys == ["path","target","type"] and
             (.target | type == "string" and test("\\A[A-Za-z0-9_.@+/-]+\\z") and (startswith("/") | not))
           else false end)))) |
    [.entries[] | [.path,.type,(.executable // false | tostring),(.sha256 // .target // "-")] | @tsv] |
    sort | .[]' -- "$1"
}

maintenance_inventory() {
  local listing="$1" kind path mode
  while IFS= read -r -d '' path && IFS= read -r -d '' kind && IFS= read -r -d '' mode; do
    [[ "$path" =~ ^[A-Za-z0-9_.@+/-]+$ && "$mode" =~ ^[0-7]{3,4}$ ]] || return 1
    case "$kind" in
      d) printf '%s\tdirectory\tfalse\n' "$path" ;;
      l) printf '%s\tsymlink\tfalse\n' "$path" ;;
      f) if (( 8#$mode & 0111 )); then mode=true; else mode=false; fi
        printf '%s\tfile\t%s\n' "$path" "$mode" ;;
      *) return 1 ;;
    esac
  done < "$listing"
}

maintenance_copy_candidate() {
  local source="$1" target="$2" path kind mode value
  timeout 60 runuser -u "$operator" -- find -P "$source" -mindepth 1 -printf '%P\0%y\0%m\0' > "$private/source.files" || return 1
  maintenance_inventory "$private/source.files" > "$private/source.inventory" &&
    sort -o "$private/source.inventory" "$private/source.inventory" &&
    cut -f 1-3 "$private/manifest.tsv" | cmp -s -- "$private/source.inventory" - || return 1
  mkdir -m 0755 -- "$target" || return 1
  while IFS=$'\t' read -r path kind mode value; do
    case "$kind" in
      directory) mkdir -m 0755 -- "$target/$path" || return 1 ;;
      file)
        maintenance_import "$source/$path" "$target/$path" 134217728 || return 1
        if [[ "$mode" == true ]]; then mode=0755; else mode=0644; fi
        chmod "$mode" -- "$target/$path" || return 1 ;;
    esac
  done < "$private/manifest.tsv"
  while IFS=$'\t' read -r path kind mode value; do
    [[ "$kind" == symlink ]] || continue
    timeout 60 runuser -u "$operator" -- readlink -z -- "$source/$path" > "$private/link" &&
      printf '%s\0' "$value" | cmp -s -- "$private/link" - && ln -s -- "$value" "$target/$path" || return 1
  done < "$private/manifest.tsv"
}

maintenance_git() {
  env -i PATH=/usr/bin HOME="$proof" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
    git --git-dir="$proof/git" "$@"
}

maintenance_verify_candidate() (
  local tree="$1" proof path kind mode value oid commit_tree root_tree image_tree partial resolved
  proof=$(mktemp -d -- "$private/.proof.XXXXXXXXXX") || return 1
  trap 'rm -rf -- "$proof"' EXIT
  maintenance_git init --bare --template= --object-format=sha1 -q || return 1
  [[ "$(maintenance_git hash-object -t commit --stdin < "$private/commit.object")" == "$candidate" ]] || return 1
  IFS=' ' read -r kind commit_tree < "$private/commit.object" || return 1
  [[ "$kind" == tree && "$commit_tree" =~ ^[0-9a-f]{40}$ ]] || return 1
  root_tree=$(maintenance_git hash-object -w -t tree --stdin < "$private/root.tree") &&
    [[ "$root_tree" == "$commit_tree" ]] || return 1
  image_tree=$(maintenance_git hash-object -w -t tree --stdin < "$private/image.tree") &&
    [[ "$(maintenance_git rev-parse "$root_tree:image")" == "$image_tree" ]] || return 1
  find -P "$tree" -mindepth 1 -printf '%P\0%y\0%m\0' > "$proof/files" &&
    maintenance_inventory "$proof/files" > "$proof/inventory" && sort -o "$proof/inventory" "$proof/inventory" &&
    cut -f 1-3 "$private/manifest.tsv" | cmp -s -- "$proof/inventory" - || return 1
  while IFS=$'\t' read -r path kind mode value; do
    case "$kind" in
      directory)
        # Git does not track empty working-tree directories.
        [[ -n "$(find "$tree/$path" -mindepth 1 -maxdepth 1 -print -quit)" ]] || return 1
        continue ;;
      file)
        [[ "$(maintenance_digest "$tree/$path")" == "$value" ]] || return 1
        oid=$(maintenance_git hash-object -w --no-filters -- "$tree/$path") || return 1
        if [[ "$mode" == true ]]; then mode=100755; else mode=100644; fi ;;
      symlink)
        resolved=$(realpath -e -- "$tree/$path") && [[ "$resolved" == "$tree/"* ]] || return 1
        readlink -z -- "$tree/$path" > "$proof/link" && printf '%s\0' "$value" | cmp -s -- "$proof/link" - || return 1
        oid=$(printf '%s' "$value" | maintenance_git hash-object -w --stdin) || return 1
        mode=120000 ;;
    esac
    printf '%s %s\t%s\0' "$mode" "$oid" "$path" >> "$proof/index-input" || return 1
  done < "$private/manifest.tsv"
  maintenance_git update-index -z --index-info < "$proof/index-input" && partial=$(maintenance_git write-tree) || return 1
  for path in operations capabilities; do
    oid=$(maintenance_git rev-parse "$root_tree:$path") && [[ "$(maintenance_git rev-parse "$partial:$path")" == "$oid" ]] || return 1
  done
  oid=$(maintenance_git rev-parse "$image_tree:builder") && [[ "$(maintenance_git rev-parse "$partial:image/builder")" == "$oid" ]] || return 1
  if [[ -n "${2:-}" ]]; then
    maintenance_git ls-tree -z "$partial" -- capabilities/desktop/lock/{apply,build-hyprlock,hyprlock,hyprlock/PKGBUILD} > "$2"
  fi
)
