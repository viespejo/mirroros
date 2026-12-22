# Prototypes

Prototypes are disposable, evidence-producing experiments. They answer bounded questions that
[`docs/architecture.md`](../docs/architecture.md) gates behind an ADR. They are not product code.

## Rules

- Prototypes are non-production. Production paths (`operations/`, `image/`, `vm/`, `tests/`,
  and future `install/`, `configure/`, `contracts/`) never import or source anything under
  `prototypes/`.
- Raw results, logs, and run artifacts live only under ignored `evidence/prototypes/`. They are
  never committed.
- Stable conclusions are recorded in the READMEs under `prototypes/` and in accepted ADRs.
- A winning approach is implemented through the stable production boundary. It is not promoted
  by renaming a prototype directory.
- Prototype code may use conveniences that production forbids (for example an unattended mode).
  Such conveniences set no precedent for production.
- Prototypes do not define production installation policy.

## Track register

| Track | Status | Question | Stop condition | Exclusions |
| --- | --- | --- | --- | --- |
| 1. Installation engine (`installation/`) | Executed by plan 02-01 | Which installation engine, Archinstall JSON/CLI or native Arch commands, best fits the fixed reference-VM scenario, judged by plan visibility, editability, confirmation, cancellation, credentials, diagnostics, exits, recovery evidence, dependencies, and maintenance cost? | Archinstall would need its Python API, a plugin, or project-owned Python (the item is marked unsupported). The qualified bundle fails to boot or official mirrors fail persistently (`blocked_external`). Any need to modify `vm/reference/`, `reference-vm.conf`, or production code. | Storage/recovery and frontend work; `install/engine/apply`; target discovery; plan schema; digest-bound confirmation; desktop, Niri, NVIDIA, and real hibernation; physical disks and Wi-Fi. |
| 2. Storage/recovery (`storage/`) | Executed by plan 02-02; outcome in [ADR 0003](../docs/adr/0003-storage-and-recovery-baseline.md) | Does the ext4/systemd-boot control with independent rescue media, Btrfs/Snapper with rescue-based rollback (`btrfs-rescue`), or Btrfs/Snapper with Limine snapshot boot entries (`btrfs-limine`) best recover reproducible userspace (D1) and boot-path (D2) damage, including hibernation, on one shared scenario? | The Limine snapshot tools need the CachyOS repository or Chaotic-AUR, or cannot be pinned (`btrfs-limine` is marked unsupported, no workaround). The VM cannot hibernate reliably even with the control (`blocked_external`). Any need to modify `vm/reference/`, `reference-vm.conf`, `native-arch/guest/install`, or production code. | Adopting Btrfs, Snapper, or Limine requires an ADR; no `install/`; no target laptop or physical disks. |
| 3. Frontend | Executed by plan 02-03 as a single-candidate contract check; outcome in [ADR 0004](../docs/adr/0004-interactive-presentation-with-gum.md) | Can existing widgets such as Gum present the installation flow with mock data only? | Not started. It is optional and follows the engine ADR in a later plan. | The architecture currently excludes a custom TUI. The frontend never determines the engine. Mock data only. Not prototyped by plan 02-01. |
| 4. Installer coexistence (`coexistence/`) | In progress; [ADR 0022](../docs/adr/0022-installer-coexistence-and-uefi-boot-entry.md) Proposed | Can replacement preserve other partitions and safely manage UEFI entries for all supported storage options? | Stop for plan revision if prototype findings invalidate an interview decision. | No product changes before the decision checkpoint; no physical disk in the prototype. |
| 5. OpenConnect VPN helper (`vpn-openconnect-helper/`) | Executed during plan 02-25 Task 7; superseded by the owned [`capabilities/system/vpn`](../capabilities/system/vpn/sources.md) commands (plan 02-30) | Can a local terminal helper authenticate a corporate OpenConnect VPN and activate it through NetworkManager without persisting credentials, optionally remembering gateway and username? | Any need to persist a password, OTP, cookie or certificate, change profile DNS/routes, or run over SSH or as root. | Not delivered by configure; no profile provisioning, graphical access or bar panel; no corporate values. |
| 6. Kanata session-bound privilege (`kanata-session/`) | Executed by plan 02-44 Phase A and removed from the T14s; outcome in [ADR 0033](../docs/adr/0033-session-bound-keyboard-remapping-with-kanata.md) | On the T14s, does a dedicated-user `mirroros-kanata@<session>.service` stop on logout and compositor crash, does polkit attribute SUPER+I and `lock-screen` callers to the local, active graphical session, do the udev grants apply to existing device nodes without a trigger, and what lock delay does stopping it add? | Any failed gate check, a polkit attribution other than the graphical session, a needed `udevadm trigger`, or any need for a `uaccess` or group grant (stop and return to the interview). | No capability, Hyprland, shell or lock change; no configure; no reference VM; no key-event content in evidence. |
| 7. Rootless container engine (`container-engine/`) | Executed; [ADR 0035](../docs/adr/0035-rootless-podman-container-engine.md) Accepted | On the reference VM, do the daily `docker` commands and socket activation work with rootless Podman, and what does the unmodified build show for P8? | A failed daily use or socket postcondition reopens the interview; the build does not gate acceptance. | No engine delivery, builder migration, private registry authentication or T14s VPN validation. |
| 8. Runtime and tool manager (`runtime-manager/`) | Executed; [ADR 0036](../docs/adr/0036-runtime-and-tool-provisioning.md) Accepted | Can mise replace NVM and manage selected runtimes and CLIs, and should heavy editor/Pi preparation remain eager? | Evaluate convergence, provenance, activation and Node.js consumers per DEC-005. Adapt and rerun, accept partially, or retain the baseline for a miss; reopen the interview if DEC-001–DEC-004 would change. | No product changes, tailscale, P10 CLIs or VPN. |
| 9. Reel input telemetry (`reel-input/`) | Executed; [ADR 0050](../docs/adr/0050-compositor-sourced-input-telemetry-for-reel.md) Accepted | Can Hyprland supply Reel's clicks and modifier shortcuts without reading `/dev/input` or changing how input reaches applications? | Typed text is recorded, input stops reaching applications, or the controller cannot be removed cleanly. | No privilege, installation or configuration change; no product code; no typed text in evidence. |

## Layout

- `installation/`: Track 1 comparison, shared harness (`lib/`), and one directory per engine.
- Raw results: `evidence/prototypes/installation/<engine>/<run-id>/` (ignored, allowlisted, secret-scanned).
- `vpn-openconnect-helper/`: Track 5 OpenConnect helper and synthetic tests.
- `kanata-session/`: Track 6 Kanata privilege model (files under `/etc` and `/usr/local` only); raw results under `evidence/prototypes/kanata-session/<run>/` (ignored).
- `container-engine/`: Track 7 rootless Podman checks; raw results under `evidence/prototypes/container-engine/<run>/` (ignored).
- `runtime-manager/`: Track 8 mise comparison; allowlisted results under `evidence/prototypes/runtime-manager/<run>/` (ignored).
- `reel-input/`: Track 9 Hyprland input trial; raw results under `evidence/prototypes/reel-input/<run>/` (ignored).
- `frontend/`: Track 3 Gum contract check (`run`, `lib/`); raw results under `evidence/prototypes/frontend/` (ignored, allowlisted, secret-scanned).
