# Hyprland bindings upstream record

## Screenshot core additions (plan 02-40)

`omasnap/screenshot-bindings.lua` adapts PRINT, SUPER+CTRL+ALT+C and SUPER+CTRL+C from Omarchy
`520c3ed969d30b58defe03eb19d603f32b4cb002`, `default/hypr/bindings/utilities.lua` (MIT, David Heinemeier Hansson).
MirrorOSKeys and the neutral screenshot command replace Omarchy helpers; Capture uses existing `menu open capture`
IPC. The Omasnap layer rule follows v1.26.2's README, without `no_screen_share`. The exact `^mirroros-menu$`
rule adapts `default/hypr/apps/omarchy-shell.lua` at the same Omarchy revision: `no_anim=true`, `animation="none"`.
It prevents a closing-menu fade from entering the capture in the approved bounded VM selector/export check,
without a menu dispatch delay or global animation change. The provider owns the reviewed
Omasnap recipe with the explicitly approved two-file Save As portal patch, backend, user INI and runtime recent-document environment; see
[omasnap/sources.md](omasnap/sources.md) for source/recipe pins, Arch dependency observations, license and theme
contract/update requirements. Live campaign acceptance is pending; no screenshot qualification is implied here.

## Direct capture extras (plan 02-41)

`capture-extras/{ocr,qr}-backend` adapt Omarchy's `bin/omarchy-capture-text` and `bin/omarchy-capture-qr` at
[`520c3ed969d30b58defe03eb19d603f32b4cb002`](https://github.com/omacom/omarchy/tree/520c3ed969d30b58defe03eb19d603f32b4cb002).
They retain separate `hyprpicker -r -z`, startup wait, `slurp` and streamed `grim` flows, with cleanup on exit.
MirrorOS checks tool and copy failures, uses controlled journal messages and notifications, validates the selected
Tesseract models, and disables zbar D-Bus output. QR decoding is QR-only and never opens the result; the
clipboard copy remains sensitive. OCR uses the ordinary clipboard and preserves upstream recognition options.
Plan 02-42 adopts the reviewed Quattro delivery policy: the internal MirrorOS sender emits low-urgency transient
notices for successful OCR/QR copies and QR misses. The default sender identity bypasses Do Not Disturb.

`capture-extras/color-backend` retains `pkill hyprpicker || hyprpicker -a` from
`default/hypr/bindings/utilities.lua` (toggle introduced by
[`7540bddee`](https://github.com/omacom/omarchy/commit/7540bddee1503a79c213bb667cdf749bb55608cd)).
This toggle can also stop the freeze process used by OCR or QR; the cross-tool behavior requires live verification.
`omasnap/screenshot-bindings.lua` adapts SUPER+PRINT (Color) and SUPER+CTRL+PRINT (direct OCR) from the
same upstream bindings file, registering them through MirrorOSKeys and dispatching the neutral commands.
Story 4.9 plan 01-05 moves direct OCR to SUPER+ALT+PRINT so SUPER+CTRL+PRINT can toggle Reel.
QR is menu-only. Existing screenshot bindings and layer rules are unchanged.
See [MIT notice](capture-extras/LICENSE.omarchy) and [capture command sources](../../../screenshot/sources.md).

## Reel region picker (Story 4.9, plan 01-05)

`capture-region` adapts Omarchy's [`bin/omarchy-capture-region` at `2ddeb691a`](https://github.com/omacom/omarchy/blob/2ddeb691a80461c233759516d9ae3ecc971b6d36/bin/omarchy-capture-region)
([MIT notice](capture-extras/LICENSE.omarchy)). It keeps the `hyprpicker -r -z` freeze, `slurp` selection,
four picker modes, and exact `monitor:NAME` matching. MirrorOS excludes mirror outputs from the selection
layout, uses logical dimensions for rotated and flipped outputs, and resolves smart clicks to the smallest
containing rectangle. It omits Omarchy's screenshot keyboard dispatch, runtime markers, and freeze handoff;
existing screenshot and capture extras use their own paths.

## Cursor defaults (Story 4.8)

`defaults.lua` adapts the size 24 variables from `default/hypr/envs.lua` and the `cursor` block from
`default/hypr/looknfeel.lua` at Omarchy [`2ddeb691a`](https://github.com/omacom/omarchy/tree/2ddeb691a80461c233759516d9ae3ecc971b6d36) (MIT).
GSettings sync stays disabled to avoid synchronous D-Bus activation of gvfs and dconf services at compositor
startup. Unlike Omarchy, MirrorOS sets `XCURSOR_THEME=Adwaita` and a matching overridable dconf default so neither
choice depends on the system cursor alias (DEC-002). The display helper's mirror-time handling is unchanged.

The provider explicitly requires `adwaita-cursors` ([Arch Extra, 51.0-1](https://archlinux.org/packages/extra/any/adwaita-cursors/)).
The [portal cursor record](../../../portal/sources.md#cursor-default) holds the maintainer-authorized TODO-001
host observation, including the dependency and cursor alias, and the attended SDDM and dconf results.
After a new login on the reference VM, the maintainer confirmed the Adwaita environment settings at size 24,
normal pointer behavior in Foot and at Hyprland window borders, and pointer hiding on key press.

## Origin and scope

- **Project:** [Omarchy](https://github.com/omacom/omarchy).
- **Revision:** `7075b61c6aaa5d8589f6e816867508fc96dc49d9` (read-only reference).
- **License (SPDX):** `MIT`; the upstream text is kept unchanged in
  [../../../shell/LICENSE.omarchy](../../../shell/LICENSE.omarchy) and applies to the material listed here.
- **Copyright holder:** David Heinemeier Hansson.
- **Incorporation:** key choices, binding descriptions and Hyprland 0.56 Lua dispatcher argument shapes, selected
  by the maintainer family by family in the Story 4.3 prototype (approved keyboard table, Omarchy-first families
  A-J). No upstream file is copied and no Omarchy script, helper (`o.bind`, `o.workspaces`), plugin host or IPC is
  imported or executed.
- Original MirrorOS code remains `GPL-3.0-only`; upstream material retains its MIT terms.

## Per-file provenance

| Destination | Method | Source | Changes / scope |
|---|---|---|---|
| `shell-bindings.lua` | Adapted | `default/hypr/bindings/utilities.lua` 1-2, 7-10, 130; `default/hypr/bindings/input-method.lua` 19-20 | Keys and descriptions for menus, help, notifications and lock; MirrorOS registry helper, native `qs ipc` targets on the installed shell, XKB layout switching instead of fcitx (SUPER+I and SUPER+Shift+I run the owned `/usr/share/mirroros/keyboard/keyboard-mode next`/`prev`, which also cycles Ferris mode, ADR 0033, plan 02-44), `loginctl lock-session`. SUPER+D (Apps) and the SUPER+apostrophe / SUPER+Alt+apostrophe Ferris Sweep forms are MirrorOS additions. Panel chords SUPER+Ctrl+A/B/D/N/P and SUPER+Ctrl+1..9 follow Omarchy v4.5.0 (`ac2690c`) `default/hypr/bindings/utilities.lua` 113-115, 118, 119, 122-131, dispatched through `hl.dsp.global("mirroros:<name>")` to the shell's GlobalShortcut set instead of `omarchy-shell`; The six notification comma chords follow Omarchy v4.5.0 (`ac2690c`), `default/hypr/bindings/utilities.lua` 24-29, through MirrorOS notification IPC, including manual silencing instead of a panel. SUPER+Ctrl+Alt+D (calendar, plan 02-32) follows the same file, line 116; SUPER+Ctrl+Alt+E (world clock, plan 02-33) follows the same file, line 117; SUPER+Ctrl+Alt+W (weather panel) is a MirrorOS assignment (Omarchy 4.5 line 110 sends a weather notification through `omarchy-*`). SUPER+Ctrl+R, SUPER+Ctrl+Alt+R and SUPER+Shift+Ctrl+R (set, show and clear reminders, plan 02-34) follow the same file, lines 104-106: set opens the shell's `reminders` IPC prompt instead of the Omarchy menu, and show/clear run the owned `/usr/share/mirroros/reminders/reminder` instead of `omarchy-reminder`. SUPER+Ctrl+E (Emojis, plan 02-44) follows Omarchy `2eb7eb320a4eb03a721cbaf3fb3af1bc726404d6` `default/hypr/bindings/utilities.lua` line 3: it toggles the shell's `emoji` IPC picker instead of the `omarchy.emojis` panel. |
| `window-bindings.lua` | Adapted | `default/hypr/bindings/tiling.lua` at `2ddeb691a80461c233759516d9ae3ecc971b6d36` (MIT); `default/hypr/bindings/utilities.lua` 121-128; `default/hypr/bindings/applications.lua` 2, 12; `bin/omarchy-launch-terminal-tmux`; `applications.lua` 4-5 and `bin/omarchy-cmd-terminal-cwd` at `origin/quattro` `2d33fd5973eb349c3f7e3ae56e6c293516cc4e18` | Keys, descriptions and dispatcher shapes; the file manager keys run Strata through `mirroros-launch` and the owned `/usr/share/mirroros/files/files-cwd` (desktop/files) instead of Omarchy commands; workspaces are global with native dispatchers instead of the per-monitor helper; monitor moves use a direction selector; SUPER+Tab is back-and-forth (`previous`); SUPER+Shift+Tab and SUPER+Ctrl+Tab are not bound; terminals run Foot through `mirroros-launch`; Alt+Tab cycles then raises; Alt+Shift+Tab lowers then cycles back. When a tiled window is focused in monocle, both instead use Hyprland's native tiled cycle without changing window stacking. Each chord uses one registered Lua function. Story 4.8 deviations are listed below. |
| `clipboard-bindings.lua` | Adapted | `default/hypr/bindings/clipboard.lua` at `quattro` `520c3ed969d30b58defe03eb19d603f32b4cb002` (MIT) | Universal SUPER+A/C/V/X and SUPER+Ctrl+V; explicit `send_key_state` down/up with a 50 ms oneshot timer and no window target; terminal tag detection strips one trailing `*`. MirrorOS registry ids replace `o.bind`; history dispatches `hl.dsp.global("mirroros:clipboard")` instead of an Omarchy panel; no Omarchy universal-paste export. |

`hyprland.lua` and `personal-loader.lua` are original MirrorOS configuration. See Story 4.8 below for adaptations in
`defaults.lua`. The active border uses the
reviewed fixed theme accent `#509475`; the inactive border uses Hyprland's native `rgba(595959aa)` default.
The provider retains those literals as fallback and optionally resolves the reviewed product theme, loads its
Lua as text with an empty global environment, and validates both border values before applying them. A missing,
untrusted or invalid theme leaves the fallback. The adapter checks a success marker emitted only after the trusted
resolver exits successfully: Hyprland can reap child processes before Lua collects their exit status (see
[Omarchy #6939](https://github.com/basecamp/omarchy/pull/6939)). Checks are point-in-time and cannot protect
against concurrent privileged changes; an empty environment is not a resource sandbox. Configure
migrates only allowlisted, byte-for-byte previous `hyprland.lua` deliveries. The pre-Story 4.8 entry point with
screenshot bindings is allowlisted so existing managed sessions load the new layout and console modules. A managed
header alone does not permit replacement; modified files and links are preserved.
A pre-existing `hyprland.conf` is also left untouched. The accent must stay in sync with the fixed palette.
The entry point loads product defaults, then existing user-owned `~/.config/hypr/{monitors,input,looknfeel,bindings,autostart}.lua` in that order. These are executable personal Lua, not trusted product theme files; configure creates commented monitor and bindings templates only when absent and never overwrites personal layers or links. Missing files are ignored, errors are reported and later layers continue, but changes made before an error are not rolled back. Use `MirrorOSKeys.bind` for new registered personal bindings; it rejects duplicate registered chords. Use `MirrorOSKeys.replace(id, description, dispatcher)` in personal `bindings.lua` to replace an existing registered action without changing its chord or options. Unknown ids, repeated replacements and invalid dispatchers are rejected. Bindings are staged until the personal binding layer has run, then registered and exported, including after a personal-file error; earlier personal changes are not rolled back. Direct `hl.bind` can bypass that registry and create duplicate chords. The shell leaves rows sharing a registered id non-launchable; an attended guest test confirmed that two direct bindings on the same chord both dispatched; graphical help with duplicate bindings remains unverified. Isolated config verification covers loading and fallback.

## Wallpaper alignment additions

The maintainer approved `SUPER+Ctrl+Space` ("Background switcher") for `wallpaper open` IPC, superseding its
Story 4.3 exclusion when backgrounds were not in the menu model. The source is installed Omarchy `4.0.6-1`
`default/hypr/bindings/utilities.lua:17`, SHA-256
`60b4ad67084d71222f04b118d6b5df0da7bc7b48169655674b84ae6d2f36b5ff`. This newer installed reference is not assigned
the global Git revision above. No default `next` chord is added.

Story 4.8 adds `SUPER + CTRL + SHIFT + SPACE` as `style.theme` ("Theme switcher"), referencing Omarchy
`2ddeb691a:default/hypr/bindings/utilities.lua`. It opens the shell's `theme open` IPC and appears in shortcut
help. The alternate `SUPER + CTRL + T` theme binding is not adopted; Story 4.9 uses that chord for the resource
panel (see below).

`defaults.lua` also adopts `disable_hyprland_logo = true` and `disable_splash_rendering = true` from installed
Omarchy `4.0.6-1` `default/hypr/looknfeel.lua:106-107`, SHA-256
`d257ea9864abb9cac124083bef88374659e759144a3d2028ec9486e578978804`, so an unavailable shell wallpaper exposes the
plain compositor background. The package's Git revision is unverified. These additions were deployed in the
reference VM; the chord and valid-background behavior received bounded attended checks. Missing/corrupt startup
presentation and real multi-output lifecycle are not visually qualified by those checks.

`defaults.lua` also sets `key_press_enables_dpms = true` and `mouse_move_enables_dpms = true`, as Omarchy
`004bdadef:default/hypr/input.lua:102-103`, so input turns the screen on without depending on hypridle. The reason is
in the [lock sources](../../../lock/sources.md).

## Story 4.4 hardware additions

`hardware-bindings.lua` adapts the chords, descriptions and `locked`/`repeating` options from Omarchy
**4.0.6** (MIT), [media.lua](https://github.com/basecamp/omarchy/blob/v4.0.6/default/hypr/bindings/media.lua)
and [utilities.lua](https://github.com/basecamp/omarchy/blob/v4.0.6/default/hypr/bindings/utilities.lua).
This reference is distinct from the older global revision above. The MIT license and copyright attribution
above apply to these adaptations. All dispatchers call owned `/usr/share/mirroros/hardware/` commands;
media uses the approved `playerctl` command boundary instead of an Omarchy shell media service.
SHIFT+XF86AudioMute ("Switch audio output", `locked`) follows the same media.lua chord and calls the owned
`audio-device cycle` instead of `omarchy-audio-output-switch` (plan 02-27).
No Omarchy helper or shell service is imported. Keyboard-backlight bindings are omitted: supervised T14s
exploration on 2026-11-03 found firmware-handled Fn+Space and no delivered `XF86Kbd*` keys.

`display` is original MirrorOS Bash integration over native `hyprctl monitors all -j` and `hyprctl eval`
(`hl.monitor`). It follows Omarchy 4.0.6's connector allowlist, internal-panel identification and clean-scale
preset behavior, inspected read-only in the ISO package's `usr/bin/omarchy-hyprland-monitor-{internal,
internal-mirror,scaling,clamshell}`. It does not adopt their persistent toggle files, configuration parsing,
monitor-file edits, audit logging or reloads. `jq` from the signed Arch **extra** repository is a provider-owned
runtime dependency for parsing and validating the monitor JSON; `hyprland` also comes from **extra**.
No downloaded executable or additional package source is used.

## Story 4.5 portal additions

The provider owns `xdg-desktop-portal-hyprland` (**extra**), the Screenshot and ScreenCast backend whose package
also ships `hyprland-share-picker`, and `grim` (**extra**), which that backend requires for the Screenshot portal; it
is a backend dependency, not a capture tool. `xdph.conf` is delivered to `~/.config/hypr/xdph.conf` with
`cfg_user_file`, because the backend reads only `$XDG_CONFIG_HOME/hypr/xdph.conf` or `~/.config/hypr/xdph.conf`; a
copy without the MirrorOS marker is user-owned and preserved. It sets only `allow_token_by_default = true`, so the
picker's restore-token box starts checked: Chromium's preview and share sessions then reuse one choice instead of
prompting twice, while every new share still prompts. This amends DEC-012 after the Story 4.5 laboratory and adapts
Omarchy `origin/quattro` (`2d33fd5973eb349c3f7e3ae56e6c293516cc4e18`, MIT) `config/hypr/xdph.conf` without its
`custom_picker_binary`. `hyprland-portals.conf` is original MirrorOS configuration delivered to
`/etc/xdg/xdg-desktop-portal/`, which replaces the `hyprland` package's
`/usr/share/xdg-desktop-portal/hyprland-portals.conf` whole. It keeps that file's `default=hyprland;gtk`, routes
`org.freedesktop.impl.portal.Secret` to the `gnome-keyring` declared by `desktop/portal`, and sets the FileChooser
backend selected by the Story 4.5 laboratory evaluation. The frontend and the GTK backend belong to `desktop/portal`.

The `mirroros-portal-dialogs` window rule in `defaults.lua` floats and centers the `xdg-desktop-portal-gtk`,
`hyprland-share-picker` and `io.github.lgse.Strata.FileChooser` classes (DEC-020). It adapts Omarchy
`origin/quattro` (`2d33fd5973eb349c3f7e3ae56e6c293516cc4e18`, MIT, the attribution above)
`default/hypr/apps/system.lua`, which floats every `xdg-desktop-portal-gtk` window through its `o.window` helper.
MirrorOS calls the native `hl.window_rule` API directly, checked against the Hyprland 0.57.1 stubs
(`/usr/share/hypr/stubs/hl.meta.lua`), and adds the share picker and the Strata chooser. The separate
`mirroros-portal-gtk-size` rule gives `xdg-desktop-portal-gtk` windows Omarchy's 875×600 floating-window size,
because the GTK file chooser otherwise requests a height above the reference VM's 1536×864 logical screen. It does
not import the Omarchy floating-window tag or the helper. Window classes are confirmed in the laboratory.

Command interface (active graphical session required):

- `display laptop` toggles the internal panel, refusing to disable it without an active external display.
- `display mirror` toggles mirroring on the first active external output; the internal source is explicitly
  enabled first. Turning mirroring off returns to extended mode. Starting a mirror records the external output's
  mode, position and scale in `$XDG_RUNTIME_DIR/mirroros-display-mirror.json` (mode 0600, session runtime state,
  not configuration); detaching that mirror, from the toggle or before disabling its source, reapplies a valid
  record and removes it. Without a valid record the mirror is only detached (ADR 0027).
  Hyprland 0.57.0 leaves a stale hardware cursor image on the mirror output (observed on the T14s with amdgpu;
  software cursors set while already mirrored do not clear it). Starting a mirror therefore also records
  `cursor:no_hardware_cursors` (`hyprctl -j getoption`, `.int` 0, 1 or 2) and sets it to 1 in the same
  `hyprctl eval`, before the mirror; detaching with a valid record restores the recorded value. If the setting
  cannot be read the cursor is left untouched; if Hyprland accepts the mirror but does not confirm it in time,
  no record is written and software cursors stay until the session reloads its configuration.
- `display scale up|down` steps the focused output through clean equivalents of 1, 1.25, 1.333, 1.6, 2, 2.133,
  3 and 4.
- `display scale <value>` applies an absolute scale (1..4) to the focused output only if it is already clean for
  that mode (whole logical pixels in 1/120 steps, within 0.005 of the request); other values are refused (2).
- `display output <name> on|off` enables or disables one connector. `off` first detaches outputs mirroring `<name>`
  and refuses (4) when no independent enabled output would remain; an output that mirrors another source is not
  independent (DEC-042).
- `display state` prints JSON for the display panel: `focused`, `internal`, `external`, `backlight` (display
  backlight percentage from `brightnessctl --class=backlight`, or `null`) and `outputs` with name, enabled,
  focused, width, height, scale, internal and mirror source. It is read-only and takes no lock.
- `display clamshell close|open` handles the lid switches (not launchable from keyboard help). Close disables
  only the internal panel when an external output is active; undocked close leaves suspend and lock to logind
  and hypridle. Open explicitly restores the panel with `disabled = false`. Mirrors are detached before their
  source is disabled so the external output remains usable. Open first turns the outputs on and restarts the idle
  count with `hl.dsp.force_idle(0)`: the lid is not activity for hypridle, and on the Framework 13 Pro on 2026-12-30,
  with the screens off when idle, the panel stayed disabled until the next input.
- `display clamshell sync` repeats `close` after a configuration reload, which reapplies the monitor rules and so
  re-enables the panel. It acts only when `/usr/share/mirroros/hardware/lid-closed` (`system/fingerprint`) reports a
  closed lid, read inside the lock; with the lid open or unknown, no active external output, no internal panel or
  the panel already disabled it changes nothing and exits 0. `hardware-bindings.lua` runs it on the native
  `config.reloaded` event. In Hyprland 0.57.2 (source commit `11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947`) a reload
  applies the monitor rules before emitting that event, and loading or unloading a plugin schedules a reload. The
  event also fires on the first load and under `--verify-config`, so the hook requires an existing monitor; a
  deferred `hl.timer` is not used because it crashes `--verify-config`.

Every mutating action runs under one `flock` on `$XDG_RUNTIME_DIR/mirroros-display.lock` (10 s wait, otherwise
unavailable); the monitor state is read, validated and applied in a single `hyprctl eval` inside the lock, so
concurrent invocations cannot each disable a different last output (DEC-042). Hyprland applies monitor changes
asynchronously, so after the `eval` the action keeps the lock and polls `hyprctl monitors all -j` (up to 2 s) until
the requested enabled state or scale is reported; otherwise it exits 5 (not confirmed). The next action therefore
re-reads settled state, and the panel's refresh on exit shows the result (laboratory finding, plan 02-27). The
`output`, absolute `scale` and
`state` forms follow the Omarchy v4.5.0 (`ac2690c`) monitor panel's runtime `hl.monitor` disable/enable expression,
`bin/omarchy-hyprland-monitor-scaling` clean-scale rule and `bin/omarchy-monitor-state` fields as behavior
references only; no upstream code, text-size, DDC, Apple or audit-log path is incorporated.

All actions are runtime-only and disappear on reload or reboot; only the lid-closed state is applied again, by
`clamshell sync`. No monitor configuration is written, no
session process is restarted or reloaded, and no persistent layout manager or hotplug watcher is introduced.
Hyprland merges monitor rules only when their `output` is identical, so a runtime rule for a connector does not
inherit from a `desc:` rule. `display` therefore passes the mode, position, scale and any rotation that Hyprland
reports when it enables an output or changes its scale. Other fields set only by a `desc:` rule, such as `vrr` or
`bitdepth`, are not reported in that form and return with the next reload. Hyprland 0.57.2 (source commit above, read
on 2026-12-27) keeps the last mode, scale and position of a disabled output, and `hyprctl monitors all` reports them.

When the scale of an output changes, outputs attached to its right edge move to the new edge and keep the distance
between bottom edges relative to its height, which is zero by default. An output attached to the right edge of another
keeps its own bottom edge in place when it is scaled (DEC-017, ADR 0055). A disabled output cannot be moved, so its new
position is kept in `$XDG_RUNTIME_DIR/mirroros-display-layout.json` (mode 0600, session runtime state) and used when it
is enabled, only while its reported position and the scale of the output beside it still match the record.

Native monitor-rule defaults apply to omitted fields; runtime layout changes are not a backup of personal rules.
Unsafe connector names and invalid arguments are rejected before mutation; absent hardware is unavailable.
The explicit restore and mirror-source ordering follow the approved T14s exploration evidence
(`evidence/hardware/exploration-20261103T200419Z/`, ignored). Automated contracts cover bindings, connector
validation, display actions and exact entry-point migration; attended graphical acceptance remains Task 7.

`hyprland.lua` loads hardware bindings after product defaults initialize the staged registry and before personal
layers finalize it. `prepare-hyprland` additionally migrates only the exact prior layered entry point
(SHA-256 `0275ff2835bcd0fe6983fdc1bddf2420a8d16d29ce1bfff2ad38d3b5dd4ca924`); edited files and links remain
user-owned. This narrowly scoped migration lets existing managed sessions load the delivered hardware bindings
at their next configuration load without configure triggering that load.

## Story 4.5 clipboard additions

`clipboard-bindings.lua` follows the separate Omarchy revision in its per-file row, under the MIT attribution
above. The `mirroros-terminal` window rule in `defaults.lua` follows that revision's
`default/hypr/apps/terminals.lua` `+terminal` tag convention, but matches only
`^(foot|org\.codeberg\.dnkl\.foot)$`; no other terminal is selected. The binding module loads with `dofile`
after hardware bindings and before personal layers finalize and export the staged registry.

SUPER+A/C/V/X and SUPER+Ctrl+V are now bound as `clipboard.select-all`, `clipboard.copy`, `clipboard.paste`,
`clipboard.cut` and `clipboard.history`. Copy and paste send CTRL+SHIFT+C/V to terminal-tagged windows and
CTRL+C/V otherwise; select-all and cut always send CTRL+A/X. Omitting the window target also reaches focused
shell panels. The shell clipboard consumer is delivered separately in plan 02-38 Task 3.

`prepare-hyprland` migrates only the exact previous hardware entry point (SHA-256
`996c1273d5ad4ac3ecd69dcd3264eb3cb352a03afa2418b973ca48577a2546b3`) in addition to its earlier reviewed
hashes. Edited configurations and symbolic links remain user-owned; configure does not reload the session.

Known risk (#114): a Hyprland update can cause stuck synthetic modifiers or key-not-found errors. Release and
re-press the modifiers; if necessary, run `hyprctl reload`. Native CTRL+C/V and Foot CTRL+SHIFT+C/V remain the
permanent fallback. The down/up split follows upstream's workaround for
[Hyprland discussion #14099](https://github.com/hyprwm/Hyprland/discussions/14099), not a runtime guarantee.
Automated tests cover mapping, deferred release, registry export and exact migration; graphical behavior in Foot,
applications and shell panel fields remains subject to the plan's laboratory checkpoint.

## Story 4.8 appearance and animations

These adaptations follow Omarchy [`2ddeb691a`](https://github.com/omacom/omarchy/tree/2ddeb691a80461c233759516d9ae3ecc971b6d36)
(MIT, David Heinemeier Hansson; see the notice above). `defaults.lua` takes geometry, border resizing,
decoration, group bar, dwindle and scrolling options, and fullscreen focus take-over from
`default/hypr/looknfeel.lua`. Group borders reuse the MirrorOS theme colors; the upstream `monospace`
family resolves through the `visual/typography` Fontconfig policy. Master puts new windows in the stack
(`slave`), unlike Omarchy. The 0.985/0.96 opacity pair follows `default/hypr/helpers.lua`: MirrorOS
applies it only to Foot and `transparent`-tagged windows using native rules rather than Omarchy's helper.

`animations.lua` adapts the curves and leaves of `default/hypr/looknfeel.lua` and the special workspace
leaves of `default/hypr/qconsole.lua`. MirrorOS adds one mode selector (`all`, `console`, `none`), with a
warning and `all` fallback for unknown values. `console` enables only the special workspace slides.

## Story 4.8 workspace layouts

`workspace-layout` and `workspace-layouts.lua` adapt Omarchy's `bin/omarchy-hyprland-workspace-layout-toggle`,
`default/hypr/workspace-layouts.lua` and the `workspace_mode` rule from `default/hypr/workspace-modes.lua` at
[`2ddeb691a`](https://github.com/omacom/omarchy/tree/2ddeb691a80461c233759516d9ae3ecc971b6d36)
(MIT, David Heinemeier Hansson; see the notice above). MirrorOS retains the Lua call record under a MirrorOS
namespace, stores layouts in the runtime directory, reads `tiledLayout` directly, and cycles four native tiling
layouts in either direction with no floating mode, dock, titlebars or Omarchy CLI/i18n. The shared notification
sender replaces the previous notice and a neutral `workspaces` IPC target refreshes the bar. `window-promote`
is MirrorOS-owned and sends native layout messages for dwindle, scrolling and master.

## Story 4.8 window bindings and console

The tiling base and the following adaptations use Omarchy `2ddeb691a` (MIT, David Heinemeier Hansson; see the
notice above). Global workspaces 1–10, back-and-forth SUPER+Tab, SUPER+P pseudo and the existing display scaling
bindings are retained. SUPER+Next (Page Down) goes to the previous workspace and SUPER+Prior (Page Up) to
the next on the focused monitor. SUPER+wheel down/up go in the same directions as Page Down/Up.
SUPER+L cycles layouts forward and SUPER+Shift+L cycles backward; SUPER+M promotes rather than minimizing to the dock.
The layout-specific scrolling
and master chords are MirrorOS additions and only send messages to their corresponding layout. SUPER+J uses the
same guard to send the native split toggle only in dwindle. The scratchpad
keeps SUPER+S and SUPER+Alt+S; the physical key above Tab now controls the console. No dock, agent workspace,
Omarchy's SUPER+Alt+L reverse chord, XF86Display or window-width save/restore is imported.

| Destination | Omarchy source | MirrorOS deviations |
|---|---|---|
| `window-close-all` | `bin/omarchy-hyprland-window-close-all` | Close all clients in a batch and focus global workspace 1; no process wait or per-monitor helper. |
| `window-pop` | `bin/omarchy-hyprland-window-pop` | Centered up to 1300×900, clamped to the window monitor's usable logical area; explicit float/retile, Lua dispatchers only. |
| `window-tiled-fullscreen` | `bin/omarchy-hyprland-window-tiled-fullscreen-toggle` | Target the active window by address; Lua dispatcher only. |
| `window-transparency` | `bin/omarchy-hyprland-window-transparency-toggle` | Retain the transparent tag and opaque override without Omarchy CLI metadata. |
| `qconsole.lua` | `default/hypr/qconsole.lua` | Seed Foot with `tmux new-session -A -s qconsole` rather than an agent. Use the full usable width even with one window and 65% of the usable height instead of half; animations are owned by `animations.lua`; no bar integration. |

## Story 4.9 music binding

`window-bindings.lua` takes `SUPER + SHIFT + ALT + M` from Omarchy
[`2ddeb691a`](https://github.com/omacom/omarchy/blob/2ddeb691a80461c233759516d9ae3ecc971b6d36/default/hypr/bindings/applications.lua#L18)
(MIT, David Heinemeier Hansson; see the notice above). MirrorOS registers it as `music.open` and uses Hyprland's
Lua window query and focus dispatcher to select an existing `mirroros-cliamp` window, or opens cliamp in Foot
through `uwsm` when none exists. No Omarchy launcher or cliamp configuration is imported.

## Story 4.9 resource monitoring bindings

`window-bindings.lua` takes `SUPER + SHIFT + T` from Omarchy
[`2ddeb691a`](https://github.com/omacom/omarchy/blob/2ddeb691a80461c233759516d9ae3ecc971b6d36/default/hypr/bindings/utilities.lua#L131)
(MIT, David Heinemeier Hansson; see the notice above), where it opens btop as "Activity". MirrorOS registers it as
`btop.open` and runs the owned `monitor-open`, which focuses an existing `mirroros-btop` window on any workspace or
opens btop in Foot through `uwsm`. The `mirroros-btop` window rule in `defaults.lua` floats and centers it at 1200x750,
or smaller when the display does not fit that size.
A failure is reported through the shared MirrorOS notification sender.
No Omarchy launcher is imported.

`SUPER + CTRL + T` is Omarchy's alternate theme menu chord (same file, line 20), which MirrorOS never adopted.
`shell-bindings.lua` assigns it to the resource panel as `panel.resources`; the theme switcher keeps
`SUPER + CTRL + SHIFT + SPACE`.

## Update news and donation prompts

Both `defaults.lua` and `greeter/hyprland.lua` set `ecosystem.no_update_news` and `ecosystem.no_donation_nag`
to suppress both Hyprland popups. This follows `default/hypr/envs.lua` and `default/splash/greeter.lua` at
the Story 4.8 Omarchy pin above, using native options from
[Hyprland v0.57.0 ConfigValues.cpp](https://github.com/hyprwm/Hyprland/blob/v0.57.0/src/config/values/ConfigValues.cpp).
No private version-tracking state is written. Personal layers can override the session defaults. Stubbed
Lua tests cover both configurations on repeated loads; attended validation remains pending.

## Monitor defaults

`monitors.lua` is original MirrorOS configuration, using `HL.MonitorSpec` and `hl.monitor` from the installed
Hyprland 0.56.2 Lua API (`/usr/share/hypr/stubs/hl.meta.lua`). No upstream configuration is copied. Session and
greeter load the same file with `dofile` on every configuration load. A general rule requests preferred mode,
automatic position and scale 1; a specific rule requests `Virtual-1` at 1920x1080@60, automatic position and
scale 1.6. The local QEMU lab advertises that mode, but any other connector with the same name also matches.
Three `desc:` rules set the scale and position of the Framework Laptop 13 Pro panel, the T14s panel and the MSI
MAG342CQR (DEC-009 and DEC-017, ADR 0055). Hyprland 0.57.2 matches the start of the description and applies the last
matching rule, so these follow the general rule. The MSI rule omits the serial number that follows in its description.
The user session sets `GDK_SCALE=1`; the greeter does not load that setting. No kernel, firmware or live-console
mode is changed by these rules.

The single-output block in `greeter/hyprland.lua` is original MirrorOS configuration; Omarchy's greeter shows its
login on every screen with a shared password field, which SDDM's separate windows do not allow. It uses
`hl.get_monitors`, the `monitor.added` and `monitor.removed` events and the `Lid Switch` bindings of Hyprland
0.57.2-5 (stubs read on the T14s, 2026-12-28), and runs `/usr/share/mirroros/hardware/lid-closed`. In that version
`os.execute` returns `No child processes` inside Hyprland, so the block reads the command's output instead. A rule
that re-enables an output by name replaces its `desc:` scale, so the block restores the scale it had. Behavior:
[Screens at the greeter](../../../../../docs/procedures/greeter-plymouth.md#screens-at-the-greeter).

The QEMU-only `quirks.skip_non_kms_dmabuf_formats = false` in `defaults.lua` is original MirrorOS configuration;
no upstream configuration is copied. See
[Virtual display defaults](../../../../../docs/procedures/configure.md#virtual-display-defaults).

`render.cm_auto_hdr = 0` in `defaults.lua` is original MirrorOS configuration; no upstream configuration is copied.
Hyprland 0.57.2 defaults to `1`. The reason and the personal override are in the
[hardware procedure](../../../../../docs/procedures/hardware.md).

## Registration and reload

The prototype loaded these files into a running session with `hyprctl eval` and removed them with
`MirrorOSKeys.unbind_all()`, which crashed Hyprland 0.56.2 once (cause unknown). Production registers them at
configuration time instead: the managed `hyprland.lua` loads provider `defaults.lua`, which runs shell and window bindings with `dofile` at every configuration load; the entry point then runs hardware and clipboard bindings with `dofile` before personal layers.
The registry table is created empty at each load; session bindings are staged until the personal binding layer finishes, and nothing is unbound by MirrorOS. Basis: the prototype observed
that runtime bindings do not survive a configuration reload, and Omarchy's `default/hypr/bootstrap.lua` clears its
own modules from `package.loaded` at each load, which indicates that the Lua state persists across reloads; `dofile`
therefore runs the files again where `require` would not. A repeated id or chord is a source error caught before
delivery by `tests/capabilities/desktop/hyprland-bindings.test.mjs`. Reload behavior in a real session is verified
only by the separately authorized session test, not by these sources. The master orientation shortcut checks the
layout receiving the message, so it does not dispatch `orientationnext` in other layouts. Super+Shift+Arrow swaps
tiled windows as upstream and moves floating windows by 32 logical pixels per press without adding a chord.

## Maintenance registration

Maintenance registers `omasnap` under [ADR 0039](../../../../../docs/adr/0039-installed-system-maintenance-boundary.md). The candidate revision's Hyprland configure capability remains responsible for the reviewed recipe and its installation. The rebuild identity covers `omasnap/PKGBUILD` (including pinned sources and inline patches) and `omasnap/build-omasnap`. The Hyprland `apply` script and separately delivered screenshot integration files are not package build inputs.

## Reserved and unbound

The Story 4.8 bar toggle uses SUPER+Alt+Space in place of SUPER+Shift+Space to avoid the Ferris Shift+Space
punctuation behavior. This reassigns the former Apps alias; SUPER+D still opens Apps.

Approved but not bound, because no owner implements the action yet: SUPER+Ctrl+I (idle-lock toggle; no owned
hypridle control),
SUPER+L / SUPER+Alt+L (workspace layout cycling), and the Story 4.5
editor keys and ALT+PRINT. SUPER+Shift+B and SUPER+Shift+Return open the default HTTPS handler;
SUPER+Shift+Alt+B requests its private window (plan 02-43, DEC-012/DEC-013). These chords use the MirrorOS
`browser-open` launcher rather than Omarchy's browser launcher. The file manager keys SUPER+Shift+F and SUPER+Alt+Shift+F are bound
to Strata (plan 02-35, DEC-015). SUPER+Ctrl+B is bound to the Bluetooth panel (plan 02-29,
last reserved Story 4.4 panel chord). SUPER+Ctrl+N is bound to the network panel (plan 02-28; DEC-038 replaces
DEC-006's W with N, as in Omarchy 4.5); Story 4.9 plan 01-05 uses SUPER+Ctrl+W to toggle Camera.
Hardware exclusions remain unbound:
SHIFT+XF86AudioPause / SHIFT+XF86AudioPlay (media source switching, TODO-013),
XF86TouchpadToggle / XF86TouchpadOn / XF86TouchpadOff (outside the slice), XF86Eject (outside the slice), and
XF86KbdBrightnessUp / XF86KbdBrightnessDown / XF86KbdLightOnOff (not delivered by the explored keyboard).
Final binding ownership across slices is Story 4.7.
