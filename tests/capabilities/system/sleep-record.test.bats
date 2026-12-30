#!/usr/bin/env bats
# The systemd sleep hook of ADR 0058, on a fixture of /sys, /proc, /run and /var; nothing is suspended.

setup() {
  TEST_DIR="$(mktemp -d)"
  HOOK="$BATS_TEST_DIRNAME/../../../capabilities/system/power/sleep-record"
  export MIRROROS_SLEEP_RECORD_ROOT="$TEST_DIR/root" SYSTEMD_SLEEP_ACTION=suspend
  ROOT=$MIRROROS_SLEEP_RECORD_ROOT
  HISTORY=$ROOT/var/lib/mirroros/sleep-history.tsv
  mkdir -p "$TEST_DIR/bin"
  export PATH="$TEST_DIR/bin:$PATH"
  put sys/power/mem_sleep '[s2idle] deep'
  put sys/power/suspend_stats/total_hw_sleep 1000000
  put sys/power/pm_wakeup_irq 9
  put sys/kernel/irq/9/actions acpi,pinctrl_amd
  put proc/uptime '1000.00 5000.00'
  put sys/class/power_supply/AC/type Mains
  put sys/class/power_supply/AC/online 0
  battery status Discharging
  battery energy_now 40000000
  battery energy_full 50000000
}

teardown() { rm -rf -- "$TEST_DIR"; }

# put <path> <content>
put() { mkdir -p "$ROOT/$(dirname "$1")"; printf '%s\n' "$2" > "$ROOT/$1"; }

battery() { put sys/class/power_supply/BAT0/type Battery; put "sys/class/power_supply/BAT0/$1" "$2"; }

hook() { run bash "$HOOK" "$@"; [ "$status" -eq 0 ]; }

# Two hours asleep, 98% of them in hardware sleep, that used 1 Wh.
two_hours() {
  put proc/uptime '8200.00 5000.00'
  put sys/power/suspend_stats/total_hw_sleep 7057000000
  battery energy_now 39000000
}

# column <number>, of the last entry
column() { tail -n 1 "$HISTORY" | cut -f "$1"; }

@test "one suspend adds one entry with every field" {
  before=$(date +%s)
  hook pre suspend
  [ ! -e "$HISTORY" ]
  two_hours
  hook post suspend
  [ -z "$output" ]
  [ "$(wc -l < "$HISTORY")" -eq 1 ]
  [ "$(column 1)" -ge "$before" ]
  expected=$(printf '%s\t' s2idle 7200 0 2.0 1.00 1.0 0.5 98 suspend 40000000 39000000)
  [ "$(column 2-)" = "${expected}9 acpi,pinctrl_amd" ]
  [ "$(stat -c %a "$HISTORY")" = 644 ]
  [ "$(find "$ROOT/run" "$ROOT/var" -type f | wc -l)" -eq 1 ]
}

@test "only the last 200 entries remain" {
  mkdir -p "$(dirname "$HISTORY")"
  for i in {1..205}; do printf 'old-%s\t\t\n' "$i"; done > "$HISTORY"
  hook pre suspend
  two_hours
  hook post suspend
  [ "$(wc -l < "$HISTORY")" -eq 200 ]
  [ "$(head -n 1 "$HISTORY")" = "$(printf 'old-7\t\t')" ]
  [ "$(column 11)" = 40000000 ]
}

@test "a battery that reports charge is converted with its design voltage" {
  rm "$ROOT"/sys/class/power_supply/BAT0/energy_*
  battery charge_now 3000000
  battery charge_full 4000000
  battery voltage_min_design 15000000
  battery voltage_now 16000000
  hook pre suspend
  two_hours
  rm "$ROOT/sys/class/power_supply/BAT0/energy_now"
  battery charge_now 2900000
  battery voltage_now 17000000
  hook post suspend
  [ "$(column 5-8)" = "$(printf '2.5\t1.50\t1.2\t0.8')" ]
  [ "$(column 11-12)" = "$(printf '45000000\t43500000')" ]
}

@test "the drain is empty with a charger before, after or during sleep" {
  for moment in before after during; do
    battery status Discharging
    battery energy_now 40000000
    put proc/uptime '1000.00 1.00'
    [ "$moment" != before ] || battery status Charging
    hook pre suspend
    two_hours
    battery status Discharging
    [ "$moment" != after ] || { battery status 'Not charging'; put sys/class/power_supply/AC/online 1; }
    [ "$moment" != during ] || battery energy_now 41000000
    hook post suspend
    put sys/class/power_supply/AC/online 0
    [ "$(column 4)" = 1 ]
    [ "$(column 5-8)" = "$(printf '\t\t\t')" ]
    [ "$(column 11)" = 40000000 ]
  done
}

@test "a discharging battery outweighs a charger that is still reported" {
  put sys/class/power_supply/AC/online 1
  hook pre suspend
  two_hours
  hook post suspend
  [ "$(column 4-5)" = "$(printf '0\t2.0')" ]
}

@test "peripheral batteries are ignored" {
  put sys/class/power_supply/hid/type Battery
  put sys/class/power_supply/hid/scope Device
  put sys/class/power_supply/hid/status Charging
  put sys/class/power_supply/hid/energy_now 5
  put sys/class/power_supply/hid/energy_full 9
  hook pre suspend
  two_hours
  hook post suspend
  [ "$(column 4)" = 0 ]
  [ "$(column 11-12)" = "$(printf '40000000\t39000000')" ]
}

@test "a sleep under five minutes has no hourly drain" {
  hook pre suspend
  two_hours
  put proc/uptime '1299.00 1.00'
  hook post suspend
  [ "$(column 3)" = 299 ]
  [ "$(column 5-9)" = "$(printf '2.0\t1.00\t\t\t')" ]
}

@test "each phase of suspend-then-hibernate has its own entry" {
  hook pre suspend-then-hibernate
  two_hours
  hook post suspend-then-hibernate
  export SYSTEMD_SLEEP_ACTION=hibernate
  hook pre suspend-then-hibernate
  put proc/uptime '9200.00 1.00'
  hook post suspend-then-hibernate
  [ "$(cut -f 2,10 "$HISTORY")" = "$(printf 's2idle\tsuspend\nhibernate\thibernate')" ]
  [ -z "$(column 9)" ]
}

@test "missing data leaves fields empty and keeps the entry" {
  rm -r "$ROOT/sys/class/power_supply/BAT0" "$ROOT/sys/power/pm_wakeup_irq" "$ROOT/sys/power/suspend_stats"
  hook pre suspend
  put proc/uptime '8200.00 1.00'
  hook post suspend
  [ -z "$output" ]
  [ "$(column 2-)" = "$(printf 's2idle\t7200\t0\t\t\t\t\t\tsuspend\t\t\t')" ]
}

@test "a reading from an earlier sleep is never reused" {
  hook pre suspend
  rm "$ROOT/proc/uptime"
  hook pre suspend
  two_hours
  hook post suspend
  [ ! -e "$HISTORY" ]
  hook post suspend
  [ ! -e "$HISTORY" ]
}

@test "an error never fails the hook or damages the history" {
  mkdir -p "$(dirname "$HISTORY")"
  printf 'old\n' > "$HISTORY"
  printf '#!/usr/bin/bash\nexit 1\n' > "$TEST_DIR/bin/tail"
  chmod 0755 "$TEST_DIR/bin/tail"
  hook pre suspend
  two_hours
  hook post suspend
  [ "$(< "$HISTORY")" = old ]
  rm -r "$ROOT/run"
  : > "$ROOT/run"
  hook pre suspend
  hook post suspend
  hook
  hook unknown suspend
  [ "$(< "$HISTORY")" = old ]
}

@test "a run that hangs is stopped within five seconds" {
  mkdir -p "$(dirname "$HISTORY")"
  printf 'old\n' > "$HISTORY"
  printf '#!/usr/bin/bash\nsleep 30\n' > "$TEST_DIR/bin/tail"
  chmod 0755 "$TEST_DIR/bin/tail"
  hook pre suspend
  two_hours
  SECONDS=0
  hook post suspend
  [ "$SECONDS" -le 5 ]
  [ "$(< "$HISTORY")" = old ]
}
