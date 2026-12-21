# ADR 0047: Camera Panel

## Identifier and title

- **Identifier:** `0047`
- **Title:** Camera Panel

## Status

`Accepted`

The maintainer accepted this decision at the plan 01-04 ADR checkpoint. Implementation and hardware validation
remain with that plan.

## Date

`2026-12-19`

## Context and question

Story 4.9 needs a way to find cameras, check the image before a call and keep useful image adjustments across
reconnects. How can the owned shell provide that surface without waking idle USB cameras or taking over camera
selection from applications? [ADR 0025](0025-shell-panels.md) bounds the shell's bar-anchored panels to a closed
list, later extended by [ADR 0029](0029-clock-calendar-weather-and-world-clock-panels.md). Camera is not on that
list.

## Constraints and decision criteria

- Use existing session access through logind `uaccess`; add no privilege, `video` group membership, udev rule,
  resident service, network access or polling.
- Keep Chrome flags, policies and the [ADR 0032](0032-chrome-supply-chain-and-update-flow.md) update flow unchanged,
  including `WebRtcPipeWireCamera`. Chrome retains its per-site camera choice.
- Use the existing panel navigation and preserve the FR64 inventory and the `SUPER + CTRL + C` Capture binding.

## Alternatives considered

- **Adopt the webcam plugin unchanged.** It supplies a panel, preview and persistence, but depends on Omarchy's
  plugin API, probes devices periodically and offers a PipeWire default that Chrome's direct V4L2 path does not use.
- **Use a standalone camera app.** Snapshot uses the camera portal; Monologue adds a recording surface and an
  unreviewed package source. Neither is adopted. The evaluated cameras are UVC with mechanical shutters; the MIPI,
  libcamera, loopback and privacy-sync machinery does not serve these devices.
- **Preview in the shell or in an external player.** A driver stall could affect the shell if capture ran there.
  An external player would move focus out of the panel and close it, separating the image from its controls.

## Evidence

The Story 4.9 interview review of `ninepointlabs/omarchy-webcam@3d0477f` (MIT) found device and node validation,
PID identity checks before signalling and private state directories worth retaining. The plugin also opens video
nodes with `v4l2-ctl --list-formats` on a ten-second refresh, depends on Omarchy's plugin API and ships an About page,
`mailto:` support and `shell.json` settings. Those parts are not adopted.

On the ThinkPad T14s Gen 1 AMD, PipeWire's cached `EnumFormat` reported colour formats for the integrated RGB node
and only `GRAY8` for the IR node. With USB runtime power management set to `auto`, `pw-dump` left the integrated
camera suspended with 0 ms of added active time; `v4l2-ctl --list-formats` woke it for 394 ms and left it active.
This is discovery evidence, not validation of the finished panel (interview DEC-012).

## Decision

This ADR partially supersedes ADR 0025 only by adding Camera to the panel list. [ADR 0012](0012-owned-quickshell-desktop-shell.md)
and ADR 0025 otherwise remain in force, as do the other panel amendments.

- **Panel (DEC-007, DEC-014):** Place `mirroros.camera` between Tailscale and Bluetooth. Show it only when a
  non-IR camera is present; mark it active while a preview runs. Use a bar-anchored popout with open/toggle IPC,
  positional `SUPER + CTRL + <N>` access and Tab navigation between panels. List camera names, adding
  `/dev/videoN` when names repeat. Arrows or `j`/`k` move between rows; Enter or click opens the preview. Report
  failures in the panel. Add no dedicated binding, About page, `i` help, `mailto:` or plugin settings.
- **Camera selection (DEC-008):** Do not call `wpctl set-default` or maintain a WirePlumber default. V4L2 image
  controls affect the device itself and can be seen by Chrome without changing how Chrome selects it.
- **Preview (DEC-009, DEC-010, DEC-014):** Use QtMultimedia in a separate Quickshell process and the MirrorOS UI
  components and theme. Allow one preview at a time; opening another replaces it. Use a `FloatingWindow` with
  app id `mirroros-camera-preview`; Hyprland floats it at a fixed size, pins it across workspaces and places it
  bottom-right, without keeping it above fullscreen windows. Show name, resolution and frame rate using the default
  capture format. `m` mirrors only the displayed image without saving it, `c` or the gear toggles controls, and
  `Esc` or `q` closes the preview. Expose integer, Boolean and menu controls, disable controls locked by automatic
  modes, mark non-default values, and offer double-click reset and Reset all.
- **Control state (DEC-011):** Persist only non-default driver control values under
  `$XDG_STATE_HOME/mirroros/camera/<by-id>.json`, keyed by the `/dev/v4l/by-id` link, with a `0700` directory and
  `0600` files. Reapply saved values to existing cameras at shell start and as cameras appear. Validate names and
  values against the driver and ignore invalid saved entries. Reset restores driver defaults.
- **Discovery (DEC-012):** Use Quickshell's reactive PipeWire `Video/Source` nodes. On each camera-set change,
  query `pw-dump` once for cached formats without opening devices. Hide nodes whose formats are exclusively
  greyscale (`GRAY8`, `Y8`, `Y10`, `Y12`, `Y16` and equivalents), without a setting. Run `v4l2-ctl` only for an open
  preview or when reapplying saved controls.
- **Ownership (DEC-013):** `system/camera` delivers the bounded Bash command
  `/usr/share/mirroros/camera/camera-control`, derived from `webcamctl`, with device and control validation and
  preview PID identity checks. `desktop/shell` owns the widget, panel and preview QML and declares `qt6-multimedia`
  and `qt6-multimedia-ffmpeg`; the Hyprland provider owns the window rule. Record MIT provenance for derived parts.

## Consequences and trade-offs

Discovery does not open devices, though restoring a saved setting intentionally accesses its device. The preview
isolates capture from the shell but needs QtMultimedia and its backend. Greyscale-only sources are hidden by design,
not identified by a vendor allowlist. The panel adds a position to keyboard help without changing the FR64 inventory.

## Replacement or reversal boundary

Adding default-camera selection, a different persistent state model, a resident process, broader device access,
or a new capture surface requires a reviewed ADR. Default selection can be reconsidered if Chrome's upstream camera
path changes; this ADR does not authorize changing Chrome.

## Required validation

- Before implementation, obtain explicit maintainer acceptance. Test the command against recorded PipeWire data
  and a `v4l2-ctl` double covering invalid values, automatic-mode locks, reset and restoration. Test panel visibility,
  navigation and the shared preview app id.
- On the lab VM hosted by the T14s Gen 1 AMD, pass through the Logitech C920s and the integrated camera in turn.
  Verify hidden IR, preview behaviour, replug restoration, Chrome WebRTC controls and suspended USB runtime status
  for at least one minute with the panel closed and no preview. Confirm configure reruns converge.
- The T14s is recognized but unqualified under ADR 0023. Framework 13 Pro qualification remains pending.

## References

- [Story 4.9](../epics.md) and its [technical interview log](../technical-interviews/story-4-9-daily-use-essentials_log.md)
  (DEC-007 through DEC-014 and DEC-022)
- [ADR 0005: Physical Target Change](0005-physical-target-change.md) and
  [ADR 0023: Recognized unqualified targets and target hibernate mode](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
- `ninepointlabs/omarchy-webcam@3d0477f` (MIT)

## Superseded by

[ADR 0048: Native Camera Validation](0048-native-camera-validation.md) supersedes only the Camera hardware
validation venue and sample requirements and adds the verified preview-entry restore attempt. The rest of this
decision remains in force.
