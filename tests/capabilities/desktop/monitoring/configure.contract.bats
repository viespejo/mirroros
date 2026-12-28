#!/usr/bin/env bats
# desktop/monitoring through configure with disposable roots and package doubles.
bats_require_minimum_version 1.5.0
load ../../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(desktop/monitoring)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  export CFG_TEST_BTOP_CAPS='/usr/bin/btop cap_dac_read_search,cap_perfmon=ep'
  cat > "$CFG_TEST_DIR/bin/getcap" <<'EOF'
#!/usr/bin/bash
printf 'getcap %s\n' "$*" >> "$CFG_TEST_CALLS"
[[ -z "$CFG_TEST_BTOP_CAPS" ]] || printf '%s\n' "$CFG_TEST_BTOP_CAPS"
EOF
  cat > "$CFG_TEST_DIR/bin/setcap" <<'EOF'
#!/usr/bin/bash
printf 'setcap %s\n' "$*" >> "$CFG_TEST_CALLS"
EOF
  # The developer's own session must not redirect the disposable home.
  cat > "$CFG_TEST_DIR/bin/systemctl" <<'EOF'
#!/usr/bin/bash
[[ "$*" == '--user show-environment' ]] || exit 97
[[ -z "${CFG_TEST_USER_ENVIRONMENT:-}" ]] || printf '%s\n' "$CFG_TEST_USER_ENVIRONMENT"
EOF
  chmod +x "$CFG_TEST_DIR/bin/"{getcap,setcap,systemctl}
  btop="$CFG_TEST_HOME/.config/btop"
}
teardown() { cfg_test_teardown; }

@test "running configure installs btop, creates the user files once and reruns unchanged" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { cat "$CFG_TEST_DIR/first/configure.log" >&3; return 1; }
  [[ "$output" == *'desktop/monitoring: changed'* ]]
  [ -f "$CFG_TEST_INSTALLED/btop" ]
  [ "$(< "$btop/btop.conf")" = 'color_theme = "mirroros"' ]
  [ "$(readlink "$btop/themes/mirroros.theme")" = "$CFG_TEST_HOME/.local/state/mirroros/current/theme/btop.theme" ]
  entry="$MIRROROS_CONFIGURE_ROOT/usr/share/applications/mirroros-activity-monitor.desktop"
  cmp "$CFG_SOURCE_ROOT/capabilities/desktop/monitoring/mirroros-activity-monitor.desktop" "$entry"
  grep -qxF 'Name=Activity Monitor' "$entry"
  grep -qxF 'Icon=btop' "$entry"
  grep -qxF 'Exec=/usr/share/mirroros/compositor/monitor-open' "$entry"
  grep -qxF 'getcap /usr/bin/btop' "$CFG_TEST_CALLS"
  run ! grep -q '^setcap' "$CFG_TEST_CALLS"
  run ! grep -q 'rocm-smi-lib' "$CFG_TEST_CALLS"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/rerun"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/monitoring: unchanged'* ]]
  cfg_test_no_install
}

@test "installer configure prepares the target user and checks the target's btop" {
  cfg_test_target_context
  local root="$CFG_TEST_TARGET_ROOT" prepared="$CFG_TEST_HOME/.config/btop"
  # The installer's own session must not select the target's directories.
  export CFG_TEST_USER_ENVIRONMENT="XDG_CONFIG_HOME=$CFG_TEST_DIR/elsewhere"
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice
  [ "$status" -eq 0 ] || { cat "$root"/var/log/mirroros/configure/*/configure.log >&3; return 1; }
  grep -qxF "arch-chroot $root getcap /usr/bin/btop" "$CFG_TEST_CALLS"
  [ "$(< "$prepared/btop.conf")" = 'color_theme = "mirroros"' ]
  [ -L "$prepared/themes/mirroros.theme" ]
  [ ! -e "$CFG_TEST_DIR/elsewhere" ]
  run "$CFG_TEST_ENTRY" --target-root "$root" --user alice
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/monitoring: unchanged'* ]]
}

@test "an existing btop.conf stays byte-identical and still gains the theme link" {
  mkdir -p "$btop"
  printf '#? Config file for btop v. 1.4.8\ncolor_theme = "nord"\nupdate_ms = 500' > "$btop/btop.conf"
  cp "$btop/btop.conf" "$CFG_TEST_DIR/personal"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  cmp "$btop/btop.conf" "$CFG_TEST_DIR/personal"
  [ -L "$btop/themes/mirroros.theme" ]
}

@test "foreign content at the theme link path is preserved and reported" {
  mkdir -p "$btop/themes"
  printf 'personal\n' > "$btop/themes/mirroros.theme"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/file"
  [ "$status" -eq 0 ]
  [ "$(< "$btop/themes/mirroros.theme")" = personal ]
  grep -qF "user-owned: $btop/themes/mirroros.theme; left untouched" "$CFG_TEST_DIR/file/configure.log"
  [ -f "$btop/btop.conf" ]
  ln -sfn /elsewhere/btop.theme "$btop/themes/mirroros.theme"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/link"
  [ "$status" -eq 0 ]
  [[ "$output" == *'desktop/monitoring: unchanged'* ]]
  [ "$(readlink "$btop/themes/mirroros.theme")" = /elsewhere/btop.theme ]
  grep -qF "user-owned: $btop/themes/mirroros.theme; left untouched" "$CFG_TEST_DIR/link/configure.log"
}

@test "a linked btop directory is the user's and nothing is written through it" {
  mkdir -p "$CFG_TEST_HOME/.config" "$CFG_TEST_HOME/dotfiles/btop"
  ln -s "$CFG_TEST_HOME/dotfiles/btop" "$btop"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/linked"
  [ "$status" -eq 0 ]
  [ -z "$(ls -A "$CFG_TEST_HOME/dotfiles/btop")" ]
  grep -qF "user-owned: $btop; left untouched" "$CFG_TEST_DIR/linked/configure.log"
}

@test "the user manager's XDG homes are honoured in a running session" {
  export CFG_TEST_USER_ENVIRONMENT="XDG_CONFIG_HOME=$CFG_TEST_HOME/conf
XDG_STATE_HOME=$CFG_TEST_HOME/state"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  [ -f "$CFG_TEST_HOME/conf/btop/btop.conf" ]
  [ "$(readlink "$CFG_TEST_HOME/conf/btop/themes/mirroros.theme")" = "$CFG_TEST_HOME/state/mirroros/current/theme/btop.theme" ]
  [ ! -e "$btop" ]
}

@test "any other capability set fails with an actionable message and never calls setcap" {
  local caps
  for caps in '' '/usr/bin/btop cap_perfmon=ep' '/usr/bin/btop cap_dac_read_search,cap_perfmon,cap_sys_admin=ep' \
    '/usr/bin/btop cap_dac_read_search,cap_perfmon=eip'; do
    export CFG_TEST_BTOP_CAPS="$caps"
    rm -rf "$CFG_TEST_DIR/changed"
    run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/changed"
    [ "$status" -eq 4 ]
    grep -qF 'Unexpected btop file capabilities.' "$CFG_TEST_DIR/changed/configure.log"
    grep -qF 'Next action: check the file with "pacman -Qkk btop"' "$CFG_TEST_DIR/changed/configure.log"
  done
  [ ! -e "$btop" ]
  run ! grep -q '^setcap' "$CFG_TEST_CALLS"
}
