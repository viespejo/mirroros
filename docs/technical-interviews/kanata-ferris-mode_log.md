# Decision Log: Kanata Ferris mode for built-in keyboards

Source material: the accepted local trial on the T14s (`~/code/kanata/.agents/plans/01-01-t14s-ferris-kanata-SUMMARY.md`,
final map `~/code/kanata/.kanata-build/staging/t14s-ferris.kbd`), [mvp-scope.md](../mvp-scope.md) DEC-013 of the
Story 4.1 interview, ADR 0015, ADR 0023 and ADR 0025.

## DEC-001
- **Question**: Is the Ferris layout configuration MirrorOS product content or personal configuration kept in an external repository?
- **Context/Nuances**: AGENTS.md forbids committing personal configuration; external repositories (`~/code/nvim`, `~/code/pi-config`) exist for user-owned configuration. The T14s trial produced `t14s-ferris.kbd` (218 lines) with Kanata 1.12.0, accepted in local foreground use only: home-row mods, combos, NAV/FN/NUM, US-layout Spanish Compose, capture/media shortcuts, cyclic Hyprland workspace navigation through the existing Super+wheel bindings, and the Left Alt overlap workaround. It was never installed, enabled or validated under systemd. `~/code/kanata` is not a git repository. The staging directory also holds `typing-trace.HbGcBA.log`, a private key-event capture that must never be packaged or committed.
- **User Response**: As product.
- **Decision**: The Ferris map is MirrorOS product content, derived from the accepted T14s `.kbd` and adapted by the decisions below. The private trace and trial variants are not product inputs.
- **Status**: Accepted

## DEC-002
- **Question**: How is the Kanata binary supplied?
- **Context/Nuances**: Kanata is not in the official Arch repositories (archlinux.org search returned no result on 2026-11-22). AUR offers `kanata` 1.12.0-1, `kanata-bin` 1.12.0-1 (upstream prebuilt) and `kanata-git`. The T14s trial built the official tag `v1.12.0`, commit `02242ef761ef43b860eac30067ce86904be7d466`, with `cargo build --locked --release --bin kanata` in an isolated build tree. Upstream default features are `tcp_server`, `win_sendinput_send_scancodes` and `zippychord`; `cmd` (config-driven command execution) is not a default feature. Cost: a Rust build dependency and a crate download at configure time, like the existing Strata and Sesh local recipes.
- **User Response**: Local recipe, following the T14s build.
- **Decision**: A reviewed local recipe builds the pinned tag and commit with `--locked`, without the `cmd` feature. AUR packages are rejected. Provenance goes in the capability `sources.md`.
- **Status**: Accepted

## DEC-003
- **Question**: Is Ferris mode limited to the T14s or offered on every target?
- **Context/Nuances**: Story 4.1 DEC-013 made keyboard remapping a Post-MVP candidate entering through Story 6.5 or an ADR. `configure` has no target identity; target overrides exist only at install-plan time and are allowlisted to `hostname` and `hibernate_mode`, and ADR 0023 rejected arbitrary per-target assets and an adjustment catalog, so a T14s-only delivery would need a new mechanism. Kanata works on key codes, so ANSI/ISO physical layouts do not matter for the mapped keys. The trial selects the built-in keyboard by `/dev/input/by-path/platform-i8042-serio-0-event-kbd`; the Framework is expected but not verified to expose the same i8042 keyboard; laptops with USB or I2C internal keyboards do not. The reference VM (QEMU) also exposes an i8042 PS/2 keyboard. Including the Framework adds a privileged component to the sole qualified MVP laptop.
- **User Response**: For all targets.
- **Decision**: Ferris mode is a general capability for every target whose built-in keyboard is the i8042 device (`ID_PATH=platform-i8042-serio-0`). Where that device is absent, the capability reports Ferris mode as unavailable, not as a failure. This brings a Post-MVP candidate forward and therefore requires an ADR (DEC-010).
- **Status**: Accepted

## DEC-004
- **Question**: Which physical key activates the FN layer, and what does Caps Lock do?
- **Context/Nuances**: The trial uses either physical Ctrl as FN and Caps Lock as the Ferris/Normal toggle. Ctrl positions differ between Lenovo and other vendors, and some laptops lack a right Ctrl (for example a Copilot key in its place); the physical Fn key is handled by the embedded controller and is invisible to the OS. Runtime detection of present keys is unreliable because the AT keyboard driver advertises the full key-code table. A static mapping of an absent key is harmless because it never fires. Using Caps Lock as FN was discussed and rejected: it would move FN to one pinky and lose opposite-hand use.
- **User Response**: Only the Ctrl keys; leave Caps Lock native.
- **Decision**: FN is held on both physical Ctrl keys (`lctl`, `rctl`) with a single static map for every target; no key-presence detection. Caps Lock is fully native in Ferris mode and is no longer a mode toggle. The trial's `normal` layer and Caps toggle are removed, because "off" now means the service is stopped (DEC-006).
- **Status**: Accepted

## DEC-005
- **Question**: How does the user choose between native layouts and Ferris mode, and how is the US/ES mismatch handled?
- **Context/Nuances**: Ferris mode emits for the US layout; with ES active its symbols are wrong. SUPER+I and SUPER+SHIFT+I currently run `hyprctl switchxkblayout all next/prev` (`shell-bindings.lua`), and the bar `KeyboardLayout` widget shows the layout and switches it on click. Options considered: (a) independent layout selector and Ferris switch, accepting the mismatch; (b) one selector with native layouts plus "Ferris (US)"; (c) per-device layout for the Kanata virtual keyboard, rejected because the widget converges all keyboards to one index and it would conflict with external keyboards such as the Ferris Sweep. A dedicated keyboard panel (with SUPER+CTRL+I) was considered and rejected: with only three states it adds nothing over SUPER+I, and it would require extending ADR 0025.
- **User Response**: Option b; no panel.
- **Decision**: An owned command, bound to SUPER+I / SUPER+SHIFT+I and to the bar indicator click, cycles through the native layouts in their configured order plus a "Ferris (US)" state, which is present only when Ferris mode is available. Entering Ferris switches all keyboards to US and starts the service; leaving Ferris stops the service and selects the next native layout. No panel and no SUPER+CTRL+I binding; ADR 0025 is unchanged. Whether the bar widget correctly handles the Kanata virtual keyboard (which becomes the device carrying built-in keystrokes) must be verified.
- **Status**: Accepted

## DEC-006
- **Question**: Under which privilege model does Kanata run, so that the system has no insecure points and is native outside the session?
- **Context/Nuances**: Kanata needs to read the built-in keyboard event node and write `/dev/uinput`. Alternatives and their rejection: (1) root system service controlled through Kanata's TCP server: the TCP protocol is unauthenticated and localhost-only by address, so any local process can change layers, act on fake keys or move the mouse (`SetMouse`); there is no Unix-socket option. (2) User service with `input`/`uinput` groups (upstream docs): permanent read access to every input device and injection for every user process, even outside the session; upstream's own docs warn about keylogging and injected keys. (3) User service with `TAG+="uaccess"` on the built-in keyboard and `/dev/uinput`: scoped to the active session, but every user process can still read the built-in keyboard and create virtual keyboards; this is the pattern of Steam's `60-steam-input.rules`, criticised in ValveSoftware/steam-devices#71 (January 2026) as a local BadUSB and Flatpak sandbox-escape vector, and disabled by GNOME OS hardening guidance. (4) `pkexec`: without a rule it prompts on every SUPER+I; with a passwordless rule it needs a new root helper that parses arguments. Unix permissions cannot isolate one process from the rest of the same user, so only a different UID confines the access to Kanata; upstream discussion jtroo/kanata#130 uses a dedicated user with a hardened unit. The user asked for the most secure design and accepted ADR changes or polkit if needed.
- **User Response**: Wants no insecure points; accepted the session-bound system service design.
- **Decision**: A session-bound system service:
  - A dedicated system user and group `mirroros-kanata` created through `sysusers.d`; the session user joins no group.
  - A udev rule grants that group access only to the built-in i8042 keyboard event node and `/dev/uinput` (`static_node=uinput`). Hyprland is unaffected because it opens devices through logind.
  - A template system unit `mirroros-kanata@.service` whose instance is the logind session ID, with `BindsTo=session-%i.scope` and `After=session-%i.scope`, never enabled at boot, `Restart=no`, no `--port` (no TCP), `PrivateNetwork=yes`, `ProtectSystem=strict`, `ProtectHome=yes`, an empty capability bounding set, `NoNewPrivileges`, `DevicePolicy=closed` with `DeviceAllow` for the two devices only, and a system-call filter. The configuration is root-owned under `/usr/share`.
  - A polkit rule that allows only `start` and `stop` of `mirroros-kanata@<subject.session>.service` for a local, active subject whose session matches the instance; every other request falls through unchanged.
  - The owned mode command runs `systemctl start/stop mirroros-kanata@$XDG_SESSION_ID.service` without `pkexec` or a password prompt.
  Residual exposure: any process of the user in the active session can start or stop remapping for that session, but cannot read keystrokes or inject arbitrary keys. A compromised Kanata process is confined to an unprivileged user without network or home access and with two devices.
- **Status**: Accepted

## RISK-001
- **Risk**: Switching to another VT while the graphical session stays open does not end the session, so Kanata stays active on the text console.
- **Mitigation**: Document it; the physical emergency chord (DEC-008) still restores native input.
- **Status**: Accepted

## RISK-002
- **Risk**: `BindsTo=session-%i.scope` must stop Kanata reliably on logout and on compositor or session crash; otherwise the greeter could receive remapped input.
- **Mitigation**: Prove it in the prototype, including a crash case, before acceptance.
- **Status**: Verified at the plan 02-44 gate (2026-11-22): logout and a full compositor-session crash stopped the instance and left the greeter native. Accepted caveat: if only Hyprland crashes, the Hyprland 0.57 `start-hyprland` watchdog relaunches it in safe mode in the same logind session, so Kanata stays active; the emergency chord or an external keyboard restores native input.

## RISK-003
- **Risk**: The polkit rule is the first MirrorOS-owned polkit rule and a new privileged surface not yet regulated by the architecture.
- **Mitigation**: Govern it in the ADR, add it to the architecture's privilege section, and cover its scope (allowed instance, other sessions, other units, other verbs, inactive or remote subjects) with automated tests.
- **Status**: Accepted

## RISK-004
- **Risk**: Upstream concentration and supply chain: jtroo/kanata has about 8,100 stars, is LGPL-3.0, active since 2022, released 1.12.0 on 2026-07-05 with a 1.13 prerelease in October, and was last committed on 2026-11-18. The top contributor has about 1,000 contributions and the next about 150; there is no `SECURITY.md`; `Cargo.lock` lists 282 crates, partly platform-specific. The Linux backend has one `unsafe` occurrence.
- **Mitigation**: Pinned tag and commit, `--locked` build, reviewed recipe, no `cmd` feature, and the confinement of DEC-006.
- **Status**: Accepted

## DEC-007
- **Question**: What happens to Ferris mode when the screen locks, suspends or hibernates?
- **Context/Nuances**: `capabilities/desktop/lock/lock-screen` (hypridle `lock_cmd`) records the active layout, runs `hyprctl switchxkblayout all 0` so the lock uses the configured layout (ADR 0015 decision J(a)), and restores the previous layout after hyprlock exits. Suspend and hibernate go through the same path through `before_sleep_cmd = loginctl lock-session`. Leaving Kanata active would combine US-targeted output with a possibly ES configured layout and home-row timing in the password field. The user first leaned towards leaving it active, then asked whether stopping it delays locking: stopping only ends the process and releases the grab (expected milliseconds, not measured); the stop can be requested without blocking (`--no-block`) while hyprlock starts, and the restart after unlocking runs in the background.
- **User Response**: Accepted the stop-on-lock behaviour after the delay explanation.
- **Decision**: `lock-screen` stops the session's Kanata instance without blocking before starting hyprlock and restarts it after unlocking only if it was active, so the lock screen is always native in the configured layout. The lock delay is measured in the prototype.
- **Status**: Accepted

## DEC-008
- **Question**: How does the user recover native input if the shell or compositor bindings are unavailable?
- **Context/Nuances**: The trial verified Kanata's physical emergency exit (Left Ctrl+Space+Escape) and native-input recovery in the foreground. The trial summary required "emergency exit without automatic restart". With FN on both Ctrl keys, the chord is still evaluated by Kanata on physical keys.
- **User Response**: Accepted as part of the design (Hyprland binding in addition to the indicator, emergency chord kept).
- **Decision**: Keep Kanata's physical emergency chord. With `Restart=no` the instance stays stopped after it, and the indicator and mode command reflect the stopped state. Recovery from a working TTY or external keyboard is documented.
- **Status**: Accepted

## DEC-009
- **Question**: Is the selected mode remembered across sessions?
- **Context/Nuances**: The system unit is never enabled at boot and is bound to one session, so any persistence must be user-side and re-applied at session start. Boot, the SDDM greeter and TTY logins remain native regardless.
- **User Response**: Yes, remember the mode.
- **Decision**: The user's last selected mode is remembered and re-applied at the next graphical session start. The storage location and the re-apply mechanism are open (TODO-001).
- **Status**: Accepted

## TODO-001
- **Question**: Where is the remembered mode stored and what re-applies it at session start?
- **Status**: Resolved by DEC-012

## DEC-010
- **Question**: Which governance artifacts does this change require?
- **Context/Nuances**: The change brings forward a Post-MVP candidate, adds a privileged service, a dedicated system user, a udev rule and the first MirrorOS polkit rule, and changes the lock path and the SUPER+I binding. ADR 0025 is not affected because there is no panel.
- **User Response**: ADR changes are acceptable if they make MirrorOS more secure.
- **Decision**: A new ADR, provisionally "Session-bound keyboard remapping with Kanata", records DEC-001 to DEC-009, the rejected alternatives and RISK-001 to RISK-004. The architecture's privilege section is updated for the polkit rule and the dedicated service. ADR 0025 is not amended.
- **Status**: Accepted

## TODO-002
- **Question**: Should the bar indicator show layouts and Ferris mode with custom icons instead of text labels?
- **Status**: Resolved by DEC-011

## TODO-003
- **Question**: Delete the private `typing-trace.HbGcBA.log` on the T14s once the useful trial inputs are preserved.
- **Status**: Pending (maintainer action, outside the product)

## DEC-011
- **Question**: How does the bar indicator show native layouts and Ferris mode? (resolves TODO-002)
- **Context/Nuances**: The `KeyboardLayout` widget shows a text language code of up to three characters (`EN`, `ES`), following GNOME's language-not-country convention, and scales to any layout without assets. The bar has no custom SVG assets; its icons are JetBrainsMono Nerd Font glyphs. Nerd Fonts provides `nf-linux-ferris` (U+F323, font-logos set), Ferris the Rust crab; on the T14s, `JetBrainsMono Nerd Font Mono` from `ttf-jetbrains-mono-nerd 3.5.1-2` contains it (`fc-list ":charset=f323"`, 2026-11-22). The reference VM was powered off, so that check is exploratory. The color emoji U+1F980 from `noto-fonts-emoji` is also available but would clash with the monochrome, theme-colored bar. Per-language icons would effectively be flags and were rejected.
- **User Response**: Text for layouts as today and only the crab glyph for Ferris, without showing US; approved the summary.
- **Decision**: Native layouts keep their text language code. Ferris mode shows only the `nf-linux-ferris` glyph (U+F323), with a tooltip naming it (for example "Ferris mode · Super + I"). No SVG or new asset is added. After an emergency exit the indicator shows the active native layout. The glyph is verified on the reference VM and its provenance recorded in the shell `sources.md` during implementation.
- **Status**: Accepted

## RISK-005
- **Risk**: Session resolution under uwsm. Graphical-session processes run in the user manager, so polkit may attribute them to the user's logind display session instead of the graphical session, and `$XDG_SESSION_ID` may be missing or wrong.
- **Evidence**: On the T14s on 2026-11-22 (polkit 128-1, systemd 262.1-1, uwsm 0.27.1-1, hyprland 0.57.0-3), Hyprland ran in `user@1000.service/session.slice/wayland-wm@hyprland.desktop.service` and hypridle in `user@1000.service/app.slice/hypridle.service`, both outside `session-16.scope`. Only Hyprland's environment had `XDG_SESSION_ID=16`; hypridle (which runs `lock-screen`) and the user-manager environment did not. logind reported the graphical session 16 (`seat0`, `tty2`) as the user's `Display`, but only while it existed: before graphical login, an SSH session was the `Display`. What polkit attributes to these processes was not observed, because that needs an installed rule.
- **Mitigation**: This amends the command detail of DEC-006: the mode command does not use `$XDG_SESSION_ID`; it asks logind for the user's active, local `wayland` session on `seat0` and uses that ID as the unit instance. The prototype verifies the `subject.session`, `active` and `local` values polkit sees from SUPER+I, the bar click and `lock-screen`, including with a simultaneous SSH session. If polkit does not attribute the graphical session, the rule is adjusted through a new decision before the design is accepted.
- **Status**: Verified at the plan 02-44 gate (2026-11-22). The first gate attempt showed `session=null active=true local=true` for user-manager callers; DEC-018 replaces the session match with a logind check of the requested instance, which then authorized the SUPER+I and app-slice paths, also with an SSH session open, and kept every denied case.

## DEC-013
- **Question**: Which capability owns each piece, and where does it sit in the configure step order?
- **Context/Nuances**: System capabilities (`system/power`, `system/fingerprint`) own packages, units, PAM and owned commands; the configure README states that system steps precede their Hyprland bindings; the bar widget belongs to `desktop/shell` and `lock-screen` to `desktop/lock`. Placing everything in the Hyprland provider was rejected because it would mix privileged system components with a replaceable compositor provider.
- **User Response**: Agreed.
- **Decision**: A new capability `system/keyboard` owns the Kanata local recipe, the Ferris map, the `sysusers.d` entry, the udev rule, the hardened template unit, the polkit rule, the Bash mode command `keyboard-mode` (cycle, restore, status), `mirroros-keyboard-mode.service`, and its `sources.md`. It runs as configure step 19, after `system/vpn` and before `desktop/compositor/providers/hyprland`. Other owners change without duplicating declarations: the Hyprland provider rebinds SUPER+I and SUPER+SHIFT+I to `keyboard-mode`; `desktop/shell` updates the `KeyboardLayout` widget (Ferris glyph, click through `keyboard-mode`, Kanata virtual-keyboard handling); `desktop/lock` makes `lock-screen` stop and restart the session instance. `keyboard-mode` is Bash because it composes `systemctl`, logind queries and `hyprctl`.
- **Status**: Accepted

## DEC-014
- **Question**: One plan or two, and where does the prototype validation sit?
- **Context/Nuances**: RISK-002 (session binding on logout and crash), RISK-005 (polkit session attribution under uwsm) and the DEC-007 lock delay can only be closed on real hardware and may change the design; AGENTS.md requires prototype-gated decisions to go through an ADR rather than be resolved prematurely. Two plans (ADR plus prototype, then product implementation) were recommended because of the size of the scope; the user preferred a single plan with two clearly separated phases.
- **User Response**: A single plan with two clearly separated phases; approved the summary.
- **Decision**: One plan, 02-44, with:
  - **Phase A, ADR and privilege prototype**: the ADR is written as `Proposed`; on the T14s, only the privilege model is installed manually and temporarily with the recipe-built binary (dedicated user, udev rule, template unit, polkit rule, minimal `keyboard-mode`), outside configure, with sudo in a tmux window as described in `.agents/lab-access.md`; RISK-002, RISK-005 and the lock delay are measured, evidence stays local under ignored `evidence/`, and everything is uninstalled afterwards.
  - **Blocking checkpoint**: the maintainer reviews the evidence. If it passes, the ADR becomes `Accepted` and Phase B starts; if not, the plan stops and the interview resumes to record a new decision. No product implementation happens before this approval.
  - **Phase B, product implementation**: the `system/keyboard` capability and adapted map, the Hyprland, shell and lock changes, tests, documentation, architecture and provenance, with reference-VM and T14s validation.
  The larger plan is accepted for single traceability; Phase B task details may be adjusted if the prototype outcome produces a new decision.
- **Status**: Accepted

## DEC-015
- **Question**: How are the privileged system files installed and activated?
- **Context/Nuances**: Configure helpers have no `systemd-sysusers` or `udevadm` operation, the mechanism contract forbids direct commands in `apply`, and the repository has no precedent. Options: (a) the local recipe package ships the binary, the `sysusers.d` entry, the udev rule, the template unit and the polkit rule under system paths (`/usr/lib/...`, `/usr/share/polkit-1/rules.d`), relying on Arch's systemd pacman hooks (sysusers, daemon-reload, udev reload) and on polkitd re-reading rules; (b) install them from `apply` and add a shared helper for sysusers and udev reload/trigger, widening `lib/` and its contract test; (c) a fourth bounded exception running `systemd-sysusers` and `udevadm` through `cfg_run`.
- **User Response**: Option a.
- **Decision**: The `mirroros-kanata` local recipe package installs the binary and every privileged integration file. Their sources stay under `capabilities/system/keyboard/` as recipe inputs, preserving DEC-013 ownership. `apply` installs the Ferris map, `keyboard-mode` and the user unit through the existing helpers. No shared helper or new exception is added. The prototype verifies whether the udev reload hook applies the new permissions to the existing `/dev/uinput` and built-in keyboard nodes without a reboot; if a bounded `udevadm trigger` is needed, it is recorded as a new decision.
- **Status**: Accepted

## DEC-016
- **Question**: Execution constraints for the plan.
- **Context/Nuances**: Maintainer notes given while choosing DEC-015.
- **User Response**: Only focused tests for what the changes affect, never full unaffected suites; include `.agents/lab-access.md` as the reference for connecting and handling SSH plus sudo.
- **Decision**: Every task runs only the tests covering the files it changes. The plan references `.agents/lab-access.md` for T14s and reference-VM access, and for sudo through a one-shot `ssh -tt` named tmux window where the maintainer enters the password, with host verification and postcondition checks through a separate non-interactive connection.
- **Status**: Accepted

## DEC-017
- **Question**: How is `/dev/uinput` activated for the `mirroros-kanata` group, given that the DEC-015 activation check failed in the prototype?
- **Context/Nuances**: Plan 02-44 Task 2 on the T14s (2026-11-22, systemd 262.1-1, kernel 7.2.14-arch1-1): the Arch systemd hook operations granted the built-in keyboard node, but `/dev/uinput` stayed `root:root 0600`. `uinput` is a loadable module that was not loaded; `/dev/uinput` was only a kmod static node without a `/sys/class/misc/uinput` device, so `udevadm trigger` had no event and `static_node=uinput` was not applied by `udevadm control --reload`. Opening the static node would autoload the module, but the group cannot open it. A diagnostic `modprobe uinput` created the device and the prototype rule immediately set `root:mirroros-kanata 0660`, so the rule is correct and only the module load is missing. In a pacman transaction, package `post_install` scriptlets run before the PostTransaction hooks `20-systemd-sysusers` and `35-systemd-udev-reload`, and the latter runs `udevadm trigger -c change` unless `/etc/systemd/do-not-udevadm-trigger-on-update` exists. Options: (a) the package ships a `modules-load.d` entry for `uinput` and loads the module in its install scriptlet; (b) the unit pulls `modprobe@uinput.service` on demand, which races the asynchronous udev permission change against Kanata opening the device; (c) rely on `static_node` after a reboot, which leaves the first installation unusable until reboot and keeps the grant dependent on a static node.
- **User Response**: Option a.
- **Decision**: Amends DEC-015. The `mirroros-kanata` package also ships `/usr/lib/modules-load.d/mirroros-kanata.conf` containing `uinput`, so `systemd-modules-load` loads it at every boot before udev coldplug applies the grant. Its install scriptlet runs `modprobe uinput` on install and upgrade, so the following sysusers and udev-reload hooks grant the new device without a reboot. The scriptlet does not unload the module on removal. With `do-not-udevadm-trigger-on-update` present, the grant applies at the next boot. The udev rule keeps `static_node=uinput`. The prototype mirrors this with `/etc/modules-load.d/` and a `modprobe` before the hook operations, and the device check is repeated, including after a reboot, before the gate.
- **Status**: Accepted

## DEC-018
- **Question**: How does the polkit rule authorize the session instance, given that polkit attributes no session to the callers?
- **Context/Nuances**: Plan 02-44 Task 3 gate attempt on the T14s (2026-11-22, polkit 128-1, systemd 262.1-1, Hyprland 0.57 under uwsm): `keyboard-mode start` launched through `hyprctl dispatch 'hl.dsp.exec_cmd("...")'` (the SUPER+I path) ran in `user@1000.service/session.slice/wayland-wm@hyprland.desktop.service`, resolved session 11 correctly, and was denied; a direct `systemctl --no-ask-password start` from a session terminal was also denied. With polkitd temporarily at `--log-level=debug` and without `--no-debug` (which suppresses `polkit.log()` output), the rule logged `session=null active=true local=true` for `manage-units`, `unit=mirroros-kanata@11.service`, `verb=start`: processes of the user manager get no `subject.session`, so the DEC-006 match on `mirroros-kanata@<subject.session>.service` can never succeed. `systemctl start` also triggered a `manage-unit-files` check with the same subject. Options: (a) the rule asks logind about the requested instance through `polkit.spawn` of `loginctl show-session` and allows it only when that session is the subject user's active, local `wayland` user session on `seat0`; (b) key the instance by user instead of session, which drops `BindsTo=session-%i.scope` and the native fallback on logout and crash (RISK-002); (c) accept `session=null` with `active` and `local` without checking the instance, which would let any process of the user start Kanata bound to another session, including the greeter or another user's session. polkitd runs as `polkitd` with `RestrictAddressFamilies=AF_UNIX` and `SystemCallFilter=@system-service`; `loginctl show-session` prints properties in its own order, not in `-p` order.
- **User Response**: Option a.
- **Decision**: Amends DEC-006 and the RISK-005 mitigation. The polkit rule returns `YES` only for `org.freedesktop.systemd1.manage-units` with verb `start` or `stop` on a unit matching `mirroros-kanata@<digits>.service`, requested by a local, active subject whose `subject.session` is unset or equal to that ID, when `polkit.spawn` of `/usr/bin/loginctl show-session <id>` reports `Name` equal to `subject.user`, `Class=user`, `Type=wayland`, `Seat=seat0`, `Remote=no` and `Active=yes`. Output is parsed as `Key=Value` lines; a spawn failure, timeout or unknown session falls through. Everything else falls through to the default policy. The unit, its session binding and `keyboard-mode` are unchanged. The prototype verifies that the spawn works inside the polkitd sandbox, measures its latency, checks whether the `manage-unit-files` request blocks the start, and repeats the full gate; automated tests stub `polkit.spawn`.
- **Status**: Accepted
