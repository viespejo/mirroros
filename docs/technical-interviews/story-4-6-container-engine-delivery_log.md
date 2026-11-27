# Story 4.6 P4 — Container engine delivery — Decision Log

## DEC-001
- **Question**: Should the default MirrorOS Starship prompt display the Docker context (TODO-005)?
- **Context/Nuances**: Starship does not show the normal local Unix socket, so removal is a prompt preference, not a Podman compatibility fix. It also removes the remote-context indicator.
- **User Response**: Remove the indicator; confirmed the proposed scope and requested direct registration in both interview artifacts.
- **Decision**: Remove `$docker_context` and its `[docker_context]` block from the managed Starship configuration. Keep `$container` and package-provided `DOCKER_HOST` unchanged; add no Podman indicator. Update the shell step's `sources.md` and verify on the fixed reference VM that the indicator is absent and Compose still works through the user socket.
- **Status**: Accepted

## DEC-002
- **Question**: Should MirrorOS suppress the `podman-docker` emulation notice (TODO-006)?
- **Context/Nuances**: P3 observed the notice mixed with a container ID consumed by a script. Suppression trades an explicit runtime reminder for clean command output; it does not qualify or change the P8 builder.
- **User Response**: Confirmed the recommendation and requested direct registration in both interview artifacts.
- **Decision**: Manage `/etc/containers/nodocker` in the container capability after verifying the mechanism against the Arch package on the fixed reference VM. Document that `docker` invokes Podman. Verify that the notice is absent without losing useful output, errors, or exit statuses.
- **Status**: Accepted

## DEC-003
- **Question**: When must `podman.socket` be listening in the two Story 4.2 configure contexts (Q8)?
- **Context/Nuances**: The existing offline user-unit helper does not contact a user manager or start anything. A mounted target does not have a running installed-system user manager; enabling without starting in `running` would leave an active session waiting for another login.
- **User Response**: Confirmed the recommendation and requested direct registration in both interview artifacts.
- **Decision**: In target context enable the socket for the selected user without starting it; verify it listens at the first login. In running context enable and start only the socket in the selected user's manager. If that manager is unavailable, fail with an actionable instruction to log in and rerun configure. Never enable linger or explicitly start `podman.service`.
- **Status**: Accepted

## DEC-004
- **Question**: What should running configure do if the selected user's `podman.service` is already active on a rerun (Q8)?
- **Context/Nuances**: Stopping the API could interrupt ongoing Compose work. Accepting an active API would weaken the agreed configure postcondition.
- **User Response**: Confirmed the recommendation and requested direct registration in both interview artifacts.
- **Decision**: Never stop or restart the API. If it remains active at the postcondition check, fail with an actionable instruction to close API clients, wait for idle exit, and rerun configure.
- **Status**: Accepted

## DEC-005
- **Question**: How should configure handle user-owned masks or unit replacements that prevent use of Arch's Podman socket (Q8)?
- **Context/Nuances**: The current permissive enablement check can accept the presence of a mask or another unit file. Target configure cannot prove the behavior of a replacement socket without booting the target.
- **User Response**: Confirmed the recommendation and requested direct registration in both interview artifacts.
- **Decision**: Preserve conflicting user-owned configuration. Require the enablement link for the packaged unit without an invalidating mask or replacement; report the conflict and ask the user to review it before retrying. Do not change behavior for other consumers of the existing helper.
- **Status**: Accepted

## DEC-006
- **Question**: What constitutes sufficient VPN coexistence evidence on the T14s (Q6)?
- **Context/Nuances**: A successful connection to one resource does not rule out subnet collisions elsewhere. The T14s checkpoint is attended and non-qualifying; real VPN credentials and identifiers are private.
- **User Response**: Confirmed the recommendation and requested direct registration in both interview artifacts.
- **Decision**: With the real VPN connected by the maintainer, confirm an authorized host baseline, then check TCP egress independently of DNS, private DNS, and subnet overlap for both default rootless and Compose-created networks. Compare effective subnets with VPN routes locally. Record only sanitized results per check and network. If access or the host baseline is unavailable, mark Q6 blocked, not passed. Correct any confirmed overlap in P4 and repeat validation before closure; do not select a replacement pool in advance.
- **Status**: Accepted

## DEC-007
- **Question**: How should the fixed reference VM prove both configure contexts independently (Q8)?
- **Context/Nuances**: The P3 QEMU run is prior evidence, not formal fixed-reference-VM qualification. Running configure after the target path has already enabled and started the socket cannot prove fresh running-context activation.
- **User Response**: Confirmed the recommendation and requested direct registration in both interview artifacts.
- **Decision**: Test the same candidate through independent clean paths on the fixed reference VM. In `--target-root`, verify packages, subordinate IDs and selected-user enablement before boot, then listening and inactive API at first login. In `running`, start from a baseline without configured Podman and prove that configure leaves the socket listening during an active session without relogin; prove that an idle rerun is unchanged. In the graphical session, verify ADR daily uses, on-demand API activation and idle exit.
- **Status**: Accepted

## DEC-008
- **Question**: Should P4 list the already completed plan 02-48 as its sole plan dependency?
- **Context/Nuances**: The precomputed selection was empty, whereas the kickoff cites the P3 SUMMARY and the hub states that P4 depends on P3. The ADR and host inventory are context sources, not numbered plans.
- **User Response**: Confirmed the change from no dependencies to only 02-48.
- **Decision**: Declare only plan 02-48 in frontmatter. Link its SUMMARY, ADR 0035, and inventory §1 in context. The dependency is already satisfied.
- **Status**: Accepted
