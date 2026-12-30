#!/usr/bin/env bats
# The hibernation-only swapfile: its delivery by system/memory, and the hibernation-swap program with swap doubles.
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(system/memory)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  install -m 0755 "$CFG_SOURCE_ROOT/tests/capabilities/system/doubles/systemctl" "$CFG_TEST_DIR/bin/systemctl"
  ROOT="$MIRROROS_CONFIGURE_ROOT"
  mkdir -p "$ROOT/proc/sys/vm" "$ROOT/usr/lib/systemd" "$ROOT/swap" "$ROOT/run/user"
  printf 'MemTotal:       15562848 kB\n' > "$ROOT/proc/meminfo"
  printf '100\n' > "$ROOT/proc/sys/vm/swappiness"
  printf '125\n' > "$ROOT/proc/sys/vm/watermark_scale_factor"
  printf '0\n' > "$ROOT/proc/sys/vm/page-cluster"
  printf '0\n' > "$ROOT/proc/sys/vm/watermark_boost_factor"
  printf '#!/usr/bin/bash\ncat "%s"/usr/lib/sysctl.d/*.conf\n' "$ROOT" > "$ROOT/usr/lib/systemd/systemd-sysctl"
  chmod 0755 "$ROOT/usr/lib/systemd/systemd-sysctl"
  FSTAB="$ROOT/etc/fstab"
  UNITS="$ROOT/usr/lib/systemd/system"
  PROGRAM="$ROOT/usr/share/mirroros/hardware/hibernation-swap"
  MARKER="$ROOT/run/mirroros-hibernation-swap"
  SOURCE="$CFG_SOURCE_ROOT/capabilities/system/memory/hibernation"
}
teardown() { cfg_test_teardown; }

# <swapfile path> [options]: the installer's fstab and the swapfile.
swap_fstab() {
  printf '# /dev/vda2\nUUID=x\t/\text4\trw,relatime\t0 1\n\n%s none swap %s 0 0\n' "$1" "${2:-defaults,pri=0}" > "$FSTAB"
  : > "$ROOT$1"
}

swap_configure() { run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/$1"; }

swap_delivered() {
  local service
  cmp "$SOURCE/hibernation-swap" "$PROGRAM" || return 1
  cmp "$SOURCE/mirroros-hibernation-swap.service" "$UNITS/mirroros-hibernation-swap.service" || return 1
  cmp "$SOURCE/60-mirroros-logind.conf" "$UNITS/systemd-logind.service.d/60-mirroros-hibernation-swap.conf" || return 1
  for service in hibernate hybrid-sleep suspend-then-hibernate; do
    cmp "$SOURCE/60-mirroros-hibernation-swap.conf" \
      "$UNITS/systemd-$service.service.d/60-mirroros-hibernation-swap.conf" || return 1
  done
}

swap_absent() {
  [ ! -e "$PROGRAM" ] && [ ! -e "$UNITS/mirroros-hibernation-swap.service" ] &&
    [ -z "$(find "$UNITS" -name '60-mirroros-hibernation-swap.conf')" ]
}

@test "the installer's line gets noauto in both locations, with a copy and an unchanged rerun" {
  local path
  for path in /swapfile /swap/swapfile; do
    swap_fstab "$path"
    chmod 0640 "$FSTAB"
    cp "$FSTAB" "$CFG_TEST_DIR/before"
    swap_configure "first${path//\//-}"
    [ "$status" -eq 0 ]
    swap_delivered
    [ "$(diff "$CFG_TEST_DIR/before" "$FSTAB" | grep '^[<>]')" = "< $path none swap defaults,pri=0 0 0
> $path none swap defaults,noauto,pri=0 0 0" ]
    [ "$(stat -c %a "$FSTAB")" = 640 ]
    cmp "$CFG_TEST_DIR/before" "$FSTAB.mirroros-backup"
    [ ! -e "$FSTAB.mirroros-new" ]
    swap_configure "second${path//\//-}"
    [ "$status" -eq 0 ]
    [[ "$output" == *'system/memory: unchanged'* ]]
    cmp "$CFG_TEST_DIR/before" "$FSTAB.mirroros-backup"
    rm -- "$ROOT$path"
  done
}

@test "configure never turns swap off and does not reload or restart anything" {
  printf '#!/usr/bin/bash\nprintf "swapoff %%s\\n" "$*" >> "$CFG_TEST_CALLS"\n' > "$CFG_TEST_DIR/bin/swapoff"
  chmod 0755 "$CFG_TEST_DIR/bin/swapoff"
  swap_fstab /swapfile
  swap_configure first
  [ "$status" -eq 0 ]
  run grep -Eq '^swapoff|systemctl .*(start|restart|daemon-reload|--now)' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}

@test "an edited swap line is reported and kept" {
  local options
  for options in defaults,pri=5 noauto,pri=0 defaults,pri=0,nofail; do
    swap_fstab /swap/swapfile "$options"
    cp "$FSTAB" "$CFG_TEST_DIR/before"
    swap_configure "edited-$options"
    [ "$status" -eq 0 ]
    grep -q 'was edited and stays unchanged' "$CFG_TEST_DIR/edited-$options/configure.log"
    cmp "$CFG_TEST_DIR/before" "$FSTAB"
    [ ! -e "$FSTAB.mirroros-backup" ]
    swap_delivered
  done
}

@test "two swapfile lines or a linked fstab count as edited" {
  swap_fstab /swapfile
  printf '/swapfile none swap defaults,pri=0 0 0\n' >> "$FSTAB"
  cp "$FSTAB" "$CFG_TEST_DIR/before"
  swap_configure repeated
  [ "$status" -eq 0 ]
  cmp "$CFG_TEST_DIR/before" "$FSTAB"
  swap_fstab /swapfile
  mv "$FSTAB" "$FSTAB.real"
  ln -s fstab.real "$FSTAB"
  swap_configure linked
  [ "$status" -eq 0 ]
  [ -L "$FSTAB" ]
  grep -qxF '/swapfile none swap defaults,pri=0 0 0' "$FSTAB.real"
}

@test "without a MirrorOS swapfile nothing is delivered and fstab does not change" {
  local content
  for content in 'UUID=x / ext4 rw 0 1' '#/swapfile none swap defaults,pri=0 0 0' '/dev/vda3 none swap defaults 0 0' \
    '/swapfile none swap defaults,pri=0 0 0'; do
    printf '%s\n' "$content" > "$FSTAB"
    rm -rf -- "$CFG_TEST_DIR/none"
    swap_configure none
    [ "$status" -eq 0 ]
    [ "$(< "$FSTAB")" = "$content" ]
    swap_absent
  done
}

@test "a removed swapfile withdraws the service and its drop-ins" {
  swap_fstab /swapfile
  swap_configure first
  swap_delivered
  sed -i '/swapfile/d' "$FSTAB"
  rm -- "$ROOT/swapfile"
  swap_configure removed
  [ "$status" -eq 0 ]
  swap_absent
}

@test "a failure before the fstab change keeps the current behavior, and the next run completes it" {
  local blocked
  for blocked in "$PROGRAM" "$UNITS/mirroros-hibernation-swap.service" \
    "$UNITS/systemd-hibernate.service.d/60-mirroros-hibernation-swap.conf" \
    "$UNITS/systemd-hybrid-sleep.service.d/60-mirroros-hibernation-swap.conf" \
    "$UNITS/systemd-suspend-then-hibernate.service.d/60-mirroros-hibernation-swap.conf" \
    "$UNITS/systemd-logind.service.d/60-mirroros-hibernation-swap.conf"; do
    rm -rf -- "$CFG_TEST_DIR/blocked" "$CFG_TEST_DIR/retried" "$UNITS" "$PROGRAM" "$ROOT/var/lib/mirroros"
    swap_fstab /swapfile
    mkdir -p "${blocked%/*}"
    printf '# local file\n' > "$blocked"
    swap_configure blocked
    [ "$status" -eq 4 ]
    grep -qxF '/swapfile none swap defaults,pri=0 0 0' "$FSTAB"
    # Nothing may require a unit that was not delivered.
    if [ -n "$(find "$UNITS" -path '*sleep*' -name '60-mirroros-hibernation-swap.conf' -o \
      -path '*hibernate.service.d*' -name '60-mirroros-hibernation-swap.conf' | grep -vxF "$blocked")" ]; then
      [ -e "$UNITS/mirroros-hibernation-swap.service" ]
    fi
    rm -- "$blocked"
    swap_configure retried
    [ "$status" -eq 0 ]
    swap_delivered
    grep -qxF '/swapfile none swap defaults,noauto,pri=0 0 0' "$FSTAB"
  done
}

@test "a failed copy or rename leaves fstab as it was" {
  local tool
  swap_fstab /swapfile
  for tool in cp mv; do
    printf '#!/usr/bin/bash\n[[ "$*" != *fstab* ]] || exit 1\nexec /usr/bin/%s "$@"\n' "$tool" > "$CFG_TEST_DIR/bin/$tool"
    chmod 0755 "$CFG_TEST_DIR/bin/$tool"
    swap_configure "failed-$tool"
    [ "$status" -ne 0 ]
    grep -qxF '/swapfile none swap defaults,pri=0 0 0' "$FSTAB"
    rm -- "$CFG_TEST_DIR/bin/$tool"
  done
  swap_configure retried
  [ "$status" -eq 0 ]
  grep -qxF '/swapfile none swap defaults,noauto,pri=0 0 0' "$FSTAB"
}

@test "target context changes the mounted system" {
  export MIRROROS_DISCOVERY_ROOT="$CFG_TEST_DIR/live"
  mkdir -p "$MIRROROS_DISCOVERY_ROOT/proc"
  printf 'MemTotal:       15562848 kB\n' > "$MIRROROS_DISCOVERY_ROOT/proc/meminfo"
  swap_fstab /swap/swapfile
  cfg_test_target_context
  run "$CFG_TEST_ENTRY" --target-root "$ROOT" --user alice --output "$CFG_TEST_DIR/target"
  [ "$status" -eq 0 ]
  swap_delivered
  grep -qxF '/swap/swapfile none swap defaults,noauto,pri=0 0 0' "$FSTAB"
}

@test "the hibernation services depend on the unit, which cleans up and never needs a manual reset" {
  local unit="$SOURCE/mirroros-hibernation-swap.service"
  grep -qxF 'Requires=mirroros-hibernation-swap.service' "$SOURCE/60-mirroros-hibernation-swap.conf"
  grep -qxF 'After=mirroros-hibernation-swap.service' "$SOURCE/60-mirroros-hibernation-swap.conf"
  grep -qxF 'Environment=SYSTEMD_BYPASS_HIBERNATION_MEMORY_CHECK=1' "$SOURCE/60-mirroros-logind.conf"
  grep -qxF 'StopWhenUnneeded=yes' "$unit"
  grep -qxF 'StartLimitIntervalSec=0' "$unit"
  grep -qxF 'ExecStopPost=/usr/share/mirroros/hardware/hibernation-swap stop' "$unit"
  run grep -q '^Restart=' "$unit"
  [ "$status" -eq 1 ]
}

# swapon and swapoff doubles edit the disposable /proc/swaps. SWAP_TEST_FAIL names the one that fails.
swap_program_setup() {
  local tool
  export MIRROROS_HIBERNATION_SWAP_ROOT="$ROOT"
  swap_fstab /swap/swapfile defaults,noauto,pri=0
  printf 'Filename Type Size Used Priority\n/dev/zram0 partition 100 0 100\n' > "$ROOT/proc/swaps"
  for tool in swapon swapoff; do
    cat > "$CFG_TEST_DIR/bin/$tool" <<'TOOL'
#!/usr/bin/bash
tool="${0##*/}"
printf '%s %s\n' "$tool" "$*" >> "$CFG_TEST_CALLS"
[[ "${SWAP_TEST_FAIL:-}" != "$tool" ]] || exit 1
swaps="$MIRROROS_HIBERNATION_SWAP_ROOT/proc/swaps"
if [[ "$tool" == swapon ]]; then
  printf '%s file 100 0 0\n' "${@: -1}" >> "$swaps"
else
  grep -v "^${*: -1} " "$swaps" > "$swaps.new"
  mv "$swaps.new" "$swaps"
fi
TOOL
    chmod 0755 "$CFG_TEST_DIR/bin/$tool"
  done
  printf '#!/usr/bin/bash\nprintf "1000\\n"\n' > "$CFG_TEST_DIR/bin/id"
  chmod 0755 "$CFG_TEST_DIR/bin/id"
  # The program runs without root here, so the user switch is replaced by the command that it wraps.
  printf '#!/usr/bin/bash\nshift 5\nexec "$@"\n' > "$CFG_TEST_DIR/bin/setpriv"
  chmod 0755 "$CFG_TEST_DIR/bin/setpriv"
  mkdir -p "$ROOT/usr/share/mirroros/shell/notifications" "$ROOT/run/user/1000"
  : > "$ROOT/run/user/1000/bus"
  printf '#!/usr/bin/bash\nprintf "%%s\\n" "$*" >> "%s"\n' "$CFG_TEST_DIR/notices" \
    > "$ROOT/usr/share/mirroros/shell/notifications/mirroros-notification-send"
  chmod 0755 "$ROOT/usr/share/mirroros/shell/notifications/mirroros-notification-send"
}
swap_program() { run bash "$SOURCE/hibernation-swap" "$1"; }
swap_on() { grep -q '^/swap/swapfile ' "$ROOT/proc/swaps"; }

@test "a cycle turns the swapfile on and off" {
  swap_program_setup
  swap_program start
  [ "$status" -eq 0 ]
  swap_on
  grep -qxF 'swapon -p 0 -- /swap/swapfile' "$CFG_TEST_CALLS"
  swap_program stop
  [ "$status" -eq 0 ]
  run swap_on
  [ "$status" -ne 0 ]
  [ ! -e "$MARKER" ]
  [ ! -e "$CFG_TEST_DIR/notices" ]
}

@test "swap that was already on is never turned off" {
  swap_program_setup
  printf '/swap/swapfile file 100 0 0\n' >> "$ROOT/proc/swaps"
  swap_program start
  [ "$status" -eq 0 ]
  swap_program stop
  [ "$status" -eq 0 ]
  swap_on
  run grep -q '^swapo' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}

@test "a failed activation fails the unit, leaves no marker and permits another try" {
  swap_program_setup
  SWAP_TEST_FAIL=swapon swap_program start
  [ "$status" -eq 1 ]
  [ ! -e "$MARKER" ]
  swap_program stop
  [ "$status" -eq 0 ]
  swap_program start
  [ "$status" -eq 0 ]
  swap_on
}

@test "a failed cleanup keeps the swap, announces it and the next cycle retries" {
  swap_program_setup
  swap_program start
  SWAP_TEST_FAIL=swapoff swap_program stop
  [ "$status" -eq 1 ]
  swap_on
  [ -e "$MARKER" ]
  grep -q '^-u critical -- Hibernation swap is still on /swap/swapfile could not be turned off' "$CFG_TEST_DIR/notices"
  [ "$(grep -c '^swapoff' "$CFG_TEST_CALLS")" -eq 1 ]
  swap_program start
  [ "$status" -eq 0 ]
  swap_program stop
  [ "$status" -eq 0 ]
  run swap_on
  [ "$status" -ne 0 ]
  [ ! -e "$MARKER" ]
}

@test "an interrupted activation is cleaned up, and a failed notice does not hide the result" {
  swap_program_setup
  printf '/swap/swapfile\n' > "$MARKER"
  swap_program stop
  [ "$status" -eq 0 ]
  [ ! -e "$MARKER" ]
  printf '/swap/swapfile\n' > "$MARKER"
  printf '/swap/swapfile file 100 0 0\n' >> "$ROOT/proc/swaps"
  rm -- "$ROOT/usr/share/mirroros/shell/notifications/mirroros-notification-send"
  SWAP_TEST_FAIL=swapoff swap_program stop
  [ "$status" -eq 1 ]
  [[ "$output" == *'could not be turned off'* ]]
  swap_program stop
  [ "$status" -eq 0 ]
  run swap_on
  [ "$status" -ne 0 ]
}

@test "without a swapfile line the program does nothing" {
  swap_program_setup
  printf 'UUID=x / ext4 rw 0 1\n' > "$FSTAB"
  swap_program start
  [ "$status" -eq 0 ]
  [ ! -e "$MARKER" ]
  run grep -q '^swapo' "$CFG_TEST_CALLS"
  [ "$status" -eq 1 ]
}
