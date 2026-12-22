# ADR 0050: Compositor-Sourced Input Telemetry for Reel

## Identifier and title

- **Identifier:** `0050`
- **Title:** Compositor-Sourced Input Telemetry for Reel

## Status

`Accepted`

The maintainer accepted this decision on 2026-12-22 after the
[prototype gate](../../prototypes/reel-input/README.md#gate-cases), with clicks under a shortcut inhibitor stated as not
verified. Implementation and validation remain with plan 01-05.

## Date

`2026-12-22`

## Context and question

[ADR 0049](0049-screen-recording-with-reel.md) ships Reel without input telemetry and defers it to this ADR. Reel
captures the screen without the cursor, and its editor draws the pointer, clicks, automatic zooms and shortcut keys
from telemetry. Without telemetry, recordings therefore have no cursor at all. This was found after checkpoint A and is
a larger loss than ADR 0049 describes.

Upstream reads every keyboard and pointer under `/dev/input` from the user's process, which requires the `input` group.
How can Reel get this data without giving the session user access to input devices?

## Constraints and decision criteria

- The session user joins no input-related group and no device is tagged `uaccess`.
- Typed text never reaches a Reel file.
- Input keeps reaching applications unchanged.
- Telemetry runs only during a take. If it fails, the recording continues.
- It works with [Ferris mode](0033-session-bound-keyboard-remapping-with-kanata.md) and with hotplugged devices.

## Alternatives considered

1. **Take-scoped controller inside Hyprland (selected).** The compositor already receives every event, after libinput
   and Kanata. It needs no new privilege.
2. **Session-bound evdev helper under a dedicated user, on the ADR 0033 pattern.** This was the original choice
   (DEC-005). It needs a system user, a udev grant on every keyboard and pointer, a polkit rule, a unit and a socket. It
   would also have to share the built-in keyboard that ADR 0033 reserves for Kanata, rebuild taps from touchpad contacts
   and classify keys without knowing the layout. Its isolation gains little here: a process that can reach Hyprland's
   command socket can already register a key listener. Rejected.
3. **Add the user to `input`, or tag devices `uaccess`.** Every process of the user could read every keyboard at any
   time. Rejected.
4. **Extend the `reel-capture-exclude` plugin.** It could observe the same events, but it adds native code to the
   compositor and depends on the exact Hyprland commit. Rejected while the Lua API is enough.
5. **Poll only the cursor position.** This restores the cursor without observing input, but not clicks, zooms or
   shortcuts. Kept as the fallback.

## Evidence

- DEC-005 rejected the compositor route on the premise that mouse binds consume the click. Hyprland 0.57.2 source
  (`11cbc6c`, `src/keybinds/Manager.cpp`) shows that a `non_consuming` bind lets the event through.
- At `0d8ed4d`, Reel already takes pointer positions from Hyprland's `cursorpos`. It uses evdev movement only to decide
  when to ask.
- Reel already installs take-scoped Lua through `hyprctl eval` for live zoom (ADR 0049).
- Prototype on the T14s, 2026-12-22: clicks, drag, taps and shortcuts were recorded, also in Ferris mode. Ordinary text,
  the lock-screen password and text typed after disconnecting a keyboard with Ctrl held were not. The maintainer noticed
  no change in input. Clicks under a shortcut inhibitor were not verified. Details are in the
  [prototype README](../../prototypes/reel-input/README.md#outcome).
- A configuration reload removes the controller, and it can be installed again (prototype).
- Wheel binds run for every fraction of a high-resolution wheel step, without its size. Reel's editor uses wheel events
  only as a sign of pointer activity.
- Loading or unloading `reel-capture-exclude` reloads the Hyprland configuration (observed at checkpoint A). A take that
  loads the plugin can therefore remove a controller that was installed earlier.

## Decision

- **Source:** For each take, Reel installs a Lua controller through `hyprctl eval` and removes it when the take ends.
  Nothing is written to the Hyprland configuration.
- **Pointer:** Non-consuming binds record left, right and middle buttons with the cursor position. They set
  `transparent`, `ignore_mods` and `dont_inhibit`. Scrolling is not recorded.
- **Cursor:** Reel samples `cursorpos` during the take, at most at upstream's 125 Hz, even when the controller is
  unavailable.
- **Keyboard filter:** The filter runs inside Hyprland, before anything is written. A key is recorded only while Ctrl,
  Alt or Super is held. Shift alone and AltGr do not qualify. Other keys are discarded without storing their code. This
  is stricter than upstream, which also records non-typing keys such as Enter pressed alone.
- **Transport:** The controller appends to a file with mode `0600` in `$XDG_RUNTIME_DIR/reel`, and Reel removes it after
  the take. A pipe or socket is not used, because a slow reader could block the compositor.
- **Reload:** Reel reinstalls the controller after Hyprland reports a configuration reload during the take.
- **Failure:** If the controller cannot be installed, the take continues with the cursor only.
- **Privileges:** None added. There is no helper process, unit, udev rule, polkit rule or socket. ADR 0033 is unchanged.

This replaces the privilege prototype gate that ADR 0049 expected with the prototype's gate cases.

## Consequences and trade-offs

- Recordings regain the cursor, clicks, automatic zooms and shortcut keys without a new privileged surface.
- The filter depends on Hyprland's Lua API, which can change between versions. It adds to the Hyprland-specific code
  that a compositor change would replace ([ADR 0011](0011-hyprland-compositor-provider.md)).
- The controller runs on the compositor's main thread, so each callback must stay small.
- The filter prevents Reel from storing typed text. It does not protect against other processes of the user, which can
  already use Hyprland's command socket.
- Shortcuts are recorded, including those pressed in sensitive applications. Pressing a key with Ctrl, Alt or Super
  held is treated as a shortcut even if it types a character.
- `input.jsonl` has no scroll events. A future Reel version that uses them would need this decision reviewed.

## Replacement or reversal boundary

Removing the engine patch returns Reel to the ADR 0049 state. Any access to `/dev/input`, an input-related group,
`uaccess` or a privileged helper requires a new ADR. A failed gate case returns this decision to review.

## Required validation

- Before acceptance: the prototype gate cases on the T14s, reviewed by the maintainer.
- After acceptance: tests that ordinary text is never written, that the controller is removed and reinstalled, and that
  a take survives without it. Then checkpoint C on the T14s: cursor, click zooms, click rings and shortcut keys in the
  editor, and no typed text in `input.jsonl`. T14s results are not Framework qualification.

## References

- [Interview log](../technical-interviews/story-4-9-screen-recording_log.md) (DEC-005 and DEC-018)
- [Prototype](../../prototypes/reel-input/README.md)
- [ADR 0049: Screen Recording with Reel](0049-screen-recording-with-reel.md)
- [ADR 0033: Session-Bound Keyboard Remapping with Kanata](0033-session-bound-keyboard-remapping-with-kanata.md)

## Superseded by

None.
