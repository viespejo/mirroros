-- managed by MirrorOS configure
-- MirrorOS Hyprland provider defaults.
hl.env("GDK_SCALE", "1")
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
dofile("/usr/share/mirroros/hypr/monitors.lua")
local borders = { active_border = "rgba(509475ff)", inactive_border = "rgba(595959aa)" }
local runtime_ok, runtime = pcall(dofile, "/usr/share/mirroros/hypr/theme-runtime.lua")
if runtime_ok and type(runtime) == "function" then
    local theme_ok, theme = pcall(runtime)
    if theme_ok and theme then borders = theme
    elseif not theme_ok then print("Cannot load Hyprland theme; using provider defaults") end
else
    print("Cannot load Hyprland theme runtime; using provider defaults")
end
local gaps_in, gaps_out = 5, 10
local runtime_dir, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
if runtime_dir and runtime_dir ~= "" and instance and instance ~= "" then
    local ok, saved_instance = pcall(dofile, runtime_dir .. "/mirroros/toggles/gaps.lua")
    if ok and saved_instance == instance then gaps_in, gaps_out = 0, 0 end
end
hl.config({
    input = { kb_layout = require("/usr/share/mirroros/hypr/layouts.lua"), kb_options = "compose:ralt", repeat_delay = 230, repeat_rate = 62 },
    cursor = { hide_on_key_press = true, warp_on_change_workspace = 1, sync_gsettings_theme = false },
    ecosystem = { no_update_news = true, no_donation_nag = true },
    dwindle = { preserve_split = true, force_split = 2 },
    scrolling = { column_width = 0.49 },
    -- Unlike Omarchy, new windows join the stack instead of replacing its main window.
    master = { new_status = "slave" },
    general = {
        layout = "dwindle", gaps_in = gaps_in, gaps_out = gaps_out, border_size = 2, col = borders,
        resize_on_border = true, extend_border_grab_area = 8, hover_icon_on_border = true,
    },
    decoration = { rounding = 0, shadow = { enabled = false }, blur = { enabled = false } },
    group = {
        col = { border_active = borders.active_border, border_inactive = borders.inactive_border },
        groupbar = {
            font_size = 12,
            font_family = "monospace",
            font_weight_active = "ultraheavy",
            font_weight_inactive = "normal",
            indicator_height = 1,
            indicator_gap = 5,
            height = 22,
            gaps_in = 5,
            gaps_out = 0,
            text_color = "rgb(ffffff)",
            text_color_inactive = "rgba(ffffff90)",
            col = { active = "rgba(00000040)", inactive = "rgba(00000020)" },
            gradients = true,
            gradient_rounding = 0,
            gradient_round_only_edges = false,
        },
    },
    -- As Omarchy looknfeel.lua: without a shell background the compositor shows a plain color.
    -- Input turns the screen on even when hypridle loses its pending on-resume (see the lock capability's sources.md).
    misc = {
        disable_hyprland_logo = true, disable_splash_rendering = true, on_focus_under_fullscreen = 1,
        key_press_enables_dpms = true, mouse_move_enables_dpms = true,
    },
    -- Clients can request HDR for SDR video, and each switch is a modeset that stalls the picture.
    render = { cm_auto_hdr = 0 },
})
dofile("/usr/share/mirroros/hypr/animations.lua")

-- Reference VM (QEMU) only. Hyprland 0.57 advertises only KMS-importable dmabuf formats by default, and the
-- virtio-gpu primary plane offers XRGB8888 alone, so transparent client surfaces render black. Keep the full set.
local vendor_file = io.open("/sys/class/dmi/id/sys_vendor", "r")
local vendor = vendor_file and vendor_file:read("l") or ""
if vendor_file then vendor_file:close() end
if vendor == "QEMU" then hl.config({ quirks = { skip_non_kms_dmabuf_formats = false } }) end

-- Portal dialogs (GTK file chooser, xdph share picker, Strata file chooser) float centered, as Omarchy floats every
-- xdg-desktop-portal-gtk window; dialogs without a Wayland parent would otherwise tile.
hl.window_rule({
    name = "mirroros-portal-dialogs",
    match = { class = "^(xdg-desktop-portal-gtk|hyprland-share-picker|io\\.github\\.lgse\\.Strata\\.FileChooser)$" },
    float = true,
    center = true,
})

-- GTK portal dialogs request a natural height that can exceed the screen; Omarchy gives them a fixed floating size.
hl.window_rule({
    name = "mirroros-portal-gtk-size",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    size = { 875, 600 },
})

hl.window_rule({
    name = "mirroros-about",
    match = { class = "^mirroros-about$" },
    float = true,
    center = true,
    -- Fits the 110x24 cell layout with a margin at the default Foot font size.
    size = { "min(1222, monitor_w-48)", "min(684, monitor_h-74)" },
})

hl.window_rule({
    name = "mirroros-btop",
    match = { class = "^mirroros-btop$" },
    float = true,
    center = true,
    -- 1200x750, reduced on small displays to keep a 24 px margin below the 26 px bar.
    size = { "min(1200, monitor_w-48)", "min(750, monitor_h-74)" },
})

hl.window_rule({
    name = "mirroros-camera-preview",
    match = { class = "^mirroros-camera-preview$" },
    float = true,
    size = { 640, 420 },
    move = { "monitor_w-window_w-24", "monitor_h-window_h-24" },
    pin = true,
})

-- Only Foot receives the terminal clipboard mapping; dynamic tags are reported with a trailing "*".
hl.window_rule({
    name = "mirroros-terminal",
    match = { class = "^(foot|org\\.codeberg\\.dnkl\\.foot)$" },
    tag = "+terminal",
})

hl.window_rule({
    name = "mirroros-foot-opacity",
    match = { class = "^(foot|org\\.codeberg\\.dnkl\\.foot)$" },
    opacity = "0.985 0.96",
})
hl.window_rule({
    name = "mirroros-transparent-opacity",
    match = { tag = "transparent" },
    opacity = "0.985 0.96",
})

-- Approved Story 4.3 bindings. dofile runs them again at every configuration load; nothing is unbound at runtime.
MirrorOSStageBindings = true
dofile("/usr/share/mirroros/hypr/shell-bindings.lua")
dofile("/usr/share/mirroros/hypr/window-bindings.lua")
MirrorOSStageBindings = nil
