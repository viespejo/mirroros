#!/usr/bin/env bats
# visual/typography through the configure entry point, in both contexts, with test doubles.
bats_require_minimum_version 1.5.0
load ../../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(visual/typography)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
  TYPOGRAPHY_SOURCE="$CFG_SOURCE_ROOT/capabilities/visual/typography"
  POLICY=/etc/fonts/conf.d/55-mirroros-typography.conf
}
teardown() { cfg_test_teardown; }

policy_delivered() {
  local root="$1"
  cmp "$TYPOGRAPHY_SOURCE/55-mirroros-typography.conf" "$root$POLICY"
  [ "$(stat -c %a "$root$POLICY")" = 644 ]
  [ "$(stat -c %u:%g "$root$POLICY")" = "$(stat -c %u:%g "$root")" ]
  [ "$(< "$root/var/lib/mirroros/configure/delivered$POLICY.sha256")" = \
    "$(sha256sum < "$TYPOGRAPHY_SOURCE/55-mirroros-typography.conf" | cut -d' ' -f1)" ]
}

@test "running configure installs the policy and its packages once and a rerun changes nothing" {
  mkdir -p "$CFG_TEST_HOME/.config/fontconfig"
  printf '<fontconfig/>\n' > "$CFG_TEST_HOME/.config/fontconfig/fonts.conf"
  cp "$CFG_TEST_HOME/.config/fontconfig/fonts.conf" "$CFG_TEST_DIR/personal"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  [[ "$output" == *'visual/typography: changed'* ]]
  for package in fontconfig ttf-jetbrains-mono-nerd ttf-liberation noto-fonts-emoji; do
    [ -e "$CFG_TEST_INSTALLED/$package" ]
  done
  policy_delivered "$MIRROROS_CONFIGURE_ROOT"
  cmp "$CFG_TEST_DIR/personal" "$CFG_TEST_HOME/.config/fontconfig/fonts.conf"
  [ "$(find "$CFG_TEST_HOME/.config/fontconfig" -mindepth 1 | wc -l)" -eq 1 ]
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  [[ "$output" == *'visual/typography: unchanged'* ]]
  cfg_test_no_install
  policy_delivered "$MIRROROS_CONFIGURE_ROOT"
}

@test "target configure installs the policy below the target root only and reruns unchanged" {
  cfg_test_target_context
  # The running root of a target run is the real host, which may already carry the policy: it must stay untouched.
  local host_before
  host_before="$(stat -c '%i %s %Y' "$POLICY" 2>/dev/null || echo absent)"
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  [[ "$output" == *'visual/typography: changed'* ]]
  policy_delivered "$CFG_TEST_TARGET_ROOT"
  [ "$(stat -c '%i %s %Y' "$POLICY" 2>/dev/null || echo absent)" = "$host_before" ]
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ]
  [[ "$output" == *'visual/typography: unchanged'* ]]
  cfg_test_no_install
}

@test "an unmanaged, edited or linked policy file is reported by path and never overwritten" {
  mkdir -p "$MIRROROS_CONFIGURE_ROOT/etc/fonts/conf.d"
  printf '<fontconfig/>\n' > "$MIRROROS_CONFIGURE_ROOT$POLICY"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/unknown"
  [ "$status" -eq 4 ]
  grep -qF "Conflict: $POLICY differs from its last MirrorOS delivery" "$CFG_TEST_DIR/unknown/configure.log"
  [ "$(< "$MIRROROS_CONFIGURE_ROOT$POLICY")" = '<fontconfig/>' ]
  rm "$MIRROROS_CONFIGURE_ROOT$POLICY"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  printf '<!-- local -->\n' >> "$MIRROROS_CONFIGURE_ROOT$POLICY"
  cp "$MIRROROS_CONFIGURE_ROOT$POLICY" "$CFG_TEST_DIR/edited"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/edited-run"
  [ "$status" -eq 4 ]
  grep -qF "Conflict: $POLICY differs from its last MirrorOS delivery" "$CFG_TEST_DIR/edited-run/configure.log"
  cmp "$CFG_TEST_DIR/edited" "$MIRROROS_CONFIGURE_ROOT$POLICY"
  rm "$MIRROROS_CONFIGURE_ROOT$POLICY"
  printf '<fontconfig/>\n' > "$CFG_TEST_DIR/elsewhere.conf"
  ln -s "$CFG_TEST_DIR/elsewhere.conf" "$MIRROROS_CONFIGURE_ROOT$POLICY"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/linked"
  [ "$status" -eq 4 ]
  grep -qF "Conflict: $POLICY is not a regular file delivered by MirrorOS" "$CFG_TEST_DIR/linked/configure.log"
  [ -L "$MIRROROS_CONFIGURE_ROOT$POLICY" ]
  [ "$(< "$CFG_TEST_DIR/elsewhere.conf")" = '<fontconfig/>' ]
}

@test "the policy prefers generic families only and keeps the emoji fallback" {
  local conf="$TYPOGRAPHY_SOURCE/55-mirroros-typography.conf"
  xmllint --noout "$conf"
  run ! grep -qE '<match|mode="assign"|<test ' "$conf"
  for pair in 'monospace:JetBrainsMono Nerd Font' 'sans-serif:Liberation Sans' 'system-ui:Liberation Sans' \
    'serif:Liberation Serif'; do
    xmllint --xpath "/fontconfig/alias[family='${pair%%:*}']/prefer/family[1]/text()" "$conf" | grep -qxF "${pair#*:}"
    xmllint --xpath "/fontconfig/alias[family='${pair%%:*}']/accept/family/text()" "$conf" | grep -qxF 'Noto Color Emoji'
  done
  [ "$(xmllint --xpath 'count(/fontconfig/alias)' "$conf")" = 4 ]
  run grep -vE '^[[:space:]]*(#|$)' "$TYPOGRAPHY_SOURCE/packages"
  [ "$output" = $'fontconfig extra\nttf-jetbrains-mono-nerd extra\nttf-liberation extra\nnoto-fonts-emoji extra' ]
}
