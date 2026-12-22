# Reel compositor input telemetry prototype

## Status

The gate cases ran on the T14s on 2026-12-22. All passed except shortcut inhibitors, which was not verified.
[ADR 0050](../../docs/adr/0050-compositor-sourced-input-telemetry-for-reel.md) is Accepted. This is not a MirrorOS
product component: configure does not deliver it and production code never sources it.

## Question

Can Hyprland supply the clicks and modifier shortcuts that Reel needs, without reading `/dev/input`,
without adding a privilege and without changing how input reaches applications?

## Design

| File | Purpose |
| --- | --- |
| `controller.lua` | Runs inside Hyprland. Adds six non-consuming mouse binds and one `input.keyboard.key` listener. |
| `trial` | `start`, `stop`, `status` and `report`, through `hyprctl eval`. |
| `selftest.lua` | Checks the filter and the cleanup against a fake Hyprland API. |

The filter keeps a key only while Ctrl, Alt or Super is held. Shift alone and AltGr do not count. Other keys are
counted, but their codes are not stored. The log is `$XDG_RUNTIME_DIR/reel-input-trial.log` with mode `0600`. The
controller removes itself after five minutes. Nothing is installed and no file under `~/.config` changes.

## Procedure

1. `XDG_RUNTIME_DIR=$(mktemp -d) lua selftest.lua`.
2. In the graphical session, save open work and run `./trial start`. Do not type passwords or private text.
3. Run the cases below, then `./trial stop` and `./trial report`.
4. Copy the log to the ignored `evidence/prototypes/reel-input/<run>/`.

## Gate cases

| Case | Expected | Result |
| --- | --- | --- |
| Left, right and middle click; drag | Recorded; the application still receives them | Passed |
| Touchpad tap with one and two fingers | Recorded as left and right click | Passed; the log does not identify the device |
| Ordinary text, including capitals, `@` and `ñ` | Counted only | Passed |
| Ctrl and Super shortcuts | Recorded; they still work | Passed |
| Ferris mode | Shortcuts recorded from Kanata's output | Passed |
| SUPER+click | Still moves and resizes windows; the log shows the modifier | Passed; two of six presses lacked it, the releases had it |
| Lock and unlock while active | No password key recorded | Passed |
| A Bluetooth keyboard disconnected while Ctrl is held | Later text is not recorded | Passed |
| `hyprctl reload` while active | `start` works again | Passed; the reload removes the controller |
| `stop` | No trial bind left, no configuration error | Passed |
| An application that inhibits shortcuts | Clicks still recorded | Not verified |

## Outcome

T14s, Hyprland 0.57.2-5, 2026-12-22. Every recorded key had Ctrl or Super held, the maintainer noticed no change in
input, and the bind count returned to 224 after each run.

- Run `20261222T195802Z`: 21 clicks with matching releases, 21 shortcut keys and 121 dropped key presses. Shift was
  recorded as a key in SUPER+SHIFT+Enter; the controller now reports it as a modifier.
- Run `20261222T200803Z`: combinations, lock screen (47 dropped) and keyboard disconnection (73 dropped).
- Wheel steps were tried and removed. Hyprland runs a wheel bind for every fraction of a step that a high-resolution
  wheel sends, without its size: one run recorded 1232 events. Recording them also needed a global change to
  `binds:scroll_event_delay`. Reel's editor uses wheel events only as a sign of pointer activity, which cursor samples
  already provide.
- The version without the wheel passed `selftest.lua` and ran live only for `start`, `stop` and the reload case.
