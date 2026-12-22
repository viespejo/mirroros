#!/usr/bin/env bats
# The input controller that patch 0007 ships, run against a fake Hyprland API (ADR 0050).
load ../../support

setup() {
  command -v lua > /dev/null 2>&1 || skip 'lua is not installed'
  local patch="$CFG_SOURCE_ROOT/capabilities/desktop/recording/reel/0007-compositor-input-telemetry.patch"
  controller="$BATS_TEST_TMPDIR/controller.lua"
  awk '/^\+\+\+ / { inside = $2 == "b/recorder/internal/inputsource/controller.lua"; next }
    /^--- / { inside = 0 } inside && /^\+/ { print substr($0, 2) }' "$patch" > "$controller"
  [ -s "$controller" ]
  export REEL_INPUT_FILE="$BATS_TEST_TMPDIR/session.input"
  install -m 600 /dev/null "$REEL_INPUT_FILE"
  cat > "$BATS_TEST_TMPDIR/hyprland.lua" <<'LUA'
binds, bind_options, listener, timers, live = {}, {}, nil, {}, 0
cursor = { x = 10.5, y = 20.75 }
local function handle()
  live = live + 1
  return { remove = function() live = live - 1 end }
end
hl = {
  bind = function(chord, callback, options)
    binds[chord .. (options.release and " up" or " down")] = callback
    bind_options[#bind_options + 1] = options
    return handle()
  end,
  on = function(event, callback)
    if fail_listener then error("no such event") end
    assert(event == "input.keyboard.key")
    listener = callback
    return handle()
  end,
  timer = function(callback, options)
    assert(options.type == "oneshot" and options.timeout == 20000)
    timers[#timers + 1] = callback
  end,
  get_cursor_pos = function() return cursor end,
}
reel_input_path, reel_input_lease_ms = os.getenv("REEL_INPUT_FILE"), 20000
function press(code) listener(code + 8, 0, 1) end
function release(code) listener(code + 8, 0, 0) end
function tap(code) press(code); release(code) end
function install() dofile(os.getenv("REEL_CONTROLLER")) end
function written()
  local file = assert(io.open(reel_input_path))
  local text = file:read("a")
  file:close()
  return text
end
function expect(want)
  local got = written()
  assert(got == want, "got:\n" .. got .. "want:\n" .. want)
end
LUA
  export REEL_CONTROLLER="$controller"
}

run_case() { cat "$BATS_TEST_TMPDIR/hyprland.lua" - | lua -; }

@test "text typed without Ctrl, Alt or Super is never written" {
  run_case <<'LUA'
install()
for code = 1, 255 do
  -- Every key alone, with Shift, and with AltGr, except the modifiers that make shortcuts.
  if not ({ [29] = 1, [97] = 1, [56] = 1, [125] = 1, [126] = 1 })[code] then
    tap(code)
    press(42); tap(code); release(42)
    press(100); tap(code); release(100)
  end
end
expect("reset\n")
-- Text typed after a shortcut is dropped again, even when its keys overlap.
press(29); press(46); release(29); press(30); release(46); release(30)
expect("reset\nkey 29 down -\nkey 46 down -\nkey 29 up\nkey 46 up\n")
LUA
}

@test "shortcuts are written with Shift, and repeats are ignored" {
  run_case <<'LUA'
install()
press(125); press(42); press(28); listener(28 + 8, 0, 2); release(28); release(42); tap(33); release(125)
expect("reset\nkey 125 down -\nkey 28 down shift\nkey 28 up\nkey 33 down -\nkey 33 up\nkey 125 up\n")
LUA
}

@test "buttons are written with the cursor position and never consumed" {
  run_case <<'LUA'
install()
binds["mouse:272 down"](); binds["mouse:272 up"]()
cursor = nil
binds["mouse:273 down"](); binds["mouse:274 up"]()
expect("reset\nbutton left down 10 20\nbutton left up 10 20\nbutton right down - -\nbutton middle up - -\n")
assert(#bind_options == 6)
for _, options in ipairs(bind_options) do
  assert(options.non_consuming and options.transparent and options.ignore_mods and options.dont_inhibit)
end
LUA
}

@test "stopping or installing again leaves no earlier controller" {
  run_case <<'LUA'
install(); assert(live == 7)
install(); assert(live == 7, live)
reel_input_stop()
assert(live == 0 and reel_input_stop == nil and reel_input_renew == nil)
expect("reset\nreset\n")
LUA
}

@test "the controller expires unless Reel renews it" {
  run_case <<'LUA'
install()
reel_input_renew()
timers[1](); assert(live == 7, "a renewed lease expired")
timers[2](); assert(live == 0 and reel_input_stop == nil, "the last lease did not expire")
-- An old lease must not stop a newer controller.
install(); timers[2](); timers[1](); assert(live == 7)
LUA
}

@test "a failed installation cleans up, and a missing file is never created" {
  run_case <<'LUA'
fail_listener = true
assert(not pcall(install))
assert(live == 0 and reel_input_stop == nil)
expect("")
os.remove(reel_input_path)
assert(not pcall(install))
assert(io.open(reel_input_path) == nil and live == 0)
LUA
}

@test "the runtime file stays private" {
  run_case <<'LUA'
install(); press(29); tap(46); release(29); reel_input_stop()
LUA
  [ "$(stat -c %a "$REEL_INPUT_FILE")" = 600 ]
}
