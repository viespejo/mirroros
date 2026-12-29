# Maintain an installed system

This is the authoritative manual procedure for [Story 4.7](../epics.md#story-47-update-the-system-safely), governed by [ADR 0039](../adr/0039-installed-system-maintenance-boundary.md) and the [maintenance contract](../../contracts/maintenance.md). It describes the intended interface; check the [lifecycle table](../../README.md#lifecycle-commands) for availability.

The `mirroros-maintenance` skill normally guides this procedure. No agent is required. The skill belongs to the MirrorOS-owned shared skill store. If an existing Pi configuration cannot discover it, use the exact one-time link command reported by inspect or configure only if you want to enable it. MirrorOS does not modify existing agent configurations for you.

## Inspect and approve

1. As the installed maintainer, start with the installed `operations/maintenance` command. On a revisioned installation it is `/usr/local/lib/mirroros/current/operations/maintenance`. For a legacy installation use the trusted migration bootstrap; do not run a checkout copy with sudo. For normal analysis, load the maintainer's `nvm` environment if Node.js is not already on `PATH`.
2. Run `inspect`. Review installed ISO and revision identity, earlier attempts, pending verification, Arch news, and official and external package changes. Compare the candidate with the installed revision, not just with the last commit in the checkout. Choose a full commit ID from a clean maintainer-owned checkout; fetch and review as the maintainer, never as root.
3. Run `plan` for the explicit commit using the checkout and candidate inputs shown in command help. Always use the installed command: the installed runner rejects a plan whose delivered directories differ from its own list, as happens when a newer checkout plans it. An installation that does not yet deliver `targets/` receives it with the second update: the first one only installs the support. Review the staged B identity and manifest, the full revision range, Arch news (including required manual intervention), external-package actions, migrations, file retirements, risks, and restart and verification requirements. Resolve blockers before proceeding. A pacman dependency-resolution blocker is not a request to ignore a dependency or do a partial upgrade. Diagnose the conflicting package and use a separately reviewed repair path before planning again. Explicitly approve any accepted risk, including an inexact legacy A or gaps in revision evidence. A proposed package removal is not permission to remove it.
4. If `checkupdates` is missing, review and approve only the `pacman-contrib` preparation action. It uses `pacman -S --needed pacman-contrib` without refreshing sync databases. If existing databases or mirrors cannot satisfy it, stop and diagnose the Arch issue separately. Do not refresh databases as an automatic fallback or perform a partial upgrade. After preparation, inspect and plan again.
5. Maintenance supports only systemd-boot. If the plan reports `boot-layout-unconfirmed`, stop and investigate instead of adding or removing boot software. Leftover Limine files do not block a valid systemd-boot layout. A system that still boots only through Limine is not maintained; reinstall it from a current ISO.

### Held Arch packages

Hold a package with `IgnorePkg` in `/etc/pacman.conf` only for a known defect, and put the reason and a link to the report in a comment above it. `checkupdates` and the upgrade then omit the package. `inspect` and `plan` list it in `arch.held` whenever a newer version is available.

Before planning, check whether the available version of each held package fixes the recorded defect. If it does, remove the hold, plan the update, and test the affected function afterwards. If it does not, keep the hold. A long hold can leave the package incompatible with the rest of the system, so do not keep one without a current reason. MirrorOS never adds or removes holds.

### Ordinary Arch upgrades with new dependencies

Review `arch.additions` alongside the upgrades. Each row identifies a new official dependency and the package or packages that require it. If the plan reports `arch-additions-runner-unsupported`, stop: the active runner cannot execute this transaction. Do not retry with the old plan, install the dependency separately, or run the checkout as root. Qualify the action on a disposable installed system and establish trusted runner delivery separately before using it on an existing installation.

### Hyprlock ABI blockers

[ADR 0040](../adr/0040-hyprlock-abi-transition.md) defines a narrow exception for an official Arch upgrade blocked by the installed `hyprlock-mirroros`. The complete official upgrade and one approved locker replacement must resolve together, without removals. [ADR 0041](../adr/0041-hyprlock-transition-dependency-additions.md) permits a distinct coordinated action for verified official dependency additions when the active runner advertises support; older runners still block. The ABI 6-to-7 transition was demonstrated on a disposable Btrfs/Snapper/Limine guest: `hyprgraphics 0.7.0-1` to `0.8.0-1` and `hyprlock-mirroros 0.9.7-2.2` to `0.9.7-2.3`, followed by boot, graphical login, and password lock and unlock checks. That evidence does not approve the same archives for another machine or prove fingerprint behavior. Use the current preflight and candidate recipe every time.

With a compatible installed runner, use ordinary `plan` first. If it proposes `prepare-pacutils`, review and approve that exact one-package plan separately. It uses the existing sync databases without refreshing them. Replan after success; a missing `pactrans` does not require replacing the runner. It can reuse or retrieve official archives without asking you to assemble them. If `hyprlock-local-artifact-required` is reported, a maintainer may publish a separately reviewed local replacement as follows, then rerun ordinary `plan` without passing an artifact path:

```bash
maintenance prepare-hyprlock --checkout PATH --candidate COMMIT --reuse-set TRUSTED_SET
```

The set must bind its reviewed recipe to a compatible Hyprlock archive with verified provenance. For a trusted set bound to a different commit, add `--reuse-from SOURCE_COMMIT` with the full source commit ID. Both commits must declare the same complete Hyprlock recipe identity and version, and neither registry may contain the retired Limine action. The command publishes a separate manifest for the target without changing the source or rebuilding the archive. Ordinary planning must still prove compatibility against the current reviewed Arch view. An old runner, missing locker, unresolved dependency chain or unavailable reviewed official archive is a blocker, not approval for a repair. Compatibility on an existing installation must be established through trusted runner delivery and disposable-system qualification.

The planner prepares this action only when the full upgrade adds at least one new official dependency. If it contains only upgrades, `plan` still stops after the locker is published, with `hyprlock-preparation-blocked` and a missing official archive. Do not publish the locker again; offer the review for the [upgrade-only repair](#repair-an-upgrade-only-transition).

#### Prepare and review a coordinated archive set

1. Match the `arch-transaction-resolution` blocker to a diagnostic that the official-only transaction would break the installed `hyprlock-mirroros` dependency on `libhyprgraphics.so`. Record the full candidate commit, installed locker and library versions, full official target list, and pacman configuration. If there are other resolver errors, stop and diagnose them separately. An old cached locker with the installed ABI cannot unblock this transaction.
2. Locate the candidate's pinned [Hyprlock recipe](../../capabilities/desktop/lock/sources.md), and check whether it can produce a replacement for the offered ABI. Reuse an existing archive only if its version, recipe identity, target ABI, checksum, and build provenance match. Otherwise, after approval for downloads and the build, build as the maintainer in a clean, disposable Arch environment with the reviewed Arch inputs. Keep the candidate's authentication patches. Verify the archive metadata and linked ABI; if the recipe cannot produce a compatible package, stop for a reviewed recipe change rather than patching during maintenance.
3. Gather the exact official archives from the **same temporary repository view** as the full preflight. Use the filenames, versions, hashes, and signatures from that view, not a package cache or a later `latest` lookup as authority. Stage the official archives and one replacement in a private directory. Produce `hyprlock-set.json` using the [archive review contract](../../contracts/maintenance.md#coordinated-hyprlock-upgrade-review-only); bind it to the full B commit, the candidate registry identity, the local archive digest, and its build-image provenance. A set from another machine is only a source of inputs; review it again against this machine's state.
4. As the maintainer, run `maintenance plan --checkout PATH --candidate COMMIT --hyprlock-set DIRECTORY`. This needs `pactrans` from `pacutils` and readable verification data. If a tool is missing, propose its acquisition separately; do not install it or refresh the guest's sync databases as part of the preview. Read `arch.hyprlock_review` and require the exact full target set, valid Arch signatures for official archives, one verified local locker, and no new packages or removals. Changed inputs require fresh review. A resolved preview still exits `2` and produces no executable plan. If `hyprlock-dependency-additions` is reported, `arch.hyprlock_review.additions` lists the new official dependencies and their immediate required-by packages. Treat those rows as a diagnosis from the copied databases, not as verified archives or approval to install them.

#### Decide whether to proceed with a separate repair

The new additions path still requires installed-runner qualification and trusted delivery before operator use. Do not hand-author an apply plan, run candidate code as root, relax signature policy, remove the locker, or perform a partial upgrade. A resolved preview is a checkpoint, not permission to install. If the coordinated path stops, including because it would add a dependency, the skill should offer to review whether a separate repair is viable for this installation. Agreeing to that review does not authorize an installation or relax ADR 0040.

If the maintainer elects to repair manually, first review the exact archive identities and digests, expected installed versions and reasons, recovery point, and the proposed attended command under ADR 0040. The demonstrated manual path used one archive-only transaction in a disposable guest. Independently reverify official Arch signatures and the separately approved local archive in protected storage, recheck the complete transaction against live state, and stop on stale inputs, unexpected targets, removals, or a prompt that exceeds the approval. If any of these checks cannot be established, do not proceed. The maintainer must separately approve the repair and any reboot. Verify installed versions and reasons, locker linkage, and after reboot graphical login and lock/unlock; check fingerprint separately where available. This repair neither counts as `maintenance apply` nor activates B. After verifying it, run a fresh `inspect` and `plan` for the remaining MirrorOS work.

#### Repair an upgrade-only transition

This separate repair was used on the ThinkPad T14s and the Framework 13 Pro on 2026-12-29 for the ABI 7-to-8 transition (`hyprgraphics 0.8.0-1` to `0.9.0-1`, `hyprlock-mirroros 0.9.7-2.3` to `0.9.7-2.4`). Each machine needs its own review and approval. Do not run `pacman -Syu` or remove the locker in the meantime.

1. Increase `pkgrel` in the Hyprlock recipe and build it without privileges in a disposable, fully updated Arch container. Check that the package requires the new `libhyprgraphics.so` version and that its file list, modes and PAM file have not changed. If it does not build, stop for a recipe review. Update the lock test and [the package provenance](../../capabilities/desktop/lock/sources.md), and commit.
2. On each machine, resolve the full upgrade together with the new locker against temporary Arch databases, using `pactrans --print-only`. Stop if it removes or adds any package. Download the exact official archives, check their hashes and Arch signatures against those databases, and confirm that the archives alone resolve to the same transaction.
3. Keep the archives of the installed versions until the end, so the change can be undone. Present the full package list with versions and hashes, and obtain approval.
4. In an attended terminal, copy the archives to a root-owned directory, repeat the hash and signature checks there, and install them all with one `pacman -U`. Check that the explicitly installed set has not changed, `pacman -Dk` reports no errors, and `ldd /usr/bin/hyprlock` finds every library.
5. Before ending the graphical session, lock and unlock with the password and, where available, with the fingerprint. Keep another way in, such as SSH. If either fails, restore the previous archives in one transaction.
6. Push the recipe commit, then run a fresh `plan` for it and continue with the normal approval, apply, graphical session restart and verification. The plan rebuilds the locker from the same recipe, so repeat the lock checks after the restart.

## Maintenance notices

The daily randomized user timer checks Arch and recorded maintenance state in the graphical session. Configure enables it offline for the selected user, preserving any user-owned unit, mask, or conflicting link. To include MirrorOS revisions, create `~/.config/mirroros/maintenance/notify.env` with `MIRROROS_MAINTENANCE_CHECKOUT="/absolute/path/to/maintainer-checkout"`. Use a checkout with remotes you trust. To test it manually as the maintainer, run `maintenance inspect --notify --checkout PATH` with the installed command and Node.js on `PATH`. Output lists detected newer commits, sent notice categories, and any unavailable checks. Fetch updates the checkout's remote-tracking refs, not its checked-out files; no update is staged or installed.

### Watched upstream fixes

Some targets carry a workaround for a fault that must be fixed upstream. On the affected machine, the daily notice and `inspect` watch it and report it in `upstream_fixes`: `issues` gives the state of each upstream report and `kernel` says whether the offered or installed kernel includes the known patch. A closed report may be a duplicate or have a different fix, and a kernel with the patch is not proof that it works on this machine.

1. Open the reports and find the fix and the first kernel version that includes it. If it is not the known patch, update `marker` in `capabilities/system/maintenance/upstream-fixes.json`, or replace the entry.
2. Install the kernel that includes the fix through a normal maintenance update, and reboot.
3. Run the withdrawal check in the section named by `guide`. It is attended and can lose the session.
4. If every check passes, commit the withdrawal of the setting from the target together with its entry in `upstream-fixes.json`, and apply that commit through maintenance. If any check fails, keep both and record the result.

## Apply and monitor

1. Approve the exact plan before any privileged action. Start the installed `apply` command with that approved plan in an interactive terminal and authenticate there with sudo. When assisted, use a new window in the current Tmux session, or Foot through `uwsm app -- foot` in a MirrorOS graphical session. If neither is available, the skill prints the exact command for you to run. Do not supply credentials to an agent or redirect a privileged prompt into a log. The attended terminal shows startup checks, elapsed times, and numbered plan steps. During `configure`, it shows each capability as it starts and its result; detailed capability output remains in the private `configure.log`.
2. From a separate unprivileged shell, use `maintenance recover --run <run-id>` to check that apply recorded the matching attempt. Read a terminal result directly; use one blocking `wait --run <run-id>` only for a recorded open step. If no summary appears after a brief startup check, do not start a blocking wait. Apply might still be authenticating or checking inputs. If it exited, check the terminal error and `maintenance recover`; do not launch it again automatically. A no-progress timeout is not proof of failure.
3. After the approved preparation and input checks, maintenance performs the full official Arch upgrade, runs the approved Chrome action when needed, then configures from B (including local recipes) and activates it only on configure success. Unregistered foreign packages are not updated. If configure stops because `reel-hyprland-plugin` needs a build outside the approved plan, for example after updating Hyprland with pacman directly, run `mirroros-configure` to rebuild it, then resume the recorded safe step. Do not work around a failed check by installing different packages.
4. Verify active B, `mirroros-configure` resolution, and affected package versions, provenance, and functional checks. Return to the recorded attempt for follow-up verification. Status `0` means verification is complete; `4` means changes were applied but verification remains pending or failed. Use the contract for other statuses.

## Restart and verify

| Level | Operator decision and follow-up |
| --- | --- |
| Full machine reboot required | Kernel, initramfs, kernel-module or boot-file changes require separate reboot approval. After reboot, verify boot, graphical login, active B and affected components. |
| Graphical session restart required | Use only if an affected graphical component cannot be reliably reloaded. Confirm interruption, then verify session startup and the affected components. |
| Service or application restart/reload | Reload only affected components; get approval when the action interrupts current use. Verify their function afterward. |
| Reboot recommended | Low-level changes may still be in use by loaded processes. Explain the recommendation and retain a pending notice/check where appropriate; do not claim a required check passed. |
| No restart | Verify affected components in place. |

Do not reboot automatically. Beyond the approved plan, ask separately before rebooting or taking another consequential action not already approved. Maintenance verifies changed components, not general Epic 5 readiness.

### Close pending verification

If `apply` returned `4`, inspect the original run with `maintenance recover --run RUN-ID`. After completing the checks appropriate to its restart level and affected components, approve and run this command in an interactive terminal as the original operator:

```bash
sudo /usr/local/lib/mirroros/current/operations/maintenance verify --run RUN-ID --confirm-checks
```

This records your confirmation for that run, rechecks the active revision, launcher and affected packages, and closes verification with status `0` only if those checks pass. Use `recover --run RUN-ID` to confirm the recorded outcome. If an automatic check still fails, verification remains pending. If the installed runner does not list `verify` in its help, report that it cannot record the confirmation. Do not edit the journal, run a checkout copy with sudo, or reapply an update just to clear status `4`.

## Stop and recover without an agent

- On failure or interruption, stop and read `/var/lib/mirroros/maintenance/state.json` and the redacted summary under `/var/log/mirroros/maintenance/<run-id>/`. Use detailed evidence only for diagnosis. If Node.js is unavailable, use the installed Bash recovery interface to read the same recorded state and identify safe follow-up actions.
- For `maintenance-attempt-unresolved`, use `maintenance recover` to identify the recorded run and `maintenance recover --run <run-id>` to review its summary. A newly installed package version does not close an earlier failed step. Do not clear the state or force a new plan past the guard. If no supported resume applies, stop for maintainer-led reconciliation rather than treating a manual package update as completion.
- If configure failed after the Arch upgrade, `current` remains on A. This is not a package rollback: the Arch upgrade and any completed external updates may already be installed. Preserve the staged attempt and its evidence. After fixing the diagnosed cause, resume only the recorded safe step under its approved inputs. Never repeat a completed Arch upgrade automatically. An installed runner implementing [ADR 0042](../adr/0042-coordinated-maintenance-configure-catalog.md) reuses the completed Hyprlock additions action's verified catalog for configure and its resume. If the runner reports a missing, untrusted or mismatched catalog, preserve the attempt and stop for maintainer-led reconciliation. Do not mount a catalog manually, refresh the live sync databases, or use a checkout as root to recover a pre-fix runner.
- If a package transaction or another changing step was interrupted without a confirmed outcome, or a retry is not proven safe, stop and reconcile installed state with Arch or the owning capability's recovery instructions. Do not assume that a missing success marker means nothing changed. Seek new approval for a different candidate, changed plan, manual repair, or recovery outside the approved plan.
- To undo a delivered change, commit the correction or revert on top of the current history and plan that new commit. Planning rejects an older revision whose registry still contains the retired Limine action.
- If initial legacy migration fails, the original launcher and files remain. Diagnose the failure before attempting migration again; never move boot-first or its UEFI helper. If activation succeeded but a check failed, diagnose B and leave it active while verification is pending or failed. Maintenance does not automatically roll back.

### Attested recovery delivery (qualification only)

[ADR 0043](../adr/0043-attested-single-attempt-maintenance-recovery.md) defines a separate, temporary delivery for a pre-fix configure failure. The launcher source is `operations/maintenance-recovery`; its only accepted installed path is `/usr/local/lib/mirroros/recovery/maintenance-recovery`. It requires an independently provisioned root-owned `/etc/mirroros/recovery/maintainers.gpg`. Provision the launcher and establish the maintainer signing key fingerprint through an authenticated channel independent of the recovery release. Never provision them using the failing candidate, a checkout executed as root, or keys shipped alongside an untrusted release.

The release directory contains `manifest.json`, its detached OpenPGP signature `manifest.sig`, and the reviewed replacement `execution.sh`. The signed manifest has schema version `1` and binds `run_id`, `operator`, `active_revision`, `plan_sha256`, the installed `runner_sha256` and `original_sha256` (execution library), and `replacement_sha256`. The launcher imports the files as the operator into protected runtime storage, rejects nonmatching approval or installed hashes, and uses a private read-only file mount to invoke only the installed runner's `recover --resume`. The runner checks the signed manifest's bindings again under its writer lock. The launcher does not replace the active revision or leave the overlay installed.

Do not use the launcher on an operator system until both the publication and key provision process and the installed-system recovery gates are qualified. Even after qualification, approve the exact manifest SHA-256, run ID and attended command separately from the original update. Do not copy qualification keyrings to an installed host.

Daily notices may call attention to a new revision, Arch updates or relevant news, failed attempts, or pending verification. Use them as a prompt to inspect; they do not prepare system updates or approve or apply changes.
