# Track 7 — Rootless Podman container engine

**Status:** In progress; reference-VM execution and maintainer gate pending. See [ADR 0035].

## Question

Can rootless Podman from the Arch repositories support the daily `docker` commands without a rootful daemon
or privileged group? Separately, where does the unmodified MirrorOS image build succeed or fail through the shim?

## Scenario

Use a disposable, clean MirrorOS reference VM after installation and configure. Run as the intended non-root
user on a committed checkout with current Arch package databases consistent with the installed system. Start with
no engine, container state, registry credentials or registry configuration. Do not run another package transaction
or run other containers during the trial. For the build, put `cosign`, `gitleaks` and Node.js on `PATH` as required
by [the build procedure]; if the VM lacks resources, document the reason and use `--blocked-by-resources`.

From the repository root, run `prototypes/container-engine/install --expect-host "$VM_HOST"`. Then start a fresh
uwsm session; run `prototypes/container-engine/probe --expect-host "$VM_HOST" "$PUBLIC_IMAGE"` from its graphical
terminal, without manually setting `DOCKER_HOST`. Set `VM_HOST` to the disposable guest hostname and
`PUBLIC_IMAGE` to a fully qualified public BusyBox image (prefer a pinned digest). Collect the evidence even if
`probe` returns nonzero. After the probe, review the cleanup scope and run
`prototypes/container-engine/uninstall --expect-host "$VM_HOST" --confirm-reset` on the same guest as the same
user. **This resets all of that user's Podman storage**, including images, containers and volumes.

## Design

- `install` uses `sudo` only for the Arch package transaction, records the packages newly installed, and enables
  and starts just the user `podman.socket`. Nothing manages `/etc` beyond the packages.
- `probe` checks the pre-use systemd state, the package profile, the login shell, the user manager and the inherited
  graphical terminal environment. An explicit per-command socket URL keeps the Compose capability check separate
  if the terminal did not inherit it; that does not validate the DEC-004 shell fallback. The Compose service reads
  a bind mount and writes a named volume. A separate API request checks service activation and idle exit.
- The credential helper fixture uses a temporary `DOCKER_CONFIG` and a reserved test name. It verifies a local
  `--get-login` lookup without network authentication or real credentials.
- The probe runs the committed `operations/build` from a scratch checkout under ignored `build/`. Per-stage
  timings observe the builder's `timeout` invocations at whole-second resolution and record the original limits
  and exit codes. The `pre-stage` row aggregates preconditions and setup before the first timed command. Use
  the builder result and log to distinguish failure there from stages that were not reached. Record ISO byte size
  and SHA256 before deletion; a workspace still referenced by a container is left for cleanup after reset.
- Raw evidence is retained only under ignored `evidence/prototypes/container-engine/<UTC-run>/` after the run.
  The builder's native evidence is collected there from the scratch checkout; the ISO never goes into evidence.
  Publish only sanitized conclusions, not raw paths, socket URLs, registry names, network ranges or identifiers.

## Stop condition and exclusions

A failed daily use or socket postcondition keeps ADR 0035 Proposed and reopens the interview (DEC-008). Resolve
and validate the DEC-004 fallback before acceptance if the package does not supply `DOCKER_HOST` in the session.
Build failure or resource blocking is evidence for P8, not a reason to reject a passing daily-use gate.

No engine delivery, builder migration, private registry authentication, T14s VPN validation or production path
changes belong to this prototype.

## Results

| Check | Outcome |
| --- | --- |
| Arch package versions | |
| User socket enabled and listening; service initially inactive | |
| Subordinate UID and GID entries | |
| Packaged profile and `DOCKER_HOST` in `zsh -lc` | |
| `DOCKER_HOST` in the uwsm user manager and graphical terminal | |
| `docker run` | |
| `docker compose up`, bind mount and named volume | |
| API service activates on demand and exits when idle | |
| `docker buildx build` through the shim | |
| Storage driver and graphroot | |
| `credHelpers` lookup | |
| Unmodified `operations/build`; stage outcomes and durations | |
| ISO metadata and build workspace cleanup | |
| Uninstall and post-cleanup checks | |

[ADR 0035]: ../../docs/adr/0035-rootless-podman-container-engine.md
[the build procedure]: ../../docs/procedures/build.md
