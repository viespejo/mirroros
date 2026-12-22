# Story 4.9 Screen Recording — Consolidated Plan

## Scope and numbering

This plan covers the Story 4.9 screen-recording group only and serves as its own technical interview, as
`docs/epics.md` requires. It is materialized as `.agents/plans/01-05-story-4-9-screen-recording.md` with no plan
dependencies. It extends the capture capability delivered by Story 4.5, which excludes recording, without reopening
that story, and it picks up the webcam recording overlay that plan 01-04 deferred here. Resource monitoring,
multi-monitor arrangement and the battery panel review follow in later plans, and the Story 4.8 closure plan stays
last. [DEC-001, TODO-001]

## Provider

MirrorOS adopts the merged omacom Reel as its screen recorder and editor rather than writing one. It combines the
Reel recorder and bar panel by `tahadx` (a Go engine and a keyboard-first panel with selection, audio, pause, webcam,
countdown, history, share exports and a replay buffer) with the Omareel Qt/Rust editor (trimming, speed changes,
zooms, synthetic cursor, framing and MP4/GIF export). Omarchy's stock recorder only starts and stops a take with
optional audio, a webcam corner and a bar indicator. [DEC-003]

The merge is upstream `omacom/omareel` PR #52, which waits for the repository rename to `omacom/reel` and the `reel`
packages and, as of 2026-12-21, has no human review. Waiting would not reduce the adaptation work, so MirrorOS plans
and implements against branch `feat/reel-merge` pinned at `0d8ed4d`, re-pins to the first `omacom/reel` release tag
with a reviewed diff once it exists, and reopens the provider decision if the PR closes unmerged. Implementation
reviews the pinned tree, never upstream `HEAD`. [DEC-003, TODO-005, RISK-003]

The source is built unprivileged through a reviewed local recipe, without the prebuilt `reel-native` binary. A bounded
patch replaces its Omarchy integrations (the capture picker, notifications, OSD, menu, launcher, webcam listing, bar
text colour, package hints and the editor's Omarchy theme and background paths) and the bar panel is ported into the
MirrorOS shell. The merged tree already drops Reel's `git fetch` self-update. [DEC-003, TODO-003]

The merge deletes Omareel's native, privilege-free `ext-image-copy-capture` recorder, so capture returns to
`gpu-screen-recorder`. The integration choices follow below. Optional features were
decided one by one rather than discarded, as the following sections record.
[DEC-003, TODO-002, TODO-003, RISK-001, NOTE-001]

Omareel v0.5.0 alone was adopted briefly and then superseded: it is a retiring line with a known audio failure on
Arch's ffmpeg 9.1 and a Hyprland plugin built for 0.57.1 while Arch ships 0.57.2. Reel and Omareel were both reviewed
without malicious indicators; community alternatives either upload to a server, have unclear licences, overlap Omasnap
or are immature. Capture is validated on the host as the validation venue section records, and target-laptop
qualification is recorded as pending.
[DEC-002, DEC-003, DEC-010, RISK-002]

## Capture backend

Capture uses `gpu-screen-recorder` from Arch extra unchanged, because the engine needs it for pause, replay, portal
capture and resolution limits and its `wf-recorder` fallback fails on current Hyprland. KMS capture is the default;
the Arch package's install script grants `cap_sys_admin=ep` to `gsr-kms-server` on every install and upgrade, and
MirrorOS accepts exactly that vendor-applied capability through a new ADR, adding no capability, setuid bit or
privilege of its own. Portal capture through `xdg-desktop-portal-hyprland` stays available as the upstream setting,
at the cost of manual zoom, the portal picker and possible DMA-BUF import failures. A portal-only policy was rejected
because the package installs the privileged binary anyway and reapplies the capability on upgrade, and a
privilege-free `wl-screenrec` backend was rejected as a large divergent engine patch. The host validates KMS capture,
while the procedure documents the portal route for the reference VM if virtio-gpu cannot provide KMS; target-laptop
qualification stays pending. [DEC-004, DEC-010, RISK-001, RISK-002, NOTE-001]

## Input telemetry

Reel's click auto-zooms, click rings, editor shortcut keys and probably its synthetic cursor depend on evdev telemetry
that the engine reads in the user's process, which upstream obtains by adding the user to the `input` group. MirrorOS
does not grant that group, because it would let every user process read every keyboard permanently. It follows the
ADR 0033 Kanata pattern instead: a dedicated system user receives the keyboard and pointer event nodes through a udev
rule, a reviewed helper under that UID reads evdev and publishes only clicks, wheel, taps and modifier shortcuts,
never typing text, on a Unix socket restricted to the session user, the helper runs only while a take records or is
bound to the graphical session through a narrow polkit rule with the ADR 0033 logind check, and an engine patch makes
Reel read that socket instead of `/dev/input`. Unlike Kanata it must cover every keyboard and pointer, including
hotplugged devices. Compositor-sourced events were considered, but Hyprland offers no general Lua mouse-button event.
This needs its own ADR, 0050, with a privilege prototype gate, delivered in its own gated section of this plan;
until then Reel records without input telemetry. [DEC-005, DEC-009]

## Compositor plugin

MirrorOS ships Reel's `reel-capture-exclude` Hyprland plugin, which hooks Hyprland's layer, mirror-buffer and
software-cursor rendering so Reel's overlays and the software cursor that live manual zoom triggers stay out of the
capture instead of being baked into `screen.mp4`. It is built by the same editor recipe during `configure` against the
installed Hyprland headers, and Reel loads it on demand through `hyprctl plugin load` only when its hash matches the
running Hyprland commit; MirrorOS adds no `exec-once`, `hyprpm` or Hyprland configuration for it. A mismatch after a
Hyprland update falls back without failure, shows in `reel doctor`, and is fixed by rerunning `configure`, as the
procedure documents. Because it is the first compositor plugin, runs native code inside the compositor and is coupled
to the exact Hyprland commit, a new ADR bounds it. Recording, pause, audio, webcam and the editor work without it.
[DEC-006]

## Minor optional features

The replay buffer ships as upstream provides it, off by default and enabled from Reel's settings, running a
`gpu-screen-recorder` process only while enabled, with no added privilege or MirrorOS service; its keybinding is
decided with the other bindings. `gifsicle` from extra is declared so GIF exports are optimised, with provenance
re-observed on the reference VM. The merged tree already retires the live shortcut overlay, whose keys the editor now
renders from DEC-005 telemetry, and its Omacut and LocalSend actions, which the bundled editor makes unnecessary.
[DEC-007, DEC-005, TODO-003]

## Live manual zoom

Live manual zoom stays as upstream ships it. During a take Reel installs a runtime-only Lua controller through
`hyprctl eval` with temporary `CTRL`+wheel binds, a pinch gesture, a zero scroll delay and an eased
`cursor:zoom_factor` with panning, and removes all of it on stop without touching on-disk configuration; it shares the
zoom factor with the MirrorOS `SUPER+CTRL+Z` zoom and takes `CTRL`+wheel from applications only while recording. If a
user adds their own pinch gesture, Reel restores it with `hyprctl reload`, which would undo runtime-only state such as
the display mirror; MirrorOS defines no pinch gesture, the procedure documents the caveat and the reference VM
verifies that no reload happens. Its permanent zoom and pan bindings are decided with the other keybindings, and a
cursor-free zoomed capture relies on the compositor plugin. [DEC-008, DEC-006, TODO-003]

## Plan structure and ADRs

The whole group is one plan, 01-05, in gated sections. ADR 0049 "Screen Recording with Reel" comes first: it extends
the ADR 0025 panel list with the recording panel and bounds Reel's persistent state (`config.json`, history and
`.reel` bundles under `~/Videos/reel`), the package-applied `cap_sys_admin` on `gsr-kms-server`, the compositor
plugin and the validation venue; it is drafted `Proposed`, and Reel implementation waits for its acceptance. Delivery
then builds the pinned `0d8ed4d` tree through a local recipe (the Go engine from source without `reel-native`, the
Qt/Rust editor and the plugin) with dependencies and provenance, and integration patches the Omarchy commands and
theme paths, ports the panel into the shell and adds the Capture menu entry, keybindings and notifications. The input
telemetry section follows ADR 0050, modelled on ADR 0033 with a privilege prototype gate, and starts only after that
ADR is accepted; a blocked section does not hold the earlier ones. Documentation and verification close the plan, and
re-pinning to the `omacom/reel` release is maintenance once it exists. [DEC-009, TODO-005]

## Validation venue

Hardware and real-display checkpoints run on the native installed MirrorOS T14s host, because camera and screen
capture are unreliable under QEMU; ADR 0048 only moved the Camera venue, so ADR 0049 records this one, following the
ADR 0033 prototype precedent. They cover KMS capture, audio, webcam, the plugin, live zoom, the editor, input telemetry
and the ADR 0050 gate. The reference VM keeps configure convergence with an unchanged rerun and the installer
target-root contract tests, and the clean installation stays transferred to the Story 4.8 closure. T14s results do not
qualify the Framework target. To avoid harming the current host, each checkpoint first confirms a Limine
pre-transaction snapshot entry, records an inventory of changes and documents rollback: the privileged files ship in
recipe packages so removing them reverts them, the plugin unloads with `hyprctl plugin unload`, the helper is
session-bound, and `sudo` runs in a tmux window as `.agents/lab-access.md` prescribes. [DEC-010, RISK-002]

## Bar widget and panel

Reel's bar mark becomes an always-visible `mirroros.reel` widget in the bar's right section immediately before Camera,
grouping the capture capabilities. It keeps upstream's resting, recording, paused, saving and replay-armed states and
its click actions (open the panel, start or pause or save the replay, open the recordings folder); staying visible at
rest makes an armed replay buffer, a background recording process, always apparent. The panel with Record, History
and Settings is ported onto MirrorOS `Commons`/`Ui` and the ADR 0025 panel model, which ADR 0049 amends to add it, so
it opens by click, IPC, the positional `SUPER + CTRL + <N>` chord and Tab, and the panels to its right shift by one
position in keyboard help. The port drops the Omarchy plugin-host `Bridge.js` and talks to the engine only through
the `reel ... --json` CLI. [DEC-011, DEC-009]

## Keybindings

`ALT + PRINT` starts and stops a take through `reel toggle`, joining the MirrorOS `PRINT` capture family and matching
Omarchy's recording chord, since Reel's own `SUPER + R` and `SUPER + SHIFT + R` are MirrorOS scrolling-width bindings.
The panel has no dedicated chord: it opens by click, the positional `SUPER + CTRL + <N>` chord, Tab and the Capture
menu, and its bar position before Camera keeps that chord stable when a camera comes and goes. `SUPER + ALT + O`
pauses and resumes and `SUPER + ALT + R` saves the replay, as upstream. Zoom and pan keep upstream's `CTRL + ALT`
chords, which the procedure documents as globally reserved, while `CTRL` + wheel stays take-scoped. The Hyprland
provider declares all of them in `window-bindings.lua` with ids and descriptions under the uniqueness tests, recording
stays outside FR64, and Omarchy's separate no-audio chord is not adopted. [DEC-012, DEC-011, DEC-008]

## Omarchy integration patch

The integration patch stays bounded. Reel's required picker, `omarchy-capture-region`, has no MirrorOS equivalent,
so Omarchy's MIT script is adapted with attribution as an owned `capture-region` command of the Hyprland provider and
the engine calls it. Notifications go through the shared MirrorOS sender: errors keep the default `mirroros-action`
name, while the opt-in saved notice uses `--app-name reel` so it respects Do Not Disturb. Camera choices come from
`gpu-screen-recorder`'s listing with a small patch that hides the infrared nodes `camera-control` reports, matching the
Camera panel. `omarchy-osd` leaves the doctor list, package hints point to rerunning `mirroros-configure`, and the
harmless class needles and comment stay. The theme needs no patch because the configure step ensures and checks the
shared `omarchy-bridge`, while a one-line patch lets the editor read the MirrorOS current background instead of
falling back to the theme's first one. [DEC-013]

Reel's own settings and state move out of Omarchy-named directories: the shared theme bridge requires
`~/.local/state/omarchy` to hold only its `current` links, so the engine and editor are patched to keep settings in
`~/.config/reel/reel.json` and state in `~/.local/state/reel/`, alongside `$XDG_RUNTIME_DIR/reel` and
`~/Videos/reel`, which ADR 0049 declares as Reel's persistent locations; a test proves the bridge check still passes
after Reel writes its state. [DEC-017]

## Configure step and recipe

A new `desktop/recording` configure step owns the group, following `desktop/music`. It declares Reel's runtime
packages, including `gpu-screen-recorder`, `ffmpeg`, `gifsicle` and the Qt 6 modules, and the shared build
prerequisites `base-devel`, `go`, `rust`, `cmake`, `corrosion`, `ninja`, `pkgconf` and `qt6-shadertools`, all from
extra. Its `reel/PKGBUILD` builds a single `reel` package from the `0d8ed4d` source tarball with a pinned sha256,
applies the reviewed MirrorOS patch files in `prepare()`, builds the engine from source with `go build -trimpath`
verified by `go.sum` instead of the bundled `reel-native`, and builds the editor and plugin with `cargo fetch --locked`
and CMake against the installed Hyprland headers. An unprivileged `build-reel` modelled on `build-cliamp` serves both
configure contexts, with only package installation privileged. `apply` checks the binaries, the plugin and its hash
and the theme bridge, rebuilding when the plugin hash no longer matches the installed Hyprland, and `sources.md`
records the commit, hash, PR, patches and third-party licences. Upstream's install notice pointing to `omarchy plugin
add` is not shipped. The panel and widget stay in `desktop/shell`, `capture-region` and the bindings in the Hyprland
provider, and the infrared filter uses `system/camera`. [DEC-014, DEC-006, DEC-013]

## Capture menu

The Capture submenu gains "Screen recording" after "Screenshot with annotation", a closed `recording:toggle` action
running `reel toggle` whose label becomes "Stop recording" while `reel status` reports an active take when the menu
opens, and "Recordings", which opens the Reel panel on its History page through the panel IPC. The aliases `record`,
`recording` and `screenrecord` reach the submenu, audio is chosen in the panel rather than through menu variants, and
the menu smoke tests cover the new entries. [DEC-015]

## Scope records and documentation

`docs/mvp-scope.md` records screen recording as a Story 4.9 plan 01-05 scope change in a new "Screen recording" row
citing omacom Reel, the pinned commit and ADRs 0049 and 0050; the "Desktop shell" row lists the recording panel and
the "Screenshots" row links to the new row instead of excluding recording, while the FR64 inventory is unchanged. A new
`docs/procedures/screen-recording.md` covers use, bindings and the globally reserved `CTRL+ALT` chords, rebuilding the
plugin after Hyprland updates, the pinch-reload caveat, the VM portal route, input telemetry and host rollback. Reel
and Omareel are attributed under MIT in `docs/attribution.md`, `desktop/recording/sources.md` and the shell
`UPSTREAM.md`, Omarchy's picker in the Hyprland provider `UPSTREAM.md`, and third-party licences come from upstream's
notices; `docs/architecture.md` and the ADR index reference both ADRs. [DEC-016]

## Verification

Automated tests pin the recipe and prove the patches apply cleanly, check the `capture-region` contract with fake
`slurp` and `hyprctl`, the infrared filter, notification app names, the closed menu action and smoke run, binding
uniqueness, the widget position, `qmllint` of the ported QML and the `desktop/recording` step in both configure
contexts with the unprivileged in-target build; the ADR 0050 section adds a helper test proving typing keys are never
emitted and contracts for its polkit rule, udev rule and unit. The reference VM runs configure and an unchanged rerun.
On the host, checkpoint A follows delivery and integration and covers KMS capture of a monitor, window and area,
desktop and microphone audio, pause, the infrared-free webcam overlay, replay, live zoom with the plugin and no baked
cursor or reload, the editor with MP4 and GIF export, notifications under Do Not Disturb, the keyboard panel and the
bindings; the ADR 0050 prototype gate and checkpoint C, which confirms click zooms and shortcut keys with no typed
text in `input.jsonl`, follow. Evidence stays secret-free under `evidence/story-4-9/`, the clean installation remains
transferred to the Story 4.8 closure and Framework qualification remains pending. [DEC-016, DEC-010]
