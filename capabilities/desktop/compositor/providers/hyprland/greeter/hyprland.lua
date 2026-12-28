-- managed by MirrorOS configure
dofile("/usr/share/mirroros/hypr/monitors.lua")
hl.config({
    input = { kb_layout = require("/usr/share/mirroros/hypr/layouts.lua"), kb_options = "compose:ralt" },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
    },
    animations = { enabled = false },
    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- Layout switching as in the session (ADR 0015); the helper records the active layout for the SDDM theme.
local indicator = "/usr/share/mirroros/sddm/layout-indicator"
hl.bind("SUPER + I", hl.dsp.exec_cmd(indicator .. " next"))
hl.bind("SUPER + SHIFT + I", hl.dsp.exec_cmd(indicator .. " prev"))
hl.on("hyprland.start", function()
    hl.exec_cmd(indicator .. " current")
end)

-- Keep one greeter output: SDDM opens a login window per screen and the last one takes the keyboard focus, even on a
-- monitor that is switched off. The laptop panel is preferred unless its lid is closed.
local scales = {}

local function internal(m)
    return m.name:match("^eDP%-") or m.name:match("^LVDS%-") or m.name:match("^DSI%-")
end

local function lid_closed()
    -- Hyprland reaps child processes, so only the output is usable, never the exit status.
    local probe = io.popen("/usr/share/mirroros/hardware/lid-closed 2>/dev/null && echo closed", "r")
    local answer = probe and probe:read("l")
    if probe then probe:close() end
    return answer == "closed"
end

local function single_screen()
    local panel, external
    local monitors = hl.get_monitors({ all = true })
    for _, m in ipairs(monitors) do
        if m.name ~= "FALLBACK" then
            if m.enabled then scales[m.name] = m.scale end
            if internal(m) then panel = panel or m else external = external or m end
        end
    end
    local keep = panel
    if not panel or (external and lid_closed()) then keep = external end
    if not keep then return end
    -- Enable first; "monitor.added" then turns the others off, so a screen is always on.
    if not keep.enabled then
        hl.monitor({
            output = keep.name,
            disabled = false,
            mode = "preferred",
            position = "auto",
            scale = scales[keep.name] or 1,
        })
        return
    end
    for _, m in ipairs(monitors) do
        if m.name ~= keep.name and m.enabled and m.name ~= "FALLBACK" then
            hl.monitor({ output = m.name, disabled = true })
        end
    end
end

hl.on("hyprland.start", single_screen)
hl.on("monitor.added", single_screen)
hl.on("monitor.removed", single_screen)
hl.bind("switch:on:Lid Switch", single_screen, { locked = true })
hl.bind("switch:off:Lid Switch", single_screen, { locked = true })
