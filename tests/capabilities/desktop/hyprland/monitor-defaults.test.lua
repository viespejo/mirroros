-- Run from the repository root: lua tests/capabilities/desktop/hyprland/monitor-defaults.test.lua
local rules = {}
hl = { monitor = function(rule) rules[#rules + 1] = rule end }
dofile("capabilities/desktop/compositor/providers/hyprland/monitors.lua")
assert(#rules == 5)
assert(rules[1].output == "" and rules[1].mode == "preferred" and rules[1].position == "auto" and rules[1].scale == 1)
-- Description rules follow the general one, because the last match wins, and never name a serial number.
local screens = {
    { "desc:China Star Optoelectronics Technology Co. Ltd MND508ZB1-1", "2752x252", 2.133333 },
    { "desc:Lenovo Group Limited 0x40A9", "2752x342", 1.333333 },
    { "desc:Microstep MSI MAG342CQR", "0x0", 1.25 },
}
for index, screen in ipairs(screens) do
    local rule = rules[index + 1]
    assert(rule.output == screen[1] and rule.mode == "preferred" and rule.position == screen[2] and rule.scale == screen[3])
end
assert(rules[5].output == "Virtual-1" and rules[5].mode == "1920x1080@60" and rules[5].position == "auto" and rules[5].scale == 1.6)

local template = assert(io.open("capabilities/desktop/compositor/providers/hyprland/personal-monitors.lua")):read("*a")
local chunk = assert(load(template, "personal-monitors", "t", { hl = hl }))
chunk()
assert(#rules == 5)
print("Monitor defaults and inactive personal examples verified")
