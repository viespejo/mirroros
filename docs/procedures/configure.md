# Configure lifecycle procedure

**Availability:** implemented for the running installed system and a mounted installer target root. The guided
installer runs configure after the base postconditions pass, before the first normal reboot. Clean-installation
qualification and graphical usability still require the plan's blocking VM checkpoint.

## Current behavior

Invoke `operations/configure` by path from any working directory; it does not need to be installed on `PATH`.
The installer also leaves `/usr/local/bin/mirroros-configure` on the installed system for reruns without a clone.
It applies minimal graphical login and user tools through the ordered steps in
[`capabilities/configure-steps`](../../capabilities/configure-steps), following
[ADR 0010](../adr/0010-environment-configuration-mechanism-and-scope.md). This is not yet the complete MVP desktop.
The actual graphical path remains subject to the plan's blocking VM checkpoint; successful postconditions are
not a substitute for that proof or for independent readiness verification by `verify`.

The `visual/theme` step publishes the reviewed theme under `/usr/share/mirroros/themes/default`. It refuses
modified or unknown deliveries and unsafe parent directories. As the target user, it creates
`$XDG_STATE_HOME/mirroros/current/theme` pointing to the default theme if absent, preserving conflicting paths
and failing with an actionable diagnostic. It obtains `XDG_STATE_HOME` from the user's systemd manager when
available in the running system, not from the administrator's environment; without an available value it uses
`~/.local/state`. A mounted target always uses `~/.local/state`, not a session on the installation host.
If the session later uses another state directory, configure does not move an existing link automatically.
The step also publishes tracked selection and path-checking helpers under `/usr/share/mirroros/themes/`;
modified or unknown helper files are preserved as conflicts. This link is not itself a trust guarantee: the shell
and Hyprland use the resolver, which follows it only to a published theme directly under `/usr/share/mirroros/themes/`
whose required files are trusted, and otherwise warns and uses the default. Other consumers do not yet use the link.
The same step publishes the palette-specific `default/gtk-3.0.css` and `default/gtk-4.0.css`. The separate `visual/gtk4` step publishes the
shared native GTK4 bundle at `/usr/share/mirroros/gtk4`, outside the selectable-theme catalog and without a synthetic
`theme.name`. Its staged manifest excludes delivery scripts and provenance. The audio panel's Advanced action
runs `mirroros-launch -- pavucontrol`, which follows the session defaults below. The same step publishes the native icon theme
`/usr/share/icons/MirrorOS-<theme>`, which shares the neutral default-device check and palette-colored folder,
file-type and device icons over Adwaita.
The following `visual/gtk3` step similarly publishes Osaka GTK3 and its widget assets/notices at
`/usr/share/mirroros/gtk3`, with matching typography but no launcher or application icon overlay.
Both steps also publish, for each theme entry, the native GTK lookup entry `/usr/share/themes/MirrorOS-<theme>`
(`gtk-4.0/` and `gtk-3.0/`, one manifest-checked tree each) importing that theme's palette and the shared styling.
The later `desktop/portal` step selects `MirrorOS-default` as the system dconf `gtk-theme` and `icon-theme`
defaults; a user value takes precedence. No user GTK/icon setting, portal routing or existing application is changed or restarted. See the
[GTK3 procedure](gtk3-theme.md) and [GTK4 procedure](gtk4-theme.md) for scope, validation, conflicts and recovery.
The same step publishes the theme's backgrounds inside its manifest-checked tree at
`/usr/share/mirroros/themes/default/backgrounds`; modified, removed, added or linked images are conflicts.
It initializes `$XDG_STATE_HOME/mirroros/current/background` to the approved logo image (`2-mirroros-jade.png`) only when absent, preserving
any existing link or other path. It never creates or writes personal backgrounds.
This step does not restart or reload the session. The terminal step publishes the standalone tracked
`/usr/share/mirroros/foot/recovery.ini`; edited or linked destinations are conflicts. It does not replace
personal Foot settings. From a working Wayland session, use `foot --config /usr/share/mirroros/foot/recovery.ini`
to bypass a broken personal configuration. Graphical recovery has not yet been validated.

```bash
sudo operations/configure
sudo operations/configure --user alice
sudo operations/configure --user alice --refresh --output /var/log/mirroros/configure/manual-run
sudo mirroros-configure
sudo operations/configure --target-root /run/mirroros/target --user alice
operations/configure --help
```

Replace `alice` with an existing non-root account. Only a sole `--help` returns help without mutation or root.
Help also requires intact configure helpers and listed steps. A missing or unloadable lifecycle helper, missing
capability helpers or target DNS adapter, or missing or invalid listed steps reports an incomplete or damaged checkout with outcome
`6`; restore the files from Git or reclone.

## Prerequisites and inputs

- Run as root (using `sudo` on the installed system). The target user is `--user <name>`, otherwise `SUDO_USER`
  in the running context only. With `--target-root`, `--user` is mandatory and must exist in the target's
  `passwd`; missing, nonexistent, invalid, and root target accounts are rejected. Bash must already be the intended interactive shell; configure
  changes the login shell to Zsh only when it is currently Bash; another chosen shell is preserved.
- Use a running MirrorOS-installed Arch system with Bash, pacman, flock, runuser, systemctl, install, usermod, and the
  standard text and filesystem tools checked by validation. In target context, the live medium needs
  `arch-chroot`, `flock`, `mountpoint`, `unshare`, `mount` and `lsattr`; base tools are checked inside the target.
  Target dispatch adds no Node.js or git dependency; the network step declares jq for structured D-Bus validation.
- Existing pacman sync databases and access to declared official repositories are required. Network access is
  needed for missing packages; configure never initializes databases or modifies the keyring automatically.
  The Node.js step also needs HTTPS access to GitHub and nodejs.org when the declared runtime is missing, and the
  editor step needs it for the Neovim configuration and its plugin and tool registries.
- Every run needs HTTPS access to the declared external repositories. Validation probes them before any step
  runs, from the live medium in target context. This precheck does not verify access to Arch mirrors or other
  downloads, such as npm packages, nodejs.org, Google Cloud CLI archives or release binaries.
- `xkeyboard-config` must already supply `/usr/share/xkeyboard-config-2/rules/base.lst`, or
  `/usr/share/X11/xkb/rules/base.lst` in the legacy directory layout. Target validation reads the real directory
  under the target root, not the absolute X11 compatibility alias that would resolve against the live medium.
  Installation policy includes this prerequisite. Layout validation occurs before convergence, even if other
  packages are missing.
- The system keyboard layout is resolved from `XKBLAYOUT` in `/etc/vconsole.conf`, then `KEYMAP`, then `us`.
  It must be a known XKB layout. Set an explicit supported `XKBLAYOUT` when the console keymap name differs;
  configure does not translate names or support multiple layouts, variants, or arbitrary option selection.
  Session and greeter default to Right Alt Compose; see the native override below for layouts requiring AltGr.
- Native package and configuration files in `capabilities/` are the inputs. There are no secret inputs, personal
  configuration files, or external application repository checkouts in this slice.

Supported options:

| Option | Meaning |
|---|---|
| `--user <name>` | Override `SUDO_USER` in running context; mandatory in target context |
| `--target-root <mounted-dir>` | Configure an absolute, existing mount point other than `/`, with explicit `--user` |
| `--refresh` | Permit a full sync and upgrade in the first missing-package transaction |
| `--output <dir>` | Write evidence to an absent or empty directory; directory symlinks are rejected |
| `--help` | Show purpose, prerequisites, inputs, effects, evidence, and outcomes; use alone |

Unsupported arguments, including combined help, end with `2`. `MIRROROS_CONFIGURE_ROOT` remains test-only,
requires command doubles, and cannot be combined with `--target-root`.

### Installer target context and code delivery

`--target-root` requires an absolute, existing mounted directory other than `/` and an explicit non-root
`--user` from the target. Validation collects problems before any package, file, unit, or user convergence.
Package, user, and unit queries and commands enter the target through the helpers' `cfg_exec` wrapper using
`arch-chroot`; user writes use `runuser` inside that target with its own `HOME`. System files and links, keyboard
and session-file checks, the lock, and evidence use paths prefixed with the mounted root from the live medium.
Invalid target contexts create no lock or evidence.

The guided engine invokes configure only after all base postconditions pass and before unmounting the target.
Before invocation it copies `operations/configure`, `operations/lib/lifecycle-discovery.sh`,
`operations/lib/timing.sh`, `capabilities/`, and `identity.json` into a root-owned revision under
`/usr/local/lib/mirroros/revisions/`, with directories and executables `0755` and other files `0644`.
`/usr/local/bin/mirroros-configure` points to `/usr/local/lib/mirroros/current/operations/configure`. The entry
point resolves symlinks, so `sudo mirroros-configure` works without a clone. Development still uses a checkout.
The [maintenance procedure](maintenance.md) governs legacy migration and subsequent revision activation; an
ordinary configure rerun does not migrate the installer copy or select a different revision.

The engine appends combined output to `engine.log` and publishes the positioned step markers
`== <k>/<total> <step> ==`. Only configure outcome `0` permits `installed`/`0`. Any failure or interruption becomes
`not_configured`/`4`, preserving configure's outcome, failed step, and target-relative evidence directory in
the engine record. Normal cleanup still unmounts the target. Recovery is to boot the installed system, log in
at a console, inspect the evidence, and run `sudo mirroros-configure`; the assistant offers no live-medium retry.

## Validation and package safety

Before package, managed-file, unit, or user changes, validation collects detected problems: privilege and target
user, required tools, lock availability, output path, XKB layout data and layout, existing sync databases, and
resolution of every declared package to its declared repository. Concurrent runs are excluded by `flock` on
`/run/mirroros/configure.lock` on the configured system (under the mounted root in target context). The target's
on-disk `/run` is hidden by tmpfs at boot. Lock metadata and evidence are infrastructure writes, not convergence
changes. Validation reports each external repository it cannot reach (network or DNS failure) or cannot access
(non-200 HTTP response, with the status). Either problem stops configure with outcome `2` before any step or
package transaction.

Validation also checks every `targets/*/configure.json`, including those of other machines. An unknown or repeated key,
an invalid value or any other layout stops configure with outcome `2`. A missing `targets/` is only reported: configure
continues and neither applies nor removes per-target settings.

Without `--refresh`, if any package is missing, non-ignored output from `pacman -Qu` blocks the run with outcome
`2`; the diagnostic advises a full `sudo pacman -Syu` or an explicit rerun with `--refresh`. Otherwise missing
packages are installed with `pacman -S --needed --noconfirm` against existing databases. With `--refresh`, the
first missing-package transaction uses `pacman -Syu --needed --noconfirm`; later transactions use `-S`.
Target-context transactions use `env SNAP_PAC_SKIP=y pacman ...` inside `arch-chroot` to avoid installation-time
snap-pac snapshots; transactions on the running installed system retain normal snap-pac behavior.

If pacman cannot download every file, for example because a mirror stalls, configure repeats that transaction up to
two more times. Pacman installs nothing in that case, and completed files stay in its cache. `configure.log` records
each attempt. Any other pacman failure stops configure with outcome `5` at once.

**Never run `pacman -Sy` alone:** refreshing databases without upgrading the system can produce an unsupported
partial upgrade. Configure never uses that operation. `--refresh` can upgrade the entire system and should be
chosen deliberately. If no declared package is missing, there is no package transaction, sync, or upgrade even
with `--refresh`; read-only validation and evidence queries still invoke pacman.

A coordinated maintenance upgrade can leave the live sync catalog older than the installed packages. On a running
system using the live catalog, if pacman's resolver fails but the exact package is listed in its declared
repository and the installed version is strictly newer, configure accepts the installed package without
replacing it. Configure using an approved maintenance catalog still requires successful resolution. This does not bypass
resolution for missing packages. If any packages are missing and this condition is detected, configure blocks
installation from the live catalog unless `--refresh` was explicitly requested. Do not refresh the catalog alone
to make an unchanged rerun pass.

## Screenshot provider and command (plan 02-40)

The Hyprland provider builds `omasnap 1.26.2-4.2` with the approved local Save As portal patch as the target user from a reviewed local recipe, then
installs it with privileges. Dependencies are declared in the provider; makepkg does not install them. The cache is
`${XDG_CACHE_HOME:-$HOME/.cache}/mirroros/omasnap`. It installs the neutral dispatch backend, tracked capture bindings,
the managed `/etc/environment.d/60-mirroros-omasnap.conf` and a minimal semicolon-marked user `omasnap.conf`. Unmarked
user INI files/links are preserved and can restore application slugs. Both the provider and desktop/files independently
ensure the shared theme bridge; conflicts are preserved and fail configure. No shared helper behavior changes.

`desktop/screenshot` immediately follows the provider, before `desktop/clipboard`, and installs the provider-neutral
command plus its direct runtime dependencies. A fresh graphical session with a new user manager is required for
recent-document environment inheritance. Graphical logout alone can retain a pre-delivery manager while SSH/other
sessions remain; a coordinated reboot established the new environment in the VM. Check the expanded value before
capture; do not infer launcher/terminal/Open With coverage from a configure pass. No service restart or desktop
entry override is performed. The authorized Task 3 campaign must observe configure idempotence, runtime-only recent
sources/logs, metadata, output, failures and attended capture behavior. See [screenshots](screenshots.md).

## Consequential effects

The steps run in this order:

| Step | Applied state |
|---|---|
| `visual/theme` | Reviewed product theme including its backgrounds and GTK3/GTK4 palette colors, and initialize-only current theme/background links |
| `visual/gtk4` | Shared native GTK4 resources, published independently of selectable palettes, and the native `MirrorOS-default` GTK4 entry and icon theme |
| `visual/gtk3` | Shared native GTK3 resources and widget assets, and the native `MirrorOS-default` GTK3 entry |
| `visual/typography` | Fontconfig, `ttf-jetbrains-mono-nerd`, `ttf-liberation`, `noto-fonts-emoji` and the tracked generic-family policy `/etc/fonts/conf.d/55-mirroros-typography.conf`; an edited or unknown file at that path fails the step ([sources](../../capabilities/visual/typography/sources.md)) |
| `desktop/terminal` | Foot, `/usr/bin/mirroros-launch`, through which MirrorOS opens every application, `ttf-jetbrains-mono-nerd`, `noto-fonts-emoji`, approved native terminal-local defaults and Foot as the terminal for `Terminal=true` desktop entries |
| `desktop/portal` | xdg-desktop-portal, its GTK backend, gnome-keyring and dconf; the system `mimeapps.list`, the compiled dark `color-scheme` and `MirrorOS-default` `gtk-theme` and `icon-theme` dconf defaults and the read-only `portal-check` command; no PAM, user dconf or service activation ([sources](../../capabilities/desktop/portal/sources.md)) |
| `desktop/files` | Strata built by the user from a reviewed recipe, `xdg-user-dirs`, the `files-cwd` command, the initialize-only theme bridge and first-launch offer suppression; fails while another package also owns `org.freedesktop.FileManager1` ([sources](../../capabilities/desktop/files/sources.md)) |
| `desktop/browser` | Google Chrome built by the user from verified Google metadata when the MirrorOS package is missing; replaces a foreign same-name package and records provenance. Enables the graphical-login check and daily user timer without starting them. Configure never upgrades the installed MirrorOS package; use `chrome-update` for an authorized update ([ADR 0032](../adr/0032-chrome-supply-chain-and-update-flow.md), [sources](../../capabilities/desktop/browser/sources.md)). |
| `workflow/node` | `git`, the identified NVM release and declared Node.js version under the user's `~/.nvm`, and a managed environment file |
| `workflow/shell` | Zsh with managed startup files, Zplug and identified plugin sources, shell tools, Starship, a marked bashrc source block, and Zsh as the login shell when it was Bash |
| `workflow/tmux` | tmux with managed native files, TPM and identified plugin sources, the compiled tmux-thumbs helper, wl-clipboard, inetutils, Rust, base-devel, and Sesh built by the user from a reviewed recipe; no `/etc/tmux.conf` |
| `workflow/editor` | Lazygit, tree-sitter-cli, unzip and Go, managed Lazygit and `vim` wrapper files, the external Neovim configuration at `~/code/nvim` linked from `~/.config/nvim`, and its locked plugins, tools and parsers prepared by the user |
| `workflow/git` | Git and GitHub CLI, portable system defaults, create-only user seed, and the Git identity command and invitation ([sources](../../capabilities/workflow/git/sources.md)) |
| `workflow/ssh` | Per-user GCR SSH agent socket and environment, with competing-owner detection ([sources](../../capabilities/workflow/ssh/sources.md)) |
| `workflow/shared-skills` | Initialize-only shared skills for Pi and Claude ([sources](../../capabilities/workflow/shared-skills/sources.md)) |
| `workflow/pi` | ffmpeg, the external pi-config at `~/code/pi-config`, the Pi executable in the user's NVM prefix selected from pi-config's exact declaration, the pi-config runtime dependencies, the identified Google Cloud CLI archive under `~/.local/opt`, the `pi-editor` and `gcloud` links, and the initialize-only `~/.pi` defaults with their npm packages and owned skills |
| `workflow/containers` | Arch rootless Podman, the Docker CLI shim, Compose, and the notice-suppression marker; subordinate ID checks and per-user API socket enablement |
| `workflow/virtualization` | `qemu-desktop` and `edk2-ovmf` for graphical and headless QEMU, plus `virt-viewer` for SPICE; package-only, with no group changes ([sources](../../capabilities/workflow/virtualization/sources.md)) |
| `workflow/dev-tools` | Cosign, Gitleaks, ShellCheck, and Bats; package-only ([sources](../../capabilities/workflow/dev-tools/sources.md)) |
| `workflow/utilities` | `nc`, `dig`, `lsof`, `strace`, `wget`, `rsync`, `pv`, `yq`, `xorriso`, and `mitmproxy`; package-only ([sources](../../capabilities/workflow/utilities/sources.md)) |
| `workflow/toolchains` | Arch `go`, `python`, and `uv`; package-only ([sources](../../capabilities/workflow/toolchains/sources.md)) |
| `workflow/cloud-tools` | Arch `helm` and `terraform`; package-only ([sources](../../capabilities/workflow/cloud-tools/sources.md)) |
| `workflow/database-client` | HeidiSQL from a reviewed local recipe; configure does not launch the GUI ([sources](../../capabilities/workflow/database-client/sources.md)) |
| `workflow/agent-tools` | Arch Codex, pinned NVM npm globals, markitdown on uv, and initialize-only mcporter configuration ([sources](../../capabilities/workflow/agent-tools/sources.md)) |
| `system/audio` | PipeWire, WirePlumber, pipewire-pulse, pipewire-alsa and playerctl; owned volume/media commands, user audio units enabled only, and the approved A2DP preference |
| `system/bluetooth` | BlueZ and bluez-utils; bluetooth.service enabled and started only if inactive and the Bluetooth subsystem exists |
| `system/power` | UPower, brightnessctl, power-profiles-daemon and libnotify; owned commands, enable-only user watcher, PPD enabled and started only if inactive, a tracked logind power-key drop-in with change-triggered reload, a tracked UPower critical battery action, the systemd sleep hook that records each suspend, and the `pm_async`, `hibernate_mode`, `hibernation` and `charge_control` settings on targets that declare them |
| `system/fingerprint` | fprintd and libfprint on every target; the managed `polkit-1` and `sudo` PAM stacks with the `lid-closed` clamshell gate before `pam_fprintd`, and the `tmux-remote` gate for `sudo`; the owned reader, enrollment and invitation commands, and the invitation user unit enabled only while its marker is absent; fails on a locally edited `/etc/pam.d/sudo` ([sources](../../capabilities/system/fingerprint/sources.md)) |
| `system/network` | NetworkManager/systemd-resolved backend and stub, resolver enablement, private migration/recovery and isolated target DNS; no provider/profile edits |
| `system/vpn` | NetworkManager OpenConnect plugin, with an offline registration check; no corporate profile or connection |
| `system/tailscale` | Arch Tailscale, telemetry drop-in, scoped polkit rule and operator unit, and the exit-node pause command; no change to service state or login |
| `system/keyboard` | `mirroros-kanata` built by the user from a reviewed recipe, shipping Kanata, the `mirroros-kanata` system user, the udev grant of the built-in i8042 keyboard and `/dev/uinput`, the `uinput` modules-load entry, the never-enabled session-bound template unit and its polkit rule; the Ferris map and `keyboard-mode` under `/usr/share/mirroros/keyboard`, and the mode restore user unit enabled only. Nothing is started and the user joins no group ([ADR 0033](../adr/0033-session-bound-keyboard-remapping-with-kanata.md), [sources](../../capabilities/system/keyboard/sources.md)) |
| `system/maintenance` | `pacman-contrib` and `pacutils` for the read-only Arch update preflight, and the tracked maintenance notice service and timer under `/etc/systemd/user`; the timer is enabled for the selected user without activation ([ADR 0039](../adr/0039-installed-system-maintenance-boundary.md), [sources](../../capabilities/system/maintenance/sources.md)) |
| `desktop/compositor/providers/hyprland` | Session and greeter with the shared resolved-first layout list (`us,es` declared), the approved Story 4.3 and hardware bindings, runtime-only display helper, the greeter layout indicator, Wayland greeter, one uwsm session entry, the file manager chords, and the Hyprland portal backend with `grim`, `hyprland-portals.conf`, the user `xdph.conf` and the portal-dialog window rules |
| `desktop/screenshot` | Provider-neutral screenshot command with validated modes and optional pre-output annotation, backend status supervision, actionable failures and journal diagnostics ([screenshots](screenshots.md)) |
| `desktop/clipboard` | cliphist, wl-clipboard and fzf; the owned runtime-only `clipboard-history` command and two approved text/PNG watcher user units, enabled without starting for `graphical-session.target` ([clipboard procedure](../procedures/clipboard.md)) |
| `desktop/shell` | Quickshell and the shell's dependencies, the reviewed shell runtime under `/usr/share/mirroros/shell` with its hosted polkit agent, its user unit enabled for the selected user, and the read-only `polkit-check` command; fails while a listed competing polkit agent is started for the user |
| `desktop/reminders` | jq and sound-theme-freedesktop, and the owned `reminder` command with its Omarchy licence under `/usr/share/mirroros/reminders`; no unit, daemon or user state ([sources](../../capabilities/desktop/reminders/sources.md)) |
| `desktop/lock` | hyprlock and hypridle, native lock and idle configuration, a hypridle drop-in, and hypridle enabled for the selected user |
| `visual/branding` | librsvg, the shared MirrorOS wordmark SVG and the PNG rendered from it by the installed `rsvg-convert` |
| `system/memory` | zram-generator and the zram, reclaim and transparent huge page settings selected from `MemTotal`; fails before any change without it. Also the drop-ins that keep the session out of reach of `systemd-oomd` and contain applications, with a cap from 58720256 KiB, the notice service for memory kills and crashes, the service that turns a MirrorOS swapfile on only to hibernate, the GPU memory limit of integrated graphics, and `systemd-oomd` enabled without starting. Reclaim values apply at once; everything else changes at the next boot ([ADR 0057](../adr/0057-memory-policy-by-installed-ram.md), [sources](../../capabilities/system/memory/sources.md)) |
| `system/boot-splash` | Plymouth, the static MirrorOS theme and its selection, the `plymouth` hook drop-in, `quiet splash` on the normal boot entry, and boot images regenerated only when these inputs change |
| `desktop/login` | SDDM and uwsm, explicit `noto-fonts`, the MirrorOS theme without autologin, enable-only login, and graphical default target |

The Nerd Font supplies Starship glyphs but does not provide SDDM's required `ttf-font`; `noto-fonts` supplies that
virtual dependency explicitly. SDDM's mandatory dependencies still include Xorg even though its configured
greeter uses Wayland. No `qt6-wayland` dependency or VM-specific workaround is added without checkpoint evidence.

Managed destinations are:

- `~/.config/foot/foot.ini`: Osaka Jade palette, `JetBrainsMono Nerd Font Mono:size=11`, centered 14x14 padding,
  `term=foot`, and CSI-u Shift+Return / Alt+Shift+Return sequences. Foot reads this before its system default.
  The package-owned `/etc/xdg/foot/foot.ini` is deliberately left intact. See
  [terminal provenance and notices](../../capabilities/desktop/terminal/sources.md).
- `~/.config/mirroros/node/environment.zsh`: the declared Node.js version and PATH entry for the selected runtime,
  plus an on-demand `nvm_load`; NVM is installed by the user without profile edits. See
  [node sources](../../capabilities/workflow/node/sources.md).
- `~/.zshenv`, `~/.zshrc`, `~/.zprofile`: the approved interactive Zsh baseline. Plugins live under
  `~/.local/share/zplug`, provisioned by configure and never at shell startup. User-owned files and links are
  preserved. See [shell sources](../../capabilities/workflow/shell/sources.md).
- `~/.config/tmux/tmux.conf`, `tmux.bindings.conf`, `tmux.navigator.conf`, `tmux.theme.conf`: the approved Tmux
  baseline with Ctrl+A, Neovim-aware navigation, Tokyo Night styling and Prefix+o for Sesh; plugins live under
  `~/.config/tmux/plugins`, provisioned by configure (the tmux-thumbs helper is compiled there as the user) and
  never by Tmux. `sesh-bin` is the only package that is not from an official repository: it is built by the user
  from the reviewed recipe in the product and installed with `pacman -U`, and its package file stays in
  `~/.cache/mirroros/sesh`. User-owned files and links are preserved. See
  [tmux sources](../../capabilities/workflow/tmux/sources.md).
- `~/.config/lazygit/config.yml`, `~/.local/bin/vim`: the portable Lazygit input and the Neovim wrapper that opens Oil.
  `~/.config/nvim` links to the selected `master` of the external Neovim configuration cloned at `~/code/nvim`, only
  while that path is absent; a clone with local work, another origin or divergent history fails with an actionable
  message and is never reset. Preparation runs as the user once per applied commit; configuration revisions are
  intentionally not pinned. See [editor sources](../../capabilities/workflow/editor/sources.md).
- `~/code/pi-config`, `~/.local/bin/pi-editor`, and the Pi executable: pi-config is the selected `master` of the external
  repository, synchronized like the Neovim configuration (local work, another origin or divergent history fails and
  is never reset). The Pi version is selected once per run from its exact `devDependencies` entry; an absent entry
  selects the latest stable release, and a range or malformed value fails without fallback. Pi is installed by the
  user with npm lifecycle scripts disabled, and the pi-config runtime dependencies only when its manifest or
  lockfile changed. Transitive dependencies are not pinned and compatibility is never repaired automatically.
  `pi-editor` links to the pi-config launcher only while that path is absent. See
  [Pi sources](../../capabilities/workflow/pi/sources.md).
- `~/.local/opt/google-cloud-sdk-589.0.0`: the user-installed SDK archive and pinned `kubectl` and GKE authentication
  plugin components. The SDK archive is checked against its size, MD5 and a locally computed SHA-256. Component
  archives are checked against SHA-256 values published in the pinned Google snapshot; a satisfied installation
  uses no network. The three launchers in `~/.local/bin` are linked only while absent. Configure reports and preserves
  a different SDK version, a symlink or nonmatching components. No installer script, SDK update, `gcloud init`,
  authentication or profile edit runs. Account setup, project selection and Application Default Credentials remain
  private, attended steps. See [Pi sources](../../capabilities/workflow/pi/sources.md).
- `~/.pi`: initialized only when the path is absent, with MirrorOS-owned settings, keybindings, instructions and prompt
  templates (voice and text-to-speech disabled; no credentials, sessions or models), the npm packages listed in
  `capabilities/workflow/pi/npm-packages` (installed with lifecycle scripts disabled and a private empty npm
  configuration; this needs access to the npm registry), links to the seven skills from `workflow/shared-skills`,
  and links to the extensions of pi-config. Any existing `~/.pi`, including a symlink or an empty directory, is
  preserved entirely and reported;
  nothing is merged, reset or reconciled inside it. To enable only `mirroros-maintenance` in an existing Pi
  configuration, use the optional one-time link command printed by configure. To adopt newer defaults, move the directory aside
  (for example `mv ~/.pi ~/.pi.backup`) and rerun configure. Initialization is staged outside `~/.pi` and published
  only after validation, so a failed run leaves no partial directory.
- `${XDG_DATA_HOME:-$HOME/.local/share}/mirroros/skills`: MirrorOS-owned store shared by agent configurations.
  Initial delivery and refreshes need GitHub and the public npm registry; unchanged inputs need neither. Configure
  verifies the declared upstream commits, preserves licenses, and marks the four external skills as manual-only.
  The recognized store is replaced atomically; consumer configuration and existing links are not rewritten.
  See [shared skill sources](../../capabilities/workflow/shared-skills/sources.md).
- `~/.config/mirroros/bash/starship.bash`: default Starship initialization for interactive bash; sourced through
  one marked block appended to `~/.bashrc`. No `starship.toml` is supplied.
- `/etc/xdg/mimeapps.list`, `/etc/dconf/profile/user`, `/etc/dconf/db/local.d/00-mirroros-appearance` and
  `/usr/share/mirroros/portal/portal-check`: the single system association file (`inode/directory` to Strata), the
  system dconf defaults (dark, and `Adwaita Sans 9` as interface font), and the read-only session verifier. `dconf update` compiles
  `/etc/dconf/db/local` through `cfg_run` only when the profile or key file changed or the database is missing.
  Configure ensures that the compiled database is readable by the session (`0644`). Configure never starts,
  restarts or reloads portal or user services: portal
  changes take effect at the next login, then run `portal-check`. See the
  [portals and files procedure](portals-and-files.md).
- `strata-bin`, `/usr/share/mirroros/files/files-cwd`, `~/.local/state/omarchy/current/{theme,theme.name}` and
  `~/.config/strata/portal-opt-in-v1`: Strata is built by the user from the reviewed recipe (cache
  `~/.cache/mirroros/strata`) and installed with `pacman -U`; the theme bridge is created only while
  `~/.local/state/omarchy` is absent, and any other existing state is a preserved conflict; the first-launch
  offer marker is written once by `strata --dismiss-portal-prompt`. `cfg_dbus_service_owner_unique` fails the step
  while more than one packaged D-Bus service declares `org.freedesktop.FileManager1`, naming each owner and its
  package; configure never uninstalls Nautilus. See [file manager sources](../../capabilities/desktop/files/sources.md).
- `~/.config/xdg-terminals.list`: `foot.desktop`, the terminal `uwsm app` uses for `Terminal=true` desktop entries.
  A user-owned list (or `~/.config/hyprland-xdg-terminals.list`) is preserved; when the effective list names no
  installed desktop entry, the step fails with an actionable message instead of passing.
- `~/.config/hypr/hyprland.lua`: the managed entry point loads `/usr/share/mirroros/hypr/defaults.lua`, then optional
  personal layers. Product defaults include layouts from `layouts.lua` (the resolved layout first, then `us,es`
  without duplicates), Right Alt Compose, repeat defaults, `dwindle.preserve_split`, the reviewed border theme and
  the approved bindings. `ecosystem.no_update_news = true` suppresses Hyprland's own update-news popup on
  session startup; donation prompts, permission controls, configuration errors and the greeter are unchanged.
  Personal layers can override this default. Independently of the theme, window borders are 2 px, active and inactive opacity are
  0.985 and 0.96, and blur is disabled; no application-specific exceptions are supplied. Configure migrates only exact known earlier entry points and preserves modified files,
  links and existing `hyprland.conf`. The earlier `SUPER+SHIFT+Q` and `SUPER+SHIFT+E` bindings are removed (close:
  `SUPER+W` or `SUPER+Q`; logout: System menu); `SUPER+Return` still launches `mirroros-launch -- foot`.
- `/usr/share/mirroros/hypr/defaults.lua` and `personal-loader.lua`: tracked product files. After defaults and theme,
  the loader executes existing user-owned `~/.config/hypr/monitors.lua`, `input.lua`, `looknfeel.lua`, `bindings.lua`
  and `autostart.lua`, in that order. Configure creates commented `monitors.lua` and `bindings.lua` templates only when absent; it
  never overwrites personal layers or links and does not create the other layers. They are executable Lua;
  errors are reported and later files still load, but changes made before an error are not rolled back. The loader
  uses this HOME-relative path, not a custom `XDG_CONFIG_HOME`. Use `MirrorOSKeys.bind` to register personal
  shortcuts and avoid duplicate registered chords. To replace an existing action without changing its chord, use
  `MirrorOSKeys.replace(id, description, dispatcher)` in `bindings.lua`. Bindings are registered after this file
  runs, even when it fails after partial changes. Direct `hl.bind` can bypass the registry.
- `/usr/share/mirroros/hardware/{volume,media,brightness,battery-limit,power-profile,power-watch}`: validated owned action
  commands; Hyprland delivers `/usr/share/mirroros/hardware/display` for runtime-only layout and clamshell changes.
  Volume is capped at 100%; volume and brightness request measured OSD values, microphone mute a fixed message.
  Missing hardware is reported unavailable rather than assigned a level. See the [hardware procedure](hardware.md).
- `~/.config/wireplumber/wireplumber.conf.d/bluetooth-a2dp-autoconnect.conf`: the evidence-approved A2DP rule,
  following managed user-file ownership. The audio MIT notice is delivered at
  `/usr/share/mirroros/hardware/licenses/omarchy-audio`. User audio units are enabled under `default.target` only.
- `/etc/NetworkManager/conf.d/20-mirroros-dns.conf` and `/etc/resolv.conf`: tracked DNS backend and local stub
  symlink under [ADR 0024](../adr/0024-networkmanager-resolved-dns-integration.md). Enable systemd-resolved;
  running transitions start it only if inactive and reload/republish DNS through bounded mechanism operations,
  never restart NetworkManager. No public DNS provider or connection profile is changed. Conflicting/ambiguous
  legacy resolver state fails rather than being overwritten. Recovery snapshots and mutation diagnostics stay
  root-private under `/var/lib/mirroros/configure/network-dns/`, outside configure evidence. Target commands
  after stub delivery use `arch-chroot -r` inside a private mount namespace with namespace-only transient DNS;
  no host resolver file or mount is changed. Live unshare/mount/lsattr are required; targets under `/run` are
  unsupported for this adapter. See [DNS migration and limitations](hardware.md#dns-integration-and-migration).
- `/etc/systemd/logind.conf.d/60-mirroros-power-key.conf`: tracked `HandlePowerKey=ignore`; configure reloads
  logind, never restarts it, only after this delivery changes in the current step. Running postconditions read
  the effective property through D-Bus; an administrator override that prevents it taking effect fails the step.
  No lid policy, inhibit-delay or lock-timing workaround is added.
- `/etc/tmpfiles.d/60-mirroros-pm-async.conf`: tracked, only on a machine that matches a target declaring `pm_async`
  ([ADR 0055](../adr/0055-per-target-configure-settings.md)); no target declares it now. It sets
  `/sys/power/pm_async` to `0` at every boot; a running configure also applies it at once. On any other machine, or
  when the target stops declaring it, configure removes the unmodified file and the kernel default returns at the next
  boot. An edited or unknown file at that path is kept and fails the step with outcome `4`; move it aside and rerun.
- `/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernate-mode.conf`: tracked `HibernateMode=shutdown`, only on a machine
  that matches a target declaring `hibernate_mode` (the ThinkPad T14s Gen 1 AMD), also when hibernation is disabled,
  where it has no effect. The next hibernation reads it; no service is reloaded. Configure adopts the file that earlier
  installers delivered, identified by its SHA-256. Withdrawal and conflicts follow the same rules as the previous entry.
  Administrators override it under `/etc/systemd/sleep.conf.d/`.
- `/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernation.conf`: tracked `AllowHibernation=no`, only on a machine that
  matches a target declaring `hibernation` (the Framework Laptop 13 Pro). It blocks hibernation and
  suspend-then-hibernate through systemd; the swapfile and `resume=` do not change. No service is reloaded. Withdrawal,
  conflicts and overrides follow the same rules as the previous entry.
- `/usr/lib/modprobe.d/60-mirroros-charge-control.conf`: tracked `probe_with_fwk_charge_control=1` for the
  `cros_charge_control` driver, only on a machine that matches a target declaring `charge_control` (the Framework Laptop
  13 Pro). Configure does not reload the module, restart UPower or rebuild the boot image for it; delivery and withdrawal
  take effect at the next boot. Withdrawal and conflicts follow the same rules as the previous entry. The limit also
  needs the [BIOS steps](hardware.md#framework-charge-limit).
- `/etc/UPower/UPower.conf.d/60-mirroros-critical-action.conf`: tracked `CriticalPowerAction=Hibernate` on every machine;
  the packaged 2% threshold does not change. By UPower's documentation, it falls back to `PowerOff` where hibernation is
  not available. Configure does not restart UPower, so the action takes effect at the next boot.
- `/usr/lib/systemd/system-sleep/mirroros-sleep-record`: tracked hook that systemd runs as root before and after each
  sleep, from the next one on ([ADR 0058](../adr/0058-sleep-record-hook.md)). It writes
  `/var/lib/mirroros/sleep-history.tsv`, which is runtime data that configure neither creates nor removes. See
  [Sleep record](hardware.md#sleep-record).
- `/etc/systemd/user/mirroros-power-watch.service`: tracked unit, enabled for the selected user's
  `graphical-session.target`, never started by configure. At the next login it applies remembered AC/battery
  profiles through D-Bus and sends one critical notification per low discharging episode at or below 10%.
  Profile choices in `$XDG_STATE_HOME/mirroros/power-profiles/{ac,battery}` are runtime user state, not privileged
  configure inputs. Defaults are performance (or balanced) on AC and balanced on battery. The same applies to
  `$XDG_STATE_HOME/mirroros/charge-limit/full-once`, which marks a pending one-time full charge.
- `/etc/pam.d/polkit-1` and `/etc/pam.d/sudo`: tracked complete PAM stacks with the `lid-closed` clamshell gate
  immediately before `auth sufficient pam_fprintd.so`, followed by the vendor `system-auth` includes
  ([ADR 0030](../adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)). In `sudo` the `tmux-remote` gate precedes them
  ([ADR 0056](../adr/0056-remote-tmux-gate-for-sudo-fingerprint.md)). `polkit-1` is created; `sudo` is replaced
  only while it holds the exact packaged content recorded in the
  [fingerprint sources](../../capabilities/system/fingerprint/sources.md) or the last delivery. A locally edited
  `/etc/pam.d/sudo` fails the step with outcome `4` naming the file and is never overwritten: restore the packaged
  content or move the file aside, then rerun. Without enrolled prints both stacks prompt for the password as before.
- `/usr/share/mirroros/hardware/{lid-closed,tmux-remote,fingerprint-reader,fingerprint-setup,fingerprint-invite}` and
  `/etc/systemd/user/mirroros-fingerprint-invite.service`: owned commands and a oneshot user unit enabled for the
  selected user's `graphical-session.target`, never started by configure. Configure never starts fprintd, reads
  no reader and enrolls nothing; enrollment is user-run. See the [hardware procedure](hardware.md#fingerprint).
- `/usr/share/mirroros/clipboard/clipboard-history` and `/etc/systemd/user/mirroros-clipboard-{text,image}.service`:
  tracked command (0755) and approved text/PNG watcher units, enabled for the selected user's
  `graphical-session.target` without starting. History and its previews/open files stay under
  `$XDG_RUNTIME_DIR/mirroros/clipboard/`; bare `cliphist` still defaults to disk. The shell hosts the copy-only
  picker and `clipboard` IPC (`open`, `toggle`). See the [clipboard procedure](../procedures/clipboard.md) for
  capture limits, manual watcher control, privacy risks and session checks.
- `/usr/share/mirroros/hypr/shell-bindings.lua`, `window-bindings.lua`, `hardware-bindings.lua`, `clipboard-bindings.lua`: the approved key table and the registry the
  shell's keyboard help reads (`$XDG_RUNTIME_DIR/mirroros-keybindings.tsv`). Nothing is unbound at runtime. See
  [Hyprland bindings provenance](../../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md).
- `/usr/share/mirroros/hypr/keyboard.lua`: runtime layout resolution for the greeter.
- `/usr/share/mirroros/sddm/hyprland.lua`: minimal greeter configuration without logo, splash, or animations,
  using the same layout resolver and Right Alt Compose default.
- `/usr/share/mirroros/wayland-sessions/hyprland-uwsm.desktop`: a link to the upstream session entry. Its directory
  must contain exactly that entry and its `Exec` must contain `uwsm start` and `hyprland.desktop`.
- `/etc/sddm.conf.d/20-mirroros-hyprland.conf`: Wayland greeter command and restricted Wayland session directory.
- `/etc/sddm.conf.d/10-mirroros-login.conf`: `Current=mirroros` and disabled autologin; the exact earlier
  stock-theme file is migrated, any other content is a conflict.
- `/usr/share/mirroros/themes/default/backgrounds`: the default theme's product backgrounds, published inside the
  theme tree and manifest; see [theme sources](../../capabilities/visual/theme/sources.md#backgrounds).
- `/usr/share/mirroros/gtk4`: shared GTK4 CSS, resources and licenses, published as one
  manifest-checked tree by `visual/gtk4`; palette colors remain under `themes/default`. See
  [GTK4 sources](../../capabilities/visual/gtk4/sources.md).
- `/usr/share/themes/MirrorOS-<theme>/gtk-4.0` and `gtk-3.0`: the native GTK lookup entries, each one
  manifest-checked tree published by `visual/gtk4` or `visual/gtk3`; modified, unknown or linked entries are
  conflicts. Only `MirrorOS-default` exists today.
- `/usr/share/icons/MirrorOS-<theme>`: the native icon theme sharing the neutral default-device check and
  palette-colored folder, file-type and device icons over Adwaita, one manifest-checked tree published by `visual/gtk4`; modified, unknown or linked trees are conflicts.
- `/usr/share/mirroros/branding`: the wordmark SVG and its rendered PNG, published as one manifest-checked tree; see
  [branding sources](../../capabilities/visual/branding/sources.md).
- `/usr/share/sddm/themes/mirroros`: the MirrorOS SDDM theme, published as one manifest-checked tree; see
  [login sources](../../capabilities/desktop/login/sources.md).
- `/usr/lib/systemd/zram-generator.conf.d/60-mirroros.conf`, `/usr/lib/sysctl.d/60-mirroros-memory.conf` and
  `/usr/lib/tmpfiles.d/60-mirroros-huge-pages.conf`: the memory policy for the installed RAM. Unmodified files of
  earlier installers are adopted; an edited file is kept and fails the step with outcome `4`. Override them in `/etc`
  instead. See [memory sources](../../capabilities/system/memory/sources.md) and the
  [results on both laptops](hardware.md#memory-policy-validation).
- `/usr/lib/systemd/{system,user}/<unit>.d/60-mirroros-*.conf`: session protection, `systemd-oomd` policy and
  application containment, with the same conflict rule. Override them with drop-ins under `/etc/systemd/`.
- `/usr/bin/mirroros-launch`: opens an application outside the session, so that low memory closes it first. Use it in
  personal shortcuts too: `mirroros-launch -- <command>`.
- `/usr/share/mirroros/hardware/crash-watch` and `/etc/systemd/user/mirroros-crash-watch.service`: notices for memory
  kills and crashes, with the same conflict rule. The service begins at the next graphical login.
- `/usr/lib/modprobe.d/60-mirroros-gpu-memory.conf`, only with integrated graphics and enough RAM: how much memory the GPU
  may use, with the same conflict rule. `system/boot-splash` rebuilds the boot image when it changes or is withdrawn, and
  it takes effect at the next boot.
- `/etc/fstab`, only with a MirrorOS swapfile: the installer's exact swap line gains `noauto`, and the previous file is
  kept as `/etc/fstab.mirroros-backup`. An edited line is reported and kept, and the step continues. The service and
  drop-ins are tracked files. See [Hibernation swapfile](hardware.md#hibernation-swapfile).
- `/usr/share/plymouth/themes/mirroros/`, `/etc/plymouth/plymouthd.conf` and
  `/etc/mkinitcpio.conf.d/90-mirroros-plymouth.conf`: the static Plymouth theme, its selection and the hook
  drop-in; the boot entry gains `quiet splash`. See
  [Boot splash overlay](#boot-splash-overlay).
- `/usr/share/mirroros/shell`: the shell runtime, published as one manifest-checked tree; `/etc/systemd/user/
  mirroros-shell.service`: its user unit; `~/.config/systemd/user/graphical-session.target.wants/mirroros-shell.service`:
  its enablement for the selected user. Personal preferences (`~/.config/mirroros/shell.json`) and private state
  (`~/.local/state/mirroros/shell`) are never read or written. See
  [shell sources](../../capabilities/desktop/shell/sources.md) and the [desktop shell procedure](desktop-shell.md).
- `/usr/share/mirroros/polkit/{agents,polkit-check}`: the competing-agent list and the read-only session check. The
  shell hosts the polkit authentication agent ([ADR 0030](../adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)).
  The step fails with outcome `4` while an active XDG autostart entry or an enabled global or user unit starts a
  listed agent (including `hyprpolkitagent`); the console names only the failed postcondition, and `configure.log`
  names the starter, its package and the next action. Configure never removes, hides or disables a competitor:
  disable the unit, hide or remove the entry, or uninstall the package as named, then rerun. After a new login,
  `/usr/share/mirroros/polkit/polkit-check` exits 0 when `mirroros-shell.service` is active and no listed agent runs.
- `~/.config/hypr/hypridle.conf`, `~/.config/hypr/hyprlock.conf`: lock after 300 seconds idle and before sleep,
  screen off after 330 seconds idle or 30 seconds idle while locked, suspend after 900 seconds idle when
  `/usr/share/mirroros/lock/idle-suspend-allowed` finds a discharging battery and no remote session, the
  `us` layout before every lock, the while-away lock marker hooks, and one password field over the blurred selected
  background with the selected theme's colors (ADR 0021) and system PAM authentication; `/etc/systemd/user/hypridle.service.d/10-mirroros.conf`: stale-marker cleanup before hypridle
  starts; `~/.config/systemd/user/graphical-session.target.wants/hypridle.service`: enablement of the packaged unit
  for the selected user. See [lock sources](../../capabilities/desktop/lock/sources.md).

The hardware steps check effective system state in running context and declared files/enablement in target
context. A missing Bluetooth subsystem is reported unavailable with the service still enabled; when present,
Bluetooth must be active. Battery and backlight absence are reported without failing configure. Audio delivery
and VPN plugin registration do not prove audible output or authentication. No profile or secret is created by
`system/vpn`. `system/keyboard` never starts or enables a Kanata instance; a target without the built-in i8042
keyboard reports Ferris mode unavailable at runtime ([Ferris mode](hardware.md#ferris-mode)).
See the [hardware validation matrix](hardware.md#validation-matrix) for pending real-machine checks.
Configure never starts, restarts or reloads user audio, the power watcher, clipboard watchers, shell, hypridle or desktop.

SDDM is enabled, **never started or restarted**; `graphical.target` becomes the default. Postconditions check the
SDDM display-manager alias, the absence of another enabled display manager, and the default target. Configure
does not automatically disable conflicting display managers. On outcome `0`, the final informational line says
the graphical login is available at the next boot. Reboot only after reviewing the outcome and evidence.

The user session's keyboard repeat defaults are a 230 ms initial delay and 62 repetitions per second,
matching the maintainer-approved host behavior. The greeter retains its compositor repeat defaults: the
reconstruction A/B check recovered login after removing the explicit repeat fields from that file.
This does not identify an individual offending field. These settings do not change pointer sensitivity.

### Virtual display defaults

The managed Hyprland session loads `/usr/share/mirroros/hypr/monitors.lua` through provider defaults, and the SDDM
greeter loads it directly with `dofile`, at each configuration load. A general rule requests preferred mode,
automatic position and scale 1. A specific `Virtual-1` rule requests `1920x1080@60`, automatic position and
scale 1.6. Any output named `Virtual-1` matches, not only the local QEMU lab. Personal monitor rules load after
product defaults in the user session; the greeter does not load them. The session also sets `GDK_SCALE=1`.

Three more rules follow the screen, on any machine or connector
([ADR 0055](../adr/0055-per-target-configure-settings.md)). They match the start of the screen's description and use
its preferred mode:

| Screen | Scale | Position |
| --- | --- | --- |
| Framework Laptop 13 Pro panel | 2.133 | `2752x252` |
| T14s panel | 1.333 | `2752x342` |
| MSI MAG342CQR | 1.25 | `0x0` |

The laptop sits to the right of the MSI, with the bottom edges of both screens aligned.

A personal rule replaces one of these only if its `output` names the connector (`eDP-1`) or the description
(`desc:...`, as reported by `hyprctl monitors all`). Hyprland uses a personal rule with an empty `output` only for
screens that no other rule matches. Full descriptions can contain a serial number; keep it out of tracked files.

This rule does not configure the live console, kernel framebuffer, firmware or boot menu. Kernel `video=` changes
are a separate boot-policy decision, not an implicit part of desktop scaling. Configure publishes the files but
never reloads the compositor or restarts SDDM; review them at the next session and greeter start.

When `/sys/class/dmi/id/sys_vendor` reads `QEMU`, the reference VM identity of
`targets/reference-vm/target.json`, session defaults also set `quirks.skip_non_kms_dmabuf_formats = false`.
Hyprland 0.57 enables that quirk by default and then advertises only dmabuf formats that a monitor's primary
plane can import. The virtio-gpu plane offers `XRGB8888` alone, so GPU-rendered clients lose their alpha channel
and transparent surfaces, such as the idle notification layer, render black. Other machines keep Hyprland's
default. A runtime `hl.config` change did not alter the formats offered to a new client; a new session did.
The greeter does not load it. `tests/capabilities/desktop/hyprland/vm-dmabuf-formats.test.lua` covers the
condition.

### Right Alt Compose and native overrides

`kb_options = "compose:ralt"` makes Right Alt a Compose key in the managed session and greeter. The console keeps
`/etc/vconsole.conf`, which is not changed. The session and the greeter load one list from `layouts.lua`: the
resolved layout first, then the declared product layouts `us,es` (DEC-017) without duplicates, switched with
`SUPER+I` and `SUPER+SHIFT+I` in both ([ADR 0015](../adr/0015-greeter-keyboard-layout-switching.md)); the lock
screen uses the resolved layout without switching and restores the previous layout after unlocking.
Validation rejects a declared layout missing from the XKB data
before any package change.
This replaces Right Alt's normal AltGr role. Do not assume layouts that depend on AltGr are unaffected.

To retain AltGr in a session using the managed entry point, put the desired native configuration in the personal
`~/.config/hypr/input.lua`, for example `hl.config({ input = { kb_options = "" } })`. It loads after the product
defaults. The greeter uses `/usr/share/mirroros/sddm/hyprland.lua` and requires a separately reviewed root edit.
Review the resulting native configuration before the next session/greeter start; configure never reloads the
compositor or restarts SDDM. Existing customized session entry points remain user-owned and do not automatically
adopt personal layers.

The prototype confirmed the reported accented-character sequence in the graphical session. Contract checks
prove native declaration delivery and unchanged layout resolution, not all keyboard layouts or graphical
greeter behavior; fresh-session and greeter interaction remain attended verification.

### File ownership and safe rerun

All home-directory writes run as the target user through `runuser`. Files are created when absent and updated
only when they carry the `managed by MirrorOS configure` header and differ. Non-managed files and symbolic links
are preserved and reported as user-owned; their postconditions only check existence, not the managed contents.
A user-owned legacy `~/.config/hypr/hyprland.conf` prevents creating a shadowing Lua configuration. Hyprland's
entry point is a stricter exception: only exact known earlier contents are migrated, even if a modified file retains
the managed header. Personal layer files are not written by configure.

The shell runtime, the shell unit, the hypridle drop-in and the binding files are tracked deliveries: configure
records what it delivered (`/var/lib/mirroros/configure/delivered/`, or the runtime's `.mirroros-manifest`), so a
local edit is detected even when it keeps the managed header. An absent destination is created and the intact
previous delivery is updated; an edited, unknown or linked destination is a conflict that fails the step with
outcome `4` and is never overwritten. Move it aside (or restore it) and rerun.

System-unit live activation is bounded inside the helpers, not selected by context branches in steps.
`cfg_unit_start <unit>` checks `systemctl is-active` and starts only an inactive unit, recording a change.
`cfg_unit_reload <unit> <governing-file>` uses `systemctl reload`, never restart, only after that absolute path
changed through `cfg_system_file` or `cfg_tracked_file` in the current step of this run. An unrelated change,
an unchanged file or a preserved user-owned file cannot trigger the reload. The per-path change record is
in memory, reset for each step and never reused by a rerun. Both helpers validate unit names (the `.service`
suffix is optional) and do nothing in target context, including no unit queries. They do not start user units.
A failed start or reload remains a step failure, not a successful change.

User units are enabled offline by creating the selected user's own `graphical-session.target.wants` link, as
that user; no user manager or bus is needed and no other account is affected. A user's own unit file or mask in
`~/.config/systemd/user/` is preserved. Configure never starts, restarts or reloads the shell, hypridle or the
desktop in either context: a running session picks up the new units at its next login.

`~/.bashrc` is never rewritten: one block between `# BEGIN MirrorOS configure` and `# END MirrorOS configure`
sources the managed Starship file. A linked bashrc is preserved; malformed or duplicate markers require manual
repair. Existing conflicting system links are also preserved rather than removed.

A full rerun starts from the beginning. Satisfied steps report `unchanged`, changed steps report `changed`, and
execution stops at the first failure. Later steps are recorded as `not_run`; there is no resume state. An already
configured rerun performs no package transaction. The complete graphical and rerun proof belongs to the VM
checkpoint, not just the mechanism tests.

### Boot splash overlay

`system/boot-splash` changes only a recognized MirrorOS boot configuration: the shipped systemd-boot entries and
preset (`ext4-systemd-boot`, `btrfs-systemd-boot`). Inspected files are parsed as data before anything is written; a
missing boot entry, an unknown hook override, a link, an edited entry or a local Plymouth theme selection is
preserved and fails the step with outcome `4`. Any other file in `/etc/mkinitcpio.conf.d/` that sets `HOOKS` is an
unknown override, even when a retired boot layout left it there, because `mkinitcpio` still reads it. Files of another
boot loader are ignored. The ESP must be mounted at `/boot`.

Only `quiet` and `splash` are appended; root, subvolume, zswap and resume parameters keep their values. The
systemd-boot fallback entry keeps the base command line and is the menu path without the splash. Boot images are
regenerated with `mkinitcpio -p linux` only when a managed input changed, including the GPU memory limit of
`system/memory`, or an earlier regeneration is still pending
in `/var/lib/mirroros/configure/boot-splash.state`. Completion is
recorded only after the effective parameters, the referenced boot files and the theme inside each normal boot image
are checked; a failed or interrupted regeneration stays pending and is retried by the next run. Configure never
reboots. See the [greeter and Plymouth procedure](greeter-plymouth.md) for diagnostics and recovery, and its
[VM qualification record](greeter-plymouth.md#vm-qualification-record) for the bounded VM evidence.

## Tailscale

Configure installs Tailscale but does not enable, disable, start, stop or restart it. A fresh installation leaves
it disabled and inactive. From a local, active session, use `systemctl start tailscaled.service` and
`systemctl stop tailscaled.service` without a password. Starting can resume a previously configured connection.

In the default bar, the Tailscale icon is dimmed when the daemon is stopped and highlighted when an exit node is
active. Turn the **SERVICE** switch on to start the daemon. The tailnet view is read-only until you choose
**Allow control** in the **TAILNET** row and authenticate. Choose **Log in** when prompted and complete
authentication in the browser. The panel closes once the desktop URL opener starts and does not collect credentials.
Once logged in, the **TAILNET** switch
connects or disconnects the tailnet without stopping the daemon. The machine list labels offline machines and
offers a copy menu for each machine, including offline ones. Choose **Direct internet** to use the current
internet connection without disconnecting from the tailnet. The panel blocks exit-node changes while
NetworkManager reports an active VPN. Turning the **SERVICE** switch off cancels any in-progress panel login,
stops the daemon, and discards any pending captive-portal pause.

For attended terminal login, run `sudo tailscale up` and follow the authentication URL yourself. To opt in to
operator control at login, use `sudo tailscale up --operator="$USER"` instead. For a running daemon, the tracked
`mirroros-tailscale-operator@<user>.service` unit grants the same control and requires self-authentication for your
own instance. The grant persists after stopping the daemon. It permits changing Tailscale preferences from the
CLI, including connecting, disconnecting and selecting an exit node; it does not grant general root access.

`--accept-routes` is an explicit user option, not a MirrorOS default. Do not use it with the corporate VPN:
overlapping Tailscale subnet routes take precedence. Use an exit node only while the corporate VPN is disconnected.
For concurrent use, leave both options off. MirrorOS does not change routing or DNS to accommodate overlap.

The `TS_NO_LOGS_NO_SUPPORT=true` drop-in opts out of Tailscale daemon log uploads; Tailscale support will not have
those logs. Configure leaves `/etc/default/tailscaled` untouched. A drop-in change applies at the next daemon
start after systemd has loaded it. If systemd reports that the loaded unit changed on disk, an administrator
must run `sudo systemctl daemon-reload` before the next start. Configure does not reload systemd or restart
an already running daemon to apply the drop-in.

## Git identity and SSH agent

MirrorOS delivers portable defaults in `/etc/gitconfig`; an existing file without the managed header stays
untouched. If neither `~/.gitconfig` nor `~/.config/git/config` exists, configure creates the latter with
commented recommendations only. The seed belongs to you: configure never overwrites it or `~/.gitconfig`.

Use **Setup › Config › Git** to run `mirroros-setup-git` in Foot. It remembers the primary name and email and
can apply a separate pair to repositories with a matching github.com remote. Leave an input empty to keep
its current value. For a repository-specific override, set `user.name` and `user.email` with `git config --local`
inside that repository. Configure does not collect identities.

At graphical login, the one-time invitation offers the same command if there is no global email. It marks itself
done and disables its user unit before notifying. To be eligible for another invitation, remove
`${XDG_STATE_HOME:-$HOME/.local/state}/mirroros/git-invited` and rerun configure before logging in again.
A global email still suppresses the notification; the menu command remains available.

GitHub CLI is installed without authentication or a credential helper. Run `gh auth login` and, if you choose
GitHub CLI as the HTTPS credential helper, `gh auth setup-git` yourself. Neither sets commit authorship.
For synchronized external repositories, keep `origin` on HTTPS for configure. If you prefer SSH for pushes,
set a remote `pushurl` with `git remote set-url --push origin <ssh-url>` or use `pushInsteadOf`, not `insteadOf`.

MirrorOS enables the GCR SSH agent socket for the selected user and manages
`~/.config/environment.d/60-mirroros-ssh-agent.conf`. Log out and back in after configuring a running system;
configure does not start the socket. When a passphrase-protected key is first used, `gcr-prompter` offers to
remember its passphrase in the login keyring. The agent does not replace GitHub CLI authentication.

Restore your `~/.ssh` files yourself. Keep `~/.ssh` at mode `0700` and use `chmod 600` on each private key and
on `~/.ssh/config`. MirrorOS does not deliver SSH client configuration or read or load keys during configure.
If configure reports a competing SSH agent or socket assignment, follow the reported next action and retry.
Also remove any unwanted agent startup such as `eval $(ssh-agent)` from your shell startup files: configure
cannot detect it there, and it can override the socket in that shell.

## Rootless containers

`docker` invokes Podman. The packaged login profile supplies `DOCKER_HOST`; MirrorOS does not add a second
export. See [ADR 0035](../adr/0035-rootless-podman-container-engine.md) and the
[package sources](../../capabilities/workflow/containers/sources.md).

- With `--target-root`, configure writes the selected user's `~/.config/systemd/user/sockets.target.wants/podman.socket`
  link to `/usr/lib/systemd/user/podman.socket` without contacting a user manager. At first login, check the socket
  before running any API client.
- On a running system, log in as the selected user before running configure. It enables and starts only the
  user socket if needed. From that session, use `systemctl --user is-enabled podman.socket`,
  `systemctl --user show --property=SubState --value podman.socket`, and
  `systemctl --user show --property=ActiveState --value podman.service` to verify `enabled`, `listening`, and
  `inactive`, respectively. These checks do not activate the API. If the API is active, close clients, wait for
  idle exit, then retry. Configure never stops or restarts the API.
- For missing `/etc/subuid` or `/etc/subgid` entries, have an administrator select unused ranges using
  `usermod --add-subuids` and/or `usermod --add-subgids`. Then, as the selected user, run
  `podman system migrate` before retrying configure. Review any reported unit conflict before retrying;
  configure leaves conflicting files and links untouched.

### Compose networks on a VPN

The default rootless network and a Compose-created bridge are separate paths. A Compose bridge subnet can overlap
an active VPN route even when the host and one tested destination work. Configure does not change Podman's default
subnet pools, existing project networks, NetworkManager, DNS, or firewall policy.

1. Connect the VPN and establish a working host baseline against an authorized resource: private DNS resolution
   and TCP to its IP address and port, without relying on DNS for the TCP check.
2. On the host, inspect active routes with `ip -4 route show table all` and `ip -6 route show table all`. As the
   selected user, use `podman network ls` and `podman network inspect <network>` to check existing bridge subnets
   and identify the project's actual network. Compare prefixes locally, including routes on all relevant VPN
   interfaces. Assess default-route coverage separately from a specific overlapping destination prefix. Do not
   publish private destinations or raw routes.
3. If a Compose network overlaps a VPN prefix, choose a project-local subnet that does not overlap active LAN or
   VPN prefixes or existing container subnets. There is no universal replacement range. For a project using the
   implicit `default` network, merge this into its Compose configuration and supply a locally reviewed
   `COMPOSE_SUBNET` value. If the project uses a named network, configure that network instead.

   ```yaml
   networks:
     default:
       ipam:
         config:
           - subnet: "${COMPOSE_SUBNET:?Set a locally reviewed subnet}"
   ```

4. Validate the resolved configuration privately with `docker compose config --quiet`. An existing bridge must
   be recreated for the change to apply. Schedule the project interruption, check its data and volume policy,
   and bring down only that project with `docker compose down` (do not pass `--volumes`), then start it again.
   Do not remove shared or external networks as part of this procedure.
5. Inspect the effective subnet again and independently repeat TCP by IP and private DNS from the project and a
   container on the default rootless network. Recheck for overlap when VPN or local routes change. Record only
   pass, fail, or blocked. A missing or failing host baseline does not count as a pass.

## Runtimes and project-owned tools

Configure delivers the Arch baseline; it does not select project-specific runtimes or install project tools.
See the [toolchain record](../../capabilities/workflow/toolchains/sources.md) for Go toolchain selection,
project tools (`tool`, `tools/go.mod`, project-local `GOBIN`, or `go run`), and Python environments and
applications (`uv`, `uv pip`, and `uv tool`), including recovery after an Arch Python minor upgrade.

The [Node.js record](../../capabilities/workflow/node/sources.md#project-nodejs-versions) describes on-demand
NVM, command-scoped `nvm exec`, and how `nvm use` or user-managed mise affects editor and Pi consumers.
The [cloud tools record](../../capabilities/workflow/cloud-tools/sources.md) covers Terraform downgrade risk
on shared state and the Google Cloud SDK ownership of `kubectl` and its GKE authentication plugin.

## Agent tools

Arch maintains `openai-codex` through pacman. Configure does not install the voice package or seed `~/.codex`.
Sign in to Codex separately if needed. Configure converges the exact `mcporter` and `ccstatusline` npm globals in
`~/.nvm/versions/node/<declared-version>` without lifecycle scripts, using empty temporary npm configuration files
and the public npm registry. It never reads or changes `~/.npmrc`.

Use the declared Node.js runtime and put its `bin` directory on the PATH of processes that need `node`, `npx` or
`mcporter`. Globals do not carry over to another Node.js line. In particular, `npx ccstatusline` may fetch from
npm if its local copy is unavailable. A manual upgrade of a managed global is reverted by configure.

`~/.mcporter/mcporter.json` is initialized only if absent. Add missing servers yourself in an existing file.
Set `AIKIDO_API_KEY` in the environment that launches mcporter and perform [Atlassian OAuth](../../capabilities/workflow/shared-skills/skills/atlassian-mcp/README.md)
in your browser. The `npx -y` launches of `@aikidosec/mcp` and `mcp-remote` are unpinned and can fetch code from
npm. Credentials, logins, and any desired Claude Code plugins are user actions, not configure inputs.

### Claude Code and Antigravity CLI

Configure initializes `~/.local/bin/claude` and `~/.local/bin/agy` from verified upstream releases, then leaves
updates to each tool's own updater. Reruns check and report existing installations without enforcing the initial
version. A conflicting launcher is preserved; inspect it manually if the version or native-layout check fails.
Neither upstream bootstrap script nor `agy install` is run by configure.

Launch `claude` or `agy` in the user session and complete the respective sign-in flow. Configure does not manage
login state or install Claude plugins; install the official plugin referenced in the initial settings yourself if
wanted. `~/.claude` and `~/.config/ccstatusline` are initialized independently only while absent. Existing paths
stay untouched. Fresh Claude defaults link to the MirrorOS shared skill store and use the declared Node.js line
for the ccstatusline launcher.

### markitdown recovery

Run inspection or recovery as the target user. Configure uses `/usr/bin/python`, never downloads another
interpreter, and installs only the declared format extras. The commands below assume the default uv tool
locations (`${XDG_DATA_HOME:-$HOME/.local/share}/uv/tools` and `~/.local/bin`).

| Symptom | Cause | Inspect or recover |
| --- | --- | --- |
| `markitdown --version` fails after a Python upgrade | The old uv tool environment still points to an unavailable interpreter | Run `UV_NO_CONFIG=1 UV_PYTHON_DOWNLOADS=never uv tool install --python /usr/bin/python --reinstall 'markitdown[docx,pdf,pptx]==0.1.9'`, then `~/.local/bin/markitdown --version`. Configure also attempts this repair. |
| uv refuses the Arch interpreter | The declared release requires Python `>=3.10,<3.15` | Run `/usr/bin/python --version`. If unsupported, wait for a compatible MirrorOS pin, then rerun configure; do not download another interpreter for this managed tool. |
| Configure reports a non-uv entry point | A manual or pip/pipx install occupies `~/.local/bin/markitdown` | Run `ls -l ~/.local/bin/markitdown` and `pipx list` if installed. After verifying ownership, uninstall with the original installer (for example `pipx uninstall markitdown`), or run `mv -i -- ~/.local/bin/markitdown ~/.local/bin/markitdown.backup`; rerun configure. Do not force uv to overwrite it. |
| User-added extras disappear after repair | Reinstallation restores the declared extras | Inspect with `uv tool list --show-paths`. Keep additional extras project-owned, for example use `uv run --python /usr/bin/python --with 'markitdown[docx,pdf,pptx,xlsx]==0.1.9' markitdown --version` in the project. |
| Tool ownership or version is unclear | PATH may select another installation | Run `command -v markitdown`, `readlink -- ~/.local/bin/markitdown`, `uv tool list --show-paths`, and `~/.local/bin/markitdown --version`. |

### Private npm registry

In the user session, connect the required VPN through the OpenConnect plugin. Select the declared NVM Node.js
line and run `gcloud auth application-default login`. From the project, run its approved setup script that uses
`npx google-artifactregistry-auth` to refresh the short-lived token in the user's npm configuration, then run
`npm install`. When the token expires, rerun the project script with the VPN connected and refresh Application
Default Credentials if prompted. Without the VPN, check VPN and DNS reachability before troubleshooting npm
authentication. Keep registry identifiers, npm configuration, credentials and raw private logs out of evidence.
The workflow is user-owned; configure's npm installs are isolated from it.

## Evidence

Root runs that pass argument parsing attempt to create a run directory under
`/var/log/mirroros/configure/<run-id>/`, or at `--output`. Run IDs contain a UTC timestamp and UUID. The directory
is root-owned and mode `0700` on the real system; output must be absent or empty and must not itself be a symlink.
With `--target-root <dir>`, the default is `<dir>/var/log/mirroros/configure/<run-id>/` and the TSV records
`context target`; on the installed system the same evidence is visible under `/var/log/mirroros/configure/`.
An explicit `--output` is used as supplied to the coordinator, not automatically prefixed by the target root.

| File | Contents |
|---|---|
| `configure.log` | Allowed step commands and their output, validation failures, and step diagnostics |
| `configure-run.tsv` | Run format 2, identity, context, target user, code identity/dirty flag, start/end, outcome, failed step, reason, package mode, guard result, every step's status/postcondition, and total/validation/started-step timing |
| `packages.tsv` | Declared package names, resolved or installed versions, and repositories; not a full dependency inventory |
| `sources.tsv` (when consumed) | Public external source names/URLs, selected refs/commits and declared versions; no configuration or private-state dumps |

Field labels in `sources.tsv` must not contain secret-scanner keywords (`key`, `token`, `secret`, `password`,
`auth`, `credential`, `api`) because retained evidence is secret-scanned without exceptions.

TSV values have tabs and newlines replaced. Git identity uses `git rev-parse HEAD` and a dirty flag when git
and `.git` exist. Otherwise configure reads `commit` and `dirty` from the code root's `identity.json`, using
Bash without Node.js or jq; missing identity data is `unavailable`. The TSV dirty flag is `yes` or `no` when
known. Git is optional. No JSON output, shell trace, user-file dump, or secret input is recorded. Scan copied evidence on the development host with
`gitleaks dir --no-banner --redact <evidence-dir>`; Gitleaks is not a target prerequisite.

Help, parsing failures, damaged-checkout failures before execution, and unprivileged rejections produce no run
evidence. Invalid target-root contexts also produce no run evidence. A non-root process cannot create
root-owned evidence and does not escalate. If the output directory
cannot be created, configure reports that failure; evidence is not guaranteed for an unwritable or invalid path.

### Timing interpretation and collection

Configure records `total`, `validation`, and each started `step.<capability-path>` in its existing TSV.
Validation includes preflight and evidence initialization, not work attributed to the first capability.
Timing rows have five columns (`timing`, interval id, status, duration_ms, reason), distinct from four-column
step-status rows. Available durations are non-negative integer milliseconds at 10 ms effective resolution,
from the first `/proc/uptime` value. Unavailable readings have a safe reason and an empty duration, never a
wall-clock fallback or a placeholder zero. Unstarted steps have no timing row. Historical pre-timing TSV
remains readable without invented timings. See the [field contract](../../capabilities/README.md#configure-timing-evidence).

Total closes before evidence serialization and includes validation, steps, and orchestration. Handled failures
and signals close reached intervals without changing outcomes; hard kills and unwritable evidence gain no
persistence guarantee. Engine `configure` contains this total, which contains validation and steps: do not add
nested durations. The engine retains only this invocation's native `configure-run.tsv`, `packages.tsv`, and
`sources.tsv` when available under `engine/configure/`, through the existing safe VM collection boundary.
The helper is embedded in the ISO/development overlay and copied with installed rerun code; no Node.js timing
dependency or live per-step timing display is added. For the authorization-gated three-run protocol and private
report, see [Installation time measurements](installation-time-measurements.md).

## Normalized outcomes and recovery

| Outcome | Meaning | Next action |
|---|---|---|
| `0` | Help, or all reached steps completed and all postconditions passed | Review evidence; graphical usability still needs the checkpoint |
| `2` | Invalid input or unmet prerequisite; no convergence applied | Resolve every listed problem, then rerun |
| `3` | Explicit cancellation through SIGINT (`Ctrl+C`) | Inspect evidence, then rerun from the beginning |
| `4` | A step's postcondition was not satisfied | Inspect the named step and `configure.log`, resolve the conflict, then rerun |
| `5` | Step command failure, SIGTERM, or SIGHUP | Inspect upstream diagnostics, fix the cause, then rerun |
| `6` | Damaged checkout, unsupported internal context, or contract failure | Restore the checkout or fix the internal contract before rerunning |

For execution failures, output names the step, reason, and next action. From a checkout, rerun
`sudo operations/configure`; after an installer run, boot the installed system and use `sudo mirroros-configure`.
Outcomes `3`, `4`, and `5` never claim readiness. Package download, signature, or keyring failures remain failures;
check network and mirror availability or repair the system keyring deliberately, rather than disabling signature
checks. A missing mirror version may require a full system upgrade or `--refresh`. Preserve the failed run's
evidence and choose a new absent or empty `--output` directory for each rerun.

If a Git remote lookup or fetch fails during a step, configure stops with outcome `5`. `configure.log` names
the repository, remote and branch and advises checking network access (or the declared branch if it was not
found) before rerunning. A failed fetch for a new clone retains the reported staging directory, which may be
removed manually when no longer needed.

## Story 4.3 reconstruction checkpoint

Plan 02-19 Task 3 has reference evidence at clean candidate
`ba6a54634d66aa8cc9e40b2c15d4afa1f514c014`; final story acceptance is still open. The installation used a
verified older base ISO plus explicit candidate input, not an unchanged candidate release ISO.

| Context | Native run ID | Outcome |
|---|---|---|
| Installer target | `20261025T035115Z-de1ed53d-f217-4779-b44d-5b1694a3661a` | 0; all 10 steps changed and passed |
| First running | `20261025T043055Z-f62449d8-855f-4317-8644-cc74fb9860d9` | 0; 9 unchanged, Hyprland changed |
| Identical second running | `20261025T043109Z-c3882350-3144-4618-941c-7c42f2f2fce7` | 0; all 10 unchanged and passed |

All runs record the same clean candidate. Running package/source records are byte-identical; 34 declared package
mappings match target/running. Neither running run performed a package transaction or restarted compositor,
shell or hypridle. The first running run rewrote the managed session file; no pre-run bytes/mode snapshot exists
and the cause is not established. The maintainer reported opening it without modification. Do not relabel that
run unchanged or attribute the difference to a user edit. A later, explicitly reviewed local QEMU resolution
exception is separate from this observation.

Evidence: `evidence/desktop-shell-production/candidate-20261025T032813Z-amended/configure-contexts/` and
`configure-context-comparison.txt`, with selected records hash-checked and secret-scanned. Actual native reload,
logout/startup, one-failure recovery and attended results are recorded in the [shell procedure](desktop-shell.md).
Mouse drag and quiet-runtime failures still block a blanket ready claim; successful configure is not complete
Story 4.3 or full-MVP readiness. No private preferences, notification history or credentials were exported.

## Add a package and rerun

1. Add `<name> <official-repository>` to the owning capability's `packages` file and review its inclusion.
2. Update native configuration and postconditions only when that capability needs them. For a new step, follow
   the [step contract](../../capabilities/README.md#adding-a-later-slice) and add it to the explicit order.
3. Run the shell and mechanism checks, then run `sudo operations/configure` on the installed system.
4. If the pending-upgrade guard blocks the run, deliberately choose a full `sudo pacman -Syu` or rerun with
   `--refresh`; do not refresh databases alone.
5. Review outcome and evidence, exercise the capability, then rerun to check unchanged steps and no package
   transaction. Routine system updates remain outside this stage's role.
