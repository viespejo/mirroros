# Story 4.6 P7 — Network-aware precheck and final qualification: decision log

Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-003, D-011, D-030, D-033, D-034, D-039, D-040.

## DEC-001
- **Question**: Where does the network check live in configure (Q16)?
- **Context/Nuances**: `cfg_validate` is the only pre-mutation phase and already knows whether packages are
  missing (a pacman transaction will download). `cfg_repository_sync` always runs `git ls-remote` when no
  commit is cached, in `workflow/editor` (13/40) and `workflow/pi` (15/40), so an offline rerun of a configured
  system already fails today, after 12 idempotent steps, with only the raw Git error. Other downloads (npm,
  NVM/Node.js, gcloud, Claude, agy, checksummed binaries) depend on caches or installed state; predicting them
  in validation would duplicate step logic. Reduced AC-4 requires failing *at the step* with an actionable
  message naming the repository, so a validation precheck cannot replace the step message. Options: (A)
  conditional validation precheck plus step message; (B) step message only; (C) unconditional fixed endpoint
  probe; (D) offline-tolerant reruns (changes the selected-tip postcondition, conflicts with D-003).
- **User Response**: Accepted option A.
- **Decision**: Option A. Validation checks reachability before any mutation, only for fetches known to happen:
  external repository remotes (always resolved) and, tentatively, the Arch mirror when packages are missing.
  `cfg_repository_sync` additionally gains the AC-4 actionable message for an unreachable remote at the step,
  covering failures after validation. The precheck mechanism and the Arch mirror scope are open (TODO-001,
  TODO-002).
- **Status**: Accepted

## TODO-001
- **Question**: How does validation learn the external repositories and does it reuse the `CFG_REPOSITORIES`
  selected-commit cache?
- **Status**: Pending

## TODO-002
- **Question**: Is Arch mirror reachability (when packages are missing) in the precheck scope?
- **Status**: Pending

## DEC-002
- **Question**: Where does validation get the list of external repositories (TODO-001, first part)?
- **Context/Nuances**: Repository arguments exist only in `workflow/editor/apply` and `workflow/pi/apply`;
  `cfg_repository_sync` already hardcodes a closed allowlist (`nvim|pi-config`, public GitHub remotes,
  `master`, `code/...`). The installer `pacstrap` set (`install/plan/policy.json`) and the live image lack `git`,
  which arrives later with `workflow/node`, so validation cannot run `git ls-remote` on a fresh target; `curl` is
  expected in both contexts as a `pacman` dependency (to confirm on the reference VM). Options: (A) shared
  declaration in `capabilities/lib/repositories.sh`; (B) per-step `repositories` file; (C) list duplicated in
  `validate.sh`; (D) generic `github.com` probe.
- **User Response**: Accepted option A.
- **Decision**: One shared declaration array in `capabilities/lib/repositories.sh` (`name remote branch relative
  step`) replaces the hardcoded allowlist. Validation probes entries whose step is in `CFG_STEPS`;
  `cfg_repository_sync` requires its arguments to match one entry exactly. No new file type, no change to the
  `operations/configure` step checks, no ADR (within ADR 0010).
- **Status**: Accepted

## TODO-001 (narrowed by DEC-002)
- **Question**: Which probe tool does validation use (curl against the smart-HTTP endpoint, or git when present),
  and does it seed the `CFG_REPOSITORIES` selected-commit cache?
- **Status**: Pending

## DEC-003
- **Question**: Which probe tool does validation use, and does it seed the `CFG_REPOSITORIES` cache (TODO-001)?
- **Context/Nuances**: `git` is absent on a fresh target during validation; `curl` is expected in the live image,
  target and running system as a `pacman` dependency (to confirm on the reference VM). Steps already use
  `curl --fail --proto '=https' --tlsv1.2 --connect-timeout 20`. Git smart HTTP queries
  `<remote>.git/info/refs?service=git-upload-pack`; GitHub answers 200 for a public repository and 401 for a
  missing or private one, so one GET separates network/DNS failure, inaccessible repository and success. Seeding
  the cache would need a pkt-line parser in Bash and move commit selection out of the step. Options: (A) curl
  probe without cache seeding; (B) curl probe that seeds the cache; (C) git when present, curl otherwise.
- **User Response**: Accepted option A.
- **Decision**: Validation sends one HTTPS GET with curl to `info/refs` for each declared repository, with short
  timeouts (connect 10 s, total 30 s), from the host side (the live medium in target context, the system itself
  in running context). A failure is a validation problem naming the repository and separating "network/DNS
  unreachable" from "repository inaccessible (HTTP N)". The step keeps resolving with `git ls-remote`; the cache
  is not seeded. The extra request and the small race are accepted; the AC-4 step message covers later failures.
  Proxy inheritance follows the existing `curl` usage (implementation detail).
- **Status**: Accepted

## TODO-001 — Resolved by DEC-002 and DEC-003

## DEC-004
- **Question**: Does the precheck also probe the Arch mirror when packages are missing (TODO-002)?
- **Context/Nuances**: Validation knows whether packages are missing. Both declared repositories are always in
  `CFG_STEPS`, so the DEC-003 probe runs on every run and already detects a fully offline system before
  mutation. pacman fails over across mirrorlist `Server` entries; a single-mirror probe can false-fail and a
  full probe duplicates pacman logic (`Include`, `$repo`, `$arch`). On a fresh install, `pacstrap` used the same
  mirrors minutes earlier. AC-4 covers external checkouts only. Options: (A) no mirror probe; (B) probe the
  first `Server`; (C) probe mirrors until one answers.
- **User Response**: Accepted option A.
- **Decision**: No mirror probe. Full loss of network is caught by the repository probes; a mirror-specific
  failure keeps the current pacman behavior at the package step. The configure procedure documents that the
  precheck does not guarantee mirror reachability.
- **Status**: Accepted

## TODO-002 — Resolved by DEC-004

## DEC-005
- **Question**: What is the AC-4 unreachable-remote message in `cfg_repository_sync`, and which exit status does
  it use?
- **Context/Nuances**: Network operations inside the user script are `git ls-remote --exit-code` (when no commit is
  cached) and `git fetch` (existing clone and new-clone staging); under `set -e` a failure yields only the raw
  Git error and "Command failed (child status N)". The existing `fail()` exits 4 with local-conflict wording.
  Step output goes to `configure.log`; the terminal shows only the `cfg_finish` line ("review configure.log …
  Next action: rerun"), the same pattern P1 accepted for local conflicts. `ls-remote --exit-code` returns 2 when
  the branch is missing. Options: (A) `remote_fail` helper with exit 5, message in the log, `cfg_finish`
  unchanged; (B) reuse `fail()` with exit 4; (C) also surface the message on the terminal.
- **User Response**: Accepted option A.
- **Decision**: A `remote_fail` helper wraps `ls-remote` and both `fetch` calls and logs
  `<name>: cannot obtain <remote> (branch <branch>); check network access to the remote, then rerun sudo
  operations/configure.`; `ls-remote` status 2 logs `<name>: branch <branch> was not found on <remote>; …`; a
  new-clone fetch failure adds that the announced staging directory is retained and may be removed. It exits 5
  (inherited "step command failed"), keeping 4 for local conflicts and adding no status (D-003). `cfg_finish`
  and the terminal line are unchanged; the actionable message lives in `configure.log`.
- **Status**: Accepted

## DEC-006
- **Question**: What automated repository evidence is sufficient for Story 4.6 closure?
- **Context/Nuances**: The repository has 114 Bats files and 112 Node test files.
  `docs/procedures/repository-validation.md` defines the repository gate (static checks, Bats, Gitleaks negative
  control, acceptance secret scans); several records leave the clean-clone gate pending. P4 did not run full
  repository or clean-clone validation; P11 and P12 narrowed verification; P12 observed an unclassified failure
  in `tests/capabilities/mechanism.contract.bats` ("signals yield normalized outcomes identify the step and allow
  a full rerun"), the `cfg_execute` fail-fast/signal contract P7 touches indirectly. Options: (A) full gate on
  the final commit from a clean clone; (B) full suites in the working tree; (C) targeted rechecks only.
- **User Response**: Accepted option A.
- **Decision**: Run the full repository gate on the final commit from a clean clone: the whole
  `docs/procedures/repository-validation.md` procedure, the full Bats suite (`bats -r tests`) and the full Node
  suite (`node --test` over every `*.test.mjs`). The signal-normalization failure must be classified before
  closure: fixed if it is a regression, documented with evidence if it is flaky or a baseline failure. Evidence
  goes to ignored `evidence/repository-validation/<UTC>/`. Long runs may run in the background (execution
  concern, not scope).
- **Status**: Accepted

## DEC-007
- **Question**: Which snapshot-accepted or attended checkpoints are replayed during final qualification?
- **Context/Nuances**: The D-034 sequence (clean build of the final commit, fresh installation that runs target
  configure, running configure) closes the P11 non-fresh gap and lets P12 non-network postconditions (package
  installed, service inactive and disabled, polkit rule present) be checked without connecting. Attended
  checkpoints (P12 VPN coexistence, peer, panel, exit node; P11 HeidiSQL/MariaDB and GKE authentication; P10
  authenticated private registry; P5 gcr passphrase) need credentials or external actions (D-008), were approved
  by the maintainer, and replaying P12 requires connecting Tailscale, which is out of scope. Options: (A) replay
  none; (B) replay credential-free attended checks; (C) replay all.
- **User Response**: Accepted option A.
- **Decision**: No attended checkpoint is replayed. Final qualification covers the clean build, fresh
  installation and configure, the P5 mounted-target check, an unchanged rerun, a non-interactive smoke of the
  declared tools (start with intended configuration: `--version`/`--help`, socket or service postconditions),
  and the P7 precheck checks. The P10, P11 and P12 snapshot approvals stand and are cited at closure.
- **Status**: Accepted

## DEC-008
- **Question**: How is the deferred P5 mounted installer-target check ("delivery and unchanged rerun") executed?
- **Context/Nuances**: The engine runs `operations/configure --target-root /run/mirroros/target --user <user>` once
  after base postconditions, keeps `<target>/var/log/mirroros/configure/<run-id>/configure-run.tsv` with per-step
  status, then unmounts the target. `docs/procedures/install.md` states the assistant never remounts the target
  or retries configure from the live medium; product reruns use `sudo mirroros-configure` on the booted system.
  `qualify-install` already mounts the target read-only after installation for observations.
  `tests/capabilities/target.contract.bats` ("the forty-step configuration converges in the target and reruns
  without transactions") covers target-context idempotence with doubles and is part of the DEC-006 full suite.
  Options: (A) delivery from the engine run, rerun on the running system; (B) manual remount from the live shell
  and a second `--target-root` run (manual Btrfs/ESP mounting, risk of writing into the wrong subvolume); (C) a
  second full installation.
- **User Response**: Accepted option A.
- **Decision**: Delivery is proven by the real engine run: outcome `installed`/`0`, and `workflow/git` and
  `workflow/ssh` `changed` with postcondition `passed` in the target `configure-run.tsv`, plus a read-only
  inspection of the P5 artifacts in the target (managed Git defaults,
  `environment.d/60-mirroros-ssh-agent.conf`, the gcr `sockets.target.wants` link, no unit started). The
  unchanged rerun is covered by the first-boot running rerun (DEC-007) and the target contract test in the full
  suite. Closure records that a target-context rerun is not a product path; the ledger row becomes "passed
  (delivery on the engine run; rerun on the running system and target contract)".
- **Status**: Accepted

## DEC-009
- **Question**: How are the precheck and the AC-4 step message verified?
- **Context/Nuances**: Contracts can use `curl` and `git` doubles in `tests/capabilities/mechanism.contract.bats`
  and `tests/capabilities/target.contract.bats`. On the reference VM, a full network loss is easy to provoke
  before a run; a failure between validation and the step is not, without a temporary firewall rule.
- **User Response**: Accepted the proposed set (step failure not provoked on the VM).
- **Decision**: Contracts: (1) curl network/DNS failure gives validation outcome 2 naming the repository as
  network/DNS unreachable, with no step, no transaction and the usual validation-failure evidence; (2) HTTP
  401/404 gives "repository inaccessible (HTTP N)"; (3) a repository whose step is not in `CFG_STEPS` is not
  probed; (4) `cfg_repository_sync` arguments outside the declaration exit 6; (5) `ls-remote` or `fetch` failure
  after a passing validation exits 5 with the DEC-005 message in `configure.log`, including the missing-branch
  wording and the retained-staging note; (6) in target context the probe runs on the host side, not through
  `cfg_exec`. Reference VM, after the DEC-007 unchanged rerun: (7) with guest networking off
  (`nmcli networking off`), `sudo mirroros-configure` fails in validation naming both repositories without
  running any step; (8) with networking restored, a rerun is unchanged; (9) confirm `curl` in the live image and
  the target (DEC-003). The step-level message is covered only by contract (5).
- **Status**: Accepted

## DEC-010
- **Question**: One plan or two (delivery and final qualification)?
- **Context/Nuances**: Qualification must run on the commit that includes the precheck, so both blocks are
  strictly sequential; D-034 assigns final qualification to P7 as one plan; a split adds a hub row without
  closing anything earlier.
- **User Response**: Accepted option A.
- **Decision**: One plan with sequential tasks: (1) shared declaration and validation precheck with contracts;
  (2) `remote_fail` in `cfg_repository_sync` with contracts; (3) documentation; (4) final commit and full
  repository gate from a clean clone, including the signal-test classification; (5) reference-VM checkpoint
  (build, installation, P5 checks, rerun, smoke, offline precheck) with maintainer approval; (6) hub and story
  closure. A large regression found by the signal-test classification is handled as a deviation decided then.
- **Status**: Accepted

## DEC-011
- **Question**: What is the documentation and hub scope of P7?
- **Context/Nuances**: AC-4 in `docs/epics.md` is implemented as written; `docs/mvp-scope.md` already lists the
  precheck in scope. `docs/procedures/configure.md` states network needs only for missing packages and specific
  steps; `capabilities/README.md` describes `cfg_repository_sync` and its allowlist consumers.
- **User Response**: Accepted the proposed scope.
- **Decision**: Update `docs/procedures/configure.md` (*Prerequisites and inputs*: every run needs HTTPS access to
  the declared external repositories, checked in validation, by the live medium in target context, with no
  guarantee for Arch mirrors or other downloads; *Validation and package safety*: the new validation problems;
  *Normalized outcomes and recovery*: unreachable remote at the step is outcome 5 with the named repository, next
  step and retained staging, no new table row) and `capabilities/README.md` (*External repository
  synchronization*: shared declaration, validation probe, `remote_fail`). No changes to `docs/epics.md`,
  `docs/mvp-scope.md`, apply prerequisite headers (adjacent code), `sources.md` or ADRs. Hub at start: P7 board
  row and changelog. Hub at closure: board row Done with the plan file; no new cross-plan decision (P7 decisions
  stay in this log); §4 AC-4 gap resolved and P12 validation fact addressed; §5 Q16 resolved; §7 final
  qualification and P5 mounted-target rows (DEC-008); §8 residual precheck limit; §1 story closed; §10 changelog.
- **Status**: Accepted

## DEC-012
- **Question**: What is the concrete final qualification route?
- **Context/Nuances**: Builds normally run on the host; the P8 build on the persistent MirrorOS VM only qualified
  the rootless builder (D-030). "Reference VM" in D-034 therefore means installation and configure in VMs
  launched from the host. `vm/reference/qualify-install` runs a real installation on a disposable 32 GiB disk,
  boots the disk alone for a tty2 login, retains engine evidence (including the target `configure-run.tsv`) under
  `evidence/reference-vm/install/<run-id>/`, then stops. Attended post-boot work follows the
  `docs/procedures/test.md` *Story 4.2 graphical and rerun checkpoint* pattern (laboratory VM, fresh disk, ISO).
  Every build, VM run and commit needs explicit maintainer authorization. Options: (A) host build,
  `qualify-install --case default`, attended laboratory VM; (B) laboratory VM only.
- **User Response**: Corrected the build location (always the host); accepted option A.
- **Decision**: (1) Clean `operations/build` on the host from the clean clone of the final commit used by the
  DEC-006 gate. (2) `vm/reference/qualify-install --case default <bundle>` from the host on that overlay-free
  bundle: counted installation and target configure; its engine evidence supplies the DEC-008 P5 delivery proof.
  (3) Attended laboratory VM from the host with a fresh disk and the same ISO, following the Story 4.2 checkpoint
  pattern: read-only P5 artifact inspection, unchanged rerun, non-interactive smoke, offline precheck and
  restored-network rerun, and `curl` presence (DEC-007, DEC-009). Each build and VM run is a checkpoint with
  prior authorization.
- **Status**: Accepted
