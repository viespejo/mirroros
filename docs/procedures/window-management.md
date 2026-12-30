# Window management

## Scope

Story 4.8 updates the window, workspace, monitor, and scratchpad experience on the Story 4.3 plan 02-19
base. It does not close Story 4.3 or change the palette. See the [decision log](../technical-interviews/story-4-8-window-management_log.md)
(DEC-001 through DEC-055) and the [desktop shell procedure](desktop-shell.md) for the other Story 4.3 items.
Hyprland configuration and helpers belong to the [compositor provider](../adr/0011-hyprland-compositor-provider.md);
bar presentation and visibility belong to the [owned shell](../adr/0012-owned-quickshell-desktop-shell.md).
The [provider](../../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md) and
[shell](../../capabilities/desktop/shell/UPSTREAM.md) provenance records describe the Omarchy baseline and deviations.

## Workspace layouts and indicator

Each numbered workspace defaults to dwindle. Press `Super+L` or click the currently shown workspace on the
bar to cycle **dwindle → scrolling → master → monocle → dwindle**. Press `Super+Shift+L` to cycle in
reverse. A click on a bar on another monitor focuses that monitor before cycling. The shared notification sender replaces the previous layout notice.
The indicator uses filled shapes: a square for dwindle or an unknown layout, a circle for scrolling,
a triangle for master, and a rhombus for monocle. The bar centers each glyph by its painted bounds in a fixed
workspace slot and draws it at 80% of the standard bar icon size. The `workspaces` IPC target refreshes the widget on every bar.

The provider writes non-default layouts to `$XDG_RUNTIME_DIR/mirroros/workspace-layouts/<id>.lua` and
removes the record on return to dwindle. Reloading Hyprland restores valid records; a missing, invalid, or
failing record leaves that workspace in dwindle under the managed defaults. This is runtime state, not a
saved user preference. A new session should start in dwindle; verify this separately from a reload.

## Bindings

Open shortcut help with `Super+K`. In the tables, arrows refer to the four directional keys and numbers
refer to the physical top row (`0` selects workspace 10). `Page Up` and `Page Down` are `Prior` and `Next`
in the provider registry. Shortcut help displays US keycap labels for known physical codes and readable
names for known mouse, wheel, lid and multimedia inputs without changing the chords used for dispatch.

### Global

| Action | Binding |
|---|---|
| Focus a window; swap a tiled window or move a floating window 32 px directionally | `Super+Arrow` / `Super+Shift+Arrow` |
| Cycle windows forward or backward | `Alt+Tab` / `Alt+Shift+Tab` |
| Close the focused window | `Super+W` or `Super+Q` |
| Close all windows and focus workspace 1 | `Ctrl+Alt+Delete` |
| Toggle floating | `Super+T` |
| Toggle fullscreen, maximized, or tiled fullscreen | `Super+F` / `Super+Alt+F` / `Super+Ctrl+F` |
| Switch to a numbered workspace | `Super+1…0` |
| Move a window to another workspace, with or without following | `Super+Shift+1…0` / `Super+Shift+Alt+1…0` |
| Return to the previous workspace | `Super+Tab` |
| Go to the previous or next workspace on the focused monitor | `Super+Page Down` / `Super+Page Up`, or `Super+wheel down` / `Super+wheel up` |
| Move a workspace or window to another monitor | `Super+Shift+Alt+Arrow` / `Super+Shift+Ctrl+Arrow` |
| Focus the next or previous monitor | `Ctrl+Alt+Tab` / `Ctrl+Alt+Shift+Tab` |
| Cycle the current workspace layout forward or backward | `Super+L` / `Super+Shift+L` |
| Toggle bar, gaps, or both | `Super+Alt+Space` / `Super+Shift+Backspace` / `Super+Ctrl+Alt+F` |

### Layout-specific

Scrolling width and bracket shortcuts do nothing outside scrolling.

| Layout | `Super+M`: promote focused window | Other layout bindings |
|---|---|---|
| Dwindle | Move to the root of the split tree | `Super+J` toggles split orientation |
| Scrolling | Center the focused column | `Super+R` / `Super+Shift+R` advance or reverse the column-width preset; `Super` with the physical left/right bracket keys (`code:34` / `code:35`) consumes or expels a window in that direction |
| Master | Swap with the master window | `Super+Shift+M` cycles master orientation |
| Monocle | No action | None |

### Contextual

| Action | Binding |
|---|---|
| Pop out and pin the focused window (up to 1300×900, bounded by the usable output area); press again to return it to tiling | `Super+O` |
| Toggle focused window transparency | `Super+Backspace` |
| Toggle pseudo-tiling | `Super+P` |
| Resize horizontally or vertically | `Super` with physical minus/equal (`code:20` / `code:21`); add `Shift` for vertical, `Alt` for a smaller step, or `Ctrl` for a larger step |
| Drag or resize with the pointer | `Super+left/right mouse button` |
| Toggle grouping, move into a neighboring group, or move out | `Super+G` / `Super+Alt+Arrow` / `Super+Alt+G` |
| Focus next or previous window in a group | `Super+Alt+Tab` / `Super+Alt+Shift+Tab`; `Super+Ctrl+Right/Left` and `Super+Alt+wheel` also work |
| Focus a numbered window within the group | `Super+Alt+1…5` |
| Toggle scratchpad or send the focused window there | `Super+S` / `Super+Alt+S` |
| Toggle dropdown console or send the focused window there | `Super` / `Super+Shift` with the physical key above Tab (`code:49`) |

## Dropdown console and distraction-free desktop

The console opens over the current workspace as a dimmed, top-anchored overlay spanning the full usable
width and 65% of the usable height, even with one window. On first creation it launches `mirroros-launch -- foot tmux new-session -A -s qconsole`. It refits when the monitor
changes, is separate from the scratchpad, and has no bar integration.

Hiding the bar releases its exclusive zone. A shell-owned runtime flag keyed to the Wayland socket
restores visibility state after a shell restart in the same session. Hiding gaps sets inner and outer gaps
to zero; restoring gaps returns them to 5/10. The provider records the gap state in
`$XDG_RUNTIME_DIR/mirroros/toggles/gaps.lua`, keyed to the Hyprland instance so a reload restores it.
The combined shortcut restores both only when the bar is hidden and gaps are zero; otherwise it hides
both. Neither toggle is a persistent preference for the next session.

The bar shortcut reuses the former Apps alias `Super+Alt+Space`; Apps remains on `Super+D`. This avoids the
Ferris Shift+Space punctuation behavior without changing either keymap.

## Appearance and animations

Managed defaults use square corners, no blur or shadows, a 2 px theme-colored border, and an 8 px
border-resize grab area. Group borders reuse the theme border colors. Windows are opaque by default;
foot and windows tagged `transparent` use active/inactive opacity of 0.985/0.96 unless overridden.
The session and SDDM's Hyprland greeter suppress update-news and donation prompts. Personal session
layers load later and can override the session settings.

The `mode` variable at the top of the provider's `animations.lua` selects `all` (default), `console`
(only the special-workspace enter/exit animation leaves), or `none`. An unknown mode logs a warning
and falls back to `all`. To change the managed default, change it in the provider source and deliver it
through configure rather than editing the installed managed copy in `/usr/share/mirroros/hypr/`.

## Host verification

Run from the repository root:

```bash
node --test tests/capabilities/desktop/hyprland-bindings.test.mjs tests/capabilities/desktop/hyprland/*.test.mjs
(for suite in tests/capabilities/desktop/hyprland/*.test.lua; do lua "$suite" || exit 1; done)
bats tests/capabilities/desktop/hyprland/*.bats tests/capabilities/system/keyboard.contract.bats
bats tests/capabilities/target.contract.bats tests/capabilities/desktop/shell/configure.contract.bats
node --test tests/capabilities/desktop/shell/*.test.mjs
tests/capabilities/desktop/shell/check-bar.sh
node tests/capabilities/desktop/shell/check-provenance.mjs ~/code/omarchy
git diff --check
```

Compare QML diagnostics with the pre-change baseline. Host tests and target-root contracts do not replace
verification in a running graphical session.

## Reference-VM checkpoint

Use only the reference VM's running system; this is not a clean-install or hardware qualification test.

1. Run `sudo operations/configure` twice as described in the [configure procedure](configure.md). Record the
   candidate and both outcomes. The second run should report no changes.
2. Check both Hyprland instances for popup suppression. In the user session, compare `hyprctl configerrors`
   with the baseline, verify that `hyprctl reload` restores layouts, and confirm that `Alt+Tab` takes focus
   over from fullscreen and maximized windows. Exercise global bindings in all four layouts and verify
   that `qs ipc -p /usr/share/mirroros/shell call workspaces refresh` updates every bar.
3. Attend the full layout cycle with notification replacement, indicator changes, and bar click. Try promotion
   in all four layouts, scrolling and master chords, console first launch and window sending, pop out,
   tiled fullscreen, transparency, and shortcut help. Save work before trying close-all; use disposable windows.
4. Exercise each desktop toggle separately and together. Check that the hidden bar releases its zone and that a
   shell restart while hidden preserves that state. Start a new session and check default layouts, gaps, and bar.
5. Review the three animation modes and record the selected mode and any reviewed gap or group-bar tuning.
6. On the T14s, check chord reachability from the ZMK and Kanata Ferris layouts, including grave via `S+X`,
   physical brackets, and `Super+Page Up/Page Down`. This check does not qualify the hardware or change ZMK.
7. Record results, any failures or unverified items, and secret-free evidence paths below. Keep evidence files
   out of version control.

### Reference-VM record

- Initial running-system attempt on `mirroros-ref`: working-tree candidate based on
  `10b161460586b7ee50a54cb3ee6a39c5a17b31cc`, archive SHA-256
  `0d9423da12ad791291cb88feea0cd061d81ebfc5111dfc0aa07e0bc11f5538bf`.
  The first pass reported outcome 6 at the Hyprland provider because `workspace-layout` lacked its managed header.
  The second pass did not run. The VM evidence is
  `/var/log/mirroros/configure/20261216T233328Z-ff51d020-bf8c-4e94-937f-c50c68a6dedd/configure.log`;
  the filtered diagnostic identified the missing header without collecting credentials or session data.
- The correction adds the required headers to seven helpers and `workspace-layouts.lua`. The host tracked-file
  contract verified delivery, installed permissions and hashes, and an unchanged second application for all eight
  files.
- Corrected working-tree candidate on the same base, archive SHA-256
  `28d931b4c608c499921b08a6cdbd28c5a5cdbe83cb6c63f8a69433fa789cef64`: both running-system configure
  passes exited 0. The first changed only `desktop/compositor/providers/hyprland` and `desktop/shell`
  (40/42 unchanged); the second reported all 42 steps unchanged. The seven installed helpers and layout Lua
  module matched the candidate byte for byte and had modes `0755` and `0644`, respectively. Configure did not
  start SDDM. Evidence directories on the VM:
  - First pass: `/var/log/mirroros/configure/20261216T233839Z-42ccdbc3-4132-49fd-ae7b-23d19bcb7ba2/`.
  - Second pass: `/var/log/mirroros/configure/20261216T233948Z-8089b08a-003b-4af6-96e6-2fed383ee4b1/`.
- Attended VM checks: baseline `hyprctl configerrors` had no output. `Super+L` reached scrolling and
  showed its notification. The running shell initially did not update the indicator and returned
  `Target not found` for `workspaces refresh`, although the installed widget defined the target. An attended
  restart of `mirroros-shell.service` loaded the updated widget, and the maintainer confirmed the indicators
  rendered correctly. The master and monocle transitions showed their expected glyphs and notifications.
  Reload returned `ok`, kept monocle and its rhombus, and produced no configuration errors. Clicking the
  active workspace completed the cycle back to dwindle, with the expected square and notification.
- `Super+M` promoted the focused window in dwindle, swapped it with the master window in master, and had
  no effect in monocle as intended. In scrolling, the maintainer observed centering on all but the first
  column: that column remained offset from the left edge and did not move on `Super+M`.
- `Super+Shift+M` changed the orientation in master. In monocle it generated a Hyprland runtime notification:
  `Unknown monocle layoutmsg: orientationnext`. The maintainer approved making the binding a no-op outside
  master. The guard still needs VM verification.
- Scrolling observation: the first and last windows left a wider lateral margin than other layouts.
  `Super+R` changed the column width but not that margin. No cause was confirmed or setting changed.
- The dropdown console opened a tmux session named `qconsole`, and an existing window could be sent to it.
  The maintainer observed that the bar changed shade under special-workspace dimming, as it does with the
  scratchpad, and that the terminal background appeared lighter. The maintainer approved removing the
  single-window width cap while retaining the top anchor and half-height overlay. After the follow-up
  candidate was loaded, the maintainer confirmed that a single terminal spans the usable width and remains
  top-anchored. Exact height and live monitor refitting were not rechecked.
- The original bar shortcut hid the bar and a tiled window filled its reserved area. The maintainer observed
  the Kanata Shift+Space punctuation collision and approved reassignment to `Super+Alt+Space`, replacing the
  alternative Apps binding and leaving `Super+D` intact. Reading the Ferris ZMK source found the same
  two-Shift punctuation rule; neither keyboard map was changed, and no physical ZMK check was performed.
  The new bar shortcut still needs VM verification.
- The gap shortcut removed and restored gaps without hiding the bar. From a visible bar with gaps disabled,
  the combined shortcut hid the bar and kept gaps disabled; a second invocation restored both. With the
  combined mode active, an attended shell restart retained the hidden bar (`bar state` returned `hidden`),
  and the combined shortcut restored both afterward.
- `Super+O` floated, centered and pinned the test window, and a second invocation returned it to tiling.
  On `Virtual-1` (1920×1080 at scale 1.6, with a 26 px top reservation), the popped window measured
  1300×901 logical pixels at `(-50, -100)` and extended beyond the output. The maintainer approved clamping
  the size to the usable logical area, with an edge margin and a maximum of 1300×900. The host contract
  checks the scaled VM geometry, a rotated output, and a larger output; the fix still needs VM verification.
- Tiled fullscreen worked in Chrome, and the transparency toggle worked. `Alt+Tab` brought another window
  into focus from both fullscreen and maximized states. `Alt+Shift+Tab` cycled through all three test windows.
- Shortcut help listed layout cycling, promotion, and the dropdown console. It showed `code:49` for the
  console; the maintainer approved clarifying both console descriptions with `key above Tab` without changing
  the physical chord. The revised descriptions still need VM verification.
- `Ctrl+Alt+Delete` closed disposable windows on workspaces 1 and 2 and focused workspace 1. Both physical
  bracket bindings rearranged scrolling columns. Switching from workspace 1 to 2 with `Super+2` and
  returning with `Super+Tab` worked in all four layouts and preserved the original workspace layout.
- Starting from scrolling with the bar and gaps hidden, an attended logout returned to the SDDM greeter.
  Neither the greeter nor the next user session displayed update-news or donation prompts in this check.
  The new session opened in dwindle with a visible bar and 10 px outer gaps. No Hyprland version update
  was triggered for this check.
- A later check in monocle found that neither `Alt+Tab` nor `Alt+Shift+Tab` brought another tiled window to
  the front; neither raised an error. A direct `hl.dsp.window.cycle_next({ tiled = true })` dispatch worked.
  The maintainer approved using native tiled cycling in both directions in monocle while retaining the
  existing behavior for floating windows and other layouts. The revised bindings still need VM verification.
- Follow-up candidate on the same base, archive SHA-256
  `77e03c77c89dcfbd9b6c73df20fec7eae53bf4163047da6cbd19ba6caabce336`: both configure passes exited 0.
  The first changed only the Hyprland provider and shell (40/42 unchanged); the second reported all 42 steps
  unchanged. Installed shell and window bindings, the console module, and the pop helper matched the candidate.
  Evidence directories on the VM:
  - First pass: `/var/log/mirroros/configure/20261217T100254Z-288af1b4-779f-49ec-afa9-b55d061f9431/`.
  - Second pass: `/var/log/mirroros/configure/20261217T100356Z-f1326b9e-f29c-4064-849e-4b1434c6686d/`.
- After reloading the follow-up candidate, both directions of tiled monocle cycling worked without errors.
  The master orientation chord worked in master and was silent in monocle. The popped window stayed fully
  on-screen and returned to tiling on the second press. The maintainer then approved making the existing
  `Super+Shift+Arrow` bindings move floating windows while preserving tiled swaps.
- Candidate with the floating-window arrow change, archive SHA-256
  `dddece345fce8a1379491133aab1c7969c75807c539eed6adafabc94d5f6f02b`: both configure passes exited 0.
  The first changed only the Hyprland provider (41/42 unchanged); the second reported all 42 steps unchanged.
  Installed shell and window bindings, the console module, and the pop helper matched the candidate.
  Hyprland was not reloaded as part of this deployment. Evidence directories on the VM:
  - First pass: `/var/log/mirroros/configure/20261217T113552Z-f8fe4600-ce2c-46a6-9e24-c4b1ef0dc751/`.
  - Second pass: `/var/log/mirroros/configure/20261217T113651Z-281eae80-6c48-4bd9-a9db-3bd6989c0ad2/`.
- After an explicit reload, `hyprctl configerrors` reported no errors. The maintainer verified floating
  movement and tiled swaps, the reassigned bar shortcut, and the revised console help.
- The maintainer reported warnings from the scrolling width chords outside scrolling and approved guarding
  both width and bracket chords. They also approved a reverse layout chord and readable labels for all known
  physical keycodes in shortcut help.
- Candidate with these three changes, archive SHA-256
  `121e047111bfe20d341a8d09a02c721dde2f4df3499dec471eaba37a8031ccf7`: both configure passes exited 0.
  The first changed only the Hyprland provider and shell (40/42 unchanged); the second reported all 42 steps
  unchanged. The installed window bindings, layout helper and shortcut help matched the candidate. No
  explicit Hyprland reload or shell restart was performed for this deployment. Evidence directories on the VM:
  - First pass: `/var/log/mirroros/configure/20261217T115301Z-c8ead101-d0e2-4b6f-b03a-08098214b242/`.
  - Second pass: `/var/log/mirroros/configure/20261217T115403Z-47de36fd-0926-4903-9aad-2b37578a9072/`.
- After an explicit Hyprland reload and shell restart, the shell was active and `hyprctl configerrors` was
  empty. The maintainer verified reverse cycling, silent scrolling chords outside scrolling, and the
  physical key labels in shortcut help. They approved extending help labels to mouse, wheel, lid and
  multimedia inputs.
- Candidate with the extended help labels, archive SHA-256
  `26ffe4dbfc8f0f531697d6ebbf503ff5727d705bc93a4d46a9ebdfa2cbbaf7f8`: both configure passes exited 0.
  The first changed only the shell (41/42 unchanged); the second reported all 42 steps unchanged. The
  installed `KeybindingHelp.qml` matched the candidate. No explicit shell restart or Hyprland reload was
  performed during configure. VM evidence directories:
  - First pass: `/var/log/mirroros/configure/20261217T120555Z-52ec0362-9858-480e-928a-1e9c4e2efcf2/`.
  - Second pass: `/var/log/mirroros/configure/20261217T120655Z-083142e7-9586-4b8a-b67a-281cbb93aca9/`.
- After an explicit shell-only restart, the service was active and the maintainer confirmed the extended
  labels looked correct in shortcut help. Hyprland was not reloaded.
- Multi-bar IPC check: with maintainer approval, added temporary `HEADLESS-1` alongside `Virtual-1` and
  confirmed a `mirroros-bar` layer on each. Observed no `hyprctl -j workspaces` children of the shell
  before IPC and two after one `qs ipc -p /usr/share/mirroros/shell call workspaces refresh`. This verifies
  fan-out to both widgets, not visual rendering on the headless output. Removed `HEADLESS-1`; only
  `Virtual-1` remained and `hyprctl configerrors` was empty. No persistent configuration was changed.
- The maintainer approved the appearance in dwindle: animation mode `all`, 5 px inner and 10 px outer gaps,
  and the enabled group bar with 22 px height, 12 px text, titles and gradients. This review did not cover
  scrolling. No appearance settings changed.
- Scrolling gap experiment on `Virtual-1`: with three columns, measured 17 logical px to the client
  content at both ends. Hyprland v0.57.0 applies the inner gap to both horizontal sides of each scrolling
  column: 10 outer + 5 inner + 2 border. A temporary workspace rule derived 5 px horizontal outer gaps
  from the general values and kept 10 px vertically; the measured right inset dropped to 12 px.
- Hyprland retained the temporary workspace gap override when the workspace switched to dwindle, where it
  reduced both side insets to 7 px. The authorized reload removed the override and restored both dwindle
  insets to 12 px; `hyprctl configerrors` was empty. No permanent settings changed. Any future adjustment
  must derive from current general gaps, honor the gap toggle, and clear the override on layout changes.
- Scrolling centering trial: with maintainer approval, temporarily set `scrolling.focus_fit_method` to
  `center`. The maintainer confirmed that focusing each column centered it automatically, `Super+M`
  caused no additional movement, and the space beside the outer columns was acceptable. Restored the
  managed `fit` setting afterward; the gap values were unchanged and `hyprctl configerrors` was empty.
- Scrolling decision: keep native lateral margins and the existing `fit` behavior. The maintainer wants
  centering on `Super+M` rather than on every focus change. Hyprland v0.57.0 clamps the negative viewport
  offset needed by the first column in `fit` mode even after an explicit `center` message. On-demand
  centering at the outer columns remains an upstream follow-up; no workaround shipped.
- T14s: the maintainer reported that the requested chords were reachable in the ZMK and Kanata Ferris
  check before the Page key remap. This is not hardware qualification. The maintainer then approved
  revising DEC-031 and DEC-032 for this delivery: `Super+Page Down` goes to the previous workspace
  (`m-1`) and `Super+Page Up` goes to the next (`m+1`). Kanata Ferris keeps `Z` left by emitting
  `Super+Page Down` and `/` right by emitting `Super+Page Up`. `Super+wheel down/up` follows the same
  previous/next direction; the workspace widget's own wheel behavior is unchanged.
  Update the external ZMK `DSK_PREV` and `DSK_NEXT` to emit the same chords before rechecking direction
  on that map. This firmware change remains outside the plan.
- Navigation remap candidate, archive SHA-256
  `9dc55e9431895f01fe28e82f4db662dee496daf2ac7c2d632eba79ad915d3a8d`: both configure passes exited 0.
  The first changed only the keyboard and Hyprland provider (40/42 unchanged); the second reported all 42
  steps unchanged. The installed window bindings and Ferris map matched the candidate. No explicit Hyprland
  reload or Kanata restart was performed. VM evidence directories:
  - First pass: `/var/log/mirroros/configure/20261217T143338Z-a350ab5f-da52-41c8-94ed-0a9cb17b74b5/`.
  - Second pass: `/var/log/mirroros/configure/20261217T143436Z-67fa37d3-f2e6-4a2c-9b5f-6786c11b3b06/`.
- After the authorized Hyprland reload, `hyprctl configerrors` was empty and the live bindings matched the
  intended directions. The maintainer verified the revised Page and mouse-wheel navigation and confirmed
  that the updated Kanata map worked after reactivating it with `Super+I`. Direction after the external
  ZMK firmware remap was not rechecked.
- The maintainer explicitly approved the checkpoint. The external ZMK remap, on-demand centering at the
  ends of the scrolling layout, and the development host's Quickshell.Hyprland lint limitation were
  acknowledged. This approval does not claim Story 4.3 closure, installer-context verification or hardware
  qualification.
