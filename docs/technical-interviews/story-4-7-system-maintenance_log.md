# Story 4.7 system maintenance — decision log

## DEC-001
- **Question**: What is the objective of Story 4.7?
- **Context/Nuances**: The former story was framed around AUR and `yay`, while the current product installs AUR-derived Limine tools from pinned build-time recipes and uses targeted local recipes elsewhere.
- **User Response**: Approved.
- **Decision**: Story 4.7 keeps an existing MirrorOS installation up to date without reinstalling, using a reviewable procedure that also identifies recovery when an update fails. AUR and `yay` are not the objective.
- **Status**: Accepted

## DEC-002
- **Question**: How are Arch package updates, external packages, and `configure` related?
- **Context/Nuances**: Package currency and the applied MirrorOS revision can change independently.
- **User Response**: Approved.
- **Decision**: `pacman` and the official Arch repositories own base package updates. MirrorOS documents dedicated paths for packages Arch does not update. `configure` applies a selected MirrorOS revision. Package updates and revision changes are related but distinct operations.
- **Status**: Accepted

## DEC-003
- **Question**: How should MirrorOS versioning start?
- **Context/Nuances**: The installed `mirroros-configure` copy currently remains the installer snapshot unless separately updated.
- **User Response**: Approved.
- **Decision**: Do not start with SemVer or releases. Record the installation ISO identity, the last successfully applied MirrorOS revision, the latest attempt, and the actually installed package versions. A later `mirroros-configure` rerun must use the last successfully applied revision.
- **Status**: Accepted

## DEC-004
- **Question**: What should MirrorOS adopt from Omarchy's update model?
- **Context/Nuances**: Omarchy uses package channels, a dedicated Arch mirror, packaged Omarchy releases, and per-user migrations.
- **User Response**: Approved.
- **Decision**: Adopt coordinated maintenance and clear active-version identity, but do not create a dedicated mirror or package repository. Use migrations only when reapplying `configure` cannot transform prior state safely.
- **Status**: Accepted

## DEC-005
- **Question**: What role should an AI agent skill have in maintenance?
- **Context/Nuances**: The skill must help maintain personal MirrorOS machines without becoming a runtime dependency or replacing the repository procedure.
- **User Response**: Approved.
- **Decision**: The maintenance skill is the normal tool for updating or catching up a MirrorOS machine. It first inspects without changing state and presents a plan, then executes only approved steps and requests separate approval before rebooting. It lives under `.agents/` as local workflow tooling; the repository procedure remains authoritative and usable without an agent.
- **Status**: Accepted

## DEC-006
- **Question**: Which VM scenarios must validate maintenance?
- **Context/Nuances**: The main risk is a partial update where packages changed but configuration did not complete.
- **User Response**: Approved.
- **Decision**: Validate A-to-B maintenance with a successful reboot, and a failure where Arch updates but `configure` fails. The failure case must show completed steps, pending work, and safe retries without automatically repeating the full update or rolling back.
- **Status**: Accepted

## DEC-007
- **Question**: How should non-Arch packages be handled?
- **Context/Nuances**: Chrome and local recipes already have reviewed paths; Limine has a pinned installation path but no installed-system update path; Gradle dependency integrity remains a known exposure.
- **User Response**: Approved.
- **Decision**: Inventory non-Arch packages and reuse existing paths, including Chrome and local recipes. Prioritize Limine, document what remains unverified for Gradle, and resolve any change to ADR 0008's installed-system path through an ADR.
- **Status**: Accepted

## RISK-001
- **Question**: What risks remain open for design?
- **Context/Nuances**: These were identified before the technical interview and require explicit decisions later.
- **User Response**: Approved for tracking.
- **Decision**: Track partial-update state, code executed with privilege, retirement of state no longer managed by MirrorOS, and the supported upgrade lag.
- **Status**: Pending

## DEC-008
- **Question**: Where should a machine obtain MirrorOS revision B?
- **Context/Nuances**: Root must not execute an uncommitted or mutable working tree. Obtaining or staging B does not make it the active revision.
- **User Response**: Approved.
- **Decision**: B comes from a clean local repository checkout owned by the maintainer user. The skill fetches as that user, requires an explicit commit, and shows the diff from the active revision before applying anything. Root runs `configure` only from an exact staged copy of the selected commit, such as one produced by `git archive`, never directly from the checkout.
- **Status**: Accepted

## DEC-009
- **Question**: How should revision B become active after `configure` succeeds?
- **Context/Nuances**: The installer currently copies the configure code directly into `/usr/local/lib/mirroros/` and links `/usr/local/bin/mirroros-configure` to `/usr/local/lib/mirroros/operations/configure`. Overwriting that tree could leave mixed A/B code after an interruption and removes A as a clean fallback.
- **User Response**: Approved.
- **Decision**: Store each revision in an immutable directory such as `/usr/local/lib/mirroros/revisions/<commit>/`. Keep `/usr/local/lib/mirroros/current` as the stable link to the last successfully applied revision, and make `mirroros-configure` use `current/operations/configure`. Atomically switch `current` from A to B only after `configure` from B succeeds. Existing installations require a one-time migration from the original installer copy. `mirroros-boot-first` remains outside this change unless a later decision includes it.
- **Status**: Accepted

## TODO-001
- **Question**: When should maintenance require a reboot?
- **Context/Nuances**: A reboot must not be assumed for every update. It may be required or recommended after changes such as kernel, boot, `systemd`, or components that cannot be reloaded reliably. DEC-005 and DEC-006 must be clarified when this branch is decided.
- **User Response**: The user challenged the assumption that every update needs a reboot.
- **Decision**: Pending.
- **Status**: Pending

## DEC-010
- **Question**: How should an existing installer copy migrate to the revision layout?
- **Context/Nuances**: The installer currently places configure-owned files directly under `/usr/local/lib/mirroros/`. `operations/boot-first` and `operations/lib/uefi-boot-entry.sh` share the root `operations/` directory but are outside DEC-009.
- **User Response**: Approved.
- **Decision**: Before B is applied, migrate the installer copy into revision A. If `identity.json` has a commit and records a clean tree, name A by that commit. If identity is missing or dirty, preserve it as an inexact legacy revision with a name that does not imply an exact commit. Copy only `operations/configure`, `operations/lib/lifecycle-discovery.sh`, `operations/lib/timing.sh`, `capabilities/`, and `identity.json` into A. Point `current` to A, then point `mirroros-configure` through `current`. Verify `mirroros-configure --help`. After successful migration, remove only the original root copies of those configure-owned files. Keep root `operations/boot-first` and `operations/lib/uefi-boot-entry.sh` unchanged. If migration fails before completion, delete nothing and leave the existing launcher in place.
- **Status**: Accepted

## DEC-011
- **Question**: Where and how should maintenance state be recorded?
- **Context/Nuances**: The skill and manual procedure must resume from the same machine state without inferring it from a conversation. Interruptions must leave the last completed step and enough evidence for diagnosis.
- **User Response**: Approved.
- **Decision**: Keep current root-owned state in `/var/lib/mirroros/maintenance/state.json`: installation ISO, active revision, latest attempt, completed and pending steps, and verification result. Keep one root-owned attempt directory per run in `/var/log/mirroros/maintenance/<run-id>/`: approved plan, executed commands, outcomes, and references to `configure` and package evidence. Update state atomically only when each step closes. An interrupted run leaves the last closed step in state and its attempt log for diagnosis.
- **Status**: Accepted

## DEC-012
- **Question**: What should be checked before the full Arch upgrade?
- **Context/Nuances**: Refreshing `pacman` sync databases without then performing a full upgrade can create a partial-upgrade state. A preflight can reveal visible incompatibilities but cannot guarantee that there is no ABI or behavioral break.
- **User Response**: Approved.
- **Decision**: Before upgrading Arch, list available Arch updates without changing the system `pacman` database, for example with `checkupdates` and a temporary database. Inspect installed external packages for declared dependencies, version constraints, conflicts, and where applicable libraries or language-runtime versions. Classify findings as a blocker, which stops maintenance before any change; a risk requiring review or rebuild, which the plan presents for approval; or no findings. After Arch and external package updates, verify every affected MirrorOS component.
- **Status**: Accepted

## DEC-013
- **Question**: What is the order of a complete maintenance run?
- **Context/Nuances**: External packages and revision B must be applied against the updated Arch system. Preflight blockers must stop the run before changes.
- **User Response**: Approved.
- **Decision**: Run maintenance in this order: inspect state, review Arch notices, and run the non-mutating preflight; stage revision B without activating it; perform the full Arch upgrade; update non-Arch packages through their documented paths; run `configure` from B and activate B only after success; verify affected components, then request or recommend a reboot only when changes require it.
- **Status**: Accepted

## DEC-014
- **Question**: What restart level should maintenance require after changes?
- **Context/Nuances**: Resolves TODO-001. A full machine reboot, graphical session restart, and service or application restart have different verification effects.
- **User Response**: Approved.
- **Decision**: Require a full machine reboot after kernel, initramfs, kernel module, or boot file changes such as Limine; boot verification remains pending until the reboot, and the skill reboots only after explicit approval. Require a graphical session restart only to verify affected graphical components such as Hyprland, Quickshell, portals, or user services that the session cannot reliably reload; unrelated components may still be verified without waiting. Restart or reload a reliable standalone service or application only after approval when it would interrupt use, then verify that component. For low-level changes such as `systemd` or `glibc` still used by loaded processes, recommend a full reboot and record a pending notice, but do not require it unless a specific verification depends on it.
- **Status**: Accepted

## DEC-015
- **Question**: What must be checked before maintenance is considered verified?
- **Context/Nuances**: Story 4.7 verifies affected components; complete readiness verification belongs to Epic 5.
- **User Response**: Approved.
- **Decision**: Always verify that `configure` from B succeeded, `current` points to B, and `mirroros-configure` resolves to that revision. For each updated external package, verify its installed version, provenance, and a minimal functional check specific to that package. After a full machine reboot, verify successful boot, graphical login, and post-update MirrorOS checks. After a graphical session restart, verify that the session starts and affected graphical components respond. If a component cannot yet be verified, the update remains pending verification rather than completed.
- **Status**: Accepted

## TODO-002
- **Question**: Should MirrorOS notify or recommend maintenance when new MirrorOS revisions or urgent kernel or base-package issues are available?
- **Context/Nuances**: The user asked to revisit notifications, recommendations, or alerts for new MirrorOS versions and maintenance needs caused by kernel or base-package issues. Notification delivery must follow the repository's MirrorOS notification rules.
- **User Response**: Deferred for later discussion.
- **Decision**: Pending.
- **Status**: Pending

## DEC-016
- **Question**: What should the skill do when a step fails or is interrupted after changing the system?
- **Context/Nuances**: Automatic rollback is not assumed. Recovery must rely on recorded state rather than conversation memory.
- **User Response**: Approved.
- **Decision**: Stop and resume from recorded state without automatic rollback. Record the step as failed or interrupted together with completed work. On the next run, read `state.json` and the attempt log before proposing actions. Retry only the failed step when safe, such as `configure` from B, and never automatically repeat completed steps such as the full Arch upgrade. If `configure` fails, keep `current` on A and record B as a failed attempt. If a retry is unsafe, explain the system state and refer to the manual recovery procedure.
- **Status**: Accepted

## DEC-017
- **Question**: How should the installed Limine snapshot tools be updated?
- **Context/Nuances**: The artifact currently installs `limine-mkinitcpio-hook` and `limine-snapper-sync` from pinned build-time recipes. ADR 0008 still names `yay` as the installed-system path, so this decision requires an ADR before implementation.
- **User Response**: Approved.
- **Decision**: Reuse the artifact model rather than `yay`. Revision B pins the approved AUR and upstream commits for both tools. Update them only when B pins different commits than A. Show the difference before updating. Install build dependencies as root only from official Arch repositories, build as the maintainer user with `makepkg` without `--syncdeps` or `sudo`, and install the result as root with `pacman -U`. Record versions, hashes, and provenance, then verify boot after the reboot required by DEC-014. If a package is missing or does not match recorded provenance, propose reinstalling it from the approved commits. If preflight finds a compatibility risk, propose rebuilding with the same commits or stop on a blocker. Keep the remaining Gradle verification gap documented.
- **Status**: Accepted

## DEC-018
- **Question**: How should MirrorOS respond to Gradle dependencies pinned only by version in the Limine tool builds?
- **Context/Nuances**: The upstream sources ship no Gradle lockfile or dependency verification metadata. The artifact build and installed-system maintenance must use exactly the reviewed artifacts. Checksums do not prove the original Maven artifacts are benign, verify author signatures, or establish full reproducibility.
- **User Response**: Approved.
- **Decision**: When Limine commits are reviewed or changed, generate Gradle `verification-metadata.xml` with SHA-256 checksums once and store it in MirrorOS beside the approved commits. Inject it before both the artifact build and the installed-system Limine build. Fail the build if Gradle downloads a new dependency or a dependency with a different hash.
- **Status**: Accepted

## DEC-019
- **Question**: How should the skill identify external packages and their maintenance paths?
- **Context/Nuances**: The current machine may contain official Arch packages and external packages installed by the user outside MirrorOS. MirrorOS must not take ownership of user-managed packages.
- **User Response**: Approved.
- **Decision**: Use an explicit repository registry only for MirrorOS-managed external packages. For each package, record the owning capability, recipe or source, approved version, commits or hashes, change and missing-or-modified detection, update step, and functional check. Official Arch packages installed by the user are maintained through the full Arch upgrade and are not registered. Other external packages found through `pacman -Qm` are reported as user-managed and are never updated, rebuilt, or removed by MirrorOS. They block maintenance only when preflight finds that they prevent the Arch upgrade, conflict with a MirrorOS-owned package or file, or have a dependency that the upgrade will definitely break. Possible rebuild needs are shown as risks while remaining user-managed.
- **Status**: Accepted

## DEC-020
- **Question**: What should execute maintenance, and how does the skill interact with privileged application?
- **Context/Nuances**: The skill must not improvise critical maintenance steps. Pi runs each Bash command in a non-interactive process, so it cannot safely answer a `sudo` password prompt; passwordless `sudo` is not recommended.
- **User Response**: Approved. If the user is in Tmux, the operational interface must be a window in the current session.
- **Decision**: A repository command, provisionally `operations/maintenance`, is the maintenance core and exposes `inspect`, `plan`, and `apply`. The skill is the normal interface: it uses `inspect` and `plan`, explains the plan, obtains approval, and starts or supervises `apply`. Privileged `apply` runs in an interactive terminal where the user enters the `sudo` password. In Tmux, that interactive terminal is a new window in the current session. The skill reads state and logs to monitor and resume; the manual procedure uses the same command without an agent.
- **Status**: Accepted

## TODO-003
- **Question**: Which maintenance-command constraints remain to resolve?
- **Context/Nuances**: Identified while validating DEC-020.
- **User Response**: Approved for tracking.
- **Decision**: Resolve the trusted runner bootstrap without executing the mutable checkout as root; language and root-available dependencies under the Bash-first and JavaScript-for-structured-data policy, without relying on the user's `nvm` Node.js; preflight tooling, including whether to declare `pacman-contrib`, and compatibility rules; and the full lifecycle contract for inputs, preconditions, privileges, outputs, evidence, and exit statuses.
- **Status**: Pending

## RISK-002
- **Question**: What happens if maintenance interrupts the agent?
- **Context/Nuances**: Updates may replace Pi, Node.js, terminals, or graphical-session components; session restarts and reboots end the conversation.
- **User Response**: Approved for tracking.
- **Decision**: The command must remain authoritative and resumable from `state.json` and attempt logs, so the skill can reconstruct progress after interruption.
- **Status**: Pending

## DEC-021
- **Question**: What code runs `apply` as root without executing the mutable checkout?
- **Context/Nuances**: Resolves the trusted runner bootstrap part of TODO-003. The user checkout can change after review because of Git operations, uncommitted edits, or other user-owned processes.
- **User Response**: Approved.
- **Decision**: Run `inspect` and `plan` as the maintainer user from the clean checkout. `plan` prepares an exact user-owned copy of B and records its commit plus a SHA-256 manifest of every file. The active root-owned revision A, under `/usr/local/lib/mirroros/current`, starts `apply` as root, copies the prepared B into a root-owned directory, and verifies the commit and manifest before running any code from B. Only then does it execute B's steps, including `configure` from the verified copy.
- **Status**: Accepted

## DEC-022
- **Question**: What language and dependency split should `operations/maintenance` use?
- **Context/Nuances**: Resolves the language and root-dependency part of TODO-003. Root must not execute the user-owned `nvm` Node.js runtime. A system `nodejs` package would introduce a second Node.js beside the MirrorOS-managed `nvm` runtime. Bats suites have been slow, so complex logic should not rely mainly on Bash tests. Go is technically suitable but would require an ADR and a trusted root build path.
- **User Response**: Approved option D.
- **Decision**: Run `inspect` and `plan` as the maintainer user with the `nvm` Node.js runtime. They own complex analysis: revision comparison, external-package registry evaluation, compatibility assessment, and plan generation. Root `apply` uses Bash and `jq` to strictly validate the approved plan, the B manifest, and a closed list of permitted actions, then executes those actions and records outcomes. Root never executes `nvm` Node.js, and MirrorOS does not install a system `nodejs` for this purpose. A Bash recovery mode reports state and diagnoses or resumes a recorded attempt without Node.js. Complex logic is tested mainly with `node:test`; Bats covers the bounded root contract.
- **Status**: Accepted

## DEC-023
- **Question**: How should preflight obtain pending Arch updates without changing the system database?
- **Context/Nuances**: `checkupdates` from `pacman-contrib` is the standard Arch tool for this. Reimplementing it would add custom code and risk subtle `pacman` mistakes. Existing installations may not have it before their first maintenance run.
- **User Response**: Approved.
- **Decision**: Use `checkupdates` from `pacman-contrib` and declare `pacman-contrib` as a maintenance dependency. `inspect` reports whether it is missing on an existing machine. If missing, `plan` includes a preparation step to install it with `pacman -S --needed pacman-contrib`, without `-y`, using the existing sync databases. If that installation fails because the databases or mirror are stale, stop and explain the options; never run `pacman -Sy` automatically.
- **Status**: Accepted

## DEC-024
- **Question**: Where should new installations receive maintenance dependencies and files?
- **Context/Nuances**: `pacman-contrib` is required for maintenance, not for installing or booting the base system. The skill is local workflow tooling and not part of the product runtime.
- **User Response**: Approved.
- **Decision**: Add a `configure` capability, provisionally `system/maintenance`, to deliver `pacman-contrib`, the external-package registry, and the installed `operations/maintenance` path. Do not add `pacman-contrib` to the base installation policy. Keep the maintenance skill outside this capability under `.agents/`.
- **Status**: Accepted

## DEC-025
- **Question**: What format and location should the MirrorOS-managed external-package registry use?
- **Context/Nuances**: Existing capability `sources.md` files and recipes already document provenance. Root must not interpret complex registry rules.
- **User Response**: Approved.
- **Decision**: Store the registry as JSON in the maintenance capability, provisionally `capabilities/system/maintenance/external-packages.json`. Each entry references the owning capability, recipe or source, and governing `sources.md`, and contains only maintenance decision and verification data rather than duplicating full provenance. `plan` reads and validates it with JavaScript; tests ensure every MirrorOS-managed external package is registered and every reference exists. Root does not interpret the registry directly and only executes concrete actions derived by the approved plan.
- **Status**: Accepted

## DEC-026
- **Question**: How should the MirrorOS skill store deliver and update the maintenance skill and other shared skills?
- **Context/Nuances**: `workflow/shared-skills` currently initializes `~/.local/share/mirroros/skills` only when absent, and Pi links skills only when it creates a fresh `~/.pi`. External skills currently resolve the upstream default branch at initialization. The MirrorOS store is MirrorOS-owned, while Pi, Claude, and other agent configurations are user-owned.
- **User Response**: Approved.
- **Decision**: Keep the maintenance skill source with other MirrorOS-owned skills, provisionally `capabilities/workflow/shared-skills/skills/mirroros-maintenance/`. Pin every external skill entry in `external-skills` to an exact repository commit, together with its path and selected skills. `configure` fetches only those commits and verifies them before installation. Regenerate the complete MirrorOS skill store and replace the previous store atomically only when its expected content changes: a MirrorOS-owned skill, an external commit, the pinned skills CLI version, or the `manual-skill.mjs` transformation. Do not download anything on runs where the expected content is unchanged. Agent configurations remain initialize-only and existing configurations are not modified. Updating an external skill means reviewing the new commit before changing `external-skills`.
- **Status**: Accepted

## DEC-027
- **Question**: How should existing Pi configurations access the maintenance skill?
- **Context/Nuances**: DEC-026 updates the MirrorOS-owned skill store, but agent configurations remain user-owned and initialize-only, so an existing Pi configuration does not receive a link to a newly added skill.
- **User Response**: Approved.
- **Decision**: Do not modify an existing Pi configuration. `inspect` or `configure` checks whether Pi can discover `mirroros-maintenance`; if not, it displays the exact link command for the user to run once. Until then, the manual procedure remains available through `operations/maintenance`.
- **Status**: Accepted

## DEC-028
- **Question**: How should the agent open the interactive terminal for `apply` and monitor the attempt?
- **Context/Nuances**: The user wants the agent to open the terminal and monitor execution without requiring confirmations of each step or outcome. Monitoring must minimize LLM commands, prompts, and context.
- **User Response**: Approved.
- **Decision**: In Tmux, the agent opens a new window in the current session and runs the approved plan's `apply` there. Outside Tmux in a MirrorOS graphical session, it opens Foot through `uwsm app -- foot`, following the existing `SUPER+Return` pattern, and runs the same command. If it cannot open a terminal, for example over SSH without Tmux or without a graphical session, it stops and displays the exact command. The agent monitors through one local blocking command, provisionally `operations/maintenance wait --run <run-id>`, which returns only a compact summary on success, failure or interruption, required user action such as approved reboot, or a generous no-progress timeout. The summary includes the current or failed step, outcome, and log path; the agent reads logs only when diagnosing a failure. After plan approval and `sudo` authentication, the agent does not ask for confirmation of each step or result, and requests approval again only for reboot or actions outside the approved plan.
- **Status**: Accepted

## DEC-029
- **Question**: What permissions should maintenance state and logs use so `wait` can read them as the user?
- **Context/Nuances**: The skill and `wait` should monitor without `sudo`, while maintenance evidence must never expose secrets.
- **User Response**: Approved.
- **Decision**: Only root writes under `/var/lib/mirroros/maintenance/` and `/var/log/mirroros/maintenance/`. State and per-attempt summaries are user-readable: directories `0755` and files `0644`, so `wait` and the skill do not need `sudo`. Detailed logs capture command output with redaction and never store secrets. If data cannot be published safely, keep it in a root-only file and have the summary identify its location.
- **Status**: Accepted

## DEC-030
- **Question**: Which exit statuses should `operations/maintenance` use?
- **Context/Nuances**: The architecture already defines normalized lifecycle exit statuses. `wait` must let the skill decide without reading logs except for diagnosis.
- **User Response**: Approved.
- **Decision**: Reuse the normalized lifecycle statuses: `0` when the attempt finished and every affected component is verified; `2` for an invalid plan, unmet precondition, or preflight blocker; `3` for explicit cancellation, including cancellation in the terminal before system changes; `4` when changes were applied but verification is pending or failed, such as a required reboot not yet completed or a component check failure; `5` for `pacman`, build, `configure`, or other external-operation failure; and `6` for internal invariant failure, including inconsistent state, manifest, or contract. `wait` returns the supervised attempt's status.
- **Status**: Accepted

## DEC-031
- **Question**: How much revision lag should maintenance support?
- **Context/Nuances**: Resolves the supported-upgrade-lag part of RISK-001. VM validation cannot certify every possible revision jump.
- **User Response**: Approved.
- **Decision**: Support any A-to-B jump as normal maintenance. `plan` analyzes all MirrorOS changes between A and B, not only the latest commit, and includes migrations, retirement of managed files, Limine changes, and external-package changes. If it lacks information to evaluate the jump safely, or if A is an inexact legacy revision, it does not prohibit the update but requires explicit user approval of that risk. VM validation covers the jump from the earlier installation to the new revision as the minimum test; it does not attempt to certify every possible jump.
- **Status**: Accepted

## DEC-032
- **Question**: How should maintenance retire state installed by an earlier revision but no longer managed by the new revision?
- **Context/Nuances**: Resolves the retirement part of RISK-001. Examples include files, services, links, or packages delivered by A and no longer declared by B.
- **User Response**: Approved.
- **Decision**: Retire only items proven to belong to MirrorOS: they must match what A recorded as installed and remain unmodified. Show every retirement in the plan. Preserve modified, ambiguous, or provenance-less items and report them as conflicts. Use a targeted migration when state must be transformed, such as moving data to a new path, instead of deleting it. Do not automatically uninstall packages no longer declared by B; propose them in the plan for review because the user may still use them.
- **Status**: Accepted

## DEC-033
- **Question**: How many MirrorOS revisions should remain under `/usr/local/lib/mirroros/revisions/`?
- **Context/Nuances**: Retained revisions support diagnosis and manual recovery without accumulating indefinitely.
- **User Response**: Approved.
- **Decision**: Always keep the active revision and the previous successfully applied revision. Keep the revision from a failed attempt until it is resolved successfully or explicitly discarded. Retire older revisions only after a new revision is activated successfully, and record what was retired.
- **Status**: Accepted

## DEC-034
- **Question**: How should Story 4.7 provide maintenance notices?
- **Context/Nuances**: Resolves TODO-002. The user considers maintenance notices part of update and maintenance delivery. A separate checker would duplicate `inspect` logic.
- **User Response**: Approved.
- **Decision**: A daily systemd user timer with a randomized delay runs `operations/maintenance inspect --notify`. It uses the same logic as `inspect`, performs `git fetch` in the maintainer checkout to detect a newer MirrorOS revision, uses `checkupdates` for Arch updates, reads Arch news for relevant notices, and reads maintenance state for failed attempts or pending verification. It notifies only when relevant state changes, without repeating the same notice. It never downloads changes to or applies changes on the system; it only recommends using the skill. Notices use the shared MirrorOS notification sender. Normal notices use a distinct application name and respect Do Not Disturb; only a critical issue, such as a failed attempt that leaves the machine in a bad state, uses the default sender path that bypasses Do Not Disturb.
- **Status**: Accepted

## DEC-035
- **Question**: Which ADR does this plan require?
- **Context/Nuances**: The plan changes ADR 0008's installed-system Limine update path and adds a privileged lifecycle operation. Detailed formats and statuses belong in documentation and contracts.
- **User Response**: Approved.
- **Decision**: Create one ADR, provisionally titled "Installed-system maintenance boundary", before implementation. It replaces `yay` as the installed-system Limine update path from DEC-017 and amends the affected ADR 0008 path; adds `operations/maintenance` as a lifecycle operation with `inspect`, `plan`, `apply`, and `wait`; defines the privilege boundary with user analysis, root Bash and `jq` execution, and A verifying B before execution; and defines active revisions, state, notices, and revision retention. Registry format, exit statuses, and other detailed rules remain in documentation and contracts.
- **Status**: Accepted

## DEC-036
- **Question**: How should Chrome integrate with maintenance?
- **Context/Nuances**: ADR 0032 governs Chrome's existing timer and commands for checking and applying updates from Google's signed channel.
- **User Response**: Approved.
- **Decision**: Register Chrome as a MirrorOS-managed external package while reusing its existing update flow rather than reimplementing it in `operations/maintenance`. `inspect` reports pending Chrome updates through the existing check. `plan` includes a Chrome update when needed, and `apply` runs its approved command and records the outcome. The existing timer remains governed by ADR 0032, and maintenance avoids duplicate notices for the same Chrome update.
- **Status**: Accepted

## DEC-037
- **Question**: How should packages built from MirrorOS local recipes be updated?
- **Context/Nuances**: This covers local recipes such as Sesh, Strata, Kanata, HeidiSQL, Neovim Remote, and the other repository-owned recipes. `configure` already contains their unprivileged build and local installation paths.
- **User Response**: Approved.
- **Decision**: Register all of them as MirrorOS-managed external packages. Update one only when B changes its approved recipe, including `pkgver`, `pkgrel`, sources, or hashes. Use `configure` from B to build and install them, without duplicating that logic in `operations/maintenance`. Verify each package afterward through its installed version, provenance, and registry-defined functional check. If preflight finds a compatibility risk without a recipe change, such as a Python upgrade affecting Neovim Remote, `plan` proposes a same-recipe rebuild.
- **Status**: Accepted

## DEC-038
- **Question**: How should maintenance execute Limine updates and obtain the packages for revision B?
- **Context/Nuances**: The installer, not `configure`, currently installs the Limine tools from packages built for the ISO. The artifact builder isolates their build in a verified rootless Podman Arch container, installs build dependencies only inside it, and exports packages. Limine changes may come from a reviewed upstream update or from a compatibility issue found by preflight. Changing the recipe does not require a new ISO for existing installations; a new ISO is for new installations or known-good artifact promotion.
- **User Response**: Approved.
- **Decision**: Add an explicit Limine action to `operations/maintenance`. `inspect` may report newer AUR or upstream commits but never accepts them automatically. For revision B, build `limine-mkinitcpio-hook` and `limine-snapper-sync` once in the builder's verified rootless Podman flow, with the pinned recipe, Gradle verification metadata, a hash manifest, and provenance. Use that package set both for the ISO build and maintenance. Maintenance verifies that the set belongs to B and its hashes match, then root installs it with `pacman -U`. If a machine lacks the set, maintenance may build it locally through the same rootless Podman flow, exporting only packages and their manifest without installing build dependencies on the host. Boot verification remains pending until the required reboot.
- **Status**: Accepted

## DEC-039
- **Question**: Where is the reusable Limine package set stored, and how does it reach another machine?
- **Context/Nuances**: The package set is generated output. Story 4.7 must not introduce a package repository or distribution service.
- **User Response**: Approved.
- **Decision**: Do not commit the package set to Git. Publish it on the building machine as an immutable directory under `dist/`, identified by revision B and the recipe hash. `plan` accepts an explicit local path to that set, for example after copying it over SSH or from USB. If no path is supplied, or the set does not exactly match B, the plan proposes building it locally in Podman.
- **Status**: Accepted

## DEC-040
- **Question**: Which Limine change requires rebuilding and installing its packages?
- **Context/Nuances**: Refines DEC-017. Comparing only AUR and upstream commits is too narrow because Story 4.7 may change Gradle verification metadata or other build inputs without changing commits. DEC-039 already identifies the package set by recipe hash.
- **User Response**: Approved.
- **Decision**: Compare the complete approved Limine recipe identity between A and B: AUR and upstream commits, Gradle `verification-metadata.xml`, declared build dependencies, build script, every MirrorOS patch or transformation, and package-set format version. Any difference places Limine in the plan as an update or rebuild. Reference VM validation uses B's real Story 4.7 recipe change, such as adding Gradle verification metadata, rather than an artificial trigger.
- **Status**: Accepted

## DEC-041
- **Question**: Which reference VM scenarios must the plan validate?
- **Context/Nuances**: The validation must exercise the default storage option, a real Limine recipe change, partial-failure recovery, and maintenance notices.
- **User Response**: Approved.
- **Decision**: Use disposable installations with the default Btrfs, Snapper, and Limine option. First, install from an A ISO and apply B, which changes at least one MirrorOS-managed external package, the maintenance skill, and the Limine recipe through Gradle verification metadata. Run the full skill flow with `inspect`, `plan`, `apply` in a Tmux window, and `wait`. Verify that Limine leaves verification pending, the skill requests reboot approval, and after reboot the system boots, reaches graphical login, `current` points to B, and `mirroros-configure` uses B. Second, inject a controlled `configure` failure in B only within the VM after the Arch upgrade, verify that `current` remains on A and `state.json` records completed work, the failure, and the safe retry, then resume with the skill without automatically repeating the full Arch upgrade. Third, verify that `inspect --notify` detects a new revision without applying changes.
- **Status**: Accepted

## DEC-042
- **Question**: What validation coverage is required for the other external packages?
- **Context/Nuances**: The VM scenarios validate the general mechanism, not every package-specific recipe, dependency set, or functional check.
- **User Response**: Approved.
- **Decision**: Automated tests cover every registry entry: valid owning capability and recipe or source references, change detection, and an executable functional check. Reference VM validation covers one path per mechanism: a local recipe applied by `configure`, such as Sesh or Neovim Remote; Chrome through its own flow; and Limine through its maintenance action. During real maintenance, a changed package is not verified until its own functional check passes.
- **Status**: Accepted
