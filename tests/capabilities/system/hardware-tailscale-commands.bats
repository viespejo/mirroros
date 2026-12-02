#!/usr/bin/env bats

setup() {
  helper="$BATS_TEST_DIRNAME/../../../capabilities/system/tailscale/tailscale-exit-node"
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR"
  export CALLS="$BATS_TEST_TMPDIR/calls"
  marker="$XDG_RUNTIME_DIR/mirroros-tailscale-exit-node.paused"
  : > "$CALLS"
  export BASH_ENV="$BATS_TEST_TMPDIR/doubles"
  unset TS_ABSENT TS_SERVICE_RC TS_STATUS_RC TS_JSON TS_HTTP TS_CURL_RC TS_NOTICE_RC
  cat > "$BASH_ENV" <<'DOUBLES'
command() {
  if [[ $* == '-v tailscale' ]]; then
    [[ ${TS_ABSENT:-0} == 0 ]]
  else
    builtin command "$@"
  fi
}
systemctl() {
  printf 'systemctl %s\n' "$*" >> "$CALLS"
  [[ $* == 'is-active --quiet tailscaled.service' ]] || return 99
  return "${TS_SERVICE_RC:-0}"
}
timeout() {
  printf 'timeout %s\n' "$*" >> "$CALLS"
  [[ $* == '5 tailscale status --json' ]] || return 99
  if [[ -v TS_JSON ]]; then
    printf '%s\n' "$TS_JSON"
  else
    printf '%s\n' '{"BackendState":"Running","ExitNodeStatus":{}}'
  fi
  return "${TS_STATUS_RC:-0}"
}
curl() {
  printf 'curl %s\n' "$*" >> "$CALLS"
  [[ $* == *'--unix-socket /run/tailscale/tailscaled.sock --request POST'* ]] || return 99
  printf '%s' "${TS_HTTP:-200}"
  return "${TS_CURL_RC:-0}"
}
function /usr/bin/mirroros-notification-send {
  printf 'notice <%s>\n' "$*" >> "$CALLS"
  return "${TS_NOTICE_RC:-0}"
}
DOUBLES
}

@test "absent and inactive daemon do not query Tailscale or write a marker" {
  run env TS_ABSENT=1 bash "$helper" pause
  [ "$status" -eq 10 ]
  [ ! -s "$CALLS" ]
  run env TS_SERVICE_RC=3 bash "$helper" pause
  [ "$status" -eq 10 ]
  [ "$(< "$CALLS")" = 'systemctl is-active --quiet tailscaled.service' ]
  [ ! -e "$marker" ]
}

@test "no active exit node does not touch the socket" {
  run env TS_JSON='{"BackendState":"Running","ExitNodeStatus":null}' bash "$helper" pause
  [ "$status" -eq 11 ]
  [ ! -e "$marker" ]
  ! grep -Eq '^(curl|notice) ' "$CALLS"
}

@test "an exit node is toggled off and back on with a runtime marker and normal notices" {
  run env TS_NOTICE_RC=1 bash "$helper" pause
  [ "$status" -eq 0 ]
  [ -f "$marker" ]
  [ "$(stat -c %a "$marker")" = 600 ]
  [ ! -s "$marker" ]
  grep -q '^curl .*set-use-exit-node-enabled?enabled=false$' "$CALLS"
  grep -q '^notice <--app-name mirroros-tailscale Tailscale exit node paused' "$CALLS"

  : > "$CALLS"
  run bash "$helper" status
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
  run env TS_JSON='{"BackendState":"Running"}' bash "$helper" pause
  [ "$status" -eq 0 ]
  ! grep -q '^curl ' "$CALLS"

  run bash "$helper" restore
  [ "$status" -eq 0 ]
  [ ! -e "$marker" ]
  grep -q '^curl .*set-use-exit-node-enabled?enabled=true$' "$CALLS"
  grep -qx 'notice <--app-name mirroros-tailscale Tailscale exit node restored>' "$CALLS"
}

@test "403 means pause refused and does not leave a new marker or send a notice" {
  run env TS_HTTP=403 bash "$helper" pause
  [ "$status" -eq 12 ]
  [ ! -e "$marker" ]
  ! grep -q '^notice ' "$CALLS"

  : > "$marker"
  run env TS_HTTP=403 bash "$helper" pause
  [ "$status" -eq 12 ]
  [ -f "$marker" ]
}

@test "restore and status without a marker are no-ops" {
  run bash "$helper" status
  [ "$status" -eq 11 ]
  run bash "$helper" restore
  [ "$status" -eq 11 ]
  [ ! -s "$CALLS" ]
}

@test "failed restore keeps the marker and uses the critical default sender identity" {
  : > "$marker"
  for http in 403 500; do
    run env TS_HTTP="$http" bash "$helper" restore
    [ "$status" -eq 1 ]
    [ -f "$marker" ]
  done
  [ "$(grep -c '^notice <-u critical Could not restore the Tailscale exit node Re-enable' "$CALLS")" -eq 2 ]
  ! grep -q -- '--app-name' "$CALLS"
}

@test "an uncertain pause retains a marker but reports failure" {
  run env TS_CURL_RC=28 bash "$helper" pause
  [ "$status" -eq 1 ]
  [ -f "$marker" ]
  ! grep -q '^notice ' "$CALLS"
}

@test "bad status or missing runtime is a failure, not confirmation of no exit node" {
  run env TS_JSON='{}' bash "$helper" pause
  [ "$status" -eq 1 ]
  run env TS_STATUS_RC=1 bash "$helper" pause
  [ "$status" -eq 1 ]
  run env XDG_RUNTIME_DIR= bash "$helper" pause
  [ "$status" -eq 1 ]
  [ ! -e "$marker" ]
  ! grep -q '^curl ' "$CALLS"
}
