# Story 4.8 — Window management: consolidated plan

## Scope

A single Story 4.8 plan delivers the window-management experience of the daily environment: window behavior,
redefined key bindings, per-workspace layout modes (dwindle, scrolling, master and monocle) with a cycling action, the
configuration values of each mode, and a review of window appearance including animations. It absorbs the Story 4.3
criteria for windows, workspaces, monitors and the scratchpad together with the binding conventions [DEC-001].

Story 4.3 was delivered by plans 02-18 and 02-19 but its closure remains unclaimed. A reviewed update of
`docs/epics.md` notes under Story 4.3 that its window, workspace, monitor and scratchpad criterion and the
window-related binding conventions are revised by this plan on the 02-19 base, while its other closure items (the
DEC-030 quiet-diagnostic exception, idle timing, tray, multi-output, suspend and hardware qualification) stay with
Story 4.3; a reciprocal line goes under Story 4.8 and no acceptance criterion is reworded.
[DEC-007].

## Reference

The latest Omarchy (`~/code/omarchy`, `2ddeb691a`) is used as a source of ideas, not as code to copy. Only concrete
derivations are attributed in the provider's `UPSTREAM.md`. Omarchy's whole-workspace floating mode with a dock is
excluded, while the per-window floating toggle remains [DEC-002]. Where MirrorOS already adapts an Omarchy component
or adapts one for this plan (the workspace widget and the layout helper), it stays as close to upstream as possible
and keeps only minimal, attributed deviations [DEC-013, DEC-014, DEC-015, DEC-016].

## Layout modes

Each workspace carries its own layout, applied and restored by Lua inside the Hyprland process through native
workspace rules, with no daemon or resident process. Layout names are validated explicitly because Hyprland silently
falls back to dwindle on unknown names, and missing or corrupt state falls back to a defined default [DEC-003].

The layout set is closed to four of Hyprland 0.57's tiled layouts: dwindle, scrolling, master and monocle. Dwindle is
the global default and the failure fallback, and the cycle runs dwindle → scrolling → master → monocle → dwindle.
Bindings that only make sense in one layout, such as dwindle's split toggle, are settled in the binding review
[DEC-008]. `SUPER+L` advances the cycle and there is no reverse binding; Omarchy's `SUPER+ALT+L` is not adopted. Each
change sends a self-replacing notification through the shared MirrorOS notification sender [DEC-014].

Each press is orchestrated by a MirrorOS Bash helper in the Hyprland provider, adapted from Omarchy's
`omarchy-hyprland-workspace-layout-toggle` without its floating mode, as the architecture assigns process composition
to Bash. The helper applies the next layout through `hyprctl eval`, writes or removes the workspace state, sends the
notification and refreshes the bar. `SUPER+L` and a click on the shown workspace invoke it [DEC-015]. No menu entry
is added: the shortcut reference can already run the binding, and a default-layout selector like Omarchy's would
contradict the fixed dwindle default [DEC-019].

Because Hyprland re-evaluates its Lua configuration on reload and on monitor hotplug, the choice is kept outside Lua
in one file per workspace under `$XDG_RUNTIME_DIR/mirroros/workspace-layouts/`. State lasts for the session only: it
survives reloads and hotplug, disappears at logout or reboot, and every session starts in dwindle. Per-workspace
files avoid rewriting shared state and confine corruption to a single workspace. Declared per-workspace defaults are
left out and can be added later; the reload behavior is confirmed in the reference VM [DEC-011].

The state format follows upstream: each `<id>.lua` file holds a call to a MirrorOS-namespaced equivalent of Omarchy's
`o.workspace_mode`, which validates the mode against the closed set and the workspace as numeric. On configuration
load every file is loaded with `pcall(dofile, …)`, so a failing or invalid file leaves its workspace in dwindle.
Cycling back to dwindle deletes the file, so the absence of a file means dwindle. Executing this Lua adds no trust
boundary, since the runtime directory is user-owned and Hyprland already runs the user's Lua configuration [DEC-016].

## Layout configuration

The provider defaults set `general.layout = "dwindle"` explicitly, so the default is visible in configuration. Dwindle
keeps `preserve_split` and adds `force_split = 2`, so new windows always split to the right or bottom regardless of the
pointer. Scrolling uses Omarchy's `column_width = 0.49`, fitting two columns per screen. Master deviates from Omarchy
with `new_status = "slave"`: the master window keeps dominating and every new window joins the stack. Monocle keeps
Hyprland's defaults, and all values may be tuned in the reference VM [DEC-020]. After reviewing every dwindle option,
only those two are set, identical to upstream; whether dwindle gains i3-like `preselect` bindings is left to the
per-layout binding review [DEC-043]. Scrolling likewise sets only its column width, identical to upstream, with every
other option at Hyprland's default [DEC-044]. Master sets only `new_status = "slave"`, written explicitly even though it
equals Hyprland's default, to record the deliberate deviation from upstream [DEC-045]. Monocle has no options, and the common single-window
aspect ratio is neither set nor offered as a toggle [DEC-046].

## Bindings

The binding review takes Omarchy's `tiling.lua` at `2ddeb691a` as the new base of `window-bindings.lua`, keeping the
documented MirrorOS deviations (global workspaces 1-10 and `SUPER+TAB` back-and-forth) and excluding the dock
minimize, the Omarchy agent workspace, the reverse layout cycle and per-monitor workspaces. Script-backed upstream
bindings are decided one by one and, when adopted, become MirrorOS Bash helpers in the Hyprland provider [DEC-021].
`SUPER+P` pseudotiling, which upstream removed, is kept as a recorded MirrorOS deviation because it does no harm
[DEC-030]. `SUPER+TAB` stays back-and-forth, and `SUPER+Prior`/`SUPER+Next` move to the previous/next workspace,
giving "Go to the next or previous workspace" the keyboard path it lacked; the maintainer remaps his Ferris
navigation keys to these chords outside this plan [DEC-031]. The Kanata Ferris map sends the same chords from its
nav-layer Z and / keys instead of emulating `SUPER`+wheel, as a routine change within ADR 0033 [DEC-032].
`SUPER+CTRL+F` toggles tiled fullscreen, in which the application believes it is fullscreen while keeping its tile;
`XF86Display` is not bound [DEC-022]. `ALT+SHIFT+TAB` adopts upstream's fix for focus ping-ponging between two
windows by lowering the window being left before stepping back, inside the existing function wrapper [DEC-023].

Upstream's Quake console is adapted as the dropdown terminal: a dimmed, top-anchored half-height special workspace
over the current one, seeded with foot running tmux on first open. It covers the frequent action "Toggle the dropdown
terminal scratchpad" [DEC-024]. It uses only upstream's chords on the physical key above Tab, so they work in both the
us and es layouts: `SUPER + code:49` toggles it and `SUPER + SHIFT + code:49` sends the active window into it,
replacing the former grave scratchpad aliases, while the scratchpad keeps `SUPER+S` and `SUPER+ALT+S`
[DEC-033, DEC-036]. No MirrorOS chord is added: `SUPER+;` was a mistake and `CTRL+;` would capture a chord
applications can use. On the Ferris the chords are reached through the GUI and Shift home-row mods plus the existing
`S+X` grave combo, without keymap changes, and are verified during attended validation [DEC-036]. The console's foot
runs `tmux new-session -A -s qconsole`, a dedicated session that survives closing the console window and stays apart
from the `Work` session [DEC-034]. Upstream's bar fill while the console is down is not ported, because the MirrorOS
bar is always opaque [DEC-035].

`CTRL+ALT+DELETE` closes every window of the session and returns to workspace 1 [DEC-025]. `SUPER+O` pops the active
window out as a centered, pinned floating window that follows workspace changes, and pops it back in; it covers the
frequent action "Pin a window", which had no binding [DEC-026]. Upstream's window width save and restore is not
adopted [DEC-027]. `SUPER+SHIFT+SPACE` hides the bar, `SUPER+SHIFT+BACKSPACE` removes window gaps and
`SUPER+CTRL+ALT+F` does both [DEC-028]. They last for the session only, so no login starts in a focus mode left from
an earlier session. The gap flag is a runtime Lua file that the provider configuration loads with `pcall`, written
or removed and applied by a MirrorOS Bash helper. The bar's hidden state belongs to the shell, behind a neutral `bar`
`IpcHandler`; hiding releases the reserved zone, and a runtime flag of the shell's own keeps the state across a shell
restart. Full screen desktop leaves the mode only when both halves are active and otherwise turns both on, as
upstream does [DEC-037].

Every new or changed binding is registered through `MirrorOSKeys.bind` with a description, so the generated shortcut
help lists it and duplicates are rejected, and the plan verifies that every frequent action has a keyboard path
[DEC-029].

Layout-specific actions get dedicated global chords that do nothing in other layouts, as upstream's `SUPER+J` does,
rather than context-sensitive chords, and only actions meant for daily use are bound [DEC-047]. `ALT+TAB` works in every
layout, and with a fullscreen or maximized window the newly focused window takes over that state, as upstream
configures, so cycling keeps a full-screen view [DEC-048]. Dwindle keeps only `SUPER+J` for toggling the split, as upstream;
preselection, split swapping and rotation stay unbound [DEC-049]. Scrolling, which upstream leaves without bindings,
gains `SUPER+R`/`SUPER+SHIFT+R` to cycle preset column widths, `SUPER` plus the physical bracket keys to move a window
into or out of the neighbouring column [DEC-050]. Master gains `SUPER+SHIFT+M` to move the master area,
including the centered orientation suited to ultrawide monitors [DEC-051].

As the single exception to dedicated chords, `SUPER+M` promotes the focused window according to the workspace layout:
it moves the window to the dwindle root, swaps it with the master, or centers its scrolling column, which helps on an
ultrawide monitor where centering stays manual because scrolling options are global; it does nothing in monocle. A
provider helper reads the layout from Hyprland's `tiledLayout`, and the shortcut help shows one layout-dependent row
[DEC-052]. Monocle has no bindings of its own, since `ALT+TAB` already cycles its windows, and no other binding moves
between global and layout-specific; the global bindings' behavior in scrolling and monocle is confirmed in the
reference VM [DEC-053].

## Provider boundary

Actions added or changed in `docs/mvp-scope.md` are worded independently of the compositor, while bindings, Lua, state
handling and layout names stay under `capabilities/desktop/compositor/providers/hyprland/`. No ADR is needed while the
implementation remains native Hyprland Lua [DEC-004].

A reviewed update citing Story 4.8 adds three frequent actions under "Windows and workspaces": cycling the layout of
the current workspace, promoting the focused window to the main position, and toggling a distraction-free desktop.
Pinning and the dropdown terminal are already listed, and the remaining new bindings stay in the shortcut help
without being listed as frequent [DEC-054].

## Shell indicator

The current workspace indicator in Quickshell shows the active layout by shape: a circle for scrolling, a triangle for
master and a square for dwindle, the default. Quickshell reads the layout from the compositor rather than from the
provider's state [DEC-005].

Hyprland reports each workspace's applied layout as `tiledLayout` in its workspace IPC data, but emits no event when
it changes [DEC-012]. The bar's `Workspaces.qml`, already adapted from Omarchy, reads `tiledLayout` through its
existing `hyprctl -j workspaces` process and per-workspace cache, which must be invalidated after each layout change
as it is on `configreloaded`. Its inherited glyphs are remapped: the triangle moves from Omarchy's excluded floating
mode to master, the floating branch is removed, monocle gains a shape, and unknown values keep the dwindle square
[DEC-013]. Monocle is shown as an outline rhombus from the same Material Design Nerd Font family, its codepoint
confirmed against the declared JetBrainsMono Nerd Font during implementation [DEC-018]. The refresh follows upstream: the widget restores its
`ShellIpc` block as an `IpcHandler` with the neutral target `workspaces`, whose `refresh()` relays to every bar
through `broadcast`, and the layout helper calls it with `qs ipc` after applying a layout. The inherited
`omarchy.workspaces` module id is kept, but no new `omarchy.*` name is introduced. The `custom` event considered
earlier is dropped, and a missing shell does not affect the applied layout [DEC-017].

The widget is synchronized with Omarchy `2ddeb691a` and keeps only its documented deviations plus those this plan
requires (glyphs, cycle and refresh); its click on the shown workspace calls the layout helper. Its header and the
shell's `UPSTREAM.md` record the new pin [DEC-014, DEC-015].

## Greeter

The SDDM greeter runs its own Hyprland instance, whose configuration does not suppress Hyprland's update screen; this
is the probable source of the floating welcome-style window seen after installation and after each update. The plan
sets `ecosystem.no_update_news = true` in the greeter configuration and confirms the diagnosis in the reference VM.
[DEC-009]

Hyprland's twice-yearly donation prompt is disabled in both the greeter and the user session through
`ecosystem.no_donation_nag = true`. The provider's `UPSTREAM.md` "Update news" note, which recorded donation prompts
as unchanged, is updated to cover both prompts and both instances, and the existing `defaults.lua` regression test
follows; personal layers can still override the session default [DEC-010].

## Window geometry

Window geometry follows upstream: 5 px inner and 10 px outer gaps instead of Hyprland's 20 px outer default, explicit
square corners, no shadows, and resizing by dragging borders with an 8 px grab area and a hover cursor. The existing
2 px border and disabled blur stay. The gap toggle switches between these gaps and none, and values may be tuned in
the reference VM [DEC-040]. Opacity also follows upstream: windows are opaque by default, foot and windows tagged
`transparent` receive `0.985 0.96` through a window rule, and `SUPER+BACKSPACE` toggles transparency on the focused
window through a MirrorOS helper, replacing the former global translucency [DEC-041]. Window groups drop Hyprland's yellow defaults: group borders reuse
the theme's two window border colors, so the validated theme subset does not grow, and the group bar takes
upstream's sizes, font weights and palette-neutral colors verbatim [DEC-042].

## Appearance

The appearance review covers window geometry and animations [DEC-006]. Upstream's animation configuration, its five
curves, the `looknfeel.lua` leaves and the console's slide, is ported to a provider-owned file whose single mode
variable selects `"all"` (the default, matching upstream), `"console"` (only the special-workspace slide, which the
`SUPER+S` scratchpad shares) or `"none"`; unknown values fall back to `"all"` with a logged warning. The final mode
is chosen in the reference VM by changing that variable alone, and personal layers can still override animations
[DEC-039]. Palette selection is left to a separate Story 4.8 plan, and the palette row in `docs/mvp-scope.md`
is unchanged. This plan consumes the existing theme mechanism; any new Hyprland color, such as the group bar's, extends
the validated theme subset with palette-derived values and consistency tests, as the borders already do [DEC-038].

## Verification

Host contracts cover the binding registry, layout-state validation and its dwindle fallback, every new Bash helper,
the animation mode, the greeter and session prompt suppression, the Kanata map and `qmllint` of the shell changes,
and they alone cover application in the installer target root. The reference VM runs configure on the running system
followed by an unchanged rerun, confirms the open diagnoses (greeter update screen, state across reloads, take-over
focus, global bindings per layout), selects the animation mode and tunes values; there is no clean installation or
installer-context run. A maintainer-attended VM checkpoint exercises the layout cycle with its indicator and
notification, the console, the toggles, pop out, promote, a shell restart with the bar hidden and the shortcut help.
The T14s is used only to confirm that the chords are reachable from the ZMK and Kanata Ferris layouts, without
claiming hardware qualification, and evidence stays secret-free under the ignored `evidence/` directory [DEC-055].
