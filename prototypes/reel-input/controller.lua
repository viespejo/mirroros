-- Prototype only: plan 01-05 track 9 (ADR 0050). Never used by production paths.
-- Input telemetry from Hyprland, without reading /dev/input.
-- Typed keys are only counted; their codes are never stored or written.
if ReelInputTrialStop then ReelInputTrialStop() end

local out = assert(io.open(os.getenv("XDG_RUNTIME_DIR") .. "/reel-input-trial.log", "w"))
local handles, held, kept = {}, {}, {}
local dropped = 0
-- evdev codes. Shift is reported with a shortcut but never makes one. AltGr types text, so it is not listed.
local modifiers = { [29] = "ctrl", [97] = "ctrl", [56] = "alt", [125] = "super", [126] = "super",
  [42] = "shift", [54] = "shift" }

local function write(...)
  out:write(table.concat({ ... }, " "), "\n")
  out:flush()
end

-- Returns the held modifiers and whether they make a shortcut.
local function held_modifiers()
  local names, shortcut = {}, false
  for code, name in pairs(modifiers) do
    if held[code] then
      names[#names + 1] = name
      shortcut = shortcut or name ~= "shift"
    end
  end
  table.sort(names)
  return #names > 0 and table.concat(names, "+") or "-", shortcut
end

local function pointer(kind)
  return function()
    local p = hl.get_cursor_pos()
    write("pointer", kind, p and math.floor(p.x) or "?", p and math.floor(p.y) or "?", (held_modifiers()))
  end
end

local function options(release)
  return { non_consuming = true, transparent = true, ignore_mods = true, dont_inhibit = true, release = release,
    description = "Reel input trial" }
end

function ReelInputTrialStop()
  ReelInputTrialStop = nil
  for _, handle in ipairs(handles) do pcall(function() handle:remove() end) end
  write("dropped", dropped)
  write("stopped")
  out:close()
end

local ok, err = pcall(function()
  for button, name in pairs({ [272] = "left", [273] = "right", [274] = "middle" }) do
    handles[#handles + 1] = hl.bind("mouse:" .. button, pointer(name .. "-down"), options(false))
    handles[#handles + 1] = hl.bind("mouse:" .. button, pointer(name .. "-up"), options(true))
  end

  handles[#handles + 1] = hl.on("input.keyboard.key", function(keycode, _, state)
    local code = keycode - 8
    if state == 0 then
      held[code] = nil
      if kept[code] then
        kept[code] = nil
        write("key", code, "up")
      end
      return
    end
    if state ~= 1 then return end
    if modifiers[code] then
      held[code] = true
      return
    end
    local mods, shortcut = held_modifiers()
    if not shortcut then
      dropped = dropped + 1
      return
    end
    kept[code] = true
    write("key", code, "down", mods)
  end)

  -- Remove everything after five minutes even if stop is never run.
  local mine = ReelInputTrialStop
  hl.timer(function() if ReelInputTrialStop == mine then mine() end end, { timeout = 300000, type = "oneshot" })
end)
if not ok then
  ReelInputTrialStop()
  error(err)
end
write("started")
