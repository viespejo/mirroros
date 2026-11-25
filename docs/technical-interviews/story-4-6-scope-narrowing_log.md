# Story 4.6 P1 — Scope narrowing — Decision Log

Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-001, D-002, D-003, D-004, D-012.

## DEC-001
- **Question**: Which providers does the "Command-line search utilities" row in `docs/mvp-scope.md` record (Q21)?
- **Context/Nuances**: P2 (inventory §4) found no missing search utility on the host; `ag` and `glow` are out. The
  workbench (plan 02-17) already declares `fzf`, `fd`, `bat`, `tree` and `ripgrep` in `capabilities/workflow/shell`,
  with provenance in its `sources.md`. `bat` and `tree` are viewers, not search tools. Options: (a) ripgrep, fd and
  fzf; (b) all five; (c) ripgrep and fd only.
- **User Response**: Approved option (a).
- **Decision**: The row records `ripgrep, fd and fzf` as providers, noting Story 4.6, delivery by the workbench
  (plan 02-17) through the shell step, and that the Story 4.6 host review (P2) found no missing utility. `bat` and
  `tree` are not named in this row. Q21 is resolved by P1, not left to P6.
- **Status**: Accepted

## DEC-002
- **Question**: How does D-001 (runtime-secret clause out of Story 4.6, unassigned) land inside Story 4.6?
- **Context/Nuances**: Story 4.6 lists `FR21, FR23, FR29` and has a third AC block naming it the indicative first
  consumer of the runtime-secret conditional clause. Options: (a) drop FR29 and delete the AC block; (b) drop FR29
  and replace the block with a short "no consumer" sentence; (c) keep FR29 and delete the AC (inconsistent).
- **User Response**: Approved option (a).
- **Decision**: Story 4.6 Requirements become `FR21, FR23`, and the runtime-secret AC block is deleted entirely.
  The conditional clause stays in the Epic 4 common contract under its generic "first slice that needs it" rule.
  The absence of an owning story is stated once, in the FR coverage map, not repeated in Story 4.6.
- **Status**: Accepted

## DEC-003
- **Question**: How is FR29 worded in the FR coverage map once Story 4.6 drops it (D-001, DEC-002)?
- **Context/Nuances**: The coverage map assigns each FR to an epic (`FRn: Epic N - summary`), not to a story;
  story ownership lives in each story's Requirements line. After DEC-002 no Epic 4 story lists FR29, so
  `FR29: Epic 4` alone would read as covered — the silent omission the Story 4.8 coverage check must not meet
  (hub §8). The clause stays in the Epic 4 common contract (first slice that needs it). Options: (a) keep Epic 4
  and append an explicit "no owning story" sentence; (b) change the mapping to `Unassigned` (false, since the
  clause stays in Epic 4, and breaks the uniform format); (c) leave the map unchanged and annotate only the clause
  (fails the kickoff requirement).
- **User Response**: Approved option (a) after a detailed explanation.
- **Decision**: The FR29 line becomes: `FR29: Epic 4 - Resolve secrets without storing their values. No owning
  story: the runtime-secret conditional clause stays unassigned until a slice needs an external secret.`
- **Status**: Accepted
- **Process note**: The maintainer asked that every following question be presented with full context
  (what the artifact is, the problem, why, and the concrete text of each option) without being asked.

## DEC-004
- **Question**: How is the two-owners conditional clause in the Epic 4 common contract reworded (D-004)?
- **Context/Nuances**: The literal clause ("two owners of the same package, file, or service") forbids shared
  package declarations, yet the code repeats them intentionally (e.g. `jq` and `base-devel` ×4, `wl-clipboard`,
  `systemd`, `libnotify` ×3, several ×2) so each step stays independently applicable. The real concern (session
  Q17) is conflicting providers of one resource, already implemented since Story 4.5: the `desktop/files`
  single-owner check for `org.freedesktop.FileManager1` and `cfg_session_agent_unique` for the polkit agent. P5
  faces a genuine case (gnome-keyring vs `ssh-agent` for `SSH_AUTH_SOCK`). Options: (a) reword around conflicting
  providers and exclude shared dependencies; (b) keep the line and append the clarification (self-contradictory);
  (c) record D-004 only in the hub (contradicts the hub's routing to P1).
- **User Response**: Approved option (a) as proposed.
- **Decision**: The clause becomes: `Detection of two conflicting providers of the same file, service, or interface
  (for example, a D-Bus name or an agent role), failing with both providers identified. Repeated declarations of
  the same package by different steps are shared dependencies, not two owners.`
- **Status**: Accepted

## DEC-005
- **Question**: How is Story 4.6 AC-4 (external checkout cannot be obtained) reworded under D-003?
- **Context/Nuances**: The current AC requires unrelated capabilities to continue according to their dependencies,
  but `cfg_execute` is fail-fast and ADR 0010 rejects a dependency graph; D-003 keeps fail-fast with an actionable
  message, no new status and no continuation. Code evidence: `cfg_repository_sync`
  (`capabilities/lib/repositories.sh`) already prints an actionable next step for local-state conflicts (exit 4),
  but an unreachable remote (`git ls-remote`/`git fetch` failure) yields only the raw Git error and the generic
  "Command failed (child status N)", with no next step. P1 is documentation-only and does not close that gap.
  Options: (a) outcome wording plus an explicit "no new status, no continuation" line; (b) same without the
  second line (ambiguous); (c) keep "fails or is externally blocked" (implies a new status D-003 rejects).
- **User Response**: Approved option (a) plus the hub note routing the gap to P7.
- **Decision**: AC-4 becomes: Given an external configuration checkout cannot be obtained / When its configuration
  step runs / Then configure fails at that step with an actionable message that names the affected repository and
  the next step / And the run ends with the inherited configure failure outcome, without a new status and without
  continuing to later steps. The hub records as a cross-plan fact that the unreachable-remote case still lacks a
  next step and is routed to P7.
- **Status**: Accepted

## DEC-006
- **Question**: How is the Node.js row in `docs/mvp-scope.md` reworded to route the `verify` runtime to Story 5.2
  (D-002)?
- **Context/Nuances**: The row mixes the Pi runtime (delivered by the workbench through user-level NVM) and the
  `verify` runtime (Epic 5 verification in Node, which needs a system runtime, not a user's NVM). Change control
  lists provider selection as a reviewed update and capability addition/removal as a scope change; rerouting the
  owner of an open provider is not listed literally but adds or removes no capability, so it is treated as a
  reviewed update (as in the session and kickoff). Options: (a) one row, owner changed to Story 5.2, rationale in
  Notes; (b) split into two rows (reads as a capability addition, and verification is not development);
  (c) change only the story number (loses the rationale).
- **User Response**: Approved option (a).
- **Decision**: The row becomes: `| Node.js runtime for Pi and \`verify\` | configure | NVM-managed Node.js for Pi;
  \`verify\` runtime open — selected by Story 5.2 | User-level installation for Pi; the \`verify\` runtime is a system
  runtime for Epic 5 verification, not a user's NVM installation; the live-ISO Node.js keeps its installer
  responsibilities |`. The change is a reviewed update.
- **Status**: Accepted

## DEC-007
- **Question**: Is D-002 also recorded in Story 5.2 of `docs/epics.md`?
- **Context/Nuances**: Story 4.1 AC-1 makes `docs/mvp-scope.md` the record of "the owning story of each open
  provider choice"; no Epic 4 story repeats its open providers in `docs/epics.md`, and no Story 5.2 criterion
  changes. The `docs/mvp-scope.md` header lists "Stories 4.2–4.8 and Story 5.1" as consumers, so after DEC-006
  Story 5.2 would own a provider in a document it does not consume. Options: (a) leave Story 5.2 untouched and add
  it to the consumer sentence; (b) also add a sentence to Story 5.2 (duplicate source); (c) change only the row.
- **User Response**: Approved option (a).
- **Decision**: Story 5.2 in `docs/epics.md` is not changed. The `docs/mvp-scope.md` header sentence becomes
  `Stories 4.2–4.8, Story 5.1, and Story 5.2 consume this document.`
- **Status**: Accepted

## DEC-008
- **Question**: Is `capabilities/workflow/node/sources.md` updated after DEC-006?
- **Context/Nuances**: Its Node.js section ends with "the future independent `verify` runtime is not decided here",
  the only `verify`-runtime reference outside the two governing documents. The sentence names no story and remains
  true; a `sources.md` records provenance of what the capability installs, while open-provider ownership lives in
  `docs/mvp-scope.md` (DEC-007). Options: (a) leave it unchanged; (b) append a Story 5.2 pointer (second record).
- **User Response**: Approved option (a).
- **Decision**: `capabilities/workflow/node/sources.md` is not changed. P1 is limited to `docs/epics.md`,
  `docs/mvp-scope.md`, the hub and the interview artifacts.
- **Status**: Accepted

## DEC-009
- **Question**: How is D-012 (Neovim and Pi delivered by the workbench) recorded?
- **Context/Nuances**: The Editor and Coding agent rows in `docs/mvp-scope.md` say "(Story 4.6)", leaving it unclear
  whether Story 4.6 still owes them. The `docs/epics.md` "Bounded workbench extension" paragraph correctly says the
  workbench does not complete Story 4.6; recording two delivered rows does not contradict it. `docs/mvp-scope.md`
  already cites plans in Notes. The session (A1) also mentioned gcloud, but D-012 names only Neovim and Pi. Options:
  (a) both rows only; (a+gcloud) also the Cloud CLI row; (b) also a delivered-by-workbench line in Story 4.6
  (duplicates and widens D-012).
- **User Response**: "yes" to the recommended option (a).
- **Decision**: In the Editor and Coding agent rows, "(Story 4.6)" becomes "(Story 4.6, delivered by the bounded
  workbench in plan 02-17)"; the rest of each row is unchanged. The Cloud CLI row and `docs/epics.md` Story 4.6
  are not changed for D-012.
- **Status**: Accepted

## DEC-010
- **Question**: Does the plan guard against foreign changes and include a commit task?
- **Context/Nuances**: The plan edits `docs/epics.md` and `docs/mvp-scope.md` and may run in a later session;
  foreign uncommitted changes in those files would be swept into the P1 commit. Precedents 02-12, 02-14 and 02-46
  had no commit task; 02-14 committed its interview artifacts unchanged. Repository style: `docs: ...`. The hub
  lives in git-ignored `.agents/`; the P2 interview artifacts are untracked and not part of P1. Options: (a) guard
  plus a gated, path-scoped commit task; (b) guard only, maintainer commits; (c) commit without guard.
- **User Response**: Approved option (a).
- **Decision**: Task 1 checks `git diff --quiet HEAD -- docs/epics.md docs/mvp-scope.md` and stops before any edit
  if either file has changes. The final task makes one commit, `docs: narrow Story 4.6 scope`, adding by explicit
  path only `docs/epics.md`, `docs/mvp-scope.md` and
  `docs/technical-interviews/story-4-6-scope-narrowing_{log,plan}.md` (never `git add -A`), and only after the
  maintainer reviews and approves the diff.
- **Status**: Accepted

## DEC-011
- **Question**: How does P1 close the hub entries it resolves?
- **Context/Nuances**: Hub rules require closure updates and forbid rewriting or deleting another plan's entries
  (mark and point instead). Affected: §3 "Recorded in" for D-001–D-004 and D-012 (`Pending P1`, a field reserved
  for P1); §5 Q21 (resolver says P2 → P6, but P1 resolves it); §8 FR29 risk (mitigated by DEC-003). Decisions
  affecting other plans are recorded when taken; Q21 removes work from P6. Options: (a) fill §3 with exact links,
  mark Q21 and the FR29 risk in place, P1 Done, changelog; (b) same but move resolved items to a new subsection
  (changes hub structure); (c) only §3 and §2 (stale entries mislead P6).
- **User Response**: Approved option (a), with Q21 marked immediately.
- **Decision**: At P1 closure: §3 `Pending P1 (...)` replaced with links to the exact sections; §8 FR29 bullet kept
  with `— mitigated by P1 (FR coverage map)`; §2 P1 Done with the plan file name; §10 closure entry. Now: §5 Q21
  resolver becomes `Resolved by P1 (DEC-001; docs/mvp-scope.md — Development); was P2 → P6`.
- **Status**: Accepted
