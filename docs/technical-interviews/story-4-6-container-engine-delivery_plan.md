# Story 4.6 P4 — Container engine delivery — Consolidated Plan

Decisions are traced to `story-4-6-container-engine-delivery_log.md`.

## Shell prompt (TODO-005)

Remove `$docker_context` and its `[docker_context]` configuration from the managed Starship prompt. Starship already suppresses the local Unix socket; the deliberate trade-off is that the prompt will no longer display remote Docker contexts either. Do not change `$container` or the package-provided `DOCKER_HOST`, and do not add a Podman indicator. Update the shell step's `sources.md`. On the fixed reference VM, verify that the indicator is absent and that Compose works through the user socket. [DEC-001]

## Docker shim notice (TODO-006)

Suppress only the emulation notice using `/etc/containers/nodocker`, managed by the container capability, after verifying the mechanism against the Arch package on the fixed reference VM. Document that `docker` invokes Podman and verify that removing the notice preserves useful output, errors, and exit statuses. This resolves the installed-system compatibility issue without changing or qualifying the P8 builder. [DEC-002]

## Socket activation timing (Q8)

Target configure enables the socket offline for the selected user and verifies the declared enablement; verify that it listens at the installed system's first login. Running configure enables and starts only the socket in the selected user's manager and fails with an instruction to log in and rerun if that manager is unavailable. Do not enable linger or explicitly start the API service in either context. Deferring activation until login is necessary in target context but would leave an already active session without the promised socket in running context. [DEC-003]

Running configure must not stop or restart an already active `podman.service`. If the API is still active at the postcondition check, fail with a next step to close API clients, wait for idle exit, and rerun configure. This preserves work in progress without reporting success while the API is active. [DEC-004]

Preserve user-owned masks, replacements, or conflicting links. For the Podman socket, verify the link to the packaged unit and reject a mask or replacement that invalidates it with an actionable message. Do not apply a permissive file-presence check to this socket, or change the existing semantics for other consumers. [DEC-005]

## T14s VPN coexistence (Q6)

Use an attended, non-qualifying checkpoint with the real VPN; the maintainer controls connection and credentials. Establish an authorized host baseline before separately checking TCP egress without DNS, private DNS, and subnet overlap from containers on the default rootless and Compose-created networks. Compare effective subnets with VPN routes locally, since one working endpoint cannot rule out overlap elsewhere. Record only sanitized outcomes per network and check, with no names, addresses, ranges, or raw command output. Missing access or a failing host baseline blocks Q6 rather than passing it. Correct any confirmed collision in P4 and repeat validation before closure; no replacement pool is selected in advance. [DEC-006]

## Fixed reference VM checkpoint (Q8)

Use the same candidate in two independent clean runs. In `--target-root`, verify packages, subordinate IDs and offline enablement before boot; at first login verify that the socket listens with the API inactive before Compose. In `running`, use a pre-P4 baseline without configured Podman, apply from an active session, verify listening without relogin, and rerun at idle to prove no changes. In the graphical session, complete the ADR daily uses and verify on-demand activation and idle exit. The earlier QEMU observations do not replace this checkpoint, and testing `running` only after the target path would not prove fresh activation. [DEC-007]

## Plan dependency

Declare only plan 02-48 as a dependency; P3 is already complete. Link its SUMMARY, ADR 0035, and host inventory §1 as context rather than adding separate dependency entries for those sources. [DEC-008]
