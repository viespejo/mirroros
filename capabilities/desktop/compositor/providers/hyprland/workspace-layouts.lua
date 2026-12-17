-- managed by MirrorOS configure
-- Restore per-workspace layouts for this session.
local modes = { dwindle = true, scrolling = true, master = true, monocle = true }
local restoring

local function workspace_mode(spec)
  assert(type(spec) == "table" and modes[spec.mode], "invalid workspace layout")
  local workspace = tostring(spec.workspace)
  assert(workspace:match("^[1-9][0-9]*$"), "invalid workspace id")
  if restoring then
    assert(workspace == restoring.workspace and not restoring.mode, "invalid workspace layout record")
    restoring.mode = spec.mode
  else
    hl.workspace_rule({ workspace = workspace, layout = spec.mode })
  end
end

MirrorOSLayouts = { workspace_mode = workspace_mode }

local runtime = os.getenv("XDG_RUNTIME_DIR")
if not runtime or runtime == "" then return end
local dir = runtime .. "/mirroros/workspace-layouts"
local quoted = "'" .. dir:gsub("'", "'\\''") .. "'"
local files = io.popen("find " .. quoted .. " -maxdepth 1 -type f -name '*.lua' -printf '%f\\n' 2>/dev/null")
if not files then return end
for name in files:lines() do
  local workspace = name:match("^([1-9][0-9]*)%.lua$")
  if workspace then
    -- Defer the rule until the whole file has run successfully.
    restoring = { workspace = workspace }
    local ok = pcall(dofile, dir .. "/" .. name)
    local mode = restoring.mode
    restoring = nil
    if ok and mode then
      pcall(workspace_mode, { workspace = workspace, mode = mode })
    end
  end
end
files:close()
