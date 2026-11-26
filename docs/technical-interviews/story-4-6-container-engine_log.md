# Story 4.6 P3 — Container engine research + ADR — Decision Log

Append-only. Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-004, D-005, D-006, D-008, D-009, D-010,
D-014, D-016.

## DEC-001
- **Question**: Which container engine and privilege model does MirrorOS adopt (Q2, Q10)?
- **Context/Nuances**: On a development workstation the relevant threat is any process of the user (npm, Go, pip,
  editor extensions, coding agents) reaching root through a rootful daemon socket; image-hardening practices only
  cover container-to-host escapes. Rootful Docker with the `docker` group, or a temporary socket grant, gives
  root-equivalent access while active. Docker rootless needs AUR `docker-rootless-extras`, pulls through user-mode
  networking and treats pasta as experimental. Podman is rootless and daemonless, fully in the Arch repositories,
  pulls directly and uses pasta by default. archiso >= v89 supports unprivileged `mkarchiso` through `unshare`;
  MirrorOS vendors v92. `docs/mvp-scope.md`, Story 4.6 and D-005/D-006 name Docker, so a scope revision follows.
- **User Response**: Podman for everything, with `docker-compose` against `podman.socket`; change the test doubles.
- **Decision**: Rootless Podman from the Arch repositories is the only container engine. Compose runs through
  `docker-compose` against the user `podman.socket` (D-006 kept). The MirrorOS build migrates to native Podman
  (no `podman-docker` shim) and test doubles switch from `docker` to `podman`. Rootful Docker, rootless Docker and
  a temporary socket grant are rejected alternatives. The ADR stays Proposed until a reference-VM prototype passes
  (a) daily uses and (b) the build under rootless Podman.
- **Status**: Accepted (acceptance condition refined by DEC-008)

## TODO-001
- Which plan delivers the build and test-double migration (P4 or a dedicated plan).

## TODO-002
- Continuity of the `docker` command in the user's history (`podman-docker` shim, alias or none).

## TODO-003
- Which plan applies the scope revision (`docs/mvp-scope.md`, Story 4.6) and what D-005 "installed, not activated"
  means with `podman.socket`.

## TODO-004
- Fallback if the prototype fails (rootless Docker or rootful Docker with a manual activation window).

## DEC-002
- **Question**: Which plan delivers the build and test-double migration to native Podman (TODO-001)?
- **Context/Nuances**: Docker references outside `capabilities/` are confined to the image build: `operations/build`,
  `image/builder/lib/{container,preconditions,publication}.sh`, `image/builder/arch-image-signature.conf`,
  `tests/image/builder/*.bats`, `tests/image/live-splash.contract.bats` and the build-related procedures
  (`build.md`, `update-archiso.md`, `iso-size-and-live-branding.md`, `installation-time-measurements.md`). No ADR
  mentions Docker. The surface, tests, procedure and risk (unprivileged `mkarchiso`, Limine AUR stage, export,
  timeouts) are independent from engine delivery in `capabilities/`. Until the build migrates it still needs rootful
  Docker, which MirrorOS would no longer install.
- **User Response**: Option (b), with the build running only on the current host during the transition.
- **Decision**: A dedicated plan, P8 "Build on rootless Podman", delivers the build and test-double migration. It
  depends on the P3 ADR, whose prototype reduces its risk first. P4 delivers only the engine on the installed system
  (`capabilities/`) and does not wait for P8. MirrorOS never installs Docker; until P8 closes, the build runs only
  on the current host. P8 must close before the "`operations/build` running on MirrorOS" validation (hub ledger §7)
  can pass; that ledger item moves from P4 to P8. Closes TODO-001.
- **Status**: Accepted

## DEC-003
- **Question**: What does D-005 "installed, not activated" mean with rootless Podman (TODO-003 first half; Q3, Q8)?
- **Context/Nuances**: D-005 existed to avoid a listening root daemon. With rootless Podman the `podman` CLI needs no
  service; only `docker-compose` needs the API, through the user `podman.socket`, which starts an unprivileged
  `podman system service` on demand that exits after inactivity (to be verified on the reference VM). Leaving the
  socket disabled makes the first Compose use fail without a useful message. How Compose locates the socket
  (`DOCKER_HOST`) is a separate question.
- **User Response**: Option (a), enable the user socket.
- **Decision**: "Installed, not activated" means: package installed and the user `podman.socket` enabled by configure
  at user level (socket activation), with no `podman` service running after configure. These are the design
  postconditions; the reference-VM prototype verifies them. Resolves Q3 and Q8 in design; closes the activation half
  of TODO-003 (the scope-revision owner stays open).
- **Status**: Accepted

## DEC-004
- **Question**: How do `docker-compose` and other Docker API clients locate the user Podman socket?
- **Context/Nuances**: MirrorOS already declares per-capability shell environment in a configure-managed
  `~/.config/mirroros/<capability>/environment.zsh` sourced by `zshrc` (Node.js pattern). Session-wide environment
  (systemd user `environment.d` or uwsm) would be a new mechanism; a Docker context in `~/.docker/config.json` would
  mix product content with user-owned registry authentication (D-008). `DOCKER_HOST` is also read by other Docker
  API clients (for example container-based test libraries).
- **User Response**: Option (a).
- **Decision**: `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock` is exported from a configure-managed
  `environment.zsh` of the container capability, sourced by `zshrc` following the Node.js pattern. Session-wide
  environment and Docker contexts are rejected; graphical-application needs, if any appear, are handled separately.
- **Status**: Superseded by DEC-006

## DEC-007
- **Question**: Which plan applies the Docker-to-Podman scope revision (TODO-003 second half)?
- **Context/Nuances**: Scope texts naming Docker: `docs/mvp-scope.md` (Container runtime row) and the Story 4.6
  statement in `docs/epics.md`. The `docs/epics.md` notes on what plan 02-17 deferred (Docker among them) are
  historical. Revising normative scope while the ADR is Proposed would resolve a prototype-gated decision early;
  revising it only in P4 would leave an accepted ADR next to a scope that still says Docker.
- **User Response**: Option (a).
- **Decision**: P3 applies the scope revision (`docs/mvp-scope.md` and the Story 4.6 statement in `docs/epics.md`) in
  the same change that moves the ADR to Accepted, after the prototype passes. Historical notes in `docs/epics.md`
  stay untouched. If the prototype fails, the revision reflects the fallback engine. Closes TODO-003.
- **Status**: Accepted

## DEC-009
- **Question**: Where does container data live and what happens to it on reinstallation (Q4/Q29)?
- **Context/Nuances**: The host uses the default rootful `data-root` on ext4 (inventory §1). Rootless Podman stores
  data under `~/.local/share/containers/storage`, inside the user's home. ADR 0003 keeps ext4 as baseline; its Btrfs
  variants use a separate `@home` that is never snapshotted (Snapper covers `@` only), so default rootless storage
  avoids rollback desynchronization and snapshot growth without new mechanism. A dedicated subvolume would change
  the installer layout, amend ADR 0003 and not apply to ext4.
- **User Response**: Option (a).
- **Decision**: Default rootless storage under `~/.local/share/containers` with the storage driver from the Arch
  configuration; no dedicated subvolume, no NOCOW, no ADR 0003 change. On reinstallation container data follows the
  home: images are rebuildable, volumes are the user's responsibility. The prototype records the effective driver and
  location. Resolves Q4/Q29.
- **Status**: Accepted

## DEC-010
- **Question**: Are disk limits and cleanup automated or the user's responsibility (Q9)?
- **Context/Nuances**: Container data lives in the home (DEC-009), which shares the ext4 root partition or the Btrfs
  pool with the system, so a full disk affects the whole system. Podman applies no size limit by default and offers
  `podman system df` and `podman system prune` (`--volumes` also removes unused volumes). A periodic prune would
  remove state the user may want (stopped containers, build cache) and add a mechanism; quotas have no ext4
  equivalent and ADR 0003 excludes Btrfs qgroups.
- **User Response**: Option (a).
- **Decision**: Disk limits and cleanup are the user's responsibility: no prune timer, no quota, no automatic prune.
  The ADR records this as a consequence, names `podman system df` and `podman system prune`, warns that `--volumes`
  deletes data, and lists filling the shared disk as a risk. Prune timers and quotas are rejected. Resolves Q9.
- **Status**: Accepted

## DEC-011
- **Question**: How does container networking coexist with NetworkManager and the corporate VPN (Q6)?
- **Context/Nuances**: MirrorOS manages no firewall. ADR 0024 sets NetworkManager plus systemd-resolved with the local
  stub; the VPN is split-tunnel and pushes DNS and a search domain. Per Podman documentation (not yet verified on the
  VM), rootless networking creates no host interfaces and no host firewall rules; pasta forwards outbound traffic
  through host sockets, so it follows host routing including the tunnel; with a loopback resolver, Podman 5 gives
  containers a pasta DNS forwarder that ends at the host stub. The collision risk moves rather than disappears:
  Compose networks inside the rootless namespace can use the default bridge subnet and automatic pools documented
  in ADR 0035, so overlapping VPN destinations would be unreachable from containers. Choosing a product subnet pool
  now would need corporate ranges
  as evidence, which are identifiers barred from the repository (D-016).
- **User Response**: Option (a).
- **Decision**: Default rootless networking (pasta) with no NetworkManager, firewall or `containers.conf` changes. The
  T14s validation in P4 checks, from a container on the default network and on a Compose network, outbound traffic
  through the VPN, private DNS resolution and the absence of subnet overlap. A collision is corrected in P4 (for
  example a `default_subnet_pools` drop-in) without recording corporate ranges. Fixing a pool now is rejected.
  Resolves Q6 in design.
- **Status**: Accepted

## DEC-012
- **Question**: Is `docker-buildx` included (buildx left open by D-006)?
- **Context/Nuances**: The host has `docker-buildx` installed (inventory §1) with no recorded use. The plugin needs
  BuildKit through the Docker daemon or a BuildKit container it manages; with `podman-docker`, `docker` is `podman`,
  which loads no Docker CLI plugins. `podman build` (Buildah) handles the same Dockerfiles/Containerfiles,
  `docker buildx build` works through the shim as a `podman build` synonym, and multi-platform builds use
  `--platform` with `podman manifest` (foreign architectures need `qemu-user-static`/binfmt). BuildKit-only features
  (registry cache export/import, `buildx bake`, remote builders) may be missing. The maintainer reports no use of
  `bake`, multi-platform builds or registry cache.
- **User Response**: Option (a) as is.
- **Decision**: `docker-buildx` is excluded. Image builds use `podman build`; `docker buildx build` works through the
  shim. Multi-platform builds, `bake` and registry cache stay out until a real use appears. The prototype checks a
  build through the shim. D-009 is met by the build capability, not by the package. Closes the open part of D-006.
- **Status**: Accepted

## DEC-013
- **Question**: Who guarantees the subordinate UID/GID ranges rootless Podman needs?
- **Context/Nuances**: Rootless Podman needs user entries in `/etc/subuid` and `/etc/subgid`. The MirrorOS installer
  creates the account with `useradd` inside the chroot (`install/engine/lib/accounts.sh`,
  `contracts/installation-engine.md` `create_user`). The ArchWiki Podman page states that users created with
  `useradd` get these entries by default since shadow 4.11.1-3; the exceptions (older users, systemd-homed) do not
  apply to MirrorOS. configure has postconditions (`cfg_require`) and is fail-fast (D-003).
- **User Response**: Option (a).
- **Decision**: The installer's `useradd` provides the ranges; the installer does not change. The configure container
  step requires entries for the user in `/etc/subuid` and `/etc/subgid` and, if missing, fails with the next step
  (`usermod --add-subuids/--add-subgids`, then `podman system migrate`) without creating them. The prototype verifies
  the entries after a clean installation. Creating ranges in configure and not checking are rejected.
- **Status**: Accepted

## DEC-014
- **Question**: How does Podman find the user's existing registry authentication?
- **Context/Nuances**: On the host, `~/.docker/config.json` holds only `credHelpers` (two `<registry>` entries, helper
  `gcloud`, no `auths`; inventory §1), the shape written by `gcloud auth configure-docker` for Artifact Registry. The
  maintainer recalls they come from a test that did not work reliably, so they are not a daily use. D-008 keeps
  authentication external; only non-secret helper configuration may be product-owned. Per `containers-auth.json(5)`,
  Podman searches `$XDG_RUNTIME_DIR/containers/auth.json`, then `~/.config/containers/auth.json`, then
  `~/.docker/config.json`, honoring `credHelpers` (to be verified). Product-managed helper configuration would need
  registry names, which D-016 bars from the repository.
- **User Response**: Agreed, with the note that the host entries come from an unconfirmed test.
- **Decision**: MirrorOS manages no registry authentication configuration. Podman reads `credHelpers` from the
  user-created `~/.docker/config.json`, and `podman login` uses its own `auth.json`. The prototype verifies the
  `credHelpers` lookup with a test helper and no real credentials. No private-registry pull validation belongs to
  Story 4.6. Product-managed helper configuration is rejected.
- **Status**: Accepted

## DEC-015
- **Question**: What form does the prototype take and where does it live?
- **Context/Nuances**: `prototypes/README.md` defines prototypes as disposable evidence-producing experiments with a
  Track register row (question, stop condition, exclusions), a directory with a README (status, question, scenario,
  design, results) and scripts (for example `kanata-session/` with `install`, `probe`, `uninstall`); raw evidence
  lives only under ignored `evidence/prototypes/<track>/`; production never sources `prototypes/`. A manual run
  documented only in the ADR would be faster but not repeatable, which matters if the interview reopens (DEC-008).
- **User Response**: Option (a).
- **Decision**: The prototype is Track 7, `prototypes/container-engine/`, run on the reference VM over a clean MirrorOS
  installation, with `install` (manual equivalent of P4: `podman`, `podman-docker`, `docker-compose`, user socket),
  `probe`, `uninstall`, a README (question, scenario, stop condition, results) and a Track register row. Raw evidence
  goes only to `evidence/prototypes/container-engine/`. Stop condition: any failed daily use, which reopens the
  interview (DEC-008). The probe covers DEC-003 postconditions, subordinate ID entries (DEC-013), `DOCKER_HOST` in a
  uwsm-session terminal and the Arch `podman-docker.sh` content (DEC-006), `docker run`, `docker compose up` and
  `docker buildx build` through the shim (DEC-005, DEC-012), effective storage driver and location (DEC-009),
  `credHelpers` lookup (DEC-014), and the build as P8 risk evidence (DEC-008; scope decided separately). `install` is
  a reference for P4, never promoted as is. A manual run without scripts is rejected. Internal to P3; no hub entry.
- **Status**: Accepted

## DEC-016
- **Question**: Which part of the build does the prototype run as risk evidence for P8 (DEC-008)?
- **Context/Nuances**: `image/builder/lib/container.sh` creates the build container with `docker create --privileged`,
  runs the stages (Limine AUR stage with a `useradd` build user, preparation, `mkarchiso -v -w /work -o /out
  /live-profile`) through `docker exec` with per-stage timeouts, and exports with `docker cp`; `preconditions.sh`
  requires the `docker` binary and `docker info`; `publication.sh` records `docker --version`. With `podman-docker`
  on the VM (DEC-005), `docker` runs rootless Podman, so the unmodified build becomes the risk probe. The VM needs
  the build tools (cosign, gitleaks, node), a repository copy, and enough disk and memory. The ISO is large and has
  no value once its stage results are recorded.
- **User Response**: Option (a); free the ISO once it has no value.
- **Decision**: The prototype runs unmodified `operations/build` on the reference VM through rootless `podman-docker`
  and records, only under `evidence/`, which stage passes or fails and its duration against the timeouts, plus the
  ISO size and SHA256. The ISO and the build work directories are then deleted from the VM and never kept in
  `evidence/`; `uninstall` also removes build images and containers. If the VM lacks resources, the result is
  "blocked by resources" with no substitute probe. The result goes to P8 and does not gate acceptance (DEC-008).
  The shim serves evidence only; P8 still migrates to native `podman` (DEC-001, D-020). A minimal manual
  `mkarchiso` and no build probe are rejected.
- **Status**: Accepted

## DEC-017
- **Question**: Is P3 one plan or split?
- **Context/Nuances**: P3 covers research (host, Omarchy, community) and ADR 0035 Proposed, the Track 7 prototype,
  its run on the reference VM (including the build through the shim), acceptance with the scope revision in the same
  change (DEC-007) or reopening on failure (DEC-008), and hub closure. A split would leave a second plan that is
  almost empty and fully dependent on the first; plan 02-44 used a single plan with a human gate before its ADR was
  accepted.
- **User Response**: Option (a).
- **Decision**: P3 is a single plan: research and ADR Proposed, prototype, reference-VM run, human gate on the
  evidence, ADR acceptance with the scope revision, hub closure. If the gate fails, the plan stops before acceptance
  and this interview reopens (DEC-008). Splitting into two plans is rejected.
- **Status**: Accepted
