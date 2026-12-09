# ADR 0045: Exact-hash local recovery for one attempt

## Status

Accepted and exercised once. This is a one-time alternative to the signed delivery requirement of [ADR 0044](0044-attended-recovery-exception.md), not a standing recovery procedure. Normal product delivery remains governed by [ADR 0042](0042-coordinated-maintenance-configure-catalog.md) and [ADR 0043](0043-attested-single-attempt-maintenance-recovery.md).

## Decision

For the specific attempt approved under ADR 0044, substitute direct maintainer review and explicit SHA-256 approval of the replacement library, bound manifest, and attended command for an OpenPGP recovery release. The hash is a content pin, not proof of authorship. This distinction was part of the one-time authorization. Do not fetch a release, enroll a key, install a launcher, or persist a change to the installed revision under this exception.

The approved command imports only the two bound files as the original operator, verifies their hashes and the installed baseline, and mounts the replacement library read-only in a temporary private namespace. The installed runner remains the entry point. Its resume checks bind the operator, active revision, attempt, approved plan and loaded library under the existing maintenance writer lock. It verifies and mounts the retained catalog before configure. When the namespace ends, its overlay disappears. No checkout is an authorized entry point.

The exact approved command, file paths, digests and attempt details are retained in protected local maintenance evidence and are intentionally not published. They are not reusable on another installation or attempt.

## Observed outcome and limits

The approved catalog passed the print-only resolver checks. Limine had a pre-transaction snapshot entry with the referenced kernel and initramfs present; the operator confirmed a rescue medium and accessible data backup. The attended command completed configure and activated the approved candidate. The journal retained the already completed Arch and Limine actions without replaying them. Package queries confirmed the expected locker and graphics versions, boot tooling and four added dependency reasons. The attempt returned status `4` because post-reboot verification remained pending; this observation does not establish a successful boot or functional checks.

This completes the one-time authorization to run the command. Do not repeat it or infer signed-release, launcher provisioning or general installed-system recovery qualification from this outcome. The installed candidate predates the fix and does not acquire a persistent recovery overlay.

## Superseded by

None.
