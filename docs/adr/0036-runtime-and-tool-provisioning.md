# ADR 0036: Runtime and Tool Provisioning

## Identifier and title

- **Identifier:** `0036`
- **Title:** Runtime and Tool Provisioning

## Status

`Accepted`

## Date

`2026-11-30`

## Context and question

MirrorOS delivers Node.js through NVM; the editor and Pi currently rely on its versioned Node.js prefix.
Story 4.6 needs a mechanism and provenance policy for the remaining user runtimes and CLIs. Can Arch-packaged
mise replace NVM, manage selected CLIs, or reduce configure time without weakening convergence or provenance?
P9 decides the policy; P11 delivers the tools. Any editor or Pi migration is a separate plan.

## Constraints and decision criteria

Evaluate language runtimes, `aqua` CLIs and `go:` tools separately (DEC-005):

1. **Convergence:** an unprivileged install and unchanged rerun, with read-only installed-state checks.
2. **Provenance:** versions, URLs and checksums in `mise.lock` for `core` and `aqua`, with signature or SLSA
   verification when declared by the recipe. `go:` must provide assurance equivalent to `go install` with Go
   module checksums, the module proxy and the checksum database; a version-only lock is not sufficient alone.
3. **Activation:** interactive, non-interactive and configure callers must select the intended tool without
   implicit downloads, silent system fallback or shadowing pacman-owned binaries.
4. **Node.js consumers:** Pi and the JSON language server work on the selected Node.js version, with a tested
   reinstall path across both a patch change and a major-line switch.

MirrorOS-declared tools are eager by default. Only measured editor or Pi preparation is eligible for a lazy
exception at this gate. No product changes, system-wide mise configuration, P10 CLIs or tailscale are in scope.

## Alternatives considered

- **Baseline:** Arch packages, delivered NVM for Node.js, and a reviewed PKGBUILD or verified official binary
  under D-014 where Arch does not provide one. Keeps familiar ownership and update channels but does not
  generally support per-project CLI versions.
- **Arch mise, eager:** install explicit declarations during configure and verify them before reporting success.
  Unifies version selection but adds backend-specific provenance, activation and update behavior to maintain.
- **Arch mise, lazy:** defer selected preparation until first use. Could reduce initial configure time but
  moves failure and provenance checks into the caller's first session. Track 8 exercised activation with silent
  install disabled; it did not measure a successful first-use installation.
- **Research only (DEC-002):** asdf supports project versions but lacks the selected aqua verification path;
  Nix/devbox introduces another store and package-management model; standalone aqua does not manage languages;
  per-language managers such as pyenv, goenv, fnm or Volta preserve the fragmentation being evaluated.

## Evidence

[Track 8 results](../../prototypes/runtime-manager/README.md#results) record both overlay scenarios using Arch
mise `2026.11.14-1`. The initial run conflated prerequisites and outcomes and used an incomplete kubectl
identifier. A diagnostic rerun exposed a shared storage constraint. The evaluation below uses the completed
home-backed run with isolated installation and canonical aqua prefix checks (`ef35b12`). The delivered NVM
baseline continued to pass in migration. The focused npm/editor rerun (`183d7d2`) supersedes the consumer
results from the full matrix, not the results of cases it did not repeat.

| Category | Convergence and provenance | Activation and consumers |
| --- | --- | --- |
| Language runtimes | Node.js v24/v22 explicit installs, `.nvmrc` selection and lock convergence passed in both scenarios. Python/uv passed in both. A focused rerun with the corrected Arch parser confirmed that core Go and pacman-owned Go both ran version 1.27.4 from separate installations. | Interactive zsh, non-interactive shims, explicit configure execution and missing-version rejection passed for Node.js. After isolating npm configuration files, Pi and the JSON language server passed in both scenarios. Both consumers reinstalled and ran after each Node.js version change. |
| `aqua` CLIs | kubectl, Terraform and grpcurl passed repeat install and URL/checksum presence checks with matching digests across scenarios. Recipe-specific signature or attestation checks were not independently evidenced. | All three ran through explicit `mise exec` from inside their respective prefixes. The initial patchelf check lacked its package prerequisite. After an approved overlay-only installation, both the baseline and `mise exec` selected the pacman-owned executable in both scenarios. |
| `go:` tools | Air passed repeat install and the binary module-checksum check in both scenarios with the same lock digest. The check alone does not establish equivalent proxy and checksum-database provenance. | Air ran via explicit `mise exec` in both scenarios. Other caller contexts were not demonstrated for this backend. |

A minimal explicit Node.js install, without the probe's additional mise settings, failed with a no-space
error. Its temporary HOME shared the space-constrained guest tmpfs used by both probes. This establishes a
limitation of the test setup. The same control successfully installed and ran Node.js v24.22.0 with HOME and
TMPDIR on the guest disk. Sequential non-interactive controls with a fixed v24.22.0 also worked from a project
declaration with the probe's mise settings added cumulatively, including lockfile generation. Further
sequential controls installed the dynamically selected v24.22.2 and v22.23.5 as well as v24.22.0. All three
ran with either explicit trust or the probe's trusted-path setting. Neither release selection nor trust
reproduced the full-run failure in the sanitized controls. A focused sequential run retaining the probe's
login-shell setup failed to install both Node.js lines in both scenarios, ruling out concurrent scenario
execution as a prerequisite for the failure. Changing only the install invocation to an allowlisted environment
with a fixed system PATH made both Node.js installs pass in both scenarios; the unchanged execution checks
selected the expected versions. This does not identify an individual cause within the install environment.
A targeted npm control reproduced a configuration overlap with both npm configuration paths set to
`/dev/null`. The focused rerun with distinct empty files completed Pi/npm in 80.254 s in the clean scenario,
along with Lazy restore in 15.507 s and Treesitter in 14.017 s. The Mason phase stopped before package
preparation: the editor requires the global npm root to be inside its home, but the probe placed the mise
prefix beside its isolated HOME. Moving the mise prefix under that HOME completed all three clean editor
phases (`f8a83bb`): Lazy restore in 16.080 s, Mason tool preparation in 84.143 s and Treesitter in 13.835 s.
The Pi/npm timing is from the previous focused run, not the editor rerun. The measurements show a nontrivial
eager cost but do not compare eager with first-use preparation or establish a basis for switching to lazy
installation.

## Decision

The maintainer selected the baseline on 2026-11-30. Track 8 remains evidence; the selected outcome requires
no further adaptation or rerun.

| Category | Outcome and rationale |
| --- | --- |
| Language runtimes | Retain NVM for Node.js and Arch packages for Python and Go. Replacing NVM would require migrating its consumers, and keeping both as managed defaults would not simplify provisioning. mise remains an optional user-managed tool for projects that benefit from it. |
| `aqua` CLIs | Do not adopt `aqua` in P11. The samples converged, but recipe-specific signatures or attestations were not independently demonstrated, and the results did not justify another managed update channel. Prefer Arch, then a reviewed recipe or verified official binary under D-014. |
| `go:` tools | Do not adopt the mise backend: Air passed, but provenance equivalent to `go install` was not demonstrated. Prefer Arch or reviewed exact-version `go install` for tools whose use P11 confirms. |
| Editor and Pi | Keep eager preparation and the delivered NVM Node.js. The timings show a cost but do not demonstrate a benefit from lazy installation. Preserve configure-time failure reporting and leave consumer migration out of P11. |

### PATH guidance

Prefer context-specific precedence over a global pacman-first or mise-first PATH:

- **Interactive projects:** if the user opts into mise, let the project's trusted declaration select it
  through interactive activation. A system binary that precedes a shim bypasses mise entirely; disabling shim
  fallback does not prevent that. Check executable identity as well as version when both installations exist.
- **Configure and managed consumers:** provision eagerly and keep editor and Pi preparation on the explicitly
  selected NVM Node.js line. Project tools may use a different runtime. A Node.js change does not move npm
  globals; reinstall and verify consumers in the new prefix before switching them. Any product migration
  requires a separate plan.
- **System and desktop defaults:** preserve pacman ownership and avoid globally prepended mise shims or
  implicit first-use installs for MirrorOS declarations. The patchelf control demonstrates coexistence for one
  pacman-owned binary, not a universal PATH guarantee. The [Omarchy manual](https://omarchy.org/manual/development-tools/#using-your-own-installation)
  describes the opposite trade-off: mise commands can win even for desktop-launched apps and trigger first-use
  installation instead of running the pacman copy.

### P11 classification by tool

Recheck Arch package names and availability in the reference VM or current Arch repositories during P11.
Where Arch is unavailable, apply D-014 rather than silently switching to mise.

| Tool | Mechanism | Provenance rule | Data to record |
| --- | --- | --- | --- |
| Python | Arch `python`; project environments are user-owned | Arch repository | Package/version |
| pip | Arch `python-pip` for Arch Python | Arch package; not a global installation into a managed runtime | Package/version and interpreter relationship |
| pipx | Arch `python-pipx` | Arch package; separately review any application installed through it | Package/version; application version and origin where applicable |
| uv | Arch `uv` | Arch package | Package/version |
| Go toolchain for Go tools | Delivered Arch `go` | Arch package | Package/version |
| Go editor tools (`gopls`, `goimports`) | External editor preparation; no new declaration | External Neovim tool list, DEC-006 | Governing editor source and resolved tool revision where available |
| Confirmed standalone Go tools (e.g. reload, code generation or checks) | Arch where available; otherwise review exact-version `go install` under D-014 | Reviewed upstream module, public Go proxy and checksum database; verify the built binary's module identity | Module and command path, version, `h1:` sum, Go version, and binary module metadata |
| Other inventoried Go tools | No delivery until daily use is confirmed in P11 | Apply the same rules to any tool confirmed for inclusion | Inclusion rationale; path, version, checksum and build metadata when delivered |
| Node.js v22 | Delivered NVM mechanism extended to a second line | Existing NVM source and Node.js release verification | Manager/release version, release origin and verification, selected runtime line |
| nvr | MirrorOS-reviewed PKGBUILD candidate for `neovim-remote`; confirm in P11 | D-014/Story 4.7 review of recipe, upstream source/content identity and Python dependencies; verify `pi-editor` use | Reviewed source URL/version/digest, dependency and recipe provenance, executable identity |
| patchelf | Arch `patchelf`, outside mise | pacman owns the selected binary | Package/version, executable ownership and PATH check |
| kubectl, helm, stern, skaffold, terraform, grpcurl | Arch first; otherwise a reviewed package recipe or verified official release under D-014 | Arch package or checked upstream artifact and published verification | Package/version or recipe, release version, URL, digest and applicable signature or attestation |
| mitmproxy | Arch package, outside mise | Arch repository; no additional service or trust configuration implied | Package/version and package-owned executable |
| HeidiSQL | MirrorOS PKGBUILD repackaging the official Qt6 `build-qt6-vX.tgz`, DEC-007 | D-014 and Story 4.7 recipe/binary review; verify upstream published SHA-256; no unchecked translation download | Release, asset URL, SHA-256, recipe and translation review, dependencies (`qt6pas`, `mariadb-clients`, `postgresql-libs`, `sqlite`, `freetds`) |

### ADR 0010 and editor/Pi boundary

[ADR 0010](0010-environment-configuration-mechanism-and-scope.md) is not superseded. A user's `mise.toml`
is native project configuration, not a central MirrorOS manifest. This decision grants no exception for a
MirrorOS-managed mise declaration, lockfile or Arch package pin. An exact version for a reviewed standalone
`go install` tool identifies upstream source; it is not an Arch package pin or a central manifest.

Keep configure ownership, eager preparation and postconditions. The
existing Node.js pin and `cfg_node_version`, editor preparation and Pi installation assume an NVM prefix. npm
globals are tied to individual Node.js versions; activation alone does not move Pi, its add-ons or the JSON
language server to another version. Consumer migration, including interactive and non-interactive activation,
needs its own plan; the external Neovim project continues to own its tool list.

## Consequences and trade-offs

The baseline avoids a second managed update channel but does not provide a unified per-project version selector.
Users who opt into mise own its installation, updates and project configuration.
Keeping preparation eager preserves configure-time failure reporting, without claiming any speed improvement.

## Replacement or reversal boundary

Revisit this policy through an ADR if the selected mechanism stops converging, cannot verify upstream content,
breaks activation or consumer upgrades, or per-project requirements can no longer be met with the selected
split. Do not silently switch backends, widen lazy installation, or replace pacman ownership to work around a
failed postcondition.

## Required validation

- In P11, confirm the Go tool list and nvr provenance; review HeidiSQL under Story 4.7 and record vendor facts
  against the reference VM or current Arch repositories. Run fresh and repeat configure with read-only
  postconditions, and verify recorded provenance, selected versions, executable ownership and relevant callers.
- For any later editor/Pi migration, prove activation without fallback and a working reinstall on Node.js
  version change, and measure completed preparation phases before proposing a lazy exception.

## References

- Story 4.6 P9 runtime and tool manager interview, DEC-001–DEC-011
- [Runtimes and CLIs routing interview](../technical-interviews/story-4-6-runtimes-clis_log.md), DEC-008–DEC-010
- [Architecture](../architecture.md)
- [Node.js provenance](../../capabilities/workflow/node/sources.md)
- [Editor provenance](../../capabilities/workflow/editor/sources.md)
- [Pi provenance](../../capabilities/workflow/pi/sources.md)

## Superseded by

`None`
