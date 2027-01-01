#!/usr/bin/env bats
load support
load system/hardware-support

setup() {
  hardware_setup
  printf 'CFG_STEPS=(system/power)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  TARGETS="$CFG_TEST_DIR/code/targets"
  CONF="$HW_TEST_ROOT/etc/tmpfiles.d/60-mirroros-pm-async.conf"
  RECORD="$HW_TEST_ROOT/var/lib/mirroros/configure/delivered/etc/tmpfiles.d/60-mirroros-pm-async.conf.sha256"
  KERNEL="$HW_TEST_ROOT/sys/power/pm_async"
  SLEEP="$HW_TEST_ROOT/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernate-mode.conf"
  BLOCK="$HW_TEST_ROOT/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernation.conf"
  CHARGE="$HW_TEST_ROOT/usr/lib/modprobe.d/60-mirroros-charge-control.conf"
  SLEEP_RECORD="$HW_TEST_ROOT/var/lib/mirroros/configure/delivered/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernate-mode.conf.sha256"
  mkdir -p "$HW_TEST_ROOT/sys/power" "$HW_TEST_ROOT/sys/class/dmi/id"
  printf '1\n' > "$KERNEL"
  targets_define example Acme 'Laptop 1 (Test)'
  targets_settings example '{' '  "pm_async": 0' '}'
  targets_machine Acme 'Laptop 1 (Test)'
}
teardown() { cfg_test_teardown; }

# <id> <sys_vendor> <product_name>
targets_define() {
  mkdir -p "$TARGETS/$1"
  printf '{\n  "format_version": 1,\n  "target_id": "%s",\n  "identity": {\n    "status": "defined",\n    "virtualization": "none",\n    "dmi": {\n      "sys_vendor": "%s",\n      "product_name": "%s"\n    }\n  }\n}\n' \
    "$1" "$2" "$3" > "$TARGETS/$1/target.json"
}

# <id> <line>...
targets_settings() { printf '%s\n' "${@:2}" > "$TARGETS/$1/configure.json"; }

# <sys_vendor> <product_name>
targets_machine() {
  printf '%s\n' "$1" > "$HW_TEST_ROOT/sys/class/dmi/id/sys_vendor"
  printf '%s\n' "$2" > "$HW_TEST_ROOT/sys/class/dmi/id/product_name"
}

# <evidence name>: a run that must succeed.
targets_run() {
  run hardware_run --output "$CFG_TEST_DIR/$1"
  [ "$status" -eq 0 ]
}

# <evidence name> <expected message>: rejected in validation, before any step or delivery.
targets_assert_rejected() {
  run hardware_run --output "$CFG_TEST_DIR/$1"
  [ "$status" -eq 2 ] || return 1
  [[ "$output" == *"$2"* ]] || return 1
  [[ "$output" != *'== 1/'* ]] || return 1
  [ ! -e "$CONF" ] || return 1
  [ "$(< "$KERNEL")" = 1 ] || return 1
  cfg_test_no_install
}

targets_assert_absent() {
  [ ! -e "$CONF" ] && [ ! -e "$RECORD" ]
}

# The exact drop-in that the installer delivered before configure owned it, without a delivery record.
targets_installer_sleep() {
  mkdir -p "${SLEEP%/*}"
  printf '%s\n' '# See docs/adr/0023-recognized-unqualified-targets-and-target-hibernate-mode.md.' \
    '# Administrators override this under /etc/systemd/sleep.conf.d/.' '[Sleep]' 'HibernateMode=shutdown' > "$SLEEP"
}

@test "an exact match delivers and applies the setting, and an unchanged rerun does nothing" {
  targets_run first
  cmp "$CFG_SOURCE_ROOT/capabilities/system/power/60-mirroros-pm-async.conf" "$CONF"
  [ "$(stat -c %a "$CONF")" = 644 ]
  [ -f "$RECORD" ]
  [ "$(< "$KERNEL")" = 0 ]
  : > "$CFG_TEST_CALLS"
  targets_run second
  [[ "$output" == *'system/power: unchanged'* ]]
  run grep -q '^systemd-tmpfiles ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}

@test "a delivered setting is applied again when the kernel value has changed" {
  targets_run first
  printf '1\n' > "$KERNEL"
  targets_run second
  [[ "$output" == *'system/power: changed'* ]]
  [ "$(< "$KERNEL")" = 0 ]
}

@test "a setting that does not take effect fails the step" {
  printf '#!/usr/bin/bash\nexit 0\n' > "$CFG_TEST_DIR/bin/systemd-tmpfiles"
  run hardware_run --output "$CFG_TEST_DIR/ineffective"
  [ "$status" -eq 4 ]
  [[ "$output" == *'step system/power:'* ]]
}

@test "a machine that differs in any DMI value or reports none receives no setting" {
  targets_machine Acme 'Laptop 1'
  targets_run product
  targets_assert_absent
  targets_machine Other 'Laptop 1 (Test)'
  targets_run vendor
  targets_assert_absent
  rm "$HW_TEST_ROOT/sys/class/dmi/id/"*
  targets_run unreported
  targets_assert_absent
  [ "$(< "$KERNEL")" = 1 ]
  run grep -q '^systemd-tmpfiles ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}

@test "unknown repeated and invalid settings fail before any change" {
  targets_settings example '{' '  "pm_sync": 0' '}'
  targets_assert_rejected unknown 'targets/example/configure.json has an unknown key: pm_sync'
  targets_settings example '{' '  "pm_async": 0,' '  "pm_async": 0' '}'
  targets_assert_rejected repeated 'repeats the key pm_async'
  local value
  for value in 1 '"0"' 00 false null; do
    targets_settings example '{' "  \"pm_async\": $value" '}'
    targets_assert_rejected "invalid-${value//\"/q}" 'has an invalid value for pm_async'
  done
}

@test "hibernate_mode accepts only shutdown" {
  local value
  for value in '"platform"' shutdown '""' 0; do
    targets_settings example '{' "  \"hibernate_mode\": $value" '}'
    targets_assert_rejected "mode-${value//\"/q}" 'has an invalid value for hibernate_mode'
  done
}

@test "hibernation accepts only disabled" {
  local value
  for value in '"enabled"' disabled '""' false; do
    targets_settings example '{' "  \"hibernation\": $value" '}'
    targets_assert_rejected "hibernation-${value//\"/q}" 'has an invalid value for hibernation'
  done
}

@test "charge_control accepts only standard" {
  local value
  for value in '"framework"' standard '""' 1; do
    targets_settings example '{' "  \"charge_control\": $value" '}'
    targets_assert_rejected "charge-${value//\"/q}" 'has an invalid value for charge_control'
    [ ! -e "$CHARGE" ]
  done
}

@test "any other layout fails before any change" {
  targets_settings example '{ "pm_async": 0 }'
  targets_assert_rejected single-line 'must be one flat JSON object with one key per line'
  targets_settings example '{' '  "pm_async": 0,' '}'
  targets_assert_rejected trailing-comma 'missing or extra comma'
  targets_settings example '{' '  "pm_async" 0' '}'
  targets_assert_rejected malformed 'line 2 is malformed'
  targets_settings example '{' '  "pm_async": 0' '}' 'extra'
  targets_assert_rejected trailing-text 'must be one flat JSON object'
  : > "$TARGETS/example/configure.json"
  targets_assert_rejected empty 'must be one flat JSON object'
  rm "$TARGETS/example/configure.json"
  ln -s missing "$TARGETS/example/configure.json"
  targets_assert_rejected link 'must be a readable regular file'
}

@test "an invalid declaration of another target also fails on an unmatched machine" {
  targets_machine Other Machine
  targets_settings example '{' '  "pm_async": 1' '}'
  targets_assert_rejected other 'has an invalid value for pm_async'
}

@test "settings require a defined and unambiguous identity" {
  targets_define copy Acme 'Laptop 1 (Test)'
  targets_settings copy '{' '  "pm_async": 0' '}'
  targets_assert_rejected ambiguous 'both match this machine'
  rm -r "$TARGETS/copy"
  sed -i 's/"defined"/"pending_capture"/' "$TARGETS/example/target.json"
  targets_assert_rejected pending 'must declare a defined identity'
  rm "$TARGETS/example/target.json"
  targets_assert_rejected missing 'targets/example/target.json must be a readable regular file'
}

@test "missing targets are reported and leave a delivered file untouched" {
  targets_run first
  mv "$TARGETS" "$CFG_TEST_DIR/targets-aside"
  printf '1\n' > "$KERNEL"
  : > "$CFG_TEST_CALLS"
  targets_run missing
  [[ "$output" == *'targets/ is missing'* ]]
  [[ "$output" == *'system/power: unchanged'* ]]
  grep -q 'targets/ is missing' "$CFG_TEST_DIR/missing/configure.log"
  [ -f "$CONF" ]
  [ -f "$RECORD" ]
  [ "$(< "$KERNEL")" = 1 ]
}

@test "a withdrawn setting removes its unmodified file and record without touching the kernel value" {
  targets_run first
  rm "$TARGETS/example/configure.json"
  targets_run withdrawn
  [[ "$output" == *'system/power: changed'* ]]
  targets_assert_absent
  [ "$(< "$KERNEL")" = 0 ]
  targets_run rerun
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "a file delivered for another machine is withdrawn" {
  targets_run first
  targets_machine Other Machine
  targets_run moved
  targets_assert_absent
}

@test "withdrawal keeps a locally edited or unknown file and stops" {
  targets_run first
  rm "$TARGETS/example/configure.json"
  printf '# local\n' >> "$CONF"
  run hardware_run --output "$CFG_TEST_DIR/edited"
  [ "$status" -eq 4 ]
  grep -q 'Conflict: /etc/tmpfiles.d/60-mirroros-pm-async.conf is no longer declared' "$CFG_TEST_DIR/edited/configure.log"
  grep -qxF '# local' "$CONF"
  [ -f "$RECORD" ]
  rm "$RECORD"
  run hardware_run --output "$CFG_TEST_DIR/unknown"
  [ "$status" -eq 4 ]
  grep -qxF '# local' "$CONF"
}

@test "withdrawal of an absent file removes only its stale record" {
  targets_run first
  rm "$TARGETS/example/configure.json" "$CONF"
  targets_run stale
  targets_assert_absent
}

@test "target context matches the live machine and delivers without applying" {
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi"
  mv "$HW_TEST_ROOT/sys/class/dmi/id" "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi/id"
  cfg_test_target_context
  targets_run first
  [ -f "$CONF" ]
  [ -f "$RECORD" ]
  [ "$(< "$KERNEL")" = 1 ]
  run grep -q 'systemd-tmpfiles' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  targets_run second
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "a declared hibernate mode is delivered and an unchanged rerun does nothing" {
  targets_settings example '{' '  "hibernate_mode": "shutdown"' '}'
  targets_run first
  cmp "$CFG_SOURCE_ROOT/capabilities/system/power/60-mirroros-hibernate-mode.conf" "$SLEEP"
  [ "$(stat -c %a "$SLEEP")" = 644 ]
  [ -f "$SLEEP_RECORD" ]
  targets_assert_absent
  targets_run second
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "the installer drop-in without a record is adopted on the matched machine" {
  targets_settings example '{' '  "hibernate_mode": "shutdown"' '}'
  targets_installer_sleep
  targets_run adopted
  [[ "$output" == *'system/power: changed'* ]]
  cmp "$CFG_SOURCE_ROOT/capabilities/system/power/60-mirroros-hibernate-mode.conf" "$SLEEP"
  [ "$(< "$SLEEP_RECORD")" = "$(sha256sum < "$SLEEP" | cut -d ' ' -f 1)" ]
  targets_run rerun
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "the installer drop-in without a record is withdrawn when no setting applies" {
  targets_installer_sleep
  targets_run withdrawn
  [ ! -e "$SLEEP" ]
  [ ! -e "$SLEEP_RECORD" ]
  targets_run rerun
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "with a record the installer content is a local edit for adoption and withdrawal" {
  targets_settings example '{' '  "hibernate_mode": "shutdown"' '}'
  targets_run first
  targets_installer_sleep
  cp "$SLEEP" "$CFG_TEST_DIR/installer"
  run hardware_run --output "$CFG_TEST_DIR/declared"
  [ "$status" -eq 4 ]
  cmp "$CFG_TEST_DIR/installer" "$SLEEP"
  rm "$TARGETS/example/configure.json"
  run hardware_run --output "$CFG_TEST_DIR/undeclared"
  [ "$status" -eq 4 ]
  cmp "$CFG_TEST_DIR/installer" "$SLEEP"
  [ -f "$SLEEP_RECORD" ]
}

@test "an edited installer drop-in is kept and stops the step" {
  targets_installer_sleep
  printf '# local\n' >> "$SLEEP"
  run hardware_run --output "$CFG_TEST_DIR/undeclared"
  [ "$status" -eq 4 ]
  targets_settings example '{' '  "hibernate_mode": "shutdown"' '}'
  run hardware_run --output "$CFG_TEST_DIR/declared"
  [ "$status" -eq 4 ]
  grep -qxF '# local' "$SLEEP"
  [ ! -e "$SLEEP_RECORD" ]
}

@test "target context delivers the hibernate mode of the live machine" {
  targets_settings example '{' '  "hibernate_mode": "shutdown"' '}'
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi"
  mv "$HW_TEST_ROOT/sys/class/dmi/id" "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi/id"
  cfg_test_target_context
  targets_run first
  [ -f "$SLEEP" ]
  [ -f "$SLEEP_RECORD" ]
}

@test "the hibernation block replaces an earlier pm_async delivery and an unchanged rerun does nothing" {
  targets_run first
  targets_settings example '{' '  "hibernation": "disabled"' '}'
  targets_run replaced
  cmp "$CFG_SOURCE_ROOT/capabilities/system/power/60-mirroros-hibernation.conf" "$BLOCK"
  [ "$(stat -c %a "$BLOCK")" = 644 ]
  targets_assert_absent
  targets_run rerun
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "the hibernation block is withdrawn when undeclared or on another machine" {
  targets_settings example '{' '  "hibernation": "disabled"' '}'
  targets_run first
  targets_machine Other Machine
  targets_run moved
  [ ! -e "$BLOCK" ]
  targets_machine Acme 'Laptop 1 (Test)'
  targets_run back
  [ -f "$BLOCK" ]
  rm "$TARGETS/example/configure.json"
  targets_run withdrawn
  [ ! -e "$BLOCK" ]
}

@test "the charge control option is delivered without activation and an unchanged rerun does nothing" {
  targets_settings example '{' '  "hibernation": "disabled",' '  "charge_control": "standard"' '}'
  targets_run first
  cmp "$CFG_SOURCE_ROOT/capabilities/system/power/60-mirroros-charge-control.conf" "$CHARGE"
  [ "$(stat -c %a "$CHARGE")" = 644 ]
  [ -f "$BLOCK" ]
  run grep -Ei '^systemctl .*upower|^(modprobe|rmmod|mkinitcpio) ' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
  targets_run rerun
  [[ "$output" == *'system/power: unchanged'* ]]
}

@test "the charge control option is withdrawn when undeclared or on another machine" {
  targets_settings example '{' '  "charge_control": "standard"' '}'
  targets_run first
  targets_machine Other Machine
  targets_run moved
  [ ! -e "$CHARGE" ]
  targets_machine Acme 'Laptop 1 (Test)'
  targets_run back
  [ -f "$CHARGE" ]
  rm "$TARGETS/example/configure.json"
  targets_run withdrawn
  [ ! -e "$CHARGE" ]
}

@test "the charge control option is delivered in target context" {
  targets_settings example '{' '  "charge_control": "standard"' '}'
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi"
  mv "$HW_TEST_ROOT/sys/class/dmi/id" "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi/id"
  cfg_test_target_context
  targets_run first
  [ -f "$CHARGE" ]
}

@test "the hibernation block is delivered in target context" {
  targets_settings example '{' '  "hibernation": "disabled"' '}'
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi"
  mv "$HW_TEST_ROOT/sys/class/dmi/id" "$MIRROROS_DISCOVERY_ROOT/sys/class/dmi/id"
  cfg_test_target_context
  targets_run first
  [ -f "$BLOCK" ]
}
