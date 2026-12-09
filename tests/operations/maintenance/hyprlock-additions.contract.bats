#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  source "$REPO_ROOT/operations/lib/maintenance/approved-input.sh"
  source "$REPO_ROOT/operations/lib/maintenance/execution.sh"
  DB="$BATS_TEST_TMPDIR/live"
  SNAPSHOT="$BATS_TEST_TMPDIR/snapshot"
  WORK="$BATS_TEST_TMPDIR/work"
  ACTION="$BATS_TEST_TMPDIR/action.json"
  mkdir -p "$DB/"{local,sync} "$SNAPSHOT/"{local,sync} "$WORK"
  printf 'snapshot database fixture\n' > "$SNAPSHOT/sync/extra.db"
  printf 'local database fixture\n' > "$SNAPSHOT/local/package"
  cp "$SNAPSHOT/sync/extra.db" "$DB/sync/extra.db"
  cp "$SNAPSHOT/local/package" "$DB/local/package"
  printf '%s\n' 'hyprgraphics 1' 'hyprlock-mirroros 1' 'untouched 1' > "$WORK/baseline"
  printf '%s\n' 'hyprlock-mirroros' 'untouched' > "$WORK/explicit"
  jq -n --arg inventory "$(maintenance_digest "$WORK/baseline")" --arg explicit "$(maintenance_digest "$WORK/explicit")" '
    {inventory_sha256:$inventory,explicit_sha256:$explicit,sync:[{repo:"extra"}],packages:[
      {name:"hyprgraphics",installed:"1",version:"2"},
      {name:"hyprlock-mirroros",installed:"1",version:"2"},
      {name:"libnew",installed:null,version:"1"}]}' > "$ACTION"
}

findmnt() {
  case "$*" in
    '-n -o PROPAGATION /') printf 'private\n' ;;
    "-n -o VFS-OPTIONS --mountpoint $DB/sync") printf '%s\n' "${MOUNT_FLAGS:-ro,nosuid}" ;;
    *) return 1 ;;
  esac
}

mount() {
  case "$*" in
    "--bind $SNAPSHOT/sync $DB/sync"|"-o remount,bind,ro $DB/sync") printf '%s\n' "$*" >> "$WORK/mount.calls" ;;
    *) return 1 ;;
  esac
}

pacman() {
  if [[ "$1" == --config ]]; then
    [[ "$2" == "$WORK/transaction.conf" ]] || return 1
    shift 2
  fi
  [[ "$1" == --dbpath && "$2" == "$DB" ]] || return 1
  shift 2
  case "$1" in
    -Q)
      if [[ -f "$WORK/committed" ]]; then
        printf '%s\n' 'hyprgraphics 2' 'hyprlock-mirroros 2' 'libnew 1' 'untouched 1'
      else
        head -- "$WORK/baseline"
      fi ;;
    -Qqe) head -- "$WORK/explicit" ;;
    -Qqd) [[ "$*" == '-Qqd -- libnew' && "${WRONG_REASON:-}" != yes ]] && printf 'libnew\n' ;;
    -Dk) [[ -f "$WORK/committed" ]] ;;
    -Up)
      [[ "$*" == "-Up --print-format %n %v -- $WORK/official $WORK/locker" ]] || return 1
      printf '%s\n' 'hyprgraphics 2' 'hyprlock-mirroros 2' "${PREVIEW_ADDITION:-libnew 1}" ;;
    -U)
      [[ "$*" == "-U -- $WORK/official $WORK/locker" ]] || return 1
      touch "$WORK/attempted" "$DB/db.lck"
      local result=0
      if [[ "${DRIFT:-}" == yes ]]; then printf 'drift\n' >> "$DB/local/package"; fi
      printf '%s\n' "${TRANSACTION_ADDITION:-libnew}" hyprlock-mirroros hyprgraphics | \
        /usr/bin/bash "$WORK/check-transaction" || result=$?
      rm -- "$DB/db.lck"
      [[ "$result" == 0 ]] && touch "$WORK/committed" ;;
    *) return 1 ;;
  esac
}

transaction() {
  maintenance_hyprlock_additions_namespace "$ACTION" "$DB" "$WORK" "$SNAPSHOT" "$WORK/official" "$WORK/locker"
}

@test "the transaction config preserves download, hook and signature settings but has no remote sources" {
  cat > "$WORK/system.conf" <<'CONF'
[options]
ParallelDownloads = 5
DownloadUser = alpm
HookDir = /etc/pacman.d/hooks
SigLevel = Required DatabaseOptional
LocalFileSigLevel = Optional
CacheDir = /var/cache/pacman/pkg
[core]
Server = https://example.invalid/core
[extra]
Server = https://example.invalid/extra
CacheServer = https://cache.example.invalid/extra
SigLevel = Required DatabaseRequired
Usage = All
CONF
  maintenance_hyprlock_additions_config "$WORK" "$ACTION" < "$WORK/system.conf" > "$WORK/transaction.conf"
  grep -Fx 'ParallelDownloads = 5' "$WORK/transaction.conf"
  grep -Fx 'DownloadUser = alpm' "$WORK/transaction.conf"
  grep -Fx 'HookDir = /etc/pacman.d/hooks' "$WORK/transaction.conf"
  grep -Fx 'SigLevel = Required DatabaseRequired' "$WORK/transaction.conf"
  grep -Fx 'SigLevel = Required DatabaseOptional' "$WORK/transaction.conf"
  grep -Fx 'LocalFileSigLevel = Optional' "$WORK/transaction.conf"
  grep -Fx "Server = file://$WORK/served/extra" "$WORK/transaction.conf"
  grep -Fx "CacheDir = $WORK/cache" "$WORK/transaction.conf"
  ! grep -E 'https://|^\[core\]|Usage = All|/var/cache' "$WORK/transaction.conf"
}

@test "preparation caches signed additions without passing them as explicit archives" {
  bundle="$WORK/archives"
  expected="$BATS_TEST_TMPDIR/expected.json"
  mkdir -- "$bundle"
  touch "$expected"
  printf 'official archive\n' > "$bundle/official"
  printf 'locker archive\n' > "$bundle/locker"
  printf 'addition archive\n' > "$bundle/dependency"
  jq --arg sync "$(maintenance_digest "$SNAPSHOT/sync/extra.db")" \
    --arg official "$(maintenance_digest "$bundle/official")" --arg locker "$(maintenance_digest "$bundle/locker")" \
    --arg dependency "$(maintenance_digest "$bundle/dependency")" '
    .sync[0].sha256 = $sync |
    .packages[0] += {file:"official",repo:"extra",sha256:$official} |
    .packages[1] += {file:"locker",sha256:$locker} |
    .packages[2] += {file:"dependency",repo:"extra",sha256:$dependency}' "$ACTION" > "$ACTION.new"
  mv "$ACTION.new" "$ACTION"
  maintenance_hyprlock_attended() { :; }
  maintenance_trusted_path() { [[ -e "$1" ]]; }
  maintenance_hyprlock_additions_verify_archives() { [[ "$*" == "$ACTION approved $expected $bundle $WORK" ]]; }
  maintenance_hyprlock_sync_signature() { printf 'reviewed %s signature\n' "$5"; }
  pacman-conf() {
    case "${1:-}" in
      DBPath) printf '%s/\n' "$DB" ;;
      RootDir) printf '/\n' ;;
      '') printf '[options]\nDownloadUser = alpm\n[extra]\n' ;;
      *) return 1 ;;
    esac
  }
  unshare() {
    [[ "$*" == "--mount --propagation private -- /usr/bin/bash -c maintenance_hyprlock_additions_namespace \"\$@\" bash $ACTION $DB $WORK $SNAPSHOT $WORK/transaction-archives/official $WORK/transaction-archives/locker" ]]
  }
  run maintenance_hyprlock_additions_commit "$ACTION" approved "$expected" "$bundle" "$WORK" "$SNAPSHOT" "$DB"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  cmp "$bundle/dependency" "$WORK/cache/dependency"
  cmp "$WORK/cache/dependency.sig" "$WORK/served/extra/dependency.sig"
  grep -Fx 'reviewed dependency signature' "$WORK/cache/dependency.sig"
  [ ! -e "$WORK/transaction-archives/dependency" ]
  [ ! -e "$bundle/dependency.sig" ]
}

@test "the transaction checks the original database under lock and verifies inventory and reasons" {
  run transaction
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  [ -f "$WORK/guard-passed" ]
  [ -f "$WORK/committed" ]
  grep -Fx -- "--bind $SNAPSHOT/sync $DB/sync" "$WORK/mount.calls"
  grep -Fx 'Operation = Remove' "$WORK/hooks/00-mirroros-no-removals-${WORK##*/}.hook"
}

@test "a changed or writable sync view and a mismatched preview never reach commit" {
  MOUNT_FLAGS=rw run transaction
  [ "$status" -eq 6 ]
  [ ! -e "$WORK/attempted" ]
  PREVIEW_ADDITION='wrong 1' run transaction
  [ "$status" -eq 2 ]
  [ ! -e "$WORK/attempted" ]
}

@test "the guarded transaction rejects extra targets even with an exact preview" {
  TRANSACTION_ADDITION=unexpected run transaction
  [ "$status" -eq 5 ]
  [ -e "$WORK/attempted" ]
  [ ! -e "$WORK/guard-passed" ]
  [ ! -e "$WORK/committed" ]
}

@test "the guarded transaction rejects database drift under the lock" {
  DRIFT=yes run transaction
  [ "$status" -eq 5 ]
  [ -e "$WORK/attempted" ]
  [ ! -e "$WORK/guard-passed" ]
  [ ! -e "$WORK/committed" ]
}

@test "a wrong dependency reason after commit never reports success" {
  WRONG_REASON=yes run transaction
  [ "$status" -eq 5 ]
  [ -f "$WORK/guard-passed" ]
  [ -f "$WORK/committed" ]
}
