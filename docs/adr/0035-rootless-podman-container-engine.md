# ADR 0035: Rootless Podman Container Engine

## Identifier and title

- **Identifier:** `0035`
- **Title:** Rootless Podman Container Engine

## Status

`Accepted`

The maintainer accepted this ADR on 2026-11-26 at the plan 02-48 Track 7 gate (DEC-008), after reviewing
passing daily-use and socket checks and package-provided `DOCKER_HOST`. The gate used an attended QEMU lab
run rather than formal qualification of the fixed reference VM. The build result is evidence for P8 only.

## Date

`2026-11-26`

## Context and question

Story 4.6 names Docker for daily development. The host uses rootful Docker with `docker` group membership,
services active but disabled, the default data root on ext4, and a `credHelpers` configuration without inline
`auths` entries. Helper use was not confirmed as a daily workflow (P2 host inventory §1, 2026-11-23; the
[interview log] records the relevant findings without host identifiers).

Which engine preserves everyday container and Compose workflows without giving packages, editor extensions,
coding agents, or other processes running as the developer a root-equivalent daemon socket? Hardening container
images addresses a different boundary: it does not limit what an authorized host-side Docker client can ask a
rootful daemon to do.

## Constraints and decision criteria

- Ship one engine from the official Arch repositories. Preserve daily run, Compose and image build workflows
  without a root daemon, `docker` group membership or a privileged socket grant.
- Keep the installer, storage layout, NetworkManager and DNS policy unchanged. Registry authentication stays
  user-owned; do not record private configuration or identifiers (D-008, D-016).
- P4 owns installed-system delivery. P8 owns the build and test-double migration. Neither implementation belongs
  in the prototype. Story 4.6 scope changes only in the same commit as acceptance (DEC-002, DEC-007).

## Alternatives considered

1. **Rootless Podman (selected).** Official Arch packages cover the daemonless CLI, command shim and Compose client.
   The API is available on demand as the same unprivileged user, and the usual rootless network backend is pasta.
2. **Rootful Docker.** Best compatibility with the host and Docker plugins. The host's group membership makes the
   daemon accessible to every process of the developer; socket activation changes when the daemon runs, not what
   a client can do. Omarchy enables `docker.socket` and omits group membership by default, with privileged access
   for normal use and explicitly opt-in root-equivalent group access. Neither routine elevation nor group access
   meets the proposed privilege boundary.
3. **Rootless Docker.** Avoids a rootful daemon and preserves more Docker CLI semantics, but Arch community guidance
   uses AUR `docker-rootless-extras`, and it retains a per-user daemon and user-mode networking for daemon activity.
   Podman meets the proposed workflows with official packages and no daemon for native CLI use.
4. **Temporary access to a rootful socket.** Shortens the access window but any process of the developer can use
   the same root-equivalent access while the grant is active. Rejected for the same threat as permanent membership.

## Evidence

- The [interview log] and [consolidated interview design] record the rationale and validation contract
  (DEC-001–DEC-016; DEC-008 refines the original acceptance rule).
- Arch `extra` snapshot, checked 2026-11-26: [podman] `6.2.1-1` and [podman-docker] `6.2.1-1` (x86_64),
  [docker-compose] `5.8.0-1` (x86_64), and [containers-common] `1:0.70.0-2` (any). These are observations, not
  pins. The `podman-docker` package archive contains `/usr/bin/docker` and `/etc/profile.d/podman-docker.sh`.
  For a non-root user, the profile sets the user socket URL only if `DOCKER_HOST` is empty or unset and
  `XDG_RUNTIME_DIR` is nonempty. Delivery to the actual session must be tested.
- Omarchy comparison, checked 2026-11-26 at commit `e33c5a8fe2b91a92857d960ee7295e92e25d8d32`: its [base packages]
  include `docker`, `docker-buildx` and `docker-compose`; its [service setup] enables `docker.socket`; its
  [Docker setup] and [opt-in group command] explicitly distinguish the default from root-equivalent group access.
- Archiso [v89 release notes] (2026-07-25) added non-root `mkarchiso` via `unshare` on kernels with user namespace
  support. MirrorOS vendors the [v92 releng profile]. Upstream support does not prove that the current MirrorOS
  container build, nested namespace operations or export work rootless.
- [Track 7 results] (2026-11-26): the attended QEMU lab used the basic reference hardware and a clean configured
  MirrorOS installation, not a formal run of the fixed reference VM. The guest confirmed the four package
  versions above. All three daily uses and the socket postconditions passed. The packaged `DOCKER_HOST`
  reached the login shell, uwsm user manager and graphical terminal; no DEC-004 fallback was needed.
  Subordinate IDs, default rootless overlay storage and the credential-helper fixture also passed. Cleanup
  verified the absence of the prototype packages and user units.
- The unmodified build failed before starting the container: the shim's emulation notice was captured with
  the ID, which the builder rejected. No ISO was produced; uninstall removed the retained resource and
  workspace. This is P8 evidence only and does not validate the later rootless build stages.

## Decision

- **Engine and compatibility (DEC-001, DEC-005, DEC-012):** use rootless `podman` from Arch as the only engine;
  install `podman-docker` for `docker` command continuity and `docker-compose` as the Compose client against the
  user `podman.socket`. An interactive alias cannot replace the shim for scripts. Native builds use `podman build`;
  `docker buildx build` through the shim is a build synonym to be validated, not the `docker-buildx` plugin or
  BuildKit. Multi-platform builds, `buildx bake` and registry build cache are out of scope.
- **Activation and API discovery (DEC-003, DEC-004, DEC-006):** configure leaves the packages installed and the
  user socket enabled and listening, with no Podman API service running before first use. The API service runs as
  the user on demand and exits after inactivity. Use the package's `DOCKER_HOST` pointing at
  `unix://$XDG_RUNTIME_DIR/podman/podman.sock`; MirrorOS does not duplicate the export. If the package does not
  supply it in the session, validate and record the DEC-004 configure-managed `environment.zsh` fallback sourced
  by `zshrc` before acceptance. No Docker context or product-wide environment mechanism is added.
- **Subordinate IDs (DEC-013):** keep the installer's `useradd` behavior. Configure checks the user's entries in
  `/etc/subuid` and `/etc/subgid`; on failure it points to `usermod --add-subuids/--add-subgids`, then
  `podman system migrate`, rather than allocating ranges automatically.
- **Storage and networking (DEC-009–DEC-011):** use default rootless storage under `~/.local/share/containers`
  with the effective Arch storage driver, and default rootless networking with pasta. No dedicated subvolume,
  NOCOW, quotas, automatic pruning, host firewall, NetworkManager or `containers.conf` changes.
- **Authentication (DEC-014):** MirrorOS writes no registry authentication configuration. Podman can fall back to
  the user's `~/.docker/config.json` and its `credHelpers`; `podman login` uses Podman's own `auth.json`.
- **Delivery (DEC-002, DEC-007, DEC-008, DEC-016):** P4 delivers the installed engine independently of P8. Until P8
  migrates the build and test doubles to native `podman`, the supported build stays on the current host. Track 7
  runs the unmodified build through the shim as P8 evidence only, not as a supported migration path. Prompt behavior
  and the shim notice remain P4 follow-ups (TODO-005 and TODO-006).

## Consequences and trade-offs

- The rootful socket path to root is removed. The user API socket still grants access to Podman and the developer's
  resources as that user; do not share it. Rootless operation can affect low ports, bind-mount ownership and
  behavior after reboot. Docker contexts, Swarm, CLI plugins and short-name resolution are not assumed compatible.
- Container data follows the home on reinstallation. Under [ADR 0003], Snapper's `@` snapshots exclude `@home`;
  images can be rebuilt, but volume backups are the user's responsibility. Container data can fill the shared ext4
  filesystem or Btrfs pool. Use `podman system df` to inspect usage and `podman system prune` for deliberate cleanup;
  `--volumes` can delete unused volumes containing data.
- Pasta uses host routing without installing host firewall rules. VPN egress and private DNS through the
  [ADR 0024] resolver still need target validation. The [Podman network defaults] for bridge subnets and the
  automatically allocated subnet pools can overlap VPN destinations inside the rootless namespace, making those
  destinations unreachable from containers despite working host routes. No product subnet pool is selected here.

## Replacement or reversal boundary

A failure of the daily uses or socket postconditions keeps this ADR Proposed and reopens the interview; rootless
Docker is the first candidate to evaluate, not an automatic fallback. A build failure or resource block instead
informs P8. After adoption, a change of engine or privilege model requires a successor decision; a measured network
collision is addressed by P4 without recording private ranges.

## Required validation

- **Track 7 on a clean configured reference VM (DEC-015):** record Arch package versions and inspect the packaged
  profile. Confirm the enabled/listening user socket with no running API service after install and verify on-demand
  activation and idle exit. Check subordinate IDs, and record `DOCKER_HOST` in `zsh -lc`, the uwsm user-manager
  environment and an available graphical terminal. Verify `docker run`, `docker compose up` with a named volume and
  a bind mount, and `docker buildx build` through the shim. Record effective storage driver and graphroot and
  exercise `credHelpers` with a test helper and no real credentials. Verify prototype cleanup.
- **P8 evidence (DEC-016):** run unmodified `operations/build` through the shim; record stage outcomes and durations
  against configured timeouts, or record `blocked by resources`. If an ISO is produced, record size and SHA256 and
  delete it and the build work directories. Raw results belong only under ignored
  `evidence/prototypes/container-engine/`.
- **Acceptance (DEC-008):** the maintainer must approve the three daily uses and socket postconditions and review
  package-provided `DOCKER_HOST` or a validated fallback. The build result does not gate acceptance. Only then
  revise the container scope in the same commit as acceptance, leaving the historical deferral notes unchanged.
- **P4 target validation (DEC-011):** on the T14s, verify outbound VPN traffic, private DNS and absence of subnet
  overlap from containers on both the default network and a Compose network. Resolve a measured collision in P4;
  this is not part of the Track 7 gate.

## References

- [Interview log] and [consolidated interview design]; P2 local host inventory §1 (2026-11-23).
- Community practice: [ArchWiki Podman rootless] and [ArchWiki Docker rootless], checked 2026-11-26.
- Upstream behavior, checked 2026-11-26: [Podman network defaults], [Podman API service], [Podman buildx alias],
  [Podman Docker compatibility] and [containers-auth.json(5)]. Arch's shim packaging is documented in the
  [podman-docker file list].
- [ADR 0003], [ADR 0024], [ADR 0033](0033-session-bound-keyboard-remapping-with-kanata.md) (privilege and gate
  precedent), and [prototype rules](../../prototypes/README.md).

## Superseded by

`None`

[Track 7 results]: ../../prototypes/container-engine/README.md#results
[interview log]: ../technical-interviews/story-4-6-container-engine_log.md
[consolidated interview design]: ../technical-interviews/story-4-6-container-engine_plan.md
[ADR 0003]: 0003-storage-and-recovery-baseline.md
[ADR 0024]: 0024-networkmanager-resolved-dns-integration.md
[podman]: https://archlinux.org/packages/extra/x86_64/podman/
[podman-docker]: https://archlinux.org/packages/extra/x86_64/podman-docker/
[podman-docker file list]: https://archlinux.org/packages/extra/x86_64/podman-docker/files/
[docker-compose]: https://archlinux.org/packages/extra/x86_64/docker-compose/
[containers-common]: https://archlinux.org/packages/extra/any/containers-common/
[base packages]: https://github.com/omacom/omarchy/blob/e33c5a8fe2b91a92857d960ee7295e92e25d8d32/install/omarchy-base.packages
[service setup]: https://github.com/omacom/omarchy/blob/e33c5a8fe2b91a92857d960ee7295e92e25d8d32/install/config/enable-services.sh
[Docker setup]: https://github.com/omacom/omarchy/blob/e33c5a8fe2b91a92857d960ee7295e92e25d8d32/install/config/docker.sh
[opt-in group command]: https://github.com/omacom/omarchy/blob/e33c5a8fe2b91a92857d960ee7295e92e25d8d32/bin/omarchy-setup-security-sudoless-docker
[v89 release notes]: https://github.com/archlinux/archiso/blob/v89/CHANGELOG.rst#89---2026-07-25
[v92 releng profile]: ../../image/archiso/UPSTREAM.md#import-identity
[ArchWiki Podman rootless]: https://wiki.archlinux.org/title/Podman#Rootless_Podman
[ArchWiki Docker rootless]: https://wiki.archlinux.org/title/Docker#Rootless_Docker_daemon
[Podman network defaults]: https://docs.podman.io/en/latest/markdown/podman-network.1.html
[Podman API service]: https://docs.podman.io/en/latest/markdown/podman-system-service.1.html
[Podman buildx alias]: https://docs.podman.io/en/latest/markdown/podman-buildx-build.1.html
[Podman Docker compatibility]: https://docs.podman.io/en/latest/Introduction.html#switching-from-docker-to-podman
[containers-auth.json(5)]: https://man.archlinux.org/man/extra/containers-common/containers-auth.json.5.en
