# Story 4.6 P1 — Scope narrowing — Consolidated Plan

## Scope

P1 is a documentation-only reviewed update that narrows Story 4.6, following the precedent of plans 02-12 and
02-14. It gives the inherited decisions D-001, D-002, D-003, D-004 and D-012 (hub `.agents/story-4-6-hub.md`)
their authoritative record in `docs/epics.md` (Story 4.6 criteria, FR coverage map, common-contract conditional
clauses) and `docs/mvp-scope.md` (Development rows). Code changes, Docker, identity, runtimes and the configure
network precheck stay with P3–P7.

## Search utilities

The "Command-line search utilities" row in `docs/mvp-scope.md` stops being open and records ripgrep, fd and fzf as
its providers. They are already delivered by the workbench (plan 02-17) through the shell step, and the Story 4.6
host review (P2, inventory §4) found no missing utility. `bat` and `tree` stay declared by the shell step but are
not named in this row because they are viewers rather than search tools. Q21 is therefore resolved by P1 rather
than left to P6 [DEC-001].

## Runtime-secret clause and FR29

Story 4.6 no longer claims FR29: its Requirements line becomes `FR21, FR23`, and the acceptance-criteria block that
named it the indicative first consumer of the runtime-secret conditional clause is removed entirely. The clause
itself remains in the Epic 4 common contract, inherited by whichever slice first needs a runtime secret. The fact
that FR29 currently has no owning story is recorded once, in the FR coverage map, so the Story 4.8 coverage check
does not see a silent omission [DEC-002].

In the coverage map, FR29 keeps its Epic 4 mapping because the clause still lives in the Epic 4 common contract,
and the line gains an explicit statement of its missing owner: `FR29: Epic 4 - Resolve secrets without storing
their values. No owning story: the runtime-secret conditional clause stays unassigned until a slice needs an
external secret.` This preserves the uniform `FRn: Epic N - …` format while making the gap visible exactly where
the Story 4.8 coverage check looks [DEC-003].

## Two-owners clause

The second conditional clause of the Epic 4 common contract is reworded around conflicting providers instead of
owners of a package: `Detection of two conflicting providers of the same file, service, or interface (for example,
a D-Bus name or an agent role), failing with both providers identified. Repeated declarations of the same package
by different steps are shared dependencies, not two owners.` The new text matches what the code already does
(intentional repeated package declarations; the Story 4.5 FileManager1 and polkit-agent single-owner checks) and
names the class of conflict P5 will meet with `SSH_AUTH_SOCK`, without changing any implementation [DEC-004].

## External checkout failure (AC-4)

The external-checkout criterion of Story 4.6 drops dependency-aware continuation and describes the fail-fast
outcome that configure keeps under D-003: configure fails at the affected step with an actionable message naming
the repository and the next step, and the run ends with the inherited configure failure outcome, without a new
status and without continuing to later steps. Today the criterion holds for local-state conflicts, which
`cfg_repository_sync` already reports with a next step, but not for an unreachable remote, which only surfaces the
raw Git error. P1 changes documentation only; the gap is recorded in the hub as a cross-plan fact for P7, whose
network precheck or a message in `cfg_repository_sync` closes it [DEC-005].

## `verify` runtime

The Node.js row in the Development table stays a single row, but its open `verify` provider moves from Story 4.6 to
Story 5.2, and its notes explain why: the Pi runtime is a user-level NVM installation delivered by the workbench,
while the `verify` runtime is a system runtime for Epic 5 verification that a user's NVM cannot provide. The
live-ISO Node.js keeps its installer responsibilities. Because no capability is added or removed, the change is
treated as a reviewed update under the `docs/mvp-scope.md` change control, not as a scope change [DEC-006].

Story 5.2 in `docs/epics.md` is left unchanged, because `docs/mvp-scope.md` is already the authoritative record of
which story owns each open provider and no Story 5.2 criterion changes. Instead, the `docs/mvp-scope.md` header
adds Story 5.2 to its consumers (`Stories 4.2–4.8, Story 5.1, and Story 5.2 consume this document.`), so the chain
from Story 5.2 to the Node.js row stays traceable without duplicating the record [DEC-007].

`capabilities/workflow/node/sources.md` stays unchanged: its statement that the `verify` runtime is not decided by
the capability names no story and remains true, and duplicating the owner there would create a second record to
keep in sync. P1 therefore touches only `docs/epics.md`, `docs/mvp-scope.md`, the hub and the interview
artifacts [DEC-008].

## Neovim and Pi delivered by the workbench

The Editor and Coding agent rows of the Development table state that their Story 4.6 obligation is already met:
"(Story 4.6)" becomes "(Story 4.6, delivered by the bounded workbench in plan 02-17)", leaving the rest of each row
intact. Story 4.6 in `docs/epics.md` keeps Neovim and Pi in its user story and first criterion, because they remain
in scope and are simply satisfied, and the "Bounded workbench extension" paragraph stays true since the story as a
whole remains open. The Cloud CLI row is not touched, because D-012 covers only Neovim and Pi [DEC-009].

## Execution safeguards and commit

Before any edit, the plan verifies that `docs/epics.md` and `docs/mvp-scope.md` match HEAD and stops if they carry
foreign changes, so the P1 commit cannot absorb unrelated work. It closes with a single path-scoped commit,
`docs: narrow Story 4.6 scope`, containing the two governing documents and this interview's log and plan, made
only after the maintainer reviews and approves the diff. The hub is git-ignored and the P2 interview artifacts stay
outside this commit [DEC-010].

## Hub closure

P1 marks rather than rewrites the hub entries it resolves. Q21 is marked resolved by P1 as soon as it is decided,
because it removes work from P6; the `docs/mvp-scope.md` row itself lands during execution. At closure, the
"Recorded in" cells of D-001–D-004 and D-012 change from `Pending P1` to links to the exact sections, the FR29 risk
bullet is kept and marked as mitigated by the FR coverage map, P1 is set to Done with its plan file, and the
changelog records the closure [DEC-011].
