# Story 4.6 P8 — Build on Rootless Podman — Consolidated Interview Plan

## Early qualification

After the minimal native `podman` migration, run a complete build on the fixed, configured MirrorOS reference VM with explicit execution authorization, before closing regression testing and documentation. Do not repeat the shim trial: [Track 7](../../prototypes/container-engine/README.md#results) stopped before startup because of the shim notice, and [P4](../../.agents/plans/02-49-story-4-6-container-engine-delivery-SUMMARY.md) verified its suppression but did not rerun the ISO build. The checkpoint must record stages reached, timings, publication, and cleanup, retaining raw evidence only in ignored paths. If progress would require changing engines or crossing the existing privilege boundary, record the blocker and route it through an ADR without applying a fallback [DEC-001].

## Local rootless engine boundary

Select local mode explicitly for every builder Podman invocation so a configured remote connection cannot redirect construction. Before image pull, verify that the selected local engine reports rootless operation; otherwise stop with actionable guidance. The current rootless `--privileged` path remains the qualification target, not a grant of host root. Do not change connection settings, `DOCKER_HOST`, or P4's Compose socket. Test the preconstruction rejection with doubles [DEC-002].

## Qualification coverage

Require a successful real default invocation on the fixed MirrorOS reference VM to exercise the shared Pacman cache. Use doubles to verify that `--no-cache` omits the cache mount and neither modifies nor deletes the volume. The early checkpoint can count if its checkout is clean and the builder code remains unchanged; otherwise rerun the final builder with explicit authorization. Verify publication, bundle checksums, the package manifest, and removal of the run container and workspace without claiming boot or installation qualification [DEC-001, DEC-003].
