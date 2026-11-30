# Story 4.6 P9 — Runtime and tool manager: consolidated plan

Hub: `.agents/story-4-6-hub.md`. Decision log: `story-4-6-runtime-manager_log.md`.

## Scope and routing

P9 was handed over from P6 as a delivery plan for runtimes and user-level toolchains. Because the maintainer wants
to evaluate mise as the MirrorOS version manager for languages, possibly replacing the delivered NVM/Node.js, and
for CLI tools, and to consider lazy installation for the slow editor and Pi preparation, P9 becomes a research,
prototype and ADR plan following the P3 pattern. The ADR covers language runtimes, CLI tools and the installation
model (eager in configure versus lazy at first use or first boot); editor and Pi are analyzed and measured but their
delivery is not changed by P9. Tool delivery moves to a new plan P11 that applies the ADR, an editor/Pi migration
would be its own plan if the ADR calls for one, and P7 waits for P11 as well [DEC-001, TODO-001].

The selection is critical and prototype-gated: ADR 0010 forbids version pinning, a central manifest and a new
convergence mechanism without an ADR and requires configure to check its own postconditions, while lazy
installation moves installation and provenance out of configure. The working hypothesis to validate is mise for
language runtimes and for project-versioned or non-Arch CLIs, pacman for stable system tools, eager installation
in configure with `mise.lock` as provenance, and lazy installation only for tools the user adds. It is a hypothesis,
not a decision [DEC-001].

## Alternatives

The ADR prototypes only alternatives that can win. The baseline is the current mechanism extended to the P9
tools: Arch packages, NVM for Node.js, and a reviewed PKGBUILD or verified official binary under D-014 for tools
outside Arch; it is the reference against which mise is measured. mise, installed from Arch `extra`, is prototyped
in both an eager (configure-time) and a lazy (first-use or first-boot) installation variant. asdf (slower, no aqua
verification, already readable by mise), Nix/devbox (a second package manager and store against NFR37, NFR38 and
native Arch formats), the aqua CLI alone (CLIs only) and per-language managers such as pyenv, goenv, fnm or volta
(fragmentation) are rejected in the ADR on research grounds without a prototype [DEC-002].

## Prototype sample

The prototype covers each backend and risk instead of every tool. Language runtimes are Node.js v24 and v22 through
the mise `core` backend, as the NVM replacement with two concurrent lines and `.nvmrc`; Python (mise `core` or Arch
`python`) together with `uv`, to see what mise adds over uv; and Go through `core` against the Arch `go` already
delivered by `workflow/editor`, including `GOTOOLCHAIN`. CLIs with verification are `kubectl`, `terraform` and
`grpcurl` through `aqua`, checking checksum, Cosign and SLSA verification, `mise.lock` provenance and per-project
versions; one `go install` tool such as `air` exercises the `go:` backend, whose version-only provenance must be
judged under D-014. `patchelf` stays outside mise to confirm that pacman-owned binaries are not shadowed; tailscale,
first chosen for this case, moved to P12 [DEC-003, DEC-011, DEC-008].

The highest risks get explicit cases. Global npm packages live inside each mise Node.js version, so Pi and
`vscode-langservers-extracted` are installed on mise Node.js and the effect on `cfg_node_version`, `prepare-nvim`
and `install-pi` is assessed, and a version change (v24.x to v24.y and to v22) shows what happens to Pi and the npm
globals. Activation is exercised in an interactive shell (`mise activate`), in non-interactive callers such as
desktop-launched apps, tmux, `pi-editor` and scripts (shims or `mise exec`), and in configure, including a missing
version with `not_found_auto_install` and `not_found_system_fallback` disabled so nothing installs or falls back
silently. Finally, `workflow/editor` and `workflow/pi` configure runs are timed by phase (Lazy restore, Mason,
treesitter, npm) so that eager versus lazy installation is decided with data. Remaining P9 tools are classified in
the ADR by analogy, and P10 CLIs are out [DEC-003].

## Prototype environment and form

Following the Track 7 precedent, the prototype lives in `prototypes/runtime-manager/` with an `install` script that
uses `sudo` only for `pacman -S mise`, a `probe` that runs every sample case and writes evidence to an allowlisted
file, an `uninstall` that removes the mise data, configuration, cache and state and the package, and a README that
states the question, scenario and results. It runs on a disposable reference VM clone or snapshot after
installation and configure, guarded by `--expect-host`, so the fixed reference VM and the T14s keep their delivered
NVM, Pi and editor state [DEC-004].

The same VM hosts two scenarios. The migration scenario runs as the configured user, who already has NVM, Pi, the
prepared editor and `~/.local/bin` on `PATH`, to test coexistence and moving from NVM to mise without losing Pi or
the JSON language server. The clean scenario runs as a new non-root test user without state, to test eager
installation from scratch and to time the editor and Pi preparation by phase as configure would on a fresh system.
The VM uses the public network without VPN, leaving private registry concerns to P10. The prototype changes no
product file: `capabilities/`, the managed `zshrc` and configure stay untouched, and the `mise activate` hook is
exercised through a temporary `ZDOTDIR` or a prototype startup file [DEC-004].

## Gate criteria and outcomes

The ADR is decided per category (language runtimes, `aqua` CLIs and `go:` tools), not all or nothing. A category
adopts mise when four criteria hold. Installation converges: `mise install` as the user installs what is declared,
a rerun changes nothing, and a read-only postcondition such as `mise ls --current --json` or `mise where` is
feasible. Provenance is recorded: `mise.lock` holds version, URL and checksum for `core` and `aqua`, plus signature
or SLSA evidence where the recipe declares it, while `go:` is acceptable only if it is equivalent to `go install`
with `go.sum`, the Go proxy and the checksum database. Activation works in interactive shells, non-interactive
callers and configure without auto-install, silent system fallback or shadowing of pacman-owned binaries. Node.js
consumers keep working: Pi and the JSON language server survive, and a defined reinstall path is tested after a
Node.js version change [DEC-005].

A failed criterion does not force the baseline. At the gate the maintainer chooses, with the evidence, between
adapting and rerunning only the affected cases within the same prototype (for example other settings, another
backend such as `github:` for `grpcurl`, or another activation form), accepting the category partially (some
tools, under conditions, or with a documented mitigation or residual risk), or keeping the baseline for that
category or tool. The ADR records each outcome with its reason, and adaptation reopens the interview only if it
changes an earlier decision [DEC-005, DEC-001, DEC-004].

Installation stays eager in configure by default. Lazy installation is considered only for the heavy editor and Pi
phases if the measured times justify it, and the maintainer decides at the gate. The ADR stays Proposed until then
and becomes Accepted when the maintainer approves the results README [DEC-005, DEC-003].

## Neovim support reconciliation

Editor tools are declared by the external Neovim repository, and MirrorOS delivers only what other consumers need.
Its `config.prepare_tools`, run by `workflow/editor`, already installs `stylua`, `gopls` and `goimports` through
Mason and `vscode-langservers-extracted@4.10.0` through npm, so none of them is declared again; the JSON language
server remains in the prototype only as a Node.js consumer. `luarocks` (rocks disabled) and the npm `neovim`
provider are unused and out, and `@typescript/native-preview` stays out while `tsgo` is disabled in favor of
`vtsls`; enabling it later belongs to the external repository. `nvr` stays in because `pi-editor` uses it; it exists
only in the AUR, so its provenance is decided by the ADR or P11 (for example `pipx:neovim-remote` through mise or a
reviewed PKGBUILD), and `python-pynvim` follows it indirectly without its own declaration [DEC-006, DEC-003].

## HeidiSQL

HeidiSQL is a system GUI application, so pacman owns it and mise does not apply. MirrorOS uses the Qt6 variant,
native on Wayland, through a minimal MirrorOS PKGBUILD that repackages the official `build-qt6-vX.tgz` asset from the
upstream GitHub release with its recorded SHA-256, the D-014 second preference. The package declares `qt6pas`,
`mariadb-clients`, `postgresql-libs`, `sqlite` and `freetds` as runtime dependencies, so the database client
libraries need no declaration of their own, and it drops the AUR wrapper and the unchecked daily translation zip
that the AUR meta package downloads. A source build derived from the AUR was rejected for its `lazarus`/`fpc`
build cost, and GTK2 as obsolete. The current AUR recipes build from source rather than downloading the upstream
binary, which corrects the earlier P6 note without rewriting it. The recipe and binary review under the Story 4.7
contract, and whether the official archive carries translations, belong to P11 [DEC-007].

## Tailscale

tailscale is more than a development CLI: it brings a root service, an operator privilege decision, the Story 4.4
captive-portal exit-node integration (TODO-023, guarded by a test that fails once any step declares `tailscale`),
Taildrop and possible desktop shell work modeled on Omarchy's optional service and bar panel. It therefore leaves P9
and P11 and becomes a dedicated Story 4.6 plan, P12 "Tailscale capability", with its own interview. That plan
decides the service policy under the maintainer's requirement of no connection by default (daemon stopped, or
enabled with the connection down), whether the user becomes a Tailscale operator, how TODO-023 and its guard are
resolved, Taildrop, coexistence with NetworkManager, systemd-resolved and the corporate VPN with an attended T14s
check, and whether the Omarchy panel is ported. The P9 share of Q25 is otherwise settled, and P7 also waits for P12
[DEC-008, TODO-002].

## Deliverables and documentation

P9 delivers the prototype tree with its results README and ADR 0036, which stays Proposed until the gate. The ADR
records the alternatives, evidence and per-category outcome, and classifies every remaining P9 tool as input for
P11: Python with pip, pipx and uv, the `go install` tools, Node.js v22, `nvr`, `patchelf`, the Kubernetes CLIs,
terraform, grpcurl, mitmproxy, and HeidiSQL as already decided, each with its mechanism (mise backend, pacman or
PKGBUILD), provenance and what is recorded. It states its relation to ADR 0010 explicitly: `mise.toml` is treated as
the application's native format rather than a MirrorOS manifest, and version pinning, already present in practice
for Node.js, is a bounded clarification or exception that does not supersede ADR 0010. It also records the eager or
lazy decision and the editor and Pi analysis, leaving any migration to a separate plan [DEC-009, DEC-001, DEC-002,
DEC-004, DEC-005, DEC-007].

Following the P3 precedent (D-021), the change that accepts the ADR also makes `docs/architecture.md` reference it
where user tool provisioning is described and revises the Development section of `docs/mvp-scope.md`; capabilities
and configure stay untouched until P11. At closure P9 updates the hub, writes its SUMMARY and hands over
`/plan:save` kickoff prompts for P11 and P12 built from the hub template, without new versioned artifacts. The daily
use of the `go install` tools is confirmed in the P11 interview, while the ADR classifies them by category [DEC-009].

## Disposable VM and execution

With the fixed reference VM powered off, the maintainer creates a qcow2 overlay backed by its disk, boots from the
overlay, gives it a distinct hostname so `--expect-host` cannot match the fixed VM or the T14s, and creates the new
non-root test user. The agent then runs `install`, `probe` and `uninstall` over SSH, with the single `sudo` for
`pacman -S mise` in an attended tmux pane and an allowlisted status file, as in P6. Both scenarios share the overlay.
Only the allowlisted evidence (versions, timings, per-case results and `mise.lock` hashes) is kept, a targeted leak
scan runs before the commit, and the overlay is deleted afterwards so the fixed VM stays untouched. Results and the
ADR reach the gate together for the per-category choice [DEC-010, DEC-004, DEC-005].
