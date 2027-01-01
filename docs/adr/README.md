# Architecture Decision Records

## Relationship to the architecture

`docs/architecture.md` is the consolidated description of the current design. Architecture Decision Records (ADRs) preserve the reasoning, evidence, trade-offs, and history of individual decisions. The architecture and accepted ADRs are read together: the architecture describes the current shape, while ADRs explain why a decision was made and where its boundaries lie.

## Shared presentation extension

[ADR 0019: Shared Symbol and Live Splash](0019-shared-symbol-and-live-splash.md) narrowly extends
[ADR 0014](0014-native-login-and-boot-presentation.md) and [ADR 0018](0018-native-live-display-and-installer-presentation.md)
with the shared installer symbol, static greeter, reviewed splash animation, and live build integration.
Their unrelated decisions and historical evidence remain in force; real boot qualification remains separate.

[ADR 0021: Neutral Greeter and Themed Lock](0021-neutral-greeter-and-themed-lock.md) narrowly supersedes the
selected-account display of ADR 0014 and the preserved greeter layout of ADR 0019, keeps system surfaces neutral, and
lets the lock follow the selected theme.

## Installer coexistence extension

[ADR 0022: Installer Coexistence and UEFI Boot Entry](0022-installer-coexistence-and-uefi-boot-entry.md) is
Accepted and extends [ADR 0003](0003-storage-and-recovery-baseline.md) and
[ADR 0009](0009-storage-option-promotion-and-esp-size.md) with whole-disk and partition-scoped replacement
modes, explicit selected-loader UEFI registration and `mirroros-boot-first`. Narrow forward notes in those
records preserve their historical decisions; neither record is superseded by ADR 0022. Storage choices,
ESP policy and unrelated decisions remain in force.

## Exploratory physical installation exception

[ADR 0051: Exploratory Framework Installation Before Known-Good Promotion](0051-exploratory-framework-installation.md)
is Accepted. It allows exploratory, non-qualifying installation on the Framework before a known-good ISO exists. It does not replace the Story 6.4 migration gates.

## Boot loader and default storage option

[ADR 0052: Btrfs with systemd-boot by Default and Limine Retirement](0052-btrfs-systemd-boot-default-and-limine-retirement.md)
is Accepted. It partially supersedes ADRs 0003, 0009 and 0022: Btrfs with systemd-boot becomes the default and Limine is
retired in steps. It also ends the Limine action of ADR 0039.

## Recognized unqualified targets extension

[ADR 0023: Recognized Unqualified Targets and Target Hibernate Mode](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
is Accepted. It adds the exact-DMI `thinkpad-t14s-gen1-amd` recognized unqualified profile and a typed,
non-editable hibernate-mode override with conditional installed-tree delivery. The Framework remains the sole
qualified laptop target; recognition adds no qualification or support commitment. ADRs 0005, 0006 and 0007
remain related and unchanged; none is superseded.

[ADR 0055: Per-Target Configure Settings](0055-per-target-configure-settings.md) is Accepted. It partially
supersedes ADR 0023 by moving target-specific settings from the installer to `operations/configure`, and adds common
screen and text defaults. Screen rules follow the screen, not the target.

## Sleep record extension

[ADR 0058: Sleep Record Hook](0058-sleep-record-hook.md) is Accepted. It permits one bounded root hook that
records the battery use of each suspend, without a resident service.

## Battery charge limit extension

[ADR 0059: Battery Charge Limit through UPower](0059-battery-charge-limit-through-upower.md) is Accepted. It adds one
charge limit control for both laptops without new privileges, and a per-target driver option for the Framework.

## Installed DNS integration extension

[ADR 0024: NetworkManager and systemd-resolved DNS Integration](0024-networkmanager-resolved-dns-integration.md)
is Accepted. It selects the generic installed DNS backend/stub integration, preserving public DNS choices and
private dynamic VPN input. Configure owns bounded migration and both execution contexts; no accepted ADR is
superseded. The prototype and local tests do not establish updated-candidate or target-laptop readiness.

## Shell panels extension

[ADR 0025: Shell Panels](0025-shell-panels.md) is Accepted. It amends [ADR 0012](0012-owned-quickshell-desktop-shell.md)
with bar-anchored audio, network/Wi-Fi, Bluetooth, display and power panels and their credential, privilege, DNS
and service boundaries, as [ADR 0020](0020-wallpaper-selection.md) did for wallpaper. ADR 0012's remaining
exclusions and authentication rules stay in force; per-panel hardware validation belongs to the production plans.

[ADR 0026: MPRIS Player Names and Advanced Audio Tool](0026-mpris-player-names-and-advanced-audio-tool.md) is
Accepted. It narrowly supersedes ADR 0025's deferral of MPRIS labels with native player names in the audio mixer and
adds `pavucontrol` with an "Advanced…" panel button; no shell media service is added and the `playerctl` boundary
stays.

[ADR 0027: Display Panel Mirror Toggle](0027-display-panel-mirror-toggle.md) is Accepted. It narrowly supersedes
ADR 0025's display panel content with a runtime-only mirror toggle over the existing `display mirror` command, which
restores the external output's runtime layout when mirroring ends; no monitor arrangement editor or display
configuration write is added.

[ADR 0028: Network Panel Internet Latency Probe](0028-network-panel-internet-latency-probe.md) is Accepted. It
narrowly supersedes ADR 0025's "Diagnostics" item for the network panel with a ping to `1.1.1.1` only while that panel
is open, with a relaxed packet-loss indicator; no probe runs while the panel is closed.

[ADR 0029: Clock Calendar, Weather and World Clock Panels](0029-clock-calendar-weather-and-world-clock-panels.md) is
Accepted. It partially supersedes ADR 0025's panel list with the clock calendar, weather and world clock panels and
its "Diagnostics" item for open-meteo traffic only, through `curl` with fixed `https://` URLs; wttr.in, IP-based
location, GitHub and `sudo` stay excluded, and world-clock implementation remains with plan 02-33.

[ADR 0047: Camera Panel](0047-camera-panel.md) is Accepted. It partially supersedes ADR 0025's panel list by adding
Camera with PipeWire event-driven discovery, a separate preview and local V4L2 control state.

[ADR 0048: Native Camera Validation](0048-native-camera-validation.md) is Accepted. It replaces the Camera
hardware passthrough requirement with native validation and adds a verified preview-entry restore attempt.
The maintainer separately accepted the documented C920 limitations for the Story 4.9 Camera checkpoint.

[ADR 0049: Screen Recording with Reel](0049-screen-recording-with-reel.md) is Accepted. It adds the Reel
recording panel to ADR 0025 and bounds Reel's provider pin, local state, capture privilege, on-demand compositor
plugin and native validation venue. Input telemetry is deferred to ADR 0050.

[ADR 0050: Compositor-Sourced Input Telemetry for Reel](0050-compositor-sourced-input-telemetry-for-reel.md) is
Accepted. It supplies Reel's clicks and shortcuts from a take-scoped Hyprland controller, without access to
input devices or a new privilege.

[ADR 0053: Prebuilt Local Packages in the ISO](0053-prebuilt-local-packages-in-the-iso.md) is Accepted. It narrowly
amends ADR 0049: the ISO build compiles Reel and its plugin, and an installation uses them when they match exactly.

[ADR 0054: Resource Monitoring with a Shell Panel and btop](0054-resource-monitoring-with-a-shell-panel-and-btop.md)
is Accepted. It lifts only ADR 0025's exclusion of CPU and memory statistics, for a bar indicator and a resource
panel without a resident service, and accepts exactly the two file capabilities that Arch packages with btop.

## Authentication agent extension

[ADR 0030: Shell-Hosted Polkit Agent and Fingerprint](0030-shell-hosted-polkit-agent-and-fingerprint.md) is
Accepted. It partially amends [ADR 0012](0012-owned-quickshell-desktop-shell.md) and
[ADR 0025](0025-shell-panels.md) with a polkit agent UI hosted in the owned shell, and fingerprint authentication in
the `polkit-1` and `sudo` PAM stacks behind a clamshell gate; the screen lock stays hyprlock and unchanged. The plan
02-37 laboratory gates passed in the reference VM and on the T14s.

The context line "MirrorOS adds no `fprintd`" in
[ADR 0023](0023-recognized-unqualified-targets-and-target-hibernate-mode.md) is outdated by ADR 0030. This is an index
note, not a supersession; ADR 0023's decision is unchanged.

[ADR 0031: Patched hyprlock with native fingerprint for the screen lock](0031-patched-hyprlock-native-fingerprint.md)
is Accepted. It extends ADR 0030 with native fprintd authentication outside PAM alongside the packaged password PAM
service, bounds the ADR 0012 exception to five provider patches delivered as `hyprlock-mirroros`, and amends
ADR 0021 for one fingerprint prompt line. The maintainer accepted it on 2026-11-16 immediately after drafting and
explicitly authorized the fifth patch at Task 8's DEC-007 checkpoint; amended-package and laboratory gates remain
required before plan 02-39 adoption. On 2026-12-30 the maintainer authorized patch 0006, which unlocks without waiting
for a frame while the screen is off, and patch 0007, which sizes the lock for the scale of each output.

[ADR 0056: Remote tmux Gate for sudo Fingerprint](0056-remote-tmux-gate-for-sudo-fingerprint.md) is Accepted. It
extends ADR 0030 with a second owned PAM gate, so `sudo` skips fingerprint in a tmux session used from a remote login.

## Browser supply chain and update flow

[ADR 0032: Chrome Supply Chain and Update Flow](0032-chrome-supply-chain-and-update-flow.md) is Accepted. It
records the verified local Chrome build and user-authorized update flow owned by Story 4.5 and inherited by
Story 4.7.

## Session-bound keyboard remapping

[ADR 0033: Session-Bound Keyboard Remapping with Kanata](0033-session-bound-keyboard-remapping-with-kanata.md) is
Accepted. It brings the Story 4.1 keyboard-remapping candidate forward as an opt-in Ferris mode for built-in i8042
keyboards, run by a dedicated-user system service bound to the selecting graphical session and started through the
first MirrorOS-owned polkit rule. The maintainer accepted it on 2026-11-22 after approving the plan 02-44 privilege
prototype gate.

## Libadwaita palette

[ADR 0034: Libadwaita Palette Stylesheet](0034-libadwaita-palette-stylesheet.md) is Accepted. Each theme publishes a
stylesheet that redeclares only libadwaita's documented color variables, delivered as the user's managed GTK4 user
stylesheet through `current/theme`; an unmarked user stylesheet stays user-owned. It is a narrow exception to the GTK4
theme procedure's no-user-CSS rule; no accepted ADR is superseded. The maintainer accepted it on 2026-11-23 after a
plan 02-44 laboratory prototype.

## Container engine

[ADR 0035: Rootless Podman Container Engine](0035-rootless-podman-container-engine.md) is Accepted. It selects
rootless Podman with Docker command compatibility and Compose through the user socket. The maintainer accepted
it on 2026-11-26 at the plan 02-48 Track 7 gate (DEC-008). The unmodified build result informs P8 but does not
gate acceptance.

## Runtime and tool provisioning

[ADR 0036: Runtime and Tool Provisioning](0036-runtime-and-tool-provisioning.md) is Accepted. It retains NVM
for Node.js, Arch for Python and Go, and eager editor/Pi preparation. mise remains an optional user tool, not
a MirrorOS provisioning dependency. The ADR records the Track 8 results and the delivery mechanisms for P11.

## Tailscale service control and panel

[ADR 0037: Tailscale service control and panel](0037-tailscale-service-control-and-panel.md) is Accepted.
It records the bounded service and operator controls and the shell panel amendment, pending reference-VM qualification.

## HeidiSQL Qt6 palette

[ADR 0038: HeidiSQL Qt6 Palette](0038-heidisql-qt6-palette.md) is Accepted. DEC-020 selects official qt6ct and
missing-only initialization of its shared personal configuration, with activation scoped to HeidiSQL. DEC-019's
9 pt typography and missing-only editor/grid font settings remain. Running-system validation passed on the
reference VM.

## Installed-system maintenance

[ADR 0039: Installed-system maintenance boundary](0039-installed-system-maintenance-boundary.md) is Accepted.
It records Story 4.7 DEC-035 and replaces only the installed-system Limine `yay` path in ADR 0008. It governs
privilege separation, revision activation and retention, recovery state, and notices.

[ADR 0040: Coordinated Hyprlock ABI transitions](0040-hyprlock-abi-transition.md) is Accepted. It narrowly
amends ADR 0039's package action order for a proven `hyprlock-mirroros` ABI blocker. The exception permits one
archive-only transaction for the complete official upgrade and the verified local locker, with no new package
installs. Runner delivery and installed-system qualification remain separate gates.

[ADR 0041: Admit official dependencies in a coordinated Hyprlock transition](0041-hyprlock-transition-dependency-additions.md)
is Accepted. It narrowly extends ADR 0040 for verified official dependencies selected by the full resolver,
using the V2 transaction mechanism demonstrated on a disposable VM. Operator availability still requires a
compatible installed runner, trusted delivery where needed, and end-to-end qualification.

[ADR 0042: Preserve the reviewed Arch catalog through coordinated maintenance](0042-coordinated-maintenance-configure-catalog.md)
is Accepted. It extends the catalog lifetime for ADR 0041 to configure and safe resume, without persisting the
catalog to the host. Trusted delivery and recovery for already-blocked installations remain separately gated.

[ADR 0043: Attested single-attempt maintenance recovery](0043-attested-single-attempt-maintenance-recovery.md)
is Accepted. It defines independent delivery of a temporary runner correction for one recorded configure attempt.
Production trust establishment and installed-system qualification remain separate gates.

[ADR 0044: Attended recovery exception for one installed attempt](0044-attended-recovery-exception.md)
is Accepted. It changes the qualification order only for the bound attempt. Artifact authentication, an actionable
recovery point and separate approval of the attended command are still required.

[ADR 0045: Exact-hash local recovery for one attempt](0045-exact-hash-local-recovery.md) is Accepted for
one bound attempt and one attended command. It does not replace signed recovery delivery for other attempts.

[ADR 0046: Theme switching](0046-theme-switching.md) is Proposed. It would permit a bounded shell picker for
configure-published themes, reusing the existing theme selection link and privilege boundaries.

## Numbering and filenames

Use four digits and a short descriptive title: `NNNN-short-title.md`. Allocate the next unused number when creating an ADR. Do not reuse a number, even if an ADR is later rejected or superseded.

The baseline template is `0000-template.md`; it is a template, not a decision record.

## Statuses

Use one of these statuses in each ADR:

- **Proposed:** under discussion and not yet authoritative.
- **Accepted:** the decision is authoritative and part of the current design.
- **Rejected:** the proposal was considered and explicitly not adopted.
- **Superseded:** a later ADR replaces the decision.

## When an ADR is required

Create an ADR for a critical technology or architecture selection, the outcome of a prototype that changes or constrains the design, or an exception to the architecture. Routine implementation choices that stay within accepted boundaries do not require a separate ADR.

A prototype is evidence, not permission to bypass the decision process. Record a prototype outcome when it creates a new constraint, validates a critical choice, or requires an architecture change.

## Supersession and history

Supersede an ADR with a forward link from the older record to the successor in its **Superseded by** section. Never delete an ADR to hide its history, and do not rewrite its decision to make the historical record appear current. The successor should identify the decision it replaces and explain the changed boundary.

## Non-retroactivity

Do not retroactively convert existing architecture content into ADRs. Create an ADR when a new decision, prototype outcome, or architecture exception requires one; preserve existing architecture documentation as the consolidated design unless a later decision changes it.
