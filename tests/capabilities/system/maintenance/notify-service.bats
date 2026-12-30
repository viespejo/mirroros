#!/usr/bin/env bats
# system/maintenance notice service: its own commands, run with doubles for the network wait and the check.

setup() {
  UNIT="$BATS_TEST_DIRNAME/../../../../capabilities/system/maintenance/mirroros-maintenance-notify.service"
  export WORK="$BATS_TEST_TMPDIR"
  mkdir "$WORK/bin"
  : > "$WORK/calls"
  # Waits for the "online" file. The "offline" file stands for the wait reaching its limit.
  cat > "$WORK/bin/nm-online" <<'EOF'
#!/usr/bin/bash
printf 'nm-online %s\n' "$*" >> "$WORK/calls"
for (( i = 0; i < 100; i++ )); do
  [[ ! -e "$WORK/online" ]] || exit 0
  [[ ! -e "$WORK/offline" ]] || exit 1
  touch "$WORK/waiting"
  sleep 0.1
done
exit 97
EOF
  cat > "$WORK/bin/zsh" <<'EOF'
#!/usr/bin/bash
printf 'check %s\n' "${*: -1}" >> "$WORK/calls"
exit "${CHECK_STATUS:-0}"
EOF
  chmod 0755 "$WORK/bin/nm-online" "$WORK/bin/zsh"
}

setting() { sed -n "s/^$1=//p" "$UNIT"; }

# Follows systemd: a condition that exits 1-254 skips the check without failing the unit.
start_service() {
  local condition check status=0
  condition=$(setting ExecCondition)
  check=$(setting ExecStart)
  bash -c "${condition/\/usr\/bin\/nm-online/$WORK/bin/nm-online}" || status=$?
  (( status < 255 )) || return 255
  (( status == 0 )) || return 0
  bash -c "${check/\/usr\/bin\/zsh/$WORK/bin/zsh}"
}

@test "online: the check runs after the network condition" {
  touch "$WORK/online"
  run start_service
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$WORK/calls")" = 'nm-online -q -t 43200' ]
  [[ "$(sed -n 2p "$WORK/calls")" == 'check '*'operations/maintenance inspect --notify' ]]
  [ "$(wc -l < "$WORK/calls")" -eq 2 ]
}

@test "delayed network: the check does not run until the network is back" {
  start_service &
  local service=$!
  for _ in {1..50}; do [[ ! -e "$WORK/waiting" ]] || break; sleep 0.1; done
  [ -e "$WORK/waiting" ]
  run grep -c '^check ' "$WORK/calls"
  [ "$output" = 0 ]
  touch "$WORK/online"
  wait "$service"
  [ "$(grep -c '^check ' "$WORK/calls")" -eq 1 ]
}

@test "offline: the check is skipped without a failure" {
  touch "$WORK/offline"
  run start_service
  [ "$status" -eq 0 ]
  run grep -c '^check ' "$WORK/calls"
  [ "$output" = 0 ]
}

@test "online: a failed check keeps its status" {
  touch "$WORK/online"
  export CHECK_STATUS=5
  run start_service
  [ "$status" -eq 5 ]
}

@test "the start limit outlasts the network wait and the check keeps its own limit" {
  command -v systemd-analyze > /dev/null || skip 'systemd-analyze is not installed'
  local wait limit
  wait=$(setting ExecCondition)
  wait=${wait##* }
  limit=$(systemd-analyze timespan "$(setting TimeoutStartSec)" | sed -n 's/^ *[^ ]*s: \([0-9]*\)$/\1/p')
  (( limit > wait * 1000000 ))
  [[ "$(setting ExecStart)" == '/usr/bin/timeout 10m '* ]]
  # Only the syntax matters here; the packages need not be installed.
  sed 's#/usr/bin/\(nm-online\|zsh\) #/usr/bin/true #' "$UNIT" > "$WORK/mirroros-maintenance-notify.service"
  run systemd-analyze verify --user --man=no "$WORK/mirroros-maintenance-notify.service"
  [ "$status" -eq 0 ]
}
