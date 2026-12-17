# Story 4.8 — Window management: decision log

## DEC-001
- **Question**: Does Hyprland window management (behavior, bindings, layout modes, appearance) fit in Story 4.8, and how is it scoped?
- **Context/Nuances**: Story 4.8 is the closure story (coherent look, frozen frequent-action list, first-login outcome). Window, workspace, monitor and scratchpad behavior and the binding conventions are owned by Story 4.3, which is not formally closed. `docs/epics.md` allows reviewed merges/reorders of intermediate work.
- **User Response**: Expand the scope inside Story 4.8; everything in a single plan, including the appearance review.
- **Decision**: One Story 4.8 plan covers window behavior, redefined key bindings, per-workspace layout modes (scrolling, master, dwindle) with cycling, per-mode configuration values, and the window appearance review including animations. The plan absorbs the Story 4.3 window/workspace/monitor/scratchpad criteria and binding conventions, and this absorption is recorded explicitly (see TODO-001).
- **Status**: Accepted

## DEC-002
- **Question**: What role does Omarchy play?
- **Context/Nuances**: The current pin in `capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md` is `7540bddee`; the local checkout `~/code/omarchy` is at `2ddeb691a`. Omarchy offers a whole-workspace floating mode with a dock.
- **User Response**: The latest Omarchy is a reference for ideas; copying or reusing is not expected and will be evaluated as the plan advances. Omarchy's floating layout mode (with dock) is not wanted.
- **Decision**: The latest Omarchy (`~/code/omarchy`, `2ddeb691a`) is an idea reference, not a code base. Only concrete derivations are attributed in `UPSTREAM.md`. Omarchy's whole-workspace floating layout mode with dock is excluded; the per-window floating toggle remains, so the frequent-action list is unaffected by this exclusion.
- **Status**: Accepted

## DEC-003
- **Question**: How is the per-workspace layout mode implemented and kept?
- **Context/Nuances**: Hyprland supports per-workspace layouts natively (`hl.workspace_rule({ workspace, layout })`) and reports each workspace's `tiledLayout`; an unknown layout name silently falls back to dwindle (Omarchy `default/hypr/workspace-modes.lua`). Omarchy persists one file per workspace under `$XDG_STATE_HOME/omarchy/workspace-layouts`.
- **User Response**: Achieve it from Hyprland with Lua and a per-workspace state; persistence across reboots is to be studied; a default behavior on failure is defined.
- **Decision**: Layout mode per workspace is handled by Lua inside the Hyprland process, with no daemon or resident process. Missing, corrupt or unknown state falls back to a defined default, and layout names are validated explicitly rather than relying on Hyprland's silent fallback. Persistence model and file granularity are open (TODO-002).
- **Status**: Accepted

## DEC-004
- **Question**: How does the work respect the compositor provider boundary (ADR 0011)?
- **Context/Nuances**: Hyprland is the provisional provider; the architectural capability is the Wayland compositor. The frequent-action list in `docs/mvp-scope.md` is action-level and excludes key bindings.
- **User Response**: Understood and agreed.
- **Decision**: New or changed actions are worded provider-neutrally in `docs/mvp-scope.md` (e.g. "Cycle the layout of the current workspace"). Bindings, Lua, state handling and layout names live only under `capabilities/desktop/compositor/providers/hyprland/`. No ADR is required while everything stays native Hyprland Lua.
- **Status**: Accepted

## DEC-005
- **Question**: How does the shell show the active layout?
- **Context/Nuances**: Reading the provider's internal state file from Quickshell would cross the provider boundary.
- **User Response**: Replace the current workspace icon with a shape: circle for scrolling, triangle for master, square for dwindle (default).
- **Decision**: The current workspace indicator in Quickshell shows the active layout by shape (circle = scrolling, triangle = master, square = dwindle/default), distinguishable without color. Quickshell obtains the layout from the compositor, not from the state file (see TODO-003).
- **Status**: Accepted

## DEC-006
- **Question**: Are animations kept?
- **Context/Nuances**: Story 4.8 requires each maintained deviation from upstream defaults to have daily value or negligible maintenance cost; disabling is a single setting.
- **User Response**: Prefers no animations, to be reviewed.
- **Decision**: Pending the appearance review; preference recorded for disabling animations.
- **Status**: Resolved by DEC-039

## TODO-001
- **Item**: Decide how the Story 4.3 absorption is recorded: a reviewed note in `docs/epics.md` or Story 4.3 attribution kept inside the plan.
- **Status**: Resolved by DEC-007

## TODO-002
- **Item**: Decide the persistence model (session-only in `$XDG_RUNTIME_DIR`, across reboots in `$XDG_STATE_HOME`, or declared per-workspace defaults) and whether state is one file or one per workspace.
- **Status**: Resolved by DEC-011

## TODO-003
- **Item**: Verify that the per-workspace layout is available to Quickshell through Hyprland IPC.
- **Status**: Resolved by DEC-012

## TODO-004
- **Item**: Decide whether the appearance review includes selecting the color palette (open in `docs/mvp-scope.md`) or limits itself to geometry and animation, using the current theme mechanism for colors.
- **Status**: Resolved by DEC-038

## DEC-007
- **Question**: How is the relationship between this plan and Story 4.3 recorded? (resolves TODO-001)
- **Context/Nuances**: Story 4.3 was delivered by plans 02-18 (prototype) and 02-19 (production); plan 02-19 Task 3 was accepted for bounded evidence, and `docs/procedures/desktop-shell.md` states "Story 4.3 closure remains unclaimed" because of DEC-029 (SUPER+mouse drag move/resize fail in the reference VM), the narrowed DEC-030 quiet-diagnostic exception, and unverified idle timing, tray, multi-output, suspend and hardware checks. `docs/epics.md` requires moved or merged work to be a reviewed update of `docs/epics.md`.
- **User Response**: Agreed with the recommendation.
- **Decision**: A reviewed update of `docs/epics.md` adds a note under Story 4.3 stating that its "manage windows, workspaces, monitors, and the scratchpad" criterion and the window-related binding conventions are revised by the Story 4.8 window-management plan, on the base delivered by plan 02-19, and that the remaining Story 4.3 closure items (DEC-030, idle timing, tray, multi-output, suspend, hardware qualification) stay with Story 4.3. A reciprocal line is added under Story 4.8. Acceptance criteria wording is not changed.
- **Status**: Accepted

## DEC-008
- **Question**: Which layouts are in the per-workspace set, which is the default, and in what order does the cycle run?
- **Context/Nuances**: Hyprland v0.57.0 source (`src/layout/algorithm/tiled/`) provides the tiled layouts dwindle, master, monocle and scrolling; the floating algorithm is separate and is the base of Omarchy's excluded floating mode (DEC-002). `defaults.lua` sets no `general.layout` (Hyprland default dwindle) and keeps `dwindle = { preserve_split = true }`; `SUPER+J` `togglesplit` is dwindle-specific. Layout-dependent bindings are handled in the binding review.
- **User Response**: Scrolling before master; monocle is also wanted, last in the cycle.
- **Decision**: The closed layout set is dwindle, scrolling, master and monocle. Dwindle is the global default and the failure fallback. A single forward cycle action runs dwindle → scrolling → master → monocle → dwindle; no reverse action. The indicator shape for monocle is open (TODO-006).
- **Status**: Accepted

## DEC-009
- **Question**: How is the recurring "Welcome to Hyprland"-style floating window avoided?
- **Context/Nuances**: Hyprland v0.57.0 has two such windows. `hyprland-welcome` (`WelcomeManager`) runs only with an autogenerated config. `hyprland-update-screen` (`VersionKeeperManager`) writes `0.0.0` to `$XDG_DATA_HOME/hyprland/lastVersion` on the first start without showing anything, shows on the next start and then after each minor version update, unless `ecosystem:no_update_news` is set. The user session already sets it in `defaults.lua`, but the SDDM greeter runs Hyprland with `greeter/hyprland.lua`, which does not, and `UPSTREAM.md` records the greeter configuration as unchanged. Omarchy's `default/splash/greeter.lua` sets `no_update_news` and `no_donation_nag`.
- **User Response**: Agreed.
- **Decision**: The plan adds `ecosystem.no_update_news = true` to the greeter Hyprland configuration (`greeter/hyprland.lua`) as original MirrorOS configuration. The diagnosis (update screen in the greeter instance) is probable and is confirmed in the reference VM, recording where the window appears and its exact title. Whether `no_donation_nag` is also set in the greeter is open (TODO-005).
- **Status**: Accepted

## TODO-005
- **Item**: Decide whether the greeter also sets `ecosystem.no_donation_nag`; the user session intentionally leaves donation prompts unchanged.
- **Status**: Resolved by DEC-010

## TODO-006
- **Item**: Choose the Quickshell indicator shape for monocle (extends DEC-005).
- **Status**: Resolved by DEC-018

## DEC-010
- **Question**: Is Hyprland's donation prompt also suppressed? (resolves TODO-005)
- **Context/Nuances**: `DonationNagManager` shows a floating popup twice a year, enabled by default (`ecosystem:no_donation_nag`). `UPSTREAM.md` records donation prompts in the user session as intentionally unchanged. In the greeter the popup would appear over the SDDM login with no user session.
- **User Response**: Disable it in both.
- **Decision**: `ecosystem.no_donation_nag = true` is set in both the greeter configuration (`greeter/hyprland.lua`) and the user session defaults (`defaults.lua`). The `UPSTREAM.md` "Update news" note is updated to cover both prompts and both instances, superseding its "Donation prompts … are unchanged" statement. Original MirrorOS configuration with a native option; no ADR. Personal layers can still override it. The existing `defaults.lua` regression test is updated.
- **Status**: Accepted

## DEC-011
- **Question**: Which persistence model and file granularity hold the per-workspace layout? (resolves TODO-002)
- **Context/Nuances**: Hyprland re-evaluates the Lua configuration on `hyprctl reload` and when a monitor is plugged in (Omarchy `workspace-modes.lua`), so Lua-side state and runtime workspace rules are presumably lost on reload (to be confirmed in the reference VM). Even session-only state therefore needs a file outside Lua. Alternatives: `$XDG_STATE_HOME` across reboots (Omarchy), or declared per-workspace defaults plus runtime state.
- **User Response**: Agreed with the recommendation.
- **Decision**: Session-only state: one file per workspace at `$XDG_RUNTIME_DIR/mirroros/workspace-layouts/<id>`. It survives configuration reloads and monitor hotplug and disappears at logout or reboot, so each session starts with every workspace in dwindle. One file per workspace avoids read-modify-write of a shared file and confines corruption to one workspace, which falls back to dwindle (DEC-003). Declared per-workspace defaults are not included and can be added later without breaking this model. The reload behavior is confirmed in the reference VM.
- **Status**: Accepted

## DEC-012
- **Question**: How does Quickshell obtain each workspace's active layout? (resolves TODO-003)
- **Context/Nuances**: In Hyprland v0.57.0, `hyprctl workspaces -j` includes `"tiledLayout"` per workspace (`src/ipc/s1/Commands.cpp`), the name of the algorithm the compositor actually applies; Quickshell exposes it through `HyprlandWorkspace.lastIpcObject` (already used for windows in `notifications/Service.qml`). Socket2 has no layout-change event, but the `event` dispatcher (`Actions::event`) posts `custom>>…`.
- **User Response**: Agreed.
- **Decision**: After changing a workspace layout, the cycle Lua emits a `custom` event with a MirrorOS prefix. `bar/widgets/Workspaces.qml` listens through `Hyprland.rawEvent`, calls `Hyprland.refreshWorkspaces()` and reads `tiledLayout`. Quickshell never reads the provider state file (DEC-004, DEC-005). An empty or unknown `tiledLayout` is shown as the dwindle square. The exact Lua dispatcher name (per the 0.57 stubs) and that `lastIpcObject` reflects `tiledLayout` after refresh are confirmed in the reference VM.
- **Status**: Accepted

## DEC-013
- **Question**: How does the existing workspace widget change the DEC-005/DEC-012 indicator design? (amends DEC-005 and DEC-012)
- **Context/Nuances**: `capabilities/desktop/shell/bar/widgets/Workspaces.qml` is adapted from Omarchy `shell/plugins/bar/widgets/Workspaces.qml` at `7075b61c` (MIT). It already shows the layout on the shown workspace with outline Nerd Font glyphs: circle U+F0765 for `scrolling`, triangle U+F0536 for Omarchy's excluded `floating`, square U+F14FB otherwise. It reads `tiledLayout` by running `hyprctl -j workspaces` (`modeProc`) with a per-workspace cache invalidated by `refresh()` on `configreloaded`, not through `lastIpcObject`. Its `cycleLayout()` click integration point is empty, and its comment refers to "Super + L", which is unbound in MirrorOS.
- **User Response**: Agreed; follow upstream as far as possible to diverge as little as possible.
- **Decision**: The indicator is built on the existing `Workspaces.qml` mechanism (process plus cache), not on `lastIpcObject`; the MirrorOS-prefixed `custom` event triggers `refresh()` like `configreloaded`. The triangle now means `master`, the `floating` branch is removed, `monocle` gets its own shape (TODO-006), and unknown values keep the dwindle square. Only the Lua `event` dispatcher name remains to confirm in the reference VM. Changes to this adapted widget stay as close as possible to the Omarchy upstream, with minimal, attributed deviations. Whether the click runs the cycle is open (TODO-007).
- **Status**: Accepted

## TODO-007
- **Item**: Decide whether clicking the shown workspace (`cycleLayout()`) runs the layout cycle.
- **Status**: Resolved by DEC-015

## DEC-014
- **Question**: Which cycle bindings, feedback and widget baseline follow from "follow upstream as far as possible"? (amends DEC-008 and DEC-013)
- **Context/Nuances**: Omarchy `2ddeb691a` binds `SUPER+L` (next), `SUPER+ALT+L` (back) and `XF86Display` to `omarchy-hyprland-workspace-layout-toggle`, which sends a self-replacing notification on each change. `Workspaces.qml` is not identical to upstream: its header documents deviations from `7075b61c` (no `monitors/workspaces` state file, `hl.dsp.focus` instead of `o.workspaces.focus`, `tiledLayout` via `hyprctl -j workspaces`, empty `cycleLayout()`, no `ShellIpc`), and `2ddeb691a` also moved `dispatch` to `Hyprland.dispatch`.
- **User Response**: Only `SUPER+L` to advance, no `SUPER+ALT+L`; notification agreed; keep the widget synchronized with upstream and change only what is necessary.
- **Decision**: `SUPER+L` advances the cycle; no reverse binding. Each layout change sends a self-replacing notification through the shared MirrorOS notification sender. `Workspaces.qml` is synchronized with Omarchy `2ddeb691a`, keeping only the already documented deviations and those this plan requires (glyphs, cycle, refresh); its header and `capabilities/desktop/shell/UPSTREAM.md` record the new pin.
- **Status**: Accepted

## DEC-015
- **Question**: Does the cycle run in a MirrorOS Bash helper, as upstream does? (amends DEC-003; resolves TODO-007)
- **Context/Nuances**: Omarchy's toggle script dates from 2026-02-28 (dwindle/scrolling on `SUPER+L`), before its floating mode (2026-10-11, whose logic lives in Lua `workspace-modes.lua`); it now applies the mode through `hyprctl eval` and orchestrates notification, i18n, shell refresh and CLI/menu use. `docs/architecture.md` assigns process composition and small bounded scripts to Bash and keeps Lua tool-local; Story 4.4 already uses owned Bash helpers over `hyprctl`. Shared helpers require multiple concrete callers.
- **User Response**: A MirrorOS Bash script makes sense to cover the notification and use from MirrorOS menus.
- **Decision**: A MirrorOS Bash helper under `capabilities/desktop/compositor/providers/hyprland/`, adapted from `omarchy-hyprland-workspace-layout-toggle` without the floating mode, applies the next layout through `hyprctl eval`, writes or removes the workspace state, sends the notification and refreshes the bar. It is invoked by `SUPER+L` and by clicking the shown workspace (`cycleLayout()`). Layout application and restoration remain Lua inside Hyprland, with no daemon. Whether a MirrorOS menu also offers the action is open (TODO-010).
- **Status**: Accepted

## DEC-016
- **Question**: What is the state format? (amends DEC-003 and DEC-011)
- **Context/Nuances**: Upstream stores `$XDG_STATE_HOME/omarchy/workspace-layouts/<id>.lua` containing `o.workspace_mode({ workspace = "<id>", mode = "<mode>" })`, loaded with `require` after extending `package.path`, and deletes the file when cycling onto the default. `o` is Omarchy's helper library. `$XDG_RUNTIME_DIR` is user-owned (0700) and Hyprland already executes the user's Lua configuration, so executing Lua state adds no new trust boundary.
- **User Response**: If an upstream Bash script is adapted, the state format should match upstream; returning to the default deleting the file is understood.
- **Decision**: One `.lua` file per workspace at `$XDG_RUNTIME_DIR/mirroros/workspace-layouts/<id>.lua`, containing a call to a MirrorOS-namespaced equivalent of `o.workspace_mode` (as `MirrorOSKeys` is namespaced). The function validates the mode against the closed set and the workspace as numeric. On configuration load each file is loaded with `pcall(dofile, …)`; a failing or invalid file is skipped and that workspace stays in dwindle. Cycling back to dwindle deletes the file, so no file means dwindle.
- **Status**: Accepted

## TODO-009
- **Item**: Choose the bar refresh mechanism after a layout change: an `IpcHandler` restoring upstream's `ShellIpc` refresh, or the `custom` event of DEC-012.
- **Status**: Resolved by DEC-017

## TODO-010
- **Item**: Decide whether a MirrorOS menu offers the layout cycle action.
- **Status**: Resolved by DEC-019

## DEC-017
- **Question**: How is the bar refreshed after a layout change? (resolves TODO-009; amends DEC-012 and DEC-013)
- **Context/Nuances**: `Ui/BarWidget.qml` already provides `broadcast(method)` to relay an IPC call to every bar instance, which upstream's `ShellIpc` refresh uses. The Hyprland provider already calls the shell through `qs ipc -p <shell> call <target> …` (`shell-bindings.lua`). Inherited module ids keep `omarchy.*`, but all 14 shell `IpcHandler` targets use short neutral names (`menu`, `osd`, `bluetooth`, `network`, `audio`, `clipboard`, `wallpaper`, …); an `omarchy.*` IPC target would set a new precedent.
- **User Response**: The omarchy name is kept only where it already existed; no new precedent is wanted.
- **Decision**: `Workspaces.qml` restores upstream's refresh block as `IpcHandler { target: "workspaces"; function refresh(): void { root.broadcast("refresh") } }`, following the neutral IPC target convention while the inherited `moduleName` `omarchy.workspaces` stays unchanged. After applying a layout, the Bash helper runs `qs ipc -p <shell> call workspaces refresh`, as `shell-bindings.lua` does. The `custom` event of DEC-012 is dropped; `tiledLayout` is still read from the compositor. If the shell is not running, the failed call has no effect on the already applied layout and state.
- **Status**: Accepted

## DEC-018
- **Question**: Which shape represents monocle in the workspace indicator? (resolves TODO-006; extends DEC-005)
- **Context/Nuances**: The widget uses outline Material Design Nerd Font glyphs (circle, triangle, rounded square). The monocle shape must differ by silhouette at bar size, not by color or fill; filled versus outline square is hard to tell apart.
- **User Response**: Rhombus.
- **Decision**: Monocle is shown as an outline rhombus (diamond) from the same Material Design Nerd Font family. The exact codepoint is fixed during implementation after confirming the glyph exists in the declared JetBrainsMono Nerd Font.
- **Status**: Accepted

## DEC-019
- **Question**: Does a MirrorOS menu offer the layout action? (resolves TODO-010)
- **Context/Nuances**: Omarchy's menu has no cycle entry; its "Appearance > Workspace Layout" selects the global default layout (`omarchy-hyprland-workspace-layout-default`). `MirrorMenu.js` has no layout entry. `KeybindingHelp.qml` can already run any binding by id (`MirrorOSKeys.dispatch`), so the `SUPER+L` binding becomes runnable from the shortcut reference without extra work.
- **User Response**: Agreed.
- **Decision**: No menu entry in this plan. The cycle is reachable through `SUPER+L`, the click on the shown workspace and the shortcut reference. A default-layout selector is not added because DEC-008 fixes dwindle as the default; it can be added later. The helper keeps two concrete callers (binding and click).
- **Status**: Accepted

## DEC-020
- **Question**: Which configuration values does each layout use?
- **Context/Nuances**: Omarchy `2ddeb691a` `default/hypr/looknfeel.lua` sets `general.layout = "dwindle"`, `dwindle = { preserve_split = true, force_split = 2 }`, `scrolling.column_width = 0.49` and `master.new_status = "master"`, and nothing for monocle. MirrorOS `defaults.lua` sets only `dwindle.preserve_split = true`. `force_split = 0` (Hyprland default) places new windows by pointer position.
- **User Response**: Use `"slave"` for master, since master is expected to keep one dominant window and send everything new to the stack; the rest as Omarchy.
- **Decision**: `defaults.lua` sets `general.layout = "dwindle"` explicitly (making the DEC-008 default visible), `dwindle = { preserve_split = true, force_split = 2 }` (new windows always split right/bottom, independent of the pointer), `scrolling.column_width = 0.49` (two columns per screen) and `master.new_status = "slave"` (deviation from Omarchy: new windows join the stack and the master stays). Monocle keeps Hyprland defaults. Values may be tuned in the reference VM during the plan.
- **Status**: Accepted

## DEC-021
- **Question**: What strategy governs the window binding review?
- **Context/Nuances**: `window-bindings.lua` follows Omarchy `tiling.lua`/`utilities.lua` at `7075b61c`. Upstream `2ddeb691a` removed `SUPER+P` pseudo, moved `SUPER+TAB` to next workspace (with `SUPER+SHIFT+TAB` previous and `SUPER+CTRL+TAB` former), changed `ALT+SHIFT+TAB`, turned `SUPER+grave` into a Quake console, and added script-backed bindings (close all, tiled fullscreen, pop out, window width save/restore, `XF86Display` layout cycle). The frequent action "Pin a window" has no binding today.
- **User Response**: Agreed.
- **Decision**: `tiling.lua` at `2ddeb691a` is the new base of `window-bindings.lua`. The documented MirrorOS deviations stay (global workspaces 1-10, `SUPER+TAB` back-and-forth). `SUPER+M` (dock minimize), `SUPER+U` (Omarchy agent workspace), `SUPER+ALT+L` and per-monitor workspaces (`o.workspaces`) are excluded. Bindings backed by Omarchy scripts are decided one by one and, when adopted, use MirrorOS Bash helpers in the Hyprland provider (as DEC-015).
- **Status**: Accepted

## DEC-022
- **Question**: Are `SUPER+CTRL+F` (tiled fullscreen) and `XF86Display` adopted?
- **Context/Nuances**: Upstream `omarchy-hyprland-window-tiled-fullscreen-toggle` toggles `fullscreen_state({ internal = 0, client = 2 })`: the application believes it is fullscreen while staying in its tile. `XF86Display` is a third layout-cycle binding upstream.
- **User Response**: Yes to tiled fullscreen; no to `XF86Display`.
- **Decision**: `SUPER+CTRL+F` toggles tiled fullscreen through an adapted MirrorOS Bash helper. `XF86Display` is not bound.
- **Status**: Accepted

## DEC-023
- **Question**: Is upstream's `ALT+SHIFT+TAB` change adopted?
- **Context/Nuances**: Omarchy `1f7c8c5e9` (2026-10-31): `cycle_next` walks the z-order vector and `bring_to_top` rotates the active window to its back, so raising while going backwards makes focus ping-pong between two windows. MirrorOS `ALT+SHIFT+TAB` runs `cycle_next({ next = false })` then `bring_to_top`, so it has this defect. The fix lowers the window being left (`alter_zorder({ mode = "bottom" })`) before stepping back. MirrorOS wraps each chord's dispatchers in one Lua function because a second dispatcher on the same chord had no visible effect in the Story 4.3 runtime test. `ALT+TAB` gains value with monocle, where only one window is visible.
- **User Response**: Review whether upstream fixes a current bug; adopt.
- **Decision**: `ALT+SHIFT+TAB` runs `alter_zorder({ mode = "bottom" })` on the active window and then `cycle_next({ next = false })` inside the existing function wrapper. `ALT+TAB` is unchanged.
- **Status**: Accepted

## DEC-024
- **Question**: Is upstream's Quake console adopted as the dropdown terminal?
- **Context/Nuances**: Omarchy `default/hypr/qconsole.lua` (~200 lines) is a `special:qconsole` workspace separate from the `SUPER+S` scratchpad: a top-anchored half-height overlay over the current workspace with `dim_special = 0.6`, a centered box when it holds one window, refit on monitor changes, seeded on first open by `hl.on("workspace.created")`; the bar fills its background while it is down. The maintainer uses i3's scratchpad for a dropdown tmux terminal on `CTRL+;`. MirrorOS uses layouts us and es; the physical semicolon key is `ñ` in es, so a `semicolon` keysym binding fails there, while `code:47` is layout-independent (upstream uses `code:49` for grave). The frequent action "Toggle the dropdown terminal scratchpad" is today covered only by the generic scratchpad.
- **User Response**: Adopt it, with `SUPER+;` and `SUPER+SHIFT+;`.
- **Decision**: Upstream's Quake console is adapted into the Hyprland provider. `SUPER + code:47` toggles it and `SUPER + SHIFT + code:47` moves the active window into it. On first open it is seeded with foot running tmux. It covers "Toggle the dropdown terminal scratchpad". The fate of `SUPER+grave`, the tmux session name, the bar integration and the key on the Ferris keyboard are open (TODO-011).
- **Status**: Accepted

## DEC-025
- **Question**: Is `CTRL+ALT+DELETE` (close all windows) adopted?
- **Context/Nuances**: Upstream `omarchy-hyprland-window-close-all` closes every client of the Hyprland session (not per workspace) through one `hyprctl --batch`, then focuses workspace 1; `--wait` waits for the owning processes. The chord is free in MirrorOS.
- **User Response**: Go ahead.
- **Decision**: `CTRL+ALT+DELETE` closes all windows of the session and focuses workspace 1 through an adapted MirrorOS Bash helper.
- **Status**: Accepted

## DEC-026
- **Question**: Is `SUPER+O` (pop out) adopted?
- **Context/Nuances**: Upstream `omarchy-hyprland-window-pop` floats the active window at 1300x900, centers it, pins it (it follows workspace changes on its monitor), raises it and tags it; pressing again unpins and retiles it. `SUPER+O` is free in MirrorOS.
- **User Response**: Wanted.
- **Decision**: `SUPER+O` toggles pop out through an adapted MirrorOS Bash helper. It covers the frequent action "Pin a window", which had no binding.
- **Status**: Accepted

## DEC-027
- **Question**: Are `SUPER+ALT+Home`/`SUPER+Home` (save/restore window width) adopted?
- **Context/Nuances**: Upstream `omarchy-hyprland-window-width` (~150 lines) persists widths per application and workspace in `$XDG_STATE_HOME`, mainly for the scrolling layout.
- **User Response**: Not needed for now.
- **Decision**: Not adopted.
- **Status**: Accepted

## DEC-028
- **Question**: Are upstream's bar and gap toggles adopted?
- **Context/Nuances**: Omarchy `utilities.lua`: `SUPER+SHIFT+SPACE` hides the bar without killing the shell (`omarchy-toggle-bar`, then a shell IPC `syncHidden`), `SUPER+SHIFT+BACKSPACE` removes window gaps (`window-no-gaps` Hyprland flag), and `SUPER+CTRL+ALT+F` "full screen desktop" does both together. Omarchy persists them as flags under `$XDG_STATE_HOME`. MirrorOS has no hidden-bar state; the bar is an ADR 0012 surface. The three chords are free in MirrorOS.
- **User Response**: Wanted.
- **Decision**: The three toggles are adopted: `SUPER+SHIFT+SPACE` (bar), `SUPER+SHIFT+BACKSPACE` (gaps) and `SUPER+CTRL+ALT+F` (both). The shell bar gains a hidden state and an `IpcHandler` with a neutral target. Persistence (session versus across sessions) and implementation are open (TODO-012).
- **Status**: Accepted

## DEC-029
- **Question**: Are all new bindings documented and available in the shortcut help?
- **Context/Nuances**: The shortcut help (`KeybindingHelp.qml`) is generated from the live bindings (`hyprctl binds -j`) registered through `MirrorOSKeys.bind`, which rejects duplicate ids and chords.
- **User Response**: Expected so.
- **Decision**: Every new or changed binding is registered through `MirrorOSKeys.bind` with a description, so it appears in the shortcut help. The plan verifies that every frequent action has a documented keyboard path.
- **Status**: Accepted

## TODO-011
- **Item**: Quake console details: the fate of `SUPER+grave` (today a scratchpad alias, upstream the console), the tmux session name, the bar integration, and whether `code:47` is reachable on the Ferris keyboard.
- **Status**: Resolved by DEC-036

## TODO-012
- **Item**: Bar/gap toggles: session-only or persistent across sessions, and their implementation in the shell and the Hyprland provider.
- **Status**: Resolved by DEC-037

## DEC-030
- **Question**: Is `SUPER+P` (pseudo window) kept?
- **Context/Nuances**: Omarchy `d8727865b` (2026-11-29) removed it: pseudotiling applies only to dwindle, shows no change unless the window's natural size is smaller than its tile, and leaves a sticky state that is easy to trip; `SUPER+T` and a single-window aspect toggle cover its use.
- **User Response**: Keep it for now; it does not get in the way.
- **Decision**: `SUPER+P` stays as a MirrorOS deviation from the `2ddeb691a` base, recorded in the `window-bindings.lua` header and `UPSTREAM.md`. It may be revisited later.
- **Status**: Accepted

## DEC-031
- **Question**: How does "Go to the next or previous workspace" get a keyboard path?
- **Context/Nuances**: Today the action is reachable only through `SUPER+mouse_down`/`SUPER+mouse_up`, so the Story 4.8 FR64 coverage check would fail. Upstream `2ddeb691a` uses `SUPER+TAB`/`SUPER+SHIFT+TAB` for next/previous and `SUPER+CTRL+TAB` for former; MirrorOS keeps `SUPER+TAB` as back-and-forth without variants. The maintainer's Ferris (`cradio`, `base.keymap`) sends `DSK_PREV = RG(G)` and `DSK_NEXT = RG(SEMI)` from the nav layer (Z and / positions); in MirrorOS `SUPER+G` is window grouping and `SUPER + code:47` is the dropdown console (DEC-024). `SUPER+Prior`/`SUPER+Next` are free.
- **User Response**: Option B: keep MirrorOS bindings and change the keyboard; the keyboard update is outside this plan.
- **Decision**: `SUPER+Prior` focuses the previous workspace and `SUPER+Next` the next one (`m-1`/`m+1`, as the wheel bindings), registered through `MirrorOSKeys.bind` with descriptions. `SUPER+TAB` stays back-and-forth. The frequent action stays in the list and is now covered. Remapping `DSK_PREV`/`DSK_NEXT` to `LG(PG_UP)`/`LG(PG_DN)` in `~/code/glove80-zmk-config` (shared by Ferris and Glove80) is the maintainer's task, outside this plan.
- **Status**: Accepted

## DEC-032
- **Question**: Does the Kanata Ferris map follow DEC-031 for sequential workspace navigation?
- **Context/Nuances**: `capabilities/system/keyboard/ferris.kbd` (ADR 0033) binds the nav-layer Z and / keys to a `SUPER`+wheel macro (`workspace-up`/`workspace-down` virtual keys), relying on Hyprland's `SUPER+mouse_up`/`mouse_down` (`m-1`/`m+1`). DEC-031 adds `SUPER+Prior`/`SUPER+Next` with the same dispatchers, and the maintainer remaps ZMK to them.
- **User Response**: Agreed.
- **Decision**: In `ferris.kbd`, nav-layer Z and / send `M-pgup`/`M-pgdn` instead of the `SUPER`+wheel macro, matching DEC-031 and the ZMK remap. Routine change within ADR 0033; the map comment and its test, if any, are updated. Hyprland's `SUPER`+wheel bindings are kept.
- **Status**: Accepted

## DEC-033
- **Question**: What happens to `SUPER+grave` and `SUPER+SHIFT+grave`? (partially resolves TODO-011)
- **Context/Nuances**: MirrorOS binds them as scratchpad aliases (same as `SUPER+S`/`SUPER+ALT+S`) from the `7075b61c` pin. Upstream `2ddeb691a` binds the same physical key (`code:49`, above Tab; `º` in es) to the Quake console. DEC-024 puts the console on `SUPER + code:47` and `SUPER + SHIFT + code:47`.
- **User Response**: Option A; `SUPER+SHIFT+;` is also kept.
- **Decision**: Following upstream, `SUPER + code:49` toggles the console and `SUPER + SHIFT + code:49` moves the active window into it, alongside `SUPER + code:47` and `SUPER + SHIFT + code:47` (DEC-024, unchanged). The grave scratchpad aliases are removed; the scratchpad keeps `SUPER+S` and `SUPER+ALT+S`.
- **Status**: Accepted

## DEC-034
- **Question**: Which tmux session does the dropdown console open? (partially resolves TODO-011)
- **Context/Nuances**: `SUPER+ALT+RETURN` opens foot with `tmux attach || tmux new -s Work`. Attaching the console to the same session would mirror it in two clients and shrink it to the half-height console.
- **User Response**: Name "qconsole".
- **Decision**: On first open the console is seeded with foot running `tmux new-session -A -s qconsole`: a dedicated session that is reattached if it exists, so closing and reopening the console window keeps its session. It does not interfere with `Work`; other sessions remain reachable through sesh.
- **Status**: Accepted

## DEC-035
- **Question**: Is upstream's bar integration with the Quake console ported? (partially resolves TODO-011)
- **Context/Nuances**: Upstream `Bar.qml` fills a transparent or glassy bar with the theme background while `special:qconsole` is shown (tracked from `activespecial` events), so the bar reads as the top of the console panel. MirrorOS `Bar.qml` explicitly excludes transparency and always renders opaque.
- **User Response**: Agreed.
- **Decision**: The bar integration is not ported; the opaque bar already provides the separation. It is revisited only if a transparent bar is ever added.
- **Status**: Accepted

## DEC-036
- **Question**: Which chords does the dropdown console use? (amends DEC-024 and DEC-033; resolves TODO-011)
- **Context/Nuances**: DEC-024 used `SUPER + code:47` (`;`) by mistake; the maintainer's i3 habit is `CTRL+;`. A global `CTRL+;` binding would capture a chord applications can use (foot supports the extended keyboard protocol, so e.g. Neovim can map `<C-;>`), and MirrorOS reserves `SUPER` for compositor actions apart from upstream's universal exceptions. No past incident in the project is known; the concern is preventive. On the Ferris, `grave` is the `S+X` combo in both ZMK (`combos.dtsi`) and Kanata (`(s x) grv`), and `A`/`F` are the GUI/Shift home-row mods.
- **User Response**: Keep only Omarchy's `SUPER+grave`.
- **Decision**: The console uses only upstream's chords: `SUPER + code:49` toggles it and `SUPER + SHIFT + code:49` moves the active window into it (the physical key above Tab, grave in us and `º` in es). `SUPER + code:47`, `SUPER + SHIFT + code:47` and `CTRL+;` are not bound; MirrorOS adds no console chord of its own. On the Ferris (ZMK and Kanata) it is reached by holding `A` (and `F` for Shift) plus the `S+X` combo, with no keymap change, verified during attended validation. The muscle-memory change from i3's `CTRL+;` is accepted by the maintainer.
- **Status**: Accepted

## DEC-037
- **Question**: Do the bar and gap toggles persist across sessions, and how are they implemented? (resolves TODO-012)
- **Context/Nuances**: Upstream persists them as flags under `$XDG_STATE_HOME/omarchy/toggles/`: gaps as a Hyprland Lua flag file copied in or removed and loaded with the configuration, the bar as a flag the shell watches plus an IPC nudge (`syncHidden`). Persisted focus modes could start a session without a bar for no visible reason, the hidden-state problem avoided for layouts (DEC-011).
- **User Response**: Session only.
- **Decision**: Toggles last for the session only. Gaps: a Lua flag file in `$XDG_RUNTIME_DIR/mirroros/toggles/`, loaded with `pcall` by the provider configuration so it survives reloads, created or removed and applied with `hyprctl eval` by a MirrorOS Bash helper. Bar: hidden state held by the shell behind an `IpcHandler` with the neutral target `bar`; hiding also releases the bar's reserved zone so windows take the space, and the shell keeps its own runtime flag so the state survives a shell restart within the session. Full screen desktop toggles both together with upstream's rule: it leaves the mode only when both halves are active, otherwise it turns both on.
- **Status**: Accepted

## DEC-038
- **Question**: Does the appearance review select the color palette? (resolves TODO-004)
- **Context/Nuances**: `capabilities/visual/theme/` publishes one theme, `default` (Osaka Jade adapted from Omarchy), consumed by the shell, foot, GTK3/4, libadwaita (ADR 0034), hyprlock and Neovim. The Hyprland provider resolves `default/hyprland.lua`, validates only `active_border`/`inactive_border` (`theme-validation.lua`) and falls back to provider literals. `docs/mvp-scope.md` still lists "Coherent color palette across components" as "open — selected by Story 4.8".
- **User Response**: Agreed.
- **Decision**: This plan does not select the palette; that cross-component selection is a separate Story 4.8 plan. This plan consumes the existing theme mechanism unchanged. If the appearance review needs new Hyprland colors (e.g. group bar colors, today Hyprland defaults), it extends the validated subset in the theme's `hyprland.lua` and the provider's `theme-validation.lua`, with palette-derived values and consistency tests as for borders. The palette row in `docs/mvp-scope.md` is left unchanged.
- **Status**: Accepted

## DEC-039
- **Question**: How are animations configured? (resolves DEC-006)
- **Context/Nuances**: MirrorOS sets no animations today (Hyprland defaults; the greeter disables them). Upstream `2ddeb691a` `looknfeel.lua` defines five curves (`easeOutQuint`, `easeInOutCubic`, `linear`, `almostLinear`, `quick`) and leaves for `global`, `border`, `windows`/`windowsIn`/`windowsOut` (`popin 87%`), `fadeIn`/`fadeOut`/`fade`, `layers`/`layersIn`/`layersOut`/`fadeLayersIn`/`fadeLayersOut`, with `fadeSwitch`, `workspaces` and `monitorAdded` disabled; `qconsole.lua` adds `specialWorkspaceIn` (`slide top`) and `specialWorkspaceOut` (`slide bottom`). `animations.enabled = false` is a master switch that also disables the console. Explicit leaves override inherited ones, and `specialWorkspace` is shared by every special workspace, including the `SUPER+S` scratchpad.
- **User Response**: Keep animations enabled by default and decide during the VM test; prefer variables that select the combinations from a single place.
- **Decision**: Upstream's animation configuration (five curves, `looknfeel.lua` leaves and the two console leaves) is ported to a provider-owned file attributed in `UPSTREAM.md`. A single mode variable at its top selects the combination: `"all"` (default, all upstream animations), `"console"` (master switch on, `global` disabled, only `specialWorkspaceIn`/`specialWorkspaceOut` enabled) or `"none"` (`animations.enabled = false`). An unknown value is treated as `"all"` with a warning in the Hyprland log. The final mode is decided in the reference VM by changing only that variable. `"console"` also animates the `SUPER+S` scratchpad, which is checked in the VM. Personal layers can still override animations.
- **Status**: Accepted

## DEC-040
- **Question**: Which window geometry and decoration values are used?
- **Context/Nuances**: Hyprland v0.57.0 defaults: `border_size` 1, `gaps_in` 5, `gaps_out` 20, `rounding` 0, `shadow.enabled` true, `blur.enabled` true, `resize_on_border` false, `extend_border_grab_area` 15, `hover_icon_on_border` true. Omarchy `2ddeb691a`: border 2, gaps 5/10, rounding 0, shadow off, blur off, `resize_on_border` true, `extend_border_grab_area` 8, `hover_icon_on_border` true. MirrorOS sets border 2 and blur off only, so it has 20 px outer gaps, shadows and no border resizing.
- **User Response**: Agreed.
- **Decision**: `defaults.lua` adopts upstream values: `gaps_in = 5`, `gaps_out = 10`, explicit `rounding = 0`, `shadow.enabled = false`, `resize_on_border = true`, `extend_border_grab_area = 8`, `hover_icon_on_border = true`; `border_size = 2` and disabled blur stay. The gap toggle (DEC-028/DEC-037) switches between these gaps and 0. Values may be tuned in the reference VM.
- **Status**: Accepted

## TODO-013
- **Item**: Review every individual option of each layout (dwindle, scrolling, master, monocle) with its purpose, decide values, and review the bindings used per layout to decide whether any global binding should be layout-specific or vice versa. Scheduled after opacity and group bar.
- **Status**: Resolved by DEC-053

## DEC-041
- **Question**: How is window opacity applied?
- **Context/Nuances**: Omarchy keeps windows opaque by default and applies `0.985 0.96` through a window rule (`o.transparent_window`) only to terminals/TUIs, a few named apps and windows tagged `transparent`; `SUPER+BACKSPACE` (`omarchy-hyprland-window-transparency-toggle`) tags the focused window or toggles its `opaque` property. MirrorOS sets `active_opacity = 0.985` and `inactive_opacity = 0.96` globally "without application-specific exceptions", so browsers, PDF, video and image viewers are slightly translucent. `SUPER+BACKSPACE` is free in MirrorOS.
- **User Response**: Option A, follow upstream.
- **Decision**: Global opacity returns to Hyprland's default 1. A window rule applies `0.985 0.96` to foot and to windows tagged `transparent`. `SUPER+BACKSPACE` toggles transparency on the focused window through an adapted MirrorOS Bash helper. The `UPSTREAM.md` statement about global opacity is updated.
- **Status**: Accepted

## DEC-042
- **Question**: How do window groups (tabs) look?
- **Context/Nuances**: MirrorOS sets only `group.groupbar.font_family = "monospace"`; everything else is Hyprland v0.57.0 default, including yellow group borders (`0x66ffff00` active, `0x66777700` inactive) that clash with the palette. Upstream `2ddeb691a` reuses the window border colors for group borders and sets the group bar to `font_size = 12`, `font_family = "monospace"`, `font_weight_active = "ultraheavy"`, `font_weight_inactive = "normal"`, `indicator_height = 1`, `indicator_gap = 5`, `height = 22`, `gaps_in = 5`, `gaps_out = 0`, `text_color = "rgb(ffffff)"`, `text_color_inactive = "rgba(ffffff90)"`, `col.active = "rgba(00000040)"`, `col.inactive = "rgba(00000020)"`, `gradients = true`, `gradient_rounding = 0`, `gradient_round_only_edges = false`.
- **User Response**: Agreed.
- **Decision**: Group borders (`group.col.border_active`/`border_inactive`) reuse the two theme-provided window border colors, so the validated theme subset (DEC-038) does not grow. The group bar adopts upstream's values verbatim, including its palette-neutral colors. Values may be tuned in the reference VM.
- **Status**: Accepted

## DEC-043
- **Question**: Which dwindle options are set? (TODO-013, part 1)
- **Context/Nuances**: Hyprland v0.57.0 dwindle options and defaults: `force_split` 0, `preserve_split` false, `smart_split` false, `smart_resizing` true, `permanent_direction_override` false, `special_scale_factor` 1, `split_width_multiplier` 1, `use_active_for_splits` true, `default_split_ratio` 1, `split_bias` 0, `precise_mouse_move` false. Omarchy `2ddeb691a` sets only `preserve_split = true` and `force_split = 2`, and binds no `preselect`. Dwindle layout messages: `togglesplit` (bound to `SUPER+J`), `swapsplit`, `rotatesplit`, `preselect` (direction of the next window, like i3 `split h`/`split v`, one-shot unless `permanent_direction_override`), `splitratio`, `movetoroot`.
- **User Response**: Agreed.
- **Decision**: Dwindle sets only `force_split = 2` and `preserve_split = true` (DEC-020), identical to upstream; every other option keeps Hyprland's default, including `permanent_direction_override = false`. Dwindle-specific bindings, including a possible i3-like `preselect`, are decided in the per-layout binding review.
- **Status**: Accepted

## DEC-044
- **Question**: Which scrolling options are set? (TODO-013, part 2)
- **Context/Nuances**: Hyprland v0.57.0 scrolling options and defaults: `fullscreen_on_one_column` true, `column_width` 0.5, `focus_fit_method` 1 (`fit`; 0 `center`), `follow_focus` 1, `follow_min_visible` 0.4, `explicit_column_widths` `0.333, 0.5, 0.667, 1.0`, `direction` `right`, `wrap_focus` true, `wrap_swapcol` true. Omarchy `2ddeb691a` sets only `column_width = 0.49`, leaving room for gaps so two columns fit. Scrolling layout messages: `colresize` (including `+conf`/`-conf`), `move`, `swapcol`, `focus`, `fit`, `fit_into_view`, `center`, `promote`, `consume`, `expel`, `consume_or_expel`, `inhibit_scroll`.
- **User Response**: Agreed.
- **Decision**: Scrolling sets only `column_width = 0.49` (DEC-020), identical to upstream; every other option keeps Hyprland's default. Scrolling-specific bindings are decided in the per-layout binding review.
- **Status**: Accepted

## DEC-045
- **Question**: Which master options are set? (TODO-013, part 3)
- **Context/Nuances**: Hyprland v0.57.0 master options and defaults: `new_status` `slave`, `mfact` 0.55, `orientation` `left`, `new_on_top` false, `new_on_active` `none`, `allow_small_split` false, `special_scale_factor` 1, `slave_count_for_center_master` 2, `center_master_fallback` `left`, `center_ignores_reserved` false, `smart_resizing` true, `drop_at_cursor` true, `always_keep_position` false, `focus_master_on_close` false. Omarchy `2ddeb691a` sets only `new_status = "master"`. Master layout messages: `swapwithmaster`, `focusmaster`, `addmaster`, `removemaster`, `mfact`, `orientationleft/right/top/bottom/center/next/prev/cycle`, `cyclenext`, `cycleprev`, `swapnext`, `swapprev`, `rollnext`, `rollprev`.
- **User Response**: Agreed.
- **Decision**: Master sets only `new_status = "slave"` (DEC-020), written explicitly although it equals Hyprland's default, to document the intentional deviation from upstream's `master` and guard against a default change. Every other option keeps Hyprland's default. Master-specific bindings are decided in the per-layout binding review.
- **Status**: Accepted

## DEC-046
- **Question**: What is configured for monocle and for the options common to all layouts? (TODO-013, part 4)
- **Context/Nuances**: Hyprland v0.57.0 monocle has no options; its layout messages are `cyclenext` and `cycleprev`. Common `layout:` options: `single_window_aspect_ratio` (unset; coerces a lone window to a centered aspect ratio, useful on ultrawide monitors) and `single_window_aspect_ratio_tolerance` (0.1). Omarchy leaves the ratio unset and offers it as a toggle (`SUPER+CTRL+BACKSPACE`) and a commented example.
- **User Response**: Agreed.
- **Decision**: Monocle stays unconfigured. `single_window_aspect_ratio` is not set and its toggle is not adopted; it can be added if an ultrawide monitor is used. Monocle-specific bindings are decided in the per-layout binding review.
- **Status**: Accepted

## DEC-047
- **Question**: How are layout-specific bindings organized? (TODO-013, part 5)
- **Context/Nuances**: Global bindings behave per layout (to confirm in the VM): directional focus and swap work in dwindle, scrolling (across columns) and master, but monocle shows one window, so `ALT+TAB` is its focus path; resize changes split, column width or `mfact`; `SUPER+J` `togglesplit` only acts in dwindle. Unbound layout actions: dwindle `preselect`/`swapsplit`/`rotatesplit`; scrolling `colresize +conf/-conf`, `consume`/`expel`, `center`, `fit`, `promote`; master `swapwithmaster`, `focusmaster`, `addmaster`/`removemaster`, orientation; monocle `cyclenext`/`cycleprev`. Alternative: context-sensitive chords whose Lua function dispatches by the active workspace layout.
- **User Response**: Option A.
- **Decision**: Layout-specific actions use dedicated global chords that do nothing in other layouts, as upstream does with `SUPER+J`, so each shortcut-help row describes one action. Only actions intended for daily use are bound, chosen layout by layout.
- **Status**: Accepted

## DEC-048
- **Question**: What happens when focus moves to another window while one is fullscreen or maximized?
- **Context/Nuances**: Hyprland v0.57.0 `misc:on_focus_under_fullscreen`: 0 `ignore`, 1 `take_over` (the newly focused tiled window replaces the fullscreen one), 2 `exit_fullscreen` (default; MirrorOS today). Omarchy `2ddeb691a` sets 1. `ALT+TAB` (`cycle_next`) works in every layout. Tiled fullscreen (`SUPER+CTRL+F`) is client-only and unaffected; "full screen desktop" keeps windows tiled.
- **User Response**: Agreed.
- **Decision**: `misc.on_focus_under_fullscreen = 1` (`take_over`), as upstream: with a fullscreen or maximized window, `ALT+TAB` or any focus change to a tiled window makes that window take over the fullscreen or maximized state. `misc.exit_window_retains_fullscreen` keeps its default 0. Verified in the reference VM.
- **Status**: Accepted

## DEC-049
- **Question**: Which dwindle-specific bindings exist? (TODO-013, part 6)
- **Context/Nuances**: Only `SUPER+J` (`togglesplit`) is bound, as upstream. Candidates: `preselect` (i3-like `split h`/`split v` before opening), `swapsplit`, `rotatesplit`. `force_split = 2` makes placement predictable, `togglesplit` corrects orientation after opening, and `SUPER+SHIFT+arrows` covers swapping halves.
- **User Response**: Go with the recommendation.
- **Decision**: Dwindle keeps only `SUPER+J` (`togglesplit`), identical to upstream; `preselect`, `swapsplit` and `rotatesplit` are not bound.
- **Status**: Accepted

## DEC-050
- **Question**: Which scrolling-specific bindings exist? (TODO-013, part 7)
- **Context/Nuances**: Upstream binds nothing for scrolling. Global focus/swap move across columns and `SUPER+-/=` changes column width. In Hyprland v0.57.0: `colresize +conf/-conf` cycles `explicit_column_widths`; `consume_or_expel` moves the window into the adjacent column or out to its own; `center` scrolls the tape to center the active column without resizing; `fit active|expand|all|toend` resizes columns to full width, remaining visible space, all columns equally, or current-to-last; `fit_into_view` already happens on focus (`follow_focus = 1`); `promote` takes the focused window out to its own column, as `consume_or_expel` does for a shared column. Scrolling options are global, not per monitor, so `focus_fit_method = 0` would auto-center on the laptop too. Free chords: `SUPER+R`, `SUPER+SHIFT+R`, `SUPER + code:34`, `SUPER + code:35`, `SUPER+ALT+C` (`SUPER+C` universal copy, `SUPER+CTRL+C` capture menu, `SUPER+CTRL+ALT+C` screenshot). Reminders use `SUPER+CTRL+R`, `SUPER+CTRL+ALT+R`, `SUPER+SHIFT+CTRL+R`.
- **User Response**: Agreed; center is useful on an external ultrawide monitor.
- **Decision**: `SUPER+R`/`SUPER+SHIFT+R` cycle the next/previous preset column width (`colresize +conf`/`-conf`); `SUPER + code:34`/`SUPER + code:35` run `consume_or_expel` left/right; `SUPER+ALT+C` centers the active column. `fit` and `promote` stay unbound (covered by automatic behavior, preset widths or `consume_or_expel`); `fit all` is added only if missed in the VM. `focus_fit_method` stays 1. This extends upstream, which has no scrolling bindings. Physical key codes keep the chords layout-independent; bracket reachability on the Ferris is checked in the VM. Proximity of `SUPER+SHIFT+R` to clearing reminders is accepted.
- **Status**: Accepted

## DEC-051
- **Question**: Which master-specific bindings exist? (TODO-013, part 8)
- **Context/Nuances**: Upstream binds nothing for master. Global focus/swap reach master and stack, and `SUPER+-/=` changes `mfact`. Unbound: `swapwithmaster` (dwm/xmonad "make this the big one"), `focusmaster`, `addmaster`/`removemaster`, orientation (`orientationnext` through left/top/right/bottom/center; center suits ultrawide monitors). `cyclenext`/`rollnext` are covered by `ALT+TAB`. Free chords: `SUPER+M`, `SUPER+SHIFT+M`, `SUPER+ALT+M`, `SUPER+CTRL+M`, `SUPER+CTRL+RETURN`; upstream's `SUPER+M` dock minimize is excluded in MirrorOS.
- **User Response**: Agreed.
- **Decision**: `SUPER+M` runs `swapwithmaster` and `SUPER+SHIFT+M` runs `orientationnext`. `focusmaster` and `addmaster`/`removemaster` stay unbound. Reusing `SUPER+M` with a different meaning than upstream is accepted because upstream's action does not exist in MirrorOS.
- **Status**: Accepted

## DEC-052
- **Question**: Can one chord "promote" the focused window in every layout? (amends DEC-047, DEC-050 and DEC-051)
- **Context/Nuances**: Equivalent promote actions exist per layout in Hyprland v0.57.0: dwindle `movetoroot` (the window takes one half of the screen at the tree root), master `swapwithmaster`, scrolling `center`; monocle needs none. The 0.57 Lua API does not expose a workspace's layout (`hl.get_active_workspace` lacks it); `hyprctl activeworkspace -j` reports `tiledLayout`. Upstream's `SUPER+U` toggles Omarchy's hidden `special:agent` workspace for its AI agents, excluded by DEC-021.
- **User Response**: Agreed, on `SUPER+M`.
- **Decision**: `SUPER+M` is the context-sensitive "Promote window" action, the single explicit exception to DEC-047: `movetoroot` in dwindle, `swapwithmaster` in master, `center` in scrolling, nothing in monocle. A provider Bash helper reads `tiledLayout` from `hyprctl activeworkspace -j` and does nothing for an unknown layout. `SUPER+ALT+C` is dropped because centering is now part of promote. `SUPER+SHIFT+M` (master orientation) stays. The shortcut help shows one row whose description states that it depends on the layout. Verified in the reference VM in all four layouts.
- **Status**: Accepted

## DEC-053
- **Question**: Does monocle get bindings, and does any binding change between global and layout-specific? (resolves TODO-013)
- **Context/Nuances**: `ALT+TAB`/`ALT+SHIFT+TAB` already cycle every window (`cycle_next`), matching monocle's `cyclenext`/`cycleprev`; `SUPER+M` does nothing in monocle. Layout-specific chords: `SUPER+J` (dwindle), `SUPER+R`/`SUPER+SHIFT+R` and `SUPER + code:34`/`code:35` (scrolling), `SUPER+SHIFT+M` (master). Context-sensitive: `SUPER+M`. All others are global and work in every layout except directional focus in monocle, covered by `ALT+TAB`.
- **User Response**: Agreed.
- **Decision**: Monocle has no bindings of its own. No global binding becomes layout-specific and none the other way round. The actual behavior of global bindings in scrolling and monocle is confirmed in the reference VM.
- **Status**: Accepted

## DEC-054
- **Question**: Which new actions enter the frequent-action list in `docs/mvp-scope.md`?
- **Context/Nuances**: The list holds frequent actions worded provider-neutrally (DEC-004); Story 4.8 freezes it and checks every action for a keyboard path (FR64). Adding actions before Story 4.8 completes is a reviewed update. Pop out already covers "Pin a window" and the dropdown console covers "Toggle the dropdown terminal scratchpad".
- **User Response**: Agreed.
- **Decision**: A reviewed update citing Story 4.8 adds three actions to "Windows and workspaces": "Cycle the layout of the current workspace", "Promote the focused window to the main position" and "Toggle a distraction-free desktop (hide the bar and window gaps)". Existing actions are unchanged. Close all windows, tiled fullscreen, transparency, preset column widths, consume/expel and master orientation keep their bindings and shortcut-help rows but are not listed as frequent.
- **Status**: Accepted

## DEC-055
- **Question**: How is the plan verified?
- **Context/Nuances**: Earlier plans (typography, 02-19, 02-40) combined host contracts, reference-VM configure runs in both execution contexts, an attended checkpoint and secret-free ignored evidence. The Epic 4 common contract requires each slice to work in both the running system and the installer target root. New files are installed by existing configure steps already proven in the target root; the typography plan covered both contexts through host contracts.
- **User Response**: Agreed, except the installer context: a running-system VM run is enough.
- **Decision**: Host contracts cover the binding registry (no duplicates, descriptions), layout-state validation and dwindle fallback, the Bash helpers (layout cycle, promote, pop out, close all, tiled fullscreen, transparency, toggles), the animation mode (`all`/`console`/`none`, unknown to `all`), `no_update_news`/`no_donation_nag` in greeter and session, the Kanata map and `qmllint` of the shell changes, plus target-root application, which is covered by these contracts only. The reference VM runs configure on the running system only, then a second run without changes, and confirms DEC-009, DEC-011, DEC-048 and DEC-053, selects the DEC-039 animation mode and tunes values; no clean installation or installer-context run. An attended VM checkpoint covers the layout cycle with indicator and notification, the console, the toggles, pop out, promote, a shell restart with the bar hidden and the shortcut help. On the T14s only chord reachability from ZMK and Kanata is checked, without claiming hardware qualification. Evidence is secret-free under ignored `evidence/`.
- **Status**: Accepted
