#!/usr/bin/env bats
# The keyboard-mode command with loginctl, systemctl and hyprctl doubles; no unit or layout is touched.

setup() {
  TEST_DIR="$(mktemp -d)"
  export TEST_DIR CALLS="$TEST_DIR/calls"
  SCRIPT="$BATS_TEST_DIRNAME/../../../capabilities/system/keyboard/keyboard-mode"
  mkdir -p "$TEST_DIR/bin" "$TEST_DIR/runtime"
  for tool in loginctl systemctl hyprctl; do
    cp "$BATS_TEST_DIRNAME/doubles/keyboard-$tool" "$TEST_DIR/bin/$tool"
  done
  chmod 0755 "$TEST_DIR/bin/"*
  export PATH="$TEST_DIR/bin:$PATH"
  export HOME="$TEST_DIR/home" XDG_STATE_HOME="$TEST_DIR/state" XDG_RUNTIME_DIR="$TEST_DIR/runtime"
  export MIRROROS_KEYBOARD_DEVICE="$TEST_DIR/event-kbd" MIRROROS_KANATA_UNIT="$TEST_DIR/mirroros-kanata@.service"
  : > "$MIRROROS_KEYBOARD_DEVICE"
  : > "$MIRROROS_KANATA_UNIT"
  : > "$CALLS"
  MARKER="$XDG_STATE_HOME/mirroros/keyboard/ferris"
  UNIT=mirroros-kanata@11.service
}

teardown() { rm -rf -- "$TEST_DIR"; }
refute() { if "$@"; then return 1; fi; }

index_is() { [ "$(< "$TEST_DIR/index")" = "$1" ]; }
ferris_on() { [ -e "$TEST_DIR/units/$UNIT" ]; }
mode() { run /usr/bin/bash "$SCRIPT" "$@"; }
# Unit operations requested by the command, without the read-only is-active queries.
unit_ops() { grep '^systemctl --no-ask-password' "$CALLS" || true; }

@test "next walks the native layouts in configured order, then Ferris, then wraps to the first layout" {
  mode next
  [ "$status" -eq 0 ]
  index_is 1
  refute ferris_on
  [ ! -e "$MARKER" ]
  mode next
  [ "$status" -eq 0 ]
  index_is 1
  ferris_on
  [ -f "$MARKER" ]
  [ "$(unit_ops)" = "systemctl --no-ask-password start $UNIT" ]
  : > "$CALLS"
  mode next
  [ "$status" -eq 0 ]
  index_is 0
  refute ferris_on
  [ ! -e "$MARKER" ]
  [ "$(unit_ops)" = "systemctl --no-ask-password stop $UNIT" ]
  # Leaving Ferris stops the instance before the native layout is selected.
  [ "$(grep -nE '^(systemctl --no-ask-password|hyprctl switchxkblayout)' "$CALLS" | cut -d: -f2-)" = \
    "$(printf 'systemctl --no-ask-password stop %s\nhyprctl switchxkblayout all 0' "$UNIT")" ]
}

@test "prev enters Ferris from the first layout and leaves it to the last native layout" {
  mode prev
  [ "$status" -eq 0 ]
  ferris_on
  index_is 1
  [ -f "$MARKER" ]
  mode prev
  [ "$status" -eq 0 ]
  refute ferris_on
  index_is 1
  [ ! -e "$MARKER" ]
}

@test "entering Ferris selects the us layout on all keyboards wherever it is configured" {
  export KM_LAYOUTS=us,es
  printf '1\n' > "$TEST_DIR/index"
  mode next
  [ "$status" -eq 0 ]
  index_is 0
  ferris_on
  grep -qx 'hyprctl switchxkblayout all 0' "$CALLS"
}

@test "a failed start keeps the keyboard native in its previous layout and records no preference" {
  export KM_START_FAIL=1
  printf '1\n' > "$TEST_DIR/index"
  mode next
  [ "$status" -eq 4 ]
  [[ "$output" == *"cannot start $UNIT"* ]]
  index_is 1
  refute ferris_on
  [ ! -e "$MARKER" ]
}

@test "without the built-in keyboard Ferris is absent from the cycle and nothing fails" {
  rm -f "$MIRROROS_KEYBOARD_DEVICE"
  mode next
  [ "$status" -eq 0 ]
  index_is 1
  mode next
  [ "$status" -eq 0 ]
  index_is 0
  [ -z "$(unit_ops)" ]
  mode status
  [ "$status" -eq 0 ]
  [ "$output" = unavailable ]
}

@test "without the installed unit Ferris is unavailable" {
  rm -f "$MIRROROS_KANATA_UNIT"
  mode status
  [ "$output" = unavailable ]
  printf '1\n' > "$TEST_DIR/index"
  mode next
  index_is 0
  [ -z "$(unit_ops)" ]
}

@test "an SSH-only user has no graphical session, so Ferris is unavailable and restore does nothing" {
  export KM_SESSIONS=27 KM_SESSION_27='Type=tty Remote=yes Active=yes Seat= Class=user State=active'
  mkdir -p "${MARKER%/*}"
  : > "$MARKER"
  mode status
  [ "$output" = unavailable ]
  mode restore
  [ "$status" -eq 0 ]
  [[ "$output" == *'Ferris mode is unavailable'* ]]
  [ -z "$(unit_ops)" ]
  [ -e "$MARKER" ]
}

@test "the session comes from logind, never from XDG_SESSION_ID, and must be unique" {
  export XDG_SESSION_ID=99 KM_SESSIONS='27 11' KM_SESSION_27='Type=tty Remote=yes Active=yes Seat= Class=user State=active'
  printf '1\n' > "$TEST_DIR/index"
  mode next
  [ "$status" -eq 0 ]
  [ "$(unit_ops)" = "systemctl --no-ask-password start $UNIT" ]
  export KM_SESSIONS='11 12' KM_SESSION_12='Type=wayland Remote=no Active=yes Seat=seat0 Class=user State=active'
  mode status
  [ "$output" = unavailable ]
  export KM_SESSIONS=11 KM_SESSION_11='Type=wayland Remote=no Active=no Seat=seat0 Class=user State=online'
  mode status
  [ "$output" = unavailable ]
}

@test "restore re-applies Ferris only when the marker exists and keeps the marker" {
  printf '0\n' > "$TEST_DIR/index"
  mode restore
  [ "$status" -eq 0 ]
  [ -z "$(unit_ops)" ]
  refute grep -q switchxkblayout "$CALLS"
  mkdir -p "${MARKER%/*}"
  : > "$MARKER"
  mode restore
  [ "$status" -eq 0 ]
  index_is 1
  ferris_on
  [ -e "$MARKER" ]
  : > "$CALLS"
  mode restore
  [ "$status" -eq 0 ]
  [ -z "$(unit_ops)" ]
}

@test "status reports native or ferris from the instance state" {
  mode status
  [ "$status" -eq 0 ]
  [ "$output" = native ]
  mode next
  mode next
  mode status
  [ "$output" = ferris ]
}

@test "lock-stop stops a running instance without waiting and lock-restore restarts it, without touching the marker" {
  mode prev
  ferris_on
  : > "$CALLS"
  mode lock-stop
  [ "$status" -eq 0 ]
  [ "$(unit_ops)" = "systemctl --no-ask-password stop --no-block $UNIT" ]
  refute ferris_on
  [ -f "$MARKER" ]
  mode lock-restore
  [ "$status" -eq 0 ]
  ferris_on
  [ -f "$MARKER" ]
  [ ! -e "$XDG_RUNTIME_DIR/mirroros/keyboard/lock-active" ]
  : > "$CALLS"
  mode lock-restore
  [ "$status" -eq 0 ]
  [ -z "$(unit_ops)" ]
}

@test "lock-restore starts nothing when the instance was not running before locking" {
  mode lock-stop
  [ "$status" -eq 0 ]
  mode lock-restore
  [ "$status" -eq 0 ]
  [ -z "$(unit_ops)" ]
  refute ferris_on
}

@test "an emergency exit leaves the instance stopped and the marker unchanged until the next explicit choice" {
  mode prev
  rm -f "$TEST_DIR/units/$UNIT"
  mode status
  [ "$output" = native ]
  [ -f "$MARKER" ]
  mode lock-stop
  mode lock-restore
  refute ferris_on
}

@test "unreadable layouts fail with exit 4 and usage errors with exit 2" {
  KM_DEVICES_FAIL=1 mode next
  [ "$status" -eq 4 ]
  [ -z "$(unit_ops)" ]
  mode
  [ "$status" -eq 2 ]
  mode toggle
  [ "$status" -eq 2 ]
  mode next extra
  [ "$status" -eq 2 ]
}

@test "every Ferris change raises the bar event, a native switch does not, and a failed event is ignored" {
  local event='hyprctl dispatch hl.dsp.event("mirroros-keyboard-mode")'
  mode next
  refute grep -qxF "$event" "$CALLS"
  mode next
  [ "$(grep -cxF "$event" "$CALLS")" -eq 1 ]
  # Leaving Ferris to the us layout it already selected raises no activelayout, so the event is the only signal.
  : > "$CALLS"
  mode next
  index_is 0
  [ "$(grep -cxF "$event" "$CALLS")" -eq 1 ]
  [ "$(tail -n 1 "$CALLS")" = "$event" ]
  mode prev
  : > "$CALLS"
  mode lock-stop
  mode lock-restore
  [ "$(grep -cxF "$event" "$CALLS")" -eq 2 ]
  rm -f "$TEST_DIR/units/$UNIT"
  : > "$CALLS"
  mode restore
  [ "$(grep -cxF "$event" "$CALLS")" -eq 1 ]
  : > "$CALLS"
  KM_DISPATCH_FAIL=1 mode next
  [ "$status" -eq 0 ]
  refute ferris_on
  grep -qxF "$event" "$CALLS"
}

@test "a quick second command waits for the first one and then acts on the state it left" {
  mkdir -p "$XDG_RUNTIME_DIR/mirroros/keyboard"
  flock "$XDG_RUNTIME_DIR/mirroros/keyboard/mode.lock" sleep 1 &
  sleep 0.2
  mode next
  wait
  [ "$status" -eq 0 ]
  index_is 1
}

@test "a command still blocked after 3 s fails with exit 4 and changes nothing, while status never waits" {
  mkdir -p "$XDG_RUNTIME_DIR/mirroros/keyboard"
  flock "$XDG_RUNTIME_DIR/mirroros/keyboard/mode.lock" sleep 5 &
  sleep 0.2
  mode status
  [ "$status" -eq 0 ]
  [ "$output" = native ]
  mode next
  [ "$status" -eq 4 ]
  [[ "$output" == *'another keyboard-mode command is still running'* ]]
  [ ! -e "$TEST_DIR/index" ]
  [ -z "$(unit_ops)" ]
  wait
}
