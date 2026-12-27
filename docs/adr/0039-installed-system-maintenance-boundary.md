# ADR 0039: Installed-system maintenance boundary

## Identifier and title

- **Identifier:** `0039`
- **Title:** Installed-system maintenance boundary

## Status

Accepted (Story 4.7, DEC-035). Implementation and reference VM qualification are separate gates.

## Date

2026-12-05

## Context and question

MirrorOS must update an existing installation without reinstalling. Official Arch packages, external packages, and MirrorOS configuration have different owners and update paths. A full Arch upgrade may succeed even when a later configure step fails. How should the operator approve the work, identify the installed revision, and recover without repeating changes blindly?

## Alternatives considered

- Keep `yay` for installed Limine updates: rejected because it does not bind the installed packages to a reviewed MirrorOS recipe and reusable artifact set.
- Introduce a MirrorOS mirror or package repository: rejected; the local artifact and official Arch paths are sufficient.
- Run an elevated JavaScript or Go maintenance program: rejected; structured analysis belongs in unprivileged JavaScript, and the privileged execution contract is narrow enough for Bash and `jq`.

## Decision

- `operations/maintenance` owns installed-system `inspect`, `plan`, `apply`, and `wait`, with non-applying notices and a Bash recovery path. The maintenance skill is the normal interface, not a prerequisite. The manual procedure is authoritative.
- The maintainer reviews an explicit commit B from a clean checkout. User-owned Node.js through `nvm` performs analysis and stages B. Interactive privileged apply begins in the installed, root-owned active revision A. A validates the approved closed plan and verifies B in root-owned storage before executing it. Root never runs user-owned Node.js or code from the mutable checkout. Do not add system Node.js.
- Keep immutable installed revisions under `/usr/local/lib/mirroros/revisions/`; `/usr/local/lib/mirroros/current` selects the revision for `mirroros-configure`. Legacy migration preserves the original configure payload as A, with an inexact identity if necessary, without relocating boot-first. Activate B atomically only after configure succeeds. Retain the active revision, previous successful revision, and unresolved failed-attempt revisions. Retire older revisions only after a successful activation and record the retirement.
- Root records closed steps and verification in `/var/lib/mirroros/maintenance/state.json`, with attempt evidence under `/var/log/mirroros/maintenance/`. The maintainer can read state and redacted summaries without sudo; unsafe diagnostics stay root-only. Stop on failure, preserve completed work, and retry only a recorded safe step. Never automatically roll back, reboot, or repeat a completed Arch upgrade.
- Official Arch packages use a full system upgrade. The registry identifies only MirrorOS-managed external packages: configure from B for local recipes, the existing [ADR 0032](0032-chrome-supply-chain-and-update-flow.md) flow for Chrome, and an explicit Limine action. User-managed foreign packages are reported, not changed by maintenance. No package is automatically removed because it is no longer declared by B.
- **Partial supersession of [ADR 0008](0008-installation-engine-execution-boundary.md):** replace only its installed-system `yay` update path for the Limine snapshot tools. Its ISO build and installation decisions and the requirement for reviewed sources and unprivileged builds remain in force. Maintenance and ISO construction reuse immutable package sets built with the verified rootless Podman builder from the complete approved recipe, including pinned AUR and upstream commits and Gradle checksum metadata. Root installs only a matching verified local set. Checksums enforce use of reviewed artifacts; they do not prove author signatures, benign content, or complete reproducibility.
- A daily randomized user timer checks revisions, Arch updates and news, and maintenance state. It deduplicates notices and recommends maintenance without staging or applying updates. Normal notices respect Do Not Disturb; only critical bad-state notices bypass it through the shared sender.

## Consequences

- A failure before activation leaves A selected but may leave a partially changed system. Verification and safe resume are explicit, not rollback guarantees.
- `system/maintenance` provides installed maintenance dependencies through configure rather than expanding the base installation. `checkupdates` provides preflight without refreshing the system sync databases.
- The [maintenance contract](../../contracts/maintenance.md) defines interfaces, formats and statuses. The [maintenance procedure](../procedures/maintenance.md) defines approvals, stop points and recovery. The [Story 4.7 decisions](../technical-interviews/story-4-7-system-maintenance_plan.md) provide rationale and qualification scenarios.

## Superseded by

Partially superseded by [ADR 0052](0052-btrfs-systemd-boot-default-and-limine-retirement.md), which ends the Limine action and its package sets. The rest of this decision is unchanged.
