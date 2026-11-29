# Story 4.6 P6 — Runtimes and CLIs: decision log

Append-only. Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-002, D-004, D-008, D-009, D-012, D-014,
D-016, D-031. Questions in scope: Q23/Q37, Q25, Q36. Host facts: `.agents/story-4-6-host-inventory.md` §5–§6
(local, never committed).

## DEC-001
- **Question**: Is P6 delivered as one plan or split into several plans?
- **Context/Nuances**: The P6 candidate set spans three risk profiles: (1) repository development prerequisites
  and system utilities, all available in Arch `extra` (Cosign, Gitleaks, ShellCheck, Bats with assert/support,
  QEMU/OVMF/xorriso for `operations/test`, `nc` from D-031); (2) user-level runtimes and toolchains with heavier
  provenance work (Python/uv, Go tools through `go install`, Kubernetes CLIs, possible binaries or AUR-derived
  packages under D-014 and the Story 4.7 AUR review contract); (3) agent/npm CLIs plus the private npm registry
  check behind the VPN on the T14s (Q36). A single plan would mix these risks and delay D-031, which unblocks
  `operations/build` without manual installs. Alternative rejected: one P6 plan with a reduced tool set.
- **User Response**: Yes.
- **Decision**: Split P6 into three sequential plans. This interview resolves the complete selection (Q23/Q37, Q25,
  Q36), but this `/plan:save` run materializes only the first plan: (1) P6 (02-52) — repository development
  prerequisites and system utilities from Arch repositories in a new configure step, closing D-031; (2) runtimes
  and user-level toolchains; (3) agent/npm CLIs and the Q36 registry check on the T14s.
- **Status**: Accepted

## TODO-001
- **Question**: Register the P6 split in the hub plan board (identifiers for the two follow-up plans, dependencies,
  and the D-034 ordering so P7 runs after all three close).
- **Status**: Resolved by DEC-006

## DEC-002
- **Question**: Which packages does the first plan (02-52) deliver?
- **Context/Nuances**: All candidates are in Arch `extra` (checked against the Arch package search, not the host).
  The build already has Git, Node.js, `flock` and `timeout`. `operations/test` and `vm/reference` launch QEMU with
  `-display none` and use `/usr/share/edk2/x64/OVMF_CODE.4m.fd` (`edk2-ovmf`) and `xorriso` (`libisoburn`), but the
  maintainer also runs QEMU graphically, so MirrorOS must not be limited to headless use. `qemu-desktop` adds the
  GTK/SDL/SPICE UIs, virtio-gpu/GL and audio on top of `qemu-base` for x86_64 only; `qemu-full` adds every emulated
  architecture, which MirrorOS does not need. Repository Bats tests do not load `bats-assert` or `bats-support`.
  Tests replace `gum` with doubles and the live ISO already ships it. `yq` is not used by the repository; the host
  daily use is the Go implementation (`go-yq`), not the Python `yq`.
- **User Response**: Graphical QEMU use too; the rest is correct.
- **Decision**: Plan 02-52 delivers from Arch `extra`: build `cosign`, `gitleaks`; test and VM `qemu-desktop`,
  `edk2-ovmf`, `libisoburn`; validation `shellcheck`, `bats`; utilities `openbsd-netcat` (`nc`, D-031), `bind`
  (`dig`), `lsof`, `strace`, `wget`, `rsync`, `pv`, `go-yq`. `bats-assert` and `bats-support` are out (unused).
  `gum` is reclassified from product to out. `libvirt` and `virt-manager` stay unconfirmed and are decided with the
  other unconfirmed tools.
- **Status**: Accepted

## DEC-003
- **Question**: How are the plan 02-52 packages grouped into configure steps, and where do the steps go?
- **Context/Nuances**: A first proposal grouped packages by consumer (`workflow/repository-tools` for the MirrorOS
  build, test and validation prerequisites, plus `workflow/utilities`). The maintainer objected that
  `qemu-desktop` is used beyond MirrorOS development and would be wrongly bound to the repository; the same holds,
  to a lesser degree, for ShellCheck, Bats and Gitleaks. Grouping by capability keeps each step meaningful for any
  use, while the repository procedures (`build.md`, `test.md`, `repository-validation.md`) link to the steps as the
  source of their prerequisites. `xorriso` is a general ISO utility, so `libisoburn` goes with the utilities, not
  with virtualization. Rejected: one combined step (mixes purposes) and distributing packages into existing steps
  (mixes responsibilities). Position-dependent tests (`target.contract.bats` step counters), `capabilities/README.md`
  and the `docs/procedures/configure.md` step table must follow the new order.
- **User Response**: Yes.
- **Decision**: Three package-only steps named by capability, inserted right after `workflow/containers`
  (positions 16–18 of 34): `workflow/virtualization` (`qemu-desktop`, `edk2-ovmf`; natural home for `libvirt` and
  `virt-manager` if later confirmed), `workflow/dev-tools` (`cosign`, `gitleaks`, `shellcheck`, `bats`) and
  `workflow/utilities` (`openbsd-netcat`, `bind`, `lsof`, `strace`, `wget`, `rsync`, `pv`, `go-yq`, `libisoburn`).
  No services, groups or user configuration. Repository procedures link to these steps for their prerequisites.
- **Status**: Accepted; partially superseded by DEC-010

## DEC-004
- **Question**: What verification does plan 02-52 require?
- **Context/Nuances**: `cfg_packages_ensure` already records each installed package version and repository in the
  run evidence, so runtime provenance is automatic; each `sources.md` records the versions observed on the
  reference VM (`pacman -Si`) and each package's role. Cosign and Gitleaks were installed on the reference VM during
  P8, so configure sees them as present; the changed run comes from the other packages. D-034 assigns the clean
  build, installation and configure qualification, including the mounted installer-target check, to P7. The
  reference VM is itself a QEMU guest and probably lacks nested KVM, so graphical QEMU with KVM can only be
  exercised on the T14s.
- **User Response**: Yes.
- **Decision**: Automated: Bats contracts for the three steps (changed, then unchanged on rerun, in running and
  target contexts), updated position counters, `bash -n`, ShellCheck, document tests and `git diff --check`.
  Reference VM (running context): configure converges with the three steps changed and reruns unchanged; the
  commands answer (`cosign version`, `gitleaks version`, `shellcheck --version`, `bats --version`,
  `qemu-system-x86_64 --version`, `nc -h`, `dig -v`, `yq --version`, `xorriso -version`, plus `lsof`, `strace`,
  `wget`, `rsync`, `pv`); `/usr/share/edk2/x64/OVMF_CODE.4m.fd` exists; the `repository-validation.md` prerequisite
  commands pass. No full build or VM test in 02-52 and no mounted installer-target check (both P7, D-034).
  Attended T14s check: start a VM with the GTK UI and KVM as a normal user (for example the live ISO); on the
  reference VM only binary presence is checked.
- **Status**: Accepted

## DEC-005
- **Question**: Which documentation does plan 02-52 update?
- **Context/Nuances**: `build.md`, `test.md` and `repository-validation.md` list their prerequisites and state that
  the commands never install tools; `test.md` leaves `/dev/kvm` access to the user. KVM working on MirrorOS without
  group or permission changes is a fact to verify on the T14s, not to assert in documentation. Story 4.6 in
  `docs/epics.md` already speaks of "declared development tools". The P2 host inventory is local and owned by P2.
- **User Response**: Yes.
- **Decision**: `docs/mvp-scope.md` Development gains three rows (origin `configure`, Story 4.6): Virtualization
  (QEMU desktop and OVMF, graphical and headless; KVM access per Arch defaults, no group changes), Development tools
  (Cosign, Gitleaks, ShellCheck, Bats) and Command-line utilities (netcat, dig, lsof, strace, wget, rsync, pv, yq,
  xorriso). `build.md`, `test.md` and `repository-validation.md` each gain one sentence in their prerequisites
  stating that on MirrorOS configure delivers these tools through the matching steps (linking their `sources.md`),
  without changing the no-install boundary or the `test.md` KVM responsibility. `capabilities/README.md` and the
  `docs/procedures/configure.md` step table gain three entries and are renumbered. `docs/epics.md` is unchanged.
  At closure the hub records the P6 split (TODO-001), D-031 resolved, the cross-plan fact (`gum` reclassified to
  out; `bats-assert` and `bats-support` out), Q23/Q25 as partially resolved, the ledger and the changelog. The P2
  inventory is not edited.
- **Status**: Accepted

## DEC-006
- **Question**: Which hub identifiers do the P6 follow-up plans use, and when is the split recorded in the hub?
- **Context/Nuances**: Hub rules require recording a decision that affects other plans when it is taken. The split
  (DEC-001) changes the plan board and the D-034 ordering (P7 runs after P6 closes). Hub plan identifiers continue
  from P8. D-034 belongs to the coordination record and is not rewritten; the ordering is clarified next to it.
- **User Response**: Yes.
- **Decision**: P6 keeps its identifier for plan 02-52, narrowed to "Development tools, virtualization and
  utilities". P9 "Runtimes and user-level toolchains" and P10 "Agent/npm CLIs and private registry check" are added
  (Not started, depend on P2); Q36 moves to P10, Q23/Q37 to P6/P9 and Q25 to P6/P9/P10. P7 runs after P6, P9 and
  P10 close. Hub decision D-035 records the split. The hub is updated now (plan board, D-035, question routing, the
  private registry ledger item, changelog); the remaining DEC-005 hub entries wait for the 02-52 closure.
- **Status**: Accepted

## DEC-007
- **Question**: Does plan 02-52 hand off to the next plan at closure?
- **Context/Nuances**: Maintainer request. The hub §9 kickoff template already defines the prompt shape. The
  prompt must not create versioned artifacts or carry personal or work identifiers. If this interview distributes
  tools between P9 and P10, the P9 prompt lists only the P9 share.
- **User Response**: Yes.
- **Decision**: The final task of plan 02-52 delivers in the chat (and in the SUMMARY) a `/plan:save` kickoff
  prompt for P9 built from the hub §9 template: context (P6 closed; inventory §5–§6), dependencies (02-46 and
  02-52 SUMMARYs), inherited decisions (D-008, D-009, D-014, D-016, D-035 and any other applicable), questions
  (Q23/Q37 and the P9 share of Q25), the candidate and unconfirmed tools routed to P9 by this interview, and out of
  scope items. No new versioned artifact.
- **Status**: Accepted

## DEC-008
- **Question**: How are the remaining P6 candidates routed between P9 and P10?
- **Context/Nuances**: Checked against the repository and the Arch package search (not the host): `base-devel`,
  already declared by `workflow/tmux`, covers the inventory build toolchain except `patchelf`; the Pi extras
  (`pi-listen`, `pi-mermaid`, `pi-extension-manager`, `pi-resource-center`) are already in
  `workflow/pi/npm-packages`; `tree-sitter-cli` is already in `workflow/editor`. `kubectl`, `helm`, `stern`,
  `skaffold`, `tailscale`, `uv`, `python-pipx`, `luarocks`, `stylua` and most unconfirmed tools are in Arch
  `extra`; `grpcurl`, `redis`, `neovim-remote` and `heidisql` are not in the repositories. This decision routes
  tools only; inclusion of unconfirmed tools is decided separately. Rejected for now: a separate plan for tools
  with services or network impact (`tailscale`, `libvirt`); the P9 interview may split again if needed.
- **User Response**: Yes.
- **Decision**: Already delivered, closed without work: the toolchain through `base-devel`, the Pi extras and
  `tree-sitter-cli`. P9: Python (`python`, `python-pip`, `python-pipx`, `uv`); Go `go install` tools and `gopls`; an
  extra Node.js line (v22) on the delivered NVM; Neovim support (`luarocks`, `stylua`, `python-pynvim`, `nvr`, npm
  language servers `neovim`, `vscode-langservers-extracted`, `@typescript/native-preview`); `patchelf`, `clang`;
  Kubernetes CLIs (`kubectl`, `helm`, `stern`, `skaffold`); infrastructure and data CLIs (`terraform`, `ansible`,
  `hyperfine`, `grpcurl`, `mitmproxy`, database clients, `heidisql`); `tailscale` (system service and VPN
  coexistence); `libvirt` and `virt-manager` (into `workflow/virtualization` if included). P10: `claude`, `codex`,
  `ccstatusline`, `mcporter`, `markitdown`, `mcp-atlassian`, `mcp-server-fetch` and the Q36 registry check.
- **Status**: Accepted; partially superseded by DEC-010

## DEC-009
- **Question**: Which unconfirmed tools are included (D-009: included tools are always installed)?
- **Context/Nuances**: Maintainer answers per tool. The repository does not use `hyperfine`. In Arch, `dnsmasq` is
  a `libvirt` optional dependency "required for default NAT/DHCP for guests", so the default system network needs
  it; `libvirt` also raises the firewall backend (`iptables-nft`), VPN coexistence, `qemu:///system` versus
  `qemu:///session` and the root-equivalent `libvirt` group (ADR 0033 and `docker` group precedent). In the AUR,
  `heidisql` is a meta package; the real variant `heidisql-qt6` (or `-gtk2`) depends on `mariadb-clients`,
  `postgresql-libs`, `sqlite` and `freetds`, and its PKGBUILD downloads the upstream binary (makedepends `curl`,
  `unzip`), so D-014 and the Story 4.7 AUR review contract apply. Databases and Redis are normally used in
  containers.
- **User Response**: clang no; terraform yes; ansible no; libvirt/virt-manager yes, dnsmasq unclear; hyperfine out
  if the repository does not use it; grpcurl yes; redis no; database clients unclear (HeidiSQL Linux version will be
  used as a MySQL/MariaDB client and should bring them as dependencies); mcp-* no.
- **Decision**: Included (P9): `terraform`; `grpcurl` (not in the repositories; provenance decided by P9);
  `libvirt` and `virt-manager` in `workflow/virtualization`, with networking (including `dnsmasq`), firewall
  backend, system/session mode and group access decided by the P9 interview; `heidisql` Linux variant, whose
  dependencies bring the database client libraries. Out: `clang`, `ansible`, `hyperfine`, `redis`, `mcp-atlassian`,
  `mcp-server-fetch`. `mariadb-clients` and `postgresql-libs` get no own declaration.
- **Status**: Accepted; partially superseded by DEC-010

## DEC-010
- **Question**: Do `libvirt` and `virt-manager` stay in Story 4.6 (amends DEC-003, DEC-008 and DEC-009)?
- **Context/Nuances**: QEMU runs the VMs; libvirt is a management layer above it (persistent definitions, managed
  NAT network through `dnsmasq` and firewall rules, storage, snapshots, API), and virt-manager is its GUI. The
  `qemu:///system` mode brings a root daemon, the root-equivalent `libvirt` group (ADR 0033 and `docker` group
  precedent) and firewall rules that may interact with the VPN; `qemu:///session` is unprivileged with limited
  networking. The maintainer's uses are MirrorOS (direct QEMU in `vm/reference` and `operations/test`) and
  occasional VMs. Losing the management GUI and persistent VM definitions is accepted.
- **User Response**: Remove it; direct QEMU is enough for MirrorOS and occasional VMs.
- **Decision**: `libvirt`, `virt-manager` and `dnsmasq` are out of Story 4.6. Direct QEMU (`qemu-desktop`,
  `edk2-ovmf`, delivered by plan 02-52) covers virtualization. `workflow/virtualization` is no longer described as
  the home for libvirt, and P9 inherits no libvirt design points.
- **Status**: Accepted
