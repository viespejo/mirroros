# ADR 0040: Coordinated Hyprlock ABI transitions

## Identifier and title

- **Identifier:** `0040`
- **Title:** Coordinated Hyprlock ABI transitions

## Status

Accepted. This record narrowly amends ADR 0039. Implementation and installed-system qualification are separate gates; acceptance does not authorize installing packages on any machine.

## Date

2026-12-07

## Context and question

[ADR 0039](0039-installed-system-maintenance-boundary.md) puts the full official Arch upgrade before local recipe updates through configure from candidate revision B. On the Story 4.7 P7 reference VM, the installed `hyprlock-mirroros` required `libhyprgraphics.so=6-64`; the full upgrade offered ABI 7. The replacement Hyprlock archive required ABI 7. Pacman correctly refused to upgrade Arch alone. Rebuilding Hyprlock in the later configure step cannot unblock that transaction, and installing the replacement first cannot satisfy its dependencies.

Can maintenance coordinate this ABI transition while preserving the full Arch upgrade, the screen lock, and the authority of the active revision A?

## Constraints and decision criteria

- Keep dependency, conflict, and package integrity checks. Do not remove the locker as an intermediate step, hold back part of Arch, or add a package repository or signing infrastructure.
- Keep the exception limited to the MirrorOS-owned `hyprlock-mirroros` package governed by [ADR 0031](0031-patched-hyprlock-native-fingerprint.md). Do not extend it to an arbitrary foreign package or change authentication behavior.
- Keep analysis and builds unprivileged. The closed privileged action must be implemented and authorized by the installed runner; a candidate, mutable checkout, or plan cannot add root capabilities.
- Preserve the exact-plan approval, attendance, stop, recovery, and revision-activation guarantees of ADR 0039.

## Alternatives considered

- **Keep the blocker and use a separately approved manual repair.** This remains valid for machines whose installed runner does not know the new action. It does not give the maintenance skill a supported path through a recurring transition.
- **Replace the locker temporarily with the Arch package.** This introduces an authentication behavior change and a second package transition. It is not necessary to resolve the dependency conflict.
- **Use a temporary local repository.** This worked in the historical ABI 5-to-6 repair, but the ABI 6-to-7 trial shows that no repository is necessary. A repository adds a trust and configuration path outside this scope.
- **Use one attended transaction over exact local archives.** This keeps the complete official upgrade and makes the additional package explicit. It requires staging the full archive set and verifying the official and MirrorOS archives under different trust rules.

## Evidence

- In the November 2026 Story 4.6 follow-up, an ABI 5-to-6 transition completed in a disposable Arch container and then in an attended T14s upgrade using a temporary local repository. Login and lock/unlock passed on the T14s after reboot. That result supports the coordinated transition, not archive-only execution.
- In the Story 4.7 Task 9 trial, the official-only transaction reproduced the ABI 6 blocker against copied P7 package databases. An archive-only transaction on a disposable P7 overlay then upgraded `hyprgraphics` from `0.7.0-1` to `0.8.0-1` and `hyprlock-mirroros` from `0.9.7-2.2` to `0.9.7-2.3`. The transaction changed 31 packages (30 official and the local locker), with no removals. Official archive hashes and trusted Arch signatures, and the approved local archive hash, were verified before installation. No repository was created and pacman's signature policy was unchanged.
- The overlay booted the updated kernel, reached Wayland login, and passed password lock and unlock. Hyprlock resolved `libhyprgraphics.so.7` without missing libraries. The VM had no fingerprint reader. The original P7 was not upgraded. The trial did not run `operations/maintenance apply`, configure B, activate B, or test recovery.
- A read-only audit compared the original and updated local pacman databases. All 31 targets were already installed and kept their install reasons: 19 dependencies and 12 explicit packages. No version or install reason changed outside the reviewed set. The trial did not exercise a newly installed dependency.

## Decision

1. Narrowly extend ADR 0039's official-upgrade and local-recipe ordering for a proven `hyprlock-mirroros` ABI blocker. The normal official Arch upgrade and post-upgrade local recipes remain unchanged. The exception is not available for speculative drift, unregistered packages, or unrelated components.
2. During planning, use temporary Arch databases to demonstrate the official-only blocker and resolve the complete official target set together with one reviewed Hyprlock archive. Build that archive without privileges from B's pinned recipe against the selected Arch inputs. Bind approval to the expected installed state, B, the recipe and build provenance, and the exact package names, versions and archive digests. Missing inputs or changed targets require a new plan. The initial exception requires every target to already be installed. If the full transaction would install any new package, including a dependency, keep the plan blocked; do not omit that target, install it separately, or proceed with a partial upgrade. A local manifest and hash identify an approved artifact; they are not an Arch signature or independent proof of build provenance.
3. The installed root-owned runner verifies B and validates the closed action against the approved plan. Import the archives into protected storage before checking or using them. Require trusted Arch signatures as well as approved hashes and identities for every official archive. Verify the one local Hyprlock archive against its separately approved hash, identity, and recipe binding. Do not relax the system signature policy or grant trust to other unsigned packages. Recheck installed state and resolve the exact transaction before starting; reject any new package, unexpected version, or removal. Use one attended archive-only package transaction without a repository. The manual trial used `pacman -U`; a supported implementation must demonstrate that it retains full-upgrade semantics for the approved official target set and preserves the install reasons of existing packages.
4. Journal the official and Hyprlock changes as one package step. Record its successful completion and the local recipe provenance before continuing to configure. Configure from B must recognize the already-updated locker and still apply its configuration and postconditions; activate B only after configure succeeds. A later safe configure retry must not repeat the package transaction. An interrupted or uncertain transaction requires reconciliation, not automatic retry, rollback, or reboot.
5. A runner that predates this action rejects it. Qualify automated execution on an installation whose A already contains the new runner. Before offering this path to older installations, review and document a delivery path that does not let B or a user-owned tool authorize itself. A separate attended repair may be evaluated under the existing manual procedure; it must not be reported as a successful maintenance apply or as activation of B. This decision does not select or authorize a bootstrap for existing installations.

## Consequences and trade-offs

The exception makes the demonstrated ABI transition possible without removing the locker or weakening package checks. It adds download and staging costs, release-sensitive planning inputs, and a second verification rule for one local package. Package installation and the active MirrorOS revision remain distinct: a later configure failure can leave A active with the new packages installed. Ordinary upgrades, Chrome, Limine, and all other local or user-managed packages keep their existing paths.

## Replacement or reversal boundary

If Hyprlock no longer needs a coordinated ABI transition, use the normal path and retire the exception through a reviewed change. Support for newly installed targets requires separate review and evidence that their install reasons match a normal full Arch upgrade. A second local package, a repository, a new signing or bootstrap trust mechanism, or a wider privileged executor is not authorized by this decision and requires separate review.

## Required validation

- Cover blocker detection, exact target selection, stale inputs, removals, invalid signatures or hashes, rejection of other local packages, and default-path behavior in automated tests. Prove that a new target, including a required dependency, blocks planning and is rejected by the installed runner before package changes even if the plan includes it.
- Show that the installed runner can validate and execute the coordinated action from A, preserve install reasons, and record the joint package step. Check that a later configure failure keeps A active and a safe resume does not repeat the transaction.
- Qualify activation of B, post-reboot login and password lock/unlock on a disposable Btrfs/Snapper/Limine installation. Record fingerprint validation separately on hardware with a reader; the archive-only prototype did not cover it.
- Review the legacy-runner delivery or manual repair boundary and update the maintenance contract, operator procedure, and package provenance before enabling the action for operators.

## References

- [ADR 0039: Installed-system maintenance boundary](0039-installed-system-maintenance-boundary.md)
- [ADR 0031: Patched hyprlock with native fingerprint for the screen lock](0031-patched-hyprlock-native-fingerprint.md)
- [Maintenance contract](../../contracts/maintenance.md) and [manual procedure](../procedures/maintenance.md)
- [Hyprlock source and package provenance](../../capabilities/desktop/lock/sources.md)

## Superseded by

[ADR 0041](0041-hyprlock-transition-dependency-additions.md) supersedes only the already-installed-target and archive-only constraints for transactions with independently verified, resolver-selected official additions. The remaining boundaries and historical evidence above stand. An installed runner that does not support the new action still rejects additions.
