# Story 4.6 P9 — Runtime and tool manager: decision log

Append-only. Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-008, D-009, D-014, D-016, D-035. Prior routing:
`story-4-6-runtimes-clis_log.md` DEC-008 and DEC-009 as amended by DEC-010. Questions in scope: Q23/Q37 and the P9
share of Q25. Host facts: `.agents/story-4-6-host-inventory.md` §5–§6 (local, never committed).

## DEC-001
- **Question**: How is P9 routed once mise is considered as the version manager for languages and CLI tools?
- **Context/Nuances**: The maintainer wants to evaluate mise (as used by Omarchy) as the MirrorOS version manager for
  languages, possibly replacing the delivered NVM/Node.js (plan 02-17), and for CLI tools, and asks whether the
  slow editor and Pi configure preparation could move to lazy installation (first use or first boot). Facts: mise
  is in Arch `extra`; it supports per-project `mise.toml`, `.nvmrc`/`.python-version`/`.tool-versions`, backends
  `core`, `aqua` (checksums, Cosign, SLSA when the recipe declares them), `github`, `npm`, `pipx`, `go`, `cargo`;
  `mise.lock` records URLs and checksums only where the backend provides them (`go`/`cargo` record versions only).
  Omarchy declares lazy tools in `/etc/mise/conf.d` and puts mise shims ahead of `~/.local/bin` and pacman
  packages, which its manual documents as a pitfall. ADR 0010 forbids version pinning, a central manifest and a
  different convergence mechanism without an ADR, and requires configure to check its own postconditions; lazy
  installation moves installation and provenance out of configure and conflicts with `node/sources.md` and the
  external Neovim README (no installation on startup). `workflow/editor`, `workflow/pi` and `cfg_node_version`
  depend on the NVM layout. This is a critical selection and prototype-gated (AGENTS.md, `docs/adr/README.md`),
  matching the P3 pattern. Agent assessment: mise clearly helps for language runtimes (Node.js most, Python
  moderately given uv, Go least given `GOTOOLCHAIN`) and for CLIs that are project/cluster-versioned or outside Arch
  (kubectl, terraform, helm, grpcurl, `go install` tools); pacman stays better for stable system tools (tailscale,
  mitmproxy, patchelf); lazy installation of MirrorOS-declared tools is not recommended (failure at use time, loss
  of postconditions and recorded provenance); configure slowness should be measured first. Rejected: keeping
  editor/Pi outside the ADR (risk of an incoherent manager choice); delivering Arch packages and NVM now and
  deferring mise outside Story 4.6.
- **User Response**: Yes; record the decision directly.
- **Decision**: P9 becomes "Runtime and tool manager research + ADR" (P3 pattern): research, a reference-VM
  prototype and an ADR on mise covering language runtimes (including replacing NVM/Node.js), CLI tools and the
  installation model (eager in configure vs lazy). Editor and Pi enter the ADR as analysis and measurement only.
  Tool delivery moves to a new plan P11 that applies the ADR; an editor/Pi migration, if the ADR requires one, is a
  separate plan. P7 also waits for P11. The agent assessment above is recorded as a hypothesis to validate (mise for
  languages and versioned or non-Arch CLIs; pacman for stable system tools; eager installation in configure with
  `mise.lock` as provenance; lazy only for user-added tools), not as a decision.
- **Status**: Accepted

## TODO-001
- **Question**: Update the hub for DEC-001: plan board (P9 renamed, P11 added, P7 dependency), a new D-036, routing
  of Q23/Q37 and Q25, and changelog.
- **Status**: Resolved (hub updated: §2, D-036, §5, §10)

## DEC-002
- **Question**: Which alternatives does the P9 ADR compare, and which are prototyped?
- **Context/Nuances**: An ADR needs real alternatives; the prototype should run only those that can win. asdf is
  read by mise (`.tool-versions`, asdf plugins), slower and without aqua verification. Nix/devbox adds a second
  package manager and store, conflicting with NFR37, NFR38 and native Arch formats. The aqua CLI alone covers CLIs
  but not languages. Per-language managers (pyenv, goenv, fnm, volta) fragment what the maintainer wants to unify.
- **User Response**: Yes; record the decision directly.
- **Decision**: The prototype compares two alternatives: the baseline (current mechanism extended to P9: Arch
  packages, NVM for Node.js, MirrorOS-reviewed PKGBUILD or verified official binary under D-014 for tools outside
  Arch) as the reference, and mise from Arch `extra` in eager and lazy installation variants. asdf, Nix/devbox,
  the aqua CLI alone and per-language managers are rejected in the ADR by research, without a prototype.
- **Status**: Accepted

## DEC-003
- **Question**: Which tools and cases does the P9 prototype exercise?
- **Context/Nuances**: Prototyping all ~25 P9 tools is unnecessary; a sample covering each backend and risk
  suffices. Facts from the mise documentation (directories, shims, configuration): versions install under
  `~/.local/share/mise/installs/<tool>/<version>` with request-named links (for example `node/24`); shims under
  `~/.local/share/mise/shims` are links to `mise` that resolve the version per call; configuration merges per tool
  from `/etc/mise`, `~/.config/mise/config.toml` and every `mise.toml` from `/` to the current directory (nearest
  wins); idiomatic files (`.nvmrc`, `.python-version`) are read only when enabled per tool; `mise activate zsh`
  updates `PATH` at each prompt and on `cd` (interactive shells only); shims serve non-interactive callers but cost
  a resolution per call, mislead `which`/`command -v`, and may auto-install or silently fall back to a system binary
  unless `not_found_auto_install` and `not_found_system_fallback` are false; `mise exec` resolves once per command.
  Global npm packages live inside each Node.js version, so Pi, `vscode-langservers-extracted` and future P10 CLIs
  are tied to one version. Non-interactive contexts (Hyprland-launched apps, tmux, `pi-editor`, configure scripts)
  need shims, `mise exec` or explicit paths; the `mise activate` hook changes the managed `zshrc` (`workflow/shell`).
- **User Response**: Yes (after asking how mise stores and activates versions); record the decision directly.
- **Decision**: The prototype exercises: Node.js v24 and v22 through `core` (NVM replacement, two lines, `.nvmrc`);
  Python (mise `core` or Arch `python`) with `uv`; Go through `core` versus Arch `go` (coexistence, `GOTOOLCHAIN`);
  `kubectl`, `terraform` and `grpcurl` through `aqua` (checksum, Cosign, SLSA, `mise.lock` provenance, per-project
  versions); one `go install` tool (for example `air`) through `go:` (weak, version-only provenance under D-014);
  Pi and `vscode-langservers-extracted` on mise Node.js (npm globals per version; impact on `cfg_node_version`,
  `prepare-nvim`, `install-pi`); `tailscale` outside mise (pacman boundary for system services); timing of
  `workflow/editor` and `workflow/pi` configure by phase (Lazy restore, Mason, treesitter, npm) to decide eager vs
  lazy with data; activation contexts (interactive `activate`, non-interactive shims or `mise exec`, configure),
  including a missing version with auto-install and system fallback disabled; and a Node.js version change (v24.x
  to v24.y and to v22) and its effect on Pi and npm globals. The remaining P9 tools are classified in the ADR by
  analogy; P10 CLIs are out.
- **Status**: Accepted

## DEC-004
- **Question**: Where does the P9 prototype run and what form does it take?
- **Context/Nuances**: Track 7 (P3, `prototypes/container-engine/`) is the precedent: `install`, `probe`, `uninstall`
  scripts with `--expect-host`, a README with question, scenario and results, and a disposable clean reference VM.
  The fixed reference VM and the T14s hold the delivered NVM, Pi and editor state that must not be disturbed. A
  migration scenario needs a user that already has NVM, Pi and a prepared editor; clean eager installation and
  editor/Pi timing need a user without state. VPN and private registry concerns belong to P10.
- **User Response**: Yes; record the decision directly.
- **Decision**: Prototype tree `prototypes/runtime-manager/` with `install` (only `pacman -S mise` through `sudo`;
  everything else as the user), `probe` (all DEC-003 cases, evidence to an allowlisted file), `uninstall` (removes
  `~/.local/share/mise`, `~/.config/mise`, cache and state, and the package) and `README.md` (question, scenario,
  results). It runs on a disposable reference VM clone or snapshot after installation and configure, guarded by
  `--expect-host`; never on the fixed reference VM or the T14s. Two scenarios on the same VM: (1) migration, as the
  configured user with NVM, Pi, the prepared editor and `~/.local/bin` on `PATH`; (2) clean, as a new non-root test
  user without state, for eager installation from scratch and per-phase editor and Pi timing. Public network
  without VPN. No product changes: `capabilities/`, the managed `zshrc` and configure are untouched; the
  `mise activate` hook is tested through a temporary `ZDOTDIR` or a prototype startup file.
- **Status**: Accepted

## DEC-005
- **Question**: Which criteria decide the P9 ADR at the gate, and what happens when a category does not meet them?
- **Context/Nuances**: Precedent D-022 fixes acceptance criteria before the prototype. An all-or-nothing outcome
  would discard mise for a small, fixable gap; the maintainer asked for room to adapt and to accept partially when
  a category fails. The `go:` backend records only versions, while `go install` itself verifies modules through
  `go.sum`, the Go module proxy and the checksum database.
- **User Response**: Yes, with more flexibility: when a category fails, allow adapting something and accepting
  partially; record the decision directly.
- **Decision**: The decision is per category (language runtimes, `aqua` CLIs, `go:` tools). mise is adopted for a
  category when all criteria hold: (1) convergence: `mise install` as the user installs what is declared, a rerun
  changes nothing, and a read-only postcondition is feasible (`mise ls --current --json`, `mise where`);
  (2) provenance: `mise.lock` records version, URL and checksum (`core`, `aqua`), plus signature or SLSA where the
  recipe declares it; `go:` is acceptable only if its provenance is equivalent to `go install` with `go.sum`, the Go
  proxy and the checksum database; (3) activation works in interactive shells, non-interactive callers and
  configure, without auto-install or silent system fallback and without shadowing pacman-owned binaries; (4) Node.js
  consumers: Pi and the JSON language server keep working and a defined, tested reinstall path exists after a
  Node.js version change. When a category misses a criterion, the gate offers three outcomes chosen by the
  maintainer with the evidence: (a) adapt and rerun only the affected cases within the same prototype (settings,
  backend, activation form; for example `grpcurl` through `github:` instead of `aqua`); (b) partial acceptance for
  some tools, under conditions, or with a documented mitigation or residual risk; (c) baseline for that category or
  tool. Each outcome and its reason are recorded in the ADR; adapting does not reopen the interview unless it
  changes DEC-001 to DEC-004. Installation stays eager in configure by default; lazy installation is considered
  only for the heavy editor and Pi phases if measured times justify it, decided by the maintainer at the gate. The
  ADR stays Proposed until the gate and becomes Accepted with the maintainer's approval of the results README.
- **Status**: Accepted

## DEC-006
- **Question**: Which Neovim support tools from the P6 routing remain for P9/P11?
- **Context/Nuances**: Read from the external Neovim repository (`viespejo/nvim-lua-new`, commit
  `aa614e4f54d4767952463f4b6d4cac0105f8684a`) and pi-config (commit `5c347fadffc0ec31c949653c70fa76d561877728`):
  `config.prepare_tools` (run by `workflow/editor`) already installs `stylua`, `gopls` and `goimports` through Mason
  and `vscode-langservers-extracted@4.10.0` through npm global; `editor/sources.md` forbids a parallel MirrorOS tool
  list. `lua/core/lazy.lua` sets `rocks.enabled = false`. `lsp/tsgo.lua` exists but `tsgo` is commented out in
  `vim.lsp.enable` (`vtsls` is used). `pi-editor` uses `nvr` (`nvr --serverlist`, `auto` mode). `neovim-remote` is
  only in the AUR (depends on `python-pynvim`, `python-psutil`). The configuration sets no `python3_host_prog` and
  does not use the npm `neovim` provider.
- **User Response**: Yes; record the decision directly.
- **Decision**: Already delivered, not declared again: `stylua`, `gopls`, `goimports`, `vscode-langservers-extracted`
  (the latter stays in the prototype only as a Node.js consumer, DEC-003). Out: `luarocks` (unused), npm `neovim`
  (unused) and `@typescript/native-preview` (disabled; if enabled later, the external Neovim repository adds it to
  `prepare_tools`, not MirrorOS). In: `nvr` for `pi-editor`, with provenance decided by the ADR or P11 (for example
  `pipx:neovim-remote` through mise versus a reviewed PKGBUILD); `python-pynvim` is indirect through `nvr` with no
  own declaration. Principle: editor tools are declared by the external Neovim repository; MirrorOS delivers only
  tools used by other consumers.
- **Status**: Accepted

## DEC-007
- **Question**: Which Linux HeidiSQL variant and provenance does MirrorOS use?
- **Context/Nuances**: Checked against the AUR and GitHub (not the host). The AUR `heidisql-qt6` and `heidisql-gtk2`
  now build from the `v12.22` source tarball (pinned SHA-256) with `lazarus` and `fpc` (Arch `extra`); they no longer
  download the upstream binary, which corrects the fact recorded in `story-4-6-runtimes-clis_log.md` DEC-009 (that
  entry is not rewritten). The AUR meta `heidisql` (wrapper, locale, ini) downloads a daily translation zip in
  `prepare()` without a checksum, which fails D-014 content identity. Upstream publishes official Linux builds with
  SHA-256 digests in each GitHub release (`build-qt6-vX.tgz`, `build-gtk2-vX.tgz`, `.deb`, `.rpm`). Qt6 runtime
  dependencies: `qt6pas`, `mariadb-clients`, `postgresql-libs`, `sqlite`, `freetds` (Arch `extra`). Qt6 runs
  natively on Wayland/Hyprland; GTK2 is obsolete. mise does not apply to a system GUI application.
- **User Response**: Yes; record the decision directly.
- **Decision**: HeidiSQL uses the Qt6 variant through a minimal MirrorOS PKGBUILD that repackages the official
  `build-qt6-vX.tgz` release asset with its recorded SHA-256 (D-014 second preference) and declares the runtime
  dependencies `qt6pas`, `mariadb-clients`, `postgresql-libs`, `sqlite` and `freetds`, without a wrapper or the
  unverified translation download; the database client libraries get no own declaration. Rejected: a source build
  derived from the AUR (adds `lazarus`/`fpc` and configure time) and GTK2 (obsolete). The recipe and binary review
  under the Story 4.7 AUR review contract, and whether the official archive includes translations (otherwise
  English only), happen in P11. HeidiSQL stays outside mise (pacman owns it).
- **Status**: Accepted

## DEC-008
- **Question**: How is tailscale routed (service, VPN coexistence, shell integration)?
- **Context/Nuances**: The maintainer uses tailscale occasionally and activates it only when needed. Omarchy
  (`basecamp/omarchy` commit `662c733cda2ca0e0c16fe71e220155d6dcfc2164`) installs it as an optional service: pacman
  package, `tailscaled` enabled and started, `tailscale up --accept-routes`, `tailscale set --operator=$USER` so the
  user toggles the connection without sudo, a user `omarchy-tailscale-receive` service for Taildrop into
  `~/Downloads`, the `omarchy.tailscale` bar plugin (`shell/plugins/panels/tailscale/`, about 2,800 lines QML/JS:
  status icon, up/down toggle, account and exit-node switching, machine list with copy actions, Taildrop send) and an
  admin-console web app. In MirrorOS, Story 4.4 TODO-023 (`story-4-4-network-panel_log.md`) defers the captive-portal
  exit-node pause, which needs `--operator`, until tailscale becomes a capability, and a guard test
  (`tests/capabilities/desktop/shell/network-panel-model.test.mjs`, DEC-059) fails as soon as any
  `capabilities/**/packages` declares `tailscale`. The theme already ships a `tailscale.svg` icon. tailscale
  therefore carries a service policy, an operator privilege decision (like the `docker` and `input` group
  precedents), TODO-023, Taildrop and possible desktop shell work, which would mix risks in the mise ADR or P11.
  Rejected: P11 delivering only the package with the daemon stopped and updating the guard (touches the same
  capability twice); the full Omarchy model as a fixed choice.
- **User Response**: A, inside Story 4.6; record the decision directly.
- **Decision**: tailscale leaves P9 and P11 and becomes a dedicated Story 4.6 plan P12 "Tailscale capability" with
  its own interview, deciding: service policy (requirement: no connection by default, either the daemon stopped or
  enabled with the connection down), `--operator`, TODO-023 and its guard test, Taildrop, VPN and DNS coexistence
  (NetworkManager, systemd-resolved, the corporate VPN) with an attended T14s check, and whether the Omarchy bar
  panel is ported. The P9 share of Q25 is resolved for P9 except tailscale, which moves to P12. P7 also waits for
  P12.
- **Status**: Accepted

## TODO-002
- **Question**: Update the hub for DEC-008: plan board (P12 added, P7 dependency), a new D-037, Q25 routing note,
  validation ledger item (tailscale VPN coexistence on the T14s, P12), and changelog.
- **Status**: Resolved (hub updated: §2, D-037, §5, §7, §10)

## DEC-009
- **Question**: What does P9 deliver and which documents does it change?
- **Context/Nuances**: Precedent P3 and D-021: the plan that accepts an ADR revises the scope in the same change;
  delivery belongs to the follow-up plan. ADR 0010 forbids version pinning and a central manifest without an ADR;
  Node.js is already pinned in practice (`MIRROROS_NODE_VERSION=v24.22.0`). P6 handed over P9 with a kickoff prompt
  built from hub §9 (P6 DEC-007). The daily use of the `go install` tools is not yet confirmed.
- **User Response**: Yes; record the decision directly.
- **Decision**: P9 delivers: (1) the prototype `prototypes/runtime-manager/` and its results README (DEC-004);
  (2) ADR 0036 (`docs/adr/0036-<slug>.md`), Proposed until the gate and Accepted with maintainer approval
  (DEC-005), containing the alternatives (DEC-002), evidence and per-category outcome, a classification table of
  every remaining P9 tool as P11 input (python, pip, pipx, uv, the `go install` tools, Node.js v22, `nvr`,
  `patchelf`, kubectl, helm, stern, skaffold, terraform, grpcurl, mitmproxy, and HeidiSQL as decided by DEC-007)
  with mechanism (mise backend, pacman or PKGBUILD), provenance and what is recorded, an explicit relation to
  ADR 0010 (`mise.toml` treated as a native application format, not a MirrorOS manifest; version pinning stated as a
  bounded clarification or exception without superseding ADR 0010), and the eager/lazy decision with the editor/Pi
  analysis (migration as a separate plan, DEC-001); (3) in the same change that accepts the ADR,
  `docs/architecture.md` references it where user tool provisioning is described and `docs/mvp-scope.md`
  (Development) is revised with the selected mechanism; `capabilities/` and configure are untouched (P11);
  (4) at closure, the hub update, the SUMMARY and `/plan:save` kickoff prompts for P11 and P12 built from hub §9,
  with no new versioned artifact. Daily use of the `go install` tools is confirmed in the P11 interview; the ADR
  classifies them by category.
- **Status**: Accepted

## DEC-010
- **Question**: How is the disposable reference VM obtained and who runs the prototype?
- **Context/Nuances**: The repository has no disposable-VM procedure; P3 used an attended QEMU lab and P4, P6 and P8
  used the fixed reference VM. A qcow2 overlay keeps the fixed disk unchanged but inherits its hostname, so
  `--expect-host` cannot tell them apart unless the overlay gets a distinct hostname. P6 established the attended
  tmux pattern for `sudo` (password in the pane, allowlisted status file for non-interactive SSH verification).
- **User Response**: Yes; record the decision directly.
- **Decision**: The maintainer, with the fixed reference VM powered off, creates a qcow2 overlay backed by its disk
  (`qemu-img create -f qcow2 -b <fixed-disk> -F qcow2 <overlay>`), boots the VM from the overlay and sets a distinct
  hostname inside it (`hostnamectl set-hostname <overlay-hostname>`) for `--expect-host`; the maintainer also creates the new
  non-root test user (`useradd`). The agent runs `install`, `probe` and `uninstall` over SSH; the `sudo` for
  `pacman -S mise` runs in an attended tmux pane with an allowlisted status file (P6 pattern). Both scenarios run on
  the same overlay. Evidence is only the allowlisted file (versions, timings, per-case results, `mise.lock` hashes);
  no raw evidence is committed, and a targeted leak scan runs before the commit. After the prototype the overlay is
  deleted and the fixed reference VM stays untouched. Results and the ADR are presented together at the gate, where
  the maintainer chooses per category (DEC-005).
- **Status**: Accepted

## DEC-011
- **Question**: Which tool exercises the pacman boundary in the prototype now that tailscale moved to P12?
- **Context/Nuances**: DEC-003 used `tailscale` as the stable system tool kept outside mise; DEC-008 moved tailscale
  to P12. `patchelf` (Arch `extra`) is a stable tool expected to stay with pacman.
- **User Response**: Approved with the plan draft.
- **Decision**: Amends DEC-003: the prototype checks the pacman boundary with `patchelf` instead of `tailscale`
  (a pacman-owned binary is not shadowed by mise); tailscale is not part of the P9 prototype.
- **Status**: Accepted
