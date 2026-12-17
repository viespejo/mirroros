#!/usr/bin/env bats

setup() {
  root="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  home="$BATS_TEST_TMPDIR/home"
  mkdir -p "$home/.config/hypr"
  script="$root/capabilities/desktop/compositor/providers/hyprland/prepare-hyprland"
  config="$root/capabilities/desktop/compositor/providers/hyprland/hyprland.lua"
  legacy="$BATS_TEST_DIRNAME/hyprland-legacy.lua"
  encoded="$(base64 -w 0 < "$config")"
}

apply_config() { HOME="$home" bash "$script" "$encoded"; }

@test "creates and idempotently retains the reviewed configuration" {
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$output" = unchanged ]
}

@test "migrates only the exact old configuration" {
  cp "$legacy" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  cp "$legacy" "$home/.config/hypr/hyprland.lua"
  printf '\n-- personal edit\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal" "$home/.config/hypr/hyprland.lua"
}

@test "migrates only the exact previous jade configuration" {
  local jade="$BATS_TEST_DIRNAME/hyprland-jade-legacy.lua"
  cp "$jade" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  cp "$jade" "$home/.config/hypr/hyprland.lua"
  printf '\n-- personal monitor\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal-jade"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal-jade" "$home/.config/hypr/hyprland.lua"
}

@test "migrates the exact previous themed configuration and preserves edits" {
  local themed="$BATS_TEST_DIRNAME/hyprland-theme-legacy.lua"
  cp "$themed" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  cp "$themed" "$home/.config/hypr/hyprland.lua"
  printf '\n-- personal monitor\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal-themed"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal-themed" "$home/.config/hypr/hyprland.lua"
}

@test "migrates the exact previous layered configuration and preserves edits and links" {
  local layered="$BATS_TEST_DIRNAME/hyprland-layers-legacy.lua"
  [ "$(sha256sum < "$layered" | cut -d ' ' -f 1)" = 0275ff2835bcd0fe6983fdc1bddf2420a8d16d29ce1bfff2ad38d3b5dd4ca924 ]
  cp "$layered" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$output" = unchanged ]
  cp "$layered" "$home/.config/hypr/hyprland.lua"
  printf '\n-- personal edit\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal-layered"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal-layered" "$home/.config/hypr/hyprland.lua"
  rm "$home/.config/hypr/hyprland.lua"
  ln -s "$layered" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ -L "$home/.config/hypr/hyprland.lua" ]
  cmp "$layered" "$home/.config/hypr/hyprland.lua"
}

@test "migrates the exact previous hardware entry point and preserves edits and links" {
  local hardware="$BATS_TEST_TMPDIR/hyprland-hardware-legacy.lua"
  grep -vE 'dofile\("/usr/share/mirroros/hypr/((clipboard|screenshot)-bindings|workspace-layouts|qconsole)\.lua"\)' "$config" > "$hardware"
  [ "$(sha256sum < "$hardware" | cut -d ' ' -f 1)" = 996c1273d5ad4ac3ecd69dcd3264eb3cb352a03afa2418b973ca48577a2546b3 ]
  cp "$hardware" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$output" = unchanged ]
  cp "$hardware" "$home/.config/hypr/hyprland.lua"
  printf '\n-- personal edit\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal-hardware"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal-hardware" "$home/.config/hypr/hyprland.lua"
  rm "$home/.config/hypr/hyprland.lua"
  ln -s "$hardware" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ -L "$home/.config/hypr/hyprland.lua" ]
  cmp "$hardware" "$home/.config/hypr/hyprland.lua"
}

@test "migrates the exact previous clipboard entry point and preserves edits and links" {
  local clipboard="$BATS_TEST_TMPDIR/hyprland-clipboard-legacy.lua"
  grep -vE 'dofile\("/usr/share/mirroros/hypr/(screenshot-bindings|workspace-layouts|qconsole)\.lua"\)' "$config" > "$clipboard"
  [ "$(sha256sum < "$clipboard" | cut -d ' ' -f 1)" = 558563b2cbf771e1f399e9233fba2482bb6669e86085391f5bcb113489c62a61 ]
  cp "$clipboard" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$output" = unchanged ]
  cp "$clipboard" "$home/.config/hypr/hyprland.lua"
  printf '\n-- personal edit\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal-clipboard"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal-clipboard" "$home/.config/hypr/hyprland.lua"
  rm "$home/.config/hypr/hyprland.lua"
  ln -s "$clipboard" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ -L "$home/.config/hypr/hyprland.lua" ]
  cmp "$clipboard" "$home/.config/hypr/hyprland.lua"
}

@test "migrates the exact screenshot entry point but preserves edits with the managed header" {
  local screenshot="$BATS_TEST_TMPDIR/hyprland-screenshot-legacy.lua"
  grep -vE 'dofile\("/usr/share/mirroros/hypr/(workspace-layouts|qconsole)\.lua"\)' "$config" > "$screenshot"
  [ "$(sha256sum < "$screenshot" | cut -d ' ' -f 1)" = 5e9022746d72ed0bf6e90f805aba4477aac6757e7dde4589fe851fdd64323c26 ]
  cp "$screenshot" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = changed ]
  cmp "$config" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [ "$output" = unchanged ]

  printf '\n-- personal edit\n' >> "$screenshot"
  cp "$screenshot" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$screenshot" "$home/.config/hypr/hyprland.lua"
}

@test "preserves edits to the current configuration including monitor settings" {
  cp "$config" "$home/.config/hypr/hyprland.lua"
  printf '\n-- local monitor\nhl.monitor({ output = "Virtual-1", scale = 1.6 })\n' >> "$home/.config/hypr/hyprland.lua"
  cp "$home/.config/hypr/hyprland.lua" "$BATS_TEST_TMPDIR/personal"
  run apply_config
  [ "$status" -eq 0 ]
  [[ "$output" == 'unchanged user-owned:'* ]]
  cmp "$BATS_TEST_TMPDIR/personal" "$home/.config/hypr/hyprland.lua"
}

@test "leaves existing personal layers and links untouched" {
  printf 'personal monitor settings\n' > "$home/.config/hypr/monitors.lua"
  printf 'personal bindings\n' > "$home/.config/hypr/bindings.lua"
  ln -s "$BATS_TEST_TMPDIR/missing-input" "$home/.config/hypr/input.lua"
  cp "$home/.config/hypr/monitors.lua" "$BATS_TEST_TMPDIR/monitor-before"
  cp "$home/.config/hypr/bindings.lua" "$BATS_TEST_TMPDIR/bindings-before"
  run apply_config
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/monitor-before" "$home/.config/hypr/monitors.lua"
  cmp "$BATS_TEST_TMPDIR/bindings-before" "$home/.config/hypr/bindings.lua"
  [ -L "$home/.config/hypr/input.lua" ]
  [ "$(readlink "$home/.config/hypr/input.lua")" = "$BATS_TEST_TMPDIR/missing-input" ]
  [ ! -e "$home/.config/hypr/looknfeel.lua" ]
  [ ! -e "$home/.config/hypr/autostart.lua" ]
}

@test "preserves broken configuration links" {
  ln -s "$BATS_TEST_TMPDIR/missing" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [ "$status" -eq 0 ]
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ "$(readlink "$home/.config/hypr/hyprland.lua")" = "$BATS_TEST_TMPDIR/missing" ]
  rm "$home/.config/hypr/hyprland.lua"
  ln -s "$BATS_TEST_TMPDIR/missing" "$home/.config/hypr/hyprland.conf"
  run apply_config
  [ "$status" -eq 0 ]
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ ! -e "$home/.config/hypr/hyprland.lua" ]
  [ -L "$home/.config/hypr/hyprland.conf" ]
}

@test "preserves symbolic links and existing legacy configuration" {
  ln -s "$legacy" "$home/.config/hypr/hyprland.lua"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ -L "$home/.config/hypr/hyprland.lua" ]
  rm "$home/.config/hypr/hyprland.lua"
  touch "$home/.config/hypr/hyprland.conf"
  run apply_config
  [[ "$output" == 'unchanged user-owned:'* ]]
  [ ! -e "$home/.config/hypr/hyprland.lua" ]
}
