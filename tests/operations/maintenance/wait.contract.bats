#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../../.." && pwd)"
  source "$REPO_ROOT/operations/lib/maintenance/execution.sh"
  ROOT="$BATS_TEST_TMPDIR/root"
  RUN=12345678-1234-1234-1234-123456789012
  ATTEMPT="$ROOT/var/log/mirroros/maintenance/$RUN"
  STORE="$ROOT/var/lib/mirroros/maintenance"
  mkdir -p "$ATTEMPT" "$STORE"
  touch "$STORE/lock"
}

publish() {
  jq -n --argjson status "$1" --arg phase "$2" --arg run "$RUN" \
    '{run_id:$run, status:$status, phase:$phase, step:"configure", completed:["arch-upgrade"],
      pending:["configure"], safe_retry:false, detail:"Report", private_field:"Never publish"}' | \
    maintenance_atomic_json "$ATTEMPT/summary.json"
}

@test "wait emits only one compact terminal result and preserves normalized status" {
  (
    flock -x 9
    publish null running
    touch "$STORE/ready"
    sleep 0.3
    publish 4 pending
  ) 9< "$STORE/lock" 3>&- &
  while [[ ! -e "$STORE/ready" ]]; do sleep 0.05; done
  run maintenance_wait "$ROOT" "$RUN" 5 0.05
  [ "$status" -eq 4 ]
  [ "${#lines[@]}" -eq 1 ]
  jq -e '.phase == "pending" and .status == 4 and (has("private_field") | not)' <<< "$output"
}

@test "wait detects an open step without a privileged writer" {
  publish null running
  run maintenance_wait "$ROOT" "$RUN" 5 0.05
  [ "$status" -eq 5 ]
  [[ "$output" == *'Writer stopped with an open step'* ]]
}

@test "wait timeout does not report a definite attempt failure or cancel the writer" {
  run maintenance_wait "$ROOT" "$RUN" 1 0.05
  [ "$status" -eq 5 ]
  [[ "$output" == *'outcome unknown'* && "$output" == *'not cancelled'* ]]
  [ ! -e "$ATTEMPT/summary.json" ]
}

@test "wait rejects invalid run identifiers" {
  run maintenance_wait "$ROOT" ../other 1 0.05
  [ "$status" -eq 2 ]
}

@test "a malformed state write does not replace an earlier valid record" {
  publish 5 failed
  run maintenance_atomic_json "$ATTEMPT/summary.json" <<< '{'
  [ "$status" -ne 0 ]
  jq -e '.status == 5' "$ATTEMPT/summary.json"
}
