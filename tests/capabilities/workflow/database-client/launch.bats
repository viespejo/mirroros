#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)"
  CLIENT="$ROOT/capabilities/workflow/database-client"
  USR="$BATS_TEST_TMPDIR/usr"
  WRAPPER="$USR/lib/mirroros/heidisql/launch"
  DEFAULT="$USR/share/mirroros/heidisql/qt6ct.conf"
  PLATFORM="$USR/lib/qt6/plugins/platformthemes/libqt6ct.so"
  STYLE="$USR/lib/qt6/plugins/styles/libqt6ct-style.so"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state with spaces"
  export XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config"
  export XDG_CONFIG_DIRS=/unchanged/system/config
  unset QT_QPA_PLATFORMTHEME QT_STYLE_OVERRIDE MIRROROS_QT6CT_DEFAULT_CONFIG MIRROROS_QT6CT_SCHEME_DIR
  SCHEME="$XDG_STATE_HOME/mirroros/current/theme/heidisql.colors"
  PROFILE="$XDG_CONFIG_HOME/heidisql/settings.json"
  mkdir -p "$HOME" "$USR/bin" "${WRAPPER%/*}" "${DEFAULT%/*}" "${SCHEME%/*}" "${PLATFORM%/*}" "${STYLE%/*}"
  cp "$CLIENT/launch" "$WRAPPER"
  cp "$CLIENT/seed-fonts" "${WRAPPER%/*}/seed-fonts"
  (
    source "$ROOT/capabilities/lib/files.sh"
    cfg_context() { :; }
    cfg_path() { printf '%s%s\n' "$BATS_TEST_TMPDIR" "$1"; }
    cfg_run_host() { "$@"; }
    cfg_changed() { :; }
    CFG_OUTPUT="$BATS_TEST_TMPDIR"
    declare -A CFG_FILES_CHANGED=()
    cfg_tracked_file "$CLIENT/qt6ct/qt6ct.conf" /usr/share/mirroros/heidisql/qt6ct.conf 0644
  )
  cp "$ROOT/capabilities/visual/theme/default/heidisql.colors" "$SCHEME"
  touch "$PLATFORM" "$STYLE"
  export PATH="$USR/bin:$PATH"
  cat > "$USR/bin/ldd" <<'SCRIPT'
#!/usr/bin/bash
printf '%s\n' "${TEST_LDD_RESULT:-libqt6ct-common.so.0.11 => /usr/lib/libqt6ct-common.so.0.11}"
SCRIPT
  cat > "$USR/bin/heidisql" <<'SCRIPT'
#!/usr/bin/bash
printf '%s\n' "platform=${QT_QPA_PLATFORMTHEME-<unset>}" "style=${QT_STYLE_OVERRIDE-<unset>}" \
  "default=${MIRROROS_QT6CT_DEFAULT_CONFIG-<unset>}" "scheme=${MIRROROS_QT6CT_SCHEME_DIR-<unset>}" \
  "config=$XDG_CONFIG_HOME" "dirs=$XDG_CONFIG_DIRS" "$@"
SCRIPT
  chmod +x "$USR/bin/ldd" "$USR/bin/heidisql" "$WRAPPER"
}

stock() {
  run "$WRAPPER" 'SQL file.sql'
  [ "$status" -eq 0 ]
  [ "${lines[2]}" = 'default=<unset>' ]
  [ "${lines[3]}" = 'scheme=<unset>' ]
  [ "${lines[4]}" = "config=$XDG_CONFIG_HOME" ]
  [ "${lines[5]}" = "dirs=$XDG_CONFIG_DIRS" ]
  [ "${lines[6]}" = 'SQL file.sql' ]
  [ ! -e "$PROFILE" ]
  [ ! -e "$XDG_CONFIG_HOME/qt6ct" ]
}

@test 'pre-set platform or style fully steps aside, including an explicitly empty value' {
  export QT_QPA_PLATFORMTHEME=xdgdesktopportal
  stock
  [ "${lines[0]}" = 'platform=xdgdesktopportal' ]
  unset QT_QPA_PLATFORMTHEME
  export QT_STYLE_OVERRIDE=
  stock
  [ "${lines[1]}" = 'style=' ]
}

@test 'missing or malformed theme data and default configuration fall back' {
  rm "$SCHEME"
  stock
  printf '[ColorScheme]\nactive_colors=#ffffff\n' > "$SCHEME"
  stock
  cp "$ROOT/capabilities/visual/theme/default/heidisql.colors" "$SCHEME"
  printf '[Appearance]\n' > "$DEFAULT"
  stock
  rm "$DEFAULT"
  stock
}

@test 'absent plugin, unresolved library and unresolved symbol fall back' {
  rm "$PLATFORM"
  stock
  touch "$PLATFORM"
  rm "$STYLE"
  stock
  touch "$STYLE"
  export TEST_LDD_RESULT='libqt6ct-common.so.0.11 => not found'
  stock
  export TEST_LDD_RESULT='undefined symbol: example'
  stock
}

@test 'an unusable personal Qt config is preserved without seeding either profile' {
  mkdir -p "$XDG_CONFIG_HOME/qt6ct"
  personal="$XDG_CONFIG_HOME/qt6ct/qt6ct.conf"
  ln -s "$BATS_TEST_TMPDIR/absent" "$personal"
  run "$WRAPPER"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'platform=<unset>' ]
  [ -L "$personal" ]
  [ ! -e "$PROFILE" ]
}

@test 'a clean launch seeds qt6ct and HeidiSQL settings once' {
  run "$WRAPPER"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'platform=qt6ct' ]
  [ "${lines[2]}" = 'default=<unset>' ]
  [ "${lines[3]}" = 'scheme=<unset>' ]
  [ "${lines[4]}" = "config=$XDG_CONFIG_HOME" ]
  [ "${lines[5]}" = "dirs=$XDG_CONFIG_DIRS" ]
  personal="$XDG_CONFIG_HOME/qt6ct/qt6ct.conf"
  grep -Fx "color_scheme_path=\"$SCHEME\"" "$personal"
  [ "$(stat -c %a "$personal")" = 600 ]
  cp "$personal" "$BATS_TEST_TMPDIR/first-qt"
  jq -e 'length == 4 and .FontSize == 9 and .DataFontSize == 9 and
    .FontName == "JetBrainsMono Nerd Font Mono" and .DataFontName == .FontName' "$PROFILE"
  [ "$(stat -c %a "$PROFILE")" = 600 ]
  cp "$PROFILE" "$BATS_TEST_TMPDIR/first"
  "$WRAPPER"
  cmp "$PROFILE" "$BATS_TEST_TMPDIR/first"
  cmp "$personal" "$BATS_TEST_TMPDIR/first-qt"
}

@test 'personal Qt and existing HeidiSQL values are not replaced' {
  mkdir -p "${PROFILE%/*}" "$XDG_CONFIG_HOME/qt6ct"
  personal="$XDG_CONFIG_HOME/qt6ct/qt6ct.conf"
  printf '[Fonts]\ngeneral=personal\n' > "$personal"
  cp "$personal" "$BATS_TEST_TMPDIR/personal"
  printf ' { "FontName":"Personal", "DataFontName":"", "FontSize":15, "arbitrary":18446744073709551615 }\n' > "$PROFILE"
  run "$WRAPPER"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'platform=qt6ct' ]
  cmp "$personal" "$BATS_TEST_TMPDIR/personal"
  grep -F '"DataFontSize":9, "FontName":"Personal", "DataFontName":"", "FontSize":15, "arbitrary":18446744073709551615' "$PROFILE"
  cp "$PROFILE" "$BATS_TEST_TMPDIR/complete"
  "$WRAPPER"
  cmp "$PROFILE" "$BATS_TEST_TMPDIR/complete"
}

@test 'malformed and symlink settings are preserved and launch without the adapter' {
  mkdir -p "${PROFILE%/*}"
  printf 'not JSON' > "$PROFILE"
  run "$WRAPPER"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'platform=<unset>' ]
  [ "$(< "$PROFILE")" = 'not JSON' ]
  mv "$PROFILE" "$BATS_TEST_TMPDIR/personal"
  ln -s "$BATS_TEST_TMPDIR/personal" "$PROFILE"
  run "$WRAPPER"
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = 'platform=<unset>' ]
  [ -L "$PROFILE" ]
  [ "$(< "$PROFILE")" = 'not JSON' ]
}
