# Story 4.6 P10 — Agent/npm CLIs and private registry check — Consolidated Plan

## Scope

P10 delivers the remaining agent and npm command-line tools of Story 4.6: Claude Code (`claude`), Codex
(`codex`), `mcporter` (the MCP client used by the MirrorOS-owned Pi skills), `markitdown` and `ccstatusline`.
`mcp-atlassian` and `mcp-server-fetch` stay out, as decided by the P6 interview [DEC-001]. Antigravity CLI
(`agy`) was added later as a fourth agent; the Antigravity desktop app and IDE stay out, and `docs/mvp-scope.md`
must reflect the added tool [DEC-006]. The source of each tool
(Arch, AUR-derived reviewed recipe, npm or `uv tool`) is still open.

`ccstatusline` is not a standalone user tool: it is a runtime dependency of the Claude Code status line, whose
script invokes `npx ccstatusline` without a version. Configure installs an exact version as an npm global in the
declared NVM prefix so that npx resolves the local copy instead of fetching the latest release at run time; this
must be proven on the reference VM without network access. Because npm globals belong to one Node.js line, a user
switching lines gets the fetch-on-demand behavior back, and the Claude Code process needs `node` and `npx` on its
PATH; both limits are documented rather than solved here [DEC-001].

## Claude Code configuration

The Claude Code configuration follows the `~/.pi` model rather than an external repository, because none exists.
MirrorOS keeps reviewed, sanitized initial defaults — a minimal `settings.json`, the statusline script and the
ccstatusline configuration — and configure applies them only while `~/.claude` (and, separately,
`~/.config/ccstatusline`) is absent. Any existing path is preserved untouched and reported. Credentials, sessions,
project state, history, caches and `~/.claude.json` are never shipped, and login remains an attended user action
under D-008 [DEC-002].

The initial set mirrors what `~/.pi` ships: `settings.json`, the two statusline scripts, the ccstatusline settings,
`CLAUDE.md`, `commands/` and `skills/`. Plugins are excluded, including the `enabledPlugins` key, because shipping
the key without the marketplace state would enable an uninstalled plugin; installing it is a documented user
action. `disabledMcpjsonServers` is dropped when its names identify work servers. Everything private, generated or
server-synced stays out. As with Pi, the content is taken as a snapshot during implementation and reviewed file
by file for personal paths, names, work identifiers and licensing; a file that cannot be sanitized is dropped
[DEC-012, TODO-001].

## Claude Code executable

Claude Code is delivered as the official binary rather than through npm (deprecated upstream and tied to a Node.js
line) or an AUR-derived recipe, because D-014 ranks a verified official binary first and each release publishes a
GPG-signed manifest of SHA256 checksums. Configure follows the gcloud pattern: it fetches a pinned version,
verifies the manifest signature with a pinned and reviewed Anthropic key and the binary checksum from that
manifest, installs into the native layout under `~/.local/share/claude/versions/` and links `~/.local/bin/claude`
only while the path is absent, never running `install.sh`. This keeps `claude doctor` and the upstream updater
consistent with an official installation and records provenance in `sources.tsv`. The trade-off is a pinned key
to maintain [DEC-003].

The upstream updater stays enabled, so the executable is initialize-only: configure installs the pinned, verified
version only when no Claude Code installation exists, and otherwise preserves the existing one, including an
auto-updated copy, and reports its version. Reruns check that `~/.local/bin/claude` resolves into the native
versions directory and that `claude --version` runs, never re-enforcing the pin, which would fight the updater and
downgrade. Versions after the first are verified by Anthropic's updater rather than MirrorOS, a Claude-owned
update channel comparable to user-owned mise under ADR 0036. Disabling the updater was rejected because MirrorOS
has no fast version-bump ring and the setting would not apply to a preserved `~/.claude`. MirrorOS does not force
the release channel; a `stable` preference would live in the initial settings defaults [DEC-004, TODO-001].

## Codex

Codex comes from the Arch `openai-codex` package, built from source by Arch maintainers and updated by pacman, so
no MirrorOS version or update policy is needed; the separate voice package is not declared. Unlike Claude Code,
`~/.codex` receives no initial defaults and stays entirely user-owned [DEC-005].

## Antigravity CLI

Antigravity CLI follows the Claude Code model with a weaker integrity anchor. Google publishes only an unsigned
manifest with a SHA512, so MirrorOS records the reviewed SHA512 of a pinned, versioned tarball (the D-014 recorded
checksum variant) and configure verifies it before extracting the binary to `~/.local/bin/agy`, only while that
path is absent. The self-updater stays enabled, so the executable is initialize-only and reruns only check that
`agy --version` runs. Configure runs neither `install.sh` nor `agy install`, because `~/.local/bin` is already on
the MirrorOS PATH and the subcommand is documented as changing shell settings. An AUR-derived recipe was rejected
because `/usr/bin/agy` conflicts with the self-updater. Configuration under `~/.gemini/antigravity-cli/` and login
through the system keyring stay user-owned [DEC-006]. What `agy install` really does, and whether the updater works
on a configure-placed binary, is verified on the reference VM in a disposable container; an essential side effect
would reopen the decision [TODO-002].

## npm globals and mcporter configuration

`mcporter` and `ccstatusline` share a single data declaration, one exact `name@version` per line as in Pi's
`npm-packages`, and are installed as npm globals in the declared NVM prefix with lifecycle scripts disabled and a
private empty npm configuration, so neither the user's `~/.npmrc` nor the private registry can influence them.
Unlike the `~/.pi` packages, they live in the managed prefix, so configure converges them to the declared versions
on every run and a manual upgrade is reverted; provenance goes to `sources.tsv` [DEC-007, DEC-001].

Because Pi ships skills that call mcporter, MirrorOS also ships a reviewed initial `~/.mcporter/mcporter.json`
with only the `aikido` and `atlassian` servers those skills need. It contains no secrets: the Aikido token is an
environment reference and Atlassian authentication is an OAuth flow kept by `mcp-remote`. The file is created
only while it is absent (file-level, since mcporter creates its own `daemon/` directory) and an existing file is
never merged. The Atlassian setup is added to the skill documentation, which currently points to a missing
README. Token export, OAuth and the Cloud ID remain user actions, and the servers' unpinned `npx -y` launches
are documented rather than pinned [DEC-007].

## markitdown on uv tool

markitdown is the only Python application in P10 and uses `uv tool` as D-038 requires. Configure installs the
declared spec, `markitdown[docx,pdf,pptx]==0.1.9` (the formats in daily use), as the target user on the Arch
interpreter, with uv's interpreter downloads forbidden and its configuration isolated so user indexes cannot
redirect the installation; provenance goes to `sources.tsv`. Every run converges to the declared version and
repairs a broken tool environment with a reinstall, the failure mode already visible on the host after an Arch
Python minor upgrade; the postcondition runs `markitdown --version`. A pre-existing `markitdown` entry point not
managed by uv is never forced: configure reports it and stops with an actionable message, since pip/pipx migration
stays a user action. Anchoring the tool to a uv-managed interpreter was rejected because it adds a second runtime;
the cost is that a future Arch Python 3.15 breaks installation of 0.1.9 until MirrorOS bumps the version.
Transitive dependencies are not pinned [DEC-008].

The configure procedure and `sources.md` must document each recovery case with symptom, cause and exact commands:
a broken environment after a Python upgrade, an unsupported Arch Python, a blocking pip/pipx installation,
user-added extras being reset by a reinstall, and how to inspect the tool state [TODO-003].

## Configure step

All P10 delivery lives in one new step, `workflow/agent-tools`, inserted at position 22 after
`workflow/database-client`, so the canonical order grows to 38 steps. Its position satisfies the NVM dependency of
the npm globals and the `uv` dependency of markitdown, and one `sources.md` holds the provenance of every tool,
default and configuration file. The mcporter configuration stays here rather than in `workflow/pi`, following
P11's preference for dedicated steps; the dependency of the Pi skills on this step is documented in both
`sources.md` files instead of being enforced by ordering [DEC-009].

## Private npm registry flow (Q36)

The private registry flow stays outside the product: the user connects the VPN, refreshes Application Default
Credentials, runs the project script that writes a short-lived token to `~/.npmrc` and installs. P10 documents this
flow in the configure procedure without hosts, scopes, projects or regions, including token renewal, the fact that
configure never reads or changes `~/.npmrc`, and the isolation of configure's own npm installations [DEC-010].

Because the flow relies on delivered parts (VPN plugin and resolver, NVM Node.js, the pinned Google Cloud SDK),
P10 qualifies its compatibility on the reference VM: the full flow passes with the VPN connected and fails
identifiably without it. Private credentials may stay in the VM; summaries, the hub and any versioned evidence stay
identifier-free [DEC-010]. The choice of the VM follows the new hub rule D-039: validations run on the reference VM
unless they depend on T14s hardware, and privacy alone is not a reason to use the laptop [DEC-011].
