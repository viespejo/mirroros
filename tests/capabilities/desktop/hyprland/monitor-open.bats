#!/usr/bin/env bats
# The monitor-open command with hyprctl, mirroros-launch and notification sender doubles; no window or notice is opened.
bats_require_minimum_version 1.5.0

setup() {
  provider="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/compositor/providers/hyprland"
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/runtime"
  export CALLS="$BATS_TEST_TMPDIR/calls" OPENED="$BATS_TEST_TMPDIR/opened" LAUNCHED="$BATS_TEST_TMPDIR/launched"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  export OTHER='{"address":"0xaaa","class":"foot","workspace":{"id":1}}'
  export BTOP='{"address":"0xb70","class":"mirroros-btop","workspace":{"id":7}}'
  mkdir -p "$XDG_RUNTIME_DIR" "$BATS_TEST_TMPDIR/bin"
  : > "$CALLS"
  cat > "$BATS_TEST_TMPDIR/bin/hyprctl" <<'STUB'
#!/usr/bin/bash
printf 'hyprctl %s\n' "$*" >> "$CALLS"
case "$1" in
  clients)
    [[ -z ${QUERY_FAILS:-} ]] || exit 1
    if [[ -n ${CLIENTS_REPLY+set} ]]; then printf '%s\n' "$CLIENTS_REPLY"
    elif [[ -e $OPENED ]]; then printf '[%s,%s]\n' "$OTHER" "$BTOP"
    else printf '[%s]\n' "$OTHER"; fi ;;
  dispatch) printf '%s\n' "${DISPATCH_REPLY:-ok}" ;;
esac
STUB
  # As a uwsm scope, the double stays in the foreground while its window is open.
  cat > "$BATS_TEST_TMPDIR/bin/mirroros-launch" <<'STUB'
#!/usr/bin/bash
printf 'mirroros-launch %s\n' "$*" >> "$CALLS"
[[ -z ${LAUNCH_FAILS:-} ]] || exit 1
[[ -z ${NO_WINDOW:-} ]] || exit 0
printf '%s\n' "$$" > "$LAUNCHED"
: > "$OPENED"
exec /usr/bin/sleep 30 > /dev/null 2>&1 3>&-
STUB
  printf '#!/usr/bin/bash\nexec /usr/bin/sleep 0.02\n' > "$BATS_TEST_TMPDIR/bin/sleep"
  cat > "$BATS_TEST_TMPDIR/bin/notice" <<'STUB'
#!/usr/bin/bash
[[ ! -e /proc/self/fd/9 ]] || printf 'notice inherited the lock\n' >> "$CALLS"
printf 'notice %s\n' "$*" >> "$CALLS"
exit "${NOTICE_STATUS:-0}"
STUB
  # The sender path is absolute, so the copy under test points at the double.
  grep -qx 'sender=/usr/share/mirroros/shell/notifications/mirroros-notification-send' "$provider/monitor-open" || return 1
  sed "s|^sender=.*|sender='$BATS_TEST_TMPDIR/bin/notice'|" "$provider/monitor-open" > "$BATS_TEST_TMPDIR/monitor-open"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
}

teardown() {
  [ ! -e "$LAUNCHED" ] || kill "$(<"$LAUNCHED")" 2> /dev/null || true
}

open_btop() {
  run bash "$BATS_TEST_TMPDIR/monitor-open"
}

@test "a closed btop opens once in Foot with its own app id" {
  open_btop
  [ "$status" -eq 0 ]
  [ "$(grep -c '^mirroros-launch ' "$CALLS")" -eq 1 ]
  grep -Fxq 'mirroros-launch -- foot --app-id=mirroros-btop -e btop' "$CALLS"
  run ! grep -qE '^hyprctl dispatch|^notice ' "$CALLS"
}

@test "a second request focuses the window while the first launcher is still running" {
  open_btop
  [ "$status" -eq 0 ]
  kill -0 "$(<"$LAUNCHED")"
  : > "$CALLS"
  open_btop
  [ "$status" -eq 0 ]
  grep -Fxq 'hyprctl dispatch hl.dsp.focus({ window = "address:0xb70" })' "$CALLS"
  run ! grep -q '^mirroros-launch ' "$CALLS"
}

@test "a request during startup does nothing" {
  exec 8>> "$XDG_RUNTIME_DIR/mirroros-btop.lock"
  flock 8
  open_btop
  exec 8>&-
  [ "$status" -eq 0 ]
  [ ! -s "$CALLS" ]
}

@test "a failed or malformed compositor query never opens a window" {
  export QUERY_FAILS=1
  open_btop
  [ "$status" -eq 1 ]
  [[ "$output" == *'Cannot read the Hyprland client list.'* ]]
  unset QUERY_FAILS
  for reply in '' 'not json' '{}' '[{"class":"mirroros-btop"}]' '[{"class":"mirroros-btop","address":"0x1\" })"}]'; do
    export CLIENTS_REPLY="$reply"
    open_btop
    [ "$status" -eq 1 ]
    [[ "$output" == *'Cannot read the Hyprland client list.'* ]]
  done
  run ! grep -qE '^mirroros-launch |^hyprctl dispatch' "$CALLS"
}

@test "a rejected focus is reported without opening another window" {
  : > "$OPENED"
  export DISPATCH_REPLY='window not found'
  open_btop
  [ "$status" -eq 1 ]
  [[ "$output" == *'Cannot focus btop: window not found'* ]]
  run ! grep -q '^mirroros-launch ' "$CALLS"
}

@test "a failed launch and a window that never appears are reported" {
  export LAUNCH_FAILS=1
  open_btop
  [ "$status" -eq 1 ]
  [[ "$output" == *'Cannot start btop.'* ]]
  unset LAUNCH_FAILS
  export NO_WINDOW=1
  open_btop
  [ "$status" -eq 1 ]
  [[ "$output" == *'did not open a window'* ]]
}

@test "every failure sends one notice, and a failed notice keeps the error" {
  export LAUNCH_FAILS=1
  for status_of_notice in 0 1; do
    export NOTICE_STATUS=$status_of_notice
    : > "$CALLS"
    open_btop
    [ "$status" -eq 1 ]
    [[ "$output" == *'monitor-open: Cannot start btop.'* ]]
    [ "$(grep '^notice ' "$CALLS")" = 'notice -u normal --transient -- btop could not open Cannot start btop.' ]
  done
}

@test "the provider delivers and verifies the command" {
  grep -Fxq 'cfg_tracked_file "$STEP_DIR/monitor-open" /usr/share/mirroros/compositor/monitor-open 0755' "$provider/apply"
  grep -Fxq 'cfg_require cfg_tracked_file_present /usr/share/mirroros/compositor/monitor-open' "$provider/apply"
}
