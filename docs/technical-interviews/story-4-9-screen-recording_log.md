# Story 4.9 Screen Recording — Decision Log

## DEC-001
- **Question**: Which remaining Story 4.9 capability group does the next plan cover?
- **Context/Nuances**: Story 4.9 plan 01-04 delivered About, Camera and Music. Screen recording, resource monitoring, multi-monitor arrangement and the battery panel review remain. `docs/epics.md` requires screen recording and resource monitoring to each have their own technical interview and plan; this session serves both. Story 4.5 owns screenshots and capture extras, which exclude recording; plan 01-04 deferred the webcam recording overlay to the screen-recording plan.
- **User Response**: Option A, screen recording only.
- **Decision**: Plan 01-05 covers only Story 4.9 screen recording, materialized as `.agents/plans/01-05-story-4-9-screen-recording.md` with no plan dependencies. It extends the existing capture capability without reopening Story 4.5. The Story 4.8 closure plan stays last.
- **Status**: Accepted

## TODO-001
- **Question**: When are the remaining Story 4.9 groups handled?
- **Context/Nuances**: Resource monitoring, multi-monitor arrangement and the battery panel review remain after this plan.
- **User Response**: Implied by DEC-001.
- **Decision**: Plan them in later Story 4.9 plans, or defer them through Story 6.5 as post-MVP candidates if their interviews approve a deferral.
- **Status**: Pending

## DEC-002
- **Question**: Which screen-recording provider does MirrorOS adopt, and should it be written in-house?
- **Context/Nuances**: Omarchy's stock recorder (`2ddeb691a`) is about 1000 lines of Bash plus a 121-line bar indicator: start/stop with optional desktop/microphone audio, a webcam corner and a REC indicator. The maintainer wants the most complete capability possible without reinventing it. Evaluated providers:
  - Reel (`tahadx/reel` `dc18685`, v0.6.1, MIT): Omarchy Quattro bar plugin with a Go engine (~20k lines) and QML (~8k, `Panel.qml` 6013). Captures with `gpu-screen-recorder` (whose package grants `cap_sys_admin` to `gsr-kms-server`) or `wf-recorder`; hourly `git fetch` self-update; optional `/dev/input` pointer telemetry (filters to pointer devices) and an opt-in shortcut hook through `hyprctl eval` that writes only recognised shortcuts. No malicious indicators, but under two months old, single author, unverifiable signatures, and adoption would require porting its panel into the MirrorOS shell. Kept as a design reference (history, share exports, replay buffer).
  - Community plugins: hadijaveed/omareel and omaclip upload to a server; Dolly has a NOASSERTION licence; Snip has an ambiguous licence and overlaps Omasnap; the rest are small or inactive.
  - Omareel (`omacom/omareel` `006ce2d`, v0.5.0, MIT): standalone Rust/Qt Quick (CXX-Qt) recorder and editor from the official omacom organisation (Ryan Hughes, contributions by dhh), with tagged releases, golden tests and CI. Captures natively in process through `ext-image-copy-capture-v1` without privilege, with `gpu-screen-recorder` only as a fallback. No network access, self-update or runtime privilege. Optional `input` group access records shortcuts and non-typing keys only, dropping typing keys without Ctrl/Alt/Super. An optional Hyprland plugin (`CaptureExclude`) keeps overlays out of the capture and loads only on the exact Hyprland commit it was built for, falling back to moving overlays off the captured area. Omarchy coupling: `omarchy-capture-region`, `omarchy-notification-send`, `omarchy-shell` indicator refresh and theme/background paths in `omarchy_paths.rs`. Risks: C++ to Rust migration in progress, pre-1.0, heavy build (Rust, Qt6, CMake, corrosion).
- **User Response**: Adopt Omareel; do not discard conflicting features up front.
- **Decision**: MirrorOS adopts Omareel as its screen recorder and editor, built unprivileged from a pinned release tag through a reviewed local recipe (cliamp/Omasnap precedent), without prebuilt packages or `install-omarchy`. A bounded patch replaces its Omarchy integrations with MirrorOS equivalents. It integrates as a standalone application, not as a shell panel. Reel is not adopted but remains a design reference.
- **Status**: Superseded by DEC-003

## TODO-002
- **Question**: Which optional Omareel features and dependencies are enabled?
- **Context/Nuances**: None are discarded up front; each is decided individually.
- **User Response**: Discuss each instead of discarding.
- **Decision**: Decide separately: `input` group access (clicks and shortcuts for the synthetic cursor and auto zooms), the `CaptureExclude` Hyprland plugin (compositor code, exact-commit coupling), the `gpu-screen-recorder` fallback (`cap_sys_admin`), a replay buffer (absent from Omareel) and optional `gifsicle`.
- **Status**: Pending

## TODO-003
- **Question**: How does Omareel integrate with MirrorOS?
- **Context/Nuances**: Omareel expects Omarchy's shell indicator, capture picker, notifications and theme paths.
- **User Response**: Implied by DEC-002.
- **Decision**: Define the bar REC indicator (adapting Omarchy's `ScreenRecording.qml`), Capture menu entry, keybindings, theme/background paths and notification routing through the shared MirrorOS sender.
- **Status**: Pending

## TODO-004
- **Question**: What ADR scope and plan split does the capability need?
- **Context/Nuances**: Story 4.9 routes new shell surfaces, persistent state, resident services and privilege through a new ADR.
- **User Response**: Implied by DEC-002.
- **Decision**: Determine the ADR scope (indicator or surface, state, any privilege or compositor plugin) and whether the work splits into several plans.
- **Status**: Pending

## RISK-001
- **Question**: Is `wf-recorder` usable on current Hyprland?
- **Context/Nuances**: `wf-recorder` 0.6.0 targets deprecated `wlr-screencopy`; reports show `Failed to copy frame` after Hyprland adopted `ext-image-copy-capture` (PR #11709, February 2026); the port (PR #322) was abandoned.
- **User Response**: Recorded.
- **Decision**: Not relied on. No longer critical because Omareel does not use it.
- **Status**: Accepted

## RISK-002
- **Question**: Does Omareel's native capture work on the reference VM and target laptop?
- **Context/Nuances**: virtio-gpu may need `OMAREEL_CAPTURE_BUFFERS=shm`; hardware encoding depends on the GPU.
- **User Response**: Recorded.
- **Decision**: Verify on the reference VM; record target-laptop qualification as pending.
- **Status**: Pending

## NOTE-001
- **Question**: Is there a privilege-free alternative capture backend?
- **Context/Nuances**: `wl-screenrec` (Rust, Apache-2.0, AUR 0.3.3) supports `ext-image-copy-capture` with VAAPI encoding and needs no capability; it fails on Radeon with rotated monitors.
- **User Response**: Recorded as a candidate.
- **Decision**: Keep as a candidate backend only if ever needed.
- **Status**: Accepted

## DEC-003
- **Question**: How does MirrorOS proceed now that Reel and Omareel are merging upstream?
- **Context/Nuances**: `omacom/omareel` PR #52 (opened 2026-12-19 by `tahadx`, an omacom collaborator; branch `feat/reel-merge` at `0d8ed4d`, 2026-12-21) merges the Reel recorder, CLI and bar panel with the Omareel editor into "Reel". It must not merge until the repository is renamed `omacom/reel` and `reel` packages replace `omareel`/`omarecord`. As of 2026-12-21 it is open, not a draft, has only bot (Greptile) reviews, no human omacom review and no assigned reviewers; no merge date can be inferred. The merged tree has `recorder/` (Reel Go engine, ~31.5k lines, ~6k changed from `dc18685`: editor bundle/save integration, take ownership, settings migration; the self-update code `internal/update`, `reel update` and `swap-main` is removed), `qml/` (Reel panel, ~8.5k lines, ~2k changed, adds `WebcamPreview.qml`) and `editor/` (Omareel Qt/Rust editor and `CaptureExclude` Hyprland plugin, ~54k lines, crates renamed `reel_*`; manual zoom now relies on that plugin). Omareel's native `ext-image-copy-capture` recorder (`omareel_record`) is deleted, so capture returns to `gpu-screen-recorder` with the `wf-recorder` fallback. It still ships a prebuilt `bin/reel-native` (10.7 MB) and uses eight `omarchy-*` commands (`omarchy-capture-region`, `-notification-send`, `-osd`, `-menu`, `-launcher`, `-capture-webcam-list`, `-bar-text-color`, `-pkg-add` in help text) plus `omarchy_paths` in the editor. Omareel v0.5.0 alone is a retiring line with a known ffmpeg 9.1 audio failure (open PR #50; Arch ships ffmpeg 9.1) and a `CaptureExclude` build for Hyprland 0.57.1 while Arch ships 0.57.2. Waiting for the release would not reduce the hybrid adaptation work, only stabilise its target; the remaining churn is mainly naming and layout.
- **User Response**: Option B: adopt the merged Reel now.
- **Decision**: MirrorOS adopts the merged omacom Reel (tahadx recorder and panel plus the Omareel editor), planned and implemented against `omacom/omareel` branch `feat/reel-merge` pinned at `0d8ed4d`. It is built unprivileged from source through a reviewed local recipe without the prebuilt `reel-native`, with a bounded patch replacing Omarchy integrations and the bar panel ported into the MirrorOS shell. Omareel's native privilege-free capture is recorded as lost upstream. Optional features remain undecided rather than discarded (TODO-002).
- **Status**: Accepted

## TODO-005
- **Question**: When is the pinned source re-pinned?
- **Context/Nuances**: The pin targets an unmerged branch whose layout and names may still change.
- **User Response**: Accepted with DEC-003.
- **Decision**: When `omacom/reel` and its first release tag are published, re-pin to that tag and review the diff from `0d8ed4d`. If PR #52 closes without merging, reopen the provider decision.
- **Status**: Pending

## TODO-002 / TODO-003 update
- **Context/Nuances**: DEC-003 changes the scope of both TODOs.
- **Decision**: TODO-002 now covers `input` group access (pointer telemetry, click/shortcut capture), the `CaptureExclude` Hyprland plugin (overlay exclusion and manual zoom), the shortcut overlay, the replay buffer (now included upstream), Omacut, LocalSend and optional `gifsicle`. The capture backend (`gpu-screen-recorder` with its `cap_sys_admin` `gsr-kms-server`, the broken `wf-recorder` fallback, or a privilege-free alternative such as `wl-screenrec`) returns to TODO-003, which also covers the bar panel port, Capture menu, keybindings, theme paths and notification routing.
- **Status**: Pending

## RISK-003
- **Question**: What if the upstream merge stalls or changes?
- **Context/Nuances**: PR #52 lacks human review; omacom may revise or reject it.
- **Decision**: Mitigated by the pin and TODO-005; implementation reviews the pinned tree, not upstream `HEAD`.
- **Status**: Accepted

## DEC-004
- **Question**: Which capture backend does the adopted Reel use, and how is the `gpu-screen-recorder` privilege handled?
- **Context/Nuances**: The merged engine relies on `gpu-screen-recorder` for pause, replay, portal capture and resolution limits; its `wf-recorder` CPU fallback fails on current Hyprland (RISK-001). KMS capture (`-w <monitor|region>`) uses `gsr-kms-server`, which the Arch `gpu-screen-recorder` 6.2.3-1 (extra) install script grants `cap_sys_admin=ep` on every install and upgrade. Portal capture (`-w portal`) goes through the existing `xdg-desktop-portal-hyprland` ScreenCast without the privileged helper, but disables manual zoom (`zoom.go`), shows the portal picker and has documented DMA-BUF import failures. Stripping the capability would fight the package (`post_upgrade` reapplies it). A privilege-free `wl-screenrec` backend would be a large diverging engine patch. Reel documents that KMS capture fails on headless outputs; virtio-gpu behaviour is unverified (RISK-002).
- **User Response**: Option A.
- **Decision**: Use the Arch `gpu-screen-recorder` package as shipped, with KMS capture as the default and portal capture kept as the upstream alternative in settings. The package-applied `cap_sys_admin` on `gsr-kms-server` is accepted explicitly through a new ADR as a vendor-applied capability on one binary, not a MirrorOS-granted privilege. Validation runs on the reference VM; if KMS capture fails there, the portal path is documented for the VM.
- **Status**: Accepted

## DEC-004
- **Question**: Which capture backend does the adopted Reel use, and how is the `gpu-screen-recorder` privilege handled?
- **Context/Nuances**: The merged engine (`0d8ed4d`) needs `gpu-screen-recorder` for pause, replay, portal capture and resolution limits; its CPU fallback `wf-recorder` fails on current Hyprland (RISK-001). It has two capture paths: KMS (`-w <monitor|region>`) through `gsr-kms-server`, which the Arch `gpu-screen-recorder` 6.2.3-1 (extra) install script grants `cap_sys_admin=ep` on every install and upgrade, and portal (`-w portal`) through `xdg-desktop-portal-hyprland` ScreenCast (already delivered by Story 4.5), which avoids the privileged binary but disables manual zoom (`zoom.go`), shows the portal picker and suffers the DMA-BUF import failures Omarchy documents. Reel's documentation notes that KMS capture fails on headless outputs; behaviour on the reference VM's virtio-gpu is unverified (RISK-002). A portal-only policy would still install the privileged binary, and stripping it with `setcap -r` would fight the package because `post_upgrade` reapplies it. A privilege-free `wl-screenrec` backend would be a large divergent engine patch, and replay and pause depend on gsr.
- **User Response**: Option A.
- **Decision**: Use `gpu-screen-recorder` from Arch extra unchanged, with KMS capture as the default and portal capture kept as the upstream settings alternative. MirrorOS explicitly accepts the package-applied `cap_sys_admin=ep` on `gsr-kms-server` through a new ADR that bounds it to that capability on that binary as applied by the vendor package; MirrorOS adds no capability, setuid bit or privilege of its own. Reference-VM validation checks KMS capture; if it fails there, the portal path is documented as the VM route, and target-laptop qualification stays pending.
- **Status**: Accepted

## DEC-005
- **Question**: How does Reel obtain pointer, click and shortcut telemetry without the session user joining the `input` group?
- **Context/Nuances**: The merged engine reads evdev in the user's recorder process: `telemetry/evdev.go` for mice, touchpads and taps (positions come from the compositor through `hyprctl cursorpos` or its socket) and `bundle/keyboard.go`, which opens every keyboard node and writes only shortcuts with Ctrl/Alt/Super and non-typing keys to `input.jsonl`. Without access a take still records, losing click auto-zooms, click rings, editor shortcut keys and probably synthetic-cursor quality, because the source is captured cursor-free (to verify on the VM). `input` group membership would let every user process read every keyboard permanently. ADR 0033 (Kanata) set the precedent: a dedicated system user with a udev grant on the needed node only, a session-bound system service (`BindsTo=session-%i.scope`, restricted `DeviceAllow=`) started and stopped without a password through a narrow polkit rule checked against logind, all shipped in the local recipe package and accepted after a privilege prototype gate. Differences for Reel: it needs every keyboard and pointer `event*` node, including hotplugged USB and Bluetooth devices, and it reads them in process, so the reader must move to a separate helper. Compositor-sourced events were considered: `hl.on("input.keyboard.key")` gives keys without new privilege, but Hyprland has no general Lua mouse-button event (only `decoration.pointer_button` or consuming mouse binds).
- **User Response**: Accepted, provided the analysis shows it fits.
- **Decision**: Follow the ADR 0033 pattern. A dedicated system user and group receive, through a udev rule, the keyboard and pointer event nodes; a MirrorOS-reviewed helper running under that UID reads evdev and publishes only filtered events (clicks, wheel, taps and modifier shortcuts, never typing text) on a Unix socket restricted to the session user; it runs only while a take records or is bound to the graphical session, started and stopped through a narrow polkit rule with the ADR 0033 logind check; and an engine patch makes Reel read that socket instead of `/dev/input`. The session user joins no input-related group and no device is tagged `uaccess`. It requires its own ADR following ADR 0033 with a privilege prototype gate, which confirms the fit before acceptance, and it is delivered in a later plan of the split (TODO-004). Until then Reel runs without input telemetry and MirrorOS grants no `input` group membership.
- **Status**: Superseded by DEC-018

## DEC-006
- **Question**: Does MirrorOS ship Reel's `reel-capture-exclude` Hyprland plugin?
- **Context/Nuances**: At `0d8ed4d` the plugin (`editor/plugin/CaptureExclude.cpp`, 499 lines plus an aarch64 hook) hooks Hyprland's `renderLayer`, `saveBufferForMirror` and `renderSoftwareCursorsFor` so Reel's overlays and the software cursor stay out of the capture while remaining visible on screen. Live manual zoom makes Hyprland switch to a software cursor, which without the plugin is baked into `screen.mp4` and duplicates the editor's synthetic cursor. The engine (`process/plugin.go`) loads it on demand through `hyprctl plugin load` only when its `.hash` matches the running Hyprland commit, otherwise it falls back. The editor PKGBUILD builds it against the installed Hyprland headers (shipped by Arch `hyprland`) into `/usr/lib/reel/`. Risks: native code inside the compositor can crash the session; exact-commit coupling means it stops loading after every Hyprland update until rebuilt (Arch ships 0.57.2); MirrorOS's Hyprland provider loads no plugin today and Hyprland is a provisional provider (ADR 0011). Recording, pause, audio, webcam and the editor work without it.
- **User Response**: Option A.
- **Decision**: Ship the plugin, built by the same editor recipe during `configure` against the installed Hyprland headers. Reel loads it on demand only; MirrorOS adds no `exec-once`, `hyprpm` or Hyprland configuration for it. A hash mismatch falls back without failure, rerunning `configure` after a Hyprland update rebuilds it (documented in the procedure), and the mismatch state is visible through `reel doctor`. A new ADR bounds it as the first compositor plugin under these rules.
- **Status**: Accepted

## DEC-007
- **Question**: How are the minor optional features handled?
- **Context/Nuances**: In the merged tree (`0d8ed4d`) the live shortcut overlay (`shortcut-hook.lua` through `hyprctl eval`) is removed; shortcut keys are now recorded through evdev and rendered by the editor (`keystrokesEnabled`), so they depend on DEC-005 telemetry. Omacut and LocalSend no longer appear in the engine or panel; the bundled editor replaces Omacut. The replay buffer ships upstream, off by default, through `gpu-screen-recorder` (DEC-004) with RAM or disk storage; it adds no privilege and no MirrorOS resident service, only a gsr process kept alive while the user enables it. `gifsicle` is an optional GIF optimiser used by the editor export (`export/mod.rs`) when installed; Arch extra ships `gifsicle` 1.100-1 (GPL-2.0-only, depends `glibc` `libx11`, about 358 KiB installed).
- **User Response**: Accepted.
- **Decision**: Include the replay buffer as upstream ships it, off by default and enabled from Reel's settings; its keybinding is decided with the other bindings (TODO-003). Declare `gifsicle` from extra with provenance in the governing `sources.md`, re-observing the version on the reference VM. Record the live shortcut overlay, Omacut and LocalSend as retired upstream; nothing to decide.
- **Status**: Accepted

## DEC-008
- **Question**: Is Reel's live manual zoom allowed as upstream ships it?
- **Context/Nuances**: At `0d8ed4d` (`zoom/recording_zoom.go`, `zoom.go`) a take installs, through `hyprctl eval`, a per-take Lua controller: temporary `CTRL + mouse_up/down` binds, a two-finger pinch gesture, `binds:scroll_event_delay = 0`, a 16 ms timer easing `cursor:zoom_factor` and panning through `hl.dsp.cursor.move`. On stop it removes everything (`clearZoomLua`), restores `scroll_event_delay` and resets zoom to 1x; nothing is written to on-disk configuration. If the user had their own pinch gesture, Reel unsets it for the take and runs `hyprctl reload` afterwards to recover it, which would undo runtime-only state such as the ADR 0027 display mirror; the MirrorOS Hyprland provider defines no pinch gesture. It shares `cursor:zoom_factor` with the MirrorOS `SUPER+CTRL+Z` zoom, takes `CTRL`+wheel away from applications only during a take and does not collide with the MirrorOS `SUPER`+wheel binds. A cursor-free capture under zoom needs the plugin (DEC-006).
- **User Response**: Option A.
- **Decision**: Allow live manual zoom as upstream ships it: runtime-only, take-scoped changes with no on-disk configuration change. The procedure documents the `hyprctl reload` caveat for a user-added pinch gesture, and reference-VM validation verifies that the MirrorOS configuration triggers no reload. Permanent zoom and pan bindings (`CTRL+ALT+=/-/0/8`, pan chords) are decided with the other keybindings (TODO-003).
- **Status**: Accepted

## TODO-002 closure
- **Decision**: All TODO-002 items are resolved: input telemetry (DEC-005), compositor plugin (DEC-006), replay buffer, `gifsicle`, retired overlay/Omacut/LocalSend (DEC-007) and live manual zoom (DEC-008).
- **Status**: Accepted

## DEC-009
- **Question**: What ADR scope and plan split does the screen-recording group need?
- **Context/Nuances**: Story 4.9 routes new shell surfaces, persistent state and privilege beyond accepted ADRs through new ADRs. Items: the bar recording panel (extends the ADR 0025 closed panel list, as ADR 0047 did for Camera), Reel's persistent state (`config.json`, history and `.reel` bundles under `~/Videos/reel`), the package-applied `cap_sys_admin` on `gsr-kms-server` (DEC-004), the first compositor plugin (DEC-006) and the Kanata-style input helper (DEC-005) with its own privilege prototype gate. Next free ADR numbers are 0049 and 0050. A split into a core plan and a later input-helper plan was offered.
- **User Response**: Everything in one plan, with separate sections.
- **Decision**: Plan 01-05 covers the whole group in gated sections: (1) ADR 0049 "Screen Recording with Reel" (panel, state, gsr capability, compositor plugin, validation venue), drafted `Proposed` with a blocking acceptance checkpoint before Reel implementation; (2) delivery: local recipe pinned at `0d8ed4d` (Go engine from source without `reel-native`, Qt/Rust editor and plugin), dependencies and `sources.md`; (3) integration: Omarchy command and theme-path patch, panel port into the shell, Capture menu, keybindings and notifications (TODO-003); (4) input telemetry: ADR 0050 following ADR 0033 with a privilege prototype gate, then the helper, udev rule, system user, session-bound unit, polkit rule and engine socket patch, starting only after ADR 0050 acceptance, with Reel running without telemetry until then; (5) documentation and verification. A blocked section, such as the ADR 0050 gate, does not hold the earlier sections. The re-pin to the `omacom/reel` release (TODO-005) is maintenance when it exists.
- **Status**: Accepted

## DEC-010
- **Question**: Where are the screen-recording checkpoints validated?
- **Context/Nuances**: Camera and screen capture are unreliable under QEMU; ADR 0048 moved Camera hardware validation to the native installed MirrorOS host but explicitly supersedes only the Camera venue, so screen recording needs its own venue decision. ADR 0033 ran its privilege prototype gate on the T14s. The host is an up-to-date native MirrorOS installation with Limine pre-transaction snapshot entries (observed in ADR 0045). The maintainer wants host checkpoints only without risk to the current system.
- **User Response**: Use the host for checkpoints, provided nothing current breaks.
- **Decision**: Hardware and real-display checkpoints (KMS capture, audio, webcam, plugin, live zoom, editor, input telemetry and the ADR 0050 gate) run on the native installed MirrorOS T14s host. The reference VM keeps configure convergence and the unchanged rerun, plus installer target-root contract tests; the clean installation stays transferred to the Story 4.8 closure. ADR 0049 records the venue; T14s results do not qualify the Framework target, which stays pending. Host safeguards: before each checkpoint confirm a Limine pre-transaction snapshot entry, record an inventory of changes, document rollback (privileged files ship in recipe packages so `pacman -R` reverts them, `hyprctl plugin unload` for the plugin, the helper is session-bound), and run `sudo` operations in a tmux window per `.agents/lab-access.md`.
- **Status**: Accepted

## TODO-004 closure
- **Decision**: Resolved by DEC-009 (ADR scope and single sectioned plan) and DEC-010 (validation venue).
- **Status**: Accepted

## DEC-011
- **Question**: How and where does Reel's panel integrate into the MirrorOS bar?
- **Context/Nuances**: Reel provides a bar mark with resting, recording, paused, saving and replay-armed states (left click opens the panel, right click starts or pauses or saves the replay, middle click opens the recordings folder) and a keyboard-driven panel with Record, History and Settings; upstream places it in the `right` section. The MirrorOS shell follows ADR 0025: bar-anchored panels with open/toggle IPC, positional `SUPER + CTRL + <N>` access and Tab between panels. The right section is tray, keyboard-layout, tailscale, camera (conditional), bluetooth, network, microphone, audio, monitor, power. The port rewrites `Panel.qml` and `Service.qml` on MirrorOS `Commons`/`Ui` and the panel model, drops `Bridge.js` (an Omarchy plugin-host artefact) and keeps the engine contract through the `reel ... --json` CLI. A recording-only indicator in `centerBegin` was the alternative.
- **User Response**: Option A.
- **Decision**: An always-visible `mirroros.reel` widget sits in the bar's right section immediately before Camera (tailscale, reel, camera, ...), keeps upstream's states and click actions, and opens the ported panel under the ADR 0025 model, which ADR 0049 amends to add it to the closed panel list. Panels to its right shift by one position in keyboard help. Staying visible at rest exposes an armed replay buffer, which is a background recording process.
- **Status**: Accepted

## DEC-012
- **Question**: Which keybindings does screen recording use?
- **Context/Nuances**: Reel's `bin/reel-binds.lua` proposes `SUPER + R` (start/stop) and `SUPER + SHIFT + R` (panel), both taken in MirrorOS by `scrolling.width-next`/`-prev`; `SUPER + ALT + O` (pause/resume), `SUPER + ALT + R` (save replay), `CTRL + ALT + =/-/0/8` by keycode plus `CTRL + ALT` + wheel (zoom) and `CTRL + ALT (+ SHIFT)` + arrows held (pan) are free. Omarchy records/stops with `ALT + PRINT` (free in MirrorOS); the MirrorOS capture family already uses `PRINT`, `SUPER + PRINT` and `SUPER + CTRL + PRINT`. Recording is not in the FR64 frequent-action inventory. Global zoom/pan binds consume those chords from applications at all times even though they act only during a take. The maintainer also confirmed the DEC-011 bar position (reel immediately before Camera, so its positional chord does not change when a camera appears or disappears).
- **User Response**: Accepted.
- **Decision**: `ALT + PRINT` runs `reel toggle` (start/stop). The panel has no dedicated binding; it opens by click, the ADR 0025 positional `SUPER + CTRL + <N>` chord, Tab and the Capture menu. `SUPER + ALT + O` pauses/resumes and `SUPER + ALT + R` saves the replay, as upstream. Zoom and pan keep upstream's `CTRL + ALT` binds, documenting that those chords are reserved globally; `CTRL` + wheel stays take-scoped (DEC-008). All are declared in the Hyprland provider's `window-bindings.lua` with ids and descriptions under the binding uniqueness tests. Recording stays outside FR64. Omarchy's no-audio quick-record chord (`SUPER+SHIFT+CTRL+ALT+C`) is not adopted; the toggle with Reel's audio settings replaces it.
- **Status**: Accepted

## DEC-013
- **Question**: How are the merged tree's Omarchy integrations mapped onto MirrorOS?
- **Context/Nuances**: At `0d8ed4d`: `omarchy-capture-region smart --match-monitor` is Reel's required picker (`recorder/target.go`); MirrorOS has no equivalent (Omasnap has an internal picker, OCR/QR call `slurp`), while Omarchy's script is 375 lines of MIT Bash (slurp, hyprpicker freeze, `hyprctl` rectangles). `omarchy-notification-send` sends the opt-in saved notice (off by default) and errors; MirrorOS has the shared sender `/usr/share/mirroros/shell/notifications/mirroros-notification-send`, whose default app name `mirroros-action` bypasses Do Not Disturb. `omarchy-capture-webcam-list` lists cameras, falling back to `gpu-screen-recorder --list-v4l2-devices`; MirrorOS `camera-control ir-nodes` classifies infrared nodes (the T14s has one). `omarchy-osd` appears only in the `reel doctor` list; `omarchy-menu`/`omarchy-launcher` are window-class needles for excluding picker windows; `omarchy-bar-text-color` is a comment; `omarchy-pkg-add` appears in help text. Engine and editor read the theme from `~/.local/state/omarchy/current/theme` (`colors.toml`, `shell.toml`), which the shared `omarchy-bridge` already publishes for Strata and screenshots; the bridge publishes only `theme` and `theme.name`, while the editor's current wallpaper lookup reads `current/background`, which MirrorOS keeps at `~/.local/state/mirroros/current/background`.
- **User Response**: Accepted.
- **Decision**: Adapt Omarchy's `omarchy-capture-region` (MIT, attributed) as an owned `capture-region` command of the Hyprland provider and patch the engine to call it. Route notifications through the shared sender: errors keep the default `mirroros-action`, the saved notice uses `--app-name reel` to respect Do Not Disturb. Use the gsr camera listing plus a small patch that excludes `camera-control ir-nodes`. Remove `omarchy-osd` from the doctor list, leave the class needles and the comment unchanged, and replace `omarchy-pkg-add` hints with rerunning `mirroros-configure`. The configure step ensures and checks the shared theme bridge as its contract requires, with no theme patch, and a one-line `omarchy_paths.rs` patch reads the MirrorOS current background (otherwise the editor falls back to the theme's first background).
- **Status**: Accepted

## DEC-014
- **Question**: Which configure step owns screen recording and how is the recipe structured?
- **Context/Nuances**: Build and runtime dependencies are all in Arch extra: `go` 1.27.5 (upstream `mise.toml`/`go.mod` pin 1.27.4 as minimum), `rust` 1.100.1, `corrosion` 0.6.1, `cmake`, `ninja`, `qt6-shadertools`/`qt6-multimedia`/`qt6-svg` 6.12.1, `gpu-screen-recorder` 6.2.3. Upstream's editor PKGBUILD (`pkgname=reel`, 0.7.0) builds from the local checkout (`source=()`), installs `reel-editor`, the plugin and its `.hash` under `/usr/lib/reel/`, and ships a `reel.install` notice recommending `omarchy plugin add`; the engine ships as the prebuilt `bin/reel-native`. Precedents: cliamp (Go, local recipe and unprivileged `build-cliamp` in both configure contexts) and Kanata (Rust, `cargo fetch --locked`).
- **User Response**: Accepted.
- **Decision**: A new `desktop/recording` configure step owns the group. Its `packages` declare the runtime dependencies (`gpu-screen-recorder`, `ffmpeg`, `gifsicle`, `qt6-base`, `qt6-declarative`, `qt6-multimedia`, `qt6-svg`, `libva`, `libdrm`, `mesa`, `xdg-desktop-portal`, `hicolor-icon-theme`) and shared build prerequisites (`base-devel`, `go`, `rust`, `cmake`, `corrosion`, `ninja`, `pkgconf`, `qt6-shadertools`). Its `reel/PKGBUILD` builds one `reel` package from the `0d8ed4d` source tarball with a pinned sha256, applies reviewed MirrorOS `.patch` files in `prepare()` (picker, notifications, IR filter, doctor/help text, background; later the telemetry socket), builds the engine with `go build -trimpath` verified by `go.sum` while ignoring the bundled `reel-native`, and builds the editor and plugin with `cargo fetch --locked` and CMake against the installed Hyprland headers. An unprivileged `build-reel` modelled on `build-cliamp` serves both configure contexts, with only package installation privileged. `apply` checks postconditions (binaries, plugin and `.hash`, theme bridge), and `sources.md` records commit, sha256, PR #52, patches and third-party licences from `THIRD-PARTY.md`/`licenses/`. Upstream's `reel.install` notice is not shipped, keeping only cache refreshes if needed. When the plugin `.hash` no longer matches the installed Hyprland, configure rebuilds (DEC-006). The panel and widget live in `desktop/shell` with `UPSTREAM.md` provenance, `capture-region` and keybindings in the Hyprland provider, and the IR filter uses `system/camera`'s `camera-control`.
- **Status**: Accepted

## DEC-015
- **Question**: How does screen recording appear in the Capture menu?
- **Context/Nuances**: Trigger -> Capture currently holds Screenshot, Screenshot with annotation, Text, QR Code and Color, with aliases `capture`/`screenshot` and closed actions dispatching fixed argv. Omarchy has a Screenrecord submenu with audio variants, which Reel's settings replace, and a Stop Screenrecording entry while recording.
- **User Response**: Accepted.
- **Decision**: Add "Screen recording" after "Screenshot with annotation" as the closed action `recording:toggle` running `reel toggle`; while a take is active the label becomes "Stop recording", read from `reel status` when the menu opens. Add "Recordings", which opens the Reel panel on its History page through the panel IPC. Aliases `record`, `recording` and `screenrecord` resolve to the Capture submenu. No audio variants; audio is set in the panel. Menu smoke tests are extended as in plan 01-04.
- **Status**: Accepted

## DEC-016
- **Question**: How are scope records, documentation and verification handled?
- **Context/Nuances**: Story 4.9 requires `docs/mvp-scope.md` scope changes citing the story, recorded provenance, and hardware the reference VM lacks to stay pending target-laptop validation. DEC-010 sets the host and VM venues.
- **User Response**: Accepted.
- **Decision**: Documentation: `docs/mvp-scope.md` adds a "Screen recording" row (omacom Reel, pinned commit, ADRs 0049/0050, Story 4.9 plan 01-05 scope change), the "Desktop shell" row adds the recording panel, and the "Screenshots" row replaces "Recording excluded" with a link to the new row; FR64 is unchanged. A new `docs/procedures/screen-recording.md` covers usage, bindings, reserved `CTRL+ALT` chords, plugin rebuild after Hyprland updates, the pinch-reload caveat, the VM portal route, input telemetry and host rollback. MIT attribution for Reel/Omareel goes to `docs/attribution.md`, `desktop/recording/sources.md` and `shell/UPSTREAM.md`, `omarchy-capture-region` to the Hyprland provider `UPSTREAM.md`, and third-party licences come from `THIRD-PARTY.md`/`licenses/`; `docs/architecture.md` and the ADR index reference ADRs 0049 and 0050. Automated tests: recipe pin and clean patch application, `capture-region` contract with fake `slurp`/`hyprctl`, IR filter against `camera-control`, notification app names, closed menu action and smoke, binding uniqueness, widget placement in `defaults.json`, `qmllint` of the ported QML, `desktop/recording` step contracts in both configure contexts including the unprivileged in-target build, and for ADR 0050 a helper test proving typing keys are never emitted (evdev fixtures) plus polkit, udev and unit contracts. Validation: reference VM configure and unchanged rerun; host checkpoint A after delivery and integration (KMS monitor/window/area capture, desktop and microphone audio, pause, IR-free webcam overlay, replay, live zoom with the plugin and no baked cursor, no reload, editor open and MP4/GIF export, notifications and Do Not Disturb, keyboard panel, bindings); host ADR 0050 prototype gate; host checkpoint C (click auto-zooms, shortcut keys, no typed text in `input.jsonl`). Evidence is secret-free under `evidence/story-4-9/`. The clean installation stays transferred to the Story 4.8 closure and Framework qualification stays pending.
- **Status**: Accepted

## TODO-003 closure
- **Decision**: Resolved by DEC-004 (backend), DEC-011 (panel), DEC-012 (keybindings), DEC-013 (integration patch), DEC-014 (configure step and recipe) and DEC-015 (Capture menu).
- **Status**: Accepted

## DEC-017
- **Question**: Where do Reel's configuration and state live on MirrorOS?
- **Context/Nuances**: Found during plan materialization. `capabilities/visual/theme/omarchy-bridge` (lines 56-58) requires `~/.local/state/omarchy` to contain only `current/` with `theme` and `theme.name`; any other entry makes `check` report a conflict (exit 4). At `0d8ed4d` the engine (`recorder/internal/platform/paths.go`) always writes `~/.local/state/omarchy/reel/` (`pending-quarantine.json`, portal token, runtime fallback without `XDG_RUNTIME_DIR`) and keeps settings in `$XDG_CONFIG_HOME/omarchy/reel.json`, which the editor also reads (`reel_core/src/shared_settings.rs`, `shared_style.rs`). After the first take a configure rerun would fail in `desktop/files`, the Hyprland provider and `desktop/recording`. Extending the bridge contract to tolerate `omarchy/reel` was the alternative.
- **User Response**: Option A.
- **Decision**: Patch Reel's paths in the engine and editor to neutral owned locations: settings `~/.config/reel/reel.json` (XDG config) and state `~/.local/state/reel/` (XDG state), keeping `$XDG_RUNTIME_DIR/reel` and `~/Videos/reel`. The patch joins the DEC-013 integration set, the bridge contract stays unchanged, and a test proves `omarchy-bridge check` still passes after Reel writes its state. ADR 0049 declares these persistent locations.
- **Status**: Accepted

## DEC-018
- **Question**: Should Reel's input telemetry come from a privileged evdev helper (DEC-005) or from Hyprland?
- **Context/Nuances**: Raised by the maintainer before plan 01-05 Task 9. DEC-005 discarded the compositor because mouse binds would consume clicks; Hyprland 0.57.2 has `non_consuming` binds that let them through. The helper would also conflict with Kanata's exclusive grant on the built-in keyboard (ADR 0033), and any process that can reach Hyprland's command socket can already listen to keys, so its isolation gains little. Reel takes cursor positions from Hyprland, and recordings have no cursor without telemetry. A trial on the T14s on 2026-12-22 recorded clicks, taps, wheel and shortcuts, also in Ferris mode, dropped ordinary text and changed nothing noticeable in input.
- **User Response**: Approved the change after the trial.
- **Decision**: A take-scoped Lua controller in Hyprland supplies clicks and Ctrl/Alt/Super shortcuts and discards other keys before writing anything. Reel samples the cursor position itself. There is no helper, system user, udev rule, polkit rule or socket. ADR 0050 records this and was accepted on 2026-12-22 after its prototype gate. The maintainer approved leaving wheel steps out during that gate: high-resolution wheels are miscounted, and the editor does not need them.
- **Status**: Accepted
