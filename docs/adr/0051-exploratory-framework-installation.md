# ADR 0051: Exploratory Framework Installation Before Known-Good Promotion

## Identifier and title

- **Identifier:** `0051`
- **Title:** Exploratory Framework Installation Before Known-Good Promotion

## Status

`Accepted`

## Date

`2026-12-23`

## Context and question

The Framework Laptop 13 Pro, the sole physical target of the MVP ([ADR 0005](0005-physical-target-change.md)), is now available. The architecture makes an external backup, independent rescue media, and a known-good ISO mandatory before physical installation. No artifact has been promoted to known-good, because the promotion path (Epics 5 and 6) is not complete.

The question is whether MirrorOS may be installed on this laptop before those gates pass, to find hardware problems early.

## Constraints and decision criteria

- An exploratory result must never count as qualification or as the Story 6.4 migration.
- Destructive confirmation, plan binding, and target identity checks stay unchanged.
- No existing data may be put at risk.
- The machine must stay recoverable without a MirrorOS artifact.

## Alternatives considered

1. **Wait for every gate.** It needs no exception, but hardware problems on the only target laptop appear at the end of the MVP.
2. **Remove the gates.** It would weaken the final migration as well. Rejected.
3. **One bounded exploratory exception (chosen).** It gives early hardware evidence and keeps the migration gates. The laptop will probably need a reinstallation for Story 6.4.

## Evidence

- A read-only capture on 2026-12-23 recorded the DMI identity, integrated AMD graphics only, UEFI with Secure Boot disabled, and one eligible internal disk without partitions or signatures.
- Discovery on the machine returned valid facts without reasons or warnings.
- Suspend, hibernation, audio, camera, Bluetooth, and fingerprint were not exercised.

The raw capture stays local under the ignored `evidence/hardware/` directory because it contains unique identifiers.

## Decision

Allow an exploratory, non-qualifying installation of MirrorOS on the Framework Laptop 13 Pro before a known-good ISO exists, under all of these conditions:

- The ISO is built from a clean commit that contains the captured target identity, and that same ISO passes boot and installation in the reference VM first.
- Independent rescue media is available before the installation starts. An official Arch Linux ISO satisfies this condition; the maintainer confirmed on 2026-12-23 that one is already available.
- The internal disk is empty when the plan is reviewed, or an external backup of any data worth keeping exists. An empty disk needs no backup.
- The maintainer attends the installation and gives the normal target-bound confirmation.

The exception covers this laptop only and ends when Story 6.4 starts. Reinstallation is allowed under the same conditions.

## Consequences and trade-offs

- Hardware findings arrive early and can be fixed before the qualified migration.
- Results are recorded as exploratory in the [hardware procedure](../procedures/hardware.md). They do not satisfy NFR27, Story 6.4, or artifact promotion.
- Without a known-good ISO, recovery depends on the independent rescue media and may require a reinstallation. This risk is accepted.

## Replacement or reversal boundary

This exception ends with Story 6.4. Extending it to another machine, or skipping any condition above, requires a new ADR.

## Required validation

- Before installation: confirm each condition in the decision and record the ISO checksum and source commit.
- After installation: record each capability of the hardware matrix as exploratory, including those that fail or are not exercised.

## References

- [Architecture](../architecture.md)
- [Epics](../epics.md), Story 6.4
- [ADR 0005: Physical Target Change](0005-physical-target-change.md)
- [ADR 0006: Guided Live Installation Boundaries](0006-guided-live-installation-boundaries.md)
- [ADR 0023: Recognized Unqualified Targets and Target Hibernate Mode](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
- [Target definition](../../targets/framework-13-pro-amd/README.md)

## Superseded by

`None`
