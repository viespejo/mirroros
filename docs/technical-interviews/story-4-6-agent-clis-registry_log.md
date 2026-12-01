# Story 4.6 P10 — Agent/npm CLIs and private registry check — Decision Log

Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-004, D-008, D-009, D-014, D-035, D-038. Questions in
scope: Q36 and the remaining P10 share of Q25. Candidate list: P6 interview DEC-008/DEC-009
(`story-4-6-runtimes-clis_log.md`). Host facts: `.agents/story-4-6-host-inventory.md` §6 (key-only, D-015/D-016).

## DEC-001
- **Question**: Which tools does P10 deliver?
- **Context/Nuances**: P6 DEC-008 routed `claude`, `codex`, `ccstatusline`, `mcporter`, `markitdown`,
  `mcp-atlassian`, `mcp-server-fetch` and Q36 to P10; P6 DEC-009 excluded `mcp-atlassian` and `mcp-server-fetch`.
  The MirrorOS-owned Pi skills `aikido-mcp` and `atlassian-mcp` call `mcporter`. Key-only host check: the Claude
  Code `statusLine` runs a script under `~/.claude/` that invokes `npx ccstatusline` without a version; ccstatusline
  is an npm global on the host Node.js lines and has its own configuration directory under `~/.config`. Without a
  global copy in the active Node.js prefix, npx would fetch the latest version at run time (network, unpinned,
  subject to the user's npm configuration); this resolution is to be verified on the reference VM.
- **User Response**: Accepted; ccstatusline is needed at Claude Code run time by the configuration to keep.
- **Decision**: P10 delivers `claude`, `codex`, `mcporter`, `markitdown` and `ccstatusline`. ccstatusline is an
  exact-version npm global in the declared NVM prefix (single Node.js line), delivered as a runtime dependency of
  the Claude Code configuration; the existing statusline script needs no change. `mcp-atlassian` and
  `mcp-server-fetch` stay out (P6 DEC-009). Source per tool is decided separately. npm globals are scoped to the
  Node.js line (hub §8): switching lines makes npx fetch again; `node`/`npx` must be on the PATH of the Claude
  Code process. Both are documented, not fixed by P10.
- **Status**: Accepted

## DEC-002
- **Question**: How is the Claude Code configuration delivered?
- **Context/Nuances**: Pi precedent (`capabilities/workflow/pi/sources.md`): executable installed by configure,
  external `pi-config` repository cloned and linked, and sanitized `~/.pi` defaults applied only while `~/.pi` is
  absent (existing path preserved and reported, never reconciled). D-008 keeps credentials, sessions and login
  external; only non-secret configuration may be product-owned. Options: (A) user-owned restore only; (B) `~/.pi`
  model with reviewed initial defaults; (C) external repository like `pi-config`. The maintainer has no Claude
  configuration repository.
- **User Response**: No repository exists; accept B.
- **Decision**: MirrorOS keeps reviewed, sanitized initial Claude Code defaults: a minimal `settings.json`, the
  statusline script and the ccstatusline configuration. Configure applies them only while `~/.claude` is absent;
  `~/.config/ccstatusline` follows the same initialize-only rule. An existing path, including an empty directory
  or a symlink, is preserved without writes inside it and reported. Never included: credentials, sessions,
  `projects/`, history, caches or `~/.claude.json` (account state). Each file is reviewed before inclusion; any
  personal path, name or identifier blocks inclusion. Login stays an attended user action.
- **Status**: Accepted

## TODO-001
- **Question**: What exactly do the Claude Code and ccstatusline initial defaults contain, and how are they
  reviewed and sanitized?
- **Context/Nuances**: Needs a reviewed snapshot of the statusline script, the relevant `settings.json` keys and
  the ccstatusline configuration, without copying personal values (D-015/D-016).
- **Status**: Resolved by DEC-012

## DEC-003
- **Question**: Which source delivers `claude`?
- **Context/Nuances**: No Arch package. npm `@anthropic-ai/claude-code` is officially deprecated as an install
  method, runs a `postinstall` and would tie `claude` to the Node.js line. The official native installer
  (`install.sh` piped to bash) installs into `~/.local/share/claude/versions/<version>` with a `~/.local/bin/claude`
  link, keeps the two newest versions and auto-updates in the background (`latest` or `stable` channel; disabled
  through `DISABLE_AUTOUPDATER` in the settings `env`). Each release publishes a `manifest.json` with per-platform
  SHA256 checksums, signed with the Anthropic release GPG key; signed apt/dnf/apk repositories exist, no pacman
  repository. AUR `claude-code` repackages the official binary with a pinned SHA256 and a wrapper that disables
  updates and the native-install check. Omarchy PR #19917 (merged 2026-11-25) moved its agents to its own package
  repository with the agent updater disabled and a fast release ring. D-014 ranks a verified official binary
  before a reviewed AUR-derived recipe; the agent first proposed the recipe and corrected itself. Costs: the
  Anthropic public key must be pinned in MirrorOS with a reviewed fingerprint; if auto-update stays enabled,
  Claude owns a second update channel after the first install.
- **User Response**: Yes.
- **Decision**: `claude` is delivered as the official binary following the gcloud pattern: configure downloads a
  pinned version, verifies the manifest GPG signature against a pinned, reviewed Anthropic key and the binary
  SHA256 from that manifest, installs it in the native layout (`~/.local/share/claude/versions/<version>`) and
  links `~/.local/bin/claude` only while that path is absent (an existing path is user-owned). `install.sh` is not
  executed. Provenance (version, URL, SHA256, key fingerprint) is recorded in `sources.tsv` and `sources.md`. The
  auto-update policy is decided separately.
- **Status**: Accepted

## DEC-004
- **Question**: Does Claude Code auto-update after delivery, and what does configure enforce on reruns?
- **Context/Nuances**: Auto-update and an enforced pin are incompatible: enforcing the pinned version on every
  run would fight the updater and downgrade. Option B (updater disabled through `DISABLE_AUTOUPDATER` in the
  initial defaults, pin enforced; Omarchy and AUR model) needs a fast version-bump ring MirrorOS does not have,
  and the variable is not set when `~/.claude` already exists (DEC-002 preserves it), so configure could
  downgrade a manually updated copy. Option A matches DEC-002 and the upstream recommendation.
- **User Response**: Yes (option A).
- **Decision**: The upstream updater stays enabled. Configure is initialize-only for the executable: it installs
  the pinned, verified version only when no Claude Code installation exists; an existing installation, including
  an auto-updated one, is preserved and its found version reported. The postcondition checks that
  `~/.local/bin/claude` resolves into `~/.local/share/claude/versions/` and that `claude --version` runs. Later
  versions are verified by the Anthropic updater, not by MirrorOS; this is a Claude-owned update channel,
  analogous to user-owned mise under ADR 0036. MirrorOS does not force the release channel; a `stable` preference
  would belong to the initial `settings.json` defaults (TODO-001).
- **Status**: Accepted

## DEC-005
- **Question**: Which source delivers `codex`, and does `~/.codex` get initial defaults?
- **Context/Nuances**: Arch `extra/openai-codex` 0.172.0 is built from source by Arch maintainers (b2sums,
  `bubblewrap` dependency for sandboxing) and matches the npm version; `openai-codex-voice` is a separate split
  package with audio dependencies. D-014 ranks Arch first; unlike Claude Code there is no conflicting self-updater.
- **User Response**: Yes.
- **Decision**: Declare Arch `openai-codex` through `cfg_packages_ensure` with a package-presence postcondition;
  `openai-codex-voice` is not declared. pacman owns version and updates. `~/.codex` stays user-owned with no
  initial defaults from configure.
- **Status**: Accepted

## DEC-006
- **Question**: Is Antigravity included, and which product and source?
- **Context/Nuances**: Not in the Arch repositories. Three Google products share the name: Antigravity App 2.0
  (Electron desktop app, own updater), Antigravity IDE (VS Code fork) and Antigravity CLI (`agy`, terminal agent).
  P2 had marked `agy` out ("Not used"); the maintainer now wants the CLI. Official `install.sh` reads an unsigned
  JSON manifest (latest version, versioned `storage.googleapis.com` tarball URL, SHA512) over HTTPS, verifies the
  SHA512, copies the binary as a regular file to `~/.local/bin/agy`, then runs `agy install` ignoring failures.
  `agy` self-updates in the background on regular runs. AUR `antigravity-cli` installs `/usr/bin/agy` with a pinned
  SHA256; there the updater could not write, and no documented updater switch was found. The official reference
  describes `agy install` only as "Configure environment paths and shell settings"; a third-party guide says it
  appends `~/.local/bin` to the shell profile. Verification is weaker than for Claude Code (no signature; only a
  hash recorded by MirrorOS at review time, the D-014 gcloud "recorded SHA256" variant). Authentication uses the
  system keyring (gnome-keyring on MirrorOS) with a Google Sign-In fallback.
- **User Response**: The CLI; record now and verify `agy install` in the plan (option B).
- **Decision**: P10 delivers Antigravity CLI (`agy`); App 2.0 and the IDE stay out. This amends the DEC-001 scope,
  and `docs/mvp-scope.md` must reflect it. Configure follows DEC-003/DEC-004: it downloads a pinned versioned
  tarball, verifies the SHA512 recorded in MirrorOS (reviewed against the official manifest), extracts the binary
  to `~/.local/bin/agy` only while that path is absent, and never runs `install.sh` or `agy install`. The updater
  stays enabled; an existing `agy` is preserved and its version reported; the postcondition runs `agy --version`.
  Configuration (`~/.gemini/antigravity-cli/`) and login stay user-owned (D-008). The AUR-derived recipe is
  rejected because it conflicts with the self-updater.
- **Status**: Accepted

## TODO-002
- **Question**: What does `agy install` actually do, and does the updater work on a configure-placed binary?
- **Context/Nuances**: Plan verification task on the reference VM: a disposable rootless Podman container without
  the user's HOME; verify the pinned tarball SHA512, run `agy --version` and `agy install` with controlled `HOME` and
  `SHELL` (bash and zsh), offline and online, and diff HOME recording only paths and change types. If `agy install`
  does anything essential beyond PATH, revisit DEC-006.
- **Status**: Pending

## DEC-007
- **Question**: How are `mcporter` and its configuration delivered?
- **Context/Nuances**: `mcporter` exists only on npm (0.17.1, MIT, no lifecycle scripts; `rolldown` brings
  per-platform native optional dependencies, compatible with `--ignore-scripts`). The MirrorOS-owned Pi skills call
  it as `mcporter` and `npx mcporter`; both resolve a global copy in the active Node.js prefix. Pi delivers those
  skills, which do not work without the mcporter configuration, so the maintainer wants it delivered too. Key-only
  host check: `~/.mcporter/mcporter.json` holds exactly the `aikido` and `atlassian` servers with no literal
  secrets (the Aikido token is an `${AIKIDO_API_KEY}` environment reference; Atlassian has only `command`/`args`,
  its OAuth state lives with `mcp-remote` elsewhere); `~/.mcporter/daemon/` is runtime state. The `aikido`
  definition is documented in `skills/aikido-mcp/README.md`; `skills/atlassian-mcp/SKILL.md` refers to a README that
  does not exist in the repository. Both servers start through unpinned `npx -y` (`@aikidosec/mcp`, `mcp-remote`).
- **User Response**: Yes; deliver the configuration too (no private tokens in it).
- **Decision**: `mcporter` and `ccstatusline` share one declaration (one `name@version` per line, parsed as data, Pi
  `npm-packages` pattern) and are installed as exact-version npm globals in the declared NVM prefix with
  `npm install --global --ignore-scripts` under a private empty npm configuration (no user `~/.npmrc` or private
  registry influence), recorded in `sources.tsv`. Configure converges them to the declared versions on every run
  (MirrorOS owns the version in that prefix; a manual upgrade is reverted); the postcondition checks each installed
  version. MirrorOS keeps a reviewed initial `mcporter.json` with only the `aikido` and `atlassian` servers used by
  the owned skills, derived from the host file and the skill documentation (the Atlassian URL is checked to be the
  public endpoint without organization identifiers; the token appears only as `${AIKIDO_API_KEY}`). Configure
  creates it, and `~/.mcporter` if missing, only while `~/.mcporter/mcporter.json` is absent (file-level, because
  mcporter creates `daemon/` itself); an existing file is preserved, reported and never merged. The `atlassian`
  setup is added to the skill documentation to close the missing README reference. Exporting `AIKIDO_API_KEY`, the
  Atlassian OAuth flow and the Cloud ID stay user actions (D-008). The unpinned `npx -y` server launches are
  documented, not pinned, in P10.
- **Status**: Accepted

## DEC-008
- **Question**: How is `markitdown` delivered on `uv tool` (D-038)?
- **Context/Nuances**: Host: pipx installation of `markitdown[docx,pdf,pptx]` whose venv points to a removed
  interpreter (the Arch Python minor-upgrade breakage recorded by P11). PyPI markitdown 0.1.9 requires Python
  `>=3.10,<3.15`; Arch ships 3.14. P11 chose the Arch interpreter over uv-managed Python; anchoring the tool to a
  uv-managed 3.14 would survive Arch upgrades but download a second runtime. `uv tool install` refuses to replace an
  executable it does not manage unless forced.
- **User Response**: Yes; the different cases must be well documented.
- **Decision**: Configure, as the target user, runs `uv tool install` of the declared spec
  (`markitdown[docx,pdf,pptx]==0.1.9`, kept in a data file) on the Arch interpreter with `UV_PYTHON_DOWNLOADS=never`
  and isolated uv configuration (`UV_NO_CONFIG=1`, inherited index variables cleared), recording provenance in
  `sources.tsv`. On every run it converges to the declared version and reinstalls with `--reinstall` when the tool
  environment is broken; the postcondition runs `markitdown --version`. An existing `~/.local/bin/markitdown` not
  managed by uv is never forced: configure reports it as user-owned and fails with an actionable message
  (pip/pipx migration stays a user action, D-038). When Arch moves to Python 3.15, installing 0.1.9 fails with an
  actionable message until MirrorOS bumps the version. Transitive dependencies are not pinned. The configure
  procedure and `sources.md` document how to resolve each case (TODO-003).
- **Status**: Accepted

## TODO-003
- **Question**: Which markitdown recovery cases must the configure procedure document?
- **Context/Nuances**: Required by the maintainer in DEC-008. At least: (1) environment broken after an Arch Python
  minor upgrade: configure repairs it; manual equivalent `uv tool install --reinstall` of the declared spec;
  (2) Arch Python outside the supported range: configure fails; wait for or contribute the MirrorOS version bump,
  or, as an explicit user-owned workaround, anchor the tool to a uv-managed interpreter, noting that it downloads a
  second runtime and that the next configure run reinstalls the declared spec on the Arch interpreter;
  (3) pre-existing pip/pipx `markitdown` blocking `~/.local/bin/markitdown`: remove it (`pipx uninstall markitdown`
  or remove the stale entry point) and rerun configure; (4) user-added extras or `--with` packages: kept while the
  version matches and the environment works, reset to the declared spec by any configure reinstall; (5) how to
  inspect the state (`uv tool list`, `uv tool dir`, interpreter in use). Each case states the symptom, cause and
  exact commands; no personal paths.
- **Status**: Pending

## DEC-009
- **Question**: Which configure step delivers P10?
- **Context/Nuances**: npm globals need `workflow/node` (NVM, position 8); markitdown needs `uv` from
  `workflow/toolchains` (position 19); `codex` needs only pacman; the mcporter configuration serves the skills of
  `workflow/pi` (position 14) without an ordering dependency (skills need mcporter only when used). P11 added its own
  steps rather than growing `workflow/pi`, already the most complex step. Option B placed mcporter and
  `mcporter.json` in `workflow/pi`.
- **User Response**: A.
- **Decision**: A new step `workflow/agent-tools` at position 22, after `workflow/database-client` (canonical order
  becomes 38 steps), delivers `codex`, `claude`, `agy`, the npm globals (`mcporter`, `ccstatusline`), markitdown, the
  Claude Code and ccstatusline initial defaults and the initial `mcporter.json`, with a single `sources.md`. The Pi
  skills' dependency on this step is documented in both `sources.md` files.
- **Status**: Accepted

## DEC-010
- **Question**: What does P10 deliver and verify for the private npm registry flow (Q36)?
- **Context/Nuances**: Key-only host check: `~/.npmrc` holds tokens only (public npm, one Artifact Registry-like
  host, three other hosts) with no scope or default registry keys; scopes live in project `.npmrc` files. The
  maintainer confirmed the flow: VPN, `gcloud auth application-default login`, a project script running
  `npx google-artifactregistry-auth` (short-lived token written to `~/.npmrc`), then `npm install`. The flow is a
  user action (D-008) but depends on MirrorOS-delivered parts: VPN plugin and systemd-resolved DNS (Story 4.4,
  ADR 0024), NVM Node.js/npm (plan 02-17), the pinned Google Cloud SDK (P11) and the npm isolation of configure
  (Pi, DEC-007). The check is a compatibility qualification, not a product feature test. Nothing in it depends on
  T14s hardware. Whether the three other tokens are still used was not answered; they stay user state.
- **User Response**: Hypothesis correct; no product delivery; keep a light check, on the reference VM.
- **Decision**: No product delivery. The configure procedure documents the flow and its limits without
  identifiers (hosts, scopes, projects, regions): token expiry and renewal by rerunning the project script,
  `~/.npmrc` as user state never read or changed by configure, and configure npm installations isolated from the
  private registry and tokens. Qualification runs on the reference VM: VPN connected through the delivered
  OpenConnect plugin, delivered SDK and NVM Node.js, full flow passing and an identifiable failure without VPN.
  Private credentials may remain in the VM at the maintainer's discretion; records outside the VM (summary, hub,
  versioned evidence) stay identifier-free. The hub P10 ledger item moves from T14s to the reference VM (D-039).
- **Status**: Accepted

## DEC-011
- **Question**: Where are Story 4.6 validations run (hub decision D-039)?
- **Context/Nuances**: Earlier plans sent non-hardware checks to the T14s to avoid private state in the reference
  VM. The maintainer has no problem with private state in the VM and sees no difference for such checks.
- **User Response**: Use the VM unless the check depends on hardware; make it explicit in the hub.
- **Decision**: Hub D-039: Story 4.6 validations run on the reference VM by default; the T14s is used only when the
  check depends on its hardware (devices, firmware, KVM or GPU). Privacy is not a reason to use the T14s: private
  state (corporate VPN, credentials) is accepted in the VM; versioned files and the hub stay identifier-free.
  Applies to plans not yet started (P12, P7) through their own interviews, without rewriting their entries;
  closed plans' validations are unchanged.
- **Status**: Accepted

## DEC-012
- **Question**: Which items form the Claude Code initial defaults (resolves TODO-001)?
- **Context/Nuances**: Key-only listing of the host `~/.claude`. Private or generated state: `.credentials.json`,
  `daemon*`, `history.jsonl`, `projects/`, `sessions/`, `session-env/`, `shell-snapshots/`, `file-history/`,
  `cache/`, `paste-cache/`, `downloads/`, `jobs/`, `telemetry/`, `backups/`, `stats-cache.json`, `.last-*`,
  `settings.json.bak`, and the server-synced, signed `policy-limits*` and `remote-settings*`. Candidates:
  `settings.json` (`permissions.deny` with 26 rules, model and effort preferences, `modelSettings`, `tui`,
  `editorMode`, `disable*`/`*Enabled` flags, `statusLine`, `enabledPlugins` with 1 entry, `disabledMcpjsonServers`
  with 4 entries), `statusline-wrapper.sh` and `statusline-command.sh`, `~/.config/ccstatusline/settings.json`,
  `CLAUDE.md`, `commands/`, `skills/`, and `plugins/` (marketplace state). Shipping only `enabledPlugins` would
  enable an uninstalled plugin.
- **User Response**: Yes.
- **Decision**: Initial defaults, each subject to review: `settings.json`, both statusline scripts, the
  ccstatusline `settings.json`, `CLAUDE.md`, `commands/` and `skills/` (equivalent to the `~/.pi`
  `APPEND_SYSTEM.md`, prompts and skills). Excluded: all private or generated state listed above, `plugins/` and
  the `enabledPlugins` key (plugin installation documented as a user action), and `disabledMcpjsonServers` when its
  names identify work servers. Review during implementation follows the Pi precedent: a snapshot reviewed file by
  file for personal paths, names, work identifiers and licensing; any file that cannot be sanitized is dropped.
- **Status**: Accepted
