# ADR 0046: Attested maintenance runner bridge

## Status

Proposed. The qualification-only launcher completed an end-to-end systemd-boot lab run. This is not an operator procedure: production bootstrap, signing trust and release publication remain unapproved.

## Context

[ADR 0039](0039-installed-system-maintenance-boundary.md) enters privileged apply through the active installed runner. Arch upgrades before candidate activation. If the active runner cannot execute an approved action, publishing a compatible candidate alone cannot break that dependency. An ordinary upgrade exposed this when `webkit2gtk-4.1` began to require `librice`: the old runner refreshed the sync databases and stopped before installing packages.

On the disposable lab VM, a temporary official catalog resolved 117 upgrades and one new dependency (`extra/librice 0.4.3-1`). In a separate rootless namespace, native Pacman with fixture packages rejected a version mismatch and aborted before installation when a late extra target reached the pre-transaction hook. The exact fixture transaction installed the addition as a dependency. This tests the transaction helper, not runner delivery, an installed-system apply, or the real Arch package installation.

## Alternatives considered

- Activate the candidate or replace active revision files before upgrading: breaks the installed revision identity and configure-before-activation boundary.
- Install the new dependency separately, or run the checkout as root: breaks the approved full transaction or the privilege boundary.
- Extend the recovery overlay to fresh apply: [ADR 0043](0043-attested-single-attempt-maintenance-recovery.md) binds one execution library to a failed configure resume; fresh apply also needs compatible entry-point and input validation code. [ADR 0045](0045-exact-hash-local-recovery.md) was a one-time exception, not a release channel.
- Install a permanent maintenance runner with a separate lifecycle: broader than needed to test the compatibility bridge and adds an ongoing privileged update surface.

## Proposed decision

1. Use a separately installed, minimal launcher to authenticate and stage one compatibility runner release independently of Arch and of the candidate. Start with a closed release manifest signed with a dedicated maintainer OpenPGP key. Verify it with the installed `gpgv` and a pinned root-owned keyring. Provision the launcher and keyring through an independently authenticated bootstrap: confirm the key fingerprint out of band and verify the exact reviewed bootstrap artifact before placing it in a trusted root-owned path. Neither the bridge bundle, the failed installation attempt, nor the mutable checkout may supply the authority for that bootstrap. If the trust route cannot be established, stop. A digest pins reviewed bytes; it does not establish authorship.
2. The signed release identifies its source revision, supported action and plan schema, target active revision and installed runner identity, and a closed inventory of delivered files and digests. The first prototype authorizes only fresh ordinary apply requiring `arch-upgrade-additions`, to a candidate that natively supports that action. Reject unexpected files, path traversal, links, mutable ancestors, unsupported release formats, and incompatible baselines. Import as the operator and verify the complete root-owned staged copy before any delivered code runs. Stage is a separate attended approval of the release and command; it does not run Pacman, change `current`, edit the journal, or authorize apply.
3. Unprivileged planning may recognize the explicitly selected staged release. It still inspects the actual active revision and package inventory, shows each approved addition with name, version, repository and requiring packages, and binds the release manifest digest to the new plan. Require separate attended approval for the exact plan path and SHA-256 and the explicit bridge invocation. The runner must not interpret a normal plan with no bridge binding as bridge authorization.
4. Execute only from the fixed trusted launcher and its verified staged payload. Use the ordinary maintenance writer lock from final binding and journal checks through apply; avoid a separate competing write lock. Under that lock, recheck operator, release, plan, installed revision and runner identity, then claim the approved invocation once before changing packages. Preserve ordinary candidate verification, Arch transaction checks, and configure-before-activation. Do not write to an installed revision, change the normal launcher, reopen the previous plan, clear a journal blocker, or resume under this bridge. Leave sufficient evidence to reconcile interruption without assuming that packages were unchanged or automatically reusing the authorization. Disable further bridge execution after the invocation and preserve its audit record. Follow-up verification uses the normally activated runner when compatible. Reboot remains separately authorized.
5. Keep any existing attempt intact. If inspection reports an unresolved attempt, bridge delivery does not make it safe to proceed. Reconciliation, if needed, requires its own reviewed authority and evidence; this proposal does not define it.

## Unprivileged delivery prototype

On the disposable lab VM, a temporary user-owned harness verified an inert release copy with `gpgv` using a separate lab-only keyring, and matched its manifest to the VM's installed revision and runner digest. It rejected a wrong signer, modified manifest or payload, a correctly signed release for a different revision, an extra file, a symbolic link, changed plan bytes, a concurrent lock holder and a second claim. The exact fixture was claimed once without executing the payload. The harness removed its throwaway keys and staged files on exit.

This demonstrates basic release, plan and claim checks only. The lock and claim directory were fixtures, not the installed maintenance lock or journal. It does not qualify root-owned provisioning, protected import, interruption recovery, payload execution or the actual Arch transaction.

## Installed lab verifier

After separate attended approvals, the lab installed a root-owned, lab-only verifier and a disposable keyring independently of the signed fixture bundle. The verifier imported the fixture as the operator into protected storage, verified the release and approval digests, and created a root-only claim under `/run` while holding the actual maintenance writer lock. A separate read-only privileged query confirmed the exact claim; an unprivileged query confirmed the lock was released, no maintenance state was created, the active revision was unchanged, and `pacman -Dk` reported no database errors. No payload was executed and no packages were installed.

An attended negative run against the installed verifier rejected a wrong signer, modified manifest, modified payload, changed plan bytes, an extra file, a symbolic link, an occupied maintenance lock, and reuse of the claimed plan. Each case returned its expected diagnostic; only lock contention returned status `3`, and the other refusals returned `2`. The lock was free afterward, the active revision was unchanged, no maintenance state was created, the real dependency remained absent, and `pacman -Dk` reported no database errors.

The lab bootstrap used explicit hash approval and a disposable key, not production trust establishment. These checks do not qualify interruption recovery or a bridge that executes real maintenance.

## Internal apply handoff prototype

The Bash apply library accepts a protected manifest from the qualification-only `operations/maintenance-runner-bridge` launcher. The launcher authenticates a closed release during stage and again before loading its libraries from protected runtime storage. The handoff validates the manifest against `runner_bridge.manifest_sha256`, the operator, the candidate and the installed revision and runner under the ordinary writer lock. It takes the existing apply path and records the manifest in the private attempt evidence. Ordinary apply and resume reject a bridge-bound plan. A non-successful previous state blocks the bridge even when ordinary apply would allow a new plan after a status `2` refusal.

Contract tests exercise successful handoff through simulated package operations and verify refusal on normal apply, missing binding, changed installed runner, failed previous state and an interrupted prior handoff. An explicitly selected `--runner-bridge` release is described by the installed launcher and bound by digest to the plan. Release review must establish that the exact candidate has native support for this action before signing.

## Installed lab apply outcome

The executable launcher was provisioned independently in the restorable lab with an approved hash and a lab-only trust anchor. It staged an independently approved signed release and the unprivileged planner produced a plan bound to that release. A separate attended approval authorized only that exact plan, for candidate `296c372672aab0dbee963af9e2462237b3ac8a91`.

The run completed the official additions transaction, Chrome and Limine, then stopped at configure with status `5`. All 118 official target versions matched the plan, and Pacman reported `librice 0.4.3-1` as installed as a dependency. The package database check passed. The originating revision remained active and the lab was not rebooted. This demonstrates signed runner delivery and the exact real Arch additions transaction, not candidate activation or end-to-end qualification. The bridge does not authorize replay or resume of this attempt.

The private configure evidence identified `system/boot-splash`: it observed both systemd-boot and Limine configuration and refused the ambiguous layout. The lab had booted with systemd-boot. Before apply, the planner classified both absent Limine helper packages as drift and proposed `limine-update`; Pacman recorded that action installing both helpers and their `limine` dependency. These were separate from the 118 verified Arch targets. The follow-up separates package applicability from drift and binds the applicable boot layout into new plans. Repository tests cover the absent Limine pair on systemd-boot, an ambiguous layout, and absent installed-only recipes. The complete separate Limine transaction on a Limine installation remains unqualified.

The lab was restored to its pre-attempt checkpoint before staging a newly signed lab release and generating a fresh plan for candidate `6efa2d81cde2da33010b864c09ec3f9df3a4db4e`. The plan detected systemd-boot and did not request a Limine action or package set. In run `11e04daa-55c3-4b53-9d00-44691dae52cd`, all 118 official target versions matched the approved plan. Pacman recorded `extra/librice 0.4.3-1` as a dependency required by `webkit2gtk-4.1`; Chrome updated, configure completed and the candidate was activated without installing Limine.

After a separately approved reboot, the lab ran kernel `7.3.9-arch1-1` with an active local Hyprland session and Strata running. The installed configure launcher resolved to the candidate, and `pacman -Dk` reported no database errors. Verification through the activated runner closed the original attempt with status `0` and no pending steps. This qualifies the exact systemd-boot lab scenario, not production trust or the separate Limine transaction.

## Production bootstrap and publication proposal

- Establish a dedicated production signing key under maintainer control. Confirm its full fingerprint through an authenticated maintainer channel independent of the release download. Keep private key material and revocation material outside the repository and off operator systems. A lab key, an unsigned Git branch, or a digest obtained only alongside a downloaded artifact does not establish trust.
- Publish the reviewed bootstrap separately from the bridge release. Its authenticated record binds the source revision, launcher digest, public keyring digest and full signing fingerprint. The attended operator verifies that record before installing the launcher and keyring to their fixed root-owned locations. Provisioning does not stage a release, edit the journal, change `current`, or install packages. If independent authentication is unavailable, stop.
- Publish a separately signed bridge manifest and closed payload for each reviewed baseline and candidate. Approve the exact release before staging, then approve the fresh plan path and SHA-256 separately. A published candidate or a verified release alone does not authorize either staging or apply.
- If the production key expires, is compromised or must be rotated, stop bridge use. Reprovision trust through the same independent channel, remove the retired signer from the installed keyring and verify that old staged releases are refused. Preserve the journal and release evidence; do not make an old release or approval transferable to the replacement key. Exercise ordinary rotation and compromise response before operator use.

## Prior attempt reconciliation

The workstation that exposed this issue still records a failed `arch-upgrade` with status `2`, no completed actions and `safe_retry: false`. The old runner may have refreshed sync databases without installing packages. Neither the status nor matching package versions alone authorizes a fresh bridge run: the current bridge intentionally refuses a non-successful previous state. Review the recorded attempt, its transaction evidence and current installed state separately. Any supported way to record reconciliation must preserve the failed attempt, distinguish a refusal before package installation from partial execution, and require separate review and lab qualification. Do not clear the journal, retry the old plan, or weaken the bridge guard as part of bootstrap.

## Required validation before acceptance

- In a restorable installed VM with a pre-fix runner, rehearse independent launcher and key provisioning with lab-only keys. Demonstrate that staging changes neither the active revision nor package state or maintenance journal. The lab baseline has no preinstalled attested recovery launcher or keyring and no maintenance state file; do not assume installed trust.
- Reject wrong signer, modified manifest or files, extra files, insecure paths, changed active runner, mismatched operator or plan, an existing unresolved journal, reuse, and concurrent apply. Verify that cancellation and interruption leave evidence and no automatic retry. Check these outcomes before any package installation is permitted.
- Generate and approve a fresh real Arch plan on the lab VM. Demonstrate drift rejection before package changes and an exact full upgrade that records the new package as a dependency. Verify ordinary candidate activation only after successful configure, and independently exercise the failure boundary where configure does not succeed. Compare the active revision files, package inventory, reasons and journal across the relevant runs. Use separately approved reboot and functional checks when required.
- Before operator use, review the prototype outcome, exact bootstrap and publication procedure, key rotation/revocation handling, and plan/runner compatibility. Do not install lab trust on the workstation. If the workstation still has an unresolved attempt, resolve it separately before requesting a fresh plan approval.

## Superseded by

None.
