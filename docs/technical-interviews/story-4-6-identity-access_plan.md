# Story 4.6 P5 — Identity and access (Git + SSH): consolidated plan

Current design state. Decisions are traced to `story-4-6-identity-access_log.md`.

## Portable Git defaults (Q18)

MirrorOS delivers a small set of portable Git defaults that every user receives and can override. Admission is
governed by a four-part rule: a key must be non-secret and non-personal, must not change history or remote
semantics, may reference only tools that MirrorOS itself delivers, and must remain overridable by the user. In
practice this admits presentation and ergonomics keys and tool-integration keys whose tool is delivered, while
opinionated workflow keys such as `pull.rebase`, `push.autoSetupRemote`, `fetch.prune`, `rebase.*`, `rerere.*` and
`init.defaultBranch` stay out for now and can only be admitted one by one with explicit approval. Identity, signing,
URL rewrites, personal `includeIf` paths and personal aliases never become MirrorOS content, and keys that only
restate Git's own defaults or the managed environment (`color.ui=auto`, `core.editor`) are omitted [DEC-001].

The defaults live in the system-level `/etc/gitconfig`, delivered through `cfg_system_file` with the managed header.
No Arch package owns that path, it has Git's lowest precedence, and neither `git config --global` nor identity setup
ever writes to it, so `~/.gitconfig` stays entirely the user's file for customization and identities. A user-level
file was rejected because on a clean installation the first `git config --global` would write into the managed file
and the next configure run would erase it; an include line was rejected because it mutates a user-owned file. A
local edit that keeps the managed header is overwritten on the next run, and removing the header hands the file to
the user, who then owns it untouched [DEC-002].

No pager is configured: `git-delta` is not delivered and Git keeps its default pager. On the host delta was wired
neither to Git nor to Lazygit; its only path was fzf-lua's automatic detection in unmapped Neovim pickers, and the
maintainer rejected its look, so P5 reclassifies it from the inventory's "product" to "out" without touching the P2
inventory file. Neovim needs no change because fzf-lua falls back to Git's colored output [DEC-003].

Merge conflicts resolved through `git mergetool` use Git's built-in `nvimdiff`: `/etc/gitconfig` sets
`merge.tool=nvimdiff`, `mergetool.keepBackup=false` and `mergetool.prompt=false`. Git would already guess `nvimdiff`
from the managed `VISUAL=nvim`, but the explicit setting removes the guess notice, the per-file prompt and the
`*.orig` files, and keeps the result independent of `VISUAL`/`EDITOR` outside the managed shell. Host leftovers (an
unused custom `nvimdiff4` command, the invalid `merge.prompt` and the tool-less `mergetool.trustexitcode`) are not
restored. Usage is sporadic, so this is a convenience default rather than a workflow commitment [DEC-004].

No graphical diff tool is delivered: `meld` is reclassified from "unconfirmed" to "out" and no `diff.tool` is set,
since an unconfigured `git difftool` reaches `nvimdiff` through the same guess under `VISUAL=nvim` [DEC-005].

The GitHub CLI is delivered as the Arch `github-cli` package and left unconfigured: `/etc/gitconfig` declares no
`gh` credential helper, and `gh auth login` with `gh auth setup-git` stay attended user actions documented in the
procedure, so the helper lands in the user's own Git file. Preconfiguring the helper system-wide was rejected because
`gh auth login` already offers `setup-git`, and a system helper would fix an authentication choice D-008 leaves to
the user, reach root and other users, and break HTTPS operations against GitHub if `gh` were removed [DEC-006].

The complete managed `/etc/gitconfig` therefore holds eight presentation keys, `merge.conflictStyle = zdiff3`
(an improved form of the host's `diff3`), `diff.colorMoved = default`, `diff.algorithm = histogram`,
`column.ui = auto`, `branch.sort = -committerdate`, `tag.sort = version:refname`, `commit.verbose = true` and
`help.autocorrect = prompt`, plus the three merge tool keys; it has no pager, diff tool, credential helper or
workflow key [DEC-012, DEC-004].

Alongside the system defaults, configure seeds a user-owned `~/.config/git/config` without a managed header, but
only when neither `~/.gitconfig` nor `~/.config/git/config` exists; any existing user file is left untouched and
reported as user-owned. The seed is created as the user, never overwritten or reconciled, and recreated on a rerun
only if the user removed it and still has no `~/.gitconfig`, following the `~/.pi` initialize-only precedent. Because
Git writes `--global` changes to the XDG file when `~/.gitconfig` is absent, every later write, including
`gh auth setup-git`, lands in this one file, so a clean installation ends with exactly one MirrorOS-managed system
file and one user file. Configure only checks that a user Git file exists, never its content, and later changes to
the seed never reach existing users [DEC-007].

The seed is also where opinionated workflow keys may appear, but only commented out, each with a one-line note on
what it changes; MirrorOS activates none of them. The split follows visibility and consent: the managed system file
acts silently on every user, root included, and can only be declined key by key, so it carries only keys that do not
change a command's result, while the seed is the user's own visible file, touches only clean installations and
changes nothing until the user uncomments a line [DEC-008]. The commented recommendations are `pull.rebase = true` or
`pull.ff = only`, shown as exclusive alternatives with their difference explained, `push.autoSetupRemote = true`,
`fetch.prune = true`, `rebase.autoStash = true`, `rebase.updateRefs = true`, `rerere.enabled = true` and
`init.defaultBranch = main`; `rerere.autoupdate` stays out because it stages reapplied resolutions without review
[DEC-009]. The seed also offers, commented, the `libsecret` credential helper with a note that it keeps HTTPS tokens for
any host in the gnome-keyring `login` collection already unlocked at SDDM login and used by Chrome, and that
`gh auth setup-git` replaces it for GitHub because `gh` resets the helper list for that URL. It is relevant mainly if
the user picks HTTPS tokens for the work GitLab; `/etc/gitconfig` declares no credential helper because the storage
of credentials is the user's authentication choice under D-008 [DEC-010]. The rest of the seed content, notably the
identity structure, is still open [TODO-003].

Pushing to the external repositories that configure synchronizes (Neovim, pi-config) goes over HTTPS with `gh` by
default. Because every configure rerun requires `origin` to resolve to the recorded HTTPS URL, and `get-url` expands
`insteadOf`, a user who prefers SSH must change only the push side, with a per-repository push URL or a global
`pushInsteadOf`; the procedure documents this as the practical form of D-007 [DEC-011]. The remaining concrete key list and the
`libsecret` credential helper are still open [TODO-002].

## Git identities (Q19/Q33/Q34/Q35)

The primary identity is collected after installation by a MirrorOS-owned `mirroros-setup-git` command that runs in
Foot, like the VPN connection command, and prompts with plain Bash `read` (gum is not installed on MirrorOS) for a
name and email, prefilled with the current values and written with `git config --global`, so they land in the seeded
user file. A one-time invitation follows the fingerprint pattern: a oneshot user unit after
`graphical-session.target` waits for Quickshell's notification server, writes the `git-invited` marker before
notifying so a dismissal is final, skips the notification when a global `user.email` already exists, and offers a
"Set up" action that opens the command in Foot. Unlike the original pattern, the unit disables itself once the marker
exists, and configure enables it only while the marker is absent, so nothing keeps running after the work is done;
the unit file itself stays delivered under `/etc/systemd/user`. The command stays reachable from a Setup > Config >
Git menu row adapted from Omarchy. Collection never enters the installer, so no ADR is needed, configure never runs
the command, and no identity value reaches the repository or evidence. `gh auth login` does not change commit
authorship, which always comes from Git configuration [DEC-013].

As a declared small deviation, the fingerprint invitation adopts the same self-disable lifecycle and marker-aware
enablement, with its procedure text and tests updated together; its no-reader and existing-prints paths stay as they
are [DEC-014].

A secondary identity serves the work laptop, where the primary identity is the work one and personal projects
live on github.com, which the employer does not use. After the primary pair, the command offers (default no) a
different identity for github.com repositories, stores it in the user file `~/.config/git/identity-github`, and adds
through `git config --global` two `includeIf` entries keyed on a github.com remote, HTTPS and SSH forms, without
duplicating them on reruns. Selecting by remote rather than by directory needs no folder convention and also covers
this repository and the synchronized Neovim and pi-config clones; the only gap is a commit made before any remote
exists. On a personal computer the user declines it, and occasional work in a single repository uses per-repository
`git config`, documented in the procedure [DEC-015].

The menu row is a routine `desktop/shell` change under ADR 0012, like the earlier wallpaper, screenshot and
fingerprint rows: its provenance goes to the shell's `UPSTREAM.md` with contract tests, and no new ADR is needed
[DEC-019].

## SSH agent ownership (Q20/Q39)

MirrorOS provides the GNOME `gcr-ssh-agent` by default. It is already installed, because `gnome-keyring`, declared
by the portal step, depends on `gcr-4`, which depends on `openssh`; gnome-keyring 51 itself no longer carries an SSH
component. No package enables either agent globally, so today MirrorOS has none active. Configure enables
`gcr-ssh-agent.socket` for the user and sets `SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/gcr/ssh` through `environment.d`; the
first use of a passphrase-protected key opens the graphical `gcr-prompter` dialog, which can remember the
passphrase in the `login` keyring already unlocked at SDDM login. No package is added, and keys, `~/.ssh/config` and
host entries remain external user state that MirrorOS never reads or loads [DEC-016].

The variable lives in the per-user managed `~/.config/environment.d/60-mirroros-ssh-agent.conf`, matching the
per-user socket enablement; a system-wide file was rejected because it would point other users at a socket they do
not have. Reading it from `environment.d` makes it available before uwsm starts Hyprland, independent of when the
socket exports it. Configure implements the Epic 4 two-owner clause for the agent role, in the style of the polkit
agent check: it fails with exit 4, naming both owners and the next action, when OpenSSH's `ssh-agent.socket` or
`ssh-agent.service` is enabled globally or for the user, or when another `environment.d` file assigns
`SSH_AUTH_SOCK`. Agents started from shell startup files cannot be detected reliably; the procedure documents them,
and the runtime `ssh-add -l` check belongs to reference-VM verification [DEC-017]. No SSH client configuration is delivered, neither a system drop-in nor `~/.ssh/config`: the host's client settings
are all host-specific, the agent already preloads key pairs so `AddKeysToAgent` is unnecessary, and keys,
`~/.ssh/config` and `known_hosts` are external state whose restoration and permissions the procedure explains
[DEC-018].

The dialog must be verified on the reference VM under Hyprland; a
failure reopens the decision toward OpenSSH's agent [TODO-007].

## Step layout

P5 adds two configure steps, `workflow/git` and `workflow/ssh`, placed after `workflow/editor` so that they run after
`desktop/portal` has installed gnome-keyring with `gcr-4` and `openssh`, and before `desktop/shell`, which receives
the Setup > Config > Git rows with the closed `git:setup` action. Each step has its own `sources.md`; the SSH step
declares `gcr-4` explicitly for provenance even though it arrives as a dependency, a shared declaration allowed by
D-004 [DEC-019].

## Validation and hub updates

Automated bats tests cover both new steps, including the create-only seed, marker-aware enablement, the two-owner
detection and an unchanged rerun, as well as `mirroros-setup-git` with simulated input and no duplicated `includeIf`,
the invitation script, the menu rows and the fingerprint deviation. On the fixed reference VM, configure runs through
both execution contexts, the installer target and the running system, with postconditions and an unchanged rerun, as
P4 did. An attended graphical session on the same VM then checks that the Git invitation appears once and leaves its
unit disabled, that the command works from the invitation and the menu, and that primary and github.com secondary
identities resolve with fictitious values; it also settles the agent dialog with a disposable passphrase key
generated in the VM, using `ssh localhost`, `ssh-add -l`, and a new login to confirm the remembered passphrase. The
T14s, which has a reader, checks that the fingerprint invitation disables itself. GitHub login, real pushes and the
final story qualification stay out, and evidence records results only, never keys, real identities or key
fingerprints [DEC-020, TODO-007].

User-facing documentation lands in a new "Git identity and SSH agent" section of the configure procedure, next to
P4's rootless containers section. It covers the managed system file versus the seed and its commented
recommendations, the setup command, how to receive the invitation again, the github.com secondary identity and
per-repository identities, GitHub login as a user action, pushing over SSH without touching `origin`, the agent
dialog and its remember option, restoring `~/.ssh` with correct permissions, and the warning against starting
another agent from shell startup files. The same change corrects the fingerprint marker text in the hardware
procedure, updates the Development rows of the MVP scope (version control, and a new SSH agent row), lists the two
steps in the capabilities README, and records the menu rows' provenance in the shell's `UPSTREAM.md`. The hub
receives the P5 board row, decision entries for the fingerprint deviation and the push-side SSH rule, a note on the
`git-delta` and `meld` reclassification beside the inventory fact, the resolved questions, the validation items, the
mitigated `SSH_AUTH_SOCK` two-owner risk and the changelog [DEC-021].
