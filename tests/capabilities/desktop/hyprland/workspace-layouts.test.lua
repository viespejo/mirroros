local provider = "capabilities/desktop/compositor/providers/hyprland/"
local runtime = os.tmpname()
os.remove(runtime)
assert(os.execute("mkdir -p '" .. runtime .. "/mirroros/workspace-layouts'"))
local dir = runtime .. "/mirroros/workspace-layouts/"
local getenv = os.getenv
os.getenv = function(key)
  if key == "XDG_RUNTIME_DIR" then return runtime end
  return getenv(key)
end

local rules = {}
hl = { workspace_rule = function(rule) rules[rule.workspace] = rule.layout end }

local function record(id, contents)
  local file = assert(io.open(dir .. id .. ".lua", "w"))
  file:write(contents)
  file:close()
end

local function state(id, mode)
  return ('MirrorOSLayouts.workspace_mode({ workspace = "%s", mode = "%s" })\n'):format(id, mode)
end

local ok, failure = pcall(function()
  dofile(provider .. "workspace-layouts.lua")
  assert(next(rules) == nil)

  record(1, state(1, "scrolling"))
  record(2, state(2, "master"))
  record(3, state(3, "monocle"))
  record(4, state(4, "floating"))
  record(5, state(5, "scrolling") .. 'error("broken state")')
  record(6, "not Lua!")
  record(7, state(8, "master"))
  record("-1", state(1, "dwindle"))

  for _ = 1, 2 do
    rules = {}
    dofile(provider .. "workspace-layouts.lua")
    assert(rules["1"] == "scrolling" and rules["2"] == "master" and rules["3"] == "monocle")
    for id = 4, 8 do assert(rules[tostring(id)] == nil) end
  end

  local apply = MirrorOSLayouts.workspace_mode
  apply({ workspace = 2, mode = "dwindle" })
  assert(rules["2"] == "dwindle")
  for _, invalid in ipairs({ "special:foo", "-1", 0, 1.5, "1e2" }) do
    assert(not pcall(apply, { workspace = invalid, mode = "master" }))
  end
  assert(not pcall(apply, { workspace = 2, mode = "unknown" }))
  assert(rules["2"] == "dwindle")

  os.remove(dir .. "1.lua")
  rules = {}
  dofile(provider .. "workspace-layouts.lua")
  assert(rules["1"] == nil)
end)

os.getenv = getenv
os.execute("rm -rf -- '" .. runtime .. "'")
assert(ok, failure)
print("Workspace layout validation and restore passed")
