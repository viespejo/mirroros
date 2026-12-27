#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  source "$REPO_ROOT/operations/lib/maintenance-root.sh"
  source "$REPO_ROOT/operations/lib/maintenance/approved-input.sh"
  source "$REPO_ROOT/operations/lib/maintenance/execution.sh"
  maintenance_trusted_path() { [[ -e "$1" ]]; }
  ROOT="$BATS_TEST_TMPDIR/root"
  BASE="$ROOT/usr/local/lib/mirroros"
  A=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  RUN=12345678-1234-1234-1234-123456789012
  CURRENT="$BASE/revisions/$A/operations/maintenance"
  STATE="$ROOT/var/lib/mirroros/maintenance/state.json"
  SUMMARY="$ROOT/var/log/mirroros/maintenance/$RUN/summary.json"
  CHECKOUT="$BATS_TEST_TMPDIR/checkout"
  INPUTS="$BATS_TEST_TMPDIR/inputs"
  PLAN="$INPUTS/plan.json"
  export CALLS="$BATS_TEST_TMPDIR/calls" CONFIGURE_FAIL="$BATS_TEST_TMPDIR/configure-fail"
  export SUDO_USER=test-maintainer SUDO_UID=1000
  mkdir -p "$BASE/revisions/$A/operations" "$ROOT/usr/local/bin" "$INPUTS" \
    "$CHECKOUT/operations/lib/maintenance" "$CHECKOUT/capabilities/system/maintenance" "$CHECKOUT/image/builder" \
    "$CHECKOUT/targets/example"
  ln -s "revisions/$A" "$BASE/current"
  ln -s "$BASE/current/operations/configure" "$ROOT/usr/local/bin/mirroros-configure"
  printf '%s\n' '#!/usr/bin/bash' 'printf "configure\n" >> "$CALLS"' \
    'printf "== 1/1 desktop/example ==\n"' \
    'if [[ ${MIRROROS_MAINTENANCE_REVIEWED_CATALOG:-} == 1 ]]; then printf "configure-reviewed-catalog\n" >> "$CALLS"; fi' \
    '[[ ! -e "$CONFIGURE_FAIL" ]]' > "$CHECKOUT/operations/configure"
  printf '#!/usr/bin/bash\nexit 0\n' > "$CHECKOUT/operations/maintenance"
  chmod +x "$CHECKOUT/operations/"{configure,maintenance}
  touch "$CHECKOUT/operations/lib/maintenance-root.sh" "$CHECKOUT/operations/lib/maintenance/"{approved-input.sh,execution.sh,main.mjs}
  printf '%s\n' '{"schema_version":1,"packages":[]}' > "$CHECKOUT/capabilities/system/maintenance/external-packages.json"
  printf '\xff\x00' > "$CHECKOUT/capabilities/data"
  ln -s ../capabilities/data "$CHECKOUT/operations/data"
  printf 'builder\n' > "$CHECKOUT/image/builder/script"
  printf '{}\n' > "$CHECKOUT/targets/example/target.json"
  if [[ "$BATS_TEST_NAME" == *hyprlock* ]]; then
    maintenance_hyprlock_attended() { :; }
    maintenance_hyprlock_prepare() { test_hyprlock_prepare "$@"; }
    maintenance_hyprlock_verify() { [[ "${HYPRLOCK_RESULT:-}" != invalid ]]; }
    local lock="$CHECKOUT/capabilities/desktop/lock"
    mkdir -p "$lock/hyprlock"
    printf 'pkgver=2\npkgrel=1\n' > "$lock/hyprlock/PKGBUILD"
    touch "$lock/apply" "$lock/build-hyprlock"
    cp "$REPO_ROOT/capabilities/system/maintenance/external-packages.json" \
      "$CHECKOUT/capabilities/system/maintenance/external-packages.json"
  fi
  git -C "$CHECKOUT" init -q
  git -C "$CHECKOUT" add .
  git -C "$CHECKOUT" -c user.name=test -c user.email=test@example.test commit -qm candidate
  CANDIDATE=$(git -C "$CHECKOUT" rev-parse HEAD)
  node --input-type=module - "$REPO_ROOT" "$CHECKOUT" "$CANDIDATE" "$INPUTS" > "$INPUTS/staged.json" <<'JS'
const [root, checkout, candidate, inputs] = process.argv.slice(2);
const { repository, stageCandidate } = await import(`${root}/operations/lib/maintenance/revision.mjs`);
console.log(JSON.stringify(stageCandidate(repository(checkout), candidate, inputs)));
JS
  jq -n --arg run "$RUN" --arg a "$A" --arg b "$CANDIDATE" --slurpfile staged "$INPUTS/staged.json" '
    {schema_version:1, run_id:$run, ready:true, blockers:[], risks:[], state:null, iso:null,
     active:{revision:$a, commit:$a, exact:true, legacy:false}, candidate:$b, mode:"maintenance",
     staged:$staged[0], arch:{available:true, updates:[], blockers:[]}, packages:{user_managed:[]}, restart:"none",
     actions:[{kind:"arch-upgrade",updates:[]},{kind:"configure",revision:$b,packages:[]},
              {kind:"activate",revision:$b},{kind:"verify"}]}' > "$PLAN"
}

# Only the privilege plumbing and package manager are replaced. Use real Git, jq and staged inputs.
chown() { :; }
id() { [[ "$*" == '-u -- test-maintainer' ]] && printf '1000\n'; }
runuser() { [[ "$1 $2 $3" == '-u test-maintainer --' ]] && shift 3 && command "$@"; }
timeout() { shift; "$@"; }
pacman() {
  printf 'pacman %s\n' "$*" >> "$CALLS"
  case "$1" in
    --dbpath)
      case "$3" in
        -Qqe) printf 'hyprlock-mirroros\n' ;;
        -Q) [[ -e "$INSTALLED" ]] && printf 'hyprgraphics 2\nhyprlock-mirroros 2-1\n' ;;
        *) return 1 ;;
      esac ;;
    -Qk) return 0 ;;
    -Qqd) [[ -e "$INSTALLED" && "$3" == libnew ]] && printf '%s\n' libnew ;;
    -Sy) return 0 ;;
    -Sup) if [[ -n "${TRANSACTION:-}" ]]; then printf '%s\n' "$TRANSACTION"; fi ;;
    -Su) touch "$INSTALLED" ;;
    -Q)
      if [[ "$3" == hyprlock-mirroros && -e "$INSTALLED" ]]; then printf '%s 2-1\n' "$3"
      elif [[ -e "$INSTALLED" ]]; then printf '%s 2\n' "$3"; else printf '%s 1\n' "$3"; fi ;;
    -S) printf '#!/usr/bin/bash\nexit 0\n' > "$BIN/checkupdates" && chmod +x "$BIN/checkupdates" ;;
    *) return 1 ;;
  esac
}

apply() {
  maintenance_apply "$ROOT" false "$PLAN" "$(maintenance_digest "$PLAN")" "$CURRENT"
}

arch_additions_fixture() {
  local plan_text
  plan_text=$(jq '.arch.updates = [{name:"webkit2gtk-4.1",installed:"2.54.4-1",candidate:"2.54.5-1"}] |
    .arch.additions = [{repo:"extra",name:"librice",candidate:"0.4.3-1",required_by:["webkit2gtk-4.1"]}] |
    .actions[0] = ({kind:"arch-upgrade-additions"} + (.arch | {updates,additions}))' "$PLAN")
  printf '%s\n' "$plan_text" > "$PLAN"
  DB_FIXTURE="$BATS_TEST_TMPDIR/db"
  INSTALLED="$BATS_TEST_TMPDIR/installed"
  mkdir -p "$DB_FIXTURE"/{local,sync}
  pacman-conf() {
    if [[ ${1:-} == DBPath ]]; then printf '%s\n' "$DB_FIXTURE";
    else printf '[options]\n[extra]\n'; fi
  }
  pacman() {
    case "$1" in
      -Sy) : ;;
      -Qq|-Qqe) printf 'webkit2gtk-4.1\n' ;;
      -Q)
        case "$3" in
          webkit2gtk-4.1)
            if [[ -e "$INSTALLED" ]]; then printf 'webkit2gtk-4.1 2.54.5-1\n'; else printf 'webkit2gtk-4.1 2.54.4-1\n'; fi ;;
          librice) [[ -e "$INSTALLED" ]] && printf 'librice 0.4.3-1\n' ;;
        esac ;;
      -Qqd) [[ -e "$INSTALLED" && "$3" == librice ]] && printf 'librice\n' ;;
      -Sup) printf 'extra librice %s\nextra webkit2gtk-4.1 2.54.5-1\n' "${ADDITION_VERSION:-0.4.3-1}" ;;
      --config)
        local result=0 workspace=${2%/*}
        touch "$DB_FIXTURE/db.lck"
        printf 'librice\nwebkit2gtk-4.1\n%s' "${EXTRA_TARGET:-}" | bash "$workspace/check-transaction" || result=$?
        rm -- "$DB_FIXTURE/db.lck"
        (( result == 0 )) && touch "$INSTALLED" ;;
      *) return 1 ;;
    esac
  }
}

@test "apply stops before Pacman on a Limine-only system and ignores leftovers beside systemd-boot" {
  mkdir -p "$ROOT/boot/loader" "$ROOT/etc/default"
  touch "$ROOT/boot/limine.conf" "$ROOT/etc/default/limine"
  mountpoint() { [[ "$*" == "-q -- $ROOT/boot" ]]; }
  jq '.boot_layout = "systemd-boot"' "$PLAN" > "$PLAN.new" && mv -- "$PLAN.new" "$PLAN"
  [ "$(maintenance_boot_layout "$ROOT" plan)" = unknown ]
  run apply
  [ "$status" -eq 2 ]
  [[ "$output" == *'expected systemd-boot, observed unknown'* ]]
  [ ! -e "$CALLS" ]
  [ ! -e "$SUMMARY" ]
  touch "$ROOT/boot/loader/loader.conf"
  [ "$(maintenance_boot_layout "$ROOT" plan)" = systemd-boot ]
  run apply
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
}

@test "runner bridge plan cannot run through ordinary apply" {
  arch_additions_fixture
  maintenance_plan_valid "$PLAN"
  jq '.runner_bridge = {manifest_sha256:("a" * 64)}' "$PLAN" > "$PLAN.new" && mv -- "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 2 ]
  [ ! -e "$INSTALLED" ]
  [ ! -e "$SUMMARY" ]
}

@test "ordinary Arch upgrade installs an approved new dependency with the guarded full transaction" {
  arch_additions_fixture
  run apply
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  [ -f "$INSTALLED" ]
  jq -e '.completed[0] == "arch-upgrade-additions"' "$STATE"
}

@test "ordinary Arch upgrade stops on changed versions or unexpected locked targets" {
  arch_additions_fixture
  ADDITION_VERSION=0.4.4-1 run apply
  [ "$status" -eq 2 ] || { printf '%s\n' "$output"; return 1; }
  [ ! -e "$INSTALLED" ]
  plan="$PLAN" private="$BATS_TEST_TMPDIR/direct"
  mkdir "$private"
  EXTRA_TARGET=$'unexpected\n' run maintenance_arch_additions
  [ "$status" -eq 5 ]
  [ ! -e "$INSTALLED" ]
}

@test "approved Git tree is verified before Arch, configured before activation, and published safely" {
  run apply
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
  [[ "$output" == *'checking the approved plan'*'Copy candidate into protected storage: finished in '*\
'Verify candidate against approved commit: finished in '*'[1/4] arch-upgrade: started.'*\
'[2/4] configure: started.'*'== 1/1 desktop/example =='*'[2/4] configure: finished in '* ]]
  grep -Fq '== 1/1 desktop/example ==' "${SUMMARY%/*}/private/commands.log"
  [ "$(< "$CALLS")" = $'pacman -Sy\npacman -Sup --print-format %n %v\nconfigure' ]
  jq -e --arg b "$CANDIDATE" --arg a "$A" '.status == 0 and .active_revision == $b and .previous_success == $a' "$STATE"
  [ "$(stat -c %a "$STATE" "$SUMMARY" "${SUMMARY%/*}/private/plan.json")" = $'644\n644\n600' ]
  [ "$(stat -c %a "$BASE/current/operations" "$BASE/current/operations/configure" "$BASE/current/capabilities/data")" = $'755\n755\n644' ]
  cmp "$CHECKOUT/targets/example/target.json" "$BASE/current/targets/example/target.json"
  ! grep -F "$INPUTS" "$SUMMARY"
}

@test "configure output is mirrored before the child exits and its status is preserved" {
  local private="$BATS_TEST_TMPDIR/stream" line
  mkdir "$private"
  maintenance_configure() {
    local i
    printf 'configure is running\n' >&2
    for (( i=0; i<100; i++ )); do
      [[ ! -e "$private/seen" ]] || return 5
      sleep 0.02
    done
    return 2
  }
  local -a statuses
  maintenance_configure_attended | while IFS= read -r line; do
    if [[ "$line" == 'configure is running' ]]; then touch "$private/seen"; fi
  done
  statuses=("${PIPESTATUS[@]}")
  [ "${statuses[0]}" -eq 5 ]
  grep -Fxq 'configure is running' "$private/commands.log"
}

@test "changed plan or unknown action parameters never reach pacman" {
  run maintenance_apply "$ROOT" false "$PLAN" "$(printf '%064d' 0)" "$CURRENT"
  [ "$status" -eq 2 ]
  jq '.actions[1].command = "unapproved"' "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
}

@test "a recorded non-retryable failure rejects a new apply before opening an attempt" {
  mkdir -p "${STATE%/*}"
  printf '%s\n' '{"phase":"failed","status":5,"step":"chrome-update","safe_retry":false}' > "$STATE"
  jq --slurpfile state "$STATE" '.state = $state[0]' "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 2 ]
  [[ "$output" == *'The recorded maintenance attempt blocks a new apply.'* ]]
  [ ! -e "${SUMMARY%/*}" ]
  [ ! -e "$CALLS" ]
}

@test "a rewritten manifest and matching staged bytes cannot substitute for the Git commit tree" {
  printf 'forged\n' > "$INPUTS/candidate/capabilities/data"
  jq --arg hash "$(maintenance_digest "$INPUTS/candidate/capabilities/data")" \
    '(.entries[] | select(.path == "capabilities/data")).sha256 = $hash' "$INPUTS/manifest.json" > "$INPUTS/new"
  mv "$INPUTS/new" "$INPUTS/manifest.json"
  jq --arg hash "$(maintenance_digest "$INPUTS/manifest.json")" '.staged.sha256 = $hash' "$PLAN" > "$PLAN.new"
  mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
  jq -e '.step == "inputs" and .status == 2' "$SUMMARY"
}

# Apply a rewritten manifest whose digest the plan approves, so only the later checks can reject it.
assert_manifest_rejected() {
  jq "$@" "$INPUTS/manifest.json" > "$INPUTS/new"
  mv "$INPUTS/new" "$INPUTS/manifest.json"
  jq --arg hash "$(maintenance_digest "$INPUTS/manifest.json")" '.staged.sha256 = $hash' "$PLAN" > "$PLAN.new"
  mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
  jq -e '.step == "inputs" and .status == 2' "$SUMMARY"
}

@test "tampered targets cannot substitute for the Git commit tree" {
  local file="$INPUTS/candidate/targets/example/target.json"
  printf 'forged\n' > "$file"
  assert_manifest_rejected --arg hash "$(maintenance_digest "$file")" \
    '(.entries[] | select(.path == "targets/example/target.json")).sha256 = $hash'
}

@test "missing targets are rejected even when the manifest omits them" {
  rm -r "$INPUTS/candidate/targets"
  assert_manifest_rejected '.entries |= map(select(.path | startswith("targets") | not))'
}

@test "an extra targets entry is rejected even when the manifest lists it" {
  local file="$INPUTS/candidate/targets/example/extra"
  printf 'extra\n' > "$file"
  assert_manifest_rejected --arg hash "$(maintenance_digest "$file")" \
    '.entries += [{path:"targets/example/extra",type:"file",executable:false,sha256:$hash}]'
}

@test "the manifest accepts only the closed list of delivered directories" {
  local candidate="$CANDIDATE" filter
  maintenance_manifest_list "$INPUTS/manifest.json" > /dev/null
  for filter in '.paths -= ["targets"]' '.paths += ["docs"]' '.entries += [{path:"docs",type:"directory"}]' \
    '.entries += [{path:"targets-extra",type:"directory"}]'; do
    jq "$filter" "$INPUTS/manifest.json" > "$INPUTS/new"
    run maintenance_manifest_list "$INPUTS/new"
    [ "$status" -ne 0 ]
  done
}

@test "an explicitly user-managed foreign package is never an approved Arch upgrade target" {
  jq '.packages.user_managed = [{name:"planned",version:"1"}] |
    .arch.updates = [{name:"planned",installed:"1",candidate:"2"}] | .actions[0].updates = .arch.updates' \
    "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
}

@test "an extra staged file is rejected even though the approved files are intact" {
  touch "$INPUTS/candidate/operations/extra"
  run apply
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
}

@test "configure rebuilds an approved same-version recipe and records the reviewed recipe digest" {
  source "$REPO_ROOT/capabilities/lib/packages.sh"
  source "$REPO_ROOT/capabilities/lib/evidence.sh"
  export CFG_OUTPUT="$BATS_TEST_TMPDIR/configure-output" CONFIGURE_CONTEXT=running
  mkdir "$CFG_OUTPUT"
  : > "$CFG_OUTPUT/packages.tsv"
  recipe="$BATS_TEST_TMPDIR/PKGBUILD"
  printf 'pkgver=1\npkgrel=1\n' > "$recipe"
  cfg_context() { :; }
  cfg_exec() { printf 'example 1-1\n'; }
  cfg_changed() { :; }
  cfg_user_script() { CFG_USER_SCRIPT_RESULT='built /example.pkg.tar.zst'; }
  cfg_run() { printf '%s\n' "$*" >> "$CALLS"; }

  MIRROROS_MAINTENANCE_RECIPES='' cfg_local_package_ensure example "$recipe" builder
  [ ! -e "$CALLS" ]
  MIRROROS_MAINTENANCE_RECIPES=example cfg_local_package_ensure example "$recipe" builder
  [ "$(< "$CALLS")" = 'pacman -U --noconfirm -- /example.pkg.tar.zst' ]
  [ "$(< "$CFG_OUTPUT/local-rebuilds.tsv")" = "example"$'\t'"1-1"$'\t'"$(maintenance_digest "$recipe")" ]
}

@test "Chrome action is closed, ordered and bound to the approved channel report" {
  jq --arg hash "$(printf '%064d' 0)" '
    .chrome = {state:"update",installed:"122.0.0.0-1.1",version:"123.0.0.0-1.1",sha256:$hash} |
    .actions = (.actions[:1] + [(.chrome | del(.state) + {kind:"chrome-update"})] + .actions[1:])
  ' "$PLAN" > "$PLAN.next"
  maintenance_plan_valid "$PLAN.next"
  jq '.actions[1].sha256 = ("1" * 64)' "$PLAN.next" > "$PLAN"
  ! maintenance_plan_valid "$PLAN"
  jq '.packages.user_managed = [{name:"google-chrome"}]' "$PLAN.next" > "$PLAN"
  ! maintenance_plan_valid "$PLAN"
}

@test "Chrome handoff makes only the copied helpers executable" {
  local base="$BASE" configure_tree="$CHECKOUT" plan="$PLAN" operator=test-maintainer
  local browser="$CHECKOUT/capabilities/desktop/browser" file hash
  hash=$(printf '%064d' 0)
  export CHROME_HASH="$hash" CHROME_INSTALLED="$BATS_TEST_TMPDIR/chrome-installed"
  mkdir -p "$browser/google-chrome"
  printf '%s\n' '#!/usr/bin/bash' 'set -e' 'cd -- "${0%/*}"' \
    '[[ $# -eq 4 && "$1" == --approved && "$2" == 122.0.0.0-1.1 && "$3" == 123.0.0.0-1.1 && "$4" == "$CHROME_HASH" ]]' \
    'for file in google-chrome/{PKGBUILD,eula_text.html,google-chrome-stable.sh}; do [[ -f "$file" && ! -x "$file" ]] || exit 1; done' \
    './chrome-channel' './build-chrome' 'touch "$CHROME_INSTALLED"' > "$browser/chrome-update"
  printf '#!/usr/bin/bash\nexit 0\n' > "$browser/chrome-channel"
  cp "$browser/chrome-channel" "$browser/build-chrome"
  touch "$browser/google-chrome/"{PKGBUILD,eula_text.html,google-chrome-stable.sh}
  chmod 0644 "$browser/"{chrome-update,chrome-channel,build-chrome} "$browser/google-chrome/"*
  jq -n --arg hash "$hash" '{actions:[{kind:"chrome-update",installed:"122.0.0.0-1.1",version:"123.0.0.0-1.1",sha256:$hash}]}' > "$PLAN"
  pacman() {
    [[ "$*" == '-Q -- google-chrome' ]] || return 1
    if [[ -e "$CHROME_INSTALLED" ]]; then printf 'google-chrome 123.0.0.0-1.1\n'
    else printf 'google-chrome 122.0.0.0-1.1\n'; fi
  }
  run maintenance_chrome
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  [ -f "$CHROME_INSTALLED" ]
  for file in chrome-update chrome-channel build-chrome; do [ ! -x "$browser/$file" ]; done
}

@test "an unexpected resolved Arch transaction stops before package installation or configure" {
  TRANSACTION='unexpected 2'
  run apply
  [ "$status" -eq 2 ]
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  ! grep -Eq '^configure$|^pacman -Su$' "$CALLS"
}

@test "configure failure leaves A active and recovery does not repeat completed Arch work" {
  export INSTALLED="$BATS_TEST_TMPDIR/arch-installed"
  TRANSACTION='planned 2'
  jq '.arch.updates = [{name:"planned",installed:"1",candidate:"2"}] | .actions[0].updates = .arch.updates' \
    "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  jq -e '.safe_retry and .completed == ["arch-upgrade"] and .step == "configure"' "$STATE"
  rm "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 0 ]
  [ "$(grep -cx 'pacman -Su' "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 2 ]
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
}

prepare_hyprlock_apply() {
  INSTALLED="$BATS_TEST_TMPDIR/arch-installed"
  LIVE_DB="$BATS_TEST_TMPDIR/db"
  mkdir -p "$LIVE_DB/local" "$LIVE_DB/sync"
  touch "$LIVE_DB/sync/core.db"
  jq --arg directory "$INPUTS" '
    .arch.updates = [{name:"hyprgraphics",installed:"1",candidate:"2"}] | .restart = "reboot-required" |
    .actions[0] = {kind:"arch-upgrade-hyprlock",directory:$directory,manifest_sha256:("a" * 64),packages:[
      {name:"hyprgraphics",file:"official.pkg.tar.zst",repo:"extra",version:"2"},
      {name:"hyprlock-mirroros",file:"locker.pkg.tar.zst",version:"2-1"}]}
  ' "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
}

test_hyprlock_prepare() {
  local workspace="$4/hyprlock-input.fixture" identity
  identity=$(git -C "$CHECKOUT" ls-tree -z "$CANDIDATE" -- \
    capabilities/desktop/lock/{apply,build-hyprlock,hyprlock,hyprlock/PKGBUILD} | sha256sum) || return 1
  jq -e --arg b "$CANDIDATE" --arg identity "${identity%% *}" \
    '.candidate == $b and .registry_identity == $identity and .version == "2-1"' -- "$5" >/dev/null || return 1
  mkdir -p "$workspace/archives" "$workspace/signatures"
  printf '%s\n' "$LIVE_DB" > "$workspace/live-db"
  maintenance_hyprlock_db_digest "$LIVE_DB" > "$workspace/db.sha256"
  printf '%s\n' '{"hyprgraphics":"1","hyprlock-mirroros":"1-1"}' > "$workspace/installed.json"
  touch "$workspace/archives/"{official,locker}.pkg.tar.zst "$workspace/signatures/official.pkg.tar.zst.sig"
  printf '%s\n' "$workspace"
}
pacman-conf() {
  printf '%s\n' '[options]' 'SigLevel = Required DatabaseOptional' 'LocalFileSigLevel = Optional' \
    '[core]' 'Server = https://example.invalid' '[extra]' 'Usage = All'
}

pactrans() {
  local workspace="${1#--config=}" config="${1#--config=}" targets=$'hyprlock-mirroros\nhyprgraphics' removal_hook
  workspace="${workspace%/*}"
  printf 'pactrans\n' >> "$CALLS"
  grep -Fxq 'SigLevel = Required DatabaseOptional' "$config" && grep -Fxq 'LocalFileSigLevel = Optional' "$config" &&
    grep -Fxq 'Usage = Sync' "$config" && ! grep -Eq '^Server|^\[extra\]' "$config" &&
    [[ "$*" != *--no-confirm* && "$*" == *"--file $workspace/archives/official.pkg.tar.zst $workspace/archives/locker.pkg.tar.zst" &&
       -f "$workspace/archives/official.pkg.tar.zst.sig" ]] || return 1
  case "${HYPRLOCK_RESULT:-}" in
    cancel) return 0 ;;
    failed) return 1 ;;
    drift) touch "$LIVE_DB/local/unexpected" ;;
    extra) targets+=$'\nunapproved' ;;
  esac
  touch "$LIVE_DB/db.lck"
  if [[ ${HYPRLOCK_RESULT:-} == remove ]]; then
    removal_hook="$workspace/hooks/00-mirroros-no-removals-${workspace##*/}.hook"
    grep -Fxq 'Operation = Remove' "$removal_hook" && grep -Fxq 'When = PreTransaction' "$removal_hook" &&
      grep -Fxq 'AbortOnFail' "$removal_hook" && grep -Fxq 'Exec = /usr/bin/false' "$removal_hook" || return 1
    rm "$LIVE_DB/db.lck"
    printf 'removal hook rejected transaction\n' >> "$CALLS"
    /usr/bin/false
    return
  fi
  printf '%s\n' "$targets" | bash "$workspace/check-transaction" || { rm "$LIVE_DB/db.lck"; return 1; }
  rm "$LIVE_DB/db.lck"
  touch "$INSTALLED"
}

@test "hyprlock transaction is recorded before configure and never repeated on safe resume" {
  prepare_hyprlock_apply
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  jq -e '.safe_retry and .completed == ["arch-upgrade-hyprlock"] and .step == "configure"' "$STATE"
  jq -e '.name == "hyprlock-mirroros" and .version == "2-1"' "${SUMMARY%/*}/private/hyprlock-installed.json"
  rm "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 4 ]
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
  [ "$(grep -cx pactrans "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 2 ]
  ! grep -Eq '^pacman -S' "$CALLS"
}

prepare_hyprlock_additions_apply() {
  prepare_hyprlock_apply
  local catalog_sha
  catalog_sha=$(printf '%s\n' 'reviewed catalog' | sha256sum)
  jq --arg digest "${catalog_sha%% *}" '.actions[0] |= (.kind = "arch-upgrade-hyprlock-additions" | .inventory_sha256 = ("1" * 64) |
    .explicit_sha256 = ("2" * 64) | .sync = [{repo:"extra",sha256:$digest}] |
    .packages[0].installed = "1" | .packages[1].installed = "1-1" |
    .packages += [{name:"libnew",repo:"extra",version:"2",installed:null}])' "$PLAN" > "$PLAN.new"
  mv "$PLAN.new" "$PLAN"
  printf '%s\n' 'stale catalog' > "$LIVE_DB/sync/extra.db"
  maintenance_trusted_path() { [[ -e "$1" && ! -L "$1" ]]; }
  runuser() { [[ "$1 $2 $3" == '-u test-maintainer --' ]] && shift 3 && "$@"; }
  pacman-conf() {
    case "$1" in
      DBPath) printf '%s\n' "$LIVE_DB/" ;;
      RootDir) printf '/\n' ;;
      *) return 1 ;;
    esac
  }
  unshare() {
    [[ "$1 $2 $3 $4 $5 $6" == '--mount --propagation private -- /usr/bin/bash -c' &&
      "$7" == 'maintenance_configure_namespace "$@"' ]] || return 1
    shift 8
    maintenance_configure_namespace "$@"
  }
  findmnt() {
    case "$3" in
      PROPAGATION) printf 'private\n' ;;
      VFS-OPTIONS) printf 'ro\n' ;;
      *) return 1 ;;
    esac
  }
  mount() {
    case "$1" in
      --bind)
        [[ "$3" == "$LIVE_DB/sync" && "$(<"$2/extra.db")" == 'reviewed catalog' &&
          "$(stat -c '%a' "$2")" == 755 && "$(stat -c '%a' "$2/extra.db")" == 644 ]] || return 1
        printf '%s\n' 'reviewed-catalog-bind' >> "$CALLS" ;;
      -o) [[ "$2" == remount,bind,ro && "$3" == "$LIVE_DB/sync" ]] ;;
      *) return 1 ;;
    esac
  }
  maintenance_hyprlock_additions_prepare() {
    [[ ${HYPRLOCK_RESULT:-} != invalid ]] || return 1
    local fixture workspace="$4/hyprlock-additions.fixture001"
    fixture=$(test_hyprlock_prepare "$@") && mv -- "$fixture" "$workspace" && mkdir -p "$workspace/db/sync" &&
      printf '%s\n' 'reviewed catalog' > "$workspace/db/sync/extra.db" && printf '%s\n' "$workspace"
  }
  maintenance_hyprlock_additions_commit() {
    jq -e '.kind == "arch-upgrade-hyprlock-additions" and any(.packages[]; .name == "libnew")' "$1" >/dev/null &&
      [[ "$2" == "$(maintenance_digest "$1")" && "$7" == "$LIVE_DB" ]] || return 6
    printf '%s\n' 'hyprlock-additions-commit' >> "$CALLS"
    touch "$INSTALLED"
  }
}

@test "hyprlock additions are journaled before configure and never replay on resume" {
  prepare_hyprlock_additions_apply
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  jq -e '.safe_retry and .completed == ["arch-upgrade-hyprlock-additions"] and .step == "configure"' "$STATE"
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  rm "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 4 ]
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
  [ "$(grep -cx hyprlock-additions-commit "$CALLS")" -eq 1 ]
  [ "$(grep -cx reviewed-catalog-bind "$CALLS")" -eq 2 ]
  [ "$(grep -cx configure "$CALLS")" -eq 2 ]
  [ "$(<"$LIVE_DB/sync/extra.db")" = 'stale catalog' ]
  run maintenance_verify_run "$ROOT" "$RUN" "$BASE/revisions/$CANDIDATE/operations/maintenance"
  [ "$status" -eq 0 ]
}

@test "the corrected hyprlock runner resumes a configure failure recorded before the catalog handoff existed" {
  prepare_hyprlock_additions_apply
  local corrected_runner
  corrected_runner=$(declare -f maintenance_configure_catalog)
  maintenance_configure_catalog() { "$@"; }
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  ! grep -qx reviewed-catalog-bind "$CALLS"
  jq -e '.safe_retry and .completed == ["arch-upgrade-hyprlock-additions"]' "$STATE"
  eval "$corrected_runner"
  rm "$CONFIGURE_FAIL"
  local manifest="$ROOT/run/mirroros-recovery.fixture001/manifest.json" plan_sha held_lock
  mkdir -p "${manifest%/*}"
  plan_sha=$(maintenance_digest "${SUMMARY%/*}/private/plan.json")
  jq -n --arg run "$RUN" --arg revision "$A" --arg payload "$(maintenance_digest "$REPO_ROOT/operations/lib/maintenance/execution.sh")" '
    {run_id:$run,active_revision:$revision,operator:"test-maintainer",replacement_sha256:$payload,plan_sha256:("0" * 64)}' > "$manifest"
  MIRROROS_RECOVERY_MANIFEST="$manifest" run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 2 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
  jq --arg plan "$plan_sha" '.plan_sha256 = $plan' "$manifest" > "$manifest.new"
  mv "$manifest.new" "$manifest"
  exec {held_lock}<"${STATE%/*}/lock"
  flock -n -x "$held_lock"
  MIRROROS_RECOVERY_MANIFEST="$manifest" run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 2 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
  exec {held_lock}<&-
  MIRROROS_RECOVERY_MANIFEST="$manifest" run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 4 ]
  [ "$(grep -cx hyprlock-additions-commit "$CALLS")" -eq 1 ]
  [ "$(grep -cx reviewed-catalog-bind "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 2 ]
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
}

@test "hyprlock additions use the reviewed catalog on the first successful configure" {
  prepare_hyprlock_additions_apply
  run apply
  [ "$status" -eq 4 ]
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
  [ "$(grep -cx reviewed-catalog-bind "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure-reviewed-catalog "$CALLS")" -eq 1 ]
  [ "$(<"$LIVE_DB/sync/extra.db")" = 'stale catalog' ]
}

@test "hyprlock additions refuse to resume configure with an altered catalog" {
  prepare_hyprlock_additions_apply
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  local private="${SUMMARY%/*}/private"
  printf '%s\n' 'altered catalog' > "$private/hyprlock-additions.fixture001/db/sync/extra.db"
  rm "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 6 ]
  grep -Fq 'the reviewed configure catalog is missing, untrusted, or does not match the approved plan' "$private/commands.log"
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
  [ "$(grep -cx hyprlock-additions-commit "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
}

@test "hyprlock additions refuse to resume configure with ambiguous retained catalogs" {
  prepare_hyprlock_additions_apply
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  local private="${SUMMARY%/*}/private"
  cp -a -- "$private/hyprlock-additions.fixture001" "$private/hyprlock-additions.fixture002"
  rm "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 6 ]
  [ "$(grep -cx reviewed-catalog-bind "$CALLS")" -eq 1 ]
  [ "$(grep -cx hyprlock-additions-commit "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
}

@test "hyprlock additions refuse to resume configure with a missing catalog" {
  prepare_hyprlock_additions_apply
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  rm "${SUMMARY%/*}/private/hyprlock-additions.fixture001/db/sync/extra.db" "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 6 ]
  [ "$(grep -cx reviewed-catalog-bind "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
}

@test "hyprlock additions refuse to resume configure with a symlinked catalog" {
  prepare_hyprlock_additions_apply
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  local private="${SUMMARY%/*}/private" catalog
  catalog="$private/hyprlock-additions.fixture001/db/sync/extra.db"
  mv "$catalog" "$private/catalog-target.db"
  ln -s "$private/catalog-target.db" "$catalog"
  rm "$CONFIGURE_FAIL"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 6 ]
  [ "$(grep -cx reviewed-catalog-bind "$CALLS")" -eq 1 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
}

@test "hyprlock additions rejected during preparation never reach the executor" {
  prepare_hyprlock_additions_apply
  HYPRLOCK_RESULT=invalid run apply
  [ "$status" -eq 2 ]
  jq -e '.step == "arch-upgrade-hyprlock-additions" and .completed == [] and (.safe_retry | not)' "$SUMMARY"
  [ ! -e "$CALLS" ]
}

@test "hyprlock rejects an unverified archive set before starting the transaction" {
  prepare_hyprlock_apply
  HYPRLOCK_RESULT=invalid run apply
  [ "$status" -eq 2 ]
  [ -d "${SUMMARY%/*}/private/hyprlock-input.fixture" ]
  [ ! -e "$CALLS" ]
}

@test "hyprlock journals a declined transaction as cancelled and does not configure" {
  prepare_hyprlock_apply
  HYPRLOCK_RESULT=cancel run apply
  [ "$status" -eq 3 ]
  jq -e '.phase == "cancelled" and .completed == [] and (.safe_retry | not)' "$SUMMARY"
  [ ! -e "$INSTALLED" ]
  ! grep -qx configure "$CALLS"
}

@test "hyprlock guard rejects database drift after pactrans takes the lock" {
  prepare_hyprlock_apply
  HYPRLOCK_RESULT=drift run apply
  [ "$status" -eq 5 ]
  jq -e '.phase == "failed" and .completed == [] and (.safe_retry | not)' "$SUMMARY"
  [ ! -e "$INSTALLED" ]
  ! grep -qx configure "$CALLS"
}

@test "hyprlock guard rejects extra targets and refuses simultaneous ordinary Arch action" {
  prepare_hyprlock_apply
  jq '.actions |= [{kind:"arch-upgrade",updates:[]}] + .' "$PLAN" > "$PLAN.extra"
  ! maintenance_plan_valid "$PLAN.extra"
  HYPRLOCK_RESULT=extra run apply
  [ "$status" -eq 5 ]
  [ ! -e "$INSTALLED" ]
  ! grep -qx configure "$CALLS"
}

@test "hyprlock guard rejects removal even with the exact install target names" {
  prepare_hyprlock_apply
  HYPRLOCK_RESULT=remove run apply
  [ "$status" -eq 5 ]
  grep -Fxq 'removal hook rejected transaction' "$CALLS"
  [ ! -e "$INSTALLED" ]
  ! grep -Fxqx configure "$CALLS"
}

@test "a recorded open step cannot be resumed as a normally failed configure" {
  touch "$CONFIGURE_FAIL"
  run apply
  [ "$status" -eq 5 ]
  jq '.phase = "running" | .status = null | .safe_retry = false' "$SUMMARY" > "$SUMMARY.new" && mv "$SUMMARY.new" "$SUMMARY"
  run maintenance_apply "$ROOT" true "$RUN" '' "$CURRENT"
  [ "$status" -eq 2 ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
}

@test "a stale runner cannot apply even a plan that matches the active revision" {
  run maintenance_apply "$ROOT" false "$PLAN" "$(maintenance_digest "$PLAN")" "$BASE/operations/maintenance"
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
}

@test "the same commit can be reapplied without replacing the partial installer revision" {
  mv "$BASE/revisions/$A" "$BASE/revisions/$CANDIDATE"
  ln -sfn "revisions/$CANDIDATE" "$BASE/current"
  cp "$CHECKOUT/operations/configure" "$BASE/current/operations/configure"
  CURRENT="$BASE/revisions/$CANDIDATE/operations/maintenance"
  jq --arg b "$CANDIDATE" '.active.revision = $b | .active.commit = $b' "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 0 ]
  [ ! -e "$BASE/current/image" ]
  [ "$(grep -cx configure "$CALLS")" -eq 1 ]
}

@test "reboot requirement leaves B active with verification pending" {
  jq '.restart = "reboot-required"' "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 4 ]
  [ "$(readlink "$BASE/current")" = "revisions/$CANDIDATE" ]
  jq -e '.verification == "pending" and .completed[-1] == "activate"' "$STATE"
}

pending_apply() {
  jq '.restart = "reboot-required"' "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  apply
}

verify_run() (
  set -euo pipefail
  maintenance_verify_run "$ROOT" "$RUN" "$BASE/revisions/$CANDIDATE/operations/maintenance"
)

@test "verify closes a pending legacy journal without running system changes" {
  run pending_apply
  [ "$status" -eq 4 ]
  rm -- "${SUMMARY%/*}/private/configure-output"
  cp "$CALLS" "$CALLS.before"
  run verify_run
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  cmp "$CALLS.before" "$CALLS"
  jq -e '.phase == "success" and .status == 0 and .pending == [] and .completed[-1] == "verify"' "$SUMMARY"
  jq -e --arg a "$A" --slurpfile summary "$SUMMARY" '
    .status == 0 and .verification == "verified" and .previous_success == $a and
    .verification_attestation == $summary[0].verification_attestation and
    .verification_attestation.operator == "test-maintainer" and .verification_attestation.restart == "reboot-required" and
    (.verification_attestation.confirmed_at | test("^[0-9TZ:-]+$"))' "$STATE"
  run maintenance_wait "$ROOT" "$RUN" 1 1
  [ "$status" -eq 0 ]
}

@test "verify leaves state pending for the wrong operator, active revision, or package version" {
  export INSTALLED="$BATS_TEST_TMPDIR/installed" TRANSACTION='example 2'
  jq '.arch.updates = [{name:"example",installed:"1",candidate:"2"}] | .actions[0].updates = .arch.updates' \
    "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run pending_apply
  [ "$status" -eq 4 ]
  cp "$STATE" "$STATE.before"
  run env_invalid_operator
  [ "$status" -eq 2 ]
  ln -sfn "revisions/$A" "$BASE/current"
  run verify_run
  [ "$status" -eq 2 ]
  ln -sfn "revisions/$CANDIDATE" "$BASE/current"
  rm -- "$INSTALLED"
  run verify_run
  [ "$status" -eq 4 ]
  cmp "$STATE.before" "$STATE"
  jq -e '.status == 4' "$SUMMARY"
}

env_invalid_operator() {
  SUDO_UID=1001 verify_run
}

@test "verify reconciles an interrupted state publication without changing the attestation" {
  run pending_apply
  [ "$status" -eq 4 ]
  local attestation='{"operator":"test-maintainer","restart":"reboot-required","confirmed_at":"2025-01-02T03:04:05Z"}'
  jq -S --argjson attestation "$attestation" '
    .phase = "success" | .status = 0 | .completed += ["verify"] | .pending = [] |
    .detail = "Automatic checks passed and the operator confirmed required follow-up checks." |
    .verification_attestation = $attestation' "$SUMMARY" > "$SUMMARY.closed"
  cp "$SUMMARY.closed" "$SUMMARY"
  jq -e --arg a "$A" '.status == 4 and .verification == "pending" and .previous_success == $a' "$STATE"
  run verify_run
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  cmp "$SUMMARY.closed" "$SUMMARY"
  jq -e --argjson attestation "$attestation" '.status == 0 and .verification_attestation == $attestation' "$SUMMARY"
  jq -e --arg a "$A" --argjson attestation "$attestation" '
    .status == 0 and .verification == "verified" and .previous_success == $a and
    .verification_attestation == $attestation' "$STATE"
}

@test "pacutils preparation rejects drift and only installs the exact reviewed package" {
  jq '.mode = "preparation" | .staged = null | .actions = [{kind:"prepare-pacutils",version:"0.15.0-2"}]' \
    "$PLAN" > "$PLAN.new"
  mv "$PLAN.new" "$PLAN"
  local installed_file="$BATS_TEST_TMPDIR/pacutils-installed"
  command() {
    if [[ "$*" == '-v pactrans' ]]; then [[ -f "$installed_file" ]]; else builtin command "$@"; fi
  }
  pacman() {
    case "$*" in
      '-Sp --needed --print-format %r/%n %v -- extra/pacutils') printf '%s\n' "${PREVIEW:-extra/pacutils 0.15.0-2}" ;;
      '-S --needed -- extra/pacutils') touch "$installed_file" ;;
      '-Q -- pacutils') printf 'pacutils 0.15.0-2\n' ;;
      *) return 1 ;;
    esac
  }
  PREVIEW=$'extra/pacutils 0.15.0-2\nextra/unexpected 1' run apply
  [ "$status" -eq 2 ]
  [ ! -e "$installed_file" ]
  local plan="$PLAN" index=0 step=prepare-pacutils
  PREVIEW='extra/pacutils 0.15.0-3' run maintenance_apply_step
  [ "$status" -eq 2 ]
  [ ! -e "$installed_file" ]
  run maintenance_apply_step
  [ "$status" -eq 0 ]
  [ -f "$installed_file" ]
  [ ! -e "$CALLS" ]
}

@test "preparation uses current sync databases and does not configure B" {
  export BIN="$BATS_TEST_TMPDIR/bin"
  mkdir "$BIN"
  # The host may have checkupdates; hide only its presence for this fixture.
  command() {
    if [[ "$*" == '-v checkupdates' ]]; then [[ -x "$BIN/checkupdates" ]]; else builtin command "$@"; fi
  }
  jq '.mode = "preparation" | .staged = null | .arch.available = false | .actions = [{kind:"prepare-pacman-contrib"}]' \
    "$PLAN" > "$PLAN.new" && mv "$PLAN.new" "$PLAN"
  run apply
  [ "$status" -eq 0 ]
  [ "$(< "$CALLS")" = 'pacman -S --needed pacman-contrib' ]
  [ "$(readlink "$BASE/current")" = "revisions/$A" ]
}
