# MVP Environment Scope

This document freezes the scope of the MirrorOS MVP daily environment: the capabilities the ready environment
provides, the providers already decided, the story that owns each open provider choice, and the baseline list of
frequent actions. It is owned by Story 4.1 and replaces a formal capability inventory, as decided by
[ADR 0010](adr/0010-environment-configuration-mechanism-and-scope.md). It defines no schema, identifier grammar, or
dependency graph.

Stories 4.2–4.8, Story 5.1, and Story 5.2 consume this document. The scope is the minimum needed for daily work and does not
aim at parity with any existing machine. Native configuration formats stay authoritative; this document names
responsibilities and does not replace the configuration owned by each tool.

Normative decisions that this scope depends on:

- [ADR 0011](adr/0011-hyprland-compositor-provider.md): Hyprland is the provisional compositor provider.
- [ADR 0012](adr/0012-owned-quickshell-desktop-shell.md): the desktop shell is an owned Quickshell shell.

## Scope list

Each entry has an origin and a provider.

- **Origin** is `installation` when the capability is delivered by the installed system, or `configure` when it is
  applied by `configure` on a newly installed system.
- **Provider** is the decided provider, or `open — selected by Story 4.x` when the owning story still has to select
  it. Software is named only where it is a decided provider choice.
- Installation-delivered entries reference their authoritative source instead of listing packages.

Where a provider is open, the division of work between the desktop shell and a dedicated tool is a guideline for
exploration only. The one frozen principle is that authentication (screen lock and the polkit agent) is never
project-owned QML, with one exception: the polkit agent UI hosted in the owned shell, bounded by
[ADR 0030](adr/0030-shell-hosted-polkit-agent-and-fingerprint.md), where PAM still authenticates. The screen lock is
never project-owned QML.

### System

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| Base system, kernel, and boot | installation | Per installation policy | Source: `install/plan/policy.json`, [ADR 0003](adr/0003-storage-and-recovery-baseline.md), [ADR 0009](adr/0009-storage-option-promotion-and-esp-size.md) |
| Storage with snapshots and rollback | installation | Per installation policy | Source: [ADR 0003](adr/0003-storage-and-recovery-baseline.md), [ADR 0009](adr/0009-storage-option-promotion-and-esp-size.md) |
| zram and hibernation | installation | Per installation policy | Source: [ADR 0007](adr/0007-zram-and-hibernation-policy.md) |
| Wired and Wi-Fi network | installation | NetworkManager | Source: `install/plan/policy.json`; generic configure-owned DNS integration is separate below |
| Per-domain DNS integration | configure | NetworkManager with systemd-resolved and local stub | Story 4.4 reviewed scope expansion, [ADR 0024](adr/0024-networkmanager-resolved-dns-integration.md); preserves public DNS choices, private VPN DNS/domains received dynamically; [hardware procedure](procedures/hardware.md#dns-integration-and-migration) |
| Time, locale, and console keyboard | installation | Per installation policy | Source: `install/plan/policy.json` |
| Administrative privilege | installation | sudo | Source: `install/plan/policy.json` |
| Audio | configure | PipeWire, WirePlumber, pipewire-pulse and pipewire-alsa | Story 4.4 reviewed provider selection; owned volume command and A2DP preference; `pavucontrol` as the advanced audio tool, launched from the audio panel ([ADR 0026](adr/0026-mpris-player-names-and-advanced-audio-tool.md)); [hardware procedure](procedures/hardware.md) |
| Bluetooth | configure | BlueZ (bluez and bluez-utils) | Story 4.4 reviewed provider selection; permanent bluetoothctl terminal path; [hardware procedure](procedures/hardware.md) |
| Corporate Cisco OpenConnect VPN | configure | networkmanager-openconnect with OpenConnect authentication | Story 4.4 scope addition for daily corporate connectivity; NetworkManager owns routes and DNS; owned `vpn-connect`/`vpn-profile` commands for terminal authentication and verified disconnect, launched from the network panel under [ADR 0025](adr/0025-shell-panels.md); private profile procedure in the [hardware procedure](procedures/hardware.md#private-corporate-vpn-procedure) |
| Maintain an existing installation without reinstalling | post-installation maintenance | [Maintenance procedure](procedures/maintenance.md): full Arch upgrades, governed external-package paths, and revisioned configure | [Story 4.7](epics.md#story-47-update-the-system-safely); reference VM upgrade and reboot checks, with recovery guidance |
| Occasional tailnet access | configure | Arch Tailscale | Stopped and disabled by default; attended login and optional operator control; [ADR 0037](adr/0037-tailscale-service-control-and-panel.md) |

### Hardware

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| CPU microcode | installation | Per hardware rules | Source: `hardware/rules/` |
| Graphics | installation | Per hardware rules | Source: `hardware/rules/` |
| Virtual machine guest support | installation | Per hardware rules | Source: `hardware/rules/` |
| Brightness, media keys, battery, lid, and suspend | configure | brightnessctl, playerctl, UPower and systemd-logind with existing hypridle/hyprlock | Story 4.4 reviewed provider selection; owned hardware commands, battery warning, power-key policy and Hyprland runtime display handling; the charge limit, one-time full charge, battery health, 24-hour history and sleep drain in the power panel are a Story 4.9, plan 01-11 scope change under [ADR 0059](adr/0059-battery-charge-limit-through-upower.md); [hardware procedure](procedures/hardware.md) |
| Automatic AC/battery power profiles | configure | power-profiles-daemon | Story 4.4 scope addition for daily-use power behavior; owned command and user watcher remember per-source choices; [hardware procedure](procedures/hardware.md) |
| Fingerprint authentication | configure | fprintd and libfprint with gated `polkit-1` and `sudo` PAM stacks, and patched hyprlock's native fprintd client | Story 4.5 scope addition bounded by [ADR 0030](adr/0030-shell-hosted-polkit-agent-and-fingerprint.md); unconditional packages, the `lid-closed` clamshell gate before `pam_fprintd`, the `tmux-remote` gate for `sudo` ([ADR 0056](adr/0056-remote-tmux-gate-for-sudo-fingerprint.md)), password fallback; attended user-run enrollment from the session menu or a one-time invitation when a USB reader is detected; screen lock fingerprint outside PAM under [ADR 0031](adr/0031-patched-hyprlock-native-fingerprint.md); not for SDDM |
| Built-in keyboard Ferris mode | configure | Kanata 1.12.0 from a reviewed local recipe (`mirroros-kanata`) | Post-MVP keyboard remapping candidate brought forward by [ADR 0033](adr/0033-session-bound-keyboard-remapping-with-kanata.md) (plan 02-44); opt-in for the built-in i8042 keyboard on every target, selected with SUPER+I or the bar indicator; confined, session-bound system service; boot, greeter, TTY login, SSH and the lock screen stay native; external keyboards unaffected; [hardware procedure](procedures/hardware.md#ferris-mode) |
| Camera | configure | Owned `camera-control`, PipeWire discovery and V4L2 controls | [Story 4.9](epics.md#story-49-close-daily-use-gaps), plan 01-04 scope change under [ADRs 0047](adr/0047-camera-panel.md) and [0048](adr/0048-native-camera-validation.md); native Logitech C920 (`046d:08e5`) preview, idle suspend and candidate preview-entry restore passed for the observed sample. Reconnect, runtime resume and Chrome handoff did not reliably preserve the test value; passthrough physical idle did not pass and is diagnostic only. No C920s or platform qualification ([hardware procedure](procedures/hardware.md#camera)). |

### Desktop

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| Wayland compositor and graphical session | configure | Hyprland (provisional) | [ADR 0011](adr/0011-hyprland-compositor-provider.md); Hyprland is the provider, not the architectural capability |
| Graphical login | configure | SDDM with its greeter on Hyprland and a small owned QML theme | Sessions always start through `uwsm start hyprland.desktop`; password login, no autologin; theme bounded by [ADR 0014](adr/0014-native-login-and-boot-presentation.md) |
| Desktop shell: bar, launcher, notifications, OSD, session menu, and bar panels for audio, network/Wi-Fi, Bluetooth, display, power, clock calendar, weather, world clock, Camera, and screen recording | configure | Owned Quickshell shell | [ADR 0012](adr/0012-owned-quickshell-desktop-shell.md); panels are a Story 4.4 scope change (Story 4.3 DEC-016) bounded by [ADR 0025](adr/0025-shell-panels.md), with the terminal paths as fallback; the audio mixer shows MPRIS player names without a shell media service ([ADR 0026](adr/0026-mpris-player-names-and-advanced-audio-tool.md)); the display panel offers the runtime mirror toggle ([ADR 0027](adr/0027-display-panel-mirror-toggle.md)); the clock calendar, weather and world clock panels are a scope change bounded by [ADR 0029](adr/0029-clock-calendar-weather-and-world-clock-panels.md), with open-meteo as the only weather provider and the world clock without people, globe or time-zone change; the bar also shows a microphone indicator while the default source is in use or muted, and the active window label; bounded to these surfaces; started by its own systemd user unit with the uwsm graphical session; Camera is a [Story 4.9](epics.md#story-49-close-daily-use-gaps), plan 01-04 scope change under [ADR 0047](adr/0047-camera-panel.md), with non-IR discovery and a separate preview; the recording panel is a Story 4.9, plan 01-05 scope change under [ADR 0049](adr/0049-screen-recording-with-reel.md); the resource indicator and panel are a Story 4.9, plan 01-06 scope change under [ADR 0054](adr/0054-resource-monitoring-with-a-shell-panel-and-btop.md) |
| Screen lock and idle | configure | Patched hyprlock (`hyprlock-mirroros`) and hypridle (Story 4.3) | Never project-owned QML; password through the packaged hyprlock PAM service, native fingerprint through fprintd outside PAM; packaged hypridle user unit; lock after 5 minutes idle and before sleep; screen off after 5 minutes 30 seconds idle, or 30 seconds idle while locked; suspend after 15 minutes idle only on battery and without remote sessions; the shell's runtime-only Stay Awake indicator prevents these idle steps while active, except the screen off of a locked session, and lock before sleep is unchanged; one password field over the blurred selected background in the selected theme's colors ([ADR 0021](adr/0021-neutral-greeter-and-themed-lock.md)), with a fingerprint glyph and prompt line below the field ([ADR 0031](adr/0031-patched-hyprlock-native-fingerprint.md)) |
| Quick reminders | configure | Owned `reminder` command over transient systemd user timers and shell notifications | Scope change without an ADR (no daemon, privilege, network or provider); relative and ephemeral ("in N minutes"), ends with the session; set from the shell prompt or the command, shown by the bar's Reminder indicator; delivery is a Critical notification with a sound that passes Do Not Disturb; [desktop shell procedure](procedures/desktop-shell.md#reminders) |
| Polkit authentication agent | configure | MirrorOS shell QML agent (ADR 0030) | Story 4.5; UI over `Quickshell.Services.Polkit` hosted in the owned shell, bounded by [ADR 0030](adr/0030-shell-hosted-polkit-agent-and-fingerprint.md); PAM authenticates; no flow data stored or logged; single agent ownership checked by configure |
| Desktop portals | configure | xdg-desktop-portal with the Hyprland backend (Screenshot, ScreenCast) and the GTK backend; FileChooser `strata;gtk`; Secret through gnome-keyring | Story 4.5 (plan 02-35, no ADR); preferences in the Hyprland provider's `hyprland-portals.conf`, the Strata FileChooser selected by laboratory evidence with an accepted quiet-criterion deviation and URL download; gnome-keyring unlocked at SDDM password login by the packaged PAM lines (no MirrorOS PAM change); dark Settings answer from a system dconf default; system `mimeapps.list`; the read-only `portal-check` verifies the session after a new login ([portals and files procedure](procedures/portals-and-files.md)) |
| Clipboard and history | configure | cliphist with the owned `clipboard-history` command, two approved `wl-paste --watch` user units and the shell picker | Story 4.5 scope change without a new ADR (DEC-001); RAM-only history under `$XDG_RUNTIME_DIR`, text/PNG capture, copy-only picker and terminal `fzf` path; watchers bound to `graphical-session.target`, enabled without starting by configure; history pause and disk persistence deferred; reference-VM checkpoint approved in plan 02-38 ([clipboard procedure](procedures/clipboard.md)) |
| Emoji picker | configure | Owned shell overlay with Omarchy's bundled gemoji catalog and CLDR Spanish keywords | Story 4.5 plan 02-44; `SUPER+CTRL+E`; offline English and Spanish keyword search insensitive to case and Spanish accents; Enter copies the exact sequence to the regular clipboard without pasting or synthetic input; reference-VM verified ([desktop shell procedure](procedures/desktop-shell.md#emoji-picker)) |
| Screenshots | configure | Neutral screenshot command with Hyprland-owned Omasnap 1.26.2 from a reviewed local recipe and approved Save As portal patch | Story 4.5 plan 02-40; smart/region/window/full/scroll, pre-output annotation, English OCR, native preview/pins, RAM recent documents and existing clipboard history; Capture menu and PRINT/SUPER+CTRL+ALT+C; reference-VM checkpoint approved in plan 02-40; recording is a separate capability ([Screen recording](procedures/screen-recording.md)) ([screenshots procedure](procedures/screenshots.md)) |
| Capture extras | configure | Neutral Color, direct OCR and QR commands with Hyprland backends and Capture menu entries | Story 4.5 plan 02-41; SUPER+PRINT for Color, SUPER+ALT+PRINT for direct OCR, QR menu-only. Direct OCR uses ordinary clipboard history and defaults to English plus Spanish only for an installation with Spanish language or formats. QR is copied as sensitive and excluded from history. Reference-VM checkpoint approved in plan 02-41 ([screenshots procedure](procedures/screenshots.md#color-direct-ocr-and-qr-code)) |
| Screen recording | configure | omacom Reel at `0d8ed4d` from a reviewed local recipe | [Story 4.9](epics.md#story-49-close-daily-use-gaps), plan 01-05 scope change under [ADRs 0049](adr/0049-screen-recording-with-reel.md) and [0050](adr/0050-compositor-sourced-input-telemetry-for-reel.md); recorder, bar panel, replay buffer (off by default) and editor with MP4 and short GIF export; ALT+PRINT and the Capture menu; clicks and shortcut keys come from a take-scoped Hyprland controller without input-device access. Validated on the native T14s, with configure convergence on the reference VM; Framework qualification pending ([screen recording procedure](procedures/screen-recording.md)) |
| Resource monitoring | configure | Owned bar indicator and shell panel, and Arch `btop` | [Story 4.9](epics.md#story-49-close-daily-use-gaps), plan 01-06 scope change under [ADR 0054](adr/0054-resource-monitoring-with-a-shell-panel-and-btop.md), which accepts btop's two packaged capabilities; SUPER+CTRL+T opens the panel and SUPER+SHIFT+T opens or focuses btop, which follows the active theme. Configure convergence and session checks passed on the reference VM; T14s check and Framework validation pending ([resource monitoring procedure](procedures/resource-monitoring.md)) |
| Keyboard shortcuts | configure | Hyprland native configuration | Conventions belong to Story 4.3, which delivers the approved Omarchy-first key table; each later slice binds its own reserved actions. The session provides `us` and `es` (`us` first); the greeter keeps the resolved layout; both default to Right Alt Compose; AltGr overrides use native ownership rules in the configure procedure |

Story 4.3 source is delivered through configure at reviewed candidate `ba6a546` (plan 02-19). Clean-reference
target/running application, an unchanged second running run, native binding reload, session stop/start, one
shell-failure recovery and bounded attended lock/counter checks have evidence. Final acceptance remains open:
mouse drag remains failed under the reference-VM-only DEC-029 exception, and quiet diagnostics retain a DEC-030
exception narrowed by plan 02-35 to named portal diagnostics; the PipeWire and UPower categories were dropped on
observation, without claiming Story 4.4 closure ([open failures](procedures/desktop-shell.md#open-failures-and-limits)). Unperformed
keyboard, output and hardware checks are not passes. See the [desktop shell procedure](procedures/desktop-shell.md#final-source-verification-checkpoint).
This checkpoint selects no additional providers and does not qualify the complete MVP or target laptop.

### Workflow

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| Terminal | configure | foot | Workbench-local Tokyo Night palette, JetBrainsMono Nerd Font Mono 9, centered 16x16 padding and CSI-u key paths; not a global visual provider selection |
| Interactive shell | configure | Zsh with Starship | Default interactive login shell with Zplug, vi editing, autosuggestions, syntax highlighting, Fzf, Zoxide and local-only Atuin; plugins are provisioned by `configure`, never at shell startup. Bash remains the implementation language of bounded scripts |
| Terminal multiplexer | configure | tmux | Native configuration with TPM plugins (Resurrect/Continuum, Neovim-aware navigation) and Sesh as the session selector from a reviewed local package recipe; Floax is excluded |
| File manager | configure | Strata (Story 4.5) | Replaces the earlier Nautilus placeholder (plan 02-35); attested release binary from a reviewed local recipe with its FileManager1 and FileChooser integrations; follows the MirrorOS theme through a minimal `~/.local/state/omarchy/current` bridge; `SUPER+SHIFT+F` and `SUPER+ALT+SHIFT+F` (focused terminal's directory, tmux-aware); Nautilus is removed by the user, never by configure; plan 02-44 declares `ffmpeg`, `ffmpegthumbnailer` and `gst-plugins-good` for previews and thumbnails; the recipe's Strata 1.2.2 contains the upstream FFmpeg 9.1 preview playback fix ([sources](../capabilities/desktop/files/sources.md#media-previews)) |
| Browser | configure | Google Chrome; Chromium alternative | Story 4.5; [ADR 0032](adr/0032-chrome-supply-chain-and-update-flow.md) and [browser procedure](procedures/browser.md) |
| Default viewers | configure | imv (images), Papers (PDF), mpv (video) from Arch extra | Story 4.5 plan 02-44; system `/etc/xdg/mimeapps.list` defaults for JPEG, PNG, GIF, WebP, BMP, TIFF, PDF, MP4, WebM, Matroska, QuickTime, AVI and MPEG video; user associations keep precedence; no audio, `application/ogg` or `mailto` default; Papers follows the palette through [ADR 0034](adr/0034-libadwaita-palette-stylesheet.md); reference-VM verified ([portals and files procedure](procedures/portals-and-files.md#default-viewers)) |
| Music | configure | cliamp 3.0.2 from a reviewed local recipe, yt-dlp and Spotify via Arch `spotify-launcher` | [Story 4.9](epics.md#story-49-close-daily-use-gaps), plan 01-04 scope change; SUPER+SHIFT+ALT+M opens or focuses cliamp in Foot. Spotify starts from the app launcher, downloads in the user's home, and has no dedicated binding ([music procedure](procedures/music.md)). |

Story 4.9 plan 01-04 verified configure and its unchanged rerun on an existing reference-VM installation. About
centering and dismissal were checked in that VM on the ThinkPad T14s Gen 1 AMD host. Framework Laptop 13 Pro
qualification remains pending. Clean reference-VM installation is carried to the Story 4.8 closure.

### Development

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| Version control | configure | Git and Lazygit | Lazygit is an approved editor integration; portable native settings, no personal state or pager/browser expansion |
| Version control | configure | Git and GitHub CLI | Managed portable Git defaults, create-only user seed, and attended post-install identity setup; GitHub authentication and credential-helper registration are user actions |
| SSH agent | configure | GCR SSH agent | Per-user socket and managed environment; configure detects competing owners without modifying SSH client configuration or keys |
| Editor | configure | Neovim | Package delivered by installation; configuration applied by `configure` from an external configuration repository (Story 4.6, delivered by the bounded workbench in plan 02-17). The workbench synchronizes the current branch tip and prepares only the bounded external tools |
| Coding agent | configure | Pi | Configuration applied from an external configuration repository (Story 4.6, delivered by the bounded workbench in plan 02-17). The workbench installs the executable in the user's NVM runtime and initializes `~/.pi` only when it is absent; an existing directory is never reconciled |
| Container runtime | configure | Rootless Podman with Compose | Story 4.6 ([ADR 0035](adr/0035-rootless-podman-container-engine.md)) |
| Virtualization | configure | QEMU desktop, OVMF, and SPICE viewer | Story 4.6; graphical and headless use; KVM access follows Arch defaults, with no group changes ([sources](../capabilities/workflow/virtualization/sources.md)) |
| Development tools | configure | Cosign, Gitleaks, ShellCheck, Bats | Story 4.6; build, test and repository validation prerequisites ([sources](../capabilities/workflow/dev-tools/sources.md)) |
| Command-line utilities | configure | netcat, dig, lsof, strace, wget, rsync, pv, yq, xorriso, mitmproxy, fastfetch | Story 4.6; fastfetch and the themed System > About window are a [Story 4.9](epics.md#story-49-close-daily-use-gaps), plan 01-04 scope change. About has no shortcut and changes neither OS identity nor user fastfetch configuration ([sources](../capabilities/workflow/utilities/sources.md)). |
| Command-line search utilities | configure | ripgrep, fd and fzf | Story 4.6, delivered by the bounded workbench in plan 02-17 through the shell step; the Story 4.6 host review (plan 02-46) found no missing utility |
| Node.js runtime for Pi and `verify` | configure | NVM-managed Node.js for Pi; `verify` runtime open — selected by Story 5.2 | User-level installation for Pi; the `verify` runtime is a system runtime for Epic 5 verification, not a user's NVM installation; the live-ISO Node.js keeps its installer responsibilities |
| Additional development runtimes and CLIs | configure | Existing NVM Node.js v24; Arch Go, Python, uv, Helm, Terraform and mitmproxy; pinned Google Cloud SDK kubectl and GKE authentication plugin; reviewed nvr and HeidiSQL recipes | Story 4.6 P11 under [ADR 0036](adr/0036-runtime-and-tool-provisioning.md). Project-specific runtime versions and tools stay project-owned; mise is optional and user-managed. Editor and Pi preparation stays eager on the existing NVM runtime ([ownership guidance](procedures/configure.md#runtimes-and-project-owned-tools)). |
| Agent and supporting CLIs | configure | Arch Codex, mcporter and ccstatusline in the declared NVM prefix, and markitdown on uv | Story 4.6 P10 ([sources](../capabilities/workflow/agent-tools/sources.md)); private registry authentication stays user-owned. |
| Cloud CLI | configure | Google Cloud CLI | User-level SDK from a verified archive; authentication and Vertex AI setup stay attended |

### User

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| User account | installation | Per installation policy | Source: `install/plan/policy.json` |
| User configuration linked from external repositories | configure | Per owning story | Linked, not copied (Epic 4 common contract and Story 4.6) |
| Secrets and private state | external | None | Never stored in MirrorOS |

### Visual

| Capability | Origin | Provider | Notes |
|---|---|---|---|
| Typography | configure | Native Fontconfig generic-family policy (`visual/typography`) | Story 4.8; `monospace` prefers JetBrainsMono Nerd Font, `sans-serif` and `system-ui` Liberation Sans, `serif` Liberation Serif, with Noto Color Emoji fallback; Quickshell, the Hyprland group bar and hyprlock request `monospace`, while GTK, foot, SDDM and notification toasts keep their explicit families ([procedure](procedures/typography.md)); reference-VM qualification is recorded in the procedure |
| Coherent color palette across components | configure | Published Osaka Jade (`default`) and Tokyo Night (`tokyo-night`) themes | Story 4.8 reviewed update; dark only. Theme consumers include the Hyprland borders, shell and bar surfaces, lock screen, new Foot terminals, native GTK3/GTK4 themes and icons, libadwaita ([ADR 0034](adr/0034-libadwaita-palette-stylesheet.md)), HeidiSQL, Strata, Neovim and Chrome with interactive approval. SDDM and Plymouth stay neutral ([ADR 0021](adr/0021-neutral-greeter-and-themed-lock.md)). |
| Wallpaper display and selection | configure | Owned Quickshell shell | Story 4.8; bounded by [ADR 0020](adr/0020-wallpaper-selection.md); no separate wallpaper daemon. Single-output VM check passed; multi-output qualification is pending target-laptop availability ([procedure](procedures/desktop-shell.md#wallpaper-interface)). |
| Theme selection | configure | Owned Quickshell picker and `theme-set` | Story 4.8 scope change bounded by [ADR 0046](adr/0046-theme-switching.md); selects only configure-published themes through Style → Theme, SUPER+CTRL+SHIFT+SPACE or the terminal command; not a frequent action. |
| SDDM greeter theme | configure | Owned QML theme | [ADR 0014](adr/0014-native-login-and-boot-presentation.md); neutral splash palette and the shared MirrorOS wordmark (`visual/branding`), reused by the boot splash; VM-qualified with the splash by plan 02-20, without hardware readiness ([record](procedures/greeter-plymouth.md#vm-qualification-record)); the [ADR 0021](adr/0021-neutral-greeter-and-themed-lock.md) anchored layout is VM-qualified on the existing reference installation ([record](procedures/greeter-plymouth.md#adr-0021-greeter-and-lock)) |
| Cursor and icons | configure | Adwaita cursor at size 24 and native `MirrorOS-<theme>` icon theme | Story 4.8 reviewed update; the system dconf defaults (`Adwaita` and initially `MirrorOS-default`) are overridable by the user. |

## Frequent-action list

The frequent actions of the daily environment, at action level. Key bindings are not part of this list; they belong
to the slice that delivers each action, under the binding conventions owned by Story 4.3. Actions inside tmux,
Neovim, Pi, and the browser are owned by their own configuration and are not listed here.

**Session and power**

- Lock the screen
- Log out
- Suspend
- Hibernate
- Reboot or power off

**Launching**

- Open the application launcher
- Open a terminal
- Open the browser
- Open a private browser window (Story 4.5 scope addition; [browser procedure](procedures/browser.md#installation-and-daily-use))
- Open the file manager

**Windows and workspaces**

- Close the active window
- Move focus directionally
- Move the active window directionally
- Resize the active window and toggle floating
- Toggle fullscreen
- Go to a workspace
- Move the active window to a workspace
- Return to the previous workspace
- Go to the next or previous workspace
- Pin a window
- Toggle grouping or tabbed layout and split orientation
- Move a workspace to another monitor
- Switch the monitor layout between external, mirrored, and laptop only (Story 4.4; [hardware procedure](procedures/hardware.md))
- Toggle the dropdown terminal scratchpad

Reviewed Story 4.8 additions ([window-management procedure](procedures/window-management.md)):

- Cycle the layout of the current workspace
- Promote the focused window to the main position
- Toggle a distraction-free desktop (hide the bar and window gaps)

**Desktop operations**

- Capture a region
- Capture the full screen
- Copy and paste in terminal and graphical applications
- Open the clipboard history
- Dismiss notifications and show their history
- Set a reminder

**Hardware controls**

- Raise, lower, and mute the volume
- Raise and lower the brightness
- Play or pause media

**Connectivity**

- Connect to a Wi-Fi network, through the shell or a terminal interface
- Connect a Bluetooth device, through the shell or a terminal interface

**Workflow**

- Start or reattach a tmux session

**Help**

- Show the keyboard-shortcut reference

## Change control

Changes to this document are classified as reviewed updates or scope changes.

**Reviewed updates:**

- Selecting an open provider, by the story that owns it.
- Adjusting the frequent actions before Story 4.8 completes.

**Scope changes:**

- Adding or removing a capability.
- Changing an installation-delivered capability.
- Changing the frequent actions after Story 4.8 completes.

Every change is a git commit that cites the owning story. A scope change also cites its justification: the story,
an ADR when a normative decision is affected, or the Story 6.5 evolution path. This document keeps no in-document
change history; git history is the record.

## Pending target-laptop availability

These items are decided through hardware adaptation once the target laptop can be validated:

- Firmware and BIOS updates (fwupd).
- Other laptop-specific adjustments.

## Deferred and post-MVP candidates

These items are outside the frozen scope. None of them is decided here.

**Deferred candidate requiring an ADR:**

- Plymouth boot splash, optional LUKS encryption, and autologin with LUKS, considered together. Adopting them
  requires a new ADR amending [ADR 0003](adr/0003-storage-and-recovery-baseline.md), and installation would own
  them. Validation would be bounded to automated tests, one boot per bootloader, one hibernate and resume cycle,
  and one Limine snapshot boot. [ADR 0014](adr/0014-native-login-and-boot-presentation.md) adopts only a static
  splash as a configure-owned visual overlay, without encryption or autologin and without amending ADR 0003;
  LUKS encryption and autologin remain deferred under this candidate.

**Post-MVP candidates**, entering through Story 6.5 or an ADR as applicable:

- tmuxinator.
- gh.
- Applications such as calibre, GIMP, and Insomnia.
- LocalSend for local network file sharing (recorded by plan 02-44; adoption is neither approved nor scheduled).
  A review through Story 6.5 must cover the package source, the LAN listener lifecycle, firewall implications and
  the sharing entry points.
