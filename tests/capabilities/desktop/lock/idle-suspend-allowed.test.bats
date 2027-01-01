#!/usr/bin/env bats
# The condition of hypridle's idle suspend, with a power supply fixture and a loginctl double; nothing is suspended.

setup() {
  TEST_DIR="$(mktemp -d)"
  SCRIPT="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/lock/idle-suspend-allowed"
  export MIRROROS_POWER_SUPPLY_PATH="$TEST_DIR/power" SESSIONS="$TEST_DIR/sessions"
  mkdir -p "$TEST_DIR/bin" "$MIRROROS_POWER_SUPPLY_PATH"
  # SESSIONS holds one "<id> <remote> <state>" line per session.
  cat > "$TEST_DIR/bin/loginctl" <<'EOF'
#!/usr/bin/bash
[[ "${LOGINCTL_HANG:-}" != "$1" ]] || exec sleep 30
[[ "${LOGINCTL_FAIL:-}" != "$1" ]] || exit 1
case "$1" in
  list-sessions) while read -r id _; do printf '%s 1000 alice - 100 user - no -\n' "$id"; done < "$SESSIONS" ;;
  show-session)
    while read -r id remote state; do
      [[ "$id" != "${!#}" ]] || { printf 'Remote=%s\nState=%s\n' "$remote" "$state"; exit 0; }
    done < "$SESSIONS"
    exit 1 ;;
  *) exit 97 ;;
esac
EOF
  chmod 0755 "$TEST_DIR/bin/loginctl"
  export PATH="$TEST_DIR/bin:$PATH"
  supply AC Mains
  supply BAT0 Battery Discharging
  printf '2 no active\n3 no active\n' > "$SESSIONS"
}

teardown() { rm -rf -- "$TEST_DIR"; }

# supply <name> <type> [status] [scope]
supply() {
  mkdir -p "$MIRROROS_POWER_SUPPLY_PATH/$1"
  printf '%s\n' "$2" > "$MIRROROS_POWER_SUPPLY_PATH/$1/type"
  [ -z "${3:-}" ] || printf '%s\n' "$3" > "$MIRROROS_POWER_SUPPLY_PATH/$1/status"
  [ -z "${4:-}" ] || printf '%s\n' "$4" > "$MIRROROS_POWER_SUPPLY_PATH/$1/scope"
}

@test "allows the suspend on a discharging system battery with local sessions only" {
  run "$SCRIPT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  supply BAT0 Battery Discharging System
  run "$SCRIPT"
  [ "$status" -eq 0 ]
}

@test "one discharging system battery is enough when there are two" {
  supply BAT0 Battery 'Not charging'
  supply BAT1 Battery Discharging
  run "$SCRIPT"
  [ "$status" -eq 0 ]
}

@test "refuses while the battery is not discharging" {
  local state
  for state in Charging 'Not charging' Full Unknown; do
    supply BAT0 Battery "$state"
    run "$SCRIPT"
    [ "$status" -ne 0 ]
  done
}

@test "ignores the discharging battery of a peripheral" {
  supply BAT0 Battery 'Not charging'
  supply hidpp_battery_5 Battery Discharging Device
  run "$SCRIPT"
  [ "$status" -ne 0 ]
}

# limit <threshold> <capacity> <charger online>
limit() {
  printf '%s\n' "$1" > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  printf '%s\n' "$2" > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/capacity"
  printf '%s\n' "$3" > "$MIRROROS_POWER_SUPPLY_PATH/AC/online"
}

@test "refuses while the battery drains to the charge limit with the charger" {
  limit 80 81 1
  run "$SCRIPT"
  [ "$status" -ne 0 ]
  supply BAT1 Battery Discharging
  run "$SCRIPT"
  [ "$status" -ne 0 ]
}

@test "allows the suspend without a charger, at the limit or without an active limit" {
  local case
  for case in '80 95 0' '80 80 1' '100 95 1'; do
    # shellcheck disable=SC2086 # The case is a list of arguments.
    limit $case
    run "$SCRIPT"
    [ "$status" -eq 0 ]
  done
}

@test "refuses with the charger and a full battery without an active limit" {
  local case
  for case in '100 100 1' '100 99 1' '0 100 1'; do
    # shellcheck disable=SC2086 # The case is a list of arguments.
    limit $case
    run "$SCRIPT"
    [ "$status" -ne 0 ]
  done
  for case in '100 100 0' '100 98 1'; do
    # shellcheck disable=SC2086 # The case is a list of arguments.
    limit $case
    run "$SCRIPT"
    [ "$status" -eq 0 ]
  done
}

@test "refuses when the limit, the level or the charger cannot be read" {
  local file
  for file in BAT0/charge_control_end_threshold BAT0/capacity AC/online; do
    limit 80 95 0
    printf 'invalid\n' > "$MIRROROS_POWER_SUPPLY_PATH/$file"
    run "$SCRIPT"
    [ "$status" -ne 0 ]
  done
  for file in BAT0/capacity AC/online; do
    limit 80 95 0
    rm "$MIRROROS_POWER_SUPPLY_PATH/$file"
    run "$SCRIPT"
    [ "$status" -ne 0 ]
  done
}

@test "refuses without a readable system battery" {
  rm "$MIRROROS_POWER_SUPPLY_PATH/BAT0/status"
  run "$SCRIPT"
  [ "$status" -ne 0 ]
  rm -r "$MIRROROS_POWER_SUPPLY_PATH"
  run "$SCRIPT"
  [ "$status" -ne 0 ]
}

@test "refuses while a remote session is open and ignores one that is closing" {
  local state
  for state in active online; do
    printf '2 no active\n12 yes %s\n' "$state" > "$SESSIONS"
    run "$SCRIPT"
    [ "$status" -ne 0 ]
  done
  printf '12 yes closing\n2 no active\n' > "$SESSIONS"
  run "$SCRIPT"
  [ "$status" -eq 0 ]
}

@test "refuses when logind fails, lists nothing or returns incomplete data" {
  LOGINCTL_FAIL=list-sessions run "$SCRIPT"
  [ "$status" -ne 0 ]
  LOGINCTL_FAIL=show-session run "$SCRIPT"
  [ "$status" -ne 0 ]
  printf '2 no\n' > "$SESSIONS"
  run "$SCRIPT"
  [ "$status" -ne 0 ]
  : > "$SESSIONS"
  run "$SCRIPT"
  [ "$status" -ne 0 ]
}

@test "refuses within seconds when logind does not answer" {
  local query started
  for query in list-sessions show-session; do
    started=$SECONDS
    LOGINCTL_HANG=$query run "$SCRIPT"
    [ "$status" -ne 0 ]
    [ "$((SECONDS - started))" -lt 10 ]
  done
}
