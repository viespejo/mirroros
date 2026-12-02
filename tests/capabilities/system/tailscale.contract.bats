#!/usr/bin/env bats
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(system/tailscale)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  root=$MIRROROS_CONFIGURE_ROOT
  mkdir -p "$root/etc/default"
  printf 'PORT="41641"\nFLAGS=""\n' > "$root/etc/default/tailscaled"
  local command
  for command in systemctl tailscale tailscaled; do
    cat > "$CFG_TEST_DIR/bin/$command" <<'DOUBLE'
#!/usr/bin/bash
printf '%s %s\n' "${0##*/}" "$*" >> "$CFG_TEST_CALLS"
exit 99
DOUBLE
    chmod 0755 "$CFG_TEST_DIR/bin/$command"
  done
}

teardown() { cfg_test_teardown; }

assert_delivery() {
  local path
  [ -f "$CFG_TEST_INSTALLED/tailscale" ]
  for path in /etc/systemd/system/tailscaled.service.d/10-mirroros-no-logs.conf \
    /etc/polkit-1/rules.d/50-mirroros-tailscale.rules \
    /etc/systemd/system/mirroros-tailscale-operator@.service \
    /usr/share/mirroros/hardware/tailscale-exit-node; do
    cmp "$CFG_SOURCE_ROOT/capabilities/system/tailscale/${path##*/}" "$root$path"
  done
  [ "$(stat -c %a "$root/usr/share/mirroros/hardware/tailscale-exit-node")" = 755 ]
  cmp "$root/etc/default/tailscaled" <(printf 'PORT="41641"\nFLAGS=""\n')
  grep -qx 'Environment=TS_NO_LOGS_NO_SUPPORT=true' "$root/etc/systemd/system/tailscaled.service.d/10-mirroros-no-logs.conf"
  ! grep -Eq '^(systemctl|tailscale|tailscaled) ' "$CFG_TEST_CALLS"
}

@test "running configure delivers Tailscale without managing it and preserves user enablement" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/tailscale: changed'* ]]
  local wants="$root/etc/systemd/system/multi-user.target.wants"
  [ ! -e "$wants/tailscaled.service" ]
  assert_delivery

  mkdir -p "$wants"
  ln -s /usr/lib/systemd/system/tailscaled.service "$wants/tailscaled.service"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/second"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/tailscale: unchanged'* ]]
  [ "$(readlink "$wants/tailscaled.service")" = /usr/lib/systemd/system/tailscaled.service ]
  assert_delivery
  cfg_test_no_install
}

@test "target configure delivers Tailscale offline and reruns unchanged" {
  cfg_test_target_context
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/tailscale: changed'* ]]
  assert_delivery

  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice --output "$CFG_TEST_DIR/second"
  [ "$status" -eq 0 ]
  [[ "$output" == *'system/tailscale: unchanged'* ]]
  [ ! -e "$root/etc/systemd/system/multi-user.target.wants/tailscaled.service" ]
  assert_delivery
  cfg_test_no_install
}
