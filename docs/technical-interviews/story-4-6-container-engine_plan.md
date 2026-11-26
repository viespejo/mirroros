# Story 4.6 P3 — Container engine research + ADR — Consolidated Plan

Current state of the P3 design. Decisions are traced to `story-4-6-container-engine_log.md`.

## Engine and privilege model

MirrorOS adopts rootless Podman from the Arch repositories as its only container engine. The deciding threat is
the user's own software supply chain reaching root through a rootful daemon socket; rootless Podman removes that
path without a group, `sudo` or a privileged daemon. Compose stays included through `docker-compose` talking to the
user `podman.socket` [DEC-001].

The MirrorOS image build moves to native Podman rather than a `docker` shim, relying on unprivileged `mkarchiso`
(archiso v89 and later), and the builder test doubles switch from `docker` to `podman`. That migration is
delivered by a dedicated plan, P8 "Build on rootless Podman", which depends on this plan's ADR; P4 delivers only
the engine on the installed system and does not wait for P8 [DEC-001, DEC-002].

MirrorOS never installs Docker, not even during the transition: until P8 closes, the image build runs only on the
current host. The "`operations/build` running on MirrorOS" validation therefore belongs to P8 and cannot pass
before P8 closes [DEC-002].

The ADR records rootful Docker, rootless Docker and a temporary socket grant as rejected alternatives, and remains
Proposed until a reference-VM prototype passes daily uses. The prototype also runs the build under rootless
Podman, but that result is risk evidence for P8, which may re-scope on it, and does not gate acceptance. No
fallback engine is fixed in advance: if daily uses fail, the ADR stays Proposed and this interview reopens with
the evidence, with rootless Docker as the first candidate to evaluate [DEC-001, DEC-008].

Because the governing scope documents and D-005/D-006 name Docker, a scope revision follows. P3 applies it to
`docs/mvp-scope.md` and the Story 4.6 statement in `docs/epics.md` in the same change that moves the ADR to
Accepted, once the prototype passes; historical notes in `docs/epics.md` about what plan 02-17 deferred stay
untouched. If the prototype fails, the revision follows the fallback engine instead [DEC-007].

## Activation and postconditions

With rootless Podman, "installed, not activated" no longer guards against a root daemon, because there is none.
The `podman` CLI needs no service; only Compose needs the API. configure therefore enables the user
`podman.socket` at user level, so systemd listens and starts an unprivileged API service on demand that exits
after inactivity. The design postconditions are: package installed, user socket enabled, and no `podman` service
running after configure. The reference-VM prototype verifies them [DEC-003].

Rootless operation also needs subordinate UID/GID ranges. The installer already provides them, since its `useradd`
in the target chroot creates `/etc/subuid` and `/etc/subgid` entries by default on current Arch, so the installer
does not change. The configure container step only requires those entries and, if they are missing, fails with the
next step (`usermod --add-subuids/--add-subgids`, then `podman system migrate`) instead of choosing ranges itself;
the prototype confirms the entries after a clean installation [DEC-013].

Compose and other Docker API clients find the socket through `DOCKER_HOST`, which `podman-docker` exports from
`/etc/profile.d/podman-docker.sh` for non-root users; MirrorOS does not export it again. Because uwsm derives the
session environment from the login profile, the variable is session-wide. The prototype verifies the Arch file
content and that terminals of the uwsm session receive the variable; if not, MirrorOS falls back to a
configure-managed `environment.zsh` of the container capability sourced by `zshrc` (Node.js pattern). A Docker
context stays rejected because it would mix product content into `~/.docker/config.json`, which holds the user's
registry authentication [DEC-004, DEC-006]. Starship's `[docker_context]` module reacts to the session-wide
variable and is reviewed in P4 [TODO-005].

## Docker command compatibility

MirrorOS installs `podman-docker` so scripts, Makefiles, npm scripts and tools that call `docker` as a binary keep
working; an interactive alias would not reach them. The shim passes arguments to `podman` unchanged, so the real
differences from Docker (`buildx` only as a `build` synonym, no `context` or `swarm`, short-name resolution, and
rootless effects on low ports, bind-mount ownership and restarts across reboots) are checked by the prototype in
daily uses. The build keeps calling `podman` natively even though `docker` exists on MirrorOS [DEC-001, DEC-005].
Whether to silence the shim's emulation notice through `/etc/containers/nodocker` is left to P4 [TODO-006].

## Storage and reinstallation

Container data stays in the rootless default location, `~/.local/share/containers`, with the storage driver set by
the Arch configuration. It therefore lives in the user's home on every ADR 0003 storage option: on ext4 like any
home data, and on Btrfs inside `@home`, which Snapper never snapshots, so rollbacks of `@` neither desynchronize nor
grow with container data. No dedicated subvolume, NOCOW attribute or ADR 0003 change is introduced. On
reinstallation container data shares the fate of the home: images can be pulled or rebuilt again, while volumes
holding data are the user's responsibility. The prototype records the effective driver and location [DEC-009].

Disk usage stays with the user. Because the home shares the ext4 root partition or the Btrfs pool with the system,
filling it with images affects the whole system; the ADR lists that risk and points to `podman system df` and
`podman system prune`, warning that `--volumes` deletes data. MirrorOS adds no prune timer, which would remove state
the user may want, and no quota, which ext4 lacks and ADR 0003 excludes for Btrfs [DEC-010].

## Networking

Containers use the default rootless networking through pasta, and MirrorOS changes neither NetworkManager, nor any
firewall, nor `containers.conf`. Rootless Podman creates no host interfaces and no host firewall rules, which removes
the two points where Docker clashed with NetworkManager; outbound traffic follows host routing, VPN tunnel included,
and DNS reaches the systemd-resolved stub of ADR 0024 through pasta's forwarder. What remains is a subnet risk inside
the rootless namespace: Compose networks can use the default bridge subnet and automatic pools documented in ADR
0035, and overlapping VPN destinations would be unreachable from containers. The T14s validation in P4 checks outbound VPN traffic, private DNS
and subnet overlap from both the default network and a Compose network; any collision is corrected there without
recording corporate ranges in the repository [DEC-011].

## Image builds

`docker-buildx` is not installed: with `podman-docker` the `docker` command is `podman`, which loads no Docker CLI
plugins, and the plugin would need a BuildKit daemon. Image builds go through `podman build`, and `docker buildx
build` keeps working through the shim as a synonym. Multi-platform builds, `buildx bake` and registry build cache
are out of scope until a real use appears; the maintainer reports none today. The prototype checks a build through
the shim, and the named-tools rule (D-009) is met by the build capability rather than by the package [DEC-012].

## Registry authentication

MirrorOS writes no registry authentication configuration (D-008). Podman falls back to the user's
`~/.docker/config.json` and honors its `credHelpers`, so the flow `gcloud auth configure-docker` creates keeps
working, while `podman login` stores credentials in Podman's own `auth.json`. The Artifact Registry helper entries on
the host come from a test without a confirmed result rather than daily use, so Story 4.6 adds no private-registry
pull validation; the prototype only verifies the `credHelpers` lookup with a test helper and no real credentials
[DEC-014].

## Prototype

The evidence comes from Track 7, `prototypes/container-engine/`, run on the reference VM over a clean MirrorOS
installation and following the existing prototype rules. `install` applies by hand what P4 will deliver (`podman`,
`podman-docker`, `docker-compose` and the user socket), `probe` runs the checks, and `uninstall` reverts them; the
README records question, scenario, stop condition and results, and a Track register row is added. Raw evidence stays
in ignored `evidence/prototypes/container-engine/`. The probe covers the configure postconditions and subordinate ID
entries, `DOCKER_HOST` in a uwsm-session terminal together with the Arch `podman-docker.sh` content, `docker run`,
`docker compose up` and `docker buildx build` through the shim, the effective storage driver and location, the
`credHelpers` lookup, and the build as risk evidence for P8, whose exact scope is still to be decided. A failed daily
use is the stop condition and reopens this interview. `install` serves P4 as a reference but is never promoted as is
[DEC-003, DEC-005, DEC-006, DEC-008, DEC-009, DEC-012, DEC-013, DEC-014, DEC-015].

For the build, the prototype runs unmodified `operations/build` on the reference VM; with `podman-docker` installed,
its `docker` calls go to rootless Podman, so the current builder becomes the risk probe for P8 without code changes.
The evidence records which stage passes or fails (preconditions, `--privileged` creation, Limine AUR stage,
`mkarchiso`, export) and each duration against its timeout, plus the ISO size and SHA256. The ISO and build work
directories are deleted from the VM once recorded and never stored in `evidence/`, and `uninstall` removes the build
images and containers. A VM without enough resources yields "blocked by resources" rather than a weaker substitute.
The result informs P8 without gating acceptance, and P8 still migrates to native `podman` [DEC-008, DEC-016].

## Plan structure

P3 is delivered as one plan. It researches the host, Omarchy and community practice and drafts ADR 0035 as
Proposed, builds the Track 7 prototype, runs it on the reference VM, and stops at a human gate where the maintainer
reviews the evidence. A passing gate leads to ADR acceptance and the scope revision in the same change, then hub
closure; a failing gate stops the plan before acceptance and reopens this interview. A second plan for acceptance
alone would be nearly empty, and the single-plan gate follows the plan 02-44 precedent [DEC-007, DEC-008, DEC-017].
