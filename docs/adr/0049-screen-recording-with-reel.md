# ADR 0049: Screen Recording with Reel

## Identifier and title

- **Identifier:** `0049`
- **Title:** Screen Recording with Reel

## Status

`Accepted`

The maintainer accepted this decision on 2026-12-21 at the plan 01-05 ADR checkpoint. Implementation and
validation remain with that plan.

[ADR 0053](0053-prebuilt-local-packages-in-the-iso.md) amends where the packages are compiled for an installation.

## Date

`2026-12-21`

## Context and question

Story 4.9 adds screen recording without reopening Story 4.5's screenshot and capture extras. Omarchy's stock
recorder starts and stops takes and offers audio, a webcam overlay and a recording indicator, but does not
provide the pause, replay, history and editing workflow wanted for daily use. Which provider supplies that
workflow, and what shell, state, privilege and compositor changes does MirrorOS need to admit it?

## Constraints and decision criteria

- Use a reviewed, pinned source build that runs unprivileged in both configure contexts. Keep package
  installation privileged and make unchanged configure reruns converge without mutation.
- Preserve the existing Capture workflow, panel navigation, keybindings and FR64 inventory. Do not change the
  shared theme bridge contract.
- Add no external runtime network access, upload, self-update or MirrorOS resident recording service. The
  take-scoped IPv4 loopback webcam preview below is the only network exception. Do not grant the session user
  input-device access for Reel.

## Alternatives considered

- **Keep Omarchy's stock recorder.** Its start/stop workflow does not cover pause, replay, history or editing.
- **Use Omareel v0.5.0 alone.** This is the retiring line; it has a known ffmpeg 9.1 audio failure and its
  capture-exclusion plugin build targets Hyprland 0.57.1 rather than the 0.57.2 observed in the interview.
- **Use standalone `tahadx/reel`.** Its self-update is outside MirrorOS's delivery boundary and it lacks the
  merged editor integration.
- **Use `wf-recorder`.** The evaluated fallback fails on current Hyprland; it is not a supported capture route.
- **Use only the portal.** The portal avoids invoking the KMS helper but disables manual zoom and has reported
  DMA-BUF import failures. Installing the vendor backend would still install the helper with its capability.
- **Adapt a `wl-screenrec` backend.** It would require a substantial engine patch and has reported problems with
  rotated Radeon outputs. Keep it as a candidate, not a supported backend.
- **Add the session user to `input`.** This would let other processes in the user's session read input devices
  independently of a take. Recording can ship without telemetry.
- **Change the shared theme bridge.** The existing bridge can supply Reel's theme without carrying its settings
  or state. Use MirrorOS's current background without changing the bridge contract.

## Evidence

The interview initially selected standalone Omareel (DEC-002), then superseded that choice after reviewing
`omacom/omareel` PR #52 (DEC-003). At the 2026-12-21 observation, the PR was open, had only bot reviews and was
waiting for the rename to `omacom/reel`. The reviewed tree combines the `tahadx` Go recorder and QML panel with
Omareel's Qt/Rust editor and the Hyprland capture-exclusion plugin. It removes the standalone Reel self-update
and Omareel's native recorder. It still includes a prebuilt `bin/reel-native` and Omarchy integrations that
MirrorOS will not use unchanged. These observations are not validation of the delivered capability.

## Decision

This ADR extends the closed panel list in [ADR 0025](0025-shell-panels.md) only by adding the Reel
recording panel. [ADR 0012](0012-owned-quickshell-desktop-shell.md) and the other panel amendments remain in force.

- **Provider (DEC-003, TODO-005):** Adopt merged omacom Reel from `omacom/omareel` branch `feat/reel-merge`,
  pinned to `0d8ed4d` with a checksummed source archive and a reviewed local recipe. Build the engine, editor
  and plugin from source; do not use `bin/reel-native`. Re-pin to the first `omacom/reel` release tag after
  reviewing the diff from this pin. Do not follow upstream `HEAD`; reopen the provider decision if PR #52 closes
  unmerged.
- **Backend and privilege (DEC-004):** Use `gpu-screen-recorder` from Arch extra unchanged. Default to KMS and
  retain the upstream portal setting. The only privilege admitted by this ADR is `cap_sys_admin=ep` on
  `gsr-kms-server` as applied by the Arch package. MirrorOS adds no capability or setuid bit.
- **Compositor plugin (DEC-006):** Build `reel-capture-exclude` during configure against the installed Hyprland
  headers. Package it as `reel-hyprland-plugin`, separately from the recorder and editor in `reel`, from the same
  pinned commit and archive, so a Hyprland update rebuilds only the plugin (packaging amendment authorized by the
  maintainer at checkpoint A, 2026-12-22). Only Reel loads it, on demand and only if its `.hash` matches the
  running Hyprland commit. Do not register it through `exec-once`, `hyprpm` or Hyprland configuration. On mismatch,
  record without the plugin; rerun configure after a Hyprland update to rebuild it against the installed
  version. `reel doctor` reports the mismatch.
- **Live zoom (DEC-008):** Allow take-scoped runtime changes for zoom and pan. Reel clears its temporary
  controls when the take ends and writes no Hyprland configuration to disk. If the user had a custom pinch
  gesture, upstream uses `hyprctl reload` to restore it, which can discard runtime state such as the
  [display mirror](0027-display-panel-mirror-toggle.md). The MirrorOS provider sets no pinch gesture.
- **Shell (DEC-011):** Show `mirroros.reel` immediately before Camera, including when idle. Use the existing
  bar-anchored Record, History and Settings panel model with open/toggle IPC, positional `SUPER + CTRL + <N>`
  and Tab navigation. Use the owned picker, shared notification sender and theme bridge; list non-IR cameras
  only. No shell-side recording service is added.
- **Webcam preview (Story 4.9 implementation amendment):** Retain upstream's display-only webcam bubble.
  During an eligible webcam take the recorder may serve tokenized MJPEG on an ephemeral port bound only to
  `127.0.0.1`. The shell consumes that endpoint from the recorder's runtime metadata and displays it on the
  capture-excluded `reel-webcam` layer. No remote endpoint or persistent listener is permitted. If live
  preview is unavailable, the recorder can still save the webcam track.
- **State and replay (DEC-007, DEC-017):** Store settings in `~/.config/reel/reel.json`, local state in
  `~/.local/state/reel/`, runtime files in `$XDG_RUNTIME_DIR/reel` and recordings in `~/Videos/reel`. Honor
  XDG config and state overrides. The replay buffer is off by default and can be enabled in Reel's settings.
- **Input telemetry (DEC-005):** Defer input access, filtering and session binding to ADR 0050 and its separate
  privilege prototype gate. Until that ADR is accepted and implemented, Reel records without input telemetry.
  This ADR permits neither `input` group membership nor an input-device `uaccess` grant.
- **Validation venue (DEC-010):** Use the native installed MirrorOS T14s for hardware and real-display
  checkpoints. Use the reference VM for configure convergence, an unchanged rerun and both configure-context
  contracts. T14s evidence is not Framework qualification. The clean installation remains with the Story 4.8
  closure.

## Consequences and trade-offs

The unreleased pin gets the integrated workflow before the upstream release but carries merge and layout risk.
The plugin runs native code inside the compositor, where a defect can crash the session. Exact-commit matching
limits when it loads but requires a rebuild after Hyprland changes. Without it, recording and editing remain
available, but overlays or the software cursor can enter the capture. Portal capture is an alternative when KMS
is unavailable, not an equivalent route for live zoom. Without input telemetry, recording still works, but the
editor lacks click events and shortcut annotations.

## Replacement or reversal boundary

This ADR does not expand the provisional Hyprland provider boundary in
[ADR 0011](0011-hyprland-compositor-provider.md) beyond this plugin. A different provider, additional privilege,
another compositor plugin, a new shell surface or broader persistent state requires review under the ADR rules.
Use package removal and unloading the plugin for rollback; do not treat removal as permission to delete the
user's settings or recordings.

## Required validation

- Obtain explicit acceptance before creating Reel product files under `capabilities/`.
- On the reference VM, verify configure convergence and an unchanged rerun, exercise both configure contexts
  in contract tests and check KMS capture on virtio-gpu. Document the portal route if KMS fails there. Verify
  that the MirrorOS Hyprland configuration does not trigger a pinch-gesture reload.
- Before each native host checkpoint, confirm a Limine pre-transaction snapshot entry, record a change inventory
  and document rollback, including unloading `reel-capture-exclude` and removing `reel` and
  `reel-hyprland-plugin`. Run `sudo` only in a
  tmux window. Keep evidence secret-free under `evidence/story-4-9/`.
- On the T14s, verify capture of a monitor, window and area, audio, pause, webcam, replay, plugin and live zoom,
  editor export, notifications, keyboard-only navigation, the theme bridge check and absence of input-related
  group membership. For a live webcam preview, verify the listener is loopback-only, stops at the end of the
  take, and the bubble is absent from the screen track. If ADR 0050 proceeds, its gate and subsequent telemetry
  checkpoint are separate. The T14s remains a recognized unqualified target under
  [ADR 0023](0023-recognized-unqualified-targets-and-target-hibernate-mode.md).

## References

- [Story 4.9](../epics.md) and its [screen-recording interview log](../technical-interviews/story-4-9-screen-recording_log.md)
  (DEC-003 through DEC-017, TODO-005 and RISK-003)
- [ADR 0047: Camera Panel](0047-camera-panel.md) for the panel-list amendment precedent and
  [ADR 0048: Native Camera Validation](0048-native-camera-validation.md) for the native venue precedent
- `omacom/omareel` PR #52, `feat/reel-merge` at `0d8ed4d` (MIT)
