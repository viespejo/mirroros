import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const provider = 'capabilities/desktop/compositor/providers/hyprland';

test('Hyprland configures the packaged Adwaita cursor at size 24', () => {
  const config = fs.readFileSync(`${provider}/defaults.lua`, 'utf8');
  const packages = fs.readFileSync(`${provider}/packages`, 'utf8');
  assert.match(packages, /^adwaita-cursors extra$/m);
  assert.match(config, /^hl\.env\("XCURSOR_THEME", "Adwaita"\)$/m);
  assert.match(config, /^hl\.env\("XCURSOR_SIZE", "24"\)$/m);
  assert.match(config, /^hl\.env\("HYPRCURSOR_SIZE", "24"\)$/m);
  assert.match(config, /^    cursor = \{ hide_on_key_press = true, warp_on_change_workspace = 1, sync_gsettings_theme = false \},$/m);
});
