# ADR 0041: Admit official dependencies in a coordinated Hyprlock transition

## Identifier and title

- **Identifier:** `0041`
- **Title:** Admit official dependencies in a coordinated Hyprlock transition

## Status

Accepted. This decision narrowly supersedes ADR 0040's already-installed-target and archive-only constraints for transactions with verified official dependency additions. It does not expose an operator action, authorize an installation, or establish a delivery path for existing runners.

## Date

2026-12-08

## Context and question

[ADR 0040](0040-hyprlock-abi-transition.md) admits a narrowly scoped coordinated Arch and `hyprlock-mirroros` transaction, but only when every target is already installed. An ordinary full Arch upgrade can legitimately pull in new dependencies. A supported coordinated upgrade should preserve that behavior when safe without making the operator build or assemble packages, diagnose ABI changes, or make a separate package repair.

## Constraints and decision criteria

- Keep the exception specific to a proven `hyprlock-mirroros` ABI blocker. The build remains unprivileged and the installed root-owned runner retains authority over application.
- Keep the full official upgrade and one candidate-bound replacement locker in one attended transaction. Admit no removals, unrelated installs, extra foreign packages, repository changes, or weakened signature checks. A partial upgrade is not a fallback.
- Every addition must be an official dependency selected by the full resolver, not an operator-supplied target. Preserve all existing install reasons. New dependencies must have the same reason as in an ordinary full upgrade.
- A one-line maintenance request should lead to a reviewable executable plan on a supported installation, or a clear product-owned blocker. The user approves the exact plan and any reboot, not artifact construction or a series of package-manager workarounds.
- A maintainer can explicitly ask the agent to investigate a blocker and propose a durable product fix. That request permits a separate diagnostic workflow, not an implicit escalation from ordinary maintenance or permission to apply a repair or change the product.

## Alternatives considered

- **Keep review-only plus an attended repair.** This remains a safe stopping point but makes an ordinary Arch dependency change into a maintainer intervention.
- **Add dependencies in a separate transaction or mark reasons afterward.** This splits the reviewed full upgrade or leaves incorrect install reasons if interrupted. Do not select this path.
- **Extend the coordinated transaction to exact official dependencies.** Resolve and record the additions independently, then qualify a mechanism that sets reasons correctly in the same committed transaction. This preserves the full upgrade without broadening the locker exception to other foreign packages.
- **Reduce future ABI coupling.** Review whether an official Hyprlock package can provide MirrorOS's required behavior or whether the patches can be upstreamed. This does not resolve the current installation's transition and is outside this decision.

## Evidence

- ADR 0040 records an attended archive-only trial with 31 existing targets, no removals, and verified preservation of existing install reasons. It does not cover new dependencies.
- In the December 2026 regular lab overlay, the installed runner detected the isolated `libhyprgraphics.so=6-64` blocker. An attended manual repair used 185 reviewed archives in one `pacman -U` transaction: 180 official upgrades, the local Hyprlock replacement, four new official dependencies, and no removals. `ffmpeg` required `librist`, which required `cjson`, `libmicrohttpd`, and `mbedtls3`. These are observations about that repository view, not an allowlist for future plans.
- After the archive transaction, a separate `pacman -D --asdeps` changed only the four new packages' reasons. The full inventory and explicit install set matched expectations. After reboot, Linux `7.3.7-arch1-1`, the approved package versions, and all four dependency reasons were verified; the operator confirmed graphical login and password lock/unlock. Fingerprint was not tested. A possible delay before the lock screen was neither measured nor attributed. The original MirrorOS revision remained active. This demonstrates a manual repair, not atomic install-reason assignment, a successful maintenance apply, or delivery of the proposed action. Lab evidence: `evidence/maintenance/hyprlock-abi-7-overlay-preflight.md` in the overlay maintainer checkout (local, not tracked).
- In the Pi lab test, a short maintenance request surfaced the blocker but stopped short of an executable plan. The supported planner currently emits only a review report for a coordinated transition, and the runner's validators reject additions. Documentation alone did not close the operator gap.
- An offline rootless Podman experiment with unsigned synthetic packages used Arch image `docker.io/archlinux/archlinux@sha256:b40d02afd1b1146911b3cfdc0daa1d50231cc90053966a752acb2adfe83253c0` (pacman `7.1.0.r9.g54d9411-4` in the test image). With all archives passed directly, pacman marked the new dependency explicit; a blanket `--asdeps` also changed the existing explicit reasons. Resolving the new dependency through a copied sync database failed at commit without a configured server, even with its archive in cache. With a `file://` source pointing to a private archive directory and `Usage = Install`, the resolver selected the new dependency without an explicit target, preserved the existing explicit and dependency reasons, and installed the new package as a dependency in the same commit. Removing the required archive caused failure with the installed inventory unchanged. The local lab probe is `.agents/lab-hyprlock-reason-probe.sh`. This tests reason assignment only; it does not qualify the real transaction.
- A second offline probe in the same pinned container exercised cryptographic signatures from fixture keys, a real pacman transaction, and pre-transaction hooks under the pacman lock. Exact targets preserved existing reasons and marked the new dependency as such. Cancellation, extra targets, removals, baseline drift, a missing archive, an untrusted signer and same-size archive corruption left the inventory and explicit install set unchanged. The local lab probe is `.agents/lab-hyprlock-signed-guard-probe.sh`.
- In a separate read-only check, the four official additions reviewed for the base (`cjson`, `libmicrohttpd`, `mbedtls3`, and `librist`) matched the approved archive SHA-256 values and each produced one valid, fully trusted or ultimately trusted Arch signature using `archlinux-keyring 20261204-1` from the pinned test image. A subsequent offline check verified all 188 official archives against the copied `core` and `extra` database records (name, version, filename, digest and detached signature) and the same Arch trust root. The local Hyprlock archive matched its separately reviewed digest. The exact 189 archives, approved sync view, and attended qualification script are staged on read-only media for a disposable VM with no network. No real transaction was run for this check.
- An offline mount-namespace probe bind-mounted only the reviewed `sync` directory read-only. The namespace and its parent saw identical device and inode identities for `db.lck` and the local package state, while the parent retained its original sync view. The first disposable VM attempt passed the real inventory, signatures and 189-target preview, but pacman stopped before upgrading any packages: `DownloadUser = alpm` could not open the staged partial download inside the root-only cache. The signed synthetic probe then passed with `DownloadUser` unchanged when the verified dependency archive and signature were preseeded in that cache.
- A fresh disposable child of the cold lab checkpoint ran the V2 procedure with all four verified dependency archives and signatures preseeded in the private cache. The attended run completed with `ParallelDownloads = 5` and `DownloadUser = alpm` preserved. An independent post-transaction comparison matched the exact 189-target inventory with no removals and an unchanged explicit install set. `cjson`, `libmicrohttpd`, `mbedtls3`, and `librist` were dependencies immediately after the transaction, with no `pacman -D --asdeps` correction; `pacman -Dk` reported no errors. After a separately approved reboot, SSH confirmed Linux `7.3.7-arch1-1`, `hyprlock-mirroros 0.9.7-2.3`, and `hyprgraphics 0.8.0-1`; the operator confirmed graphical login and password lock/unlock over SPICE. Fingerprint was not tested. Host lab evidence (untracked): `~/qemu/mirroros-hyprlock-v2.ELHtQkT3/post-transaction.JdV0s8Mq/`. This qualifies the real attended package mechanism, not the installed runner, plan generation, recovery, or trusted delivery.

## Decision

1. Amend only the already-installed-target constraint of ADR 0040. Starting from a coherent temporary Arch repository view and the exact installed inventory, independently reproduce the sole official-only Hyprlock blocker. Resolve the full official upgrade plus the candidate locker with conflict checks enabled. Derive and display upgrades and new official dependencies separately. Prove that each addition is selected by that resolution and reachable through a required dependency of the approved upgrade; accept the resolver's concrete providers, not arbitrary archive inputs. Reject removals, unexpected replacements, other blockers, and inconsistent or incomplete metadata.
2. Prepare the coordinated artifact inputs through a supported unprivileged MirrorOS workflow. Resolve first, then acquire and verify exact official archives and build or reuse the replacement from B's pinned recipe with reviewed provenance. Keep the operator out of archive assembly and manifest construction. Revalidate artifacts and repository view before emitting a plan; if no compatible recipe or trusted inputs exist, report a maintainer-owned blocker without applying changes. This proposal does not introduce a package repository or distribution service.
3. Emit a distinct closed, exact-plan-approved action only when the installed runner advertises support for that action and has the required tools through an approved delivery path. Bind the installed baseline, full target differences, expected install reasons, archive identities and digests, repository view and B to the plan. A must independently re-resolve and check protected inputs, official signatures, the local recipe binding, and the database state under the transaction lock. B or a user-owned checkout must not authorize its own privileged execution.
4. Commit upgrades and additions together, with the expected install reasons established by the transaction itself. Existing explicit and dependency reasons must remain unchanged; new official dependencies must be marked as dependencies. Do not apply a blanket reason flag to existing packages or add a post-transaction reason repair. Use the V2 mechanism for additions: offer independently verified official archives through a protected local-only `file://` source restricted to installation against the reviewed copied sync databases, so only the resolver adds these targets. In a private mount namespace, expose only the copied `sync` directory read-only; retain the live `local` directory and `db.lck`. Preseed the private cache with each addition and its verified detached signature so pacman does not need to retrieve them as `DownloadUser`. Preserve that configured user, sandboxing, normal hooks and signature policy. Do not generate or refresh repository databases, expose a network server, or fall back to another source. Without a compatible installed runner that enforces these invariants, continue to block additions.
5. Journal the coordinated package step once. Verify the complete inventory and install reasons before configure. Keep A active on configure failure and do not replay a completed package transaction. Preserve current recovery and separate reboot approval. Installations whose active runner cannot handle this action must stop; qualify an explicit trusted delivery path before claiming support for already-blocked installations. This proposal does not authorize an ad hoc bootstrap or a manual repair.

### Maintainer-assisted resolution

When the ordinary update stops, the agent reports what is blocked and whether anything changed. It may offer to investigate if the operator is acting as a maintainer. A short explicit request such as `Resolve the blocker and propose a product fix` starts that workflow; `Update the system` alone does not. This is a workflow choice, not a privilege or role grant.

The agent owns the investigation: gather the relevant inventory and provenance, prepare candidate inputs, and propose the smallest disposable validation that can answer the open questions. Obtain approval for downloads, builds, or any sensitive test action before carrying it out. Put the findings, commands that were actually tested, verification results, and remaining gaps in a reproducible procedure, test, or decision proposal as appropriate. Do not require the maintainer to hand-build a manifest or research the package transition for the agent.

Present two separate decisions where applicable:

- **This installation:** propose a repair only if it can be verified and authorized under current policy. Give the exact scope, command, recovery point, and postconditions for separate approval. An experiment or proposed ADR is not authorization to apply the repair. If no governed repair is available, say so and leave the installation blocked.
- **Future installations:** propose the smallest product, documentation, and test changes justified by the evidence. Route any boundary change through ADR review. Obtain separate approval for implementation and delivery; do not commit, deploy, or enable an exception merely because diagnostic work was approved.

After an approved repair is verified, start a fresh normal plan rather than reusing the blocked one. The user-facing path does not depend on this maintainer workflow once the product supports the transition.

## Consequences and trade-offs

A complete plan can remain valid when Arch legitimately adds dependencies, reducing user-visible maintenance interruptions from this ABI transition. Preparation can require substantial downloads and build time, and exact inputs can become stale. Unknown compatibility, archive drift, unavailable tools, or an unsupported active runner must still block rather than fall back to weaker checks. Other external-package mechanisms remain unchanged.

## Replacement or reversal boundary

Keep the current block whenever the exact dependency set or install-reason semantics cannot be proven. Support for removals, other foreign packages, arbitrary new explicit installs, or new trust or distribution mechanisms requires separate review. If the custom Hyprlock ABI transition is no longer needed, retire the exception through a reviewed change.

## Required validation

- Before implementation approval, demonstrate the attended transaction mechanism with synthetic packages in a disposable environment. Compare against normal full-upgrade semantics for an explicit upgrade, a dependency upgrade, and a newly required official dependency. Verify exact reasons before and after, preservation on cancellation, and rejection of an injected unrelated addition or removal. Prove reasons are set in the committing transaction, not repaired afterward.
- Cover independent planner and active-runner rejection for stale baselines, an unsigned or modified archive, false dependency claims, unexpected providers or targets, and attempted use by an unsupported runner. Exercise successful handling with no additions and with verified additions. Prove that configure failure leaves A active and recovery does not repeat completed package changes.
- Reproduce the real lab case on disposable Btrfs/Snapper/Limine with a supported installed runner and verified artifacts. Verify graphical login and password lock/unlock after an approved reboot, installed versions and reasons, active B, and launcher resolution. Report hardware fingerprint testing separately.
- Start the operator test with only `Pon el sistema al día` using the maintenance skill. Require no handcrafted artifact paths, separate package repairs, repository changes, or VM overlays as part of the operator workflow. For an already-blocked installation, first qualify the delivery route for the supported runner independently. Update the contract and operator procedure before enabling the action for operators.
- Exercise an unsupported blocker with the skill: an ordinary update must stop safely; an explicit maintainer request must produce a reproducible investigation and clearly separate the repair proposal from the product change proposal. Neither proposal may act on the installation or product without its own approval.

## References

- [ADR 0039: Installed-system maintenance boundary](0039-installed-system-maintenance-boundary.md)
- [ADR 0040: Coordinated Hyprlock ABI transitions](0040-hyprlock-abi-transition.md)
- [Maintenance contract](../../contracts/maintenance.md) and [maintenance procedure](../procedures/maintenance.md)
- [Hyprlock source and package provenance](../../capabilities/desktop/lock/sources.md)

## Superseded by

None.
