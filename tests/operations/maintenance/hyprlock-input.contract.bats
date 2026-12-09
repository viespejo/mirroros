setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  source "$REPO_ROOT/operations/lib/maintenance/approved-input.sh"
  ACTION="$BATS_TEST_TMPDIR/action.json"
  EXPECTED="$BATS_TEST_TMPDIR/expected.json"
  SET="$BATS_TEST_TMPDIR/protected"
  LOCAL=hyprlock-mirroros-0.9.7-2.3-x86_64.pkg.tar.zst
  OFFICIAL=hyprgraphics-0.8.0-1-x86_64.pkg.tar.zst
  CALLS="$BATS_TEST_TMPDIR/package-manager.calls"
  mkdir -- "$SET"
  printf 'local archive fixture\n' > "$SET/$LOCAL"
  printf 'official archive fixture\n' > "$SET/$OFFICIAL"
  jq -n '{candidate:("a" * 40),registry_identity:("b" * 64),version:"0.9.7-2.3",
    installed:{"hyprlock-mirroros":"0.9.7-2.2",hyprgraphics:"0.7.0-1"},
    updates:[{name:"hyprgraphics",installed:"0.7.0-1",candidate:"0.8.0-1"}]}' > "$EXPECTED"
  jq --arg file "$LOCAL" --arg sum "$(maintenance_digest "$SET/$LOCAL")" '
    {schema_version:1,candidate,hyprlock:{file:$file,sha256:$sum,registry_identity,build_image:("sha256:" + ("c" * 64))}}' \
    -- "$EXPECTED" > "$SET/hyprlock-set.json"
  jq --arg archive "$OFFICIAL" --arg sum "$(maintenance_digest "$SET/$OFFICIAL")" \
    --arg manifest "$(maintenance_digest "$SET/hyprlock-set.json")" '
    {kind:"arch-upgrade-hyprlock",candidate,manifest_sha256:$manifest,packages:[
      (.hyprlock + {name:"hyprlock-mirroros",installed:"0.9.7-2.2",version:"0.9.7-2.3"}),
      {name:"hyprgraphics",repo:"extra",file:$archive,sha256:$sum,installed:"0.7.0-1",version:"0.8.0-1"}]}' \
    -- "$SET/hyprlock-set.json" > "$ACTION"
  APPROVED=$(maintenance_digest "$ACTION")
}

additions_fixture() {
  ADDITION=cjson-1.7.19-1-x86_64.pkg.tar.zst
  mkdir -- "$SET/sync"
  printf 'reviewed sync fixture\n' > "$SET/sync/extra.db"
  printf 'addition archive fixture\n' > "$SET/$ADDITION"
  jq --arg sync "$(maintenance_digest "$SET/sync/extra.db")" '
    . + {inventory_sha256:("1" * 64),explicit_sha256:("2" * 64),sync:[{repo:"extra",sha256:$sync}],
      resolved:[{name:"hyprgraphics",repo:"extra",installed:"0.7.0-1",version:"0.8.0-1"},
        {name:"cjson",repo:"extra",installed:null,version:"1.7.19-1"}]}' \
    "$EXPECTED" > "$EXPECTED.new" && mv "$EXPECTED.new" "$EXPECTED"
  jq --slurpfile expected "$EXPECTED" --arg archive "$ADDITION" --arg sum "$(maintenance_digest "$SET/$ADDITION")" '
    .kind = "arch-upgrade-hyprlock-additions" |
    . + ($expected[0] | {inventory_sha256,explicit_sha256,sync}) |
    .packages += [{name:"cjson",repo:"extra",file:$archive,sha256:$sum,installed:null,version:"1.7.19-1"}]' \
    "$ACTION" > "$ACTION.new" && mv "$ACTION.new" "$ACTION"
  APPROVED=$(maintenance_digest "$ACTION")
}

check_additions() {
  maintenance_hyprlock_additions_input_valid "$1" "$2" "$EXPECTED" "$SET"
}

@test "the separate additions input binds protected archives and a complete reviewed sync view" {
  additions_fixture
  check_additions "$ACTION" "$APPROVED"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}

@test "new approval cannot authorize other resolved targets, baseline drift or unknown options" {
  additions_fixture
  for change in '.packages[-1].name = "unrelated"' '.packages[-1].installed = "1"' '.packages[-1].repo = "core"' \
    '.packages[-1].version = "99"' '.packages |= del(.[1])' '.explicit_sha256 = ("3" * 64)' \
    '.inventory_sha256 = ("4" * 64)' '.sync[0].sha256 = ("5" * 64)' '.options = ["--asdeps"]'; do
    jq "$change" "$ACTION" > "$ACTION.changed"
    run check_additions "$ACTION.changed" "$(maintenance_digest "$ACTION.changed")"
    [ "$status" -ne 0 ]
  done
  [ ! -e "$CALLS" ]
}

@test "additions input rejects drifted protected bytes and extra repository files" {
  additions_fixture
  touch "$SET/sync/core.db"
  run check_additions "$ACTION" "$APPROVED"
  [ "$status" -ne 0 ]
  rm "$SET/sync/core.db"
  mv "$SET/sync/extra.db" "$BATS_TEST_TMPDIR/extra.db"
  ln -s "$BATS_TEST_TMPDIR/extra.db" "$SET/sync/extra.db"
  run check_additions "$ACTION" "$APPROVED"
  [ "$status" -ne 0 ]
  rm "$SET/sync/extra.db"
  mv "$BATS_TEST_TMPDIR/extra.db" "$SET/sync/extra.db"
  printf 'changed\n' >> "$SET/$ADDITION"
  run check_additions "$ACTION" "$APPROVED"
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}

@test "protected preparation independently reproduces the ABI failure and the required chain" {
  additions_fixture
  local live="$BATS_TEST_TMPDIR/live" parent="$BATS_TEST_TMPDIR/attempt" keys="$BATS_TEST_TMPDIR/keys" workspace
  mkdir -p -- "$live/"{local,sync} "$parent" "$keys"
  printf 'copyable inventory\n' > "$live/local/fixture"
  cp "$SET/sync/extra.db" "$live/sync/extra.db"
  printf 'keyring fixture\n' > "$keys/pubring.gpg"
  printf 'trust fixture\n' > "$keys/trustdb.gpg"
  printf '%s\n' 'hyprgraphics 0.7.0-1' 'hyprlock-mirroros 0.9.7-2.2' > "$live/inventory"
  printf '%s\n' hyprlock-mirroros > "$live/explicit"
  jq --arg inventory "$(maintenance_digest "$live/inventory")" --arg explicit "$(maintenance_digest "$live/explicit")" '
    .inventory_sha256 = $inventory | .explicit_sha256 = $explicit' "$ACTION" > "$ACTION.new"
  mv "$ACTION.new" "$ACTION"
  APPROVED=$(maintenance_digest "$ACTION")
  jq '{candidate,registry_identity,version,updates}' "$EXPECTED" > "$EXPECTED.context"
  pacman-conf() {
    case "${1:-}" in
      --repo-list) printf 'extra\n' ;;
      DBPath) printf '%s/\n' "$live" ;;
      GPGDir) printf '%s/\n' "$keys" ;;
      '') printf '[options]\nDBPath = %s/\nGPGDir = %s/\n[extra]\n' "$live" "$keys" ;;
      *) return 1 ;;
    esac
  }
  maintenance_import() {
    [[ "$1" == "$SET/"* ]] || return 1
    command cp -- "$1" "$2"
  }
  pacman() {
    [[ "$1" == --config && "$2" == "$parent/"*/pacman.conf && "$3" == --dbpath && "$4" == "$parent/"*/db ]] || return 1
    case "$5" in
      -Q) head -- "$live/inventory" ;;
      -Qqe) head -- "$live/explicit" ;;
      *) return 1 ;;
    esac
  }
  pactrans() {
    [[ "$1" == --print-only && " $* " == *' --import-pgp-keys=no '* ]] || return 1
    if [[ "${*: -1}" == --sysupgrade ]]; then
      printf '%s\n' "error: missing dependency 'libhyprgraphics.so=6-64' for package 'hyprlock-mirroros'" >&2
      if [[ ${SECOND_BLOCKER:-} == yes ]]; then printf '%s\n' 'error: unexpected conflict' >&2; fi
      return 1
    fi
    printf '%s\n' 'installing extra/hyprgraphics (0.7.0-1 -> 0.8.0-1)' \
      "installing extra/${ADDITION_TARGET:-cjson} (1.7.19-1)" \
      "installing ${*: -1} (hyprlock-mirroros) (0.9.7-2.2 -> 0.9.7-2.3)"
  }
  bsdtar() {
    [[ "$1" == -xOf && "$2" == "$parent/"*/db/sync/extra.db && "$3" == -- ]] || return 1
    case "$4" in
      hyprgraphics-0.8.0-1/desc)
        printf '%s\n' '%DEPENDS%' "${REQUIRED_DEPENDENCY:-cjson>=1}" 'libEGL.so=1-64' 'libGLESv2.so=2-64'
        if [[ ${INVALID_DEPENDENCY:-} == yes ]]; then printf '%s\n' 'invalid/name'; fi
        printf '\n' ;;
      */desc) printf '%%NAME%%\nfixture\n' ;;
      *) return 1 ;;
    esac
  }
  workspace=$(maintenance_hyprlock_additions_prepare "$ACTION" "$APPROVED" "$SET" "$parent" "$EXPECTED.context")
  jq -e 'any(.resolved[]; .name == "cjson" and .installed == null)' "$workspace/expected.json"
  cmp "$workspace/db/sync/extra.db" "$SET/sync/extra.db"
  for scenario in 'REQUIRED_DEPENDENCY=other' 'REQUIRED_DEPENDENCY=CJSON' 'INVALID_DEPENDENCY=yes' \
    'SECOND_BLOCKER=yes' 'ADDITION_TARGET=unrelated'; do
    local "${scenario?}"
    run maintenance_hyprlock_additions_prepare "$ACTION" "$APPROVED" "$SET" "$parent" "$EXPECTED.context"
    [ "$status" -ne 0 ]
    unset "${scenario%%=*}"
  done
}

@test "additions archive verification checks both official signatures and every package identity" {
  additions_fixture
  WORK="$BATS_TEST_TMPDIR/additions-work"
  mkdir -p -- "$WORK/gnupg"
  bsdtar() {
    local name ver archive
    if [[ "$2" == "$SET/sync/extra.db" ]]; then
      case "$4" in
        hyprgraphics-0.8.0-1/desc) name=hyprgraphics ver=0.8.0-1 archive="$OFFICIAL" ;;
        cjson-1.7.19-1/desc) name=cjson ver=1.7.19-1 archive="$ADDITION" ;;
        *) return 1 ;;
      esac
      printf '%%NAME%%\n%s\n%%VERSION%%\n%s\n%%FILENAME%%\n%s\n%%SHA256SUM%%\n%s\n%%PGPSIG%%\nc2lnCg==\n' \
        "$name" "$ver" "$archive" "$(maintenance_digest "$SET/$archive")"
    else
      case "${2##*/}:$4" in
        "$LOCAL:.PKGINFO") name=hyprlock-mirroros ver=0.9.7-2.3 ;;
        "$OFFICIAL:.PKGINFO") name=hyprgraphics ver=0.8.0-1 ;;
        "$ADDITION:.PKGINFO") name="${ADDITION_NAME:-cjson}" ver=1.7.19-1 ;;
        *) return 1 ;;
      esac
      printf 'pkgname = %s\npkgver = %s\n' "$name" "$ver"
    fi
  }
  gpg() {
    local archive="${@: -1}" signature="${@: -2:1}" trust=FULLY
    [[ "$3" == "$WORK/gnupg" && -f "$archive" && "$signature" == "$WORK/"*/"${archive##*/}.sig" ]] || return 1
    grep -Fxq sig "$signature" || return 1
    printf '%s\n' "${archive##*/}" >> "$WORK/signature.calls"
    if [[ "${archive##*/}" == "$ADDITION" ]]; then trust="${ADDITION_TRUST:-FULLY}"; fi
    printf '[GNUPG:] VALIDSIG fixture\n[GNUPG:] TRUST_%s 0 pgp\n' "$trust"
  }
  maintenance_hyprlock_additions_verify_archives "$ACTION" "$APPROVED" "$EXPECTED" "$SET" "$WORK"
  [ "$(<"$WORK/signature.calls")" = "$OFFICIAL"$'\n'"$ADDITION" ]
  ADDITION_TRUST=NEVER run maintenance_hyprlock_additions_verify_archives "$ACTION" "$APPROVED" "$EXPECTED" "$SET" "$WORK"
  [ "$status" -ne 0 ]
  ADDITION_NAME=other run maintenance_hyprlock_additions_verify_archives "$ACTION" "$APPROVED" "$EXPECTED" "$SET" "$WORK"
  [ "$status" -ne 0 ]
  [ ! -e "$CALLS" ]
}

pacman() {
  local config="${2:-}" snapshot
  snapshot="${config%/pacman.conf}"
  if [[ $# -eq 5 && "$1" == --config && -n "${PARENT:-}" && "$snapshot" == "$PARENT/"* && "$3" == --dbpath &&
    "$4" == "$snapshot/db" && "$5" == -Q && -f "$snapshot/db/local/inventory" ]]; then
    printf '%s\n' "$4" >> "$BATS_TEST_TMPDIR/inventory.calls"
    command head -- "$snapshot/db/local/inventory"
    return
  fi
  printf '%s\n' "$*" >> "$CALLS"
  return 1
}

pacman-conf() {
  [[ $# -eq 0 ]] || return 1
  printf '[options]\nDBPath = %s\nGPGDir = %s\nLocalFileSigLevel = Optional\n[extra]\n' "$SYSTEM_DB" "$SYSTEM_KEYS"
}

timeout() {
  [[ "$1" == 60 ]] || return 1
  shift
  "$@"
}

runuser() {
  [[ "$1" == -u && "$2" == mirroros-test && "$3" == -- && "$4" == head && "$5" == -c &&
    "$7" == -- && "$8" == "$SET/"* ]] || return 1
  printf '%s\n' "$8" >> "$BATS_TEST_TMPDIR/import.calls"
  shift 3
  command "$@"
}

cp() {
  command cp "$@" || return 1
  if [[ "${CHANGE_DB:-}" == yes && "${2:-}" == -- && "${3:-}" == "$SYSTEM_DB/local" ]]; then
    printf 'concurrent update\n' >> "$SYSTEM_DB/local/inventory"
  fi
}

gpg() {
  printf '%s\n' "${@: -1}" >> "$WORK/signature.calls"
  [[ "$1" == --no-options && "$2" == --homedir && "$3" == "$WORK/gnupg" &&
    "${*: -3:1}" == --verify && "${@: -2:1}" == "${@: -1}.sig" && "${@: -1}" == */"$OFFICIAL" ]] || return 1
  grep -Fxq 'signature fixture' "${@: -2:1}" || return 1
  printf '[GNUPG:] VALIDSIG fixture\n[GNUPG:] TRUST_%s 0 pgp\n' "${TRUST:-FULLY}"
  if [[ -n "${BAD_SIGNATURE:-}" ]]; then printf '[GNUPG:] %s fixture\n' "$BAD_SIGNATURE"; fi
  return "${SIGNATURE_STATUS:-0}"
}

bsdtar() {
  if [[ "$1" == -xOf && -n "${PARENT:-}" && "$2" == "$PARENT/"*/db/sync/extra.db &&
    "$3" == -- && "$4" == hyprgraphics-0.8.0-1/desc ]]; then
    command head -n 100 -- "$2"
    return
  fi
  [[ "$1" == -xOf && "$3" == -- && "$4" == .PKGINFO ]] || return 1
  case "${2##*/}" in
    "$LOCAL") printf 'pkgname = hyprlock-mirroros\npkgver = %s\n' "${LOCAL_VERSION:-0.9.7-2.3}" ;;
    "$OFFICIAL") printf 'pkgname = %s\npkgver = 0.8.0-1\n' "${OFFICIAL_NAME:-hyprgraphics}" ;;
    *) return 1 ;;
  esac
  if [[ -n "${EXTRA_FIELD:-}" ]]; then printf '%s\n' "$EXTRA_FIELD"; fi
  return "${EXTRACT_STATUS:-0}"
}

pactrans() {
  printf '%s\n' "$@" >> "$WORK/resolver.calls"
  [[ $# -ge 11 && "$1" == --print-only && "$2" == --no-confirm &&
    "$3" == "--config=$WORK/pacman.conf" && "$4" == "--dbpath=$WORK/db" &&
    "$5" == "--root=$WORK/"*/root && "$6" == --logfile=/dev/null &&
    "$7" == --resolve-conflicts=none && "$8" == --resolve-replacements=all &&
    "$9" == --skip-unresolvable=no && "${10}" == --import-pgp-keys=no ]] || return 2
  shift 10
  printf 'Resolving dependencies...\nChecking package conflicts...\n'
  if [[ "$1" == --sysupgrade ]]; then
    if [[ $# -eq 1 ]]; then
      printf '%s\n' "${BASELINE_DIAGNOSTIC-error: missing dependency 'libhyprgraphics.so=6-64' for package 'hyprlock-mirroros'}" >&2
      if [[ -n "${BASELINE_ROW:-}" ]]; then printf '%s\n' "$BASELINE_ROW"; fi
      return "${BASELINE_STATUS:-1}"
    fi
    [[ $# -eq 3 && "$2" == --file && "$3" == "$WORK/"*/"$LOCAL" ]] || return 2
    if [[ -z "${OMIT_JOINT_OFFICIAL:-}" ]]; then
      printf 'installing %s/%s (0.7.0-1 -> %s)\n' "${JOINT_REPO:-extra}" "${JOINT_NAME:-hyprgraphics}" "${JOINT_VERSION:-0.8.0-1}"
    fi
    printf 'installing %s (hyprlock-mirroros) (0.9.7-2.2 -> 0.9.7-2.3)\n' "$3"
    if [[ -n "${JOINT_EXTRA:-}" ]]; then printf '%s\n' "$JOINT_EXTRA"; fi
    return "${JOINT_STATUS:-0}"
  fi
  [[ $# -eq 3 && "$1" == --file ]] || return 2
  local locker="$2" official="$3"
  [[ "$locker" == "$WORK/"*/"$LOCAL" && "$official" == "$WORK/"*/"$OFFICIAL" &&
    -f "$official.sig" && ! -e "$locker.sig" ]] || return 2
  if [[ -z "${OMIT_OFFICIAL:-}" ]]; then
    printf 'installing %s (hyprgraphics) (0.7.0-1 -> %s)\n' "${RESOLVED_FILE:-$official}" "${RESOLVED_VERSION:-0.8.0-1}"
  fi
  printf 'installing %s (hyprlock-mirroros) (0.9.7-2.2 -> 0.9.7-2.3)\n' "$locker"
  if [[ -n "${EXTRA_ROW:-}" ]]; then printf '%s\n' "$EXTRA_ROW"; fi
  if [[ -n "${RESOLVER_WARNING:-}" ]]; then printf '%s\n' "$RESOLVER_WARNING" >&2; fi
  printf '\nDownload Size:    0.00 B\nInstalled Size:   789.99 M\nSize Delta:       -11.81 M\n'
}

setup_verify() {
  WORK="$BATS_TEST_TMPDIR/work"
  mkdir -p -- "$WORK/db/local" "$WORK/gnupg" "$WORK/signatures"
  printf '[options]\nGPGDir = %s/gnupg\n' "$WORK" > "$WORK/pacman.conf"
  printf 'signature fixture\n' > "$WORK/signatures/$OFFICIAL.sig"
}

verify_archives() {
  maintenance_hyprlock_verify "$ACTION" "$APPROVED" "$EXPECTED" "$SET" "$WORK"
}

setup_prepare() {
  SYSTEM_DB="$BATS_TEST_TMPDIR/system/db"
  SYSTEM_KEYS="$BATS_TEST_TMPDIR/system/gnupg"
  PARENT="$BATS_TEST_TMPDIR/private"
  CONTEXT="$BATS_TEST_TMPDIR/context.json"
  operator=mirroros-test
  mkdir -p -- "$SYSTEM_DB/local" "$SYSTEM_DB/sync" "$SYSTEM_KEYS" "$PARENT"
  printf 'hyprgraphics 0.7.0-1\nhyprlock-mirroros 0.9.7-2.2\n' > "$SYSTEM_DB/local/inventory"
  printf 'public fixture\n' > "$SYSTEM_KEYS/pubring.kbx"
  printf 'trust fixture\n' > "$SYSTEM_KEYS/trustdb.gpg"
  printf 'never copy this\n' > "$SYSTEM_KEYS/private.fixture"
  printf '%%NAME%%\nhyprgraphics\n\n%%VERSION%%\n0.8.0-1\n\n%%FILENAME%%\n%s\n\n%%SHA256SUM%%\n%s\n\n%%PGPSIG%%\n%s\n' \
    "$OFFICIAL" "$(maintenance_digest "$SET/$OFFICIAL")" "$(printf 'signature fixture\n' | base64)" > "$SYSTEM_DB/sync/extra.db"
  jq 'del(.installed)' -- "$EXPECTED" > "$CONTEXT"
}

prepare_archives() {
  maintenance_hyprlock_prepare "$ACTION" "$APPROVED" "$SET" "$PARENT" "$CONTEXT"
}

reject_action() {
  jq "$1" -- "$ACTION" > "$BATS_TEST_TMPDIR/changed.json"
  run maintenance_hyprlock_input_valid "$BATS_TEST_TMPDIR/changed.json" \
    "$(maintenance_digest "$BATS_TEST_TMPDIR/changed.json")" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  [ ! -e "$CALLS" ]
}

@test "the isolated input validator accepts only the approved B-bound archive set" {
  maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ ! -e "$CALLS" ]
}

@test "the plan validator rejects a verifier payload without the approved plan envelope" {
  plan="$BATS_TEST_TMPDIR/plan.json"
  jq --arg path "$SET" --arg sum "$APPROVED" '{
    schema_version:1,ready:true,blockers:[],risks:[],mode:"maintenance",candidate,
    run_id:"00000000-0000-0000-0000-000000000001",active:{exact:true,legacy:false},
    staged:{directory:$path,manifest:($path + "/manifest.json"),sha256:$sum},
    arch:{available:true,blockers:[],updates},packages:{user_managed:[]},restart:"reboot-required",
    actions:[{kind:"arch-upgrade",updates},{kind:"configure",revision:.candidate,packages:[]},
      {kind:"activate",revision:.candidate},{kind:"verify"}]}' -- "$EXPECTED" > "$plan"
  maintenance_plan_valid "$plan"
  jq --slurpfile action "$ACTION" '.actions[0] = $action[0]' -- "$plan" > "$BATS_TEST_TMPDIR/joint-plan.json"
  run maintenance_plan_valid "$BATS_TEST_TMPDIR/joint-plan.json"
  [ "$status" -ne 0 ]
  additions_fixture
  check_additions "$ACTION" "$APPROVED"
  jq --arg path "$SET" --slurpfile action "$ACTION" '
    .actions[0] = ($action[0] | del(.candidate) | .directory = $path)' -- "$plan" > "$BATS_TEST_TMPDIR/additions-plan.json"
  maintenance_plan_valid "$BATS_TEST_TMPDIR/additions-plan.json"
  jq '.actions |= [{kind:"arch-upgrade",updates:[]}] + .' "$BATS_TEST_TMPDIR/additions-plan.json" > "$BATS_TEST_TMPDIR/double-plan.json"
  run maintenance_plan_valid "$BATS_TEST_TMPDIR/double-plan.json"
  [ "$status" -ne 0 ]
}

@test "the input validator rejects a changed approval and an altered manifest" {
  printf '\n' >> "$ACTION"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  APPROVED=$(maintenance_digest "$ACTION")
  printf '\n' >> "$SET/hyprlock-set.json"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  [ ! -e "$CALLS" ]
}

@test "fresh approval cannot authorize unknown fields, wrong B or mismatched recipe" {
  for mutation in '.flags = ["--nodeps"]' '.kind = "arch-upgrade"' '.candidate = ("d" * 40)' \
    '.packages[0].registry_identity = ("e" * 64)' '.packages[0].build_image = "latest"' \
    '.packages[0].build_image = ("sha256:" + ("e" * 64))' '.packages[0].version = "0.9.7-2.4"'; do
    reject_action "$mutation"
  done
}

@test "the input validator rejects stale inventory, missing official targets and unknown targets" {
  for mutation in '.packages[1].version = "0.9.0-1"' '.packages[1].installed = "0.7.1-1"' \
    '.packages |= .[:1]' '.packages += [.packages[1]]' '.packages[1].repo = "custom"' \
    '.packages[1].name = "unrelated"' '.packages[0].name = "another-local-package"'; do
    reject_action "$mutation"
  done
  jq 'del(.installed.hyprgraphics)' -- "$EXPECTED" > "$BATS_TEST_TMPDIR/new-target.json"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$BATS_TEST_TMPDIR/new-target.json" "$SET"
  [ "$status" -eq 1 ]
  [ ! -e "$CALLS" ]
}

@test "the input validator rejects paths and duplicate archive basenames" {
  for mutation in '.packages[1].file |= "../" + .' '.packages[1].file |= "/" + .' \
    '.packages[1].file |= "subdir/" + .' '.packages[1].file |= . + "\n"' \
    '.packages[1].file = .packages[0].file'; do
    reject_action "$mutation"
  done
}

@test "the input validator rejects unexpected, altered, missing and symlinked archive entries" {
  touch -- "$SET/.unexpected"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  rm -- "$SET/.unexpected"
  mv -- "$SET/$OFFICIAL" "$BATS_TEST_TMPDIR/original"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  ln -s -- "$BATS_TEST_TMPDIR/original" "$SET/$OFFICIAL"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  rm -- "$SET/$OFFICIAL"
  printf 'tampered\n' > "$SET/$OFFICIAL"
  run maintenance_hyprlock_input_valid "$ACTION" "$APPROVED" "$EXPECTED" "$SET"
  [ "$status" -eq 1 ]
  [ ! -e "$CALLS" ]
}

@test "preparation builds a protected workspace from runner sources and operator-read archives" {
  setup_prepare
  WORK=$(prepare_archives)
  [ "$(stat -c %a -- "$WORK")" = 700 ]
  grep -Fxq -- "$WORK/db" "$BATS_TEST_TMPDIR/inventory.calls"
  grep -Fxq -- "GPGDir = $WORK/gnupg" "$WORK/pacman.conf"
  grep -Fxq -- 'LocalFileSigLevel = Optional' "$WORK/pacman.conf"
  [ "$(wc -l < "$BATS_TEST_TMPDIR/import.calls")" -eq 3 ]
  [ ! -e "$WORK/gnupg/private.fixture" ]
  [ ! -e "$WORK/signatures/$LOCAL.sig" ]
  [ "$(<"$WORK/db.sha256")" = "$(maintenance_hyprlock_db_digest "$SYSTEM_DB")" ]
  printf 'changed source archive\n' >> "$SET/$OFFICIAL"
  maintenance_hyprlock_verify "$ACTION" "$APPROVED" "$WORK/expected.json" "$WORK/archives" "$WORK"
  [ ! -e "$CALLS" ]
}

@test "preparation rejects a locked database and a source that changes during copying" {
  setup_prepare
  touch -- "$SYSTEM_DB/db.lck"
  run prepare_archives
  [ "$status" -eq 1 ]
  rm -- "$SYSTEM_DB/db.lck"
  CHANGE_DB=yes run prepare_archives
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/import.calls" ]
  [ -z "$(find "$PARENT" -mindepth 1 -print)" ]
}

@test "preparation rejects an incomplete keyring or archive set and a changed official database digest" {
  setup_prepare
  mv -- "$SYSTEM_KEYS/trustdb.gpg" "$BATS_TEST_TMPDIR/trustdb"
  run prepare_archives
  [ "$status" -eq 1 ]
  mv -- "$BATS_TEST_TMPDIR/trustdb" "$SYSTEM_KEYS/trustdb.gpg"
  mv -- "$SET/$OFFICIAL" "$BATS_TEST_TMPDIR/official"
  run prepare_archives
  [ "$status" -eq 1 ]
  mv -- "$BATS_TEST_TMPDIR/official" "$SET/$OFFICIAL"
  printf '\n%%SHA256SUM%%\n%064d\n' 0 >> "$SYSTEM_DB/sync/extra.db"
  run prepare_archives
  [ "$status" -eq 1 ]
  [ -z "$(find "$PARENT" -mindepth 1 -print)" ]
  [ ! -e "$CALLS" ]
}

@test "preparation rejects an approved path traversal before calling the operator import" {
  setup_prepare
  jq '.packages[1].file |= "../" + .' -- "$ACTION" > "$BATS_TEST_TMPDIR/traversal.json"
  ACTION="$BATS_TEST_TMPDIR/traversal.json"
  APPROVED=$(maintenance_digest "$ACTION")
  run prepare_archives
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/import.calls" ]
  [ -z "$(find "$PARENT" -mindepth 1 -print)" ]
}

@test "the isolated verifier accepts trusted official archives and the exact print-only resolution" {
  setup_verify
  verify_archives
  [ "$(wc -l < "$WORK/signature.calls")" -eq 1 ]
  [ "$(grep -Fxc -- '--print-only' "$WORK/resolver.calls")" -eq 3 ]
  [ "$(grep -Fxc -- '--sysupgrade' "$WORK/resolver.calls")" -eq 2 ]
  [ ! -e "$CALLS" ]
  [ -z "$(find "$WORK" -maxdepth 1 -name '.hyprlock.*' -print)" ]
}

@test "an isolated KEYEXPIRED status does not invalidate a trusted official signature" {
  setup_verify
  for trust in FULLY ULTIMATE; do
    TRUST="$trust" BAD_SIGNATURE=KEYEXPIRED run verify_archives
    [ "$status" -eq 0 ]
  done
}

@test "missing invalid expired and untrusted official signatures stop before resolution" {
  setup_verify
  TRUST=MARGINAL run verify_archives
  [ "$status" -eq 1 ]
  SIGNATURE_STATUS=1 run verify_archives
  [ "$status" -eq 1 ]
  for signature_status in EXPKEYSIG EXPSIG REVKEYSIG BADSIG ERRSIG VALIDSIG TRUST_FULLY; do
    BAD_SIGNATURE="$signature_status" run verify_archives
    [ "$status" -eq 1 ]
  done
  rm -- "$WORK/signatures/$OFFICIAL.sig"
  run verify_archives
  [ "$status" -eq 1 ]
  [ ! -e "$WORK/resolver.calls" ]
  [ ! -e "$CALLS" ]
}

@test "wrong archive identities duplicate metadata and extraction errors stop before resolution" {
  setup_verify
  OFFICIAL_NAME=unrelated run verify_archives
  [ "$status" -eq 1 ]
  LOCAL_VERSION=0.9.7-2.4 run verify_archives
  [ "$status" -eq 1 ]
  EXTRA_FIELD='pkgname = hyprlock-mirroros' run verify_archives
  [ "$status" -eq 1 ]
  EXTRACT_STATUS=1 run verify_archives
  [ "$status" -eq 1 ]
  [ ! -e "$WORK/resolver.calls" ]
  [ ! -e "$CALLS" ]
}

@test "official-only resolution must fail solely for the Hyprlock ABI blocker" {
  setup_verify
  for diagnostic in "error: missing dependency 'other.so=6-64' for package 'hyprlock-mirroros'" \
    "error: missing dependency 'libhyprgraphics.so=6-64' for package 'other-locker'" \
    $'error: missing dependency \'libhyprgraphics.so=6-64\' for package \'hyprlock-mirroros\'\nerror: additional blocker'; do
    BASELINE_DIAGNOSTIC="$diagnostic" run verify_archives
    [ "$status" -eq 1 ]
  done
  BASELINE_STATUS=0 BASELINE_DIAGNOSTIC='' run verify_archives
  [ "$status" -eq 1 ]
  BASELINE_STATUS=2 run verify_archives
  [ "$status" -eq 1 ]
  BASELINE_ROW='removing local/starship (1.0-1)' run verify_archives
  [ "$status" -eq 1 ]
  [ "$(grep -Fxc -- '--print-only' "$WORK/resolver.calls")" -eq 6 ]
  [ ! -e "$CALLS" ]
}

@test "the joint preview must contain the complete official upgrade and only the approved locker" {
  setup_verify
  JOINT_REPO=core run verify_archives
  [ "$status" -eq 1 ]
  JOINT_NAME=unrelated run verify_archives
  [ "$status" -eq 1 ]
  JOINT_VERSION=0.8.1-1 run verify_archives
  [ "$status" -eq 1 ]
  OMIT_JOINT_OFFICIAL=true run verify_archives
  [ "$status" -eq 1 ]
  JOINT_EXTRA='installing extra/dependency (1.2-3)' run verify_archives
  [ "$status" -eq 1 ]
  JOINT_EXTRA='removing local/starship (1.0-1)' run verify_archives
  [ "$status" -eq 1 ]
  JOINT_STATUS=1 run verify_archives
  [ "$status" -eq 1 ]
  [ "$(grep -Fxc -- '--print-only' "$WORK/resolver.calls")" -eq 14 ]
  [ ! -e "$CALLS" ]
}

@test "the print-only preview rejects removals new dependencies and other divergences" {
  setup_verify
  for EXTRA_ROW in 'removing local/starship (1.0-1)' 'installing extra/dependency (1.2-3)' 'unknown resolver output'; do
    EXTRA_ROW="$EXTRA_ROW" run verify_archives
    [ "$status" -eq 1 ]
  done
  OMIT_OFFICIAL=true run verify_archives
  [ "$status" -eq 1 ]
  RESOLVED_VERSION=0.8.1-1 run verify_archives
  [ "$status" -eq 1 ]
  RESOLVED_FILE="/other/$OFFICIAL" run verify_archives
  [ "$status" -eq 1 ]
  RESOLVER_WARNING='unrecognized warning' run verify_archives
  [ "$status" -eq 1 ]
  [ ! -e "$CALLS" ]
}
