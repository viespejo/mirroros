# Story 4.6 P8 — Build on Rootless Podman — Decision Log

## DEC-001

- **Question**: When and where should P8 first exercise the complete native rootless build?
- **Context/Nuances**: [Track 7](../../prototypes/container-engine/README.md#results) stopped before container startup because the shim notice contaminated the captured container ID. [P4](../../.agents/plans/02-49-story-4-6-container-engine-delivery-SUMMARY.md) verified the package-supported `/etc/containers/nodocker` marker but did not rerun the ISO build. This is not an open shim issue or evidence that later rootless stages pass.
- **User Response**: Confirmed the revised proposal and explicitly requested registration in both interview artifacts.
- **Decision**: After the minimal native `podman` migration, run a complete build on the fixed, configured MirrorOS reference VM with explicit execution authorization, before closing regression testing and documentation. Do not repeat the shim trial. Record stages reached, timings, publication, and cleanup; retain raw evidence only in ignored paths. If progress requires a change of engine or privilege boundary, record the blocker and route it through an ADR without applying a fallback.
- **Status**: Accepted

## DEC-002

- **Question**: How should the builder handle configured Podman remote connections?
- **Context/Nuances**: Native Podman avoids the Docker shim but can still target a remote engine. A non-root wrapper does not by itself verify that the selected engine is rootless. Container `--privileged` under rootless Podman does not grant host root.
- **User Response**: Confirmed the explained approach and explicitly requested registration in both interview artifacts.
- **Decision**: Select local mode explicitly for every builder Podman invocation. Before pulling the image, verify that the local engine reports rootless operation and fail with actionable guidance if it cannot be confirmed. Do not modify remote connection configuration, `DOCKER_HOST`, or the user socket provided by P4. Cover the rejection before construction with test doubles.
- **Status**: Accepted

## DEC-003

- **Question**: Which build variants need real execution to close P8?
- **Context/Nuances**: The default invocation exercises the shared Pacman cache volume. A second real build solely for `--no-cache` is not required when doubles prove that it omits the mount and leaves the volume untouched. A published bundle does not qualify ISO boot or installation.
- **User Response**: Confirmed the proposed qualification scope and explicitly requested registration in both interview artifacts.
- **Decision**: Require one successful real default build on the fixed MirrorOS reference VM. The DEC-001 checkpoint can count if run from a clean checkout and the builder code is unchanged afterward; otherwise repeat on the final builder with explicit execution authorization. Use doubles for `--no-cache` and verify the real bundle, checksums, manifest, container cleanup, and workspace cleanup.
- **Status**: Accepted
