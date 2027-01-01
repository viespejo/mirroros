#!/usr/bin/env bats
load ../support
load hardware-support

setup() {
  hardware_setup
  cat > "$CFG_TEST_DIR/bin/mirroros-notification-send" <<'EOF'
#!/usr/bin/bash
printf 'mirroros-notification-send %s\n' "$*" >> "$CFG_TEST_CALLS"
exit "${HW_NOTIFY_FAIL:-0}"
EOF
  chmod 0755 "$CFG_TEST_DIR/bin/mirroros-notification-send"
}
teardown() { cfg_test_teardown; }

watch_refreshes() {
  /usr/bin/bash -Eeuo pipefail -c '
    source "$1/capabilities/system/power/power-watch"
    [[ "$sender" == /usr/share/mirroros/shell/notifications/mirroros-notification-send ]]
    sender="$CFG_TEST_DIR/bin/mirroros-notification-send"
    power_watch_profile() { printf "profile autodetect\n" >> "$CFG_TEST_CALLS"; }
    commands=$1/capabilities/system/power
    power_watch_limit_on() { /usr/bin/bash "$commands/battery-limit" on; }
    power_watch_battery_status() { /usr/bin/bash "$commands/battery-status"; }
    framework_driver=$CFG_TEST_DIR/cros_charge_control
    confirm_delay=0
    last_source=""
    warned=0
    over_since=""
    over_warned=0
    source /dev/stdin
  ' bash "$CFG_SOURCE_ROOT" <<< "$1"
}

@test "power profiles autodetect defaults to performance on AC and balanced on battery" {
  run hardware_command power/power-profile set
  [ "$status" -eq 0 ]
  [[ "$output" == *'ac: performance'* ]]
  [ "$(< "$CFG_TEST_DIR/active-profile")" = performance ]
  export HW_ON_BATTERY=true
  run hardware_command power/power-profile set autodetect
  [ "$status" -eq 0 ]
  [[ "$output" == *'battery: balanced'* ]]
  [ ! -d "$XDG_STATE_HOME/mirroros/power-profiles" ]
}

@test "AC falls back to balanced when performance is not exposed" {
  export HW_PROFILES='aa{sv} 1 1 "Profile" s "balanced"'
  run hardware_command power/power-profile set ac
  [ "$status" -eq 0 ]
  [[ "$output" == *'ac: balanced'* ]]
  ! grep -q 'set-property' "$CFG_TEST_CALLS"
}

@test "explicit profiles are remembered independently and reused without unnecessary D-Bus writes" {
  run hardware_command power/power-profile set ac power-saver
  [ "$status" -eq 0 ]
  [ "$(< "$XDG_STATE_HOME/mirroros/power-profiles/ac")" = power-saver ]
  [ "$(stat -c %a "$XDG_STATE_HOME/mirroros/power-profiles/ac")" = 600 ]
  run hardware_command power/power-profile set battery balanced
  [ "$status" -eq 0 ]
  [ "$(< "$XDG_STATE_HOME/mirroros/power-profiles/battery")" = balanced ]
  run hardware_command power/power-profile set ac
  [ "$status" -eq 0 ]
  [[ "$output" == *'ac: power-saver'* ]]
  : > "$CFG_TEST_CALLS"
  run hardware_command power/power-profile set ac
  [ "$status" -eq 0 ]
  ! grep -q 'set-property' "$CFG_TEST_CALLS"
}

@test "invalid power-profile arguments have no effect" {
  for args in 'get' 'set usb' 'set ac turbo' 'set battery ../balanced' 'set ac balanced extra'; do
    read -r -a argv <<< "$args"
    run hardware_command power/power-profile "${argv[@]}"
    [ "$status" -eq 2 ]
  done
  run hardware_command power/power-profile
  [ "$status" -eq 2 ]
  [ ! -s "$CFG_TEST_CALLS" ]
  [ ! -d "$XDG_STATE_HOME/mirroros/power-profiles" ]
}

@test "unavailable profiles and denied switches never persist a choice" {
  export HW_PROFILES='aa{sv} 1 1 "Profile" s "balanced"'
  run hardware_command power/power-profile set ac performance
  [ "$status" -eq 4 ]
  [ ! -d "$XDG_STATE_HOME/mirroros/power-profiles" ]
  unset HW_PROFILES
  export HW_SET_FAIL=1
  run hardware_command power/power-profile set ac performance
  [ "$status" -eq 4 ]
  [ ! -d "$XDG_STATE_HOME/mirroros/power-profiles" ]
}

@test "unavailable and malformed remembered profiles are preserved and reported" {
  mkdir -p "$XDG_STATE_HOME/mirroros/power-profiles"
  printf 'performance\n' > "$XDG_STATE_HOME/mirroros/power-profiles/ac"
  export HW_PROFILES='aa{sv} 1 1 "Profile" s "balanced"'
  run hardware_command power/power-profile set ac
  [ "$status" -eq 4 ]
  [ "$(< "$XDG_STATE_HOME/mirroros/power-profiles/ac")" = performance ]
  printf 'invalid;reboot\n' > "$XDG_STATE_HOME/mirroros/power-profiles/ac"
  run hardware_command power/power-profile set ac
  [ "$status" -eq 4 ]
  ! grep -q 'set-property' "$CFG_TEST_CALLS"
}

@test "unavailable UPower or PPD returns an honest failure without profile state" {
  export HW_BUS_FAIL=1
  run hardware_command power/power-profile set
  [ "$status" -eq 4 ]
  [[ "$output" == *'Power profiles unavailable'* ]]
  [ ! -d "$XDG_STATE_HOME/mirroros/power-profiles" ]
}

@test "watcher applies profiles once at login and once per power-source transition" {
  run watch_refreshes 'power_watch_refresh
power_watch_refresh
export HW_ON_BATTERY=true
power_watch_refresh
power_watch_refresh
export HW_ON_BATTERY=false
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ "$(grep -c '^profile autodetect$' "$CFG_TEST_CALLS")" -eq 3 ]
  ! grep -q '^mirroros-notification-send ' "$CFG_TEST_CALLS"
}

@test "watcher sends one warning at 10 percent and rearms after leaving low discharge" {
  run watch_refreshes 'export HW_BATTERY_PRESENT=true HW_ON_BATTERY=true HW_BATTERY_PERCENT=10
power_watch_refresh
power_watch_refresh
export HW_BATTERY_PERCENT=9.5
power_watch_refresh
export HW_BATTERY_PERCENT=11
power_watch_refresh
export HW_BATTERY_PERCENT=10
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ "$(grep -Fxc 'mirroros-notification-send -u normal -g 󱐋 -i battery-caution -t 30000 -- Low battery Battery at or below 10%; connect AC power.' "$CFG_TEST_CALLS")" -eq 2 ]
}

@test "charging rearms warnings and low AC or absent batteries never warn" {
  run watch_refreshes 'export HW_BATTERY_PRESENT=true HW_ON_BATTERY=true HW_BATTERY_PERCENT=5
power_watch_refresh
export HW_BATTERY_STATE=1 HW_ON_BATTERY=false
power_watch_refresh
export HW_BATTERY_STATE=2 HW_ON_BATTERY=true
power_watch_refresh
export HW_BATTERY_PRESENT=false
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ "$(grep -c '^mirroros-notification-send ' "$CFG_TEST_CALLS")" -eq 2 ]
  [[ "$output" == *'Battery unavailable'* ]]
}

@test "a discharging low battery warns even when UPower still reports AC" {
  run watch_refreshes 'export HW_BATTERY_PRESENT=true HW_ON_BATTERY=false HW_BATTERY_STATE=2 HW_BATTERY_PERCENT=9
power_watch_refresh
power_watch_refresh
export HW_BATTERY_STATE=1
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ "$(grep -c '^mirroros-notification-send ' "$CFG_TEST_CALLS")" -eq 1 ]
  [ "$(grep -c '^profile autodetect$' "$CFG_TEST_CALLS")" -eq 1 ]
}

@test "malformed battery data does not fabricate a notification" {
  run watch_refreshes 'export HW_BATTERY_PRESENT=true HW_ON_BATTERY=true HW_BATTERY_PERCENT=invalid
power_watch_refresh'
  [ "$status" -eq 0 ]
  [[ "$output" == *'invalid percentage'* ]]
  ! grep -q '^mirroros-notification-send ' "$CFG_TEST_CALLS"
}

@test "watcher monitor failure propagates for service restart" {
  export HW_MONITOR_FAIL=1
  # Avoid running the installed profile path; only exercise main's monitor lifecycle.
  run /usr/bin/bash -Eeuo pipefail -c 'source "$1/capabilities/system/power/power-watch"
power_watch_profile() { :; }
power_watch_main' bash "$CFG_SOURCE_ROOT"
  [ "$status" -eq 17 ]
}

@test "failed notification retries without rearming a successful low episode" {
  run watch_refreshes 'export HW_BATTERY_PRESENT=true HW_ON_BATTERY=true HW_BATTERY_PERCENT=5 HW_NOTIFY_FAIL=1
power_watch_refresh
export HW_NOTIFY_FAIL=0
power_watch_refresh
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ "$(grep -c '^mirroros-notification-send ' "$CFG_TEST_CALLS")" -eq 2 ]
}

@test "missing sender leaves the watcher running and the warning pending" {
  run watch_refreshes 'export HW_BATTERY_PRESENT=true HW_ON_BATTERY=true HW_BATTERY_PERCENT=5
sender+=.missing
power_watch_refresh
[[ "$warned" == 0 ]]
export HW_ON_BATTERY=false
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ "$(grep -c "^profile autodetect$" "$CFG_TEST_CALLS")" -eq 2 ]
  ! grep -q '^mirroros-notification-send ' "$CFG_TEST_CALLS"
}

battery_fixture() {
  # $1 state, $2 percentage, $3 energy-rate; sysfs thresholds and AC presence come from the caller.
  export MIRROROS_POWER_SUPPLY_PATH=$CFG_TEST_DIR/power_supply
  export MIRROROS_SLEEP_HISTORY=$CFG_TEST_DIR/sleep-history.tsv
  export HW_UPOWER_DEVICES=$'/org/freedesktop/UPower/devices/battery_hidpp_battery_4\n/org/freedesktop/UPower/devices/line_power_AC\n/org/freedesktop/UPower/devices/battery_BAT0\n'
  mkdir -p "$CFG_TEST_DIR/upower" "$MIRROROS_POWER_SUPPLY_PATH/BAT0" "$MIRROROS_POWER_SUPPLY_PATH/AC"
  printf '  native-path:          hidpp_battery_4\n  power supply:         no\n  mouse\n    percentage:          20%%\n' \
    > "$CFG_TEST_DIR/upower/battery_hidpp_battery_4"
  printf '  native-path:          BAT0\n  power supply:         yes\n  battery\n    present:             yes\n    state:               %s\n    energy:              40 Wh\n    energy-full:         50.2 Wh\n    energy-rate:         %s W\n    percentage:          %s%%\n    capacity:            88%%\n' \
    "$1" "$3" "$2" > "$CFG_TEST_DIR/upower/battery_BAT0"
  printf 'Mains\n' > "$MIRROROS_POWER_SUPPLY_PATH/AC/type"
  printf '%s\n' "${HW_AC_ONLINE:-0}" > "$MIRROROS_POWER_SUPPLY_PATH/AC/online"
  printf '412\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/cycle_count"
}

limit_fixture() {
  # $1 state, $2 percentage, $3 energy-rate, $4 kernel end threshold; UPower supports the limit and its range is 70-80.
  battery_fixture "$1" "$2" "$3"
  printf '    charge-start-threshold:        70%%\n    charge-end-threshold:          80%%\n    charge-threshold-supported:    yes\n' \
    >> "$CFG_TEST_DIR/upower/battery_BAT0"
  printf '%s\n' "$4" > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  full_once=$XDG_STATE_HOME/mirroros/charge-limit/full-once
}

sleep_entry() {
  # $1 mode, $2 seconds, $3 charger, $4 and $5 energy before and after; the rounded columns stay empty.
  printf '1798811118\t%s\t%s\t%s\t\t\t\t\t\tsuspend\t%s\t%s\t\n' "$@" >> "$MIRROROS_SLEEP_HISTORY"
}

@test "battery-status reports machine-readable discharge details from the system battery only" {
  battery_fixture discharging 80 8
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  [ "$output" = $'percentage\t80\nstate\tdischarging\nrate\t8\nsize\t50\ncycles\t412\ntime\t300\nhealth\t88\nlimit_supported\t0' ]
  ! grep -q 'battery_hidpp_battery_4' <<< "$output"
}

@test "battery-status prefers the instantaneous sysfs rate and counts charging time to the charge limit" {
  battery_fixture charging 60 5
  printf '2000000\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/power_now"
  printf '75\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_start_threshold"
  printf '90\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  grep -qxF $'rate\t2' <<< "$output"
  grep -qxF $'threshold\t75-90' <<< "$output"
  grep -qxF $'state\tcharging' <<< "$output"
  # (50.2 Wh * 0.90 - 40 Wh) / 2 W = 2.59 h, rounded to the nearest minute.
  grep -qxF $'time\t155' <<< "$output"
}

@test "battery-status parses UPower in the C locale under a decimal-comma session" {
  battery_fixture discharging 80 8.5
  export HW_UPOWER_LOCALE_COMMA=1 LC_NUMERIC=es_ES.UTF-8
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  grep -qxF $'size\t50' <<< "$output"
  grep -qxF $'rate\t8.5' <<< "$output"
  # 40 Wh / 8.5 W = 4.71 h, rounded to the nearest minute.
  grep -qxF $'time\t282' <<< "$output"
}

@test "battery-status prefers the kernel charge thresholds over UPower policy values" {
  battery_fixture fully-charged 94 0
  printf '    charge-start-threshold:        95%%\n    charge-end-threshold:          80%%\n' \
    >> "$CFG_TEST_DIR/upower/battery_BAT0"
  printf '95\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_start_threshold"
  printf '100\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  grep -qxF $'threshold\t95-100' <<< "$output"
  rm "$MIRROROS_POWER_SUPPLY_PATH"/BAT0/charge_control_*_threshold
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  grep -qxF $'threshold\t95-80' <<< "$output"
}

@test "battery-status reports holding on AC at an active charge limit" {
  export HW_AC_ONLINE=1
  for case in 'pending-charge 80 0' 'fully-charged 95 0' 'charging 95 0.1'; do
    read -r state percentage rate <<< "$case"
    battery_fixture "$state" "$percentage" "$rate"
    printf '95\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
    run hardware_command power/battery-status
    [ "$status" -eq 0 ]
    grep -qxF $'state\tholding' <<< "$output"
    grep -qxF $'threshold\t95' <<< "$output"
  done
  battery_fixture fully-charged 100 0
  printf '100\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-status
  grep -qxF $'state\tfully-charged' <<< "$output"
  HW_AC_ONLINE=0 battery_fixture pending-charge 80 0
  printf '95\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-status
  grep -qxF $'state\tpending-charge' <<< "$output"
}

@test "battery-status without a system battery or UPower is unavailable without fabricated values" {
  battery_fixture discharging 80 8
  export HW_UPOWER_DEVICES=$'/org/freedesktop/UPower/devices/battery_hidpp_battery_4\n'
  run hardware_command power/battery-status
  [ "$status" -eq 4 ]
  [[ "$output" == *'Battery unavailable'* ]]
  [[ "$output" != *percentage* ]]
  HW_UPOWER_FAIL=1 run hardware_command power/battery-status
  [ "$status" -eq 4 ]
  run hardware_command power/battery-status --shell
  [ "$status" -eq 2 ]
}

@test "battery-status takes health from the kernel energy or charge and omits it without data" {
  local battery=$CFG_TEST_DIR/power_supply/BAT0
  battery_fixture discharging 80 8
  printf '47020000\n' > "$battery/energy_full"
  printf '57000000\n' > "$battery/energy_full_design"
  run hardware_command power/battery-status
  grep -qxF $'health\t82' <<< "$output"
  rm "$battery"/energy_full*
  printf '4900000\n' > "$battery/charge_full"
  printf '4800000\n' > "$battery/charge_full_design"
  run hardware_command power/battery-status
  grep -qxF $'health\t100' <<< "$output"
  rm "$battery"/charge_full*
  sed -i '/capacity:/d' "$CFG_TEST_DIR/upower/battery_BAT0"
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  run grep '^health' <<< "$output"
  [ "$status" -eq 1 ]
}

@test "battery-status reads the limit state from the kernel and its support from UPower" {
  limit_fixture discharging 60 8 75
  printf '    charge-threshold-enabled:      no\n' >> "$CFG_TEST_DIR/upower/battery_BAT0"
  run hardware_command power/battery-status
  [[ "$output" == *$'limit_supported\t1\nlimit_state\ton\nlimit_end\t75'* ]]
  printf '100\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-status
  [[ "$output" == *$'limit_supported\t1\nlimit_state\toff\nlimit_end\t80'* ]]
  mkdir -p "${full_once%/*}"
  : > "$full_once"
  run hardware_command power/battery-status
  [[ "$output" == *$'limit_state\tonce\nlimit_end\t80'* ]]
  rm "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-status
  [[ "$output" == *$'limit_supported\t0'* ]]
  [[ "$output" != *limit_state* ]]
}

@test "battery-status reports draining only above an active limit with the charger connected" {
  export HW_AC_ONLINE=1
  limit_fixture discharging 90 8 75
  run hardware_command power/battery-status
  grep -qxF $'state\tdraining' <<< "$output"
  # (40 Wh - 50.2 Wh * 0.75) / 8 W = 0.29 h, rounded to the nearest minute.
  grep -qxF $'time\t18' <<< "$output"
  limit_fixture discharging 75 8 75
  run hardware_command power/battery-status
  grep -qxF $'state\tdischarging' <<< "$output"
  limit_fixture discharging 90 8 100
  run hardware_command power/battery-status
  grep -qxF $'state\tdischarging' <<< "$output"
  HW_AC_ONLINE=0 limit_fixture discharging 90 8 75
  run hardware_command power/battery-status
  grep -qxF $'state\tdischarging' <<< "$output"
}

@test "battery-status calculates the last suspend and hibernation drain from valid records only" {
  battery_fixture discharging 80 8
  sleep_entry hibernate 33602 0 34560000 34380000
  sleep_entry s2idle 7200 0 40000000 39000000
  sleep_entry s2idle 3600 0 39000000 38000000
  # Ignored: too short, with a charger, without energy, and hybrid sleep.
  sleep_entry s2idle 299 0 38000000 30000000
  sleep_entry s2idle 3600 1 38000000 30000000
  sleep_entry hibernate 3600 0 '' ''
  sleep_entry hybrid-sleep 3600 0 38000000 30000000
  run hardware_command power/battery-status
  [ "$status" -eq 0 ]
  [[ "$output" == *$'suspend_w\t1.000\nsuspend_duration\t3600\nhibernate_w\t0.019\nhibernate_duration\t33602' ]]
  rm "$MIRROROS_SLEEP_HISTORY"
  sleep_entry s2idle 300 0 40000000 39900000
  run hardware_command power/battery-status
  [[ "$output" == *$'suspend_w\t1.200\nsuspend_duration\t300' ]]
  [[ "$output" != *hibernate* ]]
}

@test "battery-limit changes the system battery through UPower and keeps the one-time request in step" {
  limit_fixture discharging 60 8 100
  local call='busctl --system call org.freedesktop.UPower /org/freedesktop/UPower/devices/battery_BAT0 org.freedesktop.UPower.Device EnableChargeThreshold b'
  run hardware_command power/battery-limit on
  [ "$status" -eq 0 ]
  [ "$(< "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold")" = 80 ]
  grep -qxF "$call true" "$CFG_TEST_CALLS"
  run hardware_command power/battery-limit once
  [ "$status" -eq 0 ]
  [ "$(< "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold")" = 100 ]
  grep -qxF "$call false" "$CFG_TEST_CALLS"
  [ -f "$full_once" ]
  run hardware_command power/battery-limit on
  [ "$status" -eq 0 ]
  [ ! -e "$full_once" ]
  run hardware_command power/battery-limit once
  run hardware_command power/battery-limit off
  [ "$status" -eq 0 ]
  [ ! -e "$full_once" ]
}

@test "battery-limit reports denied and ineffective changes and leaves the one-time request as it was" {
  local failure
  for failure in HW_LIMIT_FAIL HW_LIMIT_IGNORED; do
    limit_fixture discharging 60 8 80
    export "$failure=1"
    run hardware_command power/battery-limit once
    [ "$status" -eq 4 ]
    [[ "$output" == *'Charge limit unavailable'* ]]
    [ ! -e "$full_once" ]
    printf '100\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
    mkdir -p "${full_once%/*}"
    : > "$full_once"
    run hardware_command power/battery-limit on
    [ "$status" -eq 4 ]
    [ -f "$full_once" ]
    rm "$full_once"
    unset "$failure"
  done
}

@test "battery-limit turns the limit on again when the one-time request cannot be saved" {
  limit_fixture discharging 60 8 80
  mkdir -p "$XDG_STATE_HOME/mirroros"
  : > "$XDG_STATE_HOME/mirroros/charge-limit"
  run hardware_command power/battery-limit once
  [ "$status" -eq 4 ]
  [ "$(< "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold")" = 80 ]
}

full_once_fixture() {
  # A pending one-time full charge with the limit off; $1 is the content of the request.
  limit_fixture charging 60 8 100
  end_file=$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold
  export HW_BATTERY_PRESENT=true
  mkdir -p "${full_once%/*}"
  printf '%s' "${1:-}" > "$full_once"
}

@test "watcher keeps a full battery without the limit until it is used below 95 percent" {
  full_once_fixture
  run watch_refreshes 'export HW_BATTERY_STATE=1 HW_BATTERY_PERCENT=60
power_watch_refresh
[[ "$(< "$full_once")" == charging ]]
export HW_BATTERY_STATE=4 HW_BATTERY_PERCENT=100
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ -f "$full_once" ]
  [ "$(< "$end_file")" = 100 ]
  local state
  for state in 4 5; do
    full_once_fixture
    # Requested with the battery already full, so it never reports charging.
    HW_BATTERY_STATE=$state HW_BATTERY_PERCENT=100 run watch_refreshes 'power_watch_refresh'
    [ "$status" -eq 0 ]
    [ "$(< "$full_once")" = charging ]
    [ "$(< "$end_file")" = 100 ]
    HW_BATTERY_STATE=2 HW_BATTERY_PERCENT=95 run watch_refreshes 'power_watch_refresh'
    [ "$status" -eq 0 ]
    [ "$(< "$full_once")" = charging ]
    [ "$(< "$end_file")" = 100 ]
    HW_BATTERY_STATE=2 HW_BATTERY_PERCENT=94 run watch_refreshes 'power_watch_refresh'
    [ "$status" -eq 0 ]
    [ ! -e "$full_once" ]
    [ "$(< "$end_file")" = 80 ]
  done
}

@test "watcher keeps a one-time full charge that has not started" {
  full_once_fixture
  # Resting at the limit, which UPower can report as full, and waiting for a charger.
  run watch_refreshes 'export HW_BATTERY_PERCENT=79
for HW_BATTERY_STATE in 4 5 2; do
  export HW_BATTERY_STATE
  power_watch_refresh
done'
  [ "$status" -eq 0 ]
  [ -f "$full_once" ]
  [ "$(< "$end_file")" = 100 ]
}

@test "watcher restores the limit when the charger is removed after charging, also after a restart" {
  full_once_fixture
  HW_BATTERY_STATE=1 run watch_refreshes 'power_watch_refresh'
  [ "$status" -eq 0 ]
  [ -f "$full_once" ]
  HW_BATTERY_STATE=2 run watch_refreshes 'power_watch_refresh'
  [ "$status" -eq 0 ]
  [ ! -e "$full_once" ]
  [ "$(< "$end_file")" = 80 ]
}

@test "watcher ignores a charger that comes back while it negotiates" {
  full_once_fixture charging
  run watch_refreshes 'sleep() { export HW_BATTERY_STATE=1; }
export HW_BATTERY_STATE=2
power_watch_refresh'
  [ "$status" -eq 0 ]
  [ -f "$full_once" ]
  [ "$(< "$end_file")" = 100 ]
}

@test "a failed restore is retried and does not stop profiles or the low-battery warning" {
  full_once_fixture charging
  run watch_refreshes 'export HW_BATTERY_STATE=2 HW_BATTERY_PERCENT=9 HW_LIMIT_FAIL=1
power_watch_refresh
[[ -f "$full_once" ]]
export HW_LIMIT_FAIL=0 HW_ON_BATTERY=true
power_watch_refresh'
  [ "$status" -eq 0 ]
  [[ "$output" == *'will retry'* ]]
  [ ! -e "$full_once" ]
  [ "$(grep -c '^profile autodetect$' "$CFG_TEST_CALLS")" -eq 2 ]
  [ "$(grep -c '^mirroros-notification-send .*Low battery' "$CFG_TEST_CALLS")" -eq 1 ]
}

@test "watcher warns once per episode after 5 minutes of charging 3 points above the limit" {
  limit_fixture charging 83 8 80
  export HW_BATTERY_PRESENT=true HW_BATTERY_STATE=1
  run watch_refreshes 'export HW_BATTERY_PERCENT=83
power_watch_refresh
SECONDS=$((over_since + 290))
power_watch_refresh
[[ "$over_warned" == 0 ]]
SECONDS=$((over_since + 300))
export HW_NOTIFY_FAIL=1
power_watch_refresh
[[ "$over_warned" == 0 ]]
export HW_NOTIFY_FAIL=0
power_watch_refresh
power_watch_refresh
[[ "$over_warned" == 1 ]]
export HW_BATTERY_STATE=5
power_watch_refresh
export HW_BATTERY_STATE=1
: > "$framework_driver"
power_watch_refresh
SECONDS=$((over_since + 300))
power_watch_refresh'
  [ "$status" -eq 0 ]
  local notice='mirroros-notification-send -u normal -i battery-caution -t 30000 -- Charge limit not working The battery keeps charging above the 80% limit.'
  # The failed attempt and its retry, then the second episode with the Framework text.
  [ "$(grep -Fxc "$notice" "$CFG_TEST_CALLS")" -eq 2 ]
  [ "$(grep -Fxc "$notice Set the battery charge limit to 99% in the BIOS." "$CFG_TEST_CALLS")" -eq 1 ]
}

@test "watcher does not warn near the limit, without a limit or without a readable status" {
  local case percentage end devices
  for case in '82.9 80' '95 100' '95 80 none'; do
    read -r percentage end devices <<< "$case"
    limit_fixture charging 95 8 "$end"
    [ -z "$devices" ] || export HW_UPOWER_DEVICES=''
    HW_BATTERY_PRESENT=true HW_BATTERY_STATE=1 HW_BATTERY_PERCENT=$percentage run watch_refreshes 'power_watch_refresh
SECONDS=$((SECONDS + 900))
power_watch_refresh'
    [ "$status" -eq 0 ]
  done
  run grep '^mirroros-notification-send ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}

@test "battery-limit without support, a system battery or valid arguments never calls UPower to change it" {
  battery_fixture discharging 60 8
  printf '100\n' > "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-limit on
  [ "$status" -eq 4 ]
  limit_fixture discharging 60 8 100
  rm "$MIRROROS_POWER_SUPPLY_PATH/BAT0/charge_control_end_threshold"
  run hardware_command power/battery-limit on
  [ "$status" -eq 4 ]
  HW_UPOWER_DEVICES=$'/org/freedesktop/UPower/devices/battery_hidpp_battery_4\n' run hardware_command power/battery-limit on
  [ "$status" -eq 4 ]
  for args in '' 'toggle' 'on extra'; do
    read -r -a argv <<< "$args"
    run hardware_command power/battery-limit "${argv[@]}"
    [ "$status" -eq 2 ]
  done
  run grep EnableChargeThreshold "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}
