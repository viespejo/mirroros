# Story 4.6 P11 — Runtime and tool delivery — Consolidated Plan

## Scope

P11 applies the [ADR 0036](../adr/0036-runtime-and-tool-provisioning.md) classification under D-014 and D-036:
NVM stays the Node.js mechanism, Arch provides Python and Go, and editor/Pi preparation stays eager and unchanged.
Out of scope: managed mise/aqua/`go:` delivery, editor/Pi migration, P10 agent CLIs, P12 Tailscale and P7 final
qualification. Only the relevant hub entries are updated.

## Go tools

MirrorOS delivers no standalone Go tools. The tools the maintainer uses from the shell (`air`, `migrate`,
`protoc`, `protoc-gen-go`, `protoc-gen-go-grpc`) are project-owned because their versions and build tags must
match each project's runtime and pipeline; a global installation reproduces version drift. The remaining
inventoried Go tools are out, and Arch `protobuf` is not declared. The delivered Arch `go` remains the toolchain,
with per-project toolchain selection handled by Go itself. P11 documents the rationale and the project-level
options (the `go.mod` `tool` directive, including a separate `tools/go.mod`, a project-local `GOBIN`, or optional
user mise) without referencing the work project [DEC-001].

## Node.js

MirrorOS keeps a single declared Node.js line (`MIRROROS_NODE_VERSION`, currently v24) on PATH for the editor and
Pi; P11 does not deliver v22 because no consumer is confirmed, and the unapplied ADR 0036 row is recorded in the
hub without rewriting the ADR. Project versions are project-owned through `.nvmrc` and the delivered NVM loaded on
demand (`nvm_load`, `nvm install`, `nvm exec`, or `nvm use` in a dedicated shell); non-interactive callers use
`. ~/.nvm/nvm.sh && nvm exec`. P11 documents this in `workflow/node/sources.md` and the configure procedure,
including that `nvm use` removes v24 and its globals from that shell's PATH and that user mise makes Pi run on
the project's Node.js through its `env node` shebang. Pi extensions and pi-config dependencies already live
outside the NVM prefix; only the Pi CLI and its interpreter depend on it [DEC-002].

## Follow-ups outside P11

Two unowned follow-ups go to the hub: moving the JSON language server to Mason is a proposal for the external
Neovim repository [TODO-001], and pinning Pi's interpreter to the declared Node.js without altering its child
processes' PATH is a candidate for a separate editor/Pi migration plan under ADR 0036 [TODO-002].

## Python

P11 declares Arch `python` and `uv`; `python-pip` and `python-pipx` are not declared because Arch Python is
PEP 668 externally managed, virtual environments bring their own pip, and `uv tool` replaces pipx. The unapplied
ADR 0036 pip and pipx rows are recorded in the hub. Python versions, environments and locks belong to each project
(`requires-python`, `.python-version`, `uv.lock`), with uv downloading verified interpreters when needed; Python
CLI applications are user-owned through `uv tool`. The documentation covers the pip/pipx equivalences, how to
forbid interpreter downloads, and reinstalling or anchoring tools after an Arch Python minor upgrade. Existing
pip/pipx applications are migrated by the user, and P10 decides any Python application it needs on top of
`uv tool` [DEC-003].

## Kubernetes CLIs

The maintainer uses `kubectl` and `helm` against GKE clusters with unpredictable server versions. Following the
host, `kubectl` (Google's kubectl-dispatcher with versioned `kubectl.1.xx` binaries) and `gke-gcloud-auth-plugin`
are installed as components of the delivered Google Cloud SDK, as the target user, with the component snapshot
pinned to the SDK version and checksums verified, and linked into `~/.local/bin` under the `gcloud` link policy.
This widens the `install-gcloud` contract only for these two components; initialization, authentication and SDK
updates stay excluded, and cluster data stays user-owned. Arch `kubectl` and its auth plugin are not declared;
`helm` comes from Arch; `stern` and `skaffold` are out. Arch cannot satisfy the GKE version-skew requirement, so
this applies D-014 within ADR 0036 [DEC-004]. The exact snapshot pinning and checksum verification are established
during execution; if they cannot be established, the decision is reopened with Arch packages as the fallback
[TODO-003].

## Terraform, mitmproxy and patchelf

P11 declares Arch `terraform`, following the host, and Arch `mitmproxy` for occasional request debugging, with no
service, CA or trust configuration (`~/.mitmproxy` stays user-owned). `patchelf` is out because nothing in
MirrorOS uses it, and its unapplied ADR 0036 row is recorded in the hub. The documentation states that Terraform
1.x guarantees upgrades but not downgrades, so a rolling client ahead of the team or CI can leave shared remote
state unreadable for them; teams requiring a strict version pin it in their project [DEC-005].

## grpcurl

`grpcurl` is not delivered: its use is occasional and tied to one project, so it is user- or project-owned through
an ephemeral `go run …/cmd/grpcurl@<version>` with the delivered Go or as a project tool (DEC-001 options). This
supersedes the P6 inclusion without rewriting it; a Sesh-pattern recipe from AUR `grpcurl-bin` with the published
v1.9.4 digest stays the reviewed alternative if daily use arises, and the unapplied ADR 0036 row is recorded in the
hub [DEC-006].

## nvr

`pi-editor` uses `nvr` to open files in the running Neovim of the tmux pane and otherwise falls back to standalone
`nvim`. P11 delivers `neovim-remote` 2.5.1 through a MirrorOS PKGBUILD that repackages the official PyPI wheel with
its published SHA-256, depends on Arch `python-pynvim` and `python-psutil`, and is built and installed with the
Sesh pattern; `python-installer` is a declared build prerequisite. The broken AUR recipe (stale checksum,
deprecated build) and a configure-run `uv tool install` are rejected. Provenance, the AUR comparison and the
spurious setuptools requirement go to `sources.md`. Because a locally built Python package breaks silently on an
Arch Python minor upgrade, the postcondition executes `nvr --version`, and rebuilds are forced through `pkgrel`.
Consumer verification is `pi-editor` in `auto` mode within tmux [DEC-007].

## HeidiSQL

HeidiSQL 12.22 is delivered through a MirrorOS PKGBUILD that repackages the official Qt6 release asset with its
reviewed SHA-256 into `/opt/heidisql`, with a `/usr/bin` link, a MirrorOS desktop entry, the GPL-2.0 license and
the bundled translations, depending on `qt6pas`, `libx11` (a link-time requirement, not an X11 session) and the
database client libraries; it is built and installed with the Sesh pattern. Configure checks the package version
and library resolution without running the GUI. Attended verification on the reference VM records whether it runs
natively on Wayland or through XWayland, checks translations, and connects to a disposable MariaDB in a rootless
container. The MirrorOS icon theme gains an original `heidisql` application icon generated from a new template in
`visual/gtk4`, with its provenance, counts and regeneration test updated. The Story 4.7 review, rejected AUR
recipes and the `qt6pas` ABI check are recorded in `sources.md` [DEC-008].

## Capability layout and order

Three new steps follow `workflow/utilities` at positions 19–21 of 37. `workflow/toolchains` is package-only
(`go` repeated under D-004, `python`, `uv`) and its `sources.md` is the single home for toolchain and project
ownership guidance, linking to the Node.js record. `workflow/cloud-tools` is package-only (`helm`, `terraform`)
and documents the Terraform risk. `workflow/database-client` owns the HeidiSQL local package, desktop entry and
verification. Existing steps take the rest: `workflow/pi` installs the `kubectl` and auth-plugin SDK components
as the single SDK owner and the local `neovim-remote` package for `pi-editor`; `workflow/utilities` adds
`mitmproxy`; `visual/gtk4` gains the `heidisql` icon. Both step listings and the step-count and index contracts
change together, following the P6 precedent [DEC-009].

## Validation

Validation runs entirely on the repository and the fixed reference VM, since nothing in P11 depends on hardware.
Automated checks cover syntax, ShellCheck, Bats contracts for the new steps, the widened `install-gcloud`, both
local recipes and the step listings, the icon regeneration test, the Node validation tests and `git diff --check`.
On the reference VM, fresh and repeat configure must show touched steps `changed` then `unchanged` without
re-downloads or rebuilds, followed by read-only postconditions (executable ownership, `nvr`, HeidiSQL libraries,
`kubectl` client and dispatcher binaries, auth plugin) and recorded provenance. Attended checks on the same VM cover
`pi-editor` with `nvr`, HeidiSQL against a disposable MariaDB container, and `kubectl` against a real GKE cluster
with maintainer-performed authentication, read-only commands, identifier-free pass/fail evidence and verified
credential cleanup; an unreachable cluster is recorded as not performed without blocking. P7 keeps final
qualification [DEC-010].

## Documentation, hub and commit

Execution rewrites the `docs/mvp-scope.md` development row to the delivered set and the project-ownership
principle, adds a "Runtimes and project-owned tools" section to the configure procedure, and updates each step's
`sources.md`, the capability listing and the icon theme record; the architecture and ADR 0036 stay unchanged. The
hub records D-038 and the P11 row during the interview and the question, ledger, risk, follow-up and changelog
entries at closure, with the P10 kickoff in the SUMMARY. One local Conventional Commit containing the
implementation, contracts, recipes, icon, documentation and both interview artifacts is created after automated
checks and before the reference-VM checkpoint; later fixes are follow-up commits or an authorized amend, pushing
needs explicit authorization, and the git-ignored hub, evidence and generated outputs are never committed [DEC-011].
