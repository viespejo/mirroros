-- managed by MirrorOS configure
-- Story 4.3 and 4.8 window, workspace and terminal bindings. Loaded by the
-- managed hyprland.lua with dofile after shell-bindings.lua, whose MirrorOSKeys helper and registry it uses.
--
-- Tiling bindings follow Omarchy default/hypr/bindings/tiling.lua (2ddeb691a, MIT); see UPSTREAM.md for
-- additional sources, retained MirrorOS chords and exclusions. No Omarchy scripts or workspace helpers are used.
--
-- Verification levels: [S] shape used by the packaged /usr/share/hypr/hyprland.lua;
-- [O] used by Omarchy at the pin; [N] dispatcher name in the stubs only.
assert(type(MirrorOSKeys) == "table" and MirrorOSKeys.bind, "load shell-bindings.lua first")

local dsp = hl.dsp
local bind = MirrorOSKeys.bind
local not_launchable = { launchable = false }
-- Per direction: dispatcher argument, id suffix, descriptions and floating move delta.
local directions = {
  LEFT = { dir = "l", name = "left", focus = "left", swap = "to the left", group = "left", x = -32, y = 0 },
  RIGHT = { dir = "r", name = "right", focus = "right", swap = "to the right", group = "right", x = 32, y = 0 },
  UP = { dir = "u", name = "up", focus = "above", swap = "up", group = "top", x = 0, y = -32 },
  DOWN = { dir = "d", name = "down", focus = "below", swap = "down", group = "bottom", x = 0, y = 32 },
}

-- Windows.
bind("window.close", "SUPER + W", "Close window", dsp.window.close()) -- [S]
bind("window.close-q", "SUPER + Q", "Close window", dsp.window.close()) -- [S]
bind("window.pseudo", "SUPER + P", "Pseudo window", dsp.window.pseudo()) -- [S]
bind("window.float", "SUPER + T", "Toggle window floating/tiling", dsp.window.float({ action = "toggle" })) -- [S]
bind("window.fullscreen", "SUPER + F", "Full screen", dsp.window.fullscreen({ mode = "fullscreen" })) -- [O]
bind("window.maximize", "SUPER + ALT + F", "Full width", dsp.window.fullscreen({ mode = "maximized" })) -- [O]

local function compositor_command(name)
  return dsp.exec_cmd("/usr/share/mirroros/compositor/" .. name)
end
bind("window.close-all", "CTRL + ALT + DELETE", "Close all windows", compositor_command("window-close-all"))
bind("window.pop", "SUPER + O", "Pop window out (float and pin)", compositor_command("window-pop"))
bind("window.tiled-fullscreen", "SUPER + CTRL + F", "Tiled full screen", compositor_command("window-tiled-fullscreen"))
bind("window.transparency", "SUPER + BACKSPACE", "Toggle window transparency", compositor_command("window-transparency"))
bind("desktop.bar", "SUPER + ALT + SPACE", "Toggle the bar", compositor_command("desktop-toggle bar"))
bind("desktop.gaps", "SUPER + SHIFT + BACKSPACE", "Toggle window gaps", compositor_command("desktop-toggle gaps"))
bind("desktop.distraction-free", "SUPER + CTRL + ALT + F", "Toggle a distraction-free desktop", compositor_command("desktop-toggle desktop"))

-- Focus, swap and monitors by direction (tiling.lua:17-20, 40-53).
for key, d in pairs(directions) do
  bind("focus." .. d.name, "SUPER + " .. key, "Focus on " .. d.focus .. " window", dsp.focus({ direction = d.dir })) -- [O]
  bind("window.swap-" .. d.name, "SUPER + SHIFT + " .. key, "Move or swap window " .. d.swap, function()
    local window = hl.get_active_window()
    if window and window.floating then
      hl.dispatch(dsp.window.move({ x = d.x, y = d.y, relative = true }))
    else
      hl.dispatch(dsp.window.swap({ direction = d.dir }))
    end
  end)
  bind("workspace.to-monitor-" .. d.name, "SUPER + SHIFT + ALT + " .. key, "Move workspace to " .. d.name .. " monitor",
    dsp.workspace.move({ monitor = d.dir })) -- [N] direction as monitor selector (Omarchy resolves a monitor name)
  bind("window.to-monitor-" .. d.name, "SUPER + SHIFT + CTRL + " .. key, "Move window to " .. d.name .. " monitor",
    dsp.window.move({ monitor = d.dir })) -- [N] direction as monitor selector (Omarchy resolves a monitor name)
  bind("group.move-into-" .. d.name, "SUPER + ALT + " .. key, "Move window to group on " .. d.group,
    dsp.window.move({ into_group = d.dir })) -- [O]
end

-- Workspaces 1-10, global (tiling.lua:23-27 keys; native dispatchers).
for workspace = 1, 10 do
  local key = "code:" .. tostring(workspace + 9)
  bind("workspace." .. workspace, "SUPER + " .. key, "Switch to workspace " .. workspace,
    dsp.focus({ workspace = workspace })) -- [S]
  bind("workspace.move-" .. workspace, "SUPER + SHIFT + " .. key, "Move window to workspace " .. workspace,
    dsp.window.move({ workspace = workspace })) -- [S]
  bind("workspace.move-silent-" .. workspace, "SUPER + SHIFT + ALT + " .. key,
    "Move window silently to workspace " .. workspace, dsp.window.move({ workspace = workspace, follow = false })) -- [O]
end

-- Back-and-forth (MirrorOS choice on Omarchy's SUPER+Tab) and workspace scrolling (tiling.lua:78-79).
bind("workspace.previous", "SUPER + TAB", "Former workspace", dsp.focus({ workspace = "previous" })) -- [N] "previous"
bind("workspace.scroll-next", "SUPER + mouse_up", "Scroll active workspace forward",
  dsp.focus({ workspace = "m+1" }), not_launchable) -- [O]
bind("workspace.scroll-prev", "SUPER + mouse_down", "Scroll active workspace backward",
  dsp.focus({ workspace = "m-1" }), not_launchable) -- [O]

bind("workspace.monitor-prev", "SUPER + Next", "Previous workspace on monitor", dsp.focus({ workspace = "m-1" }))
bind("workspace.monitor-next", "SUPER + Prior", "Next workspace on monitor", dsp.focus({ workspace = "m+1" }))

bind("workspace.cycle-layout", "SUPER + L", "Cycle current workspace layout",
  dsp.exec_cmd("/usr/share/mirroros/compositor/workspace-layout"))
bind("workspace.cycle-layout-prev", "SUPER + SHIFT + L", "Cycle current workspace layout backward",
  dsp.exec_cmd("/usr/share/mirroros/compositor/workspace-layout --reverse"))
bind("window.promote", "SUPER + M", "Promote focused window (layout-dependent)",
  dsp.exec_cmd("/usr/share/mirroros/compositor/window-promote"))

-- Layout-specific messages are only sent to a matching active layout.
local function layout_message(layout, message)
  return function()
    local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
    if workspace and workspace.tiled_layout == layout then hl.dispatch(dsp.layout(message)) end
  end
end

bind("window.split", "SUPER + J", "Toggle window split", layout_message("dwindle", "togglesplit")) -- [S]
bind("scrolling.width-next", "SUPER + R", "Next scrolling column width", layout_message("scrolling", "colresize +conf"))
bind("scrolling.width-prev", "SUPER + SHIFT + R", "Previous scrolling column width", layout_message("scrolling", "colresize -conf"))
bind("scrolling.column-left", "SUPER + code:34", "Consume or expel window to the left (scrolling)",
  layout_message("scrolling", "consume_or_expel prev"))
bind("scrolling.column-right", "SUPER + code:35", "Consume or expel window to the right (scrolling)",
  layout_message("scrolling", "consume_or_expel next"))
bind("master.orientation", "SUPER + SHIFT + M", "Cycle master orientation", layout_message("master", "orientationnext"))

-- Scratchpad and dropdown console.
bind("scratchpad.toggle", "SUPER + S", "Toggle scratchpad", dsp.workspace.toggle_special("scratchpad")) -- [O]
bind("scratchpad.move", "SUPER + ALT + S", "Move window to scratchpad",
  dsp.window.move({ workspace = "special:scratchpad", follow = false })) -- [O]
bind("qconsole.toggle", "SUPER + code:49", "Toggle dropdown terminal console (key above Tab)", dsp.workspace.toggle_special("qconsole"))
bind("qconsole.move", "SUPER + SHIFT + code:49", "Move window to dropdown terminal console (key above Tab)",
  dsp.window.move({ workspace = "special:qconsole", follow = false }))

-- Resize with minus (code:20) and equal (code:21) (tiling.lua:63-76).
local resize_steps = {
  { mods = "SUPER", id = "", label = "", step = 100 },
  { mods = "SUPER + ALT", id = "-little", label = " a little", step = 25 },
  { mods = "SUPER + CTRL", id = "-lot", label = " a lot", step = 300 },
}
for _, s in ipairs(resize_steps) do
  bind("resize.expand-left" .. s.id, s.mods .. " + code:20", "Expand window left" .. s.label,
    dsp.window.resize({ x = -s.step, y = 0, relative = true })) -- [O]
  bind("resize.shrink-left" .. s.id, s.mods .. " + code:21", "Shrink window left" .. s.label,
    dsp.window.resize({ x = s.step, y = 0, relative = true })) -- [O]
  bind("resize.shrink-up" .. s.id, s.mods .. " + SHIFT + code:20", "Shrink window up" .. s.label,
    dsp.window.resize({ x = 0, y = -s.step, relative = true })) -- [O]
  bind("resize.expand-down" .. s.id, s.mods .. " + SHIFT + code:21", "Expand window down" .. s.label,
    dsp.window.resize({ x = 0, y = s.step, relative = true })) -- [O]
end

-- Mouse move and resize (tiling.lua:81-82).
bind("mouse.move", "SUPER + mouse:272", "Move window", dsp.window.drag(), { mouse = true, launchable = false }) -- [S]
bind("mouse.resize", "SUPER + mouse:273", "Resize window", dsp.window.resize(), { mouse = true, launchable = false }) -- [S]

-- Groups (tiling.lua:84-103).
bind("group.toggle", "SUPER + G", "Toggle window grouping", dsp.group.toggle()) -- [O]
bind("group.move-out", "SUPER + ALT + G", "Move active window out of group", dsp.window.move({ out_of_group = true })) -- [O]
bind("group.next", "SUPER + ALT + TAB", "Next window in group", dsp.group.next()) -- [O]
bind("group.prev", "SUPER + ALT + SHIFT + TAB", "Previous window in group", dsp.group.prev()) -- [O]
bind("group.focus-left", "SUPER + CTRL + LEFT", "Move grouped window focus left", dsp.group.prev()) -- [O]
bind("group.focus-right", "SUPER + CTRL + RIGHT", "Move grouped window focus right", dsp.group.next()) -- [O]
bind("group.scroll-next", "SUPER + ALT + mouse_down", "Next window in group", dsp.group.next(), not_launchable) -- [O]
bind("group.scroll-prev", "SUPER + ALT + mouse_up", "Previous window in group", dsp.group.prev(), not_launchable) -- [O]
for index = 1, 5 do
  bind("group.window-" .. index, "SUPER + ALT + code:" .. tostring(index + 9), "Switch to group window " .. index,
    dsp.group.active({ index = index })) -- [O]
end

-- Window cycling and monitor focus without SUPER. Each chord uses one registered Lua function.
-- Monocle's tiled cycle selects the visible tile without changing the stack order.
local function cycle_monocle(next)
  local window = hl.get_active_window()
  if not window or window.floating or not window.workspace or window.workspace.tiled_layout ~= "monocle" then return false end
  hl.dispatch(dsp.window.cycle_next({ next = next, tiled = true }))
  return true
end

-- When going backwards, lower the window being left so raising the destination cannot reorder the cycle.
bind("window.cycle-next", "ALT + TAB", "Focus on next window", function()
  if cycle_monocle(true) then return end
  hl.dispatch(dsp.window.cycle_next())
  hl.dispatch(dsp.window.bring_to_top())
end) -- [O] dispatchers, MirrorOS function wrapper
bind("window.cycle-prev", "ALT + SHIFT + TAB", "Focus on previous window", function()
  if cycle_monocle(false) then return end
  hl.dispatch(dsp.window.alter_zorder({ mode = "bottom" }))
  hl.dispatch(dsp.window.cycle_next({ next = false }))
end) -- [O] dispatchers, MirrorOS function wrapper
bind("monitor.focus-next", "CTRL + ALT + TAB", "Focus on next monitor", dsp.focus({ monitor = "+1" })) -- [O]
bind("monitor.focus-prev", "CTRL + ALT + SHIFT + TAB", "Focus on previous monitor", dsp.focus({ monitor = "-1" })) -- [O]

-- Cursor zoom (utilities.lua:121-128).
bind("cursor.zoom-in", "SUPER + CTRL + Z", "Zoom in", function()
  local zoom = hl.get_config("cursor.zoom_factor") or 1
  hl.config({ cursor = { zoom_factor = zoom + 1 } })
end) -- [O]
bind("cursor.zoom-reset", "SUPER + CTRL + ALT + Z", "Reset zoom", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end) -- [O]

-- Recording. The CTRL + ALT chords are globally reserved. Physical keys and
-- hold semantics follow Reel bin/reel-binds.lua (0d8ed4d, MIT).
bind("recording.toggle", "ALT + PRINT", "Start or stop screen recording", dsp.exec_cmd("mirroros-launch -- reel toggle"))
bind("recording.pause", "SUPER + ALT + O", "Pause or resume screen recording", dsp.exec_cmd("reel toggle-pause"))
bind("recording.replay-save", "SUPER + ALT + R", "Save recording replay", dsp.exec_cmd("mirroros-launch -- reel replay save"))
bind("recording.zoom-in", "CTRL + ALT + code:21", "Zoom recording in", dsp.exec_cmd("reel zoom-in"))
bind("recording.zoom-out", "CTRL + ALT + code:20", "Zoom recording out", dsp.exec_cmd("reel zoom-out"))
bind("recording.zoom-reset", "CTRL + ALT + code:19", "Reset recording zoom", dsp.exec_cmd("reel zoom-reset"))
bind("recording.zoom-toggle", "CTRL + ALT + code:17", "Toggle recording zoom", dsp.exec_cmd("reel zoom-toggle"))
bind("recording.zoom-scroll-in", "CTRL + ALT + mouse_up", "Scroll to zoom recording in",
  dsp.exec_cmd("reel zoom-in --step 0.15"), not_launchable)
bind("recording.zoom-scroll-out", "CTRL + ALT + mouse_down", "Scroll to zoom recording out",
  dsp.exec_cmd("reel zoom-out --step 0.15"), not_launchable)

-- Keep the stop callback across config reloads, not in an on-disk config.
if MirrorOSStopRecordingPan then MirrorOSStopRecordingPan() end
local active_pan
local function stop_recording_pan()
  if not active_pan then return end
  active_pan = nil
  hl.dispatch(dsp.exec_cmd("reel zoom-pan --stop"))
end
MirrorOSStopRecordingPan = stop_recording_pan

local function recording_pan(id, keys, description, command)
  bind(id, keys, description, function()
    active_pan = id
    hl.dispatch(dsp.exec_cmd(command))
  end, not_launchable)
  bind(id .. "-release", keys, "Release: " .. description, function()
    if active_pan == id then stop_recording_pan() end
  end, { release = true, transparent = true, ignore_mods = true, non_consuming = true, launchable = false })
end

for _, direction in ipairs({ { "left", 113 }, { "right", 114 }, { "up", 111 }, { "down", 116 } }) do
  local name, code = direction[1], direction[2]
  local id = "recording.pan-" .. name
  local description = "Pan recording " .. name
  local command = "reel zoom-pan " .. name .. " --hold"
  recording_pan(id, "CTRL + ALT + code:" .. code, description, command)
  recording_pan(id .. "-fast", "CTRL + ALT + SHIFT + code:" .. code, description .. " fast", command .. " --fast")
end

-- Terminal (applications.lua:2; previously the only terminal binding of the managed hyprland.lua).
bind("terminal.open", "SUPER + RETURN", "Terminal", dsp.exec_cmd("mirroros-launch -- foot"))

-- Terminal with tmux (applications.lua:12; Omarchy bin/omarchy-launch-terminal-tmux command).
bind("terminal.tmux", "SUPER + ALT + RETURN", "Tmux",
  dsp.exec_cmd("mirroros-launch -- foot bash -c 'tmux attach || tmux new -s Work'"))

-- File manager (applications.lua:4-5 at origin/quattro 2d33fd59; Story 4.5 DEC-015). Strata; the cwd variant runs the
-- owned files-cwd command, adapted from Omarchy bin/omarchy-cmd-terminal-cwd.
bind("files.open", "SUPER + SHIFT + F", "File manager", dsp.exec_cmd("mirroros-launch -- strata"))
bind("files.cwd", "SUPER + ALT + SHIFT + F", "File manager (cwd)",
  dsp.exec_cmd("/usr/share/mirroros/files/files-cwd"))

-- Browser (Story 4.5 DEC-012/DEC-013). Both normal chords share the provider-neutral launcher.
bind("browser.open", "SUPER + SHIFT + B", "Open browser",
  dsp.exec_cmd("/usr/share/mirroros/browser/browser-open"))
bind("browser.open-return", "SUPER + SHIFT + RETURN", "Open browser",
  dsp.exec_cmd("/usr/share/mirroros/browser/browser-open"))
bind("browser.private", "SUPER + SHIFT + ALT + B", "Open private browser window",
  dsp.exec_cmd("/usr/share/mirroros/browser/browser-open --private"))

-- Music (Story 4.9). Look up the mapped Foot window on each invocation.
bind("music.open", "SUPER + SHIFT + ALT + M", "Music", function()
  local window = hl.get_windows({ class = "mirroros-cliamp" })[1]
  if window then
    hl.dispatch(dsp.focus({ window = window }))
  else
    hl.dispatch(dsp.exec_cmd("mirroros-launch -- foot --app-id=mirroros-cliamp -e cliamp"))
  end
end)

-- btop (Story 4.9; utilities.lua:131). The shell menu and the resource panel run the same command.
bind("btop.open", "SUPER + SHIFT + T", "btop", compositor_command("monitor-open"))

if not MirrorOSKeys.staged then MirrorOSKeys.export() end
