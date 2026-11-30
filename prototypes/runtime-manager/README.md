# Track 8 — Runtime and tool manager

## Question

Can Arch-packaged mise replace NVM for Node.js and manage language runtimes and selected user CLIs without
losing configure-time convergence, provenance, or reliable activation? Does measuring editor and Pi preparation
justify deferring any work until first use? The comparison baseline is Arch packages, NVM, and reviewed
PKGBUILDs or verified upstream binaries for tools outside Arch.

## Scenario

Use a disposable qcow2 overlay of the powered-off reference VM with a **distinct hostname**. Never run this
track on the fixed reference VM or the T14s. Use public upstreams without a VPN or private registry. Use
separate writable checkouts of the same revision on the overlay:

- **Migration:** the configured user, from a login session with its delivered NVM, Pi, and editor state intact.
- **Clean:** a new non-root user without editor, Pi, or runtime-manager state, from a login session.

## Design

1. As the configured user, run `./install --expect-host "$lab_host"` in an attended terminal. The only elevated
   install action is the Arch mise transaction. The package status records result, whether the package was added,
   and its Arch version. Do not retry over an incomplete transaction without reviewing the status.
2. From each user's checkout, run `./probe --expect-host "$lab_host" --scenario migration|clean`, substituting
   the respective scenario. The probe isolates HOME, XDG directories, mise settings and zsh startup. It retains
   the login PATH for comparison and enables `.nvmrc` for Node.js only. The isolated HOME, XDG directories,
   and `TMPDIR` use a private home-backed workspace rather than the guest tmpfs. It tests an eager install and repeat
   install, lock artifacts, tool execution, activation, missing-version behavior and the pacman PATH boundary.
   Node.js installation and execution use explicit declarations first; `.nvmrc` selection and lock convergence
   are separate checks. The patchelf check uses a project without a Node.js declaration. Compare the initial v24 project with projects selecting a different v24 patch and v22; test that npm globals
   need reinstalling and work after reinstall. A failed or blocked case still yields a row and makes the
   overall probe fail. Its case ID includes a fixed stage suffix; blocked means a prerequisite was not met.
3. In the clean scenario, time the three editor preparation commands against a temporary clone, before the
   standalone JSON language server case. The Pi case times the public pi-config clone, version selection,
   npm global and locked dependency installations, and their checks. The Pi add-on versions come from
   `workflow/pi`; Pi's version itself is resolved by the delivered selector. Neither user's live editor, Pi,
   NVM nor managed shell files are changed.
4. Read only `status.tsv` and `cases.tsv` under the ignored `evidence/prototypes/runtime-manager/<run>/` paths.
   Case rows contain the case ID, scenario, result, duration in milliseconds, allowlisted version tokens and
   the local `mise.lock` SHA-256 when a lock exists. A hash identifies a lockfile; it is not proof of its
   contents or of independent artifact verification. No raw output or lockfile is read back as evidence.
5. After the gate and explicit cleanup approval, run `./uninstall --expect-host "$lab_host" --confirm-reset`
   as the clean user first, then from the configured user's original checkout. This deletes the user's standard
   mise data, config, cache and state directories (including any pre-existing mise state on the overlay), as
   well as the home-backed workspace and any temporary directory left by the initial revisions. Only a cleanup
   checkout with the original record of adding mise removes the system package. When snapshots differ, preserve
   the original package status for cleanup with the latest script. Check each cleanup status; the maintainer then
   discards the overlay.

Evaluate convergence, provenance, activation and Node.js consumers per DEC-005. A category that misses a
criterion goes to the maintainer for a bounded adaptation and rerun, partial acceptance, or the baseline.
Stop and reopen the interview if adaptation would change DEC-001–DEC-004. No product deployment, P10 CLIs,
tailscale, AUR builds or global lazy declarations are in scope.

## Results

Track 8 used one disposable overlay and Arch mise `2026.11.14-1`. An initial run (`afe6f35`) conflated
prerequisite failures with caller and consumer failures, and used an incomplete aqua identifier for kubectl.
The corrected revision (`c8247bb`) reran both scenarios from separate login shells with fresh isolated state
and without reinstalling mise. Neither run establishes that mise is intrinsically unsuitable.

### Focused clean editor rerun (`f8a83bb`)

After moving mise data under the isolated HOME, the clean editor rerun passed all six checks using fresh
state: explicit Node.js v24 and v22 installs, editor checkout and all three preparation commands. The
editor repository and its home ownership check were not changed. AC-3 is covered by completed timings
from the two clean focused reruns; Pi/npm was not rerun after the directory layout change.

| Phase | Completed elapsed time | Revision |
| --- | ---: | --- |
| Lazy restore | 16,080 ms | `f8a83bb` |
| Mason tools (including the editor's JSON server preparation) | 84,143 ms | `f8a83bb` |
| Treesitter parsers | 13,835 ms | `f8a83bb` |
| Pi/npm preparation | 80,254 ms | `183d7d2` |

These are observed eager phase durations, not a paired eager versus first-use comparison.

### Focused consumer and editor rerun (`183d7d2`)

A focused copy of the corrected probe ran sequentially on the same overlay with new isolated state. It
retained the two Node.js installs as prerequisites and reran only the npm consumers, version changes and
clean editor preparation. Migration passed all six checks; clean passed nine of ten. The full matrix below
remains the evidence for cases not repeated here.

| Case | Migration | Clean | Observation |
| --- | --- | --- | --- |
| Explicit Node.js v24 | Pass (5,027 ms) | Pass (4,876 ms) | v24.22.2 |
| Explicit Node.js v22 | Pass (6,557 ms) | Pass (3,060 ms) | v22.23.5 |
| Pi/npm preparation | Pass (97,787 ms) | Pass (80,254 ms) | Pi 1.6.0; includes clone, selection, install and checks |
| JSON language server | Pass (10,780 ms) | Pass (4,389 ms) | 4.10.0; initialization verified |
| Switch to another v24 patch | Pass (77,841 ms) | Pass (84,427 ms) | v24.22.3; both consumers reinstalled and ran |
| Switch to v22 | Pass (98,743 ms) | Pass (53,652 ms) | v22.23.5; both consumers reinstalled and ran |
| Editor checkout | Not applicable | Pass (1,197 ms) | Checkout only |
| Lazy restore | Not applicable | Pass (15,507 ms) | Completed |
| Mason tools | Not applicable | Fail (182 ms) | Time to failure; no completed preparation time |
| Treesitter parsers | Not applicable | Pass (14,017 ms) | Completed |

Lock checks were not repeated; the focused run emitted no digests. The separate npm configuration files
resolved the recorded consumer failures. Mason still failed after that correction, so its cause is not
established. A headless Neovim check with the clean scenario's editor environment resolved both `node`
and `npm` with `exepath()` inside the expected mise prefix, loaded `mason` and `config.prepare_tools`, and
found the preparation entry point. Running the entry point separately in the same isolated workspace then
reproduced exit status 1 after 274 ms. Instrumentation observed a successful `npm root` call before Neovim
exited; it did not observe an `npm install` call. The editor's `prepare_tools.lua` at revision
`aa614e4f54d4767952463f4b6d4cac0105f8684a` requires the global npm root to be inside the home returned by
Neovim's libuv. In the same environment, libuv's home matched `HOME`, and `npm root --global` returned a
writable directory inside the mise prefix but outside that home. The probe put HOME and the mise data
in sibling directories, so the editor rejected the layout before starting Mason package preparation.
The clean editor rerun above completed Mason after correcting this layout.

### Isolated install run (`ef35b12`)

Both scenarios ran sequentially on home-backed storage. `mise install` used an allowlisted environment;
activation retained the scenario context. Aqua executable checks used canonical containment in the mise prefix.
Migration recorded 16 passes and 6 failures; clean recorded 18 passes and 7 failures. No case was blocked.

| Case | Migration | Clean | Observed version or limitation |
| --- | --- | --- | --- |
| Delivered NVM baseline | Pass | Not applicable | Node.js v24.22.0 |
| Node.js v24 and v22, explicit install, `.nvmrc`, and lock convergence | Pass (six checks) | Pass (six checks) | v24.22.2 and v22.23.5 |
| Python with uv | Pass | Pass | Python 3.15.2, uv 0.13.10 |
| Core Go versus Arch Go | Fail at version metadata | Fail at version metadata | Core Go 1.27.4; no valid Arch version recorded |
| aqua kubectl | Pass | Pass | 1.37.3 |
| aqua Terraform | Pass | Pass | 1.17.2 |
| aqua grpcurl | Pass | Pass | 1.9.4 |
| `go:` Air | Pass | Pass | 1.67.4 |
| Pi/npm on mise Node.js | Fail at npm global install (1,396 ms) | Fail at npm global install (1,258 ms) | No completed preparation time |
| JSON language server | Fail at npm global install | Fail at npm global install | Initialization not reached |
| Node.js switch to another v24 patch | Fail at npm global reinstall | Fail at npm global reinstall | v24.22.3 selected and executed |
| Node.js switch to v22 | Fail at npm global reinstall | Fail at npm global reinstall | v22.23.5 selected and executed |
| Interactive, shim, configure and missing-version behavior | Pass (four checks) | Pass (four checks) | Interactive zsh, non-interactive shim and explicit execution; missing version rejected |
| pacman-owned patchelf | Fail at PATH lookup | Fail at PATH lookup | Shadowing not established |
| Editor checkout | Not applicable | Pass (1,186 ms) | Checkout only |
| Lazy restore | Not applicable | Pass (18,761 ms) | Completed |
| Mason tools | Not applicable | Fail (1,029 ms) | Time to failure |
| Treesitter parsers | Not applicable | Pass (14,019 ms) | Completed |

Both scenarios reported identical lockfile digests for the following projects. Consumer checks that shared a
Node.js project reported its existing digest, not independent npm provenance.

| Project | SHA-256 |
| --- | --- |
| Node.js v24 | `eb8e6d80afc5aef1425e28e93d3b6735bebbd5603f2f1ccbadae32ca929ca10a` |
| Node.js v22 | `cffb636bb7385597d7b980c5b7e3ed2bdae9e0fae0b1fcfbcca203f38dc08f95` |
| Python with uv | `f6589354c6decef16b639d2ebc59f6813dbd407fbe6b060361e5d3a267d3e0ca` |
| Core Go versus Arch Go | `25ecfea9fffbb633f94f255df34b5ff1d9b7cbe189c6d7cef65903bb1e43f5c9` |
| kubectl | `ab76efad1bd0a9d6d51a09896a19460536b17bb240eeb05290b97b6925e0a9f8` |
| Terraform | `9617136d3bc7ab7ee4aa725199d206acaf57ad3692900c5dde02a82c805d2353` |
| grpcurl | `2e6bc316d8f7f7b5a6fb54adb54d6b4f8db25f2540461d25b83d3e3c64d0fb87` |
| Air | `690d3d3cdf3e902093c60127747522e0062e63ece578694679681beefce0e95c` |

The aqua checks passed installation, execution, repeat installation and HTTPS URL/checksum presence in the
lockfile; the TSV does not independently establish recipe-specific signature or attestation verification.
AC-3 remains incomplete because Mason and Pi/npm did not finish.

### Focused Go and patchelf controls

In both scenarios pacman owned `/usr/bin/go`, and explicit `mise exec` selected core Go 1.27.4. A clean
check of the Arch executable confirmed both `go env GOVERSION` and `go version` exited successfully and
contained version 1.27.4 with an `X:` experiment marker. The Arch package was `2:1.27.4-1`. The probe's
strict version-token check rejected that output; it did not demonstrate a failure to run Arch Go. A focused
read-only rerun with the corrected parser passed in both scenarios and confirmed that `mise exec` selected
the executable inside the core Go prefix, independently of the pacman-owned executable.

Initially, `pacman -Q patchelf` found no package and neither caller resolved the executable. With the
maintainer's approval, an attended overlay-only pacman transaction added `patchelf` (`0.19.3-1`) and recorded
its ownership for cleanup separately from mise. In both users' login contexts, the baseline shell and
`mise exec` from a project with an installed mise Node.js runtime selected `/usr/bin/patchelf`. Pacman owned
that binary, and both invocations reported version `0.19.3`. No ELF file was modified. See the cleanup
outcome below.

### Overlay disposal

An older guest copy of `uninstall` omitted the home-backed workspace and reported a false `clean` in the
clean scenario. The current script reached that workspace but failed on read-only Go module-cache directories.
Neither complete per-user cleanup nor package removal was verified. With maintainer approval, the disposable
QEMU guest was stopped through its monitor after normal shutdown did not complete, and its overlay was deleted.
The backing image was open read-only; its identity, size and modification metadata were unchanged. The fixed
reference VM and T14s were not targets. Overlay disposal does not satisfy the uninstall portion of AC-6.

### Targeted npm configuration control

Using mise Node.js v24.22.2 and a fresh temporary npm prefix, installing
`vscode-langservers-extracted@4.10.0` failed with a configuration overlap when both npm configuration
variables pointed to `/dev/null`. This occurred with both the login-derived and sanitized environments.
With two distinct empty files in the sanitized environment, installation succeeded and the expected package
version and executable were present. The control did not start the language server or exercise Pi, Mason,
or reinstalls after Node.js changes; those cases require a rerun with the corrected configuration.

### Earlier home-backed run (`ac43d93`)

Both scenarios completed: migration recorded 3 passes, 7 failures and 12 blocked checks; clean recorded
3 passes, 7 failures and 15 blocked checks. The table groups rows only when their outcomes match.

| Case | Migration | Clean | Observed version or limitation |
| --- | --- | --- | --- |
| Delivered NVM baseline | Pass | Not applicable | Node.js v24.22.0 |
| Explicit mise Node.js v24 | Fail at install | Fail at install | The separate minimal Node.js control passed |
| Explicit mise Node.js v22 | Fail at install | Fail at install | No working prefix demonstrated |
| `.nvmrc` selection, v24 and v22 | Blocked (two checks) | Blocked (two checks) | Requires the respective runtime |
| Node.js lock and convergence, v24 and v22 | Blocked (two checks) | Blocked (two checks) | Requires the respective runtime |
| Python core with uv | Pass (35,385 ms) | Pass (35,275 ms) | Python 3.15.2, uv 0.13.10 |
| Go core versus Arch Go | Fail at version metadata | Fail at version metadata | Core Go 1.27.4; no valid Arch version recorded |
| aqua kubectl | Fail at executable path | Fail at executable path | Resolved 1.37.3; install returned success before the path check |
| aqua terraform | Fail at executable path | Fail at executable path | Resolved 1.17.2; install returned success before the path check |
| aqua grpcurl | Fail at executable path | Fail at executable path | Resolved 1.9.4; install returned success before the path check |
| `go:` Air | Pass (61,004 ms) | Pass (61,007 ms) | Air 1.67.4 |
| Pi/npm on mise Node.js | Blocked | Blocked | No completed preparation measured |
| JSON language server on mise Node.js | Blocked | Blocked | Requires Node.js v24 |
| Node.js changes (v24 patch and v22) | Blocked (two checks) | Blocked (two checks) | Requires a working starting runtime |
| Interactive, shim, configure and missing-version activation | Blocked (four checks) | Blocked (four checks) | Requires an installed Node.js runtime |
| pacman-owned patchelf on PATH | Fail at PATH lookup | Fail at PATH lookup | Independent of the Node.js project |
| Editor checkout | Not applicable | Pass (1,564 ms) | Checkout only |
| Lazy restore, Mason tools and Treesitter parsers | Not applicable | Blocked (three checks) | No preparation commands timed |

Both scenarios emitted identical digests for the following cases; no other digest was reported:

| Case | SHA-256 |
| --- | --- |
| Python with uv | `f6589354c6decef16b639d2ebc59f6813dbd407fbe6b060361e5d3a267d3e0ca` |
| Go core versus Arch Go | `25ecfea9fffbb633f94f255df34b5ff1d9b7cbe189c6d7cef65903bb1e43f5c9` |
| `go:` Air | `690d3d3cdf3e902093c60127747522e0062e63ece578694679681beefce0e95c` |

The successful Python/uv and Air checks are useful evidence of repeatable use in both scenarios. The aqua
path assertion requires an exact `<mise prefix>/bin/<tool>` match; a failed match does not prove the CLI is
unusable, and convergence and artifact checks were not reached. The minimal and full Node.js tests differed
in both version selection and mise settings, so the remaining installation failure is not isolated. AC-3
remains unverified: checkout time is not editor preparation time, and Pi/npm did not run.

### Targeted non-interactive controls

- Node.js v24.22.0 installed and ran from non-interactive Bash with an explicit tool argument and, separately,
  from a project declaration. It also passed with XDG isolation, disabled auto-install and system fallback,
  the probe's mise isolation settings, and finally lockfile generation enabled. Each variant used fresh
  home-backed state and explicit trust. An earlier concurrent attempt hit the 25-second timeout in every
  variant, including the baseline; it does not distinguish configuration effects. The sequential control did
  not exercise `.nvmrc` or interactive activation.
- A separate sequential comparison tested the fixed v24.22.0 and the dynamically resolved v24.22.2 and
  v22.23.5 with the same mise settings. All installed and ran from `mise.toml` both with explicit trust and
  with the probe's trusted-path setting alone. Neither version selection nor explicit trust reproduced the
  full-run install failure in these controls. They used a sanitized environment and ran sequentially.
- A focused sequential run used the probe's original login-shell setup and dynamic release selection, but
  stopped after explicit Node.js installs. Both v24 and v22 again failed at install in both scenarios. The
  error did not match a diagnostic category. Concurrent scenario execution is not required to reproduce
  this failure.
- Changing only the install invocation in that focused control to an allowlisted environment with a fixed
  system PATH made both Node.js installs pass in both scenarios. The unchanged follow-up checks selected
  and executed v24.22.2 and v22.23.5 from their mise prefixes. This points to the install environment,
  including PATH, but does not identify an individual variable or executable. It does not validate activation,
  Node.js consumers or the rest of the matrix.
- In the clean scenario's existing aqua projects, kubectl, Terraform and grpcurl all ran via `mise exec` in a
  non-interactive shell. Each resolved to a real executable inside its mise prefix, but not to the exact
  `<mise prefix>/bin/<tool>` path assumed by the probe. Repeat-install and artifact checks remain unverified.

### Diagnostic rerun on tmpfs

Migration recorded 1 pass, 9 failures and 12 blocked cases; clean recorded 1 pass, 9 failures and 15 blocked
cases. Both probes completed. There were no lockfile digests in this run.

| Case | Migration | Clean | Evidence |
| --- | --- | --- | --- |
| Delivered NVM baseline | Pass | Not applicable | Node.js v24.22.0 |
| Explicit Node.js v24 | Fail at install | Fail at install | No working prefix demonstrated |
| Explicit Node.js v22 | Fail at install | Fail at install | No working prefix demonstrated |
| `.nvmrc` selection, v24 and v22 | Blocked (two checks) | Blocked (two checks) | Requires the respective runtime |
| Node.js lock and convergence, v24 and v22 | Blocked (two checks) | Blocked (two checks) | Requires the respective runtime |
| Python core with uv | Fail at install | Fail at install | Neither component was isolated by this combined check |
| Go core versus Arch Go | Fail at install | Fail at install | No comparison reached |
| aqua kubectl | Fail at install | Fail at install | Corrected identifier resolves version 1.37.3 |
| aqua terraform | Fail at install | Fail at install | Resolved version 1.17.2 |
| aqua grpcurl | Fail at install | Fail at install | Resolved version 1.9.4 |
| `go:` Air | Fail at install | Fail at install | No binary comparison reached |
| Pi/npm on mise Node.js | Blocked | Blocked | Requires Node.js v24; no preparation time measured |
| JSON language server on mise Node.js | Blocked | Blocked | Requires Node.js v24 |
| Node.js changes (v24 patch and v22) | Blocked (two checks) | Blocked (two checks) | Requires a working starting runtime |
| Interactive, shim, configure and missing-version activation | Blocked (four checks) | Blocked (four checks) | Requires an installed Node.js runtime |
| pacman-owned patchelf on PATH | Fail at PATH lookup | Fail at PATH lookup | No Node.js declaration in the test project |
| Editor checkout | Not applicable | Pass, 1162 ms | Checkout only |
| Lazy restore, Mason tools and Treesitter parsers | Not applicable | Blocked (three checks) | No preparation commands timed |

The common `install` stage is a narrower observation, not a diagnosis. The probe still uses the same shared
isolated mise settings for all installers. The evidence does not distinguish a shared configuration or environment
problem from download or backend failures. The independent patchelf failure does not establish PATH shadowing.
AC-3 remains unverified.

### Minimal Node.js control

An explicit Node.js v24.22.0 install with a fresh HOME and without the probe's additional mise settings
failed with a no-space error. The control and both probes put their work under the guest's `/tmp` tmpfs,
which had about 18 MiB available when checked; the guest home filesystem had about 14 GiB available.
The same minimal control installed and executed Node.js v24.22.0 after moving its HOME and TMPDIR to
home-backed storage. This isolates a storage constraint for the minimal invocation, but does not explain every
failure. The home-backed run above records the completed scenarios from revision `ac43d93`.

### Initial run (diagnostic history)

The table below documents why the probe was revised; it is not the basis for an adoption decision. Versions
on failed rows do not establish a working installation.

| Case | Migration: result, elapsed ms | Clean: result, elapsed ms | Reported versions |
| --- | --- | --- | --- |
| Delivered NVM baseline | Pass, 87 | Not applicable | Migration Node.js v24.22.0 |
| Node.js v24 via `.nvmrc` | Fail, 2271 | Fail, 2527 | — |
| Node.js v22 via `.nvmrc` | Fail, 2280 | Fail, 2394 | — |
| Python core with uv | Pass, 9081 | Fail, 5384 | Migration Python 3.15.2, uv 0.13.10 |
| Go core versus Arch Go | Fail, 4514 | Fail, 2412 | Migration core Go 1.27.4 only |
| aqua kubectl | Fail, 15 | Fail, 16 | — |
| aqua terraform | Fail, 2191 | Fail, 1449 | Terraform 1.17.2 in both |
| aqua grpcurl | Fail, 1456 | Fail, 1602 | grpcurl 1.9.4 in both |
| `go:` Air | Pass, 23550 | Fail, 1374 | Migration Air 1.67.4 |
| Pi/npm on mise Node.js | Fail, 16 | Fail, 16 | — |
| JSON language server on mise Node.js | Fail, 16 | Fail, 16 | — |
| Node.js change to another v24 patch | Fail, 1265 | Fail, 495 | — |
| Node.js change to v22 | Fail, 190 | Fail, 639 | — |
| Interactive zsh activation | Fail, 16 | Fail, 28 | — |
| Non-interactive shim | Fail, 175 | Fail, 142 | — |
| Configure-like explicit `mise exec` | Fail, 17 | Fail, 16 | — |
| Configure-like missing version | Fail, 19 | Fail, 16 | — |
| pacman-owned patchelf on PATH | Fail, 218 | Fail, 132 | — |
| Editor checkout | Not applicable | Pass, 1089 | — |
| Lazy restore | Not applicable | Fail, 16 | — |
| Mason tools | Not applicable | Fail, 17 | — |
| Treesitter parsers | Not applicable | Fail, 15 | — |

#### Initial lockfile digests

| Case | Scenario | SHA-256 |
| --- | --- | --- |
| Python with uv | Migration | `f6589354c6decef16b639d2ebc59f6813dbd407fbe6b060361e5d3a267d3e0ca` |
| Go core versus Arch Go | Migration | `25ecfea9fffbb633f94f255df34b5ff1d9b7cbe189c6d7cef65903bb1e43f5c9` |
| aqua terraform | Migration | `9617136d3bc7ab7ee4aa725199d206acaf57ad3692900c5dde02a82c805d2353` |
| aqua grpcurl | Both | `2e6bc316d8f7f7b5a6fb54adb54d6b4f8db25f2540461d25b83d3e3c64d0fb87` |
| `go:` Air | Migration | `690d3d3cdf3e902093c60127747522e0062e63ece57869467981beefce0e95c` |

No digest was reported for any other row. A digest on a failed row does not demonstrate that convergence,
artifact verification, or execution passed. The probe does not expose which assertion failed or independently
report signatures or SLSA attestations.

#### Initial timing and interpretation limits

The clean editor checkout succeeded, but the Lazy, Mason, Treesitter and Pi/npm entries are elapsed times to
failure, not setup durations. AC-3 is not satisfied by this run. Each of those phases needs a usable mise Node.js
prefix; the allowlisted output does not show that the preparation commands were reached. No comparison of eager
and first-use latency can be made from these measurements.

Several activation and consumer checks also require the Node.js prefix. These failed rows establish neither
shim fallback behavior nor a working npm-global reinstall path. The patchelf case failed to confirm the PATH
boundary, but does not establish that mise shadowed the binary. The non-interactive case was run by the probe
from a remote login shell, not a graphical launcher. No private upstreams or raw output were used for this report.
