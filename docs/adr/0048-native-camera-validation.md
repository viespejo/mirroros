# ADR 0048: Native Camera Validation

## Identifier and title

- **Identifier:** `0048`
- **Title:** Native Camera Validation

## Status

`Accepted`

The maintainer accepted this ADR and, separately, accepted the documented C920 limitations for the Story 4.9
Camera checkpoint.

## Date

`2026-12-21`

## Context and question

[ADR 0047](0047-camera-panel.md) requires Camera validation on the reference VM with USB passthrough of a
Logitech C920s and the integrated camera. The available external sample was a Logitech C920 (`046d:08e5`),
not a confirmed C920s. On the MirrorOS development host, the C920 preview was fluid and the physical device
suspended while idle. Under QEMU, video showed bands and cuts even outside the MirrorOS preview, and the
physical USB device remained active while the guest reported it suspended. The evidence does not establish
which component of the passthrough path caused the video artifacts. Which results should gate Story 4.9?

## Evidence

- The candidate restored saved manual white balance once the native MirrorOS preview received video. The
  setting stayed at 4500 K during the observed preview interval. A controlled helper failure produced a
  warning without stopping the preview or rewriting saved state. The Camera panel also reported a controlled
  startup restore failure.
- The C920 lost the manual temperature after ordinary runtime resume. In the reference VM, automatic
  reconnect restore successfully verified its immediate readback, but later reads showed manual 5000 K
  instead of the saved 4500 K. Immediate verification is not proof of durable restoration.
- A native handoff from preview to Chrome switched the C920 to automatic white balance even when the USB
  suspended-time counter did not advance. This establishes a limitation on the observed camera/browser
  combination, not that Chrome explicitly wrote the control. Integrated-camera WebRTC evidence still shows
  that hardware controls can affect Chrome output; it does not prove that saved values survive a handoff.

## Decision

This ADR supersedes only the Camera hardware validation venue and sample requirements in
[ADR 0047](0047-camera-panel.md#required-validation) and the associated Story 4.9 Camera checkpoint.

- Use a native installed MirrorOS session as the primary environment for Camera hardware validation. Record
  the exact sample and transport for each result. A C920 result does not qualify a C920s, other cameras, or
  the host laptop as a supported MirrorOS target.
- Keep the reference VM for integration tests that do not depend on USB passthrough. Passthrough results
  remain diagnostic, not a requirement for completing the Story 4.9 Camera checkpoint. Do not mark the
  existing passthrough failures as passed. Existing configure convergence, shell integration, and automated
  tests are still required; their environment and scope remain explicit.
- Keep startup and camera-appearance restoration and add one verified attempt in the owned preview when
  live frames arrive. A failed restore warns without interrupting capture or rewriting saved state. This is
  best-effort restoration, not a guarantee of persistence through device resume, reconnect, or another
  application's capture. Keep USB runtime power management, Chrome camera selection and policy, and the
  existing privilege and discovery boundaries unchanged. No polling, udev override, or additional service
  is introduced.
- The maintainer may explicitly accept the observed C920 persistence and Chrome handoff limitations for
  Story 4.9. Record the acceptance separately at the Camera checkpoint; it is not implied by adoption of
  this ADR or by a successful native preview test. Until that acceptance, the checkpoint remains open.

## Consequences and trade-offs

Native testing measures the physical device rather than the guest's USB state and avoids treating passthrough
artifacts as proof of a MirrorOS preview defect. It does not remove the camera's observed control losses.
Users can verify or adjust controls in the MirrorOS preview, but a successful preview does not guarantee
that the same setting will be active in a Chrome call. Additional hardware or browser qualification can be
recorded separately without changing the existing policies.

## References

- [ADR 0047: Camera Panel](0047-camera-panel.md)
- [ADR 0023: Recognized Unqualified Targets and Target Hibernate Mode](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
- [ADR 0032: Chrome Supply Chain and Update Flow](0032-chrome-supply-chain-and-update-flow.md)
- Local Story 4.9 validation record: `evidence/story-4-9/camera-checkpoint.md`

## Superseded by

`None`
