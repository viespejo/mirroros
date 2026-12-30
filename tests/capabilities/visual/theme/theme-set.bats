#!/usr/bin/env bats

setup() {
  repo=$(cd "$BATS_TEST_DIRNAME/../../../.." && pwd)
  export SOURCE="$repo/capabilities/visual/theme/theme-set"
  export ROOT="$BATS_TEST_TMPDIR/root" OWNER="$UID"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/runtime"
  export LOG="$BATS_TEST_TMPDIR/calls" SETTINGS="$BATS_TEST_TMPDIR/settings"
  export REAL_MV; REAL_MV=$(command -v mv)
  themes="$ROOT/usr/share/mirroros/themes"
  current="$XDG_STATE_HOME/mirroros/current"
  local shell="$ROOT/usr/share/mirroros/shell"
  mkdir -p "$current" "$XDG_RUNTIME_DIR" "$SETTINGS" "$shell/services" "$shell/notifications" "$BATS_TEST_TMPDIR/bin"
  mkdir -p "$themes"
  cp "${SOURCE%/*}/"{check-trusted-path,resolve-current} "$themes/"
  cp "$repo/capabilities/desktop/shell/services/wallpaper-set" "$shell/services/"
  for slug in default tokyo-night; do
    mkdir -p "$themes/$slug/backgrounds"
    cp "${SOURCE%/*}/$slug/"{colors.toml,hyprland.lua,shell.toml,chromium.theme} "$themes/$slug/"
    touch "$themes/$slug/.mirroros-manifest" "$themes/$slug/backgrounds/1-first.png"
  done
  touch "$themes/default/backgrounds/2-remember.png"
  ln -s /usr/share/mirroros/themes/default "$current/theme"
  ln -s "$themes/default/backgrounds/2-remember.png" "$current/background"
  : > "$LOG"
  local bin="$BATS_TEST_TMPDIR/bin"
  cat > "$bin/stub" <<'EOF'
#!/usr/bin/bash
case "${0##*/}" in
  dconf)
    [[ $(< "$DCONF_PROFILE") == user-db:user ]] || exit 10
    key=${2##*/}
    if [[ -f "$SETTINGS/$key" ]]; then cat "$SETTINGS/$key"; fi
    ;;
  gsettings)
    case $1 in
      get)
        if [[ -f "$SETTINGS/$3" ]]; then cat "$SETTINGS/$3"
        elif [[ "$3" == color-scheme ]]; then echo "'prefer-dark'"
        else echo "'MirrorOS-default'"; fi
        ;;
      set) echo "set $3 $4" >> "$LOG"; printf '%s\n' "$4" > "$SETTINGS/$3" ;;
    esac
    ;;
  hyprctl) echo "hyprctl $*" >> "$LOG"; echo "${HYPR_REPLY:-ok}" ;;
  qs) echo "qs $*" >> "$LOG"; echo "${QS_REPLY:-accepted}" ;;
  # Never look for the developer's own btop processes.
  pgrep) echo "pgrep $*" >> "$LOG"; [[ -z "${BTOP_PIDS:-}" ]] || printf '%s\n' $BTOP_PIDS; exit "${PGREP_STATUS:-1}" ;;
  mirroros-launch) echo "mirroros-launch $*" >> "$LOG"; exit "${UWSM_STATUS:-0}" ;;
  mirroros-notification-send) echo "notice $*" >> "$LOG" ;;
  sudo) echo "unexpected direct sudo" >> "$LOG"; exit 99 ;;
  mv)
    source=${@: -2:1} target=${@: -1}
    if [[ "$target" == */current/theme ]]; then
      [[ -L "$target" && -L "$source" && ${source%/*/*} == "${target%/*}" ]] || exit 10
      printf 'rename %s -> %s\n' "$(readlink "$target")" "$(readlink "$source")" >> "$LOG"
    fi
    exec "$REAL_MV" "$@"
    ;;
esac
EOF
  chmod +x "$bin/stub"
  ln -s "$bin/stub" "$shell/notifications/mirroros-notification-send"
  for name in dconf gsettings hyprctl qs pgrep mirroros-launch sudo mv; do ln -s stub "$bin/$name"; done
  export PATH="$bin:$PATH"
}

switch() {
  run bash -c 'source "$SOURCE"; switch_theme "$ROOT" "$OWNER" "$1"' -- "$1"
}

@test 'rejects malformed, unknown and unpublished slugs without changing state' {
  rm "$themes/tokyo-night/.mirroros-manifest"
  for slug in ../default nope tokyo-night; do
    switch "$slug"
    [ "$status" -ne 0 ]
    [[ "$output" == *'theme slug'* || "$output" == *'published theme'* ]]
  done
  [ "$(readlink "$current/theme")" = /usr/share/mirroros/themes/default ]
  [ ! -e "$XDG_RUNTIME_DIR/mirroros-theme-set.lock" ]
  [ ! -s "$LOG" ]
}

@test 'rejects a second switch while the runtime lock is held' {
  exec 9>>"$XDG_RUNTIME_DIR/mirroros-theme-set.lock"
  flock -n 9
  switch tokyo-night
  [ "$status" -ne 0 ]
  [[ "$output" == *'another theme switch is in progress'* ]]
  [ "$(readlink "$current/theme")" = /usr/share/mirroros/themes/default ]
  [ ! -s "$LOG" ]
}

@test 'renames a staged link, updates managed keys, and restores the per-theme background' {
  printf "'MirrorOS-default'\n" > "$SETTINGS/icon-theme"
  switch tokyo-night
  [ "$status" -eq 0 ]
  grep -Fx 'rename /usr/share/mirroros/themes/default -> /usr/share/mirroros/themes/tokyo-night' "$LOG"
  [ "$(readlink "$current/theme")" = /usr/share/mirroros/themes/tokyo-night ]
  [ "$(readlink "$current/background")" = "$themes/tokyo-night/backgrounds/1-first.png" ]
  grep -Fx "set gtk-theme 'MirrorOS-tokyo-night'" "$LOG"
  grep -Fx "set icon-theme 'MirrorOS-tokyo-night'" "$LOG"
  grep -Fx 'qs ipc -p /usr/share/mirroros/shell call theme refresh' "$LOG"
  grep -Fx 'qs ipc -p /usr/share/mirroros/shell call wallpaper refresh' "$LOG"
  switch default
  [ "$status" -eq 0 ]
  [ "$(readlink "$current/background")" = "$themes/default/backgrounds/2-remember.png" ]
}

@test 'preserves and reports explicit personal settings' {
  printf "'Adwaita'\n" > "$SETTINGS/gtk-theme"
  printf "'Papirus'\n" > "$SETTINGS/icon-theme"
  printf "'prefer-light'\n" > "$SETTINGS/color-scheme"
  switch tokyo-night
  [ "$status" -eq 0 ]
  [[ "$output" == *"preserving personal gtk-theme: 'Adwaita'"* ]]
  [[ "$output" == *"preserving personal icon-theme: 'Papirus'"* ]]
  [[ "$output" == *"preserving personal color-scheme: 'prefer-light'"* ]]
  ! grep -q '^set ' "$LOG"
}

@test 'reports named failures and keeps the new link while trying later consumers' {
  export HYPR_REPLY='unknown request' QS_REPLY='error: operation in progress'
  switch tokyo-night
  [ "$status" -ne 0 ]
  [[ "$output" == *'Hyprland reload failed'* ]]
  [[ "$output" == *'shell theme refresh failed'* ]]
  [[ "$output" == *'wallpaper restore failed'* ]]
  [ "$(readlink "$current/theme")" = /usr/share/mirroros/themes/tokyo-night ]
  [ "$(readlink "$current/background")" = "$themes/tokyo-night/backgrounds/1-first.png" ]
}

@test 'signals the running btop of the calling user after the link changes' {
  bash -c 'trap '\''readlink "$1" > "$2"; exit 0'\'' USR2; : > "$2.ready"; while :; do sleep 0.05; done' -- \
    "$current/theme" "$BATS_TEST_TMPDIR/signalled" 3>&- &
  local pid=$!
  for _ in {1..100}; do [ ! -e "$BATS_TEST_TMPDIR/signalled.ready" ] || break; sleep 0.05; done
  export BTOP_PIDS=$pid PGREP_STATUS=0
  switch tokyo-night
  [ "$status" -eq 0 ]
  wait "$pid"
  [ "$(< "$BATS_TEST_TMPDIR/signalled")" = /usr/share/mirroros/themes/tokyo-night ]
  grep -Fx "pgrep -x -U $UID btop" "$LOG"
  # The process has exited since it was listed.
  switch default
  [ "$status" -eq 0 ]
}

@test 'reports a btop that cannot be signalled or listed and keeps the new link' {
  # PID 1 belongs to root.
  export BTOP_PIDS=1 PGREP_STATUS=0
  switch tokyo-night
  [ "$status" -ne 0 ]
  [[ "$output" == *'btop reload failed'* ]]
  [ "$(readlink "$current/theme")" = /usr/share/mirroros/themes/tokyo-night ]
  [ "$(readlink "$current/background")" = "$themes/tokyo-night/backgrounds/1-first.png" ]
  export BTOP_PIDS='' PGREP_STATUS=3
  switch default
  [ "$status" -ne 0 ]
  [[ "$output" == *'btop reload failed'* ]]
}

@test 'uses interactive Foot without a TTY, reports cancellation, and skips matching policy' {
  mkdir -p "$ROOT/usr/bin" "$ROOT/etc/opt/chrome/policies/managed"
  touch "$ROOT/usr/bin/google-chrome-stable"
  chmod +x "$ROOT/usr/bin/google-chrome-stable"
  export UWSM_STATUS=1
  switch tokyo-night
  [ "$status" -ne 0 ]
  [[ "$output" == *'Chrome color policy failed or was cancelled'* ]]
  grep -Fx 'notice -u critical -g 󰏘 -- Chrome theme color not applied The desktop theme was switched. The Chrome color update failed or was cancelled.' "$LOG"
  grep -Fx "mirroros-launch -t scope -- foot -e sudo /usr/share/mirroros/browser/browser-theme-color --user $(id -un)" "$LOG"
  [ "$(readlink "$current/theme")" = /usr/share/mirroros/themes/tokyo-night ]
  IFS=, read -r r g b < "$themes/tokyo-night/chromium.theme"
  printf '{"BrowserThemeColor":"#%02x%02x%02x"}\n' "$r" "$g" "$b" > "$ROOT/etc/opt/chrome/policies/managed/color.json"
  : > "$LOG"
  switch tokyo-night
  [ "$status" -eq 0 ]
  ! grep -Eq '^(mirroros-launch|unexpected direct sudo|notice)' "$LOG"
}
