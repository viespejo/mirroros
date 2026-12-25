#!/usr/bin/env bats
# Theme step through configure, with temporary roots and test doubles.
load ../../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(visual/theme)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
}
teardown() { cfg_test_teardown; }

@test "running configure publishes the theme and preserves a modified delivery" {
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/first"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  [[ "$output" == *'visual/theme: changed'* ]]
  local dest="$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes/default"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/colors.toml" "$dest/colors.toml"
  [ -f "$dest/LICENSE.omarchy" ]
  diff -r --exclude=.mirroros-manifest "$CFG_TEST_DIR/code/capabilities/visual/theme/tokyo-night" "${dest%/default}/tokyo-night"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/gtk-4.0.css" "$dest/gtk-4.0.css"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/heidisql.colors" "$dest/heidisql.colors"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/btop.theme" "$dest/btop.theme"
  [ ! -e "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/gtk4" ]
  [ ! -e "${dest%/default}/gtk4" ]
  [ ! -e "$CFG_TEST_HOME/.config/gtk-4.0" ]
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/hyprland.lua" "$dest/hyprland.lua"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/hyprlock.conf" "$dest/hyprlock.conf"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/resolve-current" "${dest%/default}/resolve-current"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/check-trusted-path" "${dest%/default}/check-trusted-path"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/theme-set" "${dest%/default}/theme-set"
  [ "$(stat -c %a "${dest%/default}/theme-set")" = 755 ]
  [ "$(readlink "$CFG_TEST_HOME/.local/state/mirroros/current/theme")" = /usr/share/mirroros/themes/default ]
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  [[ "$output" == *'visual/theme: unchanged'* ]]
  printf '# local change\n' >> "$dest/colors.toml"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ]
  grep -qF '# local change' "$dest/colors.toml"
}

@test "configure repairs an absent theme tree but preserves an incomplete or linked delivery" {
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  local dest="$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes/default"
  rm -rf "$dest"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/colors.toml" "$dest/colors.toml"

  rm "$dest/colors.toml"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ]
  [ ! -e "$dest/colors.toml" ]
  ln -s "$CFG_TEST_DIR/code/capabilities/visual/theme/default/colors.toml" "$dest/colors.toml"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ]
  [ -L "$dest/colors.toml" ]
}

@test "target configure publishes only below the target root" {
  cfg_test_target_context
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/colors.toml" \
    "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/themes/default/colors.toml"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/hyprland.lua" \
    "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/themes/default/hyprland.lua"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/gtk-4.0.css" \
    "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/themes/default/gtk-4.0.css"
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/heidisql.colors" \
    "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/themes/default/heidisql.colors"
  diff -r --exclude=.mirroros-manifest "$CFG_TEST_DIR/code/capabilities/visual/theme/tokyo-night" \
    "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/themes/tokyo-night"
  [ ! -e "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/gtk4" ]
  [ "$(readlink "$CFG_TEST_HOME/.local/state/mirroros/current/theme")" = /usr/share/mirroros/themes/default ]
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ]
  [[ "$output" == *'visual/theme: unchanged'* ]]
}

@test "an incomplete or invalid source fails before publishing other pending theme updates" {
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  local source="$CFG_TEST_DIR/code/capabilities/visual/theme"
  local published="$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes"
  cp -a "$published/default" "$CFG_TEST_DIR/previous-default"
  cp -a "$published/tokyo-night" "$CFG_TEST_DIR/previous-tokyo-night"
  printf '# pending update\n' >> "$source/default/colors.toml"

  mv "$source/tokyo-night/gtk-3.0.css" "$CFG_TEST_DIR/palette.css"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/incomplete"
  [ "$status" -eq 4 ]
  grep -qF 'missing or invalid gtk-3.0.css' "$CFG_TEST_DIR/incomplete/configure.log"
  diff -r "$CFG_TEST_DIR/previous-default" "$published/default"
  diff -r "$CFG_TEST_DIR/previous-tokyo-night" "$published/tokyo-night"

  mv "$CFG_TEST_DIR/palette.css" "$source/tokyo-night/gtk-3.0.css"
  ln -s colors.toml "$source/tokyo-night/extra"
  run "$CFG_TEST_ENTRY" --output "$CFG_TEST_DIR/invalid"
  [ "$status" -eq 4 ]
  grep -qF 'unsupported entry: extra' "$CFG_TEST_DIR/invalid/configure.log"
  diff -r "$CFG_TEST_DIR/previous-default" "$published/default"
  diff -r "$CFG_TEST_DIR/previous-tokyo-night" "$published/tokyo-night"
}

@test "configure preserves a modified selection helper" {
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  local helper="$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes/resolve-current"
  printf '# local change\n' >> "$helper"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ]
  grep -qF '# local change' "$helper"
}

@test "configure preserves a published non-default selection and reports no change" {
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  local current="$CFG_TEST_HOME/.local/state/mirroros/current"
  local selected=/usr/share/mirroros/themes/tokyo-night
  ln -sfn "$selected" "$current/theme"
  ln -sfn "$selected/backgrounds/1-mirroros-tokyo-night.png" "$current/background"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  [[ "$output" == *'visual/theme: unchanged'* ]]
  [ "$(readlink "$current/theme")" = "$selected" ]
  [ "$(readlink "$current/background")" = "$selected/backgrounds/1-mirroros-tokyo-night.png" ]
}

@test "configure preserves a conflicting user theme link" {
  mkdir -p "$CFG_TEST_HOME/.local/state/mirroros/current"
  ln -s /unknown/theme "$CFG_TEST_HOME/.local/state/mirroros/current/theme"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ] || { printf 'status=%s\n%s\n' "$status" "$output" >&3; return 1; }
  [ "$(readlink "$CFG_TEST_HOME/.local/state/mirroros/current/theme")" = /unknown/theme ]
}

@test "configure refuses an untrusted theme parent without replacing it" {
  mkdir -p "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros"
  ln -s "$CFG_TEST_DIR" "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ] || { printf 'status=%s\n%s\n' "$status" "$output" >&3; return 1; }
  [ -L "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes" ]
  [ ! -e "$CFG_TEST_DIR/default" ]
}

@test "configure publishes the theme backgrounds and selects the logo without replacing a selection" {
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  local source="$CFG_TEST_DIR/code/capabilities/visual/theme/default/backgrounds"
  local dest="$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/themes/default/backgrounds"
  local link="$CFG_TEST_HOME/.local/state/mirroros/current/background"
  diff -r "$source" "$dest"
  [ "$(stat -c %a "$dest/1-phase-space-jade.png")" = 644 ]
  [ ! -e "$MIRROROS_CONFIGURE_ROOT/usr/share/mirroros/backgrounds" ]
  [ ! -e "$CFG_TEST_HOME/.config/mirroros/backgrounds" ]
  [ "$(readlink "$link")" = /usr/share/mirroros/themes/default/backgrounds/2-mirroros-jade.png ]
  ln -sfn /usr/share/mirroros/themes/default/backgrounds/1-phase-space-jade.png "$link"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 0 ]
  [[ "$output" == *'visual/theme: unchanged'* ]]
  [ "$(readlink "$link")" = /usr/share/mirroros/themes/default/backgrounds/1-phase-space-jade.png ]
  printf 'local' >> "$dest/2-mirroros-jade.png"
  run "$CFG_TEST_ENTRY"
  [ "$status" -eq 4 ]
  [ "$(tail -c 5 "$dest/2-mirroros-jade.png")" = local ]
}

@test "target configure publishes the theme backgrounds only below the target root" {
  cfg_test_target_context
  run "$CFG_TEST_ENTRY" --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&3; return 1; }
  cmp "$CFG_TEST_DIR/code/capabilities/visual/theme/default/backgrounds/1-phase-space-jade.png" \
    "$CFG_TEST_TARGET_ROOT/usr/share/mirroros/themes/default/backgrounds/1-phase-space-jade.png"
  [ "$(readlink "$CFG_TEST_HOME/.local/state/mirroros/current/background")" = \
    /usr/share/mirroros/themes/default/backgrounds/2-mirroros-jade.png ]
}
