#!/usr/bin/env bats

setup() {
  provider="$BATS_TEST_DIRNAME/../../../../capabilities/desktop/compositor/providers/hyprland"
  export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/runtime"
  export CALLS="$BATS_TEST_TMPDIR/calls"
  export ACTIVE_ID=3 ACTIVE_LAYOUT=dwindle EVAL_RESULT=ok QS_RESULT=0
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  mkdir -p "$XDG_RUNTIME_DIR" "$BATS_TEST_TMPDIR/bin"
  state="$XDG_RUNTIME_DIR/mirroros/workspace-layouts/3.lua"

  # Only redirect the fixed notification path in the test copy.
  sed 's@/usr/share/mirroros/shell/notifications/mirroros-notification-send@mirroros-notification-send@' \
    "$provider/workspace-layout" > "$BATS_TEST_TMPDIR/workspace-layout"
  for stub in hyprctl qs mirroros-notification-send; do
    printf '#!/usr/bin/bash\nprintf "%%s %%s\\n" "${0##*/}" "$*" >> "$CALLS"\n' > "$BATS_TEST_TMPDIR/bin/$stub"
  done
  cat >> "$BATS_TEST_TMPDIR/bin/hyprctl" <<'STUB'
case "$1" in
  activeworkspace) printf '{"id":%s,"tiledLayout":"%s"}\n' "$ACTIVE_ID" "$ACTIVE_LAYOUT" ;;
  eval) printf '%s\n' "$EVAL_RESULT" ;;
  activewindow) printf '%s\n' "${WINDOW_JSON:-\{\}}" ;;
  monitors) printf '%s\n' "${MONITORS_JSON:-[]}" ;;
  clients) printf '%s\n' "${CLIENTS_JSON:-[]}" ;;
  getprop) printf '%s\n' "${OPACITY:-1}" ;;
  --batch)
    batch=$2
    while [[ $batch == *' ; '* ]]; do
      echo ok
      batch=${batch#* ; }
    done
    echo ok ;;
esac
STUB
  cat >> "$BATS_TEST_TMPDIR/bin/qs" <<'STUB'
if [[ ${5:-} == bar && ${6:-} == state ]]; then printf '%s\n' "${BAR_STATE:-visible}"; fi
exit "$QS_RESULT"
STUB
  printf 'echo 42\n' >> "$BATS_TEST_TMPDIR/bin/mirroros-notification-send"
  chmod +x "$BATS_TEST_TMPDIR/bin/"*
}

cycle() {
  run bash "$BATS_TEST_TMPDIR/workspace-layout" "$@"
}

@test "window helper delivery satisfies the tracked target-root contract and converges" {
  target_root="$BATS_TEST_TMPDIR/target"
  CFG_OUTPUT="$BATS_TEST_TMPDIR/evidence"
  mkdir -p "$target_root" "$CFG_OUTPUT"
  declare -A CFG_FILES_CHANGED=()
  mutations=0
  cfg_context() { :; }
  cfg_path() { printf '%s%s\n' "$target_root" "$1"; }
  cfg_run_host() { "$@"; }
  cfg_changed() { mutations=$((mutations + 1)); }
  source "$provider/../../../../lib/files.sh"

  for pass in 1 2; do
    for file in workspace-layout window-promote window-pop window-close-all window-tiled-fullscreen window-transparency desktop-toggle workspace-layouts.lua; do
      path="/usr/share/mirroros/compositor/$file"
      mode=0755
      if [[ $file == *.lua ]]; then
        path="/usr/share/mirroros/hypr/$file"
        mode=0644
      fi
      cfg_tracked_file "$provider/$file" "$path" "$mode"
      cfg_tracked_file_present "$path"
      [ "$(stat -c %a "$target_root$path")" = "${mode#0}" ]
    done
    [ "$mutations" -eq 8 ]
  done
}

@test "layout cycle applies and records each mode, then removes the dwindle record" {
  for transition in dwindle:scrolling scrolling:master master:monocle monocle:dwindle; do
    export ACTIVE_LAYOUT="${transition%:*}"
    next="${transition#*:}"
    cycle
    [ "$status" -eq 0 ]
    expected="MirrorOSLayouts.workspace_mode({ workspace = \"3\", mode = \"$next\" })"
    grep -Fx "hyprctl eval $expected" "$CALLS"
    if [[ $next == dwindle ]]; then
      [ ! -e "$state" ]
    else
      [ "$(<"$state")" = "$expected" ]
    fi
  done
  grep -F 'mirroros-notification-send -p -r 0 -g 󱂬 Workspace layout: Scrolling' "$CALLS"
  grep -F 'mirroros-notification-send -p -r 42 -g 󱂬 Workspace layout: Master' "$CALLS"
  [ "$(grep -Fxc 'qs ipc -p /usr/share/mirroros/shell call workspaces refresh' "$CALLS")" -eq 4 ]
}

@test "reverse layout cycle applies each mode and removes the dwindle record" {
  for transition in dwindle:monocle monocle:master master:scrolling scrolling:dwindle; do
    export ACTIVE_LAYOUT="${transition%:*}"
    next="${transition#*:}"
    cycle --reverse
    [ "$status" -eq 0 ]
    expected="MirrorOSLayouts.workspace_mode({ workspace = \"3\", mode = \"$next\" })"
    grep -Fx "hyprctl eval $expected" "$CALLS"
    if [[ $next == dwindle ]]; then
      [ ! -e "$state" ]
    else
      [ "$(<"$state")" = "$expected" ]
    fi
  done
  grep -F 'mirroros-notification-send -p -r 42 -g 󱂬 Workspace layout: Dwindle' "$CALLS"
  [ "$(grep -Fxc 'qs ipc -p /usr/share/mirroros/shell call workspaces refresh' "$CALLS")" -eq 4 ]
}

@test "layout cycle rejects unsupported arguments without contacting the compositor" {
  cycle --invalid
  [ "$status" -eq 2 ]
  [ ! -e "$CALLS" ]
}

@test "layout cycle tolerates an unavailable bar" {
  export QS_RESULT=1
  cycle
  [ "$status" -eq 0 ]
  [ -f "$state" ]
}

@test "failed layout change does not overwrite state or refresh the bar" {
  export EVAL_RESULT='failed to eval'
  mkdir -p "${state%/*}"
  printf '%s\n' 'previous state' > "$state"
  cycle
  [ "$status" -eq 1 ]
  [ "$(<"$state")" = 'previous state' ]
  ! grep -q '^qs ' "$CALLS"
}

@test "layout cycle refuses named and special workspace ids" {
  export ACTIVE_ID=-99
  cycle
  [ "$status" -eq 1 ]
  [ "$(<"$CALLS")" = 'hyprctl activeworkspace -j' ]
  [ ! -e "$state" ]
}

@test "window promotion sends only the layout-specific message" {
  for spec in dwindle:movetoroot master:swapwithmaster scrolling:center monocle: unknown:; do
    export ACTIVE_LAYOUT="${spec%:*}"
    : > "$CALLS"
    run bash "$provider/window-promote"
    [ "$status" -eq 0 ]
    if [[ -n ${spec#*:} ]]; then
      grep -Fx "hyprctl dispatch hl.dsp.layout(\"${spec#*:}\")" "$CALLS"
    else
      [ "$(<"$CALLS")" = 'hyprctl activeworkspace -j' ]
    fi
  done
}

desktop_toggle_setup() {
  export HYPRLAND_INSTANCE_SIGNATURE=current_instance
  flag="$XDG_RUNTIME_DIR/mirroros/toggles/gaps.lua"
  bar_ipc='qs ipc -p /usr/share/mirroros/shell call bar'
  mkdir -p "${flag%/*}"
}

@test "bar toggle delegates to the shell without touching gaps" {
  desktop_toggle_setup
  run bash "$provider/desktop-toggle" bar
  [ "$status" -eq 0 ]
  [ "$(<"$CALLS")" = "$bar_ipc toggle" ]
  [ ! -e "$flag" ]
}

@test "gap toggle ignores a prior session flag and records and clears the current flag" {
  desktop_toggle_setup
  printf '%s\n' 'return "previous_instance"' > "$flag"
  run bash "$provider/desktop-toggle" gaps
  [ "$status" -eq 0 ]
  grep -Fx 'hyprctl eval hl.config({ general = { gaps_in = 0, gaps_out = 0 } })' "$CALLS"
  [ "$(<"$flag")" = 'return "current_instance"' ]
  run bash "$provider/desktop-toggle" gaps
  [ "$status" -eq 0 ]
  grep -Fx 'hyprctl eval hl.config({ general = { gaps_in = 5, gaps_out = 10 } })' "$CALLS"
  [ ! -e "$flag" ]
  ! grep -q '^qs ' "$CALLS"
}

@test "provider reload restores zero gaps only from a valid flag for the current instance" {
  command -v lua >/dev/null || skip 'no Lua interpreter'
  desktop_toggle_setup
  lua - "$provider/defaults.lua" "$flag" <<'LUA'
local defaults, flag = arg[1], arg[2]
local load_file = dofile
local general
hl = { env = function() end, window_rule = function() end,
    config = function(cfg) if cfg.general then general = cfg.general end end }
require = function() return "us" end
dofile = function(path)
    if path == flag then return load_file(path) end
    if path == "/usr/share/mirroros/hypr/theme-runtime.lua" then return function() end end
end
local function check(record, inner, outer)
    if record then
        local file = assert(io.open(flag, "w"))
        file:write(record)
        file:close()
    end
    load_file(defaults)
    assert(general.gaps_in == inner and general.gaps_out == outer)
end
check(nil, 5, 10)
check('return "current_instance"', 0, 0)
check('return "previous_instance"', 5, 10)
check('not valid Lua', 5, 10)
LUA
}

@test "desktop toggle enables both halves except when both are already active" {
  desktop_toggle_setup
  for pair in visible:off hidden:off visible:on hidden:on; do
    export BAR_STATE="${pair%:*}"
    rm -f "$flag"
    if [[ $pair == *:on ]]; then printf '%s\n' 'return "current_instance"' > "$flag"; fi
    : > "$CALLS"
    run bash "$provider/desktop-toggle" desktop
    [ "$status" -eq 0 ]
    grep -Fx "$bar_ipc state" "$CALLS"
    if [[ $pair == hidden:on ]]; then
      [ ! -e "$flag" ]
      grep -Fx "$bar_ipc on" "$CALLS"
      grep -F 'gaps_in = 5, gaps_out = 10' "$CALLS"
    else
      [ -e "$flag" ]
      if [[ $pair == visible:* ]]; then grep -Fx "$bar_ipc off" "$CALLS"; fi
      if [[ $pair == *:off ]]; then grep -F 'gaps_in = 0, gaps_out = 0' "$CALLS"; fi
    fi
  done
}

@test "desktop toggle leaves state alone when bar state or compositor changes fail" {
  desktop_toggle_setup
  export BAR_STATE=unavailable
  run bash "$provider/desktop-toggle" desktop
  [ "$status" -ne 0 ]
  [ "$(<"$CALLS")" = "$bar_ipc state" ]
  export BAR_STATE=visible EVAL_RESULT='failed to eval'
  run bash "$provider/desktop-toggle" desktop
  [ "$status" -ne 0 ]
  [ ! -e "$flag" ]
  ! grep -Fxq "$bar_ipc off" "$CALLS"
}

@test "close all requests every client across workspaces before focusing workspace one" {
  export CLIENTS_JSON='[{"address":"0xabc","workspace":{"id":2}},{"address":"0xdef","workspace":{"id":8}}]'
  run bash "$provider/window-close-all"
  [ "$status" -eq 0 ]
  mapfile -t requests < "$CALLS"
  [ "${requests[0]}" = 'hyprctl clients -j' ]
  [ "${requests[1]}" = 'hyprctl --batch dispatch hl.dsp.window.close({ window = "address:0xabc" }) ; dispatch hl.dsp.window.close({ window = "address:0xdef" })' ]
  [ "${requests[2]}" = 'hyprctl dispatch hl.dsp.focus({ workspace = 1 })' ]
}

@test "pop out floats, sizes, centers, pins, raises and tags; the second press retiles" {
  export WINDOW_JSON='{"address":"0xabc","monitor":1,"pinned":false}'
  export MONITORS_JSON='[{"id":1,"width":1920,"height":1080,"scale":1,"transform":0,"reserved":[0,26,0,0]}]'
  run bash "$provider/window-pop"
  [ "$status" -eq 0 ]
  grep -E 'float.*"set".*resize.*x = 1300, y = 900.*center.*pin.*alter_zorder.*"top".*tag.*"\+pop"' "$CALLS"
  : > "$CALLS"
  export WINDOW_JSON='{"address":"0xabc","pinned":true}'
  run bash "$provider/window-pop"
  [ "$status" -eq 0 ]
  grep -E 'pin.*float.*"unset".*tag.*"-pop"' "$CALLS"
  ! grep -q 'monitors\|resize\|center\|alter_zorder' "$CALLS"
}

@test "pop out stays inside the window monitor's scaled and reserved area" {
  export WINDOW_JSON='{"address":"0xabc","monitor":1}'
  export MONITORS_JSON='[{"id":0,"focused":true,"width":1920,"height":1080,"scale":1,"transform":0,"reserved":[0,0,0,0]},{"id":1,"width":1920,"height":1080,"scale":1.6,"transform":0,"reserved":[0,26,0,0]}]'
  run bash "$provider/window-pop"
  [ "$status" -eq 0 ]
  grep -F 'resize({ window = "address:0xabc", x = 1184, y = 633 })' "$CALLS"

  : > "$CALLS"
  export MONITORS_JSON='[{"id":1,"width":1920,"height":1080,"scale":1.6,"transform":1,"reserved":[12,26,8,10]}]'
  run bash "$provider/window-pop"
  [ "$status" -eq 0 ]
  grep -F 'resize({ window = "address:0xabc", x = 639, y = 900 })' "$CALLS"

  : > "$CALLS"
  export MONITORS_JSON='[]'
  run bash "$provider/window-pop"
  [ "$status" -ne 0 ]
  ! grep -q -- '--batch' "$CALLS"
}

@test "tiled fullscreen changes the client state while keeping internal state zero" {
  for transition in 0:2 2:0; do
    export WINDOW_JSON="{\"address\":\"0xabc\",\"fullscreenClient\":${transition%:*}}"
    run bash "$provider/window-tiled-fullscreen"
    [ "$status" -eq 0 ]
    grep -Fx "hyprctl dispatch hl.dsp.window.fullscreen_state({ window = \"address:0xabc\", internal = 0, client = ${transition#*:} })" "$CALLS"
  done
}

@test "transparency tags an opaque window and otherwise toggles the opaque override" {
  export WINDOW_JSON='{"address":"0xabc"}' OPACITY=1
  run bash "$provider/window-transparency"
  [ "$status" -eq 0 ]
  grep -F 'tag = "+transparent"' "$CALLS"
  grep -F 'prop = "opaque", value = "false"' "$CALLS"
  : > "$CALLS"
  export OPACITY=0.985
  run bash "$provider/window-transparency"
  [ "$status" -eq 0 ]
  grep -F 'prop = "opaque", value = "toggle"' "$CALLS"
  ! grep -q 'tag =' "$CALLS"
}

@test "focused-window helpers are no-ops when there is no active window" {
  export WINDOW_JSON='{}'
  for helper in window-pop window-tiled-fullscreen window-transparency; do
    : > "$CALLS"
    run bash "$provider/$helper"
    [ "$status" -eq 0 ]
    [ "$(<"$CALLS")" = 'hyprctl activewindow -j' ]
  done
}
