# Story 4.6 P11 — Runtime and tool delivery — Decision Log

Interview for hub plan P11 (applies [ADR 0036](../adr/0036-runtime-and-tool-provisioning.md) under D-014 and
D-036). Inputs: `.agents/story-4-6-hub.md`, the 02-46, 02-52 and 02-53 summaries, and the ADR 0036 P11
classification table. Precondition checked: the P9 closure is committed (`87af4cd`) and the working tree was clean.

## DEC-001
- **Question**: Which standalone Go tools does P11 deliver (ADR 0036 requires confirmed daily use)?
- **Context/Nuances**: Arch availability checked against the current Arch repositories: `delve`, `dolt`,
  `gofumpt`, `staticcheck` and `protobuf` exist; `air`, `migrate`, `gomodifytags`, `impl`, `protoc-gen-go` and
  `protoc-gen-go-grpc` do not. The maintainer uses `air`, `migrate`, `protoc`, `protoc-gen-go` and
  `protoc-gen-go-grpc` for one maintained Go project. A read-only review of that project showed generated code
  with mixed generator versions and a pinned protobuf/gRPC runtime: generator versions must match the project's
  runtime, `migrate` drivers are selected by build tags chosen by the project, and the project pipeline installs
  its own `migrate`. A global `~/go/bin` with `@latest` reproduces the drift the maintainer experienced. Go
  toolchain selection is already per project through the `go`/`toolchain` lines and `GOTOOLCHAIN=auto` (Arch
  ships the upstream `go.env` unmodified); Mason-built `gopls`/`goimports` live in the editor's own tree.
  Project-level options: the `go.mod` `tool` directive (Go 1.24 or later; a separate `tools/go.mod` with
  `-modfile` avoids raising the module's `go` line and mixing tool dependencies), a Makefile with
  `GOBIN=./bin go install <module>@<version>`, or user-owned project mise.
- **User Response**: Agreed that `air` and `migrate` are project tools as well; record the decision.
- **Decision**: P11 delivers no standalone Go tools. `air`, `migrate`, `protoc`, `protoc-gen-go` and
  `protoc-gen-go-grpc` are project-owned (versions and build tags belong to each project and must match its
  runtime and pipeline). `dlv`, `dolt`, `gofumpt`, `gomodifytags`, `impl` and `staticcheck` are out (no shell
  use). Arch `protobuf` is not declared. P11 documents the rationale and the project-level options (`tool`
  directive including the separate `tools/go.mod` variant, project-local `GOBIN`, optional user mise) in the
  governing `sources.md` and the configure procedure, without any reference to the work project. The delivered
  Arch `go` stays the toolchain; ADR 0036 is applied unchanged.
- **Status**: Accepted

## DEC-002
- **Question**: Does P11 deliver Node.js v22 as a second NVM line (ADR 0036 classification row)?
- **Context/Nuances**: `environment.zsh` declares one line (`MIRROROS_NODE_VERSION=v24.22.0`) parsed by
  `cfg_node_version` and consumed by `workflow/node`, `workflow/editor` and `workflow/pi`; its bin directory is
  on PATH and NVM is loaded only on demand (`nvm_load`), with no automatic version switching. The inventory v22
  line is a host hint with no confirmed consumer. A project needing another version can use `.nvmrc` with
  `nvm_load`, `nvm install` and `nvm exec` (or `nvm use` in a dedicated shell); non-interactive callers use
  `. ~/.nvm/nvm.sh && nvm exec`. `nvm use` strips v24 and its globals (Pi, JSON language server) from that
  shell's PATH. With user-owned mise selecting another Node.js, Pi stays on PATH but its `#!/usr/bin/env node`
  shebang runs it on the project's Node.js. Only the Pi CLI is in the NVM prefix: the Pi npm extensions live in
  `~/.pi/agent/npm` and the pi-config dependencies in `~/code/pi-config/node_modules`, so they do not depend on
  the prefix, but they run on the interpreter that runs Pi. Omarchy context (upstream `basecamp/omarchy`,
  2026-11-30): Pi moved from mise wrappers (first-use install) to mise lazy shims (migration of 2026-10-07) and
  then out of mise to a native `pi-coding-agent` package (migration of 2026-11-22), because mise shims precede
  `/usr/bin` and a stale shim fails instead of falling through.
- **User Response**: Yes; record the decision.
- **Decision**: P11 does not deliver Node.js v22. MirrorOS keeps a single declared Node.js line on PATH for the
  editor and Pi. Project versions are project-owned (`.nvmrc`) and installed by the user with the delivered NVM
  loaded on demand; NVM is not activated in the shell and no automatic switching is added. P11 documents the flow,
  the non-interactive pattern, the PATH effect of `nvm use` and the interpreter effect of user mise on Pi in
  `workflow/node/sources.md` and the configure procedure. The ADR 0036 v22 row stays unapplied for lack of a
  consumer; this is recorded in the hub (Q23/Q37) without rewriting the ADR, whose mechanism still governs any
  later second line.
- **Status**: Accepted

## TODO-001
- **Question**: Should the JSON language server move from npm global to Mason?
- **Context/Nuances**: The external Neovim repository (`lua/config/prepare_tools.lua`) installs
  `vscode-langservers-extracted@4.10.0` as an npm global with `--ignore-scripts` ("Keep JSON LSP in the user's npm
  runtime, not in Mason"), chosen in plan 02-17 for host parity. Mason `json-lsp` would decouple it from the Node.js
  prefix, but runs npm lifecycle scripts, takes its version from the Mason registry and still needs `node` on PATH.
  The external repository owns the tool list, and editor/Pi migration is out of P11.
- **User Response**: Accepted as a follow-up.
- **Decision**: Out of P11. Recorded in the hub as an unowned follow-up proposal for the external Neovim repository.
- **Status**: Pending

## TODO-002
- **Question**: Should Pi run on its own Node.js, independent of the user's selected Node.js?
- **Context/Nuances**: Pinning Pi's interpreter would keep Pi and its extensions on the declared Node.js under
  `nvm use` or user mise and keep `pi` on PATH. Minimal form: a `~/.local/bin/pi` launcher that executes the
  declared `node` with Pi's CLI; fuller forms: a dedicated prefix or package (Omarchy's current model). Child
  processes started by Pi (its shell tool, `pi-editor`, project `npm`) must keep the user's PATH. ADR 0036 requires
  a separate plan for editor/Pi consumer migration, with activation-without-fallback and reinstall-on-version-change
  validation.
- **User Response**: Good idea; outside P11.
- **Decision**: Out of P11. Recorded in the hub as an unowned candidate for a separate editor/Pi migration plan,
  together with TODO-001.
- **Status**: Pending

## DEC-003
- **Question**: Which Python packages does P11 declare (`python`, `python-pip`, `python-pipx`, `uv`)?
- **Context/Nuances**: Current Arch repositories: `python` 3.14 ships the PEP 668 marker
  (`/usr/lib/python3.14/EXTERNALLY-MANAGED`) and `ensurepip`, so system `pip install` fails by design and
  `python -m venv` provides pip without `python-pip`. `uv` is a single binary without Python dependencies; it covers
  project environments and locks (`uv sync`, `uv.lock`), legacy `requirements.txt` through `uv pip`, PEP 723
  scripts, isolated applications (`uv tool install`, `uvx`, the pipx equivalent) and per-project interpreters
  (`requires-python`, `.python-version`), downloading checksum-verified standalone builds into
  `~/.local/share/uv/python` when the system interpreter does not satisfy the request (`UV_PYTHON_DOWNLOADS=never`
  forbids this). Tool environments built on the Arch interpreter break on a Python minor upgrade (as with pipx);
  remedies are `uv tool upgrade --all --reinstall` or anchoring a tool to a uv-managed interpreter. The maintainer
  uses pip and pipx today and accepts migrating to uv.
- **User Response**: Yes; record the decision.
- **Decision**: P11 declares Arch `python` and `uv`. `python-pip` and `python-pipx` are not declared; the ADR 0036
  pip and pipx rows stay unapplied because of the migration to uv, recorded in the hub (Q23/Q37) without rewriting
  the ADR. Python versions, environments and dependencies are project-owned; Python CLI applications are
  user-owned through `uv tool`. P11 documents the pip/pipx to uv equivalences, uv-downloaded interpreters and how
  to forbid them, and the reinstall or anchoring advice after an Arch Python minor upgrade in `sources.md` and the
  configure procedure. Migrating existing pip/pipx applications is a user action, not configure. Any Python
  application requested by P10 (for example `markitdown`) is decided in P10 on top of `uv tool`.
- **Status**: Accepted

## DEC-004
- **Question**: How does P11 deliver the Kubernetes CLIs (`kubectl`, `helm`, `stern`, `skaffold`)?
- **Context/Nuances**: Current Arch repositories: `kubectl` 1.37.2, `helm` 4.3.0, `stern` 1.35.0, `skaffold` 2.25.0
  (depends on `docker`, satisfied by `podman-docker`, and `kompose`) and `gke-gcloud-auth-plugin` 37.2.10. The
  maintainer uses only `kubectl` and `helm`, against GKE clusters whose server versions cannot be guaranteed;
  Kubernetes supports `kubectl` within one minor version of the API server. The host `kubectl` is the Google Cloud
  SDK component: Google's kubectl-dispatcher (`GoogleCloudPlatform/kubectl-dispatcher`) plus versioned
  `kubectl.1.xx` binaries, selecting the binary compatible with the server version; `gke-gcloud-auth-plugin`
  comes from the same SDK. The SDK delivered by plan 02-17 (`workflow/pi`, `install-gcloud`, SDK 589.0.0 under
  `~/.local/opt`) currently forbids component installation. ADR 0036 classifies these CLIs as "Arch first;
  otherwise a verified official release under D-014"; Arch cannot satisfy the GKE version-skew requirement.
- **User Response**: Follow the host; record the decision.
- **Decision**: `kubectl` and `gke-gcloud-auth-plugin` are delivered as components of the delivered Google Cloud
  SDK (dispatcher plus versioned `kubectl.1.xx`). Configure installs them as the target user with the component
  snapshot pinned to the SDK version and published checksums verified, and links both into `~/.local/bin` under
  the `gcloud` link policy (only while the path is absent); an SDK version change reinstalls them in the new SDK
  directory. Arch `kubectl` and Arch `gke-gcloud-auth-plugin` are not declared. `helm` comes from Arch. `stern`
  and `skaffold` are out, with their `docker`/`kompose` dependency. The `install-gcloud` contract is widened only
  for these two components; `gcloud init`, authentication and SDK updates stay excluded. Kubeconfig, credentials
  and cluster data stay user-owned (D-008) and never enter artifacts. This applies D-014 within ADR 0036 and is
  recorded in `sources.md` and the hub without a new ADR.
- **Status**: Accepted

## TODO-003
- **Question**: How are the Google Cloud SDK components pinned and verified?
- **Context/Nuances**: Reproducibility requires the component snapshot of the delivered SDK version, not the latest
  snapshot, and verification of published component checksums without updating the SDK.
- **User Response**: Accepted with DEC-004.
- **Decision**: During P11 execution, establish the exact versioned-snapshot and checksum-verification mechanism
  against official sources and the reference VM. If the components cannot be pinned and verified, stop and return
  to the decision (Arch `kubectl` plus Arch `gke-gcloud-auth-plugin` is the fallback candidate).
- **Status**: Pending

## DEC-005
- **Question**: Does P11 declare `terraform`, `mitmproxy` and `patchelf`?
- **Context/Nuances**: Current Arch repositories: `terraform` 1.15.9, `mitmproxy` 12.3.1, `patchelf` 0.19.3. The host
  uses pacman-owned Arch `terraform` with shared remote state and has had no problems; the maintainer's projects only
  set broad lower bounds in `required_version`. The Terraform v1.x compatibility promises guarantee upgrading to any
  later 1.x but not downgrading: state written by a newer release may be unreadable by older ones (1.6.0 state was
  not readable by 1.5.x, hashicorp/terraform#34014), so a rolling client ahead of the team or CI is the residual
  risk. The maintainer uses `mitmproxy` occasionally to debug HTTP requests (for example a Neovim plugin). No
  MirrorOS recipe or script uses `patchelf`; it came from the host toolchain list and Track 8 used it only as a PATH
  control.
- **User Response**: Yes; record the decision (`patchelf` not needed).
- **Decision**: P11 declares Arch `terraform` (following the host) and Arch `mitmproxy`. `patchelf` is out for
  lack of a consumer; its ADR 0036 row stays unapplied and is recorded in the hub. P11 documents in `sources.md`
  and the configure procedure that Arch is rolling, that Terraform 1.x supports upgrades but not guaranteed
  downgrades, that running ahead of the team or CI on shared remote state can leave it unreadable for them, and
  that a team requiring a strict version pins it in the project (official binary or project mise). `mitmproxy`
  gets no service, CA or trust configuration; `~/.mitmproxy` is user-owned. No project or state data enters any
  artifact.
- **Status**: Accepted

## DEC-006
- **Question**: How does P11 deliver `grpcurl` (not in the Arch repositories)?
- **Context/Nuances**: Upstream `fullstorydev/grpcurl` `v1.9.4` (2026-08-31): `grpcurl_1.9.4_linux_x86_64.tar.gz`
  SHA-256 `97e13d58d2733a0e62cd2571d1d5f0c02823f0d25282f08bddedf1ad9c5d1736` matches the published
  `grpcurl_1.9.4_checksums.txt` and the GitHub asset digest; no signature or attestation is published. AUR
  `grpcurl-bin` 1.9.4-1 repackages that asset with the same digest (also lists aarch64); AUR `grpcurl` 1.9.4-2 builds
  from source with a Go 1.27 test patch, runs `go test` and downloads modules at build time. The maintainer uses
  `grpcurl` only occasionally, to test gRPC services of one project. D-009 installs every included tool; there is no
  optional-capability model.
- **User Response**: Not daily; occasional project use. Record the decision.
- **Decision**: P11 does not deliver `grpcurl`. It is user- or project-owned: an ephemeral
  `go run github.com/fullstorydev/grpcurl/cmd/grpcurl@<version>` with the delivered Go (module checksum database
  verification and build cache), or a project tool through the `tool` directive or a separate `tools/go.mod`
  (DEC-001). This supersedes the inclusion in `story-4-6-runtimes-clis_log.md` DEC-009, which is not rewritten. A
  Sesh-pattern recipe derived from AUR `grpcurl-bin` (v1.9.4, digest matching the published checksums) is recorded
  as the reviewed alternative should daily use arise. P11 documents the ephemeral path next to the DEC-001 options in
  `sources.md` and the configure procedure, without referencing the work project; the ADR 0036 `grpcurl` row stays
  unapplied and is recorded in the hub (Q25).
- **Status**: Accepted

## DEC-007
- **Question**: What provenance does P11 use for `nvr` (`neovim-remote`, not in the Arch repositories)?
- **Context/Nuances**: `pi-editor` (pi-config `5c347fa`, `scripts/pi-editor-lib/editor-open.mjs`) uses
  `nvr --serverlist` in `auto` mode to open files in the running Neovim of the tmux pane and falls back to standalone
  `nvim` (`nvr-unavailable`) without it. Upstream `mhinz/neovim-remote` (MIT): latest `v2.5.1` (tag commit
  `1004d41696a3de12f0911b1949327c3dbe4a62ab`, 2022), last push 2023. AUR `neovim-remote` 2.5.1-1 (2023) is broken:
  its tarball checksum `cff04df8…` no longer matches the GitHub archive served today (`296ab9c9…`), and it uses
  the deprecated `setup.py install`. PyPI publishes `neovim_remote-2.5.1-py3-none-any.whl` with SHA-256
  `08303c800d111fcd94e2a4cc7194f8a2c9e800005b22cfd2dc2bee5953560633`: pure Python, containing `nvr/nvr.py` and
  `LICENSE`, importing only `pynvim` and `psutil`; its `Requires-Dist: setuptools` is spurious. `python-pynvim` and
  `python-psutil` are in Arch `extra`. Rejected: an AUR-derived source build (fixed checksum, build/installer
  makedepends) and configure-run `uv tool install` (transitive PyPI dependencies, including C extensions, without
  pinned hashes). Shared risk: a locally built Python package lives under `/usr/lib/python3.14/site-packages` and
  breaks on an Arch Python minor upgrade while `pacman -Q` still reports it installed (existing hub risk for local
  packages on a rolling system).
- **User Response**: Yes; record the decision.
- **Decision**: P11 adds a MirrorOS PKGBUILD `neovim-remote` 2.5.1 with a derivative `pkgrel` that repackages the
  official PyPI wheel (published SHA-256) through `python -m installer`, with runtime dependencies Arch
  `python-pynvim` and `python-psutil` and `python-installer` declared as a build prerequisite. Configure builds and
  installs it through `cfg_local_package_ensure` (Sesh pattern: user `makepkg` without `-s`, `pacman -U`).
  `sources.md` records the wheel URL and SHA-256, the tag commit, the MIT license, the consulted AUR revision and why
  it is not used, and the spurious setuptools requirement. The postcondition executes `nvr --version` so a broken
  interpreter upgrade is detected; a rebuild is forced by a `pkgrel` change. Consumer verification: `pi-editor` in
  `auto` mode inside tmux with a running Neovim.
- **Status**: Accepted

## DEC-008
- **Question**: What is the shape of the HeidiSQL recipe (ADR 0036 row; P9 DEC-007 Qt6 repack)?
- **Context/Nuances**: Upstream HeidiSQL `v12.22` (2026-10-25): `build-qt6-v12.22.tgz` (7.3 MB), SHA-256
  `4ac33af44f36b581e395674dda5cff38eb0f7a388d3d046dbe7c84bd734c7cd5`, matching the GitHub-computed asset digest (no
  author signature or attestation). The tarball contains the `heidisql` ELF x86-64 executable (`NEEDED`:
  `libQt6Pas.so.6`, `libX11.so.6`, `libc.so.6`), `LICENSE` (GPL-2.0), `functions-*.ini`, `heidisql.png` and
  `locale/` with the translations, so no separate translation download is needed; no desktop entry. The Lazarus
  application looks for its data next to the executable. Database client libraries are loaded at runtime and are
  declared as dependencies (P9 DEC-007). `libX11` is a link-time requirement, not an X11 session; Arch `hyprland`
  already depends on `libx11` and `xorg-xwayland`, and whether this build runs natively on Wayland or through
  XWayland is to be observed. The `MirrorOS-default` icon theme (`visual/gtk4`) has 97 application icons (86
  Papercraft, 11 original MirrorOS templates) and none for HeidiSQL. The maintainer uses HeidiSQL regularly.
- **User Response**: Yes; also review the MirrorOS icon theme and create a themed icon if missing.
- **Decision**: P11 adds a MirrorOS PKGBUILD `heidisql-qt6-bin` 12.22 with a derivative `pkgrel` that repackages
  the official asset with its reviewed SHA-256: the full tree (including translations) under `/opt/heidisql`, a
  `/usr/bin/heidisql` link, a MirrorOS desktop entry with `Icon=heidisql` and the tarball icon as the package
  fallback, the GPL-2.0 `LICENSE` under `/usr/share/licenses/`, and `!strip`; dependencies `qt6pas`, `libx11`,
  `mariadb-clients`, `postgresql-libs`, `sqlite` and `freetds`. Configure builds and installs it with the Sesh
  pattern. Postconditions: package version and no unresolved libraries in `ldd`; the GUI is not run by configure.
  Attended reference-VM verification: launch under Hyprland recording native Wayland versus XWayland, loaded
  translations, and a connection to a disposable MariaDB in a rootless Podman container without real data. P11
  creates an original MirrorOS template `heidisql.svg.tpl` in `visual/gtk4/icon-sources/mirroros-apps/` following
  the theme style and palette, generates it into `icons/default/scalable/apps/`, and updates `visual/gtk4/sources.md`,
  counts and the regeneration test. `sources.md` records the Story 4.7 review (asset, digest, reviewed contents),
  the rejected AUR recipes (`heidisql-qt6` source build with lazarus/fpc; the meta package's unchecked translation
  download) and the `qt6pas` ABI check performed during execution.
- **Status**: Accepted

## DEC-009
- **Question**: Which capability steps own each P11 delivery, and in which order?
- **Context/Nuances**: The canonical order has 34 steps; `workflow/tmux` (10) declares `base-devel` for local
  recipes, `workflow/editor` (11) declares `go`, `workflow/pi` (14) owns Pi, the `pi-editor` link and the Google
  Cloud SDK, and P6 added `workflow/virtualization`, `workflow/dev-tools` and `workflow/utilities` (16–18) with
  updated step-count and clipboard-index contracts. D-004 makes repeated package declarations intentional. A
  compact alternative (everything in `utilities` and `pi`) was rejected because it mixes responsibilities and
  leaves the toolchain documentation without an owner.
- **User Response**: Yes; record the decision.
- **Decision**: New package-only `workflow/toolchains` declares `go` (repeated under D-004), `python` and `uv`; its
  `sources.md` documents the toolchains and project ownership for Go (DEC-001, DEC-006) and Python (DEC-003) and
  links to Node.js in `workflow/node/sources.md` (DEC-002). New package-only `workflow/cloud-tools` declares `helm`
  and `terraform` and documents the Terraform risk, cross-linking the `kubectl` delivery. `workflow/pi` installs the
  `kubectl` and `gke-gcloud-auth-plugin` SDK components in `install-gcloud` (single SDK owner) and the local
  `neovim-remote` package with `python-installer`, `python-pynvim` and `python-psutil` (consumer `pi-editor`).
  `workflow/utilities` adds `mitmproxy`. New `workflow/database-client` owns the local HeidiSQL package, its desktop
  entry and verification. `visual/gtk4` owns the new `heidisql` icon. The three new steps follow
  `workflow/utilities` as positions 19–21 of 37 (`toolchains`, `cloud-tools`, `database-client`); both listings
  (`capabilities/configure-steps`, `capabilities/README.md`) and the step-count and index contracts change with them,
  as in P6.
- **Status**: Accepted

## DEC-010
- **Question**: Which validation targets and checks close P11?
- **Context/Nuances**: P6 precedent: two configure runs on the fixed reference VM plus read-only queries, and one
  attended T14s check. Nothing in P11 depends on hardware; the only reason to involve the T14s was GKE access
  (credentials and network), which can be set up in the reference VM in an attended session (D-008). Final
  build, installation and mounted installer-target qualification belong to P7 (D-034).
- **User Response**: No T14s; credentials may be used in the VM. Record the decision.
- **Decision**: Automated: `bash -n`, ShellCheck and Bats contracts for the new steps (running and target
  contexts), `install-gcloud` with components, both local recipes, and listings and counts; icon regeneration
  test; the Node tests of the repository validation procedure; `git diff --check`. Fixed reference VM: fresh and
  repeat configure with touched steps `changed` then `unchanged` and no re-download or rebuild on repeat;
  read-only postconditions (executable ownership, `nvr --version`, HeidiSQL `ldd`, `kubectl version --client` with
  the dispatcher's `kubectl.1.xx`, `gke-gcloud-auth-plugin --version`); provenance in `sources.tsv` and transaction
  evidence. Attended checks on the same VM: `pi-editor` in `auto` mode with `nvr`; HeidiSQL (Wayland or XWayland,
  translations, connection to a disposable MariaDB in rootless Podman removed afterwards); and `kubectl` against a
  real GKE cluster, with authentication (`gcloud auth login --no-launch-browser`, `get-credentials`) and
  connectivity performed by the maintainer, read-only commands only (`kubectl version`, `kubectl auth can-i`), and
  evidence limited to pass/fail, the selected minor version and plugin authentication, with no cluster, project,
  account or context names and no raw output. Mandatory verified cleanup: `gcloud auth revoke --all`, removal of
  the kubeconfig and the gcloud credentials and configuration created for the check, confirmed by existence-only
  checks (D-015). If the cluster is unreachable from the VM, the GKE check is recorded in the hub ledger as not
  performed and does not block P11. No T14s check. P7 keeps full build, clean installation and the mounted target.
- **Status**: Accepted

## DEC-011
- **Question**: Which documentation and hub entries change, when, and how is the work committed?
- **Context/Nuances**: `docs/mvp-scope.md` (row "Additional development runtimes and CLIs") still promises NVM for
  Node.js v22 and `go install` for confirmed standalone Go tools, which DEC-001 to DEC-003 change.
  `docs/architecture.md` (provisioning section) remains accurate, and the `nvr` repack adds no MirrorOS-owned Python
  code. Hub rules require recording cross-plan decisions when taken and closing entries at plan closure. `.agents/`
  is git-ignored, so the hub is never committed. P6 precedent: one local commit with implementation, contracts,
  documentation and interview artifacts, validated on the reference VM, pushed only with maintainer authorization.
- **User Response**: Yes; add a commit task that includes the interview artifacts.
- **Decision**: During execution, P11 rewrites the `docs/mvp-scope.md` row to the delivered set and the
  project-ownership principle; adds a "Runtimes and project-owned tools" section to `docs/procedures/configure.md`
  (Go options, on-demand NVM, uv, Terraform risk, `kubectl` with GKE); and updates each step's `sources.md`,
  `capabilities/README.md` and `visual/gtk4/sources.md`. `docs/architecture.md` and ADR 0036 stay unchanged. The hub
  is updated now with D-038 (project-owned toolchain and project tool versions; no Node.js v22, pip, pipx,
  standalone Go tools, grpcurl or patchelf; P10 decides Python applications on `uv tool`; supersedes the P6
  `grpcurl` inclusion), the P11 plan-board row and a changelog entry. At closure the hub resolves Q23/Q37 and the
  P11 share of Q25 and records the ledger rows (reference VM and the three attended checks, including GKE), new risks
  (local Python packages on Arch Python upgrades, Terraform ahead of the team on shared state, credentials in the
  VM), the unowned follow-ups TODO-001 and TODO-002, the changelog and the P10 kickoff in the SUMMARY. A commit
  task creates one local Conventional Commit (for example `feat(configure): deliver runtimes and development CLIs`)
  with implementation, contracts, recipes, icon, documentation and both interview artifacts after automated checks
  pass and before the reference-VM checkpoint, so the VM validates an exact commit; checkpoint fixes become follow-up
  commits or an authorized amend. Pushing requires explicit maintainer authorization. No generated outputs, evidence
  or hub files are committed.
- **Status**: Accepted
