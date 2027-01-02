import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const provider = resolve('capabilities/desktop/compositor/providers/hyprland');
const lua = ['lua', 'lua5.4'].find(bin => spawnSync(bin, ['-v']).status === 0);
const run = source => execFileSync(lua, ['-', provider], { input: source, encoding: 'utf8' });
const compare = `
local function equal(actual, expected)
    assert(type(actual) == type(expected), tostring(actual) .. ' ~= ' .. tostring(expected))
    if type(expected) ~= 'table' then assert(actual == expected); return end
    for key, value in pairs(expected) do equal(actual[key], value) end
    for key in pairs(actual) do assert(expected[key] ~= nil, tostring(key)) end
end
`;

test('provider appearance and popup settings are the same on both loads', { skip: !lua }, () => {
  run(compare + String.raw`
local root, load = arg[1], dofile
local borders = { active_border = 'rgba(abcdef12)', inactive_border = 'rgba(12345678)' }
local configs, rules, animationLoads
hl = {
    env = function() end, on = function() end, bind = function() end,
    dsp = { exec_cmd = function() end },
    config = function(spec) if not spec.quirks then configs[#configs + 1] = spec end end,
    window_rule = function(spec) rules[spec.name] = spec end,
}
package.preload['/usr/share/mirroros/hypr/layouts.lua'] = function() return 'us' end
dofile = function(path)
    local name = path:match('[^/]+$')
    if name == 'theme-runtime.lua' then return function() return borders end end
    if name == 'animations.lua' then animationLoads = animationLoads + 1 end
end
local ecosystem = { no_update_news = true, no_donation_nag = true }
for reload = 1, 2 do
    configs, rules, animationLoads = {}, {}, 0
    load(root .. '/defaults.lua')
    assert(#configs == 1 and animationLoads == 1)
    local config = configs[1]
    equal(config.ecosystem, ecosystem)
    equal(config.general, {
        layout = 'dwindle', gaps_in = 5, gaps_out = 10, border_size = 2, col = borders,
        resize_on_border = true, extend_border_grab_area = 8, hover_icon_on_border = true,
    })
    equal(config.decoration, { rounding = 0, shadow = { enabled = false }, blur = { enabled = false } })
    equal(config.dwindle, { preserve_split = true, force_split = 2 })
    equal(config.scrolling, { column_width = 0.49 })
    equal(config.master, { new_status = 'slave' })
    assert(config.misc.on_focus_under_fullscreen == 1)
    assert(config.misc.key_press_enables_dpms == true and config.misc.mouse_move_enables_dpms == true)
    equal(config.render, { cm_auto_hdr = 0 })
    equal(config.group, {
        col = { border_active = borders.active_border, border_inactive = borders.inactive_border },
        groupbar = {
            font_size = 12, font_family = 'monospace', font_weight_active = 'ultraheavy',
            font_weight_inactive = 'normal', indicator_height = 1, indicator_gap = 5, height = 22,
            gaps_in = 5, gaps_out = 0, text_color = 'rgb(ffffff)', text_color_inactive = 'rgba(ffffff90)',
            col = { active = 'rgba(00000040)', inactive = 'rgba(00000020)' },
            gradients = true, gradient_rounding = 0, gradient_round_only_edges = false,
        },
    })
    equal(rules['mirroros-foot-opacity'].match, { class = '^(foot|org\\.codeberg\\.dnkl\\.foot)$' })
    equal(rules['mirroros-transparent-opacity'].match, { tag = 'transparent' })
    for _, name in ipairs({ 'mirroros-foot-opacity', 'mirroros-transparent-opacity' }) do
        assert(rules[name].opacity == '0.985 0.96')
    end
    load(root .. '/greeter/hyprland.lua')
    assert(#configs == 2)
    equal(configs[2].ecosystem, ecosystem)
    equal(configs[2].animations, { enabled = false })
end
`);
});

test('animation modes, reloads and unknown-mode fallback', { skip: !lua }, () => {
  const output = run(compare + `
local source = assert(io.open(arg[1] .. '/animations.lua')):read('a')
local function collect(mode)
    local result = { configs = {}, curves = {}, leaves = {} }
    hl = {
        config = function(spec) table.insert(result.configs, spec) end,
        curve = function(name, spec) assert(not result.curves[name]); result.curves[name] = spec end,
        animation = function(spec) assert(not result.leaves[spec.leaf]); result.leaves[spec.leaf] = spec end,
    }
    local text = source
    if mode then text = source:gsub('local mode = "all"', 'local mode = "' .. mode .. '"', 1) end
    assert(load(text))()
    return result
end
local all = collect()
equal(collect(), all)
equal(collect('unexpected'), all)
equal(all.configs, { { animations = { enabled = true } } })
local curves = {
    easeOutQuint = { { 0.23, 1 }, { 0.32, 1 } }, easeInOutCubic = { { 0.65, 0.05 }, { 0.36, 1 } },
    linear = { { 0, 0 }, { 1, 1 } }, almostLinear = { { 0.5, 0.5 }, { 0.75, 1 } },
    quick = { { 0.15, 0 }, { 0.1, 1 } },
}
for name, points in pairs(curves) do curves[name] = { type = 'bezier', points = points } end
equal(all.curves, curves)
local leaves = {
    global = { 8, 'default' }, border = { 4.31, 'easeOutQuint' }, windows = { 3.03, 'easeOutQuint' },
    windowsIn = { 3.28, 'easeOutQuint', 'popin 87%' }, windowsOut = { 1.19, 'linear', 'popin 87%' },
    fadeIn = { 1.38, 'almostLinear' }, fadeOut = { 1.17, 'almostLinear' }, fade = { 2.42, 'quick' },
    fadeSwitch = {}, layers = { 3.05, 'easeOutQuint' }, layersIn = { 3.2, 'easeOutQuint', 'fade' },
    layersOut = { 1.2, 'linear', 'fade' }, fadeLayersIn = { 1.43, 'almostLinear' },
    fadeLayersOut = { 1.11, 'almostLinear' }, workspaces = {}, monitorAdded = {},
    specialWorkspaceIn = { 3, 'easeOutQuint', 'slide top' }, specialWorkspaceOut = { 2, 'easeOutQuint', 'slide bottom' },
}
for name, values in pairs(leaves) do
    leaves[name] = { leaf = name, enabled = #values > 0, speed = values[1], bezier = values[2], style = values[3] }
end
equal(all.leaves, leaves)
local console = collect('console')
equal(collect('console'), console)
equal(console, {
    configs = all.configs,
    curves = { easeOutQuint = curves.easeOutQuint },
    leaves = {
        global = { leaf = 'global', enabled = false },
        specialWorkspaceIn = leaves.specialWorkspaceIn, specialWorkspaceOut = leaves.specialWorkspaceOut,
    },
})
local none = collect('none')
equal(collect('none'), none)
equal(none, { configs = { { animations = { enabled = false } } }, curves = {}, leaves = {} })
`);
  assert.match(output, /^MirrorOS: unknown Hyprland animation mode; using all\n$/);
});

test('configure delivers animations as a tracked file with a postcondition', () => {
  const apply = readFileSync(`${provider}/apply`, 'utf8');
  assert.match(apply, /^cfg_tracked_file "\$STEP_DIR\/animations\.lua" \/usr\/share\/mirroros\/hypr\/animations\.lua 0644$/m);
  assert.match(apply, /^cfg_require cfg_tracked_file_present \/usr\/share\/mirroros\/hypr\/animations\.lua$/m);
});
