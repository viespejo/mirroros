-- managed by MirrorOS configure
-- Adapted from Omarchy default/hypr/qconsole.lua (2ddeb691a, MIT); see UPSTREAM.md.
local console = "special:qconsole"
local share = 0.65

-- A console created by moving a window into it is not empty. Otherwise launch
-- on demand and explicitly route the process to the special workspace.
hl.on("workspace.created", function(ws)
  if ws and ws.name == console and ws.is_empty then
    hl.exec_cmd("mirroros-launch -- foot tmux new-session -A -s qconsole", { workspace = console .. " silent" })
  end
end)

hl.config({ decoration = { dim_special = 0.6 } })

local below
local function cover(bottom)
  if below == bottom then return false end
  below = bottom
  hl.workspace_rule({
    workspace = console,
    gaps_in = 0,
    gaps_out = { top = 0, right = 0, bottom = bottom, left = 0 },
    no_border = true,
  })
  return true
end

local function fit(monitor)
  if not monitor or not monitor.scale or monitor.scale <= 0 then return false end

  -- Monitor dimensions are physical pixels; reserved edges and gaps are logical.
  local height = monitor.transform % 2 == 1 and monitor.width or monitor.height
  local reserved = monitor.reserved
  height = math.max(0, height / monitor.scale - reserved.top - reserved.bottom)
  local tall = math.floor(height * share)
  return cover(math.floor(height - tall))
end

-- Keep the geometry of the output the console is on, even if the pointer
-- focuses another monitor while it is showing.
local function console_monitor()
  local ws = hl.get_workspace(console)
  local monitor = ws and ws.visible and ws.monitor
  if monitor and monitor.scale and monitor.scale > 0 then return monitor end
  return hl.get_active_monitor()
end

local function refit(monitor)
  if fit(monitor or console_monitor()) then hl.exec_scheduled_prop_refresh_immediately() end
end

cover(0)
fit(console_monitor())

hl.on("monitor.layout_changed", function() refit() end)
hl.on("monitor.focused", function() refit() end)

local function moved(ws, monitor)
  if ws and ws.name == console then refit(monitor) end
end
hl.on("workspace.special_active", moved)
hl.on("workspace.move_to_monitor", moved)
