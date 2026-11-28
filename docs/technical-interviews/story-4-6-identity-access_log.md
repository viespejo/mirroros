# Story 4.6 P5 — Identity and access (Git + SSH): decision log

Append-only. Hub: `.agents/story-4-6-hub.md`. Inherited decisions: D-004, D-007, D-010, D-015, D-016.
Questions in scope: Q18, Q19/Q33/Q34/Q35, Q20/Q39.

## DEC-001
- **Question**: Which kinds of Git settings belong in MirrorOS-owned portable defaults for every user (Q18)?
- **Context/Nuances**: Candidate groups reviewed: (1) presentation and ergonomics that do not change any operation's
  result (for example `diff.algorithm`, `diff.colorMoved`, `merge.conflictstyle`, `column.ui`, `branch.sort`,
  `tag.sort`, `commit.verbose`, `help.autocorrect`); (2) opinionated workflow keys that change what a command does
  (`pull.rebase`, `push.autoSetupRemote`, `fetch.prune`, `rebase.autoStash`, `rebase.updateRefs`, `rerere.*`,
  `init.defaultBranch`), which Omarchy imposes; (3) integrations with tools MirrorOS installs (mergetool, pager,
  credential helper); (4) identity, signing, `url.*.insteadOf`, personal `includeIf` paths, personal aliases and
  leftovers of uninstalled tools. Sources: host inventory §2 (keys only), Omarchy `config/git/config` (`quattro`),
  Arch `git` 2.56.1-1 file list (ships `git-credential-libsecret` and the built-in `nvimdiff` mergetool, no file
  under `/etc`). The managed shell already exports `EDITOR`/`VISUAL=nvim`, so `core.editor` is redundant;
  `color.ui=auto` is Git's default.
- **User Response**: Exclude group 2 for now.
- **Decision**: A key enters MirrorOS Git defaults only if it is (a) non-secret and non-personal, (b) does not change
  history or remote semantics, (c) references only tools MirrorOS delivers, and (d) is overridable by the user.
  Groups 1 and 3 qualify (group 3 only when the referenced tool is delivered). Group 2 is excluded for now and may
  be admitted later key by key with explicit approval. Group 4 never enters. Keys redundant with Git defaults or the
  managed environment are omitted.
- **Status**: Accepted

## TODO-001
- **Question**: Where do MirrorOS Git defaults live: system `/etc/gitconfig`, managed `~/.config/git/config`, or a
  managed include referenced from `~/.gitconfig`?
- **Status**: Resolved by DEC-002

## TODO-002
- **Question**: Concrete key list and integration packages (`git-delta`, `gh`, `meld`, `libsecret` helper).
- **Status**: Resolved by DEC-003, DEC-004, DEC-005, DEC-006, DEC-010 and DEC-012

## DEC-002
- **Question**: Where do MirrorOS Git defaults live (TODO-001), and how is drift handled?
- **Context/Nuances**: Options: (A) system `/etc/gitconfig`; (B) managed `~/.config/git/config`; (C) managed include
  plus `include.path` in `~/.gitconfig`. Arch `git` 2.56.1-1 ships no file under `/etc`, so no package owns
  `/etc/gitconfig`. With B, on a clean installation `~/.gitconfig` is absent, so the first `git config --global`
  writes into the managed file and the next configure overwrites it, erasing the identity. C mutates a user-owned
  file. A has the lowest precedence, is never written by `git config --global` or by identity setup, and also applies
  to root and other users (harmless under DEC-001). Drift options for A: `cfg_system_file` (a local edit that keeps
  the managed header is overwritten; removing the header makes the file user-owned and untouched) or
  `cfg_tracked_file` (any edit fails as a conflict).
- **User Response**: Yes (A with `cfg_system_file`).
- **Decision**: MirrorOS Git defaults are delivered as system `/etc/gitconfig` through `cfg_system_file` with the
  managed header. User customization belongs in `~/.gitconfig`, which stays entirely user-owned; a header-less
  `/etc/gitconfig` is user-owned and left untouched. Resolves TODO-001.
- **Status**: Accepted

## DEC-003
- **Question**: Does P5 deliver `git-delta` as Git's pager (TODO-002, pager branch)?
- **Context/Nuances**: Host check (key names and yes/no only): no `core.pager`, `pager.*`, `interactive.diffFilter`
  or `delta.*` key at any scope; `GIT_PAGER`/`PAGER` and the Lazygit configuration do not reference delta. The only
  path was fzf-lua's automatic detection (`_preview_pager_fn` when `delta` is executable) in the `git_diff`,
  `git_commits`, `git_bcommits`, `git_blame` and `git_stash` pickers and native code-action/undo previewers, none of
  them mapped; the mapped `git_status` picker sets `preview_pager = false`. The maintainer tried the delta preview
  and rejected its look. Without delta, fzf-lua falls back to Git's colored output; no external Neovim change.
- **User Response**: Not going to use it.
- **Decision**: MirrorOS does not deliver `git-delta`, and `/etc/gitconfig` sets no pager key (`core.pager`,
  `pager.*`, `interactive.diffFilter`); Git keeps its default pager. P5, as owning plan, reclassifies `git-delta`
  from "product" to "out"; the P2 inventory file is not edited (the reclassification lives in this log and the hub).
  Removing it from the host is an optional user action outside the product. No impact on P6.
- **Status**: Accepted

## DEC-004
- **Question**: Does `/etc/gitconfig` configure the merge tool (TODO-002, mergetool branch)?
- **Context/Nuances**: Host (enumerated technical values only): `merge.tool=nvimdiff` (Git built-in),
  `mergetool.keepbackup=false`, plus leftovers: an unused custom `mergetool.nvimdiff4.cmd` (not referenced by
  `merge.tool`), `merge.prompt` (not a valid Git key; the valid one is `mergetool.prompt`) and
  `mergetool.trustexitcode` (undocumented without a tool name). Neovim also has `vim-fugitive` and `gitsigns.nvim`.
  Use of `git mergetool` is sporadic. Without `merge.tool`, Git v2.56.1 `git-mergetool--lib.sh`
  (`list_merge_tool_candidates`) tries GUI tools when `DISPLAY` is set (none delivered), then, with `VISUAL=nvim`
  from the managed shell, `nvimdiff` first; a guessed tool shows a notice and a per-file prompt, and the default
  `mergetool.keepBackup=true` leaves `*.orig` files. Outside the managed shell (root, a Bash TTY) the guess falls
  to `emerge` or `vimdiff`.
- **User Response**: A.
- **Decision**: `/etc/gitconfig` sets `merge.tool=nvimdiff`, `mergetool.keepBackup=false` and
  `mergetool.prompt=false`. The host leftovers (`mergetool.nvimdiff4.cmd`, `merge.prompt`,
  `mergetool.trustexitcode`) are not restored. Meets DEC-001: acts only on `git mergetool`, no history or remote
  semantics, Neovim is installation-delivered, user-overridable.
- **Status**: Accepted

## DEC-005
- **Question**: Is `meld` delivered or configured (TODO-002, `meld` branch)?
- **Context/Nuances**: Inventory class "unconfirmed", P5 decides. With DEC-004 the merge tool is `nvimdiff`, so
  `meld` would only serve as a manual graphical diff viewer. Used rarely; no evidence of daily use. An unconfigured
  `git difftool` guesses with the same algorithm as DEC-004 and reaches `nvimdiff` under `VISUAL=nvim`.
- **User Response**: Not much; A.
- **Decision**: MirrorOS does not deliver `meld`, and `/etc/gitconfig` sets no `diff.tool`. P5 reclassifies `meld`
  from "unconfirmed" to "out" without editing the P2 inventory file. Installing it is a user action outside the
  product.
- **Status**: Accepted

## DEC-006
- **Question**: Does P5 deliver `github-cli` (`gh`), and does `/etc/gitconfig` preconfigure its credential helper
  (TODO-002, `gh` branch)?
- **Context/Nuances**: Host: inventory class "product (login external)"; `~/.config/gh/hosts.yml` present; two
  URL-scoped `gh` credential-helper entries (GitHub, Gist), the shape `gh auth setup-git` writes. With D-007,
  external repositories are public HTTPS clones; the `gh` helper enables HTTPS push to GitHub. Option B
  (helper preconfigured in `/etc/gitconfig`) only saves `setup-git`, which `gh auth login` already offers when HTTPS
  is chosen; its costs: MirrorOS fixes an authentication choice D-008 leaves to the user, it applies to root and
  other users, and removing `gh` breaks HTTPS operations against GitHub. Raised during discussion: a user-level
  `~/.config/git/config` seed (created only when absent, no managed header, user-owned afterwards) would make
  `git config --global` writes, including `setup-git`, land in that single user file when `~/.gitconfig` is absent;
  this does not contradict DEC-002, which rejected a managed (overwritten) user file.
- **User Response**: A.
- **Decision**: P5 delivers the Arch `github-cli` package without configuring it. `/etc/gitconfig` declares no `gh`
  credential helper. `gh auth login` and `gh auth setup-git` are attended user actions (D-008), documented in the
  procedure; the helper lands in the user's Git file.
- **Status**: Accepted

## TODO-003
- **Question**: Does MirrorOS seed a user-owned `~/.config/git/config` (create-only, no managed header), and what
  goes in it (recommendations such as group 2 keys, identity structure for Q19)?
- **Status**: Pending (seeding and its condition resolved by DEC-007; content still open)

## DEC-007
- **Question**: Does MirrorOS seed `~/.config/git/config`, and under which condition (TODO-003)?
- **Context/Nuances**: If `~/.gitconfig` already exists (for example a restored home), seeding the XDG file adds an
  unexpected second file whose values `~/.gitconfig` silently overrides (read later). `cfg_user_file` requires the
  managed header and overwrites, so a create-only mode run as the user (`runuser`) is needed; precedent: `~/.pi`
  initialize-only (plan 02-17). The seed is never updated, so later recommendations do not reach existing users; if
  the user deletes it while `~/.gitconfig` is absent, a rerun recreates it (as with `~/.pi`).
- **User Response**: A.
- **Decision**: Configure seeds a user-owned `~/.config/git/config` (no managed header) only when neither
  `~/.gitconfig` nor `~/.config/git/config` exists; otherwise both are left untouched and reported as user-owned.
  The seed is created as the user and never overwritten or reconciled. Postcondition: at least one user Git file
  exists (`~/.config/git/config` or `~/.gitconfig`); its content is never checked. With the seed present and
  `~/.gitconfig` absent, all `git config --global` writes (including `gh auth setup-git`) land in the seed, so the
  user keeps a single user Git file. Seed content is decided separately.
- **Status**: Accepted

## DEC-008
- **Question**: What role do group 2 (opinionated workflow) keys play in the seed (TODO-003)?
- **Context/Nuances**: Rationale for the split: the managed `/etc/gitconfig` acts silently on every user (root
  included), is updated on every configure run, and can only be declined by overriding each key; the seed is the
  user's visible file, affects only clean installations, is never updated, and commented keys change nothing until
  the user uncomments them. Rule: keys that do not change a command's result go to the managed file (DEC-001); keys
  that change what a command does are only suggested in the seed. Candidates reviewed (list decided separately):
  `pull.rebase` or `pull.ff=only`, `push.autoSetupRemote`, `fetch.prune`, `rebase.autoStash`, `rebase.updateRefs`,
  `rerere.enabled`, `rerere.autoupdate` (leaning out: removes review), `init.defaultBranch`.
- **User Response**: A (commented); asked for the rationale and candidate list, then confirmed.
- **Decision**: The seed carries group 2 keys only as commented recommendations, each with a one-line explanation of
  what it changes; MirrorOS activates none. `/etc/gitconfig` stays free of group 2 keys (DEC-001).
- **Status**: Accepted

## DEC-009
- **Question**: Which commented group 2 recommendations does the seed carry (TODO-003)?
- **Context/Nuances**: Applies DEC-008. `rerere.autoupdate` stages reapplied resolutions without review.
  `pull.rebase` and `pull.ff=only` are mutually exclusive answers to Git's refusal to pull divergent branches.
- **User Response**: Yes.
- **Decision**: The seed carries, commented with a one-line explanation each: `pull.rebase = true` or
  `pull.ff = only` (presented as exclusive alternatives with their difference explained),
  `push.autoSetupRemote = true`, `fetch.prune = true`, `rebase.autoStash = true`, `rebase.updateRefs = true`,
  `rerere.enabled = true` and `init.defaultBranch = main`. `rerere.autoupdate` is excluded.
- **Status**: Accepted

## DEC-010
- **Question**: What happens with the `libsecret` credential helper (TODO-002)?
- **Context/Nuances**: Arch `git` 2.56.1-1 ships `git-credential-libsecret`; gnome-keyring's `login` collection is
  unlocked at SDDM login (Story 4.5) and already used by Chrome (`--password-store=gnome-libsecret` in the managed
  launcher `capabilities/desktop/browser/google-chrome/google-chrome-stable.sh`). Helpers that match a URL (generic
  `credential.helper` and scoped `credential.<url>.helper`) are consulted in configuration order; an empty value
  resets the list. Without `gh auth setup-git`, HTTPS operations against GitHub also go through `libsecret`; with it,
  `gh` writes an empty reset followed by its own helper for `https://github.com`, so `gh` becomes the only GitHub
  helper. The host has no generic helper; non-GitHub hosts were rewritten to SSH. The employer is migrating from
  Bitbucket to GitLab (not used yet); `libsecret` matters there only if HTTPS with a personal token is chosen.
  Choosing where credentials are stored is an authentication choice (D-008).
- **User Response**: B; asked how it interacts with `gh` before `gh auth login`, then confirmed.
- **Decision**: The seed carries `credential.helper = /usr/lib/git-core/git-credential-libsecret` commented, with a
  note that it stores HTTPS tokens for any host in gnome-keyring and that `gh auth setup-git` replaces it for GitHub.
  `/etc/gitconfig` sets no credential helper. Extends DEC-008's commented-recommendation pattern beyond group 2.
- **Status**: Accepted

## DEC-011
- **Question**: How does the user push to the MirrorOS-synchronized external repositories (Neovim, pi-config)?
- **Context/Nuances**: Both are public HTTPS GitHub clones (`capabilities/workflow/{editor,pi}/apply`).
  `cfg_repository_sync` (`capabilities/lib/repositories.sh`) requires on every rerun that
  `git remote get-url origin` equals the HTTPS URL; `get-url` expands `url.*.insteadOf`, so changing `origin` or an
  `insteadOf` rewrite to SSH makes configure fail with `unexpected origin remote`. `pushurl` and `pushInsteadOf`
  affect only pushes and keep the fetch URL intact.
- **User Response**: Yes (record the nuance).
- **Decision**: The recommended push path is HTTPS with `gh` (DEC-006). A user who prefers SSH for pushing must keep
  `origin` on HTTPS and use `git remote set-url --push origin <ssh-url>` per repository or a global
  `url.<ssh-prefix>.pushInsteadOf`; never `set-url origin` or `insteadOf`. The procedure documents this as the
  practical form of D-007.
- **Status**: Accepted

## DEC-012
- **Question**: Which group 1 (presentation and ergonomics) keys does `/etc/gitconfig` carry (TODO-002)?
- **Context/Nuances**: Host uses `merge.conflictstyle=diff3` and `diff.colormoved=default`; the rest are new,
  mostly as in Omarchy. All are overridable and do not change any operation's result (DEC-001).
- **User Response**: Yes (all eight).
- **Decision**: `/etc/gitconfig` sets `merge.conflictStyle = zdiff3` (replacing the host `diff3`),
  `diff.colorMoved = default`, `diff.algorithm = histogram`, `column.ui = auto`, `branch.sort = -committerdate`,
  `tag.sort = version:refname`, `commit.verbose = true` and `help.autocorrect = prompt`, plus the DEC-004 merge
  tool keys. Together with DEC-003, DEC-005, DEC-006 and DEC-010 this resolves TODO-002.
- **Status**: Accepted

## DEC-013
- **Question**: Who collects the primary Git identity, and how (Q19/Q34/Q35)?
- **Context/Nuances**: Use cases: (1) work laptop, primary identity is the work name/email, plus a personal pair for
  personal projects mostly on github.com (the employer does not use GitHub); (2) personal computer, primary identity
  is personal, with per-project configuration for occasional work. Host has one global identity and no `includeIf`.
  `gh auth login` does not set commit authorship; authorship always comes from Git configuration. Omarchy ships
  `omarchy-setup-git` (gum prompts, `git config --global`) and the `setup.config.git` menu row. `gum` is not
  installed on MirrorOS (live ISO only); the VPN precedent prompts in Foot from a panel-launched owned command. The
  fingerprint invitation (`capabilities/system/fingerprint`) is a oneshot user unit after
  `graphical-session.target`, waits up to 30 s for `org.freedesktop.Notifications` (Quickshell), writes its marker
  before notifying (dismissal means no further invitation), and does not delay the session.
  `cfg_user_unit_enable` enables user units through a per-user link in
  `~/.config/systemd/user/<target>.wants/`, so the user can remove it unprivileged; the unit file under
  `/etc/systemd/user` is a tracked system file and is not deleted. Outside the installer, so no ADR (ADR 0006).
- **User Response**: Invitation (fingerprint pattern), self-disable once done, configure checks the marker instead of
  forcing the unit, plus a Setup menu row; prompts in Foot without gum.
- **Decision**: MirrorOS delivers `mirroros-setup-git`, run in Foot, which prompts with Bash `read` (no gum) for the
  primary name and email, prefilled with current values, and writes them with `git config --global`; it is rerunnable.
  A oneshot invitation user unit after `graphical-session.target` follows the fingerprint pattern with marker
  `~/.local/state/mirroros/git-invited`: without a notification server it exits without marker; if a global
  `user.email` already exists it writes the marker without notifying; otherwise it writes the marker, then
  `notify-send --wait` with a "Set up" action that opens the command in Foot. Whenever the marker exists the unit
  disables itself (`systemctl --user disable`). Configure enables the unit only while the marker is absent;
  postcondition: unit enabled or marker present. The shell menu gains Setup > Config > Git (`setup.config.git`,
  adapted from Omarchy) with the closed action `git:setup`. Configure never runs the command; no identity value is
  committed or recorded in evidence.
- **Status**: Accepted

## DEC-014
- **Question**: Is the fingerprint invitation aligned with the self-disable behavior (deviation)?
- **Context/Nuances**: ADR 0030 only requires one invitation per user from a oneshot user unit, so self-disabling
  is compatible. The fingerprint script exits without a marker when no reader is present or prints exist; those
  paths are unchanged, so the unit keeps running there each login (current behavior). `docs/procedures/hardware.md`
  states that removing the marker allows one more invitation; after this change a configure rerun is also needed to
  re-enable the unit. Tests in `tests/capabilities/system/fingerprint.contract.bats` and `hardware-fingerprint.bats`
  cover enablement and the marker.
- **User Response**: Include fingerprint as a small deviation in P5.
- **Decision**: P5 applies the DEC-013 lifecycle to `mirroros-fingerprint-invite.service` as a declared small
  deviation: once its marker exists the unit disables itself; `capabilities/system/fingerprint/apply` enables it only
  while the marker is absent, with the postcondition "enabled or marker present"; the hardware procedure and the
  fingerprint tests are updated together. The no-reader and existing-prints paths are not changed.
- **Status**: Accepted

## TODO-004
- **Question**: How is the secondary identity added (work laptop with a personal identity for github.com projects)?
- **Status**: Resolved by DEC-015

## TODO-005
- **Question**: Does the Setup > Config > Git menu row fit `MirrorMenu.js` rules and ADR 0025 without a new ADR?
  Verify while building the plan.
- **Status**: Resolved by DEC-019 (routine `desktop/shell` change under ADR 0012; no new ADR)

## DEC-015
- **Question**: How is the secondary identity added on the work laptop (TODO-004)?
- **Context/Nuances**: Options reviewed: by remote (`includeIf "hasconfig:remote.*.url:..."`, Git 2.36+), by
  directory (`includeIf "gitdir:..."`), per repository (`git config user.email`). `hasconfig:remote` is evaluated on
  every command, so it applies after `git clone` and after `git init` plus `git remote add`, but not to a commit made
  before the remote exists; the included file must not define remotes. Personal projects are mostly on github.com
  and the employer does not use GitHub, so the remote condition needs no folder layout and also covers this
  repository and the synchronized Neovim and pi-config clones.
- **User Response**: A.
- **Decision**: After the primary identity, `mirroros-setup-git` asks whether to add a different identity for
  github.com repositories (default no). On yes it prompts for name and email, writes them to the user file
  `~/.config/git/identity-github`, and adds, through `git config --global`, `includeIf` entries for
  `hasconfig:remote.*.url:https://github.com/**` and `hasconfig:remote.*.url:git@github.com:**` pointing to that
  file, without duplicating them on reruns; a rerun updates the file. On a personal computer the user answers no;
  occasional work identities are per-repository `git config`, documented in the procedure. Resolves TODO-004.
- **Status**: Accepted

## DEC-016
- **Question**: Which SSH agent does MirrorOS provide (Q20/Q39)?
- **Context/Nuances**: Arch facts (PKGBUILDs, not the host): `gnome-keyring` 1:51.1 (declared by `desktop/portal`)
  depends on `gcr` 3.41.2 and `gcr-4` 4.4.1, which depend on `openssh` 10.6p2, so `ssh`, `ssh-agent` and
  `gcr-ssh-agent` are already installed. gnome-keyring 51 builds without its SSH component (meson `ssh-agent`
  default false; Arch `gcr` builds `-D ssh_agent=false`, "moved to gcr-4"). `gcr-4` ships user units
  `gcr-ssh-agent.socket` (`ListenStream=%t/gcr/ssh`, `ExecStartPost=systemctl --user set-environment
  SSH_AUTH_SOCK=%t/gcr/ssh`) and `gcr-ssh-agent.service`; `openssh` ships user units `ssh-agent.socket`
  (`%t/ssh-agent.socket`, `ConditionEnvironment=!SSH_AGENT_PID`) and `ssh-agent.service` that do not export
  `SSH_AUTH_SOCK`. Neither agent is globally enabled by its package (gnome-keyring `post_install` enables only
  `gnome-keyring-daemon.socket`), so MirrorOS has no active SSH agent today. Genuine two-owner candidates: the two
  agent units and any user-started `ssh-agent` in shell startup files. Host: `gcr-ssh-agent.socket` enabled and
  active but `SSH_AUTH_SOCK` unset in the shell (not effectively used); 4 key pairs; `~/.ssh/config` external.
  Omarchy offers gcr-ssh-agent opt-in (`omarchy-setup-security-ssh-agent`: enable the socket, write
  `SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh` to `~/.config/environment.d/90-gcr-ssh-agent.conf`).
- **User Response**: A.
- **Decision**: MirrorOS provides `gcr-ssh-agent` by default: configure enables `gcr-ssh-agent.socket` for the user
  and sets `SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh` through `environment.d`. The first use of a passphrase-protected
  key opens the graphical `gcr-prompter` dialog with the option to remember the passphrase in the `login` keyring,
  which is unlocked at SDDM login. No new package. Keys, `~/.ssh/config` and host entries stay external; MirrorOS
  never reads or loads keys.
- **Status**: Accepted

## TODO-006
- **Question**: Where does the `SSH_AUTH_SOCK` `environment.d` file live (system or user), and how does configure
  detect the competing owner (`ssh-agent.socket`, user-started agents)?
- **Status**: Resolved by DEC-017

## TODO-007
- **Question**: Verify on the reference VM that the `gcr-prompter` passphrase dialog appears and works under
  Hyprland; if it fails, fall back to OpenSSH `ssh-agent.socket` (option B) through a reopened decision.
- **Status**: Pending

## DEC-017
- **Question**: Where is `SSH_AUTH_SOCK` set, and how does configure detect a competing agent (TODO-006)?
- **Context/Nuances**: A system `/etc/environment.d` file would reach users without the socket enabled, leaving
  `SSH_AUTH_SOCK` pointing to a missing socket. `environment.d` is read when the user manager starts, before uwsm
  starts Hyprland and applications, so it does not depend on the socket's `set-environment` timing (Omarchy
  precedent). `environment.d` accepts `#` comments, so the managed header works with `cfg_user_file`. The Epic 4
  two-owner clause applies; precedent: `cfg_session_agent_unique` (polkit). Parsing arbitrary shell startup files for
  `eval $(ssh-agent)` is unreliable.
- **User Response**: Yes.
- **Decision**: `SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh` is set in the per-user managed
  `~/.config/environment.d/60-mirroros-ssh-agent.conf` through `cfg_user_file`, matching the per-user socket
  enablement. Configure fails with exit 4, naming both owners and the next action, when (1) OpenSSH
  `ssh-agent.socket` or `ssh-agent.service` is enabled globally (`/etc/systemd/user`) or for the user, or (2) another
  `SSH_AUTH_SOCK` assignment exists in `/etc/environment.d/*.conf` or `~/.config/environment.d/*.conf`. User-started
  agents in shell startup files are not detected; the procedure documents them, and the runtime check
  (`ssh-add -l` against the gcr socket) belongs to reference-VM verification. Resolves TODO-006.
- **Status**: Accepted

## DEC-018
- **Question**: Does MirrorOS deliver portable SSH client configuration (Q39)?
- **Context/Nuances**: Host `~/.ssh/config` (keyword counts only): 4 `Host` with `HostName`, `Port`, `User`,
  `IdentityFile` and legacy-algorithm overrides for some aliases; all host-specific, personal or work content.
  `gcr-ssh-agent` preloads key pairs from `~/.ssh` (with `.pub`) and prompts on first use, so `AddKeysToAgent` is not
  needed. Generic options (`ServerAliveInterval`, `HashKnownHosts`) are preferences absent from the host.
- **User Response**: A.
- **Decision**: MirrorOS delivers no SSH client configuration (no `/etc/ssh/ssh_config.d` drop-in, no
  `~/.ssh/config`). `~/.ssh/config`, keys and `known_hosts` are external; the procedure explains restoring them and
  their permissions (`chmod 600` for private keys and `config`). Resolves Q39.
- **Status**: Accepted

## DEC-019
- **Question**: How is P5 organized into configure steps?
- **Context/Nuances**: Content: Git (`github-cli`, `/etc/gitconfig`, seed, `mirroros-setup-git`, invitation unit
  and script), SSH (socket enablement, `environment.d`, competing-owner detection), menu rows in `desktop/shell`.
  `desktop/portal` installs gnome-keyring (and through it `gcr-4` and `openssh`); `desktop/shell` hosts the menu.
  Current granularity: one step per tool (`workflow/node`, `shell`, `tmux`, `editor`, `pi`, `containers`). TODO-005
  finding (code): menu rows belong to `desktop/shell` under ADR 0012; other plans added rows without their own ADR
  (wallpaper, screenshot; fingerprint under ADR 0030) and record provenance in `capabilities/desktop/shell/UPSTREAM.md`.
- **User Response**: A.
- **Decision**: Two new steps, `workflow/git` and `workflow/ssh`, inserted in `CFG_STEPS` after `workflow/editor`
  (after `desktop/portal`, before `desktop/shell`), each with its own `sources.md`. `workflow/ssh` declares `gcr-4`
  in its `packages` for provenance although it arrives as a dependency (shared declaration, D-004). The menu rows
  `setup.config` and `setup.config.git` with closed action `git:setup` are routine `desktop/shell` changes: provenance
  in `UPSTREAM.md` and contract tests, no ADR. Resolves TODO-005.
- **Status**: Accepted

## DEC-020
- **Question**: How is P5 validated?
- **Context/Nuances**: Precedent P4: two configure paths and attended graphical use on the fixed reference VM; final
  clean build plus installation plus configure stays with the last plan (hub validation ledger). The reference VM
  has no fingerprint reader; the T14s has one.
- **User Response**: Yes.
- **Decision**: (1) Bats contract and behavior tests for `workflow/git` and `workflow/ssh` (files, create-only seed,
  marker-aware enablement, two-owner detection, unchanged rerun), `mirroros-setup-git` with simulated input (no
  duplicated `includeIf`), the invitation script, the menu rows and the fingerprint deviation. (2) Reference VM: two
  configure paths (installer target context and running system) with postconditions and an unchanged rerun.
  (3) Reference VM attended graphical session: the Git invitation appears once and the unit ends disabled;
  `mirroros-setup-git` from the invitation and from the menu; primary identity, and secondary identity in a
  repository with a github.com remote, using fictitious values; TODO-007 with a disposable passphrase-protected key
  generated in the VM: `ssh localhost` against the VM `sshd` opens the `gcr-prompter` dialog, `ssh-add -l` lists the
  key, and with "remember" no prompt appears after a new login. (4) T14s attended: the fingerprint invitation
  disables itself after acting. Out of validation: `gh auth login` and real pushes (D-008), final story
  qualification. Evidence records results only: no keys, real identities or key fingerprints.
- **Status**: Accepted

## DEC-021
- **Question**: Where is P5 documented, and which updates accompany it?
- **Context/Nuances**: Precedent: P4 documented its capability in `docs/procedures/configure.md` ("Rootless
  containers", "Compose networks on a VPN"). Hub rules require closure updates to the plan board, decisions,
  cross-plan facts, open questions, validation ledger, risks and changelog, without rewriting other plans' entries.
- **User Response**: Yes.
- **Decision**: (1) `docs/procedures/configure.md` gains "Git identity and SSH agent": `/etc/gitconfig` versus the
  seed and uncommenting recommendations; `mirroros-setup-git`, the invitation and how to receive it again (remove
  the marker, rerun configure), the github.com secondary identity; per-repository identities; `gh auth login` and
  `setup-git` as user actions (D-008); SSH push without changing `origin` (DEC-011); `gcr-ssh-agent`, its dialog and
  "remember"; restoring `~/.ssh` with permissions; the `eval $(ssh-agent)` warning. (2) `docs/procedures/hardware.md`
  corrects the fingerprint marker text (DEC-014). (3) `docs/mvp-scope.md` Development: "Version control" row updated
  (portable Git defaults, `gh`, identity through `mirroros-setup-git`) and a new "SSH agent" row (`gcr-ssh-agent`).
  (4) `capabilities/README.md` lists `workflow/git` and `workflow/ssh`; `capabilities/desktop/shell/UPSTREAM.md`
  records the menu rows' provenance. (5) Hub: §2 P5 row with plan file; §3 new entries for decisions affecting other
  plans (fingerprint deviation affecting Story 4.5/ADR 0030; SSH push without changing `origin` as the practical
  form of D-007); §4 note next to the inventory fact on the `git-delta` and `meld` reclassification (inventory file
  untouched); §5 Q18, Q19/Q33/Q34/Q35 and Q20/Q39 resolved; §7 P5 validation items (reference VM, T14s); §8
  `SSH_AUTH_SOCK` two-owner risk mitigated; §10 changelog.
- **Status**: Accepted
