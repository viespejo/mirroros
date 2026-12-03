# Story 4.6 P7 — Network-aware precheck and final qualification: consolidated plan

Hub: `.agents/story-4-6-hub.md`. Decision log: `story-4-6-network-precheck_log.md`.

## Scope

P7 is the last Story 4.6 plan and closes the story (D-011, D-034). It delivers the network-aware configure
precheck and the AC-4 actionable message for an unreachable external remote (D-003; P1 DEC-005), then runs the
final clean build, installation and configure qualification on the reference VM (D-039), including the deferred
P5 mounted installer-target check.

## Network check placement (Q16)

configure stays fail-fast without a new status or continuation (D-003). The network check has two layers. In
validation, before any mutation, configure checks reachability only for fetches it knows will happen: the
external repository remotes, which every run resolves. Downloads that depend on caches or installed state are not predicted in validation. At the step,
`cfg_repository_sync` reports an unreachable remote with an actionable message that names the repository and the
next step, which satisfies reduced AC-4 when the network fails after validation. Offline reruns already fail
today because remote heads are always resolved, so the precheck only moves that failure ahead of mutation
[DEC-001].

Arch mirrors are not probed. The repository probes run on every run and already catch a fully offline system
before mutation, while probing mirrors would duplicate pacman failover logic and can false-fail on a single
mirror. A mirror-specific failure keeps the current pacman behavior at the package step, and the configure
procedure states that the precheck does not guarantee mirror reachability [DEC-004].

## Repository declaration

Validation and synchronization share one declaration array in `capabilities/lib/repositories.sh`, with one entry
per external repository (`name remote branch relative step`). It replaces the hardcoded allowlist in
`cfg_repository_sync`, which now requires its arguments to match one entry exactly; validation probes only the
entries whose step is listed in `CFG_STEPS`. This adds no file type and no ADR, staying within ADR 0010
[DEC-002]. Because the installer target and the live image lack `git` until `workflow/node` installs it, the
probe cannot rely on `git ls-remote` on a fresh target [DEC-002].

## Repository probe

For each declared repository in scope, validation sends one HTTPS GET with curl to the Git smart-HTTP endpoint
`<remote>.git/info/refs?service=git-upload-pack`, with short timeouts (connect 10 s, total 30 s), from the host
side: the live medium in target context and the system itself in running context. One request separates a
network or DNS failure from an inaccessible repository (HTTP status other than 200) and from success, and either
failure becomes a validation problem that names the repository. The probe does not seed the `CFG_REPOSITORIES`
cache: the step still resolves the branch tip with `git ls-remote`, keeping the `cfg_repository_sync` contract
intact. The extra request and the small race between validation and the step are accepted, because the AC-4
step message covers failures after validation. Proxy handling follows the existing `curl` usage [DEC-003].
The presence of `curl` in the live image and target must be confirmed on the reference VM.

## AC-4 step message

Inside `cfg_repository_sync`, a `remote_fail` helper wraps the network operations (`git ls-remote --exit-code`
and both `git fetch` calls). When the remote cannot be reached, it logs that the named repository cannot be
obtained from its remote and branch, and tells the user to check network access to the remote and rerun
`sudo operations/configure`. A missing branch (`ls-remote` status 2) gets its own wording, and a failed fetch
into new-clone staging also says that the announced staging directory is retained and may be removed. The
helper exits 5, the inherited "step command failed" outcome, so 4 stays reserved for local-state conflicts and
no new status appears (D-003). `cfg_finish` and the terminal summary are unchanged: as with the existing local
conflict messages, the actionable text lives in `configure.log`, which the terminal line points to [DEC-005].

## Repository evidence for closure

Story 4.6 closes only after the full repository gate passes on the final commit from a clean clone. That gate is
the whole repository validation procedure (static checks, Gitleaks negative control and acceptance secret scans),
the full Bats suite and the full Node suite, with evidence kept under ignored `evidence/repository-validation/`.
This closes the gaps P4, P11 and P12 left open, where full-suite and clean-clone validation were narrowed or
deferred. The signal-normalization failure P12 observed in the mechanism contract suite must be classified
before closure: a regression is fixed, while a flaky or baseline failure is documented with evidence. Long runs
may run in the background without changing scope [DEC-006].

## Reference VM qualification scope

Final qualification on the reference VM (D-034, D-039) proves that the final commit builds, installs and
converges from a clean state. It covers a clean build, a fresh installation whose engine runs configure in target
context, the deferred P5 mounted-target check, an unchanged running rerun, a non-interactive smoke of the
declared development tools (each starts with its intended configuration, through version or help output and
socket or service postconditions), and the P7 precheck checks. The fresh run closes the P11 non-fresh gap, and
the P12 non-network postconditions (package installed, service inactive and disabled, polkit rule present) are
checked without connecting Tailscale. Attended checkpoints are not replayed: the P12 VPN, peer, panel and exit
node checks, the P11 HeidiSQL and GKE checks, the P10 authenticated registry check and the P5 gcr passphrase
check depend on credentials or external actions (D-008), and their maintainer approvals on snapshots stand and
are cited at closure [DEC-007].

The deferred P5 mounted installer-target check uses the real engine run rather than a manual remount. Delivery is
proven when the installation ends `installed`/`0` and the target `configure-run.tsv` records `workflow/git` and
`workflow/ssh` as changed with passed postconditions, together with a read-only inspection of the P5 artifacts in
the target: the managed Git defaults, the SSH agent `environment.d` file, the gcr socket link and no started unit.
The unchanged rerun is covered by the first-boot running rerun and by the target contract test in the full suite,
because the product never reruns configure in target context. The P5 ledger row closes as passed on that basis,
with the distinction stated [DEC-008].

## Precheck verification

Contract tests with `curl` and `git` doubles cover the precheck and the step message. A network or DNS failure
must end validation with outcome 2, name the repository as unreachable, and run no step or transaction, while an
HTTP 401 or 404 reports the repository as inaccessible with its status. Repositories whose step is not listed
are not probed, and `cfg_repository_sync` exits 6 when its arguments fall outside the declaration. After a
passing validation, a failed `ls-remote` or `fetch` exits 5 with the DEC-005 message, including the
missing-branch wording and the retained-staging note. In target context, the probe must run on the host side
rather than through `cfg_exec` [DEC-009].

On the reference VM, after the unchanged rerun, the maintainer turns guest networking off and confirms that
`sudo mirroros-configure` fails in validation, naming both repositories without running any step. With
networking restored, a rerun is unchanged, and `curl` is confirmed in both the live image and the target. A
failure between validation and the step is not provoked on the VM; contract tests alone cover the step message
[DEC-009].

## Plan structure

P7 stays one plan because the qualification must run on the commit that already contains the precheck. Its
tasks run in order: the shared declaration and validation precheck with their contracts, the `remote_fail`
step message with its contracts, documentation, the final commit and full clean-clone repository gate
(including the signal-test classification), the attended reference-VM checkpoint with maintainer approval,
and finally the hub and story closure. If the signal-test classification reveals a large regression, it is
handled as a deviation decided at that point [DEC-010].

## Documentation and hub

The configure procedure gains three updates. Its prerequisites state that every run needs HTTPS access to the
declared external repositories, that validation checks this (the live medium does so in target context), and
that Arch mirrors and other downloads are not guaranteed by the precheck. Its validation section lists the new
problems, and its outcomes section explains the step-level unreachable remote under outcome 5, with the named
repository, the next step and the retained staging, without a new table row. The capabilities README describes the
shared repository declaration, the validation probe and `remote_fail`. AC-4, the MVP scope, the step
prerequisite headers, `sources.md` files and ADRs stay unchanged [DEC-011].

The hub records P7's start on its board row and changelog. At closure, P7 updates the hub: the board row
becomes Done with the plan file; P7 decisions stay in this log, with no new cross-plan decision; the AC-4 gap
fact is resolved and the P12 validation fact is addressed; Q16 is resolved; the final-qualification and P5
mounted-target ledger rows close as DEC-008 describes; the residual precheck limit is recorded as a risk; the
story snapshot is marked closed; and the changelog gets an entry [DEC-011].

## Qualification route

Builds run on the host. The earlier build on the persistent MirrorOS VM only qualified the rootless builder
(D-030), so "reference VM" here means installation and configure in VMs launched from the host. The route has
three stages, each requiring the maintainer's prior authorization. First, `operations/build` runs on the host
from the same clean clone of the final commit that the repository gate uses. Second, `vm/reference/qualify-install
--case default` runs on that overlay-free bundle; this is the counted installation with target configure, and its
engine evidence supplies the P5 delivery proof [DEC-008]. Third, an attended laboratory VM with a fresh disk and
the same ISO, following the Story 4.2 graphical and rerun checkpoint pattern, hosts the post-boot checks: the
read-only P5 artifact inspection, the unchanged rerun, the non-interactive smoke, the offline precheck with its
restored-network rerun, and the `curl` presence check [DEC-007, DEC-009, DEC-012].
