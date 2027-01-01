# Configure capabilities

`operations/configure` coordinates bounded Bash steps over native Arch and application configuration, following
[ADR 0010](../docs/adr/0010-environment-configuration-mechanism-and-scope.md). This tree owns the steps and shared
helpers, not the installer or independent readiness verification. See the [configure procedure](../docs/procedures/configure.md)
for invocation, effects, evidence, and recovery.

## Step contract and order

`configure-steps` is an explicit Bash `CFG_STEPS` array of paths relative to this directory. There is no discovery,
dependency graph, or resume state. The current order is:

1. `visual/theme`: the published Osaka Jade (`default`) and Tokyo Night (`tokyo-night`) dark themes, backgrounds, native GTK3/GTK4 palette colors, and the `theme-set` command for session selection.
2. `visual/gtk4`: shared native GTK4 CSS/resources, published outside the selectable-theme catalog, and the native `MirrorOS-<theme>` GTK4 lookup entry under `/usr/share/themes` and icon theme (the neutral default-device check and generated folder, file-type and device icons) under `/usr/share/icons`.
3. `visual/gtk3`: shared native GTK3 CSS and widget assets, and the native `MirrorOS-<theme>` GTK3 lookup entry under `/usr/share/themes`.
4. `visual/typography`: Fontconfig, JetBrainsMono Nerd Font, Liberation and Noto Color Emoji, and the owned generic-family policy `/etc/fonts/conf.d/55-mirroros-typography.conf` ([sources](visual/typography/sources.md)).
5. `desktop/terminal`: Foot, the `mirroros-launch` application launcher, the approved native terminal defaults, Nerd Font Mono and emoji glyphs.
6. `desktop/portal`: the desktop portal frontend, the GTK backend, gnome-keyring and dconf; the system `mimeapps.list`, the compiled dark `color-scheme`, `MirrorOS-default` `gtk-theme` and `icon-theme`, and Adwaita `cursor-theme` dconf defaults and the read-only `portal-check` session command. Portal changes take effect at the next login.
7. `desktop/files`: Strata from a reviewed local recipe with its FileManager1 and FileChooser integrations, `xdg-user-dirs`, the `files-cwd` command, the initialize-only theme bridge and first-launch offer suppression; it fails while another package also owns `org.freedesktop.FileManager1`.
8. `desktop/browser`: Google Chrome from Google's verified stable channel, built unprivileged when the MirrorOS package is missing; the graphical-login check and daily user timer are enabled without activation ([ADR 0032](../docs/adr/0032-chrome-supply-chain-and-update-flow.md)).
9. `workflow/node`: the user's NVM release and the declared Node.js runtime, with its managed environment file.
10. `workflow/shell`: Zsh as the interactive shell with its approved native startup files, Zplug and identified plugin sources, shell tools, and the Starship initialization for bash.
11. `workflow/tmux`: tmux with the approved native defaults, TPM and identified plugin sources, the compiled tmux-thumbs helper, and Sesh from a reviewed local recipe.
12. `workflow/editor`: Lazygit and the editor prerequisites, the `vim` wrapper, the external Neovim configuration cloned at `~/code/nvim` and linked from `~/.config/nvim`, with its locked plugins, tools and parsers prepared.
13. `workflow/git`: Git and GitHub CLI, portable system defaults, a create-only user seed, and an attended identity command with a one-time invitation ([sources](workflow/git/sources.md)).
14. `workflow/ssh`: enable-only GCR SSH agent socket and managed per-user socket address; configure refuses competing owners ([sources](workflow/ssh/sources.md)).
15. `workflow/shared-skills`: initialize-only shared skills for Pi and Claude ([sources](workflow/shared-skills/sources.md)).
16. `workflow/pi`: ffmpeg, the external pi-config cloned at `~/code/pi-config`, the Pi executable in the user's NVM prefix and the pi-config runtime dependencies, the identified Google Cloud CLI archive under `~/.local/opt`, with the `pi-editor` and `gcloud` launcher links and the initialize-only `~/.pi` defaults, npm packages and links to the shared skills.
17. `workflow/containers`: Arch rootless Podman, Docker CLI shim, Compose and notice marker ([sources](workflow/containers/sources.md)). Checks subordinate IDs without allocating them, enables only the selected user's packaged socket offline, and checks listening and API inactivity in running context without connecting to the API.
18. `workflow/virtualization`: QEMU desktop and OVMF for graphical and headless use, plus `remote-viewer` for SPICE; package-only, with no group changes ([sources](workflow/virtualization/sources.md)).
19. `workflow/dev-tools`: Cosign, Gitleaks, ShellCheck and Bats ([sources](workflow/dev-tools/sources.md)).
20. `workflow/utilities`: netcat, dig, lsof, strace, wget, rsync, pv, yq, xorriso and mitmproxy ([sources](workflow/utilities/sources.md)).
21. `workflow/toolchains`: Arch Go, Python and uv ([sources](workflow/toolchains/sources.md)).
22. `workflow/cloud-tools`: Arch Helm and Terraform ([sources](workflow/cloud-tools/sources.md)).
23. `workflow/database-client`: HeidiSQL from a reviewed local recipe ([sources](workflow/database-client/sources.md)).
24. `workflow/agent-tools`: Arch Codex, pinned NVM npm globals, markitdown on uv, and initialize-only mcporter configuration ([sources](workflow/agent-tools/sources.md)).
25. `system/audio`: PipeWire stack, playerctl, owned volume/media commands, enable-only user audio units and the approved A2DP preference.
26. `system/bluetooth`: BlueZ and bluetoothctl; enable bluetooth.service and start it only if inactive and the Bluetooth subsystem exists.
27. `system/power`: UPower, brightnessctl, power-profiles-daemon and libnotify; owned brightness/profile/watcher commands, enable-only user watcher, and tracked power-key policy with bounded logind reload.
28. `system/fingerprint`: fprintd and libfprint; the managed `polkit-1` and `sudo` PAM stacks with the `lid-closed` clamshell gate before `pam_fprintd`, the `tmux-remote` gate for `sudo` ([ADR 0056](../docs/adr/0056-remote-tmux-gate-for-sudo-fingerprint.md)), the owned reader, enrollment and invitation commands, and the enable-only one-time invitation user unit ([ADR 0030](../docs/adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)).
29. `system/network`: NetworkManager/systemd-resolved DNS integration, local stub, private migration/recovery and isolated target DNS; profiles and public provider unchanged ([ADR 0024](../docs/adr/0024-networkmanager-resolved-dns-integration.md)).
30. `system/vpn`: NetworkManager OpenConnect plugin and registration check; no corporate profile or authentication.
31. `system/tailscale`: Arch Tailscale, telemetry opt-out, bounded polkit service controls, and the exit-node pause command ([ADR 0037](../docs/adr/0037-tailscale-service-control-and-panel.md)); configure never changes service state or grants an operator.
32. `system/keyboard`: Kanata from a reviewed local recipe that also ships the dedicated `mirroros-kanata` user, the udev grant of the built-in i8042 keyboard and `/dev/uinput`, the `uinput` modules-load entry, the never-enabled session-bound `mirroros-kanata@.service` and its polkit rule; the Ferris map, the `keyboard-mode` command and the enable-only mode restore user unit ([ADR 0033](../docs/adr/0033-session-bound-keyboard-remapping-with-kanata.md)). Nothing is started and the user joins no group.
33. `system/maintenance`: `pacman-contrib` and `pacutils` for the read-only Arch update preflight, and the tracked maintenance notice service and timer under `/etc/systemd/user`, with the timer enabled for the selected user without activation ([ADR 0039](../docs/adr/0039-installed-system-maintenance-boundary.md), [sources](system/maintenance/sources.md)).
34. `desktop/compositor/providers/hyprland`: session, keyboard module, hardware bindings, runtime-only display command, greeter, session selection, the Hyprland portal backend with its `hyprland-portals.conf` preferences, and the portal-dialog window rules.
35. `desktop/screenshot`: the tracked provider-neutral screenshot command, argument validation, backend supervision, journal diagnostics and actionable failure notifications.
36. `desktop/clipboard`: cliphist, wl-clipboard and fzf; the RAM-only `clipboard-history` command and two enable-only user watchers bound to `graphical-session.target`.
37. `desktop/shell`: Quickshell, the reviewed shell runtime with its hosted polkit authentication agent ([ADR 0030](../docs/adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)) and its user unit enabled for the selected user, and the read-only `polkit-check` command; it fails while a listed competing polkit agent is started by an active autostart entry or an enabled user unit.
38. `desktop/reminders`: jq, the freedesktop sound theme and the owned `reminder` command over transient user timers.
39. `desktop/lock`: hyprlock and hypridle with native lock and idle configuration, enabled for the selected user.
40. `visual/branding`: the shared MirrorOS wordmark SVG and the PNG rendered from it under `/usr/share/mirroros/branding`.
41. `system/memory`: zram-generator and the tracked zram, reclaim and transparent huge page settings selected from the installed RAM, the systemd drop-ins that protect the session and contain applications, the notice service for memory kills and crashes, the service that turns a MirrorOS swapfile on only to hibernate, the GPU memory limit of integrated graphics, and `systemd-oomd` enabled without starting; only the reclaim values apply at once, on a running system ([ADR 0057](../docs/adr/0057-memory-policy-by-installed-ram.md), [sources](system/memory/sources.md)).
42. `system/boot-splash`: Plymouth, the static MirrorOS theme, the `plymouth` hook drop-in, the `quiet splash`
    overlay of the recognized boot configuration, and the regenerated boot images ([ADR 0014](../docs/adr/0014-native-login-and-boot-presentation.md)).
43. `desktop/login`: SDDM with the MirrorOS theme, uwsm, an explicit generic font provider, and enable-only graphical login.

`visual/theme/omarchy-bridge` is a shared initialize-only preparation invoked by theme consumers through
`cfg_user_script`, independently of Strata's first-launch marker. It creates an absent bridge atomically, accepts
an identical bridge unchanged and preserves conflicting state with failure. The neutral screenshot command
supervises the provider-owned `/usr/share/mirroros/compositor/screenshot-backend`; see
[screenshot sources](desktop/screenshot/sources.md) for its interface and diagnostic contract.

The [hardware procedure](../docs/procedures/hardware.md) records terminal paths, effects, recovery and the
three-environment validation matrix. The system steps precede their Hyprland bindings. Running checks
require effective system state; target checks require declared files and unit links, without live activation.
Absent hardware is not a failed configuration or a fabricated reading. A present Bluetooth subsystem requires
an active service; an absent subsystem leaves the unit enabled and reports unavailable. User audio and the
power watcher take effect at the next login, not during configure. Provenance belongs to each step's
`sources.md` and the provider's `UPSTREAM.md`; only the evidence-approved A2DP tuning is delivered.

Each step supplies:

- `apply`: sourced by the coordinator in a fresh subshell with `set -Eeuo pipefail`. Its opening comments state
  prerequisites, expected context variables, and postconditions. It ends with `cfg_require` checks.
- `packages`: official repository declarations, validated for all steps before convergence starts.
- Only the native configuration files that capability needs, next to `apply`.

The coordinator supplies `STEP_DIR`, `CONFIGURE_CONTEXT`, `CONFIGURE_ROOT`, `TARGET_USER`, and shared helper state
including `CFG_OUTPUT`. A step uses helpers for packages, system files and links, user work, units, and read-only
queries. No `apply` calls `pacman`, `systemctl`, `install`, or `runuser` directly; the mechanism contract test checks
that boundary. Steps must not bypass helpers through `cfg_run` or introduce context-specific command execution.
Four bounded exceptions run a capability's own native tool: `visual/branding` renders
with `rsvg-convert` through `cfg_exec`, `desktop/portal` compiles the system dconf database with `dconf update`
through `cfg_run` only when its profile or key file changed or the database is missing, and the capability-local `system/boot-splash/boot-splash.sh`, sourced by its
`apply`, routes `mkinitcpio` and `lsinitcpio` through `cfg_run` or `cfg_exec` and writes boot
configuration on the live side through `cfg_run_host` and `cfg_path`. None of these three branches on context. The
fourth, `system/memory/memory.sh`, runs `systemd-sysctl` through `cfg_run` only in running context and reads the live
medium's `/proc/meminfo` and PCI devices in target context. None adds a shared helper or a chroot branch.

Helpers in `lib/` own the effect boundary:

| Library | Responsibility |
|---|---|
| `common.sh` | Context guard, `cfg_exec` command routing, positioned step execution, change tracking, postcondition checks, outcomes and signals |
| `validate.sh` | Arguments, prerequisites, lock, keyboard validation, package resolution and upgrade guard |
| `packages.sh` | Missing-package transactions, installed-package postconditions, and the reviewed local-recipe package build |
| `files.sh` | Managed files and links, user work and scripts, bashrc block, Node.js declaration, single-session query, and the single-owner check for packaged D-Bus session services |
| `units.sh` | Unit enablement, bounded system-unit start/reload, default target, and read-only display-manager queries |
| `evidence.sh` | Private run directory, sanitized TSV records, package versions, source identities, and allowed logs |
| `repositories.sh` | User-level current-branch resolution and safe external source synchronization |
| `network.sh` | Generic DNS preconditions, private migration/rollback, bounded resolver/NM activation and declared/effective postconditions |
| `targets.sh` | Per-target settings: strict `configure.json` validation, exact DMI matching, delivery or withdrawal of their files, and bounded `tmpfiles.d` activation |

Both `CONFIGURE_CONTEXT=running` and `target` are implemented inside the helpers; steps do not branch on context.
The public `--target-root <mounted-dir>` requires root, an absolute existing mount point other than `/`, and an
explicit `--user` from the target's `passwd`. Validation collects problems before convergence. `cfg_exec` runs
commands directly in running context and through `arch-chroot "$CONFIGURE_ROOT"` in target context. With the exact
resolved stub link, `lib/target-exec` instead uses a private mount namespace and namespace-only `/run` resolver,
then `arch-chroot -r`, retaining stdin/argv/status without host DNS mutation. This requires live unshare/mount;
targets under `/run` are rejected. The adapter is not installed as a user action. All package,
user, and unit queries and commands use it; user writes run through `runuser` inside the target with its `HOME`.
System files and links, keyboard and session-file checks, the lock, and evidence remain live-side operations on
`cfg_path`-prefixed paths. SDDM is never started by either context.

`cfg_unit_start <unit>` starts a system unit only when `systemctl is-active` is false, recording a change.
`cfg_unit_reload <unit> <governing-file>` reloads (never restarts) a system unit only when that absolute path was
changed by `cfg_system_file` or `cfg_tracked_file` in the current step of this run. Changes to other files do not
trigger a reload; unchanged or preserved deliveries do not either. The per-path record is in memory and reset
for each step, so a rerun cannot reuse an earlier delivery's change. Both helpers validate unit names (with an
optional `.service` suffix) and are no-ops in target context, without unit queries. They add no user-unit start
or restart support. Configure never starts, restarts or reloads the shell, hypridle or the desktop; their changes
take effect at the next login.

Per-target settings follow [ADR 0055](../docs/adr/0055-per-target-configure-settings.md). `targets/<id>/configure.json`
is one flat JSON object with one key per line, from a closed list: `pm_async`, only `0`; `hibernate_mode`, only
`"shutdown"`; `hibernation`, only `"disabled"`; and `charge_control`, only `"standard"`. A strict Bash reader checks every declaration during validation, because jq is not available when
configure validates a new installation. Only a machine whose DMI values equal those in `target.json` receives the
settings; target context reads them from the live medium's `/sys`. `cfg_target_file <key> <source> <path>` delivers a tracked file while the matching target declares
the key, and otherwise withdraws it with `cfg_tracked_file_remove`, which removes the file and its record only when
the content matches the record. Further arguments name the SHA-256 of contents shipped before tracking, accepted for
adoption and withdrawal only when no record exists. `cfg_target_tmpfiles_apply` applies that file at once in running
context when the kernel value differs, and does nothing in target context. A new setting needs its own key,
validation and tests.

`cfg_network_dns_apply <drop-in>` owns the DNS transaction, not arbitrary service actions. It preserves profiles
and public providers, starts resolved only if inactive, reloads the supported resolver and NM configuration/DNS
only during a required transition, and never restarts NetworkManager. It rejects unsafe paths, foreign resolver
policy and active tunnels during migration. `cfg_network_dns_present` checks declared state in target context,
and effective NM mode, no global DNS/domain entries and a bounded public lookup in running context. Private
snapshots and upstream mutation diagnostics stay outside configure evidence. A converged rerun activates nothing;
interrupted recovery requires review before another migration attempt. See [DNS migration](../docs/procedures/hardware.md#dns-integration-and-migration).

The installer embeds this tree and `operations/configure` under the same code identity as the engine. After
base postconditions pass it copies the rerun code and `identity.json` to the installed system's
`/usr/local/lib/mirroros/` and creates `/usr/local/bin/mirroros-configure` before invoking target configure.
This snapshot enables `sudo mirroros-configure` without a clone, including after `not_configured`/`4`; it is not
automatically synchronized or updated. Target evidence is under `<root>/var/log/mirroros/configure/<run-id>/`,
records `context target`, and uses `identity.json` for commit and dirty state when git or `.git` is absent.
Markers `== <k>/<total> <step> ==` drive the engine's configure progress state.

### Configure timing evidence

`configure-run.tsv` adds `run\tformat_version\t2`. Existing run, step-status, package, and source rows keep their
shape; pre-timing TSV remains readable as historical evidence without adding durations. Timing rows have five
columns: `timing`, interval id, timing status, duration in integer milliseconds (empty when unavailable), and a
safe reason (empty when available). The section header is `record`, `interval`, `timing_status`, `duration_ms`,
`reason`. Consumers must distinguish it from the unchanged four-column step-status section.

Intervals are `total`, `validation`, and `step.<capability-path>` for each started step. Total starts when
configure loads its shared helper; validation includes helper/step preflight, argument validation, prerequisite
and package checks, and evidence initialization, so these are not charged to the first capability. A step spans
its execution and postcondition work and is closed on handled failure or signals. Not-run steps keep their
existing status rows but have no timing row. Total closes in the common finalizer before evidence serialization;
it includes validation, steps, and orchestration overhead. Early errors that previously created no evidence
still create none.

`operations/lib/timing.sh` uses Bash builtins to read the first `/proc/uptime` value, with no new runtime
dependency and no process per sample. Effective resolution is 10 ms, even though the unit is milliseconds.
Status `available` requires a non-negative integer duration, a multiple of 10. Status `unavailable` omits the
number and uses `clock_unreadable`, `clock_malformed`, `clock_regressed`, or `duration_overflow`; input values
are never copied into reasons. Wall-clock changes do not affect intervals and no wall-time fallback exists.
Timing failures never change configure outcomes, traps, or readiness. Hard kills and unwritable evidence gain
no new persistence guarantee.

The helper is explicitly embedded in the ISO and development overlay and copied alongside installed rerun
code. Engine `configure` contains configure total, which contains validation and steps: never add these nested
measurements together. The engine retains only this invocation's native `configure-run.tsv`, `packages.tsv`,
and `sources.tsv`, when available, under its `configure/` evidence directory for existing VM collection; the
original records remain owned by configure. No timing table or live per-step duration is displayed.

`MIRROROS_CONFIGURE_ROOT` is a test-only running-context variable, analogous to `MIRROROS_DISCOVERY_ROOT`: it
redirects filesystem paths into a disposable root and cannot be combined with `--target-root`. It is not a safe
chroot interface: package, unit, and user commands still need test doubles and must never be exercised against
a real host through that variable.

## Packages and provenance

A `packages` file contains one `<name> <repository>` pair per line, for example:

```text
foot extra
```

Blank lines and full-line `#` comments are allowed. Declarations use official Arch repositories (`core`, `extra`,
or `multilib`); AUR and external repositories are outside this mechanism. Repository identity is checked with
read-only `pacman -Sp --print-format '%r %n %v'`. Validation queries all declared packages together, and
queries again on its own any package that this does not resolve, so the error names it. If resolution fails on a running system using the live catalog,
an installed package can satisfy the declaration only when `pacman -Sl` lists the exact name in the declared repository and its listed
version is strictly older than the installed version. A missing package still requires normal resolution; if
this stale-catalog condition was detected, missing-package installation requires explicit `--refresh`.
Package identity is provided by pacman's normal signature verification against the Arch keyring. Arch reviews package content; the MirrorOS maintainer reviews inclusion
in the environment. Do not bypass signature checks, refresh keys automatically, or duplicate these declarations
in an inventory schema. Evidence records declared names, resolved or installed versions, and repositories, not a
complete transitive dependency inventory.

Without `--refresh`, missing packages use `pacman -S --needed --noconfirm` against existing sync databases. When
any package is missing, pending upgrades from `pacman -Qu`, excluding `[ignored]` lines, block that mode before
convergence. `--refresh` explicitly permits `pacman -Syu --needed --noconfirm` for the first missing-package
transaction; later transactions use `-S`. No transaction occurs if all declared packages are already installed,
even with `--refresh`; read-only preflight and evidence queries still occur. Never run `pacman -Sy` without `-u`.
`cfg_run_download` runs these transactions up to three times, only when pacman reports that it could not retrieve
some files. Other failures are not retried.
Target-context transactions run as `env SNAP_PAC_SKIP=y pacman ...` through `cfg_exec`, avoiding installation-time
snap-pac snapshots after the engine configures Snapper. Running-context transactions retain normal snap-pac
behavior.

Package metadata evidence recorded in [Story 4.2 DEC-036](../docs/technical-interviews/story-4-2-target-context_log.md)
settles the font dependency: `ttf-jetbrains-mono-nerd` 3.5.1-2 provides only `ttf-font-nerd`, not `ttf-font`;
SDDM 0.21.0-7 depends on `ttf-font`; `noto-fonts` provides `ttf-font`. Login therefore explicitly declares
`noto-fonts` as a required provider, not as a precaution or an implicit pacman choice. These versions are observations, not pins. SDDM also pulls `xorg-server` and
`xorg-xauth` as mandatory dependencies although its configured greeter uses Wayland. `qt6-wayland` is not declared
speculatively; whether it is required remains a graphical-checkpoint finding.

## External repository synchronization

`capabilities/lib/repositories.sh` declares each external repository's name, remote, branch, relative destination
and step. `cfg_repository_sync` requires its arguments to match exactly one declaration. Before running any
step, validation uses `curl` to probe each selected step's declared repositories at the HTTPS Git `info/refs`
endpoint. The probe runs on the host side (the live medium in target context), not through `cfg_exec`, and does
not seed the selected-commit cache. Git runs through `cfg_exec` and `runuser`, including inside arch-chroot in
target context; neither root nor the live user's home executes external repository code.

The helper resolves the selected branch once per repository per execution and reuses the selected commit on
repeated calls. An absent destination is prepared in a unique sibling staging directory and published only
if the destination remains absent. Failed staging is retained for diagnosis, never adopted on retry; remove
only a reported owned staging directory manually when no longer needed. A clean matching checkout at the
selected commit performs no fetch, merge or configuration writes. An older clean checkout advances only by
fast-forward. Synchronization disables Git hooks, does not commit, and never resets, stashes or deletes work.

Modified/untracked files, unexpected origins or branches, divergent/local-only history, symlinked paths and
unrelated destinations stop synchronization with an actionable error. A failed status query is not considered
a clean checkout. Preserve local work and resolve the named conflict manually before rerunning configure.
Ignored dependency directories are not treated as untracked work; dependency provisioning is a separate effect.
If `git ls-remote` or `git fetch` fails, `remote_fail` logs the repository, remote, branch and next action, then
exits `5`. A missing branch has its own diagnostic; a failed fetch for a new clone identifies the retained staging
directory.

When a source is consumed, evidence creates `sources.tsv` with `name`, public `source`, `ref`, `commit` and
`version` columns. Repeated records replace the same source's row rather than duplicating it. No source-file,
private configuration or credential-bearing URL dump belongs in this record. This is moving configuration
provenance, not a permanent configuration revision pin or an independent readiness verdict.

## User Node.js runtime

`workflow/node/environment.zsh` is the single declaration of the Node.js version (`MIRROROS_NODE_VERSION`) and
of the portable PATH entries; `cfg_node_version` parses it as data for provisioning. `cfg_user_script` runs a
reviewed capability script as the target user in a clean startup environment, through `cfg_exec` in both contexts.
The script's output begins with `changed` or `unchanged`.

`workflow/node/install-nvm` installs the identified NVM release without editing shell profiles. It verifies the
installer checksum before executing it, builds NVM in a unique staging directory owned by the run, verifies the
commit and publishes `~/.nvm` only while the path is absent. The declared Node.js version is then installed
through that NVM. A satisfied runtime causes no download. An existing `~/.nvm` that is not the unmodified
identified release is preserved: it is accepted when the declared Node.js is already present and otherwise stops
the step with an actionable error. NVM is never sourced from shell startup; `nvm_load` loads it on demand. See the
[node sources](workflow/node/sources.md) for release, installer and notice identities.

## Managed files and user ownership

Managed files carry `managed by MirrorOS configure` in their native comment syntax (`#` or `--` in the skeleton).
The helper creates an absent file and updates a differing header-managed file. Files without the header and
symbolic links are left untouched and reported as user-owned; their postconditions only check existence, not
MirrorOS contents. System files are installed root-owned with the declared mode. System links are created when
absent; conflicting existing entries are preserved, and dependent postconditions can fail.

All writes under the target user's home run through `runuser -u "$TARGET_USER" --`, including directory creation
and temporary files. A non-managed or linked legacy `~/.config/hypr/hyprland.conf` prevents creating a shadowing
`hyprland.lua`. A user-owned Lua file is likewise preserved.

`~/.bashrc` is not rewritten. The helper appends one block between `# BEGIN MirrorOS configure` and
`# END MirrorOS configure` to source `~/.config/mirroros/bash/starship.bash`. Repeated runs do not append another
block. A symbolic-link bashrc is preserved; malformed or duplicate markers require manual repair. Starship
initialization is guarded for interactive shells; no `starship.toml` is supplied. The prior Bash initialization stays in place.

`cfg_login_shell` changes the target user's login shell through `usermod` (inside the target in target context) only
when it is currently Bash and the shell is listed in `/etc/shells`; any other choice is user-owned and preserved.
The Zsh startup files (`~/.zshenv`, `~/.zshrc`, `~/.zprofile`) follow the managed-file policy. `install-plugins`
runs as the user, like `install-nvm`, and clones Zplug and each plugin source at its identified commit into a
run-owned staging directory that is published without overwriting. An existing clone of the expected origin is
accepted at the user's commit; any other path is preserved and stops the step. Zsh startup never installs or
fetches anything. See the [shell sources](workflow/shell/sources.md) for identities, notices and thresholds.

foot reads user configuration before `/etc/xdg/foot/foot.ini`. The package already owns that system file without
a MirrorOS header, so the implementation deliberately preserves it and manages `~/.config/foot/foot.ini` instead.
This approved exception to the original system-default preference uses the existing user-ownership rules.
The terminal-local workbench defaults select JetBrainsMono Nerd Font Mono size 14, centered 16x16 padding,
Tokyo Night colors and CSI-u Shift+Return / Alt+Shift+Return sequences. `noto-fonts-emoji` supplies the approved
emoji glyph prerequisite. Source, adaptations and notice scope are recorded in
[terminal sources](desktop/terminal/sources.md). The published desktop palettes are owned by `visual/theme`, separate from Workbench terminal defaults.

The Tmux files (`tmux.conf`, `tmux.bindings.conf`, `tmux.navigator.conf`, `tmux.theme.conf`) follow the
managed-file policy under `~/.config/tmux/`. `install-plugins` runs as the user, like the Zsh one: it clones TPM and
each plugin at its identified commit into an owned staging directory published without overwriting, accepts an
existing clone of the expected origin, preserves anything else, and compiles tmux-thumbs with
`cargo build --release --locked` only when its binaries are missing or differ from the clone, so Tmux itself never
installs or builds anything. Sesh is not an official package: `cfg_local_package_ensure` parses the reviewed recipe
`workflow/tmux/sesh/PKGBUILD` as data, has the target user build it with `makepkg` (no `-s`), and installs only the
resulting package with `pacman -U`, and only when `sesh-bin` is missing or its installed version differs from the
recipe. It is not a general AUR mechanism. See the [tmux sources](workflow/tmux/sources.md) for identities, the
recipe's changes from its AUR origin, and notices.

The editor step installs only its own official prerequisites; `neovim` stays installation-owned and `git`,
`base-devel` and `rust` stay with the earlier node and tmux steps. `cfg_user_file` takes an optional mode (`0644` by
default, `0755` for the managed `~/.local/bin/vim` wrapper, which opens Oil for no argument or one directory) and
repairs a drifted mode of a managed file. The Neovim configuration is the external repository synchronized by
`cfg_repository_sync`; `cfg_user_link` links `~/.config/nvim` to it only while that path is absent, and any other
existing path is user-owned and is neither replaced nor prepared. `workflow/editor/prepare-nvim` runs as the user
with the declared Node.js `bin` first on PATH and executes the repository's own explicit preparation (`Lazy! restore`,
`config.prepare_tools`, `config.treesitter`) once per applied commit, recorded in
`~/.local/state/mirroros/editor/nvim-prepared` only after all three succeed, so a failed run is repeated and an
unchanged commit performs no work. MirrorOS carries no parallel tool list and Neovim startup installs nothing. See
the [editor sources](workflow/editor/sources.md).

The Pi step synchronizes pi-config with `cfg_repository_sync` and links `~/.local/bin/pi-editor` to its launcher
only while that path is absent. `workflow/pi/install-pi` runs as the user with the declared Node.js `bin` first on
PATH. It runs `pi-version.mjs` once per execution against the synchronized `package.json` (exact devDependency, or
the latest stable release only when the declaration is absent; a range or malformed value fails with no fallback),
installs `@earendil-works/pi-coding-agent` with `npm install --global --ignore-scripts` into the NVM prefix only when
the installed version differs, and runs `npm ci --ignore-scripts --omit=dev --omit=peer` in pi-config only when
`node_modules` is missing or the identity of its manifest and lockfile recorded in
`~/.local/state/mirroros/pi/pi-config-dependencies` differs. The applied version and its selection source are
recorded in `sources.tsv`; transitive dependencies are not pinned and compatibility is never repaired automatically.

`~/.pi` is initialize-only and decided by `workflow/pi/init-pi`, which runs as the user before any command that
could create or write that path. Any existing `~/.pi`, including a symlink, a dangling symlink or an empty
directory, is preserved without a single write and the step reports the preservation; settings, bindings,
instructions, links, packages and diagnostics are never reconciled inside it. An absent `~/.pi` is built in an owned
sibling directory (`~/.pi.mirroros.*`, one initialization at a time through a lock under
`~/.local/state/mirroros/pi`), validated, and published with a no-clobber rename, so an interrupted or failed
initialization leaves neither a partial `~/.pi` nor staging, and a destination created concurrently is preserved.
The defaults in `workflow/pi/defaults/` (settings, keybindings, instructions and prompt templates; voice and
text-to-speech disabled, no credentials, sessions or models) are copied, and the extensions of pi-config are linked,
never copied. The npm packages declared in `workflow/pi/npm-packages` (exact versions, parsed as data) are installed
into the staged `agent/npm` with `npm install --ignore-scripts --legacy-peer-deps`, using an empty user and global npm
configuration, HOME and cache inside the staging (removed before publication); every `npm:` source of the shipped
settings must be present or nothing is published. Fresh defaults link individual skills from
`${XDG_DATA_HOME:-$HOME/.local/share}/mirroros/skills` into `agent/skills`. `workflow/shared-skills` prepares that
store independently of Pi, with two MirrorOS-owned skills and four upstream manual skills. It publishes the set
without overwriting and records the external revisions in `sources.tsv`. Neither step migrates an existing Pi
configuration. To adopt newer Pi defaults, move the existing directory aside manually. See the
[Pi sources](workflow/pi/sources.md) and [shared skill sources](workflow/shared-skills/sources.md).

`workflow/pi/install-gcloud` runs as the user and installs the versioned Google Cloud CLI archive declared in the
script (size, MD5 and a locally computed SHA256 are all verified before extraction; the SHA256 is not published by
upstream) into an owned staging directory under `~/.local/opt`, then publishes `google-cloud-sdk-589.0.0` with a
no-clobber rename. It never runs `install.sh`, `gcloud init`, component or authentication commands and edits no profile.
A satisfied installation causes no download; a directory of another version, a symlink or a concurrently created
destination is preserved and reported. `~/.local/bin/gcloud` links to it only while that path is absent, and the
postcondition runs `gcloud --version` with a throwaway CLI configuration. The archive identity is recorded in
`sources.tsv` only when the installation changed. See the [Pi sources](workflow/pi/sources.md).

## Keyboard validation and provider boundary

The validation point is preflight, before package, managed-file, unit, or user convergence. `xkeyboard-config` is
a base-installation prerequisite; missing `base.lst` data ends with outcome `2`, rather than
installing it and deferring layout validation. Validation reads `/usr/share/xkeyboard-config-2/rules/base.lst`
under `cfg_path`, with `/usr/share/X11/xkb/rules/base.lst` supported for the legacy directory layout.
The [Arch package file list](https://archlinux.org/packages/extra/any/xkeyboard-config/files/) and the
`xkeyboard-config` 2.48-1 package archive inspected during the target checkpoint show that `/usr/share/X11/xkb`
is an absolute link to `/usr/share/xkeyboard-config-2`. Reading the real directory avoids resolving that alias
against the live medium instead of the target. This was an explicitly approved base-policy adjustment in plan
02-15. The resolved layout is `XKBLAYOUT` from `/etc/vconsole.conf`, otherwise `KEYMAP`, otherwise `us`; it must
appear in the layout section of `base.lst`. Configuration is parsed as data, never sourced as shell code.
Console-only keymap names are not guessed or translated. Multiple layouts, variants, arbitrary option selection and non-Latin
layout adaptation are outside the skeleton. The reviewed native session and greeter default to
`kb_options = "compose:ralt"` without replacing layout resolution. Right Alt then acts as Compose, not AltGr;
layouts requiring AltGr need the native ownership override described in the
[configure procedure](../docs/procedures/configure.md#right-alt-compose-and-native-overrides).

Every Hyprland-specific package and native file lives below `desktop/compositor/providers/hyprland/`, including
the SDDM Wayland drop-in and greeter configuration. Login remains provider-neutral. The greeter and managed
session load one shared layout list at runtime through absolute-path `require` (`layouts.lua`): the resolved
layout first, then the declared `us,es` without duplicates, so both start in the configured layout and changes to
the system layout apply on their next start. In the greeter, `SUPER+I` and `SUPER+SHIFT+I` switch layouts through
the one-shot `layout-indicator` helper, which records the active layout for the SDDM theme
([ADR 0015](../docs/adr/0015-greeter-keyboard-layout-switching.md)). Lua uses the Hyprland 0.55-or-later API; graphical usability is proven by the
human checkpoint, not by file-existence postconditions.

The provider creates a link to the upstream `hyprland-uwsm.desktop` in a dedicated session directory.
`cfg_session_is_only` checks that it contains exactly one entry and that the desktop entry's `Exec` contains
`uwsm start` and `hyprland.desktop`. Extra or incompatible entries produce outcome `4`, not deletion of local
state. SDDM is enabled last and is never started or restarted by configure.

### Clean-install checkpoint observations

- Greeter selector label and `es` password login: the maintainer reports `??zz` in the selector, but successful
  login with a Spanish-layout-sensitive password. The uwsm Hyprland session also uses the Spanish layout,
  checked with `localectl status`. The label is classified as cosmetic under SDDM #2149, not a keyboard defect.
- `sudo localectl set-x11-keymap es` produced no output; the subsequent `grep XKB /etc/vconsole.conf` returned
  `XKBLAYOUT=es`, as reported by the maintainer. This non-gating observation concerns later layout changes.
  The installer writes `KEYMAP`, which the shared keyboard module already uses as fallback.
- The maintainer confirms the laboratory VM used `--gl` and reports that the clean-install graphical path,
  foot with bash and Starship, tmux, and the three bindings work, with no GPU issue reported. Reviewed configure
  evidence records outcome `0` in both target and running contexts, with the same code identity. The installed
  rerun records all five steps `unchanged` and no pacman invocation in `configure.log`. Gitleaks scanned the
  copied evidence archive with archive traversal enabled and found no leaks. The reference VM configuration
  is unchanged; its tty2 login proof is not a graphical check.

## Adding a later slice

1. Add the capability's `apply`, `packages`, and minimal native files under its owning boundary.
2. State prerequisites and context variables; use shared helpers and check postconditions at the end.
3. Add its path to `configure-steps` after prerequisites and before dependents. Keep display-manager activation
   after the steps it depends on. Keep `Configure step: k/N <step>` within 80 columns, including the prefix;
   operation descriptions elsewhere in the engine are limited to 72 characters for their position prefix.
4. Review package inclusion and update the governing scope and procedure as needed.
5. Run shell checks and the mechanism and target contract suites. Exercise both contexts through a clean
   `qualify-install` run and the graphical laboratory checkpoint, including an installed-system rerun. Add
   mechanism tests only when shared behavior changes, not one test suite per capability.
6. Rerun configure from the beginning and verify a second run reports unchanged without package transactions.

## Idea references and attribution

[Omarchy](https://github.com/basecamp/omarchy) is an idea reference for running the SDDM greeter on Hyprland and
reading the system keyboard layout from `vconsole.conf` at runtime. Its explicit generic font declaration also
informed the SDDM dependency fix. MirrorOS's scripts and configuration are independently written; no Omarchy
fragment is incorporated for those login behaviors, so those references do not add copied-material attribution
entries. Story 4.4 separately incorporates the approved Omarchy 4.0.6 A2DP rule with its MIT notice; see
[audio sources](system/audio/sources.md) and [Hyprland provenance](desktop/compositor/providers/hyprland/UPSTREAM.md)
for hardware behavior and chord references. Any future copied fragment must receive its applicable license and an entry in [attribution](../docs/attribution.md) in the same
change. The unchanged [interview log](../docs/technical-interviews/story-4-2-minimal-graphical-login_log.md) and
[consolidated plan](../docs/technical-interviews/story-4-2-minimal-graphical-login_plan.md) record the original
decisions; implementation adjustments are documented here and in the procedure.
