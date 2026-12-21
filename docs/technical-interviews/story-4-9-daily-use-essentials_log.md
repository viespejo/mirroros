# Story 4.9 Daily-Use Essentials — Decision Log

Technical interview for the lightweight Story 4.9 group: system information, webcam, terminal music player and
Spotify. Omarchy (`~/code/omarchy`, `v4.6.0-rc1-764-g2ddeb691a`) is a reference only, not a decision.

## Exploration findings (2026-12-19)

- The reference VM was not running (SSH port 2222 refused); package facts below come from the official Arch
  package database and the AUR RPC, and must be re-observed on the reference VM before being recorded in
  `sources.md`.
- `fastfetch` 2.73.1-1 (extra, MIT). Omarchy's About (`bin/omarchy-launch-about`) adds window fitting, a logo
  sheen, translation and an `/etc/fastfetch/config.jsonc` of its own.
- `v4l-utils` 1.32.0-2 (extra). Omarchy uses it only for webcam detection (`omarchy-hw-webcam`,
  `omarchy-capture-webcam-list`) and the screen-recording overlay. Preview candidates in extra: `snapshot` 51.0-1,
  `guvcview` 2.2.2-4. Chrome already declares `pipewire` for WebRTC.
- `cliamp` 3.0.2-1 is AUR only (`cliamp`, maintained by the upstream author, builds the tag tarball with sha256;
  `cliamp-bin` alternative). Depends on `alsa-lib flac libvorbis libogg mpg123 ffmpeg yt-dlp`, makedepends `go`.
  Omarchy binds it to `SUPER + SHIFT + ALT + M` and ships a `welcome_track` config pointing at Omarchy Radio.
- `spotify-launcher` 0.6.7 is in extra: it installs the official client from Spotify's apt repository with
  signature verification (`sequoia-sqv`). AUR `spotify` 1:1.3.12.2781-1 is the alternative; Omarchy launches
  `/usr/bin/spotify` when present and the web app otherwise.
- In MirrorOS `SUPER + SHIFT + M` is already `master.orientation` (`window-bindings.lua`).
- The shell menu (`MirrorMenu.js`) has no About or utility entry yet.

## DEC-001
- **Question**: What scope and numbering does this plan take?
- **Context/Nuances**: Story 4.9 plans each capability group separately; screen recording and resource monitoring
  have their own interviews. The Story 4.8 closure plan was expected at `01-04` but Story 4.8 must stay last, so it
  moves to the last number once the Story 4.9 plans are delivered. A heavy item (for example the hardware-dependent
  webcam) may still be deferred or split out during this interview without blocking the rest.
- **User Response**: Approved.
- **Decision**: One plan, `01-04-story-4-9-daily-use-essentials`, covering system information, webcam, the terminal
  music player and Spotify. Interview artifacts are `docs/technical-interviews/story-4-9-daily-use-essentials_{plan,log}.md`.
  The plan frontmatter declares no dependencies.
- **Status**: Accepted

## DEC-002
- **Question**: How is the system information summary delivered and presented?
- **Context/Nuances**: Options were the package alone, the package plus an About entry, or an Omarchy-style About.
  Lab trials on the reference VM ran `fastfetch` 2.73.1 extracted to `/tmp/ff` without installing anything and
  without persistent changes; runtime-only window rules were added through `hyprctl eval`. The upstream default
  and small-logo variants (symbol and banner at their native size) were rejected as too small. A faithful Omarchy
  layout with the MirrorOS symbol was preferred. Sizing the terminal in cells (`foot -W`) broke under fractional
  scaling (the window came out narrower than requested and content wrapped and scrolled), which is why Omarchy
  measures and resizes; a fixed logical pixel size with runtime centering was validated instead. A theme switch to
  `default` confirmed the logo follows the theme accent on reopening. The reference VM runs full screen in QEMU on
  the T14s host with the host's scale, so the validated geometry is representative of the target.
- **User Response**: Approved the About entry without a keybinding; asked for the MirrorOS logo in the theme colour,
  the Omarchy layout and balanced margins.
- **Decision**: `fastfetch` (extra, with its `yyjson` dependency) is delivered by `capabilities/workflow/utilities`,
  with the version observed on the reference VM recorded in its `sources.md`. The shell menu gains
  **System > About** (`system.about`) with a new `about:open` action in the closed action table
  (`MirrorMenu.js`, `Menu.qml`); it has no keybinding and is not part of the FR64 frequent-action inventory. The
  presentation is adapted from Omarchy's About (`etc/fastfetch/config.jsonc`, `bin/omarchy-launch-about`, MIT, with
  attribution):
  - Logo: the ADR 0019 symbol scaled 3x (48x24 cells), derived cell-for-cell from
    `install/confirmation/symbol.txt`, drawn in the active theme's `accent` read from `current/theme/colors.toml`
    at every launch.
  - Content: Omarchy's three boxes (Hardware, Software, Age / Uptime / Update) without leading or trailing breaks;
    OS shows "MirrorOS"; branch and channel are removed; the theme comes from `current/theme`; the last update is
    read from `pacman.log`; uptime and CPU use native `fastfetch` modules; host, disk and display use short formats
    that fit the 52-column box; English keys without i18n.
  - A MirrorOS-owned config passed with `fastfetch -c`; nothing is written to `/etc/fastfetch` and the user's own
    `fastfetch` config is not touched.
  - Window: `foot` with its own app id, floating and centered at a fixed logical size of 1000x560 (129x32 cells on
    the reference VM). The launcher centers the 106x26 block from the real terminal size, repaints on resize and
    closes on any key. No Omarchy measuring and resizing, sheen animation or user-editable logo.
- **Status**: Accepted; validation scope amended by DEC-021

## TODO-001
- **Question**: Which capability owns the About launcher, its `fastfetch` config and its window rule?
- **Context/Nuances**: Candidates are `workflow/utilities` (package owner), `desktop/shell` (menu action owner) and
  the Hyprland compositor provider (window rules in `defaults.lua`).
- **Status**: Resolved by DEC-003

## TODO-002
- **Question**: Should the installed system identify itself as MirrorOS in `/etc/os-release`?
- **Context/Nuances**: The live medium ships its own `/etc/os-release` (`NAME="MirrorOS"`, `ID=mirroros`,
  `ID_LIKE=arch`). The installed system keeps the `filesystem` package link to `/usr/lib/os-release`
  (`NAME="Arch Linux"`, `ID=arch`), observed on the reference VM with `filesystem 2025.10.12-1`. Changing it affects
  tools that check `ID=arch` and needs an owner (installation or configure); it is a normative decision for a future
  ADR, outside this plan. The About shows "MirrorOS" through its own key, as Omarchy does, without touching
  `os-release`.
- **User Response**: Approved keeping it out of this plan.
- **Status**: Resolved by DEC-004

## DEC-003
- **Question**: Which capability owns the About launcher, its `fastfetch` config, its logo and its window rule? (TODO-001)
- **Context/Nuances**: Precedent: `workflow/git` and `system/fingerprint` install their commands under
  `/usr/share/mirroros/<capability>/` with `cfg_tracked_file`, the shell menu only references the path through
  `uwsm app -- foot -e <path>`, and every window rule lives in the Hyprland provider's `defaults.lua`. Generating the
  scaled logo during configure was rejected in favour of a versioned file guarded by a test. A dedicated
  `desktop/about` capability was rejected as a configure step for three files whose package `utilities` already owns.
- **User Response**: Approved.
- **Decision**: `workflow/utilities` owns `fastfetch` and the tracked files `/usr/share/mirroros/utilities/about`
  (0755), `about.jsonc` and `about-logo.txt`, with presence postconditions. The logo is versioned already scaled; a
  contract test proves it equals `install/confirmation/symbol.txt` scaled 3x, and `utilities/sources.md` records the
  origin as a new ADR 0019 consumer within that ADR's bounds (no new ADR). The shell's `about:open` runs
  `uwsm app -- foot --app-id=mirroros-about -e /usr/share/mirroros/utilities/about`. The Hyprland provider's
  `defaults.lua` adds the `mirroros-about` rule (float, center, size 1000x560) for class `^mirroros-about$`. A test
  keeps the app id identical in the shell and the rule.
- **Status**: Accepted

## DEC-004
- **Question**: Is the installed system's `os-release` identity a future ADR candidate? (TODO-002)
- **Context/Nuances**: Only the live medium identifies as MirrorOS; the installed system keeps the `filesystem`
  package link to `/usr/lib/os-release`.
- **User Response**: Changing `os-release` is not a future goal.
- **Decision**: The installed system keeps the Arch `os-release` identity; no ADR is planned. The About shows
  "MirrorOS" through its own key.
- **Status**: Accepted

## DEC-005
- **Question**: What does webcam use cover in this plan, and how is it validated?
- **Context/Nuances**: Omarchy's webcam work splits into a camera app (Monologue, an omacom Qt/QML V4L2 recorder
  shipped from Omarchy's own package repository as a removable preinstall), camera detection for menu guards
  (`omarchy-hw-webcam`, `omarchy-capture-webcam-list` with `v4l-utils`), the screen-recording webcam overlay, the
  `XF86WebCam` privacy LED/OSD sync (`omarchy-camera-privacy`, V4L2 `PRIVACY` control) and MIPI camera support
  (Intel IPU7, Snapdragon, including the Snapdragon T14s Gen 6 script `thinkpad-t14s-camera.sh`) through
  `pipewire-libcamera`, `v4l2loopback`, `v4l2-relayd` and Omarchy's relay, guard and tuning commands.
  The target is a ThinkPad T14s Gen 1 AMD (20UJ001RMX). Its integrated camera (`04f2:b6cb`, `uvcvideo`) exposes RGB
  nodes (`video0`/`video1`) and IR nodes (`video2`/`video3`) and no V4L2 privacy control; it has a mechanical
  shutter. The user also has an external Logitech C920s HD Pro (UVC, mechanical shutter, USB microphone handled by
  the existing audio capability). Device access on the host comes from the logind `uaccess` ACL, without the `video`
  group. Chrome reaches cameras directly through V4L2. Snapshot (extra 51.0, GTK4/libadwaita) uses the camera portal
  through PipeWire; on the reference VM it would add `gst-plugin-pipewire`, `gst-plugin-gtk4`,
  `gst-plugins-bad-libs` and `glycin-gtk4`. The reference VM has no camera and no USB redirection channel; the lab VM
  can be relaunched with `usb-host` passthrough. The T14s host is the target laptop, so nothing is left pending
  target-laptop validation.
- **User Response**: Approved; asked to validate on the T14s host instead of leaving pending items, and noted the
  external C920s.
- **Decision**: Webcam use covers Chrome and the session through Snapshot from extra, with its dependencies declared;
  it is launched from the app launcher, without a keybinding and outside the FR64 inventory, and follows the theme
  through the ADR 0034 palette. Monologue (unreviewed new source), the MIPI stack, the privacy sync (no exposed
  control), `v4l-utils`/camera detection (no camera-guarded menu) are not adopted; the overlay belongs to the
  screen-recording plan. Access relies on logind `uaccess`, verified in the VM. Validation runs on the lab VM with the
  C920s and the integrated camera passed through from the T14s host; if the IR camera appears as a usable camera, its
  filtering is decided then, not before.
- **Status**: Accepted; Snapshot part superseded by DEC-006, validation scope amended by DEC-021

## TODO-003
- **Question**: Which configure step owns Snapshot?
- **Status**: Obsolete (Snapshot dropped by DEC-006)

## DEC-007
- **Question**: What shell surface does the webcam component take, and does it need a keybinding?
- **Context/Nuances**: ADR 0025 admits bar-anchored panel popouts with open/toggle IPC and excludes background
  management services and continuous probing. The existing microphone indicator only appears while its source is in
  use. A dedicated `SUPER + CTRL + C` was proposed but is the Capture menu (`omasnap/screenshot-bindings.lua`). Every
  right-section panel already gets the positional `SUPER + CTRL + <N>` chord ("Bar panel N", `panel-at-N`) and Tab
  moves between open panels. Inserting an icon shifts the positional numbers of the panels to its right.
- **User Response**: Option (b); no dedicated keybinding since the icon is there; place it between Tailscale and
  Bluetooth.
- **Decision**: A "Camera" panel under the ADR 0025 model: a `mirroros.camera` bar icon in the right section between
  `mirroros.tailscale` and `omarchy.bluetooth` in `defaults.json`, a bar-anchored popout and open/toggle IPC. The icon
  is shown only while PipeWire reports at least one camera, detected from PipeWire events without polling. No
  dedicated keybinding: keyboard access is the positional `SUPER + CTRL + <N>` chord plus Tab between panels, and the
  camera stays outside the FR64 inventory. The new ADR amends ADR 0025's closed panel list to add Camera; its other
  bounds follow from later decisions. Keyboard help reflects the shifted positional numbers.
- **Status**: Accepted

## DEC-008
- **Question**: Does the Camera panel set a system default camera?
- **Context/Nuances**: The plugin's "system camera" is the PipeWire/WirePlumber default (`wpctl set-default`), honoured
  only by PipeWire or camera-portal clients. Chromium's `kWebRtcPipeWireCamera` is still disabled by default at HEAD
  (`media/capture/capture_switches.cc`); a June 2025 commit (`6c84c06f`) extended the flag's expiry because it would
  not be enabled by default for a few more releases for lack of test coverage. Chrome therefore opens V4L2 directly,
  chooses its own camera and remembers the choice per site. MirrorOS has no PipeWire camera client today. Enabling
  the flag would touch ADR 0032 territory and risk breaking video calls, the main use.
- **User Response**: Approved option (a).
- **Decision**: The panel does not set a system default camera: no `wpctl set-default` and no WirePlumber default
  state. It lists cameras, opens the preview and adjusts image controls; camera choice for calls stays in Chrome. Image
  controls are V4L2 hardware controls and therefore do affect Chrome. A default-camera action may return through Story
  6.5 if Chrome enables PipeWire cameras by default.
- **Status**: Accepted

## DEC-009
- **Question**: How is the camera preview implemented?
- **Context/Nuances**: Shell popups use `HyprlandFocusGrab` (`Ui/PopupCard.qml`): clicking outside closes the panel,
  so a separate `mpv` window (already installed, supports `av://v4l2:`) would close the panel as soon as it is focused
  and image controls could not be adjusted while watching. The plugin therefore puts the controls inside its preview
  window, a separate Quickshell process with QtMultimedia, so a stuck camera driver cannot take down the shell.
  `qt6-multimedia` 6.12.1 plus `qt6-multimedia-ffmpeg` add about 10.7 MiB installed from extra; `ffmpeg` is already
  present on the reference VM.
- **User Response**: Approved option (a).
- **Decision**: The preview is a separate Quickshell process using QtMultimedia, with the image controls inside the
  preview window, rewritten on MirrorOS `Commons`/`Ui` and the MirrorOS theme. `qt6-multimedia` and
  `qt6-multimedia-ffmpeg` from extra are declared. Whether the preview is a layer-shell overlay or a Hyprland-managed
  floating window is decided separately.
- **Status**: Accepted

## DEC-010
- **Question**: Is the preview a layer-shell overlay or a Hyprland-managed window?
- **Context/Nuances**: The plugin uses a layer-shell surface on the Overlay layer anchored bottom-right, with its own
  header drag that moves the margins and on-demand keyboard focus. That stays above full-screen windows and on every
  workspace, but Hyprland does not manage it: no `SUPER` drag, no close-window binding, no window switching, custom
  drag code and a fixed output. A Quickshell `FloatingWindow` (xdg toplevel) is managed by Hyprland and integrates with
  Story 4.8 window management, but does not stay above a full-screen window; checking the camera before a call does not
  need that.
- **User Response**: Approved option (b).
- **Decision**: The preview is a Quickshell `FloatingWindow` with app id `mirroros-camera-preview`. The Hyprland
  provider's `defaults.lua` adds its rules: float, fixed size, bottom-right position and `pin` so it follows workspace
  changes. No custom drag code. It closes with `Esc`/`q` inside the window or the normal close-window binding.
- **Status**: Accepted

## DEC-011
- **Question**: Does the preview offer image controls, and are they persisted?
- **Context/Nuances**: UVC controls (brightness, white balance, exposure, zoom, anti-flicker and others) reset on
  unplug, reboot and often on resume from suspend, when USB re-enumerates the device. The plugin saves them per
  physical camera (udev by-id link) and reapplies them at shell start and when a camera appears, but detects
  appearance through its 10 s polling. Controls are read and written with `v4l2-ctl` (`v4l-utils`, present on the
  reference VM but declared by no step).
- **User Response**: Approved option (b).
- **Decision**: The preview offers image controls with persistence. Only values that differ from the driver default
  are saved, in `$XDG_STATE_HOME/mirroros/camera/<by-id>.json` (directory 0700, files 0600), following the ADR 0025
  `$XDG_STATE_HOME/mirroros/` pattern. Saved values are reapplied when the camera's PipeWire node appears and at shell
  start, without polling; control names and values are validated against the controls the driver exposes. Per-control
  reset and Reset all are offered. `v4l-utils` is declared. The new ADR records this persistent state as an explicit
  bound: user-level V4L2 controls only, no resident service and no privilege.
- **Status**: Accepted

## DEC-012
- **Question**: How are cameras listed and infrared sensors detected without waking devices, and what happens to IR?
- **Context/Nuances**: On the T14s host, PipeWire exposes each `Video/Source` node's `api.v4l2.path`, `node.nick`,
  device ids and cached `EnumFormat` params: the integrated RGB node (`/dev/video0`) offers `YUY2` and `mjpg`, the IR
  node (`/dev/video2`, card "Integrated I") offers only `GRAY8`. Measured with the camera's USB runtime PM
  (`/sys/bus/usb/devices/6-2/power`, `control=auto`): `pw-dump` and `pw-cli ls Node` left it `suspended` with 0 ms of
  added active time, while `v4l2-ctl --list-formats` (the plugin's IR probe) woke it for 394 ms and left it `active`.
  An IR preview is usually black without the emitter, which only face-authentication tools drive.
- **User Response**: Approved the listing mechanism and option (a), hiding IR sensors.
- **Decision**: The shell takes the reactive `Video/Source` node list from Quickshell's PipeWire service; node
  appearance and removal drive the icon visibility and the DEC-011 reapplication. A node is infrared when its PipeWire
  formats are only greyscale (`GRAY8`, `Y8`, `Y10`, `Y12`, `Y16` and equivalents), read through one `pw-dump` query
  only when the camera set changes, never by opening a device. `v4l2-ctl` runs only for an open preview and for
  reapplication when a camera appears. Infrared sensors are hidden from the panel and do not count for the icon; no
  setting controls this.
- **Status**: Accepted

## DEC-013
- **Question**: Which capabilities own the webcam component's command, shell code, packages and window rule?
- **Context/Nuances**: Precedent: `system/audio` (`volume`, `media`, `audio-device`), `system/network`
  (`network-status`, `network-band`, `network-dns`) and `system/vpn` (`vpn-connect`, `vpn-profile`) deliver the owned
  commands their shell panels call, while `desktop/shell` delivers the QML and declares the shell runtime packages.
  Putting everything in `desktop/shell` was rejected because it breaks that pattern.
- **User Response**: Approved.
- **Decision**: A new `capabilities/system/camera` step, registered in `capabilities/configure-steps`, declares
  `v4l-utils` (and `jq` if the command needs it) and installs the owned Bash command
  `/usr/share/mirroros/camera/camera-control`, a bounded rewrite of `webcamctl` covering the `pw-dump` infrared query,
  control read/apply/reset/reapply of saved values, and preview open/close with pid identity checks; there is no
  `set-default` and no polling list. Its `sources.md` carries the plugin's MIT attribution for derived parts.
  `desktop/shell` delivers the `mirroros.camera` widget, the panel and the preview QML (a separate Quickshell process)
  inside the shell tree, declares `qt6-multimedia` and `qt6-multimedia-ffmpeg`, records per-file provenance in
  `UPSTREAM.md` and places the widget between Tailscale and Bluetooth in `defaults.json`. The Hyprland provider adds the
  `mirroros-camera-preview` rule to `defaults.lua`. Tests cover the command contract with a recorded `pw-dump` fixture
  and a fake `v4l2-ctl`, the app id shared by the shell and the rule, and validation of the saved state.
- **Status**: Accepted

## DEC-014
- **Question**: Which plugin features do the Camera panel and preview keep without a system default camera?
- **Context/Nuances**: DEC-008 removed the default-camera action, so the row action changes meaning. The plugin also
  offers an About page, `i` help, mirroring, a controls toggle, a single preview process and a pid-checked stop.
- **User Response**: Approved.
- **Decision**: Panel: cameras without IR sensors, labelled by name and disambiguated by `/dev/videoN` when names
  repeat; `Enter` or a row click opens that camera's preview; arrow keys or `j`/`k` move as in the other panels; the bar
  icon is active while a preview is open; a preview failure is reported in the panel; no About page or `i` help.
  Preview: shows the camera name, resolution and frame rate; `m` or a button mirrors the image for display only,
  without saving; `c` or the gear button shows or hides the controls; `Esc`/`q` close it; opening another camera closes
  the current preview, so there is only one; QtMultimedia's default format and resolution are used, without a selector.
  Controls: integer, boolean and menu controls only; controls locked by an automatic mode are shown disabled while it
  is on; a dot marks changed values; double-click resets one control and Reset all resets every control.
- **Status**: Accepted

## DEC-015
- **Question**: Is `cliamp` adopted, and from which recipe?
- **Context/Nuances**: `cliamp` 3.0.2 (MIT, Go; upstream HEAD `73362f5`, 2026-12-20) plays local files, streams,
  Radio Browser radio, podcasts, Spotify through go-librespot (Spotify Premium and a personal API key required),
  Navidrome, Plex, Jellyfin and Emby, plus 12 user-installed Wasm provider plugins. No telemetry was found;
  `welcome_track` plays only when configured (Omarchy points it at Omarchy Radio); `cliamp upgrade` is an explicit
  self-upgrade subcommand that downloads a GitHub release and cannot replace a root-owned `/usr/bin` binary; MPRIS is
  supported. AUR offers `cliamp` (maintained by the author, builds the tag tarball with sha256, Go verifies modules with
  `go.sum`) and `cliamp-bin` (third-party maintained prebuilt release binary). MirrorOS already builds reviewed local
  recipes unprivileged (Strata, Kanata with `rust` declared), and `go` is declared by `workflow/toolchains` and
  `workflow/editor`.
- **User Response**: Approved option (a).
- **Decision**: `cliamp` is adopted through a reviewed local recipe built from source, derived from the author's AUR
  `PKGBUILD`: the `v3.0.2` tag tarball with a pinned sha256, `go` and `base-devel` as shared build prerequisites, an
  unprivileged build, and runtime dependencies `alsa-lib`, `flac`, `libvorbis`, `libogg` and `mpg123` (`ffmpeg` and
  `pipewire-alsa` are already present). `cliamp-bin` is rejected as a less reviewable third-party prebuilt binary.
  `yt-dlp`, configuration, ownership and the keybinding are decided separately.
- **Status**: Accepted

## DEC-016
- **Question**: Is `yt-dlp` delivered with `cliamp`?
- **Context/Nuances**: `yt-dlp` 2026.12.12-1 is in extra (Unlicense), depends on `python`, `python-certifi`,
  `python-requests`, `python-urllib3` and `yt-dlp-ejs` (YouTube JS challenge scripts, which may need a JS runtime), and is
  absent from the reference VM. `cliamp` uses it for YouTube, YouTube Music, SoundCloud, Mixcloud, NetEase, public
  Bandcamp and Bilibili URLs. The AUR recipe's optional `python-secretstorage` reads browser cookies through the keyring.
- **User Response**: Approved option (a).
- **Decision**: `yt-dlp` from extra is declared with `cliamp`. `python-secretstorage` and browser-cookie access are not
  included. Validation plays a YouTube URL and records whether `yt-dlp-ejs` needs a system JS runtime.
- **Status**: Accepted

## DEC-017
- **Question**: How is `cliamp` configured and launched?
- **Context/Nuances**: `cliamp` ships 22 themes plus `default`, which uses the terminal colours; Foot already follows
  the active MirrorOS theme through each theme's `foot.ini`. Omarchy ships only a `welcome_track` config and binds
  `SUPER + SHIFT + ALT + M` ("Music TUI", launch or focus). In MirrorOS that chord is free and there is no
  launch-or-focus helper. The shell launcher starts every entry with `uwsm app -- <id>.desktop`, and uwsm wraps
  `Terminal=true` entries such as `cliamp.desktop` in the preferred terminal.
- **User Response**: Approved.
- **Decision**: MirrorOS ships no `cliamp` configuration: the `default` theme follows the active theme through Foot,
  there is no `welcome_track`, and `~/.config/cliamp/` belongs to the user (theme choice, `cliamp setup`, Spotify, Wasm
  plugins). The launcher reaches it through its desktop entry. `SUPER + SHIFT + ALT + M` ("Music") focuses an existing
  `mirroros-cliamp` window or runs `uwsm app -- foot --app-id=mirroros-cliamp -e cliamp`, implemented in the binding
  through Hyprland's Lua API if it allows checking clients, otherwise through a small owned command; this is verified
  during implementation. The binding is outside FR64; play/pause remains covered through MPRIS.
- **Status**: Accepted

## DEC-018
- **Question**: How is Spotify delivered?
- **Context/Nuances**: Omarchy installs no native client: its `Spotify.desktop` opens the web app, and
  `omarchy-launch-spotify` prefers `/usr/bin/spotify` only when present. `spotify-launcher` 0.6.7 (extra,
  Apache-2.0 OR MIT, kpcyrd) installs the official client into `~/.local/share/spotify-launcher` from Spotify's apt
  repository, because Spotify forbids redistribution; it verifies `Release` against Spotify's PGP key pinned in the
  package (`5384CE82BA52C83A`, through `sequoia-sqv`) and then the `.deb` hashes, checks for updates at every launch and
  reads `extra_arguments` from `~/.config/spotify-launcher.conf` or `/etc/spotify-launcher.conf` (for example Ozone
  Wayland flags). A Chrome web app would need a web-app mechanism MirrorOS does not have, within ADR 0032. The `cliamp`
  Spotify provider needs Premium and a personal API key and lacks the full client experience.
- **User Response**: Approved option (a).
- **Decision**: Spotify is the native client through `spotify-launcher` from extra. `/etc/spotify-launcher.conf` is
  shipped only if validation shows that Wayland or scaling arguments are needed. `sources.md` records the client as an
  external artifact downloaded at runtime into the user's home by an official package, with Spotify's pinned key. It is
  reached from the app launcher without a keybinding (`SUPER + SHIFT + M` is taken by `master.orientation`) and exposes
  MPRIS for media keys and the audio panel.
- **Status**: Accepted

## DEC-019
- **Question**: Which capability owns `cliamp`, its recipe, `yt-dlp` and `spotify-launcher`?
- **Context/Nuances**: Capabilities group desktop applications under `desktop/*` (browser, files, screenshot),
  hardware and services under `system/*` and development tooling under `workflow/*`. Strata (`desktop/files`) and Kanata
  (`system/keyboard`) show the reviewed local recipe layout: `PKGBUILD`, an unprivileged `build-*` script and build
  prerequisites declared in `packages`.
- **User Response**: Approved.
- **Decision**: A new `capabilities/desktop/music` step, registered in `capabilities/configure-steps`, declares the
  `cliamp` runtime dependencies (`alsa-lib`, `flac`, `libvorbis`, `libogg`, `mpg123`), `yt-dlp`, `spotify-launcher`
  and the shared build prerequisites `base-devel` and `go`; holds `cliamp/PKGBUILD` and `build-cliamp` modelled on
  `build-strata`; installs the built package and checks its postconditions in `apply`; and records provenance in
  `sources.md` (the `cliamp` tag, sha256 and source `PKGBUILD`, `yt-dlp`, `spotify-launcher`, and the Spotify client as
  a runtime-downloaded artefact). `spotify-launcher.conf` is added only if validation requires it. The Hyprland
  provider declares `music.open` (`SUPER + SHIFT + ALT + M`) next to the terminal and browser bindings in
  `window-bindings.lua`, plus a launch-or-focus command only if needed. Tests cover the pinned recipe version and
  sha256 and the existing binding uniqueness and description checks.
- **Status**: Accepted

## DEC-020
- **Question**: How are the scope changes, procedures and attribution recorded?
- **Context/Nuances**: Story 4.9 requires `docs/mvp-scope.md` to record each capability and provider as a scope change
  citing the story. `docs/mvp-scope.md` has a "Command-line utilities" row (`workflow/utilities`) and a "Desktop shell"
  row listing the bounded shell surfaces. `docs/procedures/hardware.md` already documents the shell hardware panels.
  `docs/attribution.md` records copied or adapted upstream material.
- **User Response**: Approved.
- **Decision**: `docs/mvp-scope.md` records one scope change per capability, citing Story 4.9 and this plan: the
  "Command-line utilities" row adds `fastfetch` and System > About; a new "Camera" row records the shell camera panel,
  preview and persisted controls, citing the new ADR and T14s validation; the "Desktop shell" row adds the Camera panel
  to its bounded surfaces; a new "Music" row records `cliamp` from a reviewed local recipe, `yt-dlp` and Spotify through
  `spotify-launcher`. The FR64 inventory is unchanged. `docs/procedures/hardware.md` gains a "Camera" section (panel,
  preview, controls, saved state, hidden IR, passthrough validation); a new `docs/procedures/music.md` covers `cliamp`,
  `yt-dlp`, Spotify, the binding and recipe updates; About is documented in `workflow/utilities/sources.md`.
  `docs/attribution.md` plus the governing `UPSTREAM.md`/`sources.md` record Omarchy's About and
  `ninepointlabs/omarchy-webcam@3d0477f` (both MIT); `cliamp` and `spotify-launcher` contribute packages, not copied
  code, and go in `sources.md`, with the recipe's derivation from the `cliamp` AUR `PKGBUILD` attributed in
  `desktop/music/sources.md`. `docs/architecture.md` references the new ADR.
- **Status**: Accepted

## DEC-021
- **Question**: Does validation on the T14s replace target-laptop validation?
- **Context/Nuances**: DEC-002 and DEC-005 stated that the T14s host is the target laptop and that nothing is left
  pending target-laptop validation. ADR 0005 makes the Framework Laptop 13 Pro (AMD Ryzen AI 300) the MVP physical
  target; ADR 0023 recognizes the T14s Gen 1 AMD as an unqualified profile that adds no qualification or support
  commitment. Story 4.9 requires hardware the reference VM lacks to be recorded as pending target-laptop validation and
  not claimed as working. The Framework camera is also UVC, so residual risk is low.
- **User Response**: Approved; the target has not changed.
- **Decision**: The webcam and the About geometry are validated on the T14s (host and lab VM with camera passthrough)
  and recorded in `docs/mvp-scope.md` and the procedures as validated on the T14s Gen 1 AMD (recognized unqualified,
  ADR 0023) with Framework 13 Pro qualification pending target-laptop availability. No T14s-specific rule is added. This
  replaces the "nothing is left pending target-laptop validation" statements in DEC-002 and DEC-005.
- **Status**: Accepted

## DEC-022
- **Question**: What does the new ADR decide, and how does it gate implementation?
- **Context/Nuances**: The last ADR is 0046. ADR 0029 shows the pattern of partially superseding ADR 0025's panel list.
  About adds only a menu action to the closed table and music adds packages and a binding; neither adds a shell
  surface or persistent shell state.
- **User Response**: Approved; the icon sits between Tailscale and Bluetooth.
- **Decision**: ADR 0047 "Camera Panel" partially supersedes ADR 0025's panel list to add Camera, bounded by: a
  `mirroros.camera` icon in the bar's right section between Tailscale and Bluetooth, shown only while non-IR cameras
  exist (DEC-007); no default camera (DEC-008); a preview in a separate Quickshell process as a `FloatingWindow`
  (DEC-009, DEC-010); controls persisted only in `$XDG_STATE_HOME/mirroros/camera/` (DEC-011); PipeWire event-driven
  listing, `pw-dump` only on camera-set changes and `v4l2-ctl` only for an open preview or reapplication (DEC-012); no
  resident service, privilege, udev rule, network access or polling. ADR 0012 and ADR 0025 otherwise stay in force. The
  first webcam task drafts it as `Proposed`, with its `docs/adr/README.md` index entry under "Shell panels extension"
  and the `docs/architecture.md` reference; a checkpoint asks the maintainer to accept it, and camera implementation
  tasks start only once it is `Accepted`. About and music do not depend on it.
- **Status**: Accepted

## DEC-023
- **Question**: How is the plan verified, and where does the clean installation happen?
- **Context/Nuances**: The Epic 4 common contract requires a clean installation plus configure in the reference VM
  without manual steps, and every slice must work in both execution contexts: the running installed system and a
  target root invoked by the guided installer (units enabled but not started, user configuration through `runuser`,
  unprivileged AUR builds inside the target). The Story 4.8 closure plan already includes a clean installation with the
  first graphical login. The user prefers to verify this plan on the existing lab VM without reinstalling MirrorOS.
- **User Response**: Approved verifying on the lab VM and moving the clean installation to the Story 4.8 closure.
- **Decision**: This plan verifies on the lab VM's existing system: configure in the running-system context and a
  rerun without unnecessary mutation. Automated tests cover the About package, files, logo derivation and shared app
  id; the `about:open` closed action; `camera-control` with `pw-dump` and fake `v4l2-ctl` fixtures (IR, controls,
  reset, reapplication, state validation, pid); `qmllint` of the widget, panel and preview and the `defaults.json`
  position; Hyprland bindings (`music.open` unique and described) and the About and preview rules; and the pinned
  `cliamp` recipe. The installer target-root context (including the unprivileged `cliamp` build in the target and
  `runuser`) is covered by step contract tests, without an installation. Attended lab checkpoints: About (menu, centering,
  theme following); music (`SUPER + SHIFT + ALT + M` launch and focus, local file, radio and YouTube URL with the
  `yt-dlp-ejs` JS runtime finding, MPRIS media keys, Spotify first download, the user's own login with nothing
  committed, Wayland and scaling); camera after ADR 0047 acceptance, with the C920s and then the integrated camera
  passed through (icon, hidden IR, preview and mirroring, controls applied, saved and reapplied on replug, camera left
  suspended at rest per runtime PM, Chrome through Meet or a WebRTC test page). Evidence is secret-free under the
  ignored `evidence/`. The clean reference-VM installation of the Story 4.9 slices is carried to the Story 4.8 closure
  with its first graphical login, as an explicit transferred obligation cited by this plan's SUMMARY and the closure plan.
- **Status**: Accepted
