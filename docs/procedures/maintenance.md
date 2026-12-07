# Maintain an installed system

This is the authoritative manual procedure for [Story 4.7](../epics.md#story-47-update-the-system-safely), governed by [ADR 0039](../adr/0039-installed-system-maintenance-boundary.md) and the [maintenance contract](../../contracts/maintenance.md). It describes the intended interface; check the [lifecycle table](../../README.md#lifecycle-commands) for availability.

The `mirroros-maintenance` skill normally guides this procedure. No agent is required. The skill belongs to the MirrorOS-owned shared skill store. If an existing Pi configuration cannot discover it, use the exact one-time link command reported by inspect or configure only if you want to enable it. MirrorOS does not modify existing agent configurations for you.

## Inspect and approve

1. As the installed maintainer, start with the installed `operations/maintenance` command. On a revisioned installation it is `/usr/local/lib/mirroros/current/operations/maintenance`. For a legacy installation use the trusted migration bootstrap; do not run a checkout copy with sudo. For normal analysis, load the maintainer's `nvm` environment if Node.js is not already on `PATH`.
2. Run `inspect`. Review installed ISO and revision identity, earlier attempts, pending verification, Arch news, and official and external package changes. Compare the candidate with the installed revision, not just with the last commit in the checkout. Choose a full commit ID from a clean maintainer-owned checkout; fetch and review as the maintainer, never as root.
3. Run `plan` for the explicit commit using the checkout and candidate inputs shown in command help. Review the staged B identity and manifest, the full revision range, Arch news (including required manual intervention), external-package actions, migrations, file retirements, risks, and restart and verification requirements. Resolve blockers before proceeding. A pacman dependency-resolution blocker is not a request to ignore a dependency or do a partial upgrade. Diagnose the conflicting package and use a separately reviewed repair path before planning again. Explicitly approve any accepted risk, including an inexact legacy A or gaps in revision evidence. A proposed package removal is not permission to remove it.
4. If `checkupdates` is missing, review and approve only the `pacman-contrib` preparation action. It uses `pacman -S --needed pacman-contrib` without refreshing sync databases. If existing databases or mirrors cannot satisfy it, stop and diagnose the Arch issue separately. Do not refresh databases as an automatic fallback or perform a partial upgrade. After preparation, inspect and plan again.
5. If the plan calls for a Limine update, pass `--limine-set PATH` with the exact local B package set, for example copied from a trusted build machine. If a trusted local set was built for another revision with the same complete recipe, run `operations/maintenance build-limine --checkout PATH --candidate COMMIT --reuse-set SOURCE` as the maintainer. It verifies the source and publishes a new B-bound set without running a build or modifying the source. If no reusable set is available, review the proposed build and run the same command without `--reuse-set`; this path requires rootless Podman and Cosign and uses the ISO builder's verified image and recipe. Both paths print the set directory. Rerun `plan` with `--limine-set` pointing to that directory, then review the resulting plan digest before apply. Do not substitute an unreviewed AUR build. Gradle checksum pinning detects changed dependency bytes; it does not establish author signatures, benign content, or bit-for-bit reproducibility. The package-set manifest is not a signature; approve sets only from a trusted build or transfer.

### Hyprlock ABI blockers

[ADR 0040](../adr/0040-hyprlock-abi-transition.md) defines a narrow exception for an official Arch upgrade blocked by the installed `hyprlock-mirroros`. The complete official upgrade and one approved locker replacement must resolve together, without new packages or removals. A maintainer with the reviewed archives can run `plan --hyprlock-set PATH` to preview the exact transaction without applying it; see the [archive review contract](../../contracts/maintenance.md#coordinated-hyprlock-upgrade-review-only). Even when the preview resolves, it emits no executable plan. The runner integration is not yet qualified for operator use; stop at the blocker. Do not try to unlock the action by running candidate code as root, changing signature policy, removing the locker, or applying a partial upgrade. Any manual repair requires separate review and approval; it does not count as a successful maintenance apply or activate B.

## Maintenance notices

The daily randomized user timer checks Arch and recorded maintenance state in the graphical session. To include MirrorOS revisions, create `~/.config/mirroros/maintenance/notify.env` with `MIRROROS_MAINTENANCE_CHECKOUT="/absolute/path/to/maintainer-checkout"`. Use a checkout with remotes you trust. To test it manually as the maintainer, run `maintenance inspect --notify --checkout PATH` with the installed command and Node.js on `PATH`. Output lists detected newer commits, sent notice categories, and any unavailable checks. Fetch updates the checkout's remote-tracking refs, not its checked-out files; no update is staged or installed.

## Apply and monitor

1. Approve the exact plan before any privileged action. Start the installed `apply` command with that approved plan in an interactive terminal and authenticate there with sudo. When assisted, use a new window in the current Tmux session, or Foot through `uwsm app -- foot` in a MirrorOS graphical session. If neither is available, the skill prints the exact command for you to run. Do not supply credentials to an agent or redirect a privileged prompt into a log.
2. Use one blocking `wait --run <run-id>` from a separate unprivileged shell if you need to monitor. It reports the outcome or required action without polling per-step logs. A no-progress timeout is not proof of failure; consult recorded state before restarting anything.
3. After the approved preparation and input checks, maintenance performs the full official Arch upgrade, runs the approved Chrome and Limine actions when needed, then configures from B (including local recipes) and activates it only on configure success. Unregistered foreign packages are not updated. Do not substitute `yay` for the Limine path or work around a failed check by installing different packages.
4. Verify active B, `mirroros-configure` resolution, and affected package versions, provenance, and functional checks. Return to the recorded attempt for follow-up verification. Status `0` means verification is complete; `4` means changes were applied but verification remains pending or failed. Use the contract for other statuses.

## Restart and verify

| Level | Operator decision and follow-up |
| --- | --- |
| Full machine reboot required | Kernel, initramfs, kernel-module or boot-file changes require separate reboot approval. After reboot, verify boot, graphical login, active B and affected components, including Limine if changed. |
| Graphical session restart required | Use only if an affected graphical component cannot be reliably reloaded. Confirm interruption, then verify session startup and the affected components. |
| Service or application restart/reload | Reload only affected components; get approval when the action interrupts current use. Verify their function afterward. |
| Reboot recommended | Low-level changes may still be in use by loaded processes. Explain the recommendation and retain a pending notice/check where appropriate; do not claim a required check passed. |
| No restart | Verify affected components in place. |

Do not reboot automatically. Beyond the approved plan, ask separately before rebooting or taking another consequential action not already approved. Maintenance verifies changed components, not general Epic 5 readiness.

## Stop and recover without an agent

- On failure or interruption, stop and read `/var/lib/mirroros/maintenance/state.json` and the redacted summary under `/var/log/mirroros/maintenance/<run-id>/`. Use detailed evidence only for diagnosis. If Node.js is unavailable, use the installed Bash recovery interface to read the same recorded state and identify safe follow-up actions.
- If configure failed after the Arch upgrade, `current` remains on A. This is not a package rollback: the Arch upgrade and any completed external updates may already be installed. Preserve the staged attempt and its evidence. After fixing the diagnosed cause, resume only the recorded safe step under its approved inputs. Never repeat a completed Arch upgrade automatically.
- If a package transaction or another changing step was interrupted without a confirmed outcome, or a retry is not proven safe, stop and reconcile installed state with Arch or the owning capability's recovery instructions. Do not assume that a missing success marker means nothing changed. Seek new approval for a different candidate, changed plan, manual repair, or recovery outside the approved plan.
- If initial legacy migration fails, the original launcher and files remain. Diagnose the failure before attempting migration again; never move boot-first or its UEFI helper. If activation succeeded but a check failed, diagnose B and leave it active while verification is pending or failed. Maintenance does not automatically roll back.

Daily notices may call attention to a new revision, Arch updates or relevant news, failed attempts, or pending verification. Use them as a prompt to inspect; they do not prepare system updates or approve or apply changes.
