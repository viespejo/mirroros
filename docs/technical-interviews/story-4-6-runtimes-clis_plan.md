# Story 4.6 P6 — Runtimes and CLIs: consolidated plan

Hub: `.agents/story-4-6-hub.md`. Decision log: `story-4-6-runtimes-clis_log.md`.

## Scope and plan split

P6 restores the runtimes and CLIs in daily use on the host that MirrorOS still lacks, the missing build
prerequisites (Cosign, Gitleaks) and netcat (D-031), and checks the private npm registry flow behind the VPN on the
T14s (Q36). Authentication for registries, Pi and gcloud stays attended (D-008); the `verify` runtime belongs to
Story 5.2 (D-002); generic AUR updating belongs to Story 4.7.

Because the candidate set mixes three different risk profiles, P6 is split into three sequential plans. The first,
plan 02-52, delivers the repository development prerequisites and system utilities from Arch repositories through
a new configure step and closes D-031, so `operations/build`, `operations/test` and repository validation need no
manual installs. The second covers runtimes and user-level toolchains, where provenance work is heavier. The third
covers agent/npm CLIs and the Q36 registry check on the T14s. This interview resolves the complete selection, but
only the first plan is materialized in this run [DEC-001]. The hub plan board still has to record the split
[TODO-001].

## Plan 02-52 package set

Plan 02-52 installs only Arch `extra` packages. For the build it adds Cosign and Gitleaks, the prerequisites still
missing on MirrorOS (Git, Node.js, `flock` and `timeout` are already present). For VM testing and qualification it
adds `qemu-desktop`, `edk2-ovmf` (the OVMF path used by `vm/reference`) and `libisoburn` (`xorriso`); QEMU must
serve graphical use as well as the headless launchers, so `qemu-desktop` is chosen over `qemu-base`, and
`qemu-full` is rejected because MirrorOS needs only x86_64 emulation. Repository validation gets `shellcheck` and
`bats`; `bats-assert` and `bats-support` stay out because the repository tests do not use them. The system and
network utilities are `openbsd-netcat` (`nc`, closing D-031), `bind` (`dig`), `lsof`, `strace`, `wget`, `rsync`,
`pv` and `go-yq` [DEC-002].

`gum` is reclassified as out: tests use doubles and the live ISO already ships it. `libvirt` and `virt-manager`
were later decided out [DEC-002, DEC-010].

## Configure steps for plan 02-52

The packages are grouped by capability, not by consumer, because tools such as `qemu-desktop`, ShellCheck, Bats
and Gitleaks serve uses beyond MirrorOS development. Three package-only steps follow `workflow/containers`:
`workflow/virtualization` holds `qemu-desktop` and `edk2-ovmf` for direct QEMU use; `workflow/dev-tools` holds Cosign, Gitleaks, ShellCheck and Bats; and
`workflow/utilities` holds `openbsd-netcat`, `bind`, `lsof`, `strace`, `wget`, `rsync`, `pv`, `go-yq` and
`libisoburn`, since `xorriso` is a general ISO utility. The steps declare no services, groups or user
configuration. The repository procedures (`build.md`, `test.md`, `repository-validation.md`) link to these steps
as the source of their prerequisites, and the position-dependent tests, `capabilities/README.md` and the configure
step table follow the new order (34 steps) [DEC-003, DEC-010].

## Verification for plan 02-52

Runtime provenance needs no new mechanism: `cfg_packages_ensure` records each installed version and repository,
and each step's `sources.md` documents the versions observed on the reference VM and the role of each package.
Automated coverage adds Bats contracts for the three steps in running and target contexts (changed, then
unchanged), updates the position counters, and runs `bash -n`, ShellCheck, the document tests and
`git diff --check` [DEC-003, DEC-004].

On the reference VM, configure must converge with the three steps changed and rerun unchanged; Cosign and
Gitleaks are already present there from P8, so the change comes from the other packages. Each delivered command
must answer, the OVMF firmware must exist at the path `vm/reference` expects, and the prerequisite commands of
`repository-validation.md` must pass. Graphical QEMU with KVM is checked attended on the T14s by starting a VM with
the GTK UI as a normal user, because the reference VM probably lacks nested KVM. A full build, VM test and the
mounted installer-target check stay with the final Story 4.6 qualification in P7 (D-034) [DEC-004].

## Documentation for plan 02-52

The scope document gains three Development rows: Virtualization (QEMU desktop and OVMF for graphical and headless
use, KVM access per Arch defaults without group changes), Development tools (Cosign, Gitleaks, ShellCheck, Bats) and
Command-line utilities (netcat, dig, lsof, strace, wget, rsync, pv, yq, xorriso). The build, test and repository
validation procedures each add one sentence pointing to the configure steps that deliver their prerequisites on
MirrorOS; their no-install boundary and the user's responsibility for `/dev/kvm` stay unchanged, and working KVM is
verified rather than asserted. The capability list and the configure step table gain the three steps and are
renumbered; `docs/epics.md` needs no change [DEC-005].

At closure the hub records the P6 split, marks D-031 resolved, adds the cross-plan fact that `gum` is out and
`bats-assert` and `bats-support` are unused, marks Q23/Q25 as partially resolved, and updates the ledger and
changelog. The local P2 inventory is left untouched [DEC-005, TODO-001].

## Hub registration of the split

The split is registered in the hub when taken. P6 keeps its identifier for plan 02-52 with the narrowed title
"Development tools, virtualization and utilities"; P9 covers runtimes and user-level toolchains and P10 covers
agent/npm CLIs and the private registry check, which takes over Q36. P7 runs after P6, P9 and P10 close, and hub
decision D-035 records the split. Only the board, D-035, question routing, the registry ledger item and the
changelog change now; the other closure entries wait for plan 02-52 [DEC-006, DEC-005].

## Handoff to P9

Plan 02-52 ends by delivering, in the chat and in its SUMMARY, a `/plan:save` kickoff prompt for P9 built from the
hub §9 template. It carries the context, the 02-46 and 02-52 SUMMARY dependencies, the inherited decisions, Q23/Q37
and the P9 share of Q25, and only the tools this interview routes to P9, without creating versioned artifacts or
including personal or work identifiers [DEC-007].

## Routing of the remaining candidates

Several candidates need no further work: `base-devel`, already declared by the tmux step, covers the build
toolchain except `patchelf`, and the Pi extras and `tree-sitter-cli` are already delivered. P9 takes the runtimes
and user-level toolchains: Python with pip, pipx and uv; the Go tools installed through `go install` and `gopls`; an
extra Node.js line on the delivered NVM; Neovim support (luarocks, stylua, pynvim, nvr and the npm language
servers); `patchelf` and `clang`; the Kubernetes CLIs; the infrastructure and data CLIs (terraform, ansible,
hyperfine, grpcurl, mitmproxy, database clients, heidisql); and `tailscale`, which brings a system service and VPN
coexistence. P10 takes the agent and
npm CLIs (claude, codex, ccstatusline, mcporter, markitdown and the two MCP servers) and the Q36 registry check.
Tools with services or network impact stay in P9 for now; its interview may split again [DEC-008, DEC-010].

## Unconfirmed tools

Because included tools are always installed (D-009), only tools in real use enter. P9 adds `terraform`, `grpcurl`
(not in the Arch repositories, so P9 decides its provenance) and the Linux HeidiSQL variant. HeidiSQL's AUR variant already depends on the MariaDB and PostgreSQL client
libraries, so they get no declaration of their own; databases and Redis keep running in containers. HeidiSQL follows D-014 and the
Story 4.7 AUR review contract. `clang`, `ansible`, `hyperfine` (unused by the repository), `redis` and both MCP
servers are out [DEC-009].

## Virtualization without libvirt

Direct QEMU (`qemu-desktop` and `edk2-ovmf` from plan 02-52) covers MirrorOS development and occasional VMs, so
`libvirt`, `virt-manager` and `dnsmasq` are out of Story 4.6. This avoids a root daemon, the root-equivalent
`libvirt` group and firewall rules that could interact with the VPN; losing a management GUI and persistent VM
definitions is accepted, and P9 inherits no libvirt design points [DEC-010].
