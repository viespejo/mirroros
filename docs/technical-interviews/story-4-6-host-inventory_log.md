# Story 4.6 P2 — Host Inventory: Decision Log

Hub: `.agents/story-4-6-hub.md` (local). Inherited decisions: D-007, D-008, D-009, D-010, D-014, D-015.

## DEC-001
- **Question**: Where does the resulting host inventory live?
- **Context/Nuances**: The inventory feeds P3, P5 and P6; the hub links sources instead of copying them. Options: (a) `.agents/story-4-6-host-inventory.md` (ignored, local, next to the hub); (b) committed document under `docs/research/` (permanent, but raises identifier-leak risk; Gitleaks default rules miss identifiers); (c) `evidence/` (ignored, but meant for execution evidence, not design input). Host is plain Arch Linux; `.agents/` is git-ignored.
- **User Response**: Agreed with (a).
- **Decision**: The inventory is written to `.agents/story-4-6-host-inventory.md`, linked from hub section 4. Nothing derived from the host enters git; authoritative facts (provenance, versions) reach `sources.md` later through P4/P6 from the reference VM or Arch repositories.
- **Status**: Accepted

## DEC-002
- **Question**: Who runs the collection and how does output enter the conversation transcript?
- **Context/Nuances**: Options: (a) agent runs read-only commands with source-side filtering (package names, keys only, `test -e` for credential files; never `cat`/`read` of configuration files); (b) agent writes a collection script that the maintainer reviews, runs and selectively pastes; (c) mixed. Package and service lists carry no identifiers; identity/access files can leak identifiers even through key-only extraction (e.g. `includeIf "gitdir:~/work/<company>/"` puts a path in the key; `Host <private-alias>` patterns are identifiers themselves).
- **User Response**: Agreed with (c).
- **Decision**: Mixed collection. The agent directly runs read-only, source-filtered commands for non-sensitive surfaces (packages, binaries, version managers, services). For identity/access surfaces (`~/.gitconfig` and includes, `~/.ssh/config`, `~/.docker`, `~/.npmrc`, gcloud configuration) the agent provides filtering commands that the maintainer reviews and runs, and the maintainer reviews output before it enters the transcript. The inventory records paths as `~/...` and replaces identifying patterns with placeholders (`<work-dir>`, `<host-alias>`).
- **Status**: Accepted

## DEC-003
- **Question**: What is the inventory scope and how is "daily use" determined?
- **Context/Nuances**: Host sizing: 247 explicit and 107 foreign pacman packages; MirrorOS declares about 282 package entries under `capabilities/`. History-based usage signals were excluded by the 02-17 precedent (shell history, Atuin, `~/.zcustom` not accessed); access timestamps are unreliable under `relatime`.
- **User Response**: Agreed with the recommendation.
- **Decision**: (1) Input universe: pacman explicit and foreign packages; non-pacman installs (`~/.local/bin`, `/usr/local/bin`, `~/go/bin`, `~/.cargo/bin`, `npm -g` per NVM Node, `pipx`, `uv tool`); version managers detected by existence (`pyenv`, `mise`, `asdf`, `rustup`, `sdkman`, `goenv`, ...); enabled system and user services. (2) The agent subtracts what MirrorOS already declares (`capabilities/*/packages`, 02-17 deliveries such as NVM, Pi, gcloud) plus the base system and dependencies. (3) The agent pre-filters by domain: development candidates are classified in depth; other domains (desktop, hardware, fonts, multimedia) go to a one-line-each "outside Story 4.6 / other story" section as a safety net before the Story 6.4 migration. (4) Daily use is confirmed by the maintainer per development candidate; no shell history, Atuin statistics or `~/.zcustom` are read.
- **Status**: Accepted

## DEC-004
- **Question**: What does each class mean and which fields does each inventory row carry?
- **Context/Nuances**: Hub section 5 keeps each question's decision with its owning plan, so P2 cannot finalize classes. AGENTS.md forbids deriving package facts from the host; version-managed runtime lines are still useful usage hints for P6.
- **User Response**: Agreed with the recommendation.
- **Decision**: Classes: **product** — MirrorOS should install or configure it (candidate for P4/P5/P6); **external** — user state, content or authentication that MirrorOS does not own and at most reports as an external dependency (identities, keys, private registries, logins; D-007, D-008); **out** — not restored by MirrorOS (obsolete, occasional, user-installed, or another story). Row fields: tool, host surface (Arch repository / AUR / binary / version manager / npm global), class, consumer plan (P3/P5/P6/other story), related `Qxx`, short note. The P2 class is a preliminary proposal confirmed by the maintainer; the owning plan keeps the final decision and may reclassify. No host package versions are recorded; for version-managed runtimes only the line in use (e.g. "Go 1.2x") is noted, labeled "host hint, not provenance".
- **Status**: Accepted

## DEC-005
- **Question**: How is D-015 ("keys, never values") interpreted for non-identifying technical state?
- **Context/Nuances**: Q2 facts are values that identify no one (rootful/rootless, storage driver, filesystem type, service state, `docker` group membership). Conversely some keys are identifiers (`credHelpers` keys are registry hostnames; `includeIf` and `Host` handled by DEC-002). IP addresses and subnets could reveal the corporate network; Q6 is resolved by P3/P4 on the T14s.
- **User Response**: Agreed with the recommendation, including the hub entry.
- **Decision**: D-015 is clarified, not superseded, by a closed allowlist of recordable enumerated technical values: service and socket enabled/active state; system group membership by group name only; rootful/rootless; storage driver and filesystem type; `data-root` only as default/custom; generic credential-helper names (`gcloud`, `pass`, `secretservice`). Still forbidden as values: IP addresses and subnets, custom paths, hosts, registry names, emails, user names. Any key that is itself an identifier is replaced by a placeholder (`<registry>`). Recorded in the hub as D-016.
- **Status**: Accepted

## DEC-006
- **Question**: What happens to intermediate outputs (package lists, delta, domain filtering)?
- **Context/Nuances**: Options: (a) no raw dumps on disk, not even `/tmp`, pipeline-only processing (`comm` with process substitution), only the curated inventory written; (b) raw outputs kept in ignored `evidence/story-4-6-host-inventory/` for audit or rerun. The host, not the list, is what cannot be reproduced; the host changes, so stored dumps give no real traceability, and they add a leak surface (backups, accidental copies into committed plans).
- **User Response**: Agreed with (a).
- **Decision**: No raw intermediate output is stored on disk. Collection and delta computation run as pipelines; only the curated inventory is written to `.agents/story-4-6-host-inventory.md`. Exact collection commands are recorded inside the plan (not in a committed script, since P2 changes no product); repeating the inventory means rerunning them.
- **Status**: Accepted

## DEC-007
- **Question**: How is the inventory structured and what is updated in the hub at closure?
- **Context/Nuances**: Consumers read different parts (P3 Docker, P5 identity/SSH, P6 runtimes/CLIs, P1 search providers). Hub rules forbid rewriting another plan's entries; the P1/P3/P5/P6 plan-board rows say "Wait for P2".
- **User Response**: Agreed with the recommendation.
- **Decision**: Inventory sections by consuming question: (1) header — date, plan reference for commands, D-015/D-016 compliance note; (2) Docker (Q2) → P3; (3) Git identity (Q19/Q33) and SSH (Q20/Q39) → P5, mechanism only (e.g. `includeIf gitdir` with N identities, signing yes/no and type, credential-helper name, agent provider behind `SSH_AUTH_SOCK`, portable `~/.ssh/config` keys); (4) search utilities (Q21) → P6/P1; (5) runtimes (Q23/Q37) → P6; (6) CLIs (Q25) → P6; (7) outside Story 4.6 / other story, one line each. Sections 2–6 use DEC-004 rows. Hub closure updates, P2-owned only: §2 P2 row Done with plan file; §4 "Host inventory" fact (producer P2; consumers P1, P3, P5, P6) linking the file; §5 note "host facts: inventory §n" on Q2, Q19/Q33, Q20/Q39, Q21, Q23/Q37, Q25 without resolving them; §8 leak risk marked mitigated by D-015/D-016 and DEC-002/DEC-006; §10 changelog. Other plans' board rows are not edited; the closure summary flags their "Wait for P2" next actions.
- **Status**: Accepted

## DEC-008
- **Question**: What guarantees that collection does not change the host?
- **Context/Nuances**: Apparently read-only commands have side effects: `docker info`/`docker ps` start the daemon under socket activation; `gcloud` creates Python caches (observed in 02-17); `npm ls -g` may write `~/.npm/_logs`; `pyenv`/`mise` may write shims or contact the network.
- **User Response**: Agreed with the recommendation.
- **Decision**: Zero-effect rule. (1) Passive metadata sources only: `pacman -Q*`, `systemctl [--user] is-enabled/is-active`, `id -nG`, `stat`/`test -e`, `findmnt`, directory listings of binary locations, global `node_modules` `package.json` names, `jq 'keys'` on non-credential JSON configuration. (2) Never execute clients that can activate services, write caches or reach the network (`docker`, `gcloud`, `kubectl`, `npm`, version managers). Facts only obtainable through a running daemon are recorded as "unknown: requires running daemon" for P3, unless the maintainer explicitly decides to run the command. (3) Before/after comparison of `is-active` state for `docker.service`, `docker.socket` and relevant user services evidences that nothing was started.
- **Status**: Accepted

## DEC-009
- **Question**: How is the work split into tasks and where are the human gates?
- **Context/Nuances**: Gitleaks misses identifiers, so a targeted pattern scan is needed. The 02-17 summary legitimately contains the maintainer's home path but is outside the scan scope. The maintainer asked not to lock maintainer-assigned actions to the maintainer.
- **User Response**: Agreed, with the nuance that the maintainer may ask the agent to perform specific maintainer-assigned actions.
- **Decision**: Five tasks. (1) Passive non-sensitive collection (agent): initial `is-active` snapshot; packages, binaries, version managers, global npm, services; delta and domain filtering; candidate list in chat, nothing written to disk. (2) Sensitive surfaces (maintainer): the agent proposes filtering commands for Git, SSH, Docker, npm and gcloud; the maintainer reviews, runs and pastes only approved output. (3) Classification gate (maintainer): confirm daily use and class per development candidate plus the other-story section. (4) Writing and leak control (agent + maintainer): agent writes the inventory, runs a targeted pattern scan (`@`, IPv4/IPv6/CIDR, `/home/`, domain-qualified hostnames, the local user name) over the inventory, both committed interview artifacts and the hub, compares post-collection `is-active` state with the initial snapshot; the maintainer reviews and approves the file. (5) Hub closure (agent): DEC-007 updates and summary. Delegation: the maintainer may explicitly delegate any maintainer-assigned action to the agent case by case; D-015, D-016 and DEC-008 still apply, and delegating a sensitive command means the maintainer accepts that its filtered output enters the transcript without prior review.
- **Status**: Accepted

## DEC-010
- **Question**: How are CLI configuration files not named in D-015/DEC-002 handled?
- **Context/Nuances**: Q25 will surface CLI files holding hosts or tokens (e.g. `~/.kube/config`, `~/.config/gh/hosts.yml`, `~/.terraformrc`, `~/.aws/`, `~/.pypirc`). Existence alone tells P6 that the CLI is used and carries an external authentication dependency (D-008).
- **User Response**: Agreed with the recommendation.
- **Decision**: Default rule: any CLI configuration file not explicitly named in DEC-002 is checked for existence only (`test -e`); no key extraction. If P6 needs the structure of one, its own interview requests it using the DEC-002 mixed method.
- **Status**: Accepted

## DEC-011
- **Question**: Plan numbering and dependencies.
- **Context/Nuances**: Precomputed suggestion 02-46; precomputed dependency selection was none, while the kickoff states "Depends on: 02-17 SUMMARY". The delta subtracts 02-17 deliveries (DEC-003), so the dependency is substantive; 02-17 is complete and accepted.
- **User Response**: Confirmed.
- **Decision**: Plan 02-46, file `.agents/plans/02-46-story-4-6-host-inventory.md`, `dependencies: [02-17-reproducible-development-workbench]`.
- **Status**: Accepted
