# Container workflow sources

[ADR 0035](../../../docs/adr/0035-rootless-podman-container-engine.md) governs this capability.

| Arch `extra` package | Observed version | Role |
|---|---|---|
| [podman](https://archlinux.org/packages/extra/x86_64/podman/) | `6.2.1-1` | Rootless engine and packaged systemd user units |
| [podman-docker](https://archlinux.org/packages/extra/x86_64/podman-docker/) | `6.2.1-1` | Docker CLI shim and login profile |
| [docker-compose](https://archlinux.org/packages/extra/x86_64/docker-compose/) | `5.8.0-1` | Compose client |
| [containers-common](https://archlinux.org/packages/extra/any/containers-common/) | `1:0.70.0-2` | Transitive dependency; not a configure declaration |

These versions were observed with `pacman -Si` in the reference VM; they are not pins. The matching Arch package
archives were inspected from the VM without installation, using the [Arch package mirror](https://geo.mirror.pkgbuild.com/extra/os/x86_64/).

- `/usr/lib/systemd/user/podman.socket` listens on `%t/podman/podman.sock` and is wanted by `sockets.target`.
  `/usr/lib/systemd/user/podman.service` runs `podman system service` without overriding its idle timeout.
  Configure enables only the user socket; it modifies neither vendor unit.
- The packaged `/usr/bin/docker` checks for the existence of `/etc/containers/nodocker` or the user marker,
  prints an emulation notice to stderr only when both are absent, then executes `/usr/bin/podman` with the
  original arguments. The MirrorOS-owned `nodocker` is only an existence marker, not an output filter.
- Arch's `/etc/profile.d/podman-docker.sh` supplies `DOCKER_HOST` if unset or empty. For a non-root user it uses
  the user socket when `XDG_RUNTIME_DIR` is available. MirrorOS does not duplicate that export. Session delivery
  is verified separately from package inspection.
