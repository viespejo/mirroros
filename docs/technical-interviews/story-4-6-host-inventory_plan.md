# Story 4.6 P2 — Host Inventory: Consolidated Plan

## Purpose

P2 is a research-only plan that produces a used-tools inventory of the maintainer's host, classified
product / external / out, to feed P3 (Docker), P5 (Git identity and SSH) and P6 (runtimes and CLIs). It provides
host facts for Q2, Q19/Q33, Q20/Q39, Q21, Q23/Q37 and Q25; each question's decision stays with its owning plan.
No product or host changes; D-015 reading rules are binding.

## Output location

The inventory lives in `.agents/story-4-6-host-inventory.md`, a local git-ignored file next to the hub, which links
it from its cross-plan facts section. Nothing derived from the host enters git; any authoritative fact (provenance,
versions) reaches the governing `sources.md` later through P4/P6, sourced from the reference VM or Arch
repositories, never from the host [DEC-001].

## Collection method

Collection is split by sensitivity. Non-sensitive surfaces — installed packages, `PATH` binaries, version
managers and service state — are collected directly by the agent through read-only commands that filter at the
source (names and keys only, existence checks for credential files, never whole configuration files). Identity
and access surfaces — `~/.gitconfig` and its includes, `~/.ssh/config`, `~/.docker`, `~/.npmrc` and gcloud
configuration — are collected by maintainer-run filtering commands the agent proposes; the maintainer reviews the
output before it enters the transcript, because even key-only extraction can leak identifiers (`includeIf`
conditions, `Host` patterns). The inventory always writes paths as `~/...` and replaces identifying patterns with
placeholders such as `<work-dir>` or `<host-alias>` [DEC-002].

## Scope and daily-use determination

The input universe covers pacman explicit and foreign packages, tools installed outside pacman (`~/.local/bin`,
`/usr/local/bin`, `~/go/bin`, `~/.cargo/bin`, global npm packages per NVM Node, `pipx`, `uv tool`), version
managers detected by existence, and enabled system and user services. The agent reduces it to a delta by
subtracting what MirrorOS already declares in `capabilities/*/packages` and the 02-17 deliveries (NVM, Pi,
gcloud), plus the base system and dependencies [DEC-003].

The delta is pre-filtered by domain. Development candidates are classified in depth; items from other domains
(desktop, hardware, fonts, multimedia) are listed one line each in an "outside Story 4.6 / other story" section,
a safety net so nothing in daily use is first discovered at the Story 6.4 migration. Daily use is confirmed by
the maintainer per development candidate; usage is never inferred from shell history, Atuin statistics or
`~/.zcustom`, following the 02-17 precedent, and access timestamps are not used because `relatime` makes them
unreliable [DEC-003].

## Classification and row contract

Each development candidate receives one of three classes. **Product** means MirrorOS should install or configure
it, making it a candidate for P4, P5 or P6. **External** means user state, content or authentication that MirrorOS
does not own and at most reports as an external dependency, such as identities, keys, private registries and
logins, consistent with D-007 and D-008. **Out** means MirrorOS does not restore it, whether obsolete, occasional,
left to the user, or owned by another story [DEC-004].

Every row records the tool, its host surface (Arch repository, AUR, binary, version manager or global npm), the
proposed class, the consumer plan, the related question and a short note. The class is a preliminary proposal
confirmed by the maintainer; the owning plan keeps the final decision and may reclassify. Host package versions
are never recorded, since AGENTS.md excludes the host as a provenance source; for version-managed runtimes only
the line in use is noted and labeled "host hint, not provenance", so P6 knows which line is needed [DEC-004].

## Recordable values (D-015 clarification)

D-015 allows keys but never values. P2 clarifies it, without superseding it, with a closed allowlist of
enumerated technical values that identify no one and are therefore recordable: service and socket enabled/active
state, system group membership by group name, rootful or rootless mode, storage driver and filesystem type,
`data-root` only as default or custom, and generic credential-helper names such as `gcloud`, `pass` or
`secretservice`. IP addresses and subnets, custom paths, hosts, registry names, emails and user names remain
forbidden; subnet clashes (Q6) are left to P3/P4 on the T14s. Keys that are identifiers themselves, such as
`credHelpers` registry hostnames, are replaced by placeholders like `<registry>`. The clarification is recorded
in the hub as D-016 [DEC-005].

## Intermediate outputs

No raw intermediate output is stored on disk, not even under `/tmp` or the ignored `evidence/` tree. Package
listing, delta computation and domain filtering run as pipelines with process substitution, and only the curated
inventory is written. Stored dumps would add a leak surface without real traceability, because the host keeps
changing; reproducibility comes instead from the exact collection commands recorded inside the plan, which stays
outside committed product sources since P2 changes no product [DEC-006].

## Inventory structure

The inventory is organized by consuming question so each plan reads only its section. A header records the date,
the plan reference holding the collection commands and a D-015/D-016 compliance note. Then come Docker (Q2) for
P3; Git identity (Q19/Q33) and SSH (Q20/Q39) for P5, recorded as mechanism only — separation approach and number
of identities, signing presence and type, credential-helper name, the agent provider behind `SSH_AUTH_SOCK` and
the portable `~/.ssh/config` keys; search utilities (Q21) for P6 and P1; runtimes (Q23/Q37) and CLIs (Q25) for P6;
and finally a one-line-per-item "outside Story 4.6 / other story" section. Sections for consuming plans use the
row contract above [DEC-007, DEC-004].

## Hub closure

At closure P2 updates only its own hub entries: its plan-board row becomes Done with the plan file name; a "Host
inventory" cross-plan fact links the inventory for P1, P3, P5 and P6; the open questions it informs receive a
"host facts: inventory §n" note without being resolved; the host-inventory leak risk is marked mitigated by
D-015/D-016 and DEC-002/DEC-006; and a changelog entry is added. Other plans' board rows, which still read "Wait
for P2", are left untouched and flagged in the closure summary [DEC-007].

## Zero-effect collection

Collection must not change the host, and several apparently read-only commands do: Docker clients start a
socket-activated daemon, `gcloud` writes Python caches, `npm` writes logs, and version managers may write shims or
reach the network. Collection therefore uses passive metadata only — pacman queries, `systemctl` enabled/active
queries for system and user units, group names, `stat`/`test -e`, `findmnt`, listings of binary directories,
package names from global `node_modules`, and `jq 'keys'` over non-credential JSON configuration — and never
executes `docker`, `gcloud`, `kubectl`, `npm` or version managers. A fact that needs a running daemon is recorded
as "unknown: requires running daemon" and left to P3 unless the maintainer explicitly chooses to run the command.
The `is-active` state of `docker.service`, `docker.socket` and relevant user services is compared before and
after collection to evidence that nothing was started [DEC-008].

## Tasks and human gates

The work runs in five tasks. First, the agent performs passive non-sensitive collection: it snapshots the
initial `is-active` state, gathers packages, binaries, version managers, global npm packages and services,
computes the delta and filters it by domain, presenting the candidates in chat without writing to disk. Second,
the maintainer handles the sensitive surfaces: the agent proposes filtering commands for Git, SSH, Docker, npm
and gcloud, and the maintainer reviews, runs and pastes only approved output. Third, a classification gate where
the maintainer confirms daily use and class per development candidate and the other-story section. Fourth, the
agent writes the inventory and runs a targeted leak scan — `@`, IPv4/IPv6/CIDR, `/home/`, domain-qualified
hostnames and the local user name — over the inventory, both committed interview artifacts and the hub, because
Gitleaks misses identifiers; it also compares post-collection `is-active` state with the snapshot, and the
maintainer reviews and approves the file. Fifth, the agent applies the hub closure updates and writes the
summary [DEC-009, DEC-007].

Maintainer-assigned actions are not exclusive: the maintainer may explicitly delegate any of them to the agent
case by case. D-015, D-016 and the zero-effect rule still apply, and delegating a sensitive command means the
maintainer accepts that its filtered output enters the transcript without prior review [DEC-009, DEC-008].

CLI configuration files beyond the surfaces named above — for example Kubernetes, GitHub CLI, Terraform, AWS or
PyPI configuration — are checked for existence only, never for keys. Existence is enough for P6 to know that the
CLI is used and carries an external authentication dependency (D-008); if P6 needs the structure of one, its own
interview requests it through the same mixed method [DEC-010, DEC-002].

## Plan metadata

The plan is numbered 02-46 (`.agents/plans/02-46-story-4-6-host-inventory.md`) and depends on
02-17-reproducible-development-workbench, whose deliveries define part of the subtracted baseline [DEC-011, DEC-003].
