-- Prototype only: plan 01-05 track 9 (ADR 0050). Checks the filter against a fake Hyprland API.
-- Usage: XDG_RUNTIME_DIR=$(mktemp -d) lua selftest.lua
local binds, on, removed = {}, nil, 0
local function handle() return { remove = function() removed = removed + 1 end } end
hl = {
  bind = function(k, f, o) binds[k .. (o.release and "-r" or "")] = f; assert(o.non_consuming); return handle() end,
  on = function(_, f) on = f; return handle() end,
  timer = function() end, get_cursor_pos = function() return { x = 10.5, y = 20 } end,
}
dofile((arg[0]:match("^(.*/)") or "./") .. "controller.lua")
local function key(c, s) on(c + 8, 0, s) end
local function tap(c) key(c, 1); key(c, 0) end
tap(30); key(42, 1); tap(31); key(42, 0); key(100, 1); tap(32); key(100, 0) -- a, Shift+s, AltGr+d
key(29, 1); tap(46); key(29, 0); tap(47)                                 -- Ctrl+c, then v
key(125, 1); key(33, 1); key(125, 0); key(33, 0); tap(34)                 -- Super released first
key(125, 1); key(54, 1); tap(28); key(54, 0); key(125, 0)                 -- Super+Shift+Enter
key(29, 1); binds["mouse:274"](); key(29, 0)                             -- Ctrl+middle click
binds["mouse:272"](); binds["mouse:272-r"]();
ReelInputTrialStop()
local f = io.open(os.getenv("XDG_RUNTIME_DIR") .. "/reel-input-trial.log"); local text = f:read("a"); f:close()
local want = "started\nkey 46 down ctrl\nkey 46 up\nkey 33 down super\nkey 33 up\nkey 28 down shift+super\nkey 28 up\n" ..
  "pointer middle-down 10 20 ctrl\npointer left-down 10 20 -\n" ..
  "pointer left-up 10 20 -\ndropped 6\nstopped\n"
assert(text == want, text); assert(removed == 7); print("selftest ok")
