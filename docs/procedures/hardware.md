# Hardware and connectivity procedure

Story 4.4 delivers the hardware core through configure. Provider choices were approved after supervised T14s
exploration on 2026-11-03. This is not a hardware qualification claim: the T14s is recognized and unqualified
under [ADR 0023](../adr/0023-recognized-unqualified-targets-and-target-hibernate-mode.md), and the Framework
Laptop 13 Pro remains the sole MVP laptop target, with physical validation pending.

## Ownership and activation

The explicit [step order](../../capabilities/configure-steps) places `system/audio`, `system/camera`, `system/bluetooth`,
`system/power`, `system/fingerprint`, `system/network`, `system/vpn` and `system/keyboard` before the Hyprland provider. See the [configure procedure](configure.md) for
prerequisites, both contexts, tracked-file conflicts, normalized outcomes and evidence. Running postconditions
check effective system state; target postconditions check installed files and enabled units without activation.
A successful configure is not proof of hardware usability.

- [Audio sources](../../capabilities/system/audio/sources.md): PipeWire, WirePlumber, pipewire-pulse,
  pipewire-alsa and playerctl; owned volume/media commands. User audio units are enabled under `default.target`,
  never started by configure. The approved user WirePlumber rule prefers A2DP on reconnect without removing
  microphone profile autoswitch. A user-owned drop-in is preserved.
- [Bluetooth sources](../../capabilities/system/bluetooth/sources.md): BlueZ and bluetoothctl. Configure enables
  bluetooth.service and starts it only if inactive. With no `/sys/class/bluetooth`, it instead reports unavailable
  and leaves the service enabled, matching BlueZ's hardware condition. A present subsystem requires active service.
- [Power sources](../../capabilities/system/power/sources.md): UPower, brightnessctl, power-profiles-daemon and
  libnotify. PPD is enabled and started only if inactive; profile switching uses D-Bus, not powerprofilesctl's
  optional Python dependency. The tracked logind drop-in owns only `HandlePowerKey=ignore`, with a reload only
  after the drop-in changes in the current step. Logind is never restarted. Existing hypridle/hyprlock continue
  to own lock-before-sleep. The user power watcher is enabled for `graphical-session.target`, never started by
  configure, and begins at the next graphical login.
- [Fingerprint sources](../../capabilities/system/fingerprint/sources.md): fprintd and libfprint on every target,
  the managed `polkit-1` and `sudo` PAM stacks with the `lid-closed` clamshell gate, the `tmux-remote` gate for `sudo`, and the owned reader,
  enrollment and invitation commands under
  [ADR 0030](../adr/0030-shell-hosted-polkit-agent-and-fingerprint.md). Configure never starts fprintd or enrolls;
  the invitation unit is enabled for `graphical-session.target` and runs at the next login. See [Fingerprint](#fingerprint).
- [Network sources](../../capabilities/system/network/sources.md): generic NetworkManager/systemd-resolved
  backend and stub integration under [ADR 0024](../adr/0024-networkmanager-resolved-dns-integration.md).
  Profiles and public DNS choices are preserved; VPN DNS/domains arrive dynamically. The step also delivers
  `network-status`, `network-band` and `network-dns`, their license and `iw`, without editing profiles. Panel actions
  change a profile only at runtime on explicit user action. See the network panel and migration sections below.
- [VPN sources](../../capabilities/system/vpn/sources.md): networkmanager-openconnect, OpenConnect and jq;
  configure checks plugin registration offline and delivers the owned `vpn-connect` and `vpn-profile` commands,
  without creating a profile, running them or authenticating.
- [Keyboard remapping sources](../../capabilities/system/keyboard/sources.md): Kanata from the reviewed
  `mirroros-kanata` recipe with its dedicated system user, udev grant, `uinput` modules-load entry, never-enabled
  session-bound unit and polkit rule, the Ferris map, `keyboard-mode` and the enable-only mode restore user unit
  under [ADR 0033](../adr/0033-session-bound-keyboard-remapping-with-kanata.md). Configure starts nothing and the
  user joins no group. See [Ferris mode](#ferris-mode).
- [Hyprland provenance](../../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md): hardware bindings
  call only owned commands under `/usr/share/mirroros/hardware/`. The display helper is compositor-local and
  changes runtime rules only, never persistent monitor files.

Configure never starts, restarts or reloads the shell, hypridle or desktop. Review configure evidence before
re-login or reboot; do not restart a graphical session remotely without the maintainer's explicit authorization.
Audio, display and power panels were delivered by plan 02-27, the network panel by plan 02-28, the Bluetooth
panel by plan 02-29 and the network panel's VPN section by plan 02-30, under [ADR 0025](../adr/0025-shell-panels.md).
No resident shell media service is added.

## Validation matrix

Each row has three environment-result columns. `Pending` means not performed, not passed; `Not applicable` means
the environment has no such hardware. Exploration validates individual mechanisms, not the delivered candidate.
Clean VM acceptance (plan 02-25 Task 6) and supervised T14s acceptance (Task 7) are complete as non-qualifying
evidence: they show how the candidate installs and behaves as recorded, not that any capability is qualified.
No capability below is claimed qualified.

Exploration date E1 is 2026-11-03: host base commit `9c98f20362440fc0c7e2721f67be9ae1eb58887d`; installed ISO
commit reported as `fe1b00a`, not independently reverified during exploration. E2 is the supervised seat-session
brightness check on 2026-11-04, same host base plus uncommitted Task 2/3 changes; no candidate configure was run.
These source identities must not be substituted for a future clean acceptance commit.

Acceptance identities, all exploratory or uncounted and none qualifying: V1 is the 2026-11-05 laboratory-VM
exception at `9b48ec5` (manual lab installation with a VirGL/SPICE display instead of the fixed reference VM, not
fixed-harness qualification). V2 is the 2026-11-06 runner-based clean installation at `56a7d73`: uncounted,
console-driven, with no separate reboot-persistence check. T14s acceptance A1 spans 2026-11-05 to 2026-11-06 on
candidates `9b48ec5`, `4a3fa61` (microphone OSD IPC correction) and `962df55` (ALSA microphone state); the rows
name the commit where it matters. A2 is the final 2026-11-06 deployment of `56a7d73`: real DNS migration, reboot
persistence and a no-change rerun with 19 of 19 steps unchanged. Shell panel identities (plan 02-27, 2026-11-08):
V3 is the laboratory guest (QEMU, one `Virtual-1` output, no battery or backlight, with and without `--audio`),
not fixed-harness qualification, on candidates `2b5a6cd`, `608dda3`, `3857f79` and `8ec08b4`. A3 is the supervised
T14s delivery of candidates `3857f79`, `03696b5`, `8ec08b4`, `8c21d40` and `e9b9b6d` (final; its tree is the
committed plan 02-27 tree). Network panel identities (plan 02-28, 2026-11-09): V4 is the laboratory guest on
`a629c36`, with final-fix regression checks on `e350075`; A4 is the supervised, non-qualifying T14s session on
`a629c36` and final candidate `e350075`. Bluetooth panel identities (plan 02-29, 2026-11-09/10): V5 is the laboratory
guest (no Bluetooth subsystem) on `3748a64`; A5 is the supervised, non-qualifying T14s session on `7ef2959`, `f993a99`
and final `1907d37` (list-height and agent-stop fixes, not re-run in the guest). VPN section identities (plan
02-30, 2026-11-10): V6 is the laboratory guest (no Wi-Fi device) on `1393383`, fictitious profiles only; A6 is the
supervised, non-qualifying T14s session with the maintainer's corporate profile on `46810b9` and final `1bf11d5`
(Wi-Fi list height fix, not re-run in the guest). Fingerprint and polkit agent identities (plan 02-37,
2026-11-14/15): V7 is the reference VM (no reader, no ACPI lid) on `997e66e`, `3aab6bc`, `e05566a`, `bec0819` and
final `a7068c6`; A7 is the supervised, non-qualifying T14s session (Synaptics `06cb:00bd`, MirrorOS partition) on
`e05566a`, `bec0819` and final `a7068c6`. These temporary candidate commits
identify the tested trees, not a release ISO or fixed-harness qualification.

Screen-lock fingerprint identities (plan 02-39, 2026-11-16): V8 is the no-reader reference VM and A8 is the
supervised, non-qualifying T14s session on corrected candidate `fdbcdb417b5474b89d2e4b61ec1e3f7f3c467f28`,
`hyprlock-mirroros 0.9.7-2.2` with five patches. Both configured twice with exit 0, an unchanged rerun and identical
PAM hashes. By explicit maintainer amendment, A8 carries forward the no-prints/re-enrollment test and five attended
suspend/resume/fingerprint-unlock cycles from the earlier `0.9.7-2.1` candidate `64c5ba4`; those hardware paths were
not repeated on `2.2`. The initial `2.1` cross-client-match failure is retained, not counted as a passing gate.

Framework identity F1 is the 2026-12-24 exploratory, non-qualifying installation under
[ADR 0051](../adr/0051-exploratory-framework-installation.md), from the ISO `mirroros-2026.12.24-x86_64.iso` built
from clean commit `558b392` (SHA-256 `b28e79d63256b138ce16464f21587a75753bf4e89c0c2b33fce061eb1cfbfeb1`), which first
passed installation in the reference VM. The disk was empty; the layout is Btrfs with systemd-boot and hibernation
enabled. Observed with BIOS 04.02, `linux 7.3.10.arch1-1`, `linux-firmware-amdgpu 20261124-1` and `mesa 1:26.3.3-1`.
"Maintainer" marks a report of normal use without a recorded test case; the other results come from a read-only
journal review, including the attended sleep cycles of the same day. F1 does not satisfy NFR27 or Story 6.4.

Framework identity F2 is the supervised, exploratory and non-qualifying VPN session of 2026-12-28 on the same
installation with configure revision `cdaa020`, `linux 7.3.11.arch1-2`, `networkmanager 1.58.1-3`,
`networkmanager-openconnect 1.2.10-6` and `openconnect 1:9.21-2`, using the maintainer's corporate profile.

Per-target settings identities (plan 01-07, 2026-12-28, [ADR 0055](../adr/0055-per-target-configure-settings.md)): F3 is
the Framework, on the same installation as F1, and A9 is the T14s. Both are attended, exploratory and non-qualifying
sessions on configure revision `9100bd7` with `linux 7.3.11.arch1-2`. F3 used `systemd 263-1`,
`linux-firmware-amdgpu 20261224-1` and `linux-firmware-mediatek 20261124-1`, held at that version because MT7925 Bluetooth
fails with `20261224-1` (kernel bug 222151). A9 used `linux-firmware-mediatek 20261224-1`.

| Capability | Reference VM | T14s exploratory result (date and source above) | Framework Laptop 13 Pro |
|---|---|---|---|
| Audio output, mute and microphone | V1: audio reported unavailable without a level in the bar and OSD (maintainer visual). V2: console probe passed on the virtual dummy sink; graphical unavailable-audio not rechecked at `56a7d73` | A1 (`9b48ec5`, `4a3fa61`, `962df55`): volume ±5/±1 and output mute with correct OSD; microphone key toggles both ways with a level-free message, and the ALSA capture switch and LED agree on `962df55`. Not verified: 100% cap, locked-session keys, capture quality. The microphone message is truncated with an ellipsis (unresolved) | F1: audio output used without problems (maintainer). Mute, OSD, keys and microphone capture pending |
| Bluetooth and A2DP/HFP | V1, V2: no Bluetooth subsystem; BlueZ inactive and configure succeeded without failure | A1 (`4a3fa61`, 2026-11-06): an existing headset pairing reconnected through `bluetoothctl`; A2DP active and audible. HFP availability only: capture and profile switch not exercised. New pairing and PIN/passkey not exercised | F1: Bluetooth used without problems (maintainer); device and profile not recorded. HFP and pairing variants pending |
| Display brightness | V1, V2: no backlight; brightness reported unavailable without a value | A1 (`9b48ec5`, 2026-11-05): all chords (±5/±1, max, min) with correct OSD, confirmed by the maintainer. E2 mechanism result retained | F1: brightness control used without problems (maintainer). Individual chords and OSD pending |
| Media keys and MPRIS | Not applicable: no media keys or player; source and contract tests only | A1 (`9b48ec5`, 2026-11-05/06): owned actions through the keyboard launcher verified with a temporary test player (play-pause, next, previous). Physical media keys on an external keyboard confirmed; keycodes not captured. No dedicated multimedia keys were mapped on the T14s | pending target-laptop validation |
| Battery status | V1: battery indicator absent (maintainer visual). V2: battery count 0 | A1 (`9b48ec5`, 2026-11-05): UPower charge and source transitions observed. The 95/100 charge thresholds have an unknown origin and were left unchanged by maintainer decision | pending target-laptop validation |
| Low-battery warning | Not applicable: no battery; no fabricated charge | A1 (`962df55`, 2026-11-06): with a temporary 100% threshold the watcher sent a critical notification on a real discharge, did not repeat after dismissal and re-armed after an AC transition; the original 10% was restored. A real 10% crossing was not performed (waived by the maintainer) | pending target-laptop validation |
| Power key | V1, V2: effective HandlePowerKey=ignore; no key press | A1 (`9b48ec5`, 2026-11-05): a brief press opens only the session menu; no shutdown or suspend | pending target-laptop validation |
| Lid lock timing and clamshell | Not applicable: no lid or external monitor | A1 (`9b48ec5`, 2026-11-05): with an external monitor, lid close disabled only the internal panel and lid open restored both at their original scales, with the personal `monitors.lua` hash unchanged. Without a monitor the lock screen was the first content on resume (maintainer observation; the journal shows suspend and resume) | pending target-laptop validation |
| Display layout and scale | Not applicable: no external monitor; helper and source tests only | A1 (`9b48ec5`, 2026-11-05): internal-display toggle, mirror toggle and scale up/down confirmed visually, with readbacks for toggle and scale; the mirror state was not sampled independently. Persistent monitor files unchanged | pending target-laptop validation |
| Fullscreen without an HDR switch | Not performed | 2026-12-23, Hyprland 0.57.2-5, MSI MAG342CQR on `HDMI-A-1`: with automatic HDR on, the kernel log showed six switches to HDR and back; with `cm_auto_hdr = 0` set at runtime it showed none and the maintainer reported no stall. The delivered default (`4bf1de5`) stayed at `0` after a configuration reload, with no HDR switch logged and no stall reported | pending target-laptop validation |
| Suspend and resume | Not applicable: no lid or sleep hardware | A1 (`9b48ec5`, 2026-11-05): session-menu suspend and lid suspend (s2idle) resumed to the lock screen first, in the same boot | F1: all 27 s2idle cycles resumed in the same boot, two of them from lid close (about 2 h and 40 min). Battery drain pending |
| Hibernate and resume | Not applicable: no sleep hardware | A1 (`9b48ec5`, 2026-11-05/06): session-menu hibernate resumed with the lock screen first, with `HibernateMode=shutdown` delivered per ADR 0023. mt7921e restore errors persist; recovery latency was not measured. A9 (`9100bd7`, 2026-12-28): configure adopted the installer's drop-in with a delivery record, `HibernateMode=shutdown` was effective and one hibernation resumed in the same boot with the session preserved; mt7921e logged `error -110` again and Wi-Fi authenticated about 6 s after resume | **Unreliable as delivered, do not use.** F1: 3 of 5 cycles passed with the default settings and 5 of 6 with a temporary `shutdown` mode; every failure lost the session. With a temporary `pm_async=0`, 3 of 3 passed. F3: with the delivered `pm_async=0`, 1 of 2 passed and the failure lost the session. See [Framework hibernation finding](#framework-hibernation-finding) |
| Wi-Fi | Not applicable: no Wi-Fi hardware; do not infer Wi-Fi from wired networking | A1 (`4a3fa61`, 2026-11-06): terminal reconnection through `nmtui` restored connectivity; the outage was not timed and no fresh public lookup was made. E1: power-save latency compared; mt7921e finding open. Global `wifi.powersave` delivery deferred (TODO-005) | F1: MT7925 connected on the installed system and again after the second hibernation (journal). Latency, power save and roaming pending |
| Corporate VPN | V2: plugin registration only; no corporate profile or connection. V6 (`1393383`, 2026-11-10): `openconnect`, `jq`, `vpn-connect` and `vpn-profile` delivered and never run by configure; with fictitious profiles only, a profile without the secret flags is refused unchanged (exit 4) and authentication against `vpn.example.invalid` fails with cleanup | A1 (`4a3fa61`, 2026-11-05/06): a private acceptance script outside the product authenticated and activated an existing profile through NetworkManager, and a corporate resource was reached. An earlier unexplained VPN loss was not resolved. A6 (`1bf11d5`, 2026-11-10, non-qualifying): `vpn-connect` launched from the network panel connected with username, password and OTP; a corporate resource was reached; split DNS with VPN scope, split routes without a new default route and unchanged profile settings; panel disconnect without a sudo or polkit prompt; `vpn-profile disconnect` over SSH exited 5 with the VPN still active. The NetworkManager authentication dialog under Hyprland is not used and remains unvalidated, and DNS transport-timeout behavior with the corporate resolver was not tested (documented unverified limit) | F2: `vpn-connect` launched from the network panel connected twice with username, password and OTP, and an internal name answered both times (maintainer). Split routes without a new default route, unchanged profile settings and an empty runtime directory. The gateway host appears in the journal only as `_CMDLINE` metadata of the plugin's OpenConnect process. Activation logs `Server certificate verify failed: signer not found`, which is expected: the plugin passes the fingerprint from authentication as `--servercert`, which disables the system CAs and accepts only that certificate. Without credentials, OpenConnect accepted the gateway with the system CAs and no warning, and rejected a wrong fingerprint. Other corporate resources and `vpn-profile disconnect` over SSH not exercised |
| Automatic power profiles | V1, V2: power-profiles-daemon active | A1 (`9b48ec5`, `4a3fa61`): default AC performance and battery balanced round trip; remembered custom choices (AC balanced, battery power-saver) were restored across source transitions in the same session and then removed. Persistence across re-login or reboot was not tested. A polkit denial of switching over SSH is expected | pending target-laptop validation |
| Per-domain DNS integration | V2 (`56a7d73`, 2026-11-06, uncounted runner): target configure 19 of 19 changed and running rerun 19 of 19 unchanged; stub link, resolved enabled and active, NetworkManager in systemd-resolved mode and a public lookup passed on first boot without manual repair | A2 (`56a7d73`, 2026-11-06): real migration from the external prototype (only `system/network` changed) with per-profile public DNS preserved, reboot persistence confirmed and a no-change rerun. Prototype on `4a3fa61`: dynamic VPN scope and positive/NXDOMAIN lookups. Transport-timeout isolation not tested | F2: VPN DNS limited to one suffix, with no root routing domain and no default DNS route on the tunnel; a public lookup used Wi-Fi while connected. After disconnect the VPN scope was gone and a public lookup passed. NXDOMAIN, transport-timeout isolation and reboot persistence pending |
| Audio panel | V3 (`2b5a6cd`, `3857f79`): with `--audio`, outputs and inputs listed without the dummy sink, input peak meter, mixer row with slider and mute for a playing stream, "Advanced…" opens `pavucontrol`, `SUPER+CTRL+A`, numbered chords and Tab/Shift+Tab pass; without `--audio`, unavailable state without slider or level and `audio-device cycle` exits 4. Not exercised: MPRIS name, stream following and default persistence between devices (single sink and source) | A3 (`3857f79`, 2026-11-08): Bluetooth headset (A2DP) as output, a playing stream follows a newly chosen output, MPRIS player name with slider and mute, `SHIFT+XF86AudioMute` cycles outputs preserving mute, "Advanced…" opens `pavucontrol`, the unplugged jack microphone is hidden; a shortcut-chosen output persists across reboot and headset reconnection returns to the chosen default without taking over; no panel-side device state. Panel choice across logout/login: one unreproduced report of the headset selected, then kept on repetition with `default-nodes` snapshots. Not exercised: wired headphones (C2); Bluetooth microphone level (A2DP only) | pending target-laptop validation |
| Display panel | V3 (`2b5a6cd`, `608dda3`, `3857f79`, `8ec08b4`): fixed brightness state without backlight, runtime scale from the panel (selection immediate after the settle fix), chord scale changes shown within 1 s, the single output protected (outputs section hidden; command refusal in `check-panels.sh`), mirror toggle not offered with one output. External monitor not applicable | A3 (`03696b5`, `8ec08b4`, `8c21d40`, `e9b9b6d`, 2026-11-08), one external monitor: output on/off with the last-display guard, mirror-source disable, runtime scale, internal brightness slider without jumps, external fixed brightness, focused-monitor routing and numbered chords (DEC-045); ADR 0027 mirror toggle from the panel and the chord restores layout and cursor setting, and mirror-source disable from the panel passes on `e9b9b6d`. Observation: a brief Hyprland transient when re-enabling a mirrored external | pending target-laptop validation |
| Power panel | V3 (`2b5a6cd`): no battery; `SUPER+CTRL+P` and IPC do not open the panel and `battery-status` exits 4 without fabricated values | A3 (`03696b5`, 2026-11-08): size, cycles, charge limit and Holding state shown after two `battery-status` fixes (kernel thresholds over UPower policy values, C-locale parsing); a profile chosen on AC and on battery is kept per source across unplug/replug, matching the state files and the watcher journal. The maintainer set the thresholds to 75/80 by hand, outside the product | pending target-laptop validation |
| Network panel: wired, diagnostics, unavailable state and access | V4 (`a629c36`, 2026-11-09): configure and unchanged rerun, 19 steps; commands/license delivered; wired metrics, probes only while open with no process after close, NetworkManager stopped/restarted recovery, no Wi-Fi/band without hardware, Advanced opens nmtui; session suites pass. Final `e350075`: panel regression and qmllint pass | A4 (`e350075`, 2026-11-09, non-qualifying): chords, numbered panels, Tab, icon and outside click pass; several minutes of ping/loss without false red; Advanced opens nmtui. Coalesced list updates remove the close stall observed on `a629c36` | pending target-laptop validation |
| Network panel: Wi-Fi and band | V4: not applicable, no Wi-Fi device | A4 (`e350075`, 2026-11-09, non-qualifying): scan/list updates, disconnect/reconnect, forget and PSK reconnect, wrong-passphrase re-prompt, 2.4/5/Auto chosen/current/focus/pending states and ignored double click pass; journal records session-user operations. Not exercised: open/OWE, enterprise, 6 GHz and band rollback on failure | pending target-laptop validation |
| Network panel: per-profile DNS and portal | V4 (`a629c36`, 2026-11-09): confirmation with Cancel focused, Escape/other-pill dismissal, Custom empty cancel and apply pass; only active Ethernet changed, dummy Ethernet/VPN and global DNS unchanged, DHCP restores profile. Simulated portal recheck and browser-launch failure pass; real browser/portal not exercised | A4 (`e350075`, 2026-11-09, non-qualifying): Cloudflare/Google/Custom/DHCP pass on Wi-Fi only; VPN/Ethernet/loopback and global DNS unchanged, DHCP restores profile; no sudo/polkit prompt. Real portal and enterprise not exercised | pending target-laptop validation |
| Bluetooth panel | V5 (`3748a64`, 2026-11-09): configure and unchanged rerun (19 steps); `bluez-tools`, commands, license and agent unit delivered, unit enabled and skipped by its condition without a restart loop; panel opens unavailable with the tooltip reason and no devices; `SUPER+CTRL+B`, IPC, numbering and Tab pass; session suites and reviewed qmllint baseline pass | A5 (`7ef2959`, `f993a99`, `1907d37`, 2026-11-09/10, non-qualifying): agent active with no identities in its journal; radio switch with repeat protection; discovery stops after close; Just Works headset pairing trusts, connects and switches the default output; connecting a terminal-paired device leaves trust unchanged; disconnect/forget; unaccepted code requests fail with the Advanced literal and stay untrusted; Advanced numeric-comparison pairing leaves the device untrusted; not discoverable to a phone; chords, numbering 1–5, Tab, any-button click; no sudo/polkit; logout stops the agent at once. Failed: radio-off persistence across reboot. Phones can pair through Just Works when their consent dialog is accepted. Not exercised: legacy PIN, passkey entry, multi-monitor discovery handoff | pending target-laptop validation |
| Fingerprint and polkit agent | V7 (`a7068c6`, 2026-11-14/15): configure exit 4 naming the residual `hyprpolkitagent` unit, then unchanged reruns; `polkit-check` 0; `pkexec true` correct 0, wrong then correct 0, Escape 126; `pkexec` and `sudo true` prompt for the password without perceptible delay or fingerprint mode (`lid-closed` 2–3 ms, exit 1); no fingerprint row and no invitation without a reader; a shell restart ends a pending request without granting it | A7 (`a7068c6`, 2026-11-15, non-qualifying): before enrollment password only without delay; the invitation stays until acted on and is not repeated; enrollment from it or the menu row authorizes through the agent; with a print, in `pkexec` and `sudo`, correct finger 0, wrong finger or timeout falls back to the password 0, cancel 126 (pkexec) or cancelled (sudo); lid closed with an external monitor goes straight to the password; deletion restores password only. Limitation: after a cancel the reader stays claimed for up to 30 s (see [Fingerprint](#fingerprint)) | F1: fingerprint used without problems (maintainer); the prompts used were not recorded. The acceptance cases of A7 are pending |
| Screen-lock fingerprint | V8 (`fdbcdb4`, 2026-11-16): no fingerprint line or perceptible delay, wrong-password PAM message and correct-password unlock confirmed; PAM hashes unchanged | A8 (`fdbcdb4`, 2026-11-16, non-qualifying): fingerprint and 1–2 s relock with unchanged faillock; wrong password +1, correct password clears; exhaustion hides the line and password works; both contention cases suppress foreign presentation/matches, retain password fallback and recover own verification. Hidden polkit authorization demonstrated; RISK-002 explicitly accepted. Polkit fingerprint and maintainer-reported local sudo fingerprint pass. No-prints/re-enrollment and five resume cycles carried forward from `2.1`, not revalidated on `2.2` | pending target-laptop validation |
| Network panel: VPN section | V6 (`1393383`, 2026-11-10): no section and unchanged height without profiles; one and five fictitious profiles within the list cap; Connect opens Foot and closes the panel; Failed, Cancelled, `SAVE` (0600 file) and `FORGET` pass with an empty runtime directory and nothing active; hidden with NetworkManager stopped; session suites and the reviewed qmllint baseline pass. Not exercised: real connection, connected rows and Disconnect | A6 (`46810b9`, `1bf11d5`, 2026-11-10, non-qualifying): row reads Connected within 2 s after a panel Connect; panel Disconnect; saved username reused and `FORGET` asks again; Ctrl+C at the OTP prompt reports Cancelled with cleanup; Connect from the keyboard through the VPN row; one-VPN gating with a fictitious second profile. The card overflowed with a long Wi-Fi list on `46810b9`; on `1bf11d5` the Wi-Fi list cap yields the VPN section's height and the card fits. This server re-prompts after a wrong password, so Failed was not observed. No gateway or profile identity in the journal | F2: panel Connect, Disconnect without a sudo or polkit prompt, and reconnect with the saved username (`SAVE`, 0600 file). Disconnect removed the VPN routes and DNS; an idle `vpn0` with only a link-local address remained and was reused on reconnect. Cancelled, Failed, `FORGET`, keyboard Connect and one-VPN gating pending |
| Ferris mode (Kanata) | Pending (plan 02-44 Task 8): cycle, indicator glyph, lock/unlock, logout to a native greeter, marker restore, `systemd-analyze security` and the polkit denied cases on the QEMU i8042 keyboard | Product pending (plan 02-44 Task 8). Prototype gate only, not the delivered capability (run `20261122T145524Z`, 2026-11-22, [ADR 0033](../adr/0033-session-bound-keyboard-remapping-with-kanata.md)): device grants after install and after reboot; start/stop without a prompt from SUPER+I and `app.slice` callers, also with an SSH session open; denied cases from SSH and the graphical session; built-in Ferris with an external keyboard native; logout and full session crash stop the instance and the greeter is native; the emergency chord leaves the instance stopped; lock delay 58–69 ms in 5/5 runs. Caveats: VT console and compositor-only crash (see [Ferris mode](#ferris-mode)) | F1: the delivered Ferris mode works on the built-in i8042 keyboard (maintainer); `keyboard-mode status` printed `ferris` after a reboot. Lock, logout and emergency-chord cases pending |

Selected evidence is local and ignored: `evidence/hardware/exploration-20261103T200419Z/REPORT.md` and
`evidence/hardware/task-3/verification.md`; shell panels: `evidence/shell-panels/lab-02-27/checkpoint-t8.md` and
`evidence/shell-panels/t14s-02-27/checkpoint-partial.md`; network panel:
`evidence/shell-panels/lab-02-28/checkpoint.md` and `evidence/shell-panels/t14s-02-28/checkpoint.md`; Bluetooth panel:
`evidence/shell-panels/lab-02-29/checkpoint.md` and `evidence/shell-panels/t14s-02-29/checkpoint.md`; VPN section:
`evidence/shell-panels/lab-02-30/checkpoint.md` and `evidence/shell-panels/t14s-02-30/checkpoint.md`; fingerprint
and polkit agent: `evidence/polkit/lab-02-37/checkpoint.md` and `evidence/polkit/lab-02-37/t14s/g2.md`.
Screen-lock fingerprint: `evidence/lock/lab-02-39/patch-0005/vm/retry-1/checkpoint.md` (SHA-256
`400b495d0123cd54c7013624b7a3ae1b3c1f8402289162aecd2c46d876db3d64`) and
`evidence/lock/lab-02-39/patch-0005/t14s/g2.md` (SHA-256
`1b5d92debe35160694c535fda7ee2eff385ef4cd517f63249f0c0e7b0dbb3fd8`). The verified nested manifests are bound by
`evidence/lock/lab-02-39/patch-0005/SHA256SUMS-attended-2.2` (SHA-256
`4d81ecd6eae7be326a177412dcb56c630123c099b4f1bf1913c83990a39de22d`). Approval includes the A8 historical-hardware
evidence exception and RISK-002; it is not target qualification or a full corrected-candidate hardware rerun.
Task 2–4 source/contract test results are recorded in the local plan
execution log; mocked tests do not establish clean installation or physical acceptance. Future acceptance records
must identify date, clean candidate commit, execution context and limitations for every row.

### Framework hibernation finding

Open; exploratory evidence. **Do not hibernate this laptop until this is resolved; use suspend.** Configure blocks
hibernation here with `AllowHibernation=no`, which also excludes suspend-then-hibernate. It no longer delivers
`pm_async=0`, a partial mitigation: hibernation also failed with it on 2026-12-28 (F3) and twice on 2026-12-29. The block
covers systemd, not root writing to `/sys/power`. The swapfile and `resume=` stay in place.

The next two tables are F1 results of 2026-12-24, all on the same kernel. "Suspends before" counts the s2idle cycles
since the boot or the previous hibernation.

| Mode | Suspends before | Result |
|---|---|---|
| `platform` (default) | 2 | Failed: GPU and Wi-Fi restore errors, session crashed |
| `platform` | 0 | Passed |
| `platform` | 1 | Passed |
| `platform` | 1 | Passed |
| `platform` | 2 | Failed: GPU restore error, panel off, SSH still working |
| `shutdown` (temporary drop-in in `/run`) | 4 | Passed; Wi-Fi logged `error -110` and reconnected by itself |
| `shutdown` | 2 | Passed, four cycles in a row |
| `shutdown` | 3 | Failed: complete hang, no network |
| `platform` with `pm_async=0` (temporary) | 2 | Passed, three cycles in a row, no GPU or Wi-Fi error |

The kernel's `pm_test=platform` mode freezes and restores the devices without writing an image or powering off. Each
run started from a fresh boot, without suspends:

| `/sys/power/pm_async` | Result |
|---|---|
| `1` (default) | GPU restore error in cycle 5, session lost; Wi-Fi restore error in cycle 4, recovered |
| `0` | 30 of 30 passed, no GPU or Wi-Fi error |

F3 results of 2026-12-28, with `pm_async=0` delivered by configure and the default `platform` mode:

| Suspends before | Result |
|---|---|
| 0 | Passed, no GPU or Wi-Fi error |
| 2 | Failed: GPU restore error, corrupted picture on the external screen, session lost; SSH still working |

Two more hibernations failed on 2026-12-29. Their journals are not in the repository's local evidence yet, so the details
are not recorded here.

The F3 cycles stopped at the first failure, so the planned three cycles were not completed. After the reboot, `pm_async` was `0`
from boot.

- **GPU failure (`platform`).** In the second failure `amdgpu` logged page faults, `MES failed to respond to
  msg=ADD_QUEUE`, `resume of IP block <gfx_v11_0> failed -110` and `failed to restore async: error -110`; the GPU reset
  then failed too. An orderly reboot started over SSH had not finished after about three minutes, with `hyprlock` and
  the shell blocked on the GPU, and the maintainer forced the power off.
- **GPU failure with `pm_async=0` (F3).** During the restore `amdgpu` logged `MES failed to respond to msg=MISC`,
  `resume of IP block <gfx_v11_0> failed -110` and `failed to restore: error -110`. GPU resets followed, some reported as
  successful, but the MES errors continued. No Wi-Fi restore error was logged. The GPU core dump was not captured.
- **Recovery used in F3.** Over SSH, `/boot` was unmounted first and then an orderly reboot was requested. It finished in
  under a minute without forcing the power off, and the next boot reported no FAT warning. This worked once; it is not a
  guaranteed procedure.
- **Hang (`shutdown`).** The journal ends at `hibernation entry` and the next boot found no image. This does not show
  whether the machine hung while hibernating or while resuming, or whether it is the same fault.
- **Wi-Fi.** `mt7925e` failed to restore in one `platform` and one `shutdown` cycle and recovered by itself each time.
- **Side effect.** The maintainer forced the power off after each F1 failure. Every later boot reported that the ESP (FAT)
  was not properly unmounted; Btrfs error counters were zero. The installed system has no `fsck.fat` (`dosfstools` is
  only in the live image), so the ESP was repaired from the live ISO on 2026-12-28. Only the dirty flag was set, and the
  warning did not return.

The `pm_test` failure shows that neither a previous suspend nor the power-off is needed for the GPU fault. With
`pm_async=0` the kernel handles devices one at a time instead of in parallel. The F1 results suggested that this avoids
both restore errors; the F3 failure shows that it does not prevent the GPU error. Kernel, systemd and GPU firmware changed
between F1 and F3, so a regression is neither shown nor ruled out. An
[upstream report](https://gitlab.freedesktop.org/drm/amd/-/issues/5788) from a Framework 13 with another processor of the
series (Ryzen AI 7 350) also says that `pm_async=0` makes the failure less frequent without eliminating it. The three F1
cycles took
100 to 164 s from entry to exit, against 39 to 48 s before; this includes the time powered off, and the maintainer
powered the laptop on later in those cycles. The maintainer kept `pm_async=0` as a partial mitigation on 2026-12-28, and
replaced it with the hibernation block after the failures of 2026-12-29
([ADR 0055](../adr/0055-per-target-configure-settings.md)). The `shutdown`
mode used on the T14s is not adopted here because it also failed.

The GPU errors match an upstream report for GFX 11.5 APUs and its proposed patch,
[drm/amdgpu: freeze GFX 11.5 APUs in the late phase of hibernation](https://lists.freedesktop.org/archives/amd-gfx/2026-November/156848.html)
(2026-11-05). On 2026-12-28 neither 7.3.11 nor 7.4 included it. Repeat the comparison when an Arch kernel
includes it. The `pm_async=0` workaround comes from
[another Framework 13 user](https://community.frame.work/t/hibernate-resume-failures-on-framework-13-amd-ryzen-ai-300-krackan-a-b-tested-workaround-pm-async-0/83040).

The F1 journals are local, in `evidence/hardware/framework-13-exploratory-20261224/`.

**Withdrawal check.** Maintenance [watches the upstream reports and the Arch kernel](maintenance.md#watched-upstream-fixes)
and sends a notice on this laptop. With a kernel that includes the fix, save all work, check that `/sys/power/pm_async` is
`1` and lift the block until the next boot:

```bash
sudo install -d /run/systemd/sleep.conf.d
printf '[Sleep]\nAllowHibernation=yes\n' | sudo tee /run/systemd/sleep.conf.d/70-hibernation-test.conf
```

Check the journal after each step:

1. Run 40 `pm_test=platform` cycles. They are not enough by themselves.
2. Run at least ten real hibernations, each after two suspends, over several days. Lift the block again after any
   reboot.
3. Stop at the first GPU or Wi-Fi restore error. Keep the block and record the kernel, firmware and result.

Only if all of them pass, remove `hibernation` from the target and its entry from `upstream-fixes.json`, and review the
warning above. Passing is evidence for these versions, not a guarantee.

### Framework charge limit

The Framework has two charge limits in its firmware: the standard one, which Linux controls, and its own, set in the BIOS.
Configure delivers the driver option that exposes the standard one
([ADR 0059](../adr/0059-battery-charge-limit-through-upower.md)). It works only after these steps, done once:

1. In the BIOS, set the battery charge limit to 99%. At 100% the firmware ignores the Linux limit, although the system shows
   it as active.
2. In the BIOS, disable Battery Extender.
3. Run configure and reboot.

Then check that the driver loaded with the option and that the thresholds exist:

```bash
cat /sys/module/cros_charge_control/parameters/probe_with_fwk_charge_control
cat /sys/class/power_supply/BAT*/charge_control_{start,end}_threshold
```

The first command must print `Y`. Do not set another limit with `framework_tool` or the BIOS while this is active. Check the
BIOS settings again after a BIOS update. MirrorOS never writes them. The notification "Charge limit not working" means that
the battery kept charging above the limit for 5 minutes: check that the BIOS limit is still 99%.

Exploratory measurements of 2027-01-01, with BIOS 04.02, kernel `7.3.11-arch1-2` and the charger connected. The limits were
written to the kernel directly, not through UPower:

| Framework limit | Linux limit | Result |
|---|---|---|
| 100% | 70-80% | Ignored for 90 s: no discharge at 100% |
| 99% | 70-80% | At 97%, went from charging to discharging within 5 s, and kept discharging for 90 s |
| 99% | none | Charging resumed from 95% and reached 100% |

The battery gauge lags: under load it stayed at 100% and then fell to 95% in one step. The logs are local, in
`evidence/hardware/f13-charge-limit-20270101/`.

#### Attended checks of the charge limit

Done on 2027-01-01 and 2027-01-02 with the installed product, through UPower and the panel. They are not a qualification.
Commits: `2143000` for the limit, `403fb69` and `35ed375` for the end of a full charge, `483a8c7` for the idle suspend.

| Check | T14s | Framework (BIOS 04.02, limit 99%) |
|---|---|---|
| Switch off and on, without a password | 95-100, then 70-80 | On: 70-80. A full charge turns it off: 0-100 |
| Charging stops at the limit | Turned on at 79%: stopped at 79.0% | From 68%: stopped at 80.0% |
| Limit turned on above 80%, with the charger | Keeps its charge | Discharges to 81.0% and stops |
| Idle on the charger while draining | Not applicable | No suspend in 37 minutes |
| Full charge requested without a charger | Waits for it | Not run |
| Full charge, left on the charger | Stays at 100% | Stays at 100%, about 7 minutes |
| Unplugged for about a minute at 100% | The full charge stays active | Same |
| Used on battery after a full charge | Limit back at 94%, in normal use | Limit back at 94%, under a CPU load |
| Reboot during a full charge | Not run | The request is kept and charging goes on |
| Suspend of 196 s at the limit, with the charger | Not run | Limit and charge unchanged |
| Boot with the limit on | Not run | 70-80 |
| Off and plugged in for 9 h 47 min, limit on | Not run | Did not charge: 93% before, 90% after |

- In the three Framework boots the driver loaded 7 to 9 seconds before UPower, which reported the limit as supported.
- The firmware decides where to stop, so the level can be one point away from 80%.
- The Framework lost 124 mAh in the night off and plugged in, about 12 of them while booting. The rest is about 0.2 W.
  Probably the firmware also uses the battery above the limit while off; this is a deduction from one night.
- On the Framework, the firmware discharges to the limit by design, also with the charger. Only root can avoid it, which
  ADR 0059 excludes.
- On the T14s, charging without the limit starts only below 95%. After a short power cut it can rest at about 99%.
- On the T14s, the pointer can freeze for a moment when the limit changes. The kernel lost the touchpad in two changes
  (`psmouse: lost synchronization`), and in no other moment of 14 days. It recovers by itself. The cause is not proven.
- The 196 s suspend recorded 0% in s0ix, with the charger. It is one sample, without a known cause.
- The idle suspend fix of `483a8c7` is covered by tests. The moment when the battery becomes full was not repeated with it.
- A panel change needs a restart of `mirroros-shell` or a new login, and a change of `power-watch` a restart of
  `mirroros-power-watch`. Configure does neither.
- Not tested: charging while off from below 70%, and hibernation on the Framework, which is blocked.
- A second configure run changed nothing in 47 of 47 steps: Framework at `483a8c7`, T14s at `669316d`.

The logs are local, in `evidence/hardware/charge-limit-20270102/`.

### Hibernation swapfile

After configure and a reboot, the swapfile is on only while hibernating
([ADR 0057](../adr/0057-memory-policy-by-installed-ram.md)). `swapon --show` lists only `/dev/zram0` in normal use.

- **Hibernation does not start:** read `journalctl -b -u mirroros-hibernation-swap.service -u systemd-hibernate.service`.
  The machine stays awake if the swapfile cannot be turned on.
- **The notice "Hibernation swap is still on" appears:** the swapfile stays usable and the next hibernation tries to turn
  it off again. To do it earlier, close applications and run
  `sudo systemctl start mirroros-hibernation-swap.service`, then `sudo systemctl stop mirroros-hibernation-swap.service`.
- **Return to a swapfile that is always on:** replace the line in `/etc/fstab` with
  `<path> none swap defaults,pri=0,nofail 0 0` and reboot. Configure reports a line that differs from the installer's
  and keeps it; the exact installer line would get `noauto` again.

### Sleep record

Each sleep adds one line to `/var/lib/mirroros/sleep-history.tsv`, which keeps the last 200
([ADR 0058](../adr/0058-sleep-record-hook.md)). To read the last ten without root:

```bash
tail -n 10 /var/lib/mirroros/sleep-history.tsv |
  awk -F '\t' '{ print strftime("%F %T", $1), $10, $3 " s", "charger=" $4, $6 " Wh", $8 " W", "s0ix=" $9 "%", "irq=" $13 }'
```

The [power sources](../../capabilities/system/power/sources.md#sleep-record) describe every column.

- **Battery use is empty:** a charger was connected, the battery could not be read or, for the hourly values, the sleep
  lasted less than 5 minutes.
- **The wake interrupt does not name the cause:** the lid, the charger and the power button can share `9 acpi`.
- **An entry is missing:** sleep is never blocked by a failed record. Read `journalctl -b -t systemd-sleep` and
  `journalctl -b -u systemd-suspend.service`.

### Memory policy validation

Supervised checks of [ADR 0057](../adr/0057-memory-policy-by-installed-ram.md) on 2026-12-29 and 2026-12-30, with
uncommitted changes over `09616e1` and Linux 7.3.11. They do not qualify either laptop. The raw results are local, in
`evidence/hardware/memory-policy-baseline/` and `evidence/hardware/memory-policy-task8/`.

| Check | T14s (15562852 KiB) | Framework (65096204 KiB) |
| --- | --- | --- |
| Only active swap after a reboot | zram, about 14.8 GiB, zstd | zram, 16 GiB, lzo-rle |
| Swappiness and watermark factor | 100 and 125 | 60 and 25 |
| Application cap | None | 52306 MiB of RAM and 8192 MiB of swap |
| GPU memory limit | Kernel default | 54 GiB (`pages_limit` 14155776) |
| Second configure run | No changes, same boot images | No changes, same boot images |
| Idle private memory of the shell | 306568 to 172688 KiB (-43.7%) | 319080 to 181740 KiB (-43.0%) |
| Build in the everyday workload | 25.70 to 26.86 s (+4.5%) | 14.87 to 15.60 s (+4.9%) |
| Median shell response | 68 ms, unchanged | 26 ms, unchanged |
| Hibernation | Three of three cycles, one with 7 GiB held | Not run; see the finding above |

- **Everyday workload:** one run per policy, so it screens for regressions only. It caused no memory pressure and no
  kills, and the maintainer noticed no delays.
- **Huge pages alone:** five builds per policy on the Framework, alternated, averaged 14.59 s with the old values and
  14.95 s with the new ones (+2.5%). The ranges overlap. The maintainer accepted this cost for the smaller shell.
- **Pressure in one tmux pane limited to 2 GiB**, unlocked and locked on both laptops: `systemd-oomd` closed only that
  pane after 22 to 23 seconds. The compositor, shell, hypridle, hyprlock, tmux server and the pane beside it kept
  running, and unlocking worked. These runs give no reason to change the 60% and 10 second limits.
- **Burst across the application cap** on the Framework: usage stopped at 52306 MiB, the kernel killed one process inside
  `app-graphical.slice`, and its pane stayed open. At least 8.1 GiB stayed available for the rest of the system.
- **Not covered:** the whole machine running out of memory was forced only in the VM, where the session survived but the
  desktop stalled for up to 16 seconds. The burst used compressible data; zram is charged outside the cap, so data that
  does not compress leaves less memory for the session. No local model was run.

### Sleep and idle policy validation

Attended checks of plan 01-10 on both laptops on 2026-12-30, with Linux 7.3.11, systemd 263-1, hypridle 0.1.8-2 and
UPower 1.91.6-1. They do not qualify either laptop. The first rows ran on `c0fd2a7`, delivered with maintenance; the
idle and lock checks on `81e31ac` and the external monitor checks up to `14ce225`, both delivered with configure from
the checkout. The last two rows ran on `83d14bc` on 2026-12-31, delivered in the same way, with
`hyprlock-mirroros 0.9.7-2.6`. "Maintainer" marks an observation without a journal check.

| Check | T14s | Framework |
| --- | --- | --- |
| Hibernation in logind after a reboot | Available | Blocked; the menu shows Hibernate disabled, not hidden |
| `pm_async` after a reboot | 1 | 1 |
| UPower critical action | `Hibernate` | `PowerOff`, by UPower's own fallback |
| Lid close and open, no external monitor | Suspended and resumed to the lock screen | Same |
| Lock at 300 s and screen off at 330 s | Passed | Passed |
| Screen off 30 s after a manual lock, also with Stay Awake | Passed | Passed |
| Unlock with the screen off, fingerprint or password | Passed (maintainer) | Passed (maintainer) |
| Screen stays on after a fingerprint-only unlock | Passed | Passed |
| Idle suspend with the charger | Prevented | Prevented, also at the real 900 s |
| Idle suspend after unplugging without other input | At the next retry | At the next retry |
| Activity cancels the retries | Passed | Passed |
| Stay Awake or a browser video on battery | No lock, screen off or suspend | Same |
| Open SSH session on battery | Not run | Prevented for 3 minutes; suspended 10 s after it closed |
| Sleep record on battery | One entry per suspend | One entry per suspend, from a `charge_*` battery |
| Lid opened with every screen off, external monitor | Screens turn on (maintainer) | Same |
| Installed `0.9.7-2.6`: password, fingerprint, and fingerprint with the screen off | Passed | Passed |
| Second configure run | 47 of 47 steps unchanged | Same |

- **Shorter times:** most idle checks used a temporary hypridle configuration with only the times changed (locked screen
  off 10 s, lock 20 s, screen off 40 s, suspend 60 s, retry 15 s). No idle suspend ran at the real 900 seconds, and on
  the T14s that step was not reached at its real time.
- **External monitor that disconnects (T14s):** with Autoscan on, an MSI MAG342CQR on HDMI drops the connection about 8 s
  after the screen turns off and returns 1 s later. With the lid open the monitor stays on; with it closed, logind sees
  no external display and suspends, also with the charger. Turn Autoscan off in the monitor's menu. The Framework did
  not lose the same monitor in three periods of up to 104 s.
- **Limits:** the laptops were woken with the power button, which counts as activity, so a wake without any input is not
  proven. Battery use during a long suspend was not measured on the T14s. A real critical battery level was not reached.
- **Lock size with two outputs:** right on the T14s with the installed `0.9.7-2.6`, at scales 1.33 and 1.25
  (maintainer). On the Framework it was checked only with the same patch before installing it, at scales 2.13 and 1.25.
- **Framework night on battery (`83d14bc`, 2026-12-31):** one suspend of 15 h 26 min with the lid closed used 9.52 Wh,
  12.9 % of the battery: 0.62 W or 0.84 % per hour on average, with 91 % of the time in s0ix. It carried its usual
  expansion cards, two USB-C, one USB-A and one HDMI, with nothing connected to them, so this is not the use of the
  laptop alone. The values are calculated from the energy columns of the sleep record. The record left battery use empty
  because the charger was still reported when the suspend started, probably because it was unplugged just after. Later
  the same day, with the battery at 90 % and at 100 %, the Framework reported an unplugged charger within about one
  second, and the record of the suspend that followed was right.
- **Suspend-then-hibernate on the T14s: failed, not enabled (`1ddec3a`, 2026-12-31).** With a temporary 1-minute delay,
  on battery and with the lid closed, the timer did not wake the laptop. It stayed in one suspend of 148 s until the lid
  was opened, and only then hibernated, with the lock screen visible but not responding. The resume kept the session.
  The test stopped at this first cycle, so the lid, the menu and the idle step keep using suspend.
  - **With S3 (BIOS Sleep State set to Linux), same day: the timer works, but hibernation hung and the session was
    lost.** `rtcwake -m mem -s 60` woke the laptop by itself. In the only lid cycle, also with a 1-minute delay on
    battery, it woke by itself after 65 s and started to hibernate. The journal ends at `hibernation entry`; after more
    than 3 minutes the laptop did not respond and was powered off by hand, and the next boot found no valid image. The
    cause is not known. Hibernation without a previous S3 suspend was not tested with this BIOS setting.
  - Probable cause of the missing wake in s2idle: in Linux 7.3.11, `amd_pmc_verify_czn_rtc()` in
    `drivers/platform/x86/amd/pmc/pmc.c` programs the timer wake only for SMU firmware 64.53 or later. This Ryzen 7 PRO 4750U with BIOS 1.53 has 55.96. The kernel already
    includes the [fix for newer systemd versions](https://github.com/torvalds/linux/commit/f7ecfc3fe5753d10e9c4d0d7955c160ea8cbf0ea),
    which does not change that condition. An HP 845 G7 with a Ryzen 5 4650U has the
    [same symptom](https://github.com/systemd/systemd/issues/35743). `rtcwake` was not tried in s2idle.
  - Repeat the test if a kernel or BIOS update adds timer wake in s2idle for this processor, or if the hang after S3 is
    explained.
- **Maintenance delivery (2026-12-31):** both laptops now run `6e1acf1`, delivered with maintenance and verified after a
  reboot, so `mirroros-configure` keeps these changes.

## Keyboard and terminal action paths

Open a terminal with `SUPER+Return`. Wi-Fi and Bluetooth terminal paths are permanent recovery interfaces,
not temporary replacements for later panels. No impala, iwd, bluetui or wiremix is added.

The Bluetooth, network, audio, display and power panels ([ADR 0025](../adr/0025-shell-panels.md)) open from their bar
icon, with `SUPER+CTRL+B`, `SUPER+CTRL+N`, `SUPER+CTRL+A`, `SUPER+CTRL+D` and `SUPER+CTRL+P`, or with
`SUPER+CTRL+1..9` for the Nth panel of the focused monitor's right bar section (defaults: Bluetooth 1, network 2,
audio 3, display 4, power 5; without an adapter the Bluetooth icon is hidden and the others move up one). The owned
terminal commands below remain available beside them.

| Action | Keyboard path | Owned terminal command |
|---|---|---|
| Volume ±5 / ±1 | Volume keys / ALT+volume keys | `volume raise`, `volume lower`, `volume +1`, `volume -1` |
| Output mute / microphone mute | XF86AudioMute / XF86AudioMicMute | `volume mute-toggle`, `volume mic-mute` |
| Switch audio output | SHIFT+XF86AudioMute | `audio-device cycle` |
| Brightness ±5% / ±1% | Brightness keys / ALT+brightness keys | `brightness +5%`, `brightness 5%-`, `brightness +1%`, `brightness 1%-` |
| Brightness max / min | SHIFT+brightness up / down | `brightness max`, `brightness min` |
| Media play-pause | XF86AudioPlay or XF86AudioPause | `media play-pause` |
| Media next / previous | XF86AudioNext / XF86AudioPrev; ALT+play / ALT+SHIFT+play | `media next`, `media previous` |
| Toggle internal display | SUPER+CTRL+Delete | `display laptop` |
| Toggle mirror | SUPER+CTRL+ALT+Delete | `display mirror` |
| Scale up / down | SUPER+/ / SUPER+ALT+/ | `display scale up`, `display scale down` |
| Session and power actions | XF86PowerOff or SUPER+Escape, then session-menu keyboard navigation | Existing session menu; confirmation remains required |

Commands in the table require the prefix `/usr/share/mirroros/hardware/`; they are not installed on PATH.
Hardware keys remain available while locked, with repetition on volume and incremental brightness. Volume never
exceeds 100%; OSD requests read measured volume/brightness or report unavailable. Mic mute uses a fixed message,
never a level. An OSD failure does not roll back a successful provider action and is reported separately.
Invalid arguments are rejected before provider effects; unavailable hardware/player is not a fabricated value.

`display laptop` toggles the internal panel only when another usable display exists; with the external display
remaining active this selects external-only or restores the laptop alongside it. `display mirror` toggles
mirroring; ending it returns the external display to the mode, position and scale it had before mirroring,
including runtime changes, from a session-only record. While mirroring, the cursor is drawn in software to
avoid a stale cursor image on the mirror output (Hyprland 0.57.0); ending the mirror restores the previous cursor
setting. The display panel offers the same toggle
([ADR 0027](../adr/0027-display-panel-mirror-toggle.md)). For laptop-only, disconnect the external display or use the existing personal native monitor layer;
these helpers do not introduce a persistent layout editor. Turning a display on or changing its scale keeps its mode
and its place. When a scale changes, displays that sit side by side stay attached with their bottom edges aligned. Lid close with an external monitor disables only the
internal panel; lid open restores it explicitly. Without an external monitor, logind's suspend behavior remains.
On the Framework 13 Pro, unplugging a monitor from the HDMI Expansion Card with the lid closed can make the first
suspend fail (`xhci_hcd 0000:c3:00.0: PM: failed to suspend: error -16`); the cause is not known. The card is a USB
device on that controller. logind tries again about 30 seconds later while the lid stays closed; on 2026-12-28/29 all
four retries that were given that time suspended. Keep the lid closed for about 40 seconds before putting it in a bag.

Also on the Framework 13 Pro (BIOS 04.02, PD firmware 0.0.21), after unplugging HDMI with the lid closed and
suspending, the right USB-C ports can get stuck: the monitor is not detected when it is plugged back in, and a charger
on that side may not charge or light its LED. This is below the operating system; `framework_tool --pd-reset 0` and
`--pd-disable 0` / `--pd-enable 0` did not help. Temporary workaround, which worked all three times on 2026-12-28/29:

1. Move the charger to the left side.
2. Move it back to the right side and wait for its LED to light.
3. Unplug the HDMI cable and plug it back in.

To try to avoid it, open the lid before unplugging the HDMI cable; this is not yet confirmed. Review this note when
BIOS 4.03 is stable.

Runtime layout/scale changes disappear on configuration reload or a new session and never rewrite `monitors.lua`
or `personal-monitors.lua`. A reload, including the one from a theme change, re-enables the internal panel; with the
lid closed and an external monitor active it is disabled again right after and may light up briefly. A panel turned
off with the lid open comes back on after a reload. Starting a session with the lid already closed is not covered.
Untrusted connector names are rejected before mutation.

Automatic HDR is off by default (`render.cm_auto_hdr = 0`). With Hyprland's default, a fullscreen client that requests
HDR switches a capable display to HDR and back, and each switch stalls the picture. Clients can request HDR for SDR
video too. With it off, fullscreen HDR content is shown in SDR. To turn it back on, add
`hl.config({ render = { cm_auto_hdr = 1 } })` to the personal `~/.config/hypr/looknfeel.lua`.

Power-profile changes are occasional terminal actions, not reserved frequent-action bindings:

```bash
/usr/share/mirroros/hardware/power-profile set autodetect
/usr/share/mirroros/hardware/power-profile set ac balanced
/usr/share/mirroros/hardware/power-profile set battery power-saver
```

Explicit choices are remembered in `$XDG_STATE_HOME/mirroros/power-profiles/{ac,battery}` (default state root:
`~/.local/state`). Available profiles are validated; an unavailable remembered choice is reported rather than
silently rewritten. Defaults are performance on AC when available, otherwise balanced, and balanced on battery.
The watcher reapplies on power-source changes and sends one critical 30-second notification per discharging
battery episode at or below 10%, rearming after leaving that state. The warning and the power panel follow the battery's
own discharging state, even if UPower still reports AC; profiles follow the reported power source. Do not discharge the laptop unsupervised to
prove this behavior. The watcher also turns the charge limit on again after a one-time full charge, when the battery
is used below 95%. Until then, a full battery stays at 100% on the charger. Keyboard-backlight keys are not bound: the T14s handles Fn+Space in firmware.

## Bluetooth panel

Open the Bluetooth icon with any mouse button or use `SUPER+CTRL+B`. Devices appear under Connected, Paired and
Available; discovery runs only while the panel is open and is stopped after close. Each section has a fixed heading
and its own scroll area, with the combined row height capped to leave room for Advanced. A down chevron indicates
that more devices are below the visible rows in that section. Pair, connect, disconnect and forget run the owned `/usr/share/mirroros/hardware/bluetooth-device` as the session user, one action at a time: the
acting row shows its pending label, other rows are dimmed and ignore input, and a failed command shows a failure
literal on that row. Pair trusts the device only after a successful pair, then connects; connect never changes trust.
The radio switch runs `bluetooth-power on` or `off` (rfkill soft block). After a panel pair or connect that ends
connected, the default output switches to the device's Bluetooth sink through `audio-device default output`. Pending
labels appear only for panel actions; device-initiated reconnections go straight to Connected. With BlueZ missing or
stopped the panel states the same reason as the bar tooltip; without an adapter the icon is hidden.

Connected devices that report a battery level show the percentage and a read-only meter. At 20% or less, both turn
red, the bar icon turns red and its tooltip lists each low device, lowest first. BlueZ exposes one level per device,
so a split keyboard may report only one half.

The session agent `mirroros-bt-agent.service` (`bt-agent -c NoInputNoOutput`, a user unit under
`graphical-session.target`) answers panel pairing with Just Works and authorizes services for paired devices only.
Its standard output is discarded so device identities stay out of the journal, and it is stopped with SIGHUP because
`bt-agent` ignores SIGTERM in effect. While it is registered the adapter reads `Pairable: yes`; MirrorOS never makes
the adapter discoverable. Phones may show the Just Works request as a consent dialog without a code: accepting it
pairs and trusts the phone without numeric comparison (no MITM protection). Use Advanced… when numeric comparison
is wanted. A code request that is not accepted fails with "Pairing failed. Devices that need a code: use Advanced…"
and the device stays untrusted under Available. The panel never shows or requests a code.

Observed limits on the T14s (non-qualifying): the radio-off state did not survive a reboot, because the
`thinkpad_acpi` switch reports `persistent` and its firmware boots unblocked, so systemd-rfkill does not restore it
([TODO-f923b17a](../technical-interviews/story-4-4-bluetooth-panel_log.md#todo-f923b17a)). A BLE mouse rejected a
host-initiated connect after a host disconnect until it was moved; the 20 s bounded attempt reported "Connect
failed". With many connected devices the panel can still exceed a short screen
([TODO-644fa670](../technical-interviews/story-4-4-bluetooth-panel_log.md#todo-644fa670)).

## Network panel

Open the network icon or use `SUPER+CTRL+N`; "Advanced…" opens `mirroros-launch -- foot -e nmtui` and closes the panel.
NetworkManager remains the connection owner. OpenConnect profiles appear in a VPN section between DNS and the Wi-Fi
list; see [Connect and disconnect](#connect-and-disconnect). PSKs go only through the
native NetworkManager API, never command arguments or shell logs. Scanning runs only while the panel is open.
Band selection requires `iw` and band data; the filled pill is the profile choice, the small marker is the current
radio band, and the outline is keyboard focus. A switch is pending and ignores repeats; failed activation attempts
restore the previous band. Live rollback on a failed band was not exercised.

DNS presets target only the explicit active Wi-Fi/Ethernet profile shown in the header. DHCP, Cloudflare and Google
first ask "Set DNS to <provider> for <profile>?", with Cancel focused. Escape, closing, changing the profile or choosing
another pill dismisses it. Custom opens Foot naming the profile; empty input cancels. Pending actions ignore repeats.
Cloudflare and Google set IPv4/IPv6 servers with opportunistic per-connection DNS over TLS; Custom uses default DoT.
Non-DHCP presets set `ignore-auto-dns` for both families: this also drops DHCP search domains and may break corporate
short names. The choice is per profile, not a default for later profiles. DHCP clears the manual servers and restores
automatic DNS. No global NetworkManager/resolved setting, `FallbackDNS` or global DNS over TLS is added; VPN profiles
are untouched. Review the trade-off before changing a corporate connection.

For enterprise (802.1X) networks use Advanced and configure through `nmtui`/`nmcli`, using the site's EAP method,
phase-2 settings, CA certificate and expected server domain. Use `nmcli` if the required certificate/domain fields are
not exposed in `nmtui`; never disable certificate verification to connect. Enter credentials only at protected prompts,
not argv or recorded commands. Unsaved enterprise rows open Advanced; saved profiles use the native connection path
and show the same hint when secrets are missing. There is no enterprise identity/password entry path in QML. Real
enterprise authentication remains unverified.

[ADR 0028](../adr/0028-network-panel-internet-latency-probe.md) permits gateway and `1.1.1.1` probes only while the
panel is open: 1.5 s polling, one packet per host, 2 s timeout, no overlapping runs. Ping and Packet loss describe the
internet samples; loss is red only with at least 10 samples and at least 10% loss in the 24-sample window. ICMP filtering
can make loss meaningless; NetworkManager's header remains the reachability signal. Portal/Limited/None show `--`.

Under Portal, "Open Captive Portal" explicitly launches `http://neverssl.com/` through `mirroros-launch -- xdg-open`.
A default browser must already be installed/configured; browser delivery/selection belongs to Story 4.5. Launch failure
keeps the panel open with "Could not open a web browser". Portal connectivity rechecks every 10 s even after the panel
closes. The laboratory exercised a simulated portal and missing-browser failure, not real browser sign-in or a real
portal. There is no web-app/window rule or automatic browser close.

If Tailscale is using an exit node and your session has operator control, the panel pauses the node before opening
the browser and restores it when NetworkManager reports full connectivity, even if the shell restarted in between.
Without operator control, the panel shows "Turn off the Tailscale exit node to sign in" and does not open the browser.
To sign in without granting operator control, privately note the selected node, run `sudo tailscale set --exit-node=`,
and try the portal action again. After sign-in, reselect the same node manually, only while the corporate VPN is
disconnected. See [Tailscale in the configure procedure](configure.md#tailscale) for the operator grant and its scope.

## Permanent connectivity fallback

Use `nmtui` interactively for Wi-Fi, or `nmcli --ask device wifi connect` with the selected network supplied in a
private interactive workflow. Enter credentials only at protected prompts; never supply a PSK as an argument.
Do not export SSID lists, device addresses or connection dumps to evidence. NetworkManager remains the owner;
no alternate Wi-Fi daemon is introduced.

For Bluetooth devices that need a code (numeric comparison, passkey or PIN), use the Bluetooth panel's "Advanced…"
action, which opens `bluetoothctl --agent KeyboardDisplay` in Foot, or run that command from a terminal. Closing the
panel stops discovery and BlueZ drops unpaired devices, so run `scan on` again, select the device locally, `scan off`,
then `pair` with its locally observed address and confirm the code on both sides. Add `trust` or `connect` only
deliberately; the terminal path does not trust. For device-initiated pairing, in the same session run
`default-agent`, `pairable on` and `discoverable on`, pair from the device, then `discoverable off` and
`pairable off`; the panel never changes these adapter properties. Do not copy device addresses, PINs, passkeys or
pairing keys to logs or source. Legacy PIN and passkey entry were not exercised. Audio reconnect should select
A2DP; microphone capture may switch to HFP.

## DNS integration and migration

[ADR 0024](../adr/0024-networkmanager-resolved-dns-integration.md) selects NetworkManager as the DNS-policy
authority and systemd-resolved as the per-link resolver, through `/run/systemd/resolve/stub-resolv.conf`.
No DNS provider is imposed: existing DHCP/RA and manual profile choices remain. VPN servers and domains are
received dynamically, not written into source or copied into a manual forwarding list.

Before a running migration, save work, ensure independent recovery access and explicitly approve a safe network
window. An active VPN/tunnel blocks a required transition; configure never disconnects it automatically.
An already-converged integration needs no migration, reload or new backup, even with an active VPN.

The mechanism accepts an absent target resolver or the exact live-medium regular-file copy; an arbitrary target
resolver requires private review. In running context, a legacy regular file's DNS servers and search domains must
match the current NetworkManager-provided values. Other options or an unrepresented manual policy require a
separately reviewed migration; do not remove them just to pass configure. Foreign links, conflicting backend/global
rules, an unavailable/masked resolver, unsafe parents, hardlinks or immutable/append-only files are rejected.
The exact retained prototype backend/stub may be adopted without rewriting profile DNS choices.

Recovery snapshots and operation diagnostics are root-private under `/var/lib/mirroros/configure/network-dns/`:
`current/` retains before/after files, service baseline, context and phase; prior attempts remain in private
`recovery.*` directories. Never copy these into evidence or Git. Normal failures attempt guarded restoration of
files, enablement and activity and report its outcome. A later run detects an interrupted applying transaction,
restores only recognised before/after states in the same context and stops for review before retrying. Subsequent
local edits, an incomplete snapshot or incomplete recovery require private inspection with rescue access;
do not delete phase markers or force restoration over edits. Retain recovery material until acceptance and a
separately approved cleanup. A Snapper snapshot/home backup remains independent protection.

Running postconditions inspect NM D-Bus mode, enabled/active resolved and absence of global index-0 DNS/domain
entries, then make a 15-second public `example.com` lookup. Operation limits are 30 seconds; missing connectivity
is not a passed lookup or a ready step. Target postconditions inspect declarations only. For subsequent target
commands, a private mount namespace supplies transient live-medium resolver input under a namespace-only `/run`
and uses `arch-chroot -r` on a namespace-only recursive bind of the target at `/mnt`, so installer targets under
`/run` remain reachable; no host resolver file or mount is changed. Live unshare/mount/lsattr support is required. Real first-boot and namespace behavior were exercised in the V2 clean installation (uncounted runner);
doubles alone do not establish them.

Privately verify VPN suffix scope, no unexpected root routing/default DNS route and unrelated public lookups on
the normal link. Search suffixes also route DNS; no conversion to a hard-coded route-only list is required.
A VPN pushing broader/missing/conflicting scope needs private review, not automatic profile rewriting.
There is no disconnected-name blocker: private names can reach the normal resolver while disconnected.
Application DoH/bypass is outside enforcement. Bounded positive/NXDOMAIN evidence is not transport-timeout or
universal no-leak evidence; transport-timeout isolation was not tested and remains an unverified limit. Reboot
persistence was confirmed on the T14s (A2).

## Private corporate VPN procedure

The approved provider remains the NetworkManager OpenConnect plugin. Exploration found that username,
password and OTP authentication worked through terminal OpenConnect, but `nmcli --ask connection up` alone
failed without a working graphical secret agent. Do not describe the auth dialog as validated under Hyprland.
The owned `vpn-connect` command (plan 02-30) performs the terminal authentication handoff, and the network panel
launches it.

Perform this workflow locally in an unrecorded terminal, as the graphical user, never through configure or a
captured SSH session. Disable shell tracing and terminal recording. Do not paste real values into command
history, agent chat or evidence. All editor steps below require a private editor with swap, backups, recovery
files and persistent history disabled; if that cannot be guaranteed, stop rather than writing private data to disk.

1. Create a private local VPN profile through interactive `nmcli connection edit type vpn`.
   In the editor, choose a local connection name and set the `vpn.data` `gateway` to the private gateway including
   its tunnel-group path; `vpn-connect` reads the gateway only from the profile. `protocol=anyconnect` is recommended
   but optional (a missing protocol is used as `anyconnect`; any other value is refused), and `useragent` is optional
   for sites that require one.
   Set the plugin service to `org.freedesktop.NetworkManager.openconnect` and `vpn.data` entries
   `cookie-flags=2`, `gwcert-flags=2`, `gateway-flags=2`, `resolve-flags=2` (not saved). Preserve the site's
   reviewed route policy; never put credentials in profile properties. Save the profile privately on the machine,
   not in the repository. Use normal certificate verification; do not bypass trust errors.

### Connect and disconnect

Connect from the network panel (`SUPER+CTRL+N`): its VPN section lists OpenConnect profiles between the DNS controls
and the Wi-Fi list, and Connect opens Foot running `vpn-connect <uuid>` and closes the panel. In a local terminal,
run `/usr/share/mirroros/hardware/vpn-connect <uuid>` directly; `vpn-profile list` shows the UUIDs. The terminal names
the profile and asks for the username; OpenConnect then asks for the password and one-time code at its own prompts.
Foot reports Connected, Cancelled or Failed and waits for a key. Ctrl+C at any prompt cancels. Some servers ask for
the password again after a wrong one instead of failing; cancel with Ctrl+C. Only one VPN connects at a time from
the panel.

Disconnect from the panel row or with `/usr/share/mirroros/hardware/vpn-profile disconnect <uuid>` in the local
session. The command checks the effective state: over SSH, polkit denies the request while `nmcli` still reports
success, and the command exits 5 with the VPN connected. The panel shows "Still connected: disconnect not authorized"
(5), "NetworkManager unavailable" (4) or "Disconnect failed" on the row.

A typed username is saved only after typing `SAVE` (Enter uses it once), in
`${XDG_STATE_HOME:-$HOME/.local/state}/mirroros/vpn/<uuid>.json`, mode 0600 in a 0700 directory. A saved username is
reused with a notice; type `FORGET` to delete it and enter another, or delete the file. Delete the acceptance
prototype's `~/.mirroros-vpn-acceptance/` directory; nothing reads it any more.

| `vpn-connect` exit | Meaning |
|---|---|
| 0 | Connected |
| 2 | Usage or malformed UUID |
| 3 | Environment refused: root, SSH, no terminal, runtime directory not private tmpfs, missing tool, or unsafe preference file |
| 4 | Profile refused and left unchanged: missing, not OpenConnect, secret flags not 2, no gateway, or protocol other than `anyconnect`; fix step 1 or use the manual fallback |
| 5 | Profile already active, activating or deactivating |
| 6 | Cancelled (Ctrl+C, end of input, hangup or termination) |
| 7 | Authentication failed |
| 8 | Unsupported authentication output |
| 9 | NetworkManager activation failed |

| `vpn-profile` exit | Meaning |
|---|---|
| 0 | Success: listed, disconnected or already inactive |
| 2 | Usage or malformed UUID |
| 3 | Unknown UUID or not an OpenConnect profile |
| 4 | NetworkManager unavailable |
| 5 | Still connected after 5 s: disconnect not authorized or not complete |

On every exit `vpn-connect` removes its private runtime directory and brings down a partially activated profile.
No secret is stored in the profile and no profile, DNS or route setting changes. After connecting, privately verify
tunnel reachability, expected split routes and DNS ownership, recording only pass/fail and sanitized reasons.
NetworkManager must remain the single route/DNS-policy owner, with resolved executing its per-link policy. Check the
scope and limitations above; successful resource access alone does not prove DNS routing. Do not run standalone
OpenConnect as a tunnel or introduce another DNS writer.

### Manual fallback

Use the original handoff only when `vpn-connect` is unavailable or refuses a profile you have reviewed.

1. In a fresh Bash subshell with `umask 077`, create a `mktemp -d` directory in the private tmpfs
   `$XDG_RUNTIME_DIR` and register EXIT/HUP/INT/TERM cleanup of it. Keep all files there, mode 0600; never `/tmp`
   or the checkout.
2. Write an OpenConnect config file with a `server` entry containing the gateway/group and run
   `openconnect --protocol=anyconnect --authenticate --config <private-config-path>`, redirecting stdout to a
   protected runtime file. Credentials and OTP go only to its prompts. No root, tunnel, vpnc-script or verbose output.
3. Read the result only in the private editor, **never source it or use eval**. Write a separate passwd-file with
   `vpn.secrets.cookie` from `COOKIE`, `vpn.secrets.gwcert` from `FINGERPRINT`, `vpn.secrets.gateway` from `HOST`
   and `vpn.secrets.resolve` from `RESOLVE` as `key:value` lines, without the shell quoting or embedded newlines.
   Stop if fields are missing or the output differs; do not guess a mapping.
4. Run `nmcli connection up <local-profile-name> passwd-file <private-passwd-path>`, then remove the files and leave
   the subshell, also after failure or cancellation, disconnecting any partial connection. Never store a cookie in
   `vpn.secrets`, use `--show-secrets`, or export a profile. A host crash cannot be handled by a trap; runtime tmpfs
   is cleared on reboot. Verify as above and disconnect through NetworkManager, checking the effective state.

The gateway, certificate/fingerprint, authentication result, resolved addresses and credentials are all private.
Do not retain any of them as evidence, even when a value is not itself a password. Exploration established the
handoff once; future real connection acceptance remains supervised and must recheck that no secrets were saved.

## Camera

Story 4.9 adds an unprivileged Camera panel and preview under [ADR 0047](../adr/0047-camera-panel.md) and
[ADR 0048](../adr/0048-native-camera-validation.md). Open the Camera icon between Tailscale and Bluetooth or use
its current `SUPER+CTRL+<N>` position from keyboard help. Camera shifts later positions only when visible. The panel
follows PipeWire camera changes, hides IR-only sources, and is hidden when no non-IR camera is present. It does not
select a system default or periodically open devices.

Use the arrows or `j`/`k` to select a camera, then press Enter or click the row. Device paths distinguish duplicate
names. One pinned preview shows the selected name, resolution and frame rate. `m` mirrors only the displayed image,
`c` or the gear toggles driver controls, and `Esc` or `q` closes the preview. The controls show only what the driver
exposes; locked controls remain disabled. Use `r` on the focused row or its reset action for the driver default.
`Shift+R` or **Reset all** opens inline confirmation before resetting all controls.

The [owned helper](../../capabilities/system/camera/sources.md) keeps non-default values privately under
`${XDG_STATE_HOME:-$HOME/.local/state}/mirroros/camera/`, keyed by a stable `/dev/v4l/by-id` capture alias. A camera
without a usable alias can still preview but cannot reliably keep saved controls. The shell attempts restoration at
startup or rediscovery, and the preview attempts it once live video arrives. The helper verifies writes by readback;
a failed preview restore warns without stopping capture or replacing saved state. Immediate readback does not
promise that values survive USB resume, reconnect or another application taking over capture. Chrome camera policy
and selection remain unchanged; verify the image in the app that will use the camera.

### Camera validation

- Use an installed native MirrorOS session for hardware checks. Record the exact sample and transport, verify the
  camera list, preview and display-only mirroring, check controls immediately and after reconnect, and test browser
  handoff separately. For idle suspend, close the panel, preview and other capture clients and compare physical USB
  runtime-PM counters without opening the video device during the observation.
- Native Logitech C920 (`046d:08e5`): installed preview was fluid at 1920×1080 at about 30 fps. With capture clients
  closed, a 65-second physical idle check added no active time. The checkout candidate reapplied saved manual
  4500 K when live frames arrived and held it over the observed 12 seconds; controlled failures showed warnings.
  The sample later lost the saved value after reconnect and runtime resume, and changed to automatic white balance
  on Chrome handoff. This does not establish that Chrome wrote the control.
- Keep existing reference-VM configure convergence and shell integration separate from USB diagnostics. The integrated
  RGB/IR sample (`04f2:b6cb`) was checked via passthrough: IR was filtered, RGB preview worked and hardware controls
  visibly affected Chrome WebRTC. RGB and IR shared by-id aliases, so RGB persistence was not qualified. The C920
  showed video artifacts under passthrough; the guest reported suspension while the physical USB device stayed
  active. Physical idle under passthrough did not pass.
- The maintainer accepted these limitations for Story 4.9 under ADR 0048. The local record is
  `evidence/story-4-9/camera-checkpoint.md`; no C920s or platform qualification is implied. On the Framework
  Laptop 13 Pro the maintainer used the camera without problems on 2026-12-24 (F1, exploratory); its qualification is
  pending, and clean reference-VM installation is carried to the Story 4.8 closure.

## Fingerprint

Fingerprint authentication applies to `sudo` and to polkit prompts shown by the shell-hosted agent
([ADR 0030](../adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)) and to the screen lock through patched
hyprlock's native fprintd client ([ADR 0031](../adr/0031-patched-hyprlock-native-fingerprint.md)). SDDM keeps
password-only authentication. Only USB readers are detected; platform readers and `libfprint-git` are out of scope.

- **Enrollment.** With a detected reader, the session menu shows Setup › Security › Fingerprint, and the first
  graphical login of a user without prints sends one critical notification whose "Set up" action opens the same
  command. Both run `/usr/share/mirroros/hardware/fingerprint-setup` in Foot as the session user: it enrolls the
  right index finger and verifies it. fprintd asks polkit for authorization, so the agent dialog may appear. The
  command never runs `pacman`, `sudo` or `systemctl` and never writes `/etc`. The invitation marker is
  `${XDG_STATE_HOME:-$HOME/.local/state}/mirroros/fingerprint-invited`; once it exists the invitation disables its
  user unit. Remove the marker and rerun configure to re-enable it for the next login. Without a notification
  server the invitation writes no marker and tries again at the next login.
- **Re-enrollment and deletion.** When prints exist the command offers `[r]` enroll again, `[d]` delete or `[q]`
  quit. After deletion both stacks prompt for the password only; the lock must show no fingerprint line and keep
  password unlock available. Plan 02-39 validated no-reader behavior on `2.2`; no-prints/re-enrollment hardware
  evidence is carried forward from `2.1` by maintainer decision, not revalidated on `2.2`.
- **Use.** With a print, `sudo` and polkit prompts first wait for the finger; a wrong finger or the `pam_fprintd`
  timeout falls back to the password. Cancel returns 126 from `pkexec` and stops `sudo`. Without prints or a reader,
  `pam_fprintd` returns at once and the password prompt appears as before.
- **Screen lock.** Native fingerprint is enabled on every target, in parallel with the password field, without a
  lock-time reader probe. A fingerprint glyph and the native prompt appear below the field in the theme foreground;
  the line is empty whenever `$FPRINTPROMPT` is empty. The field keeps `Enter Password`, and the failure text shows
  PAM or fingerprint errors. Passwords use the unchanged packaged `hyprlock` PAM service; PAM starts only on the
  first submitted input, so fingerprint-only unlocks do not start an aborted password attempt. Too many fingerprint
  failures, an unknown error, a reader disconnect or a failed verification restart clear the line and disable
  fingerprint for that lock; the password remains available. No fprintd resume hook or service mitigation ships.
- **Closed lid.** `lid-closed` reports a closed lid from ACPI, or from logind's `LidClosed` within 2 seconds when no
  ACPI lid exists; PAM then skips `pam_fprintd` and asks for the password directly, and the dialog shows no
  fingerprint mode. A probe error counts as an open lid. Each authentication with an open or absent lid logs
  `pam_exec(...): /usr/share/mirroros/hardware/lid-closed failed: exit code 1`; this is expected gate noise.
- **Remote use.** `sudo` over direct SSH asks for the password, because `pam_fprintd` skips remote logins. Inside tmux
  the `tmux-remote` gate does the same when the last client used in that tmux session came from a remote login
  ([ADR 0056](../adr/0056-remote-tmux-gate-for-sudo-fingerprint.md)). Otherwise it logs an expected
  `tmux-remote failed: exit code 1` and fingerprint works as usual. A tmux inside another tmux, a non-default
  tmux socket, other multiplexers and `pkexec` are not covered.
- **Cancelled prompt (L-1) and contention.** After Escape, `polkit-agent-helper-1` keeps the reader claimed until
  the 30-second `pam_fprintd` timeout; `sudo` or `pkexec` in that window fall back to the password. This upstream
  behavior is fail-safe and was accepted without changing the timeout. The lock retries a busy reader for about
  35 seconds, with backoff from 250 ms to 2 seconds; password unlock remains available while another client owns it.
  While busy, no fingerprint line is shown and another client's status or finger-presence signals must not affect
  the locker. Only a successful own Claim and verification can restore fingerprint availability. Patch 0005 enforces
  that boundary after the first plan 02-39 contention run found a cross-client match unlocking the initial candidate;
  the corrected `2.2` candidate passed both attended contention cases with password fallback and own-reader recovery.
  **RISK-002:** a touch intended to unlock may instead authorize a pending polkit or sudo request hidden under the
  lock. Retrying and ignoring unowned signals do not mitigate that hidden authorization. No pending-request
  cancellation or global locker exclusivity ships. The maintainer explicitly accepted this residual risk at the
  plan 02-39 checkpoint on 2026-11-16 after corrected-candidate contention tests and discussion of alternatives.
- **Lockout.** Stock Arch `system-auth` (`pam_faillock`, `deny=3`, 600 s) counts every non-successful attempt,
  including a cancelled prompt and a request ended by a shell restart. The dialog shows the lockout message; the
  user can clear it with `faillock --reset` or wait.
- **`sudo` updates.** `/etc/pam.d/sudo` is a managed file. After a `sudo` update, review any
  `/etc/pam.d/sudo.pacnew` as described in the [fingerprint sources](../../capabilities/system/fingerprint/sources.md);
  until the recorded packaged hash is updated, configure keeps the managed file. A local edit makes configure fail
  with outcome `4` (see the [configure procedure](configure.md)).
- **Lock package updates.** Arch updates do not automatically update `hyprlock-mirroros`. Review the current Arch
  recipe from the reference VM or Arch repositories, bump `pkgver` and the source checksum in
  [`hyprlock/PKGBUILD`](../../capabilities/desktop/lock/hyprlock/PKGBUILD), adjust `pkgrel` and patch checksums as
  needed, and confirm patches 0001–0007 still apply cleanly. Record the source and version in the
  [lock sources](../../capabilities/desktop/lock/sources.md). Rerun the minimal ADR 0031 gates: reference-VM build
  and package inspection, mechanism/lock/theme contracts, the isolated provider-state suite with its verified source
  archive and g++, and shell syntax checks, two configure runs with unchanged
  PAM hashes, no-reader VM behavior, and the attended T14s fingerprint/password, quick-relock, exhausted-attempt,
  no-prints, five resume-cycle, contention and polkit/sudo checks. A patch that no longer applies or a blocking gate
  failure requires reconsideration under ADR 0031, not silently dropping a patch or adding a resume hook. The
  validation matrix records plan 02-39 results and its explicit historical-hardware-evidence exception; that exception
  does not waive these gates for future recipe updates.
- **Agent check.** After a new login run `/usr/share/mirroros/polkit/polkit-check` as the session user: it exits 0
  when `mirroros-shell.service` is active and no listed competing agent runs. Registration itself is shown by an
  attended prompt such as `pkexec true`. Without a running shell there is no agent and polkit requests fail closed.

## Ferris mode

Ferris mode runs the Ferris Sweep layout on the built-in i8042 keyboard through Kanata
([ADR 0033](../adr/0033-session-bound-keyboard-remapping-with-kanata.md)). It is available only when
`/dev/input/by-path/platform-i8042-serio-0-event-kbd` exists; elsewhere it is absent from the cycle and nothing fails.

- **Selection.** `SUPER+I`, `SUPER+SHIFT+I` and a click on the bar's layout indicator run
  `/usr/share/mirroros/keyboard/keyboard-mode next` or `prev`, cycling the configured native layouts followed by
  Ferris (US). Entering Ferris selects `us` on every keyboard and starts `mirroros-kanata@<session>.service`; leaving
  it stops the instance and selects the adjacent native layout. The indicator shows only the Ferris glyph in Ferris.
  External keyboards keep the native layout. `keyboard-mode status` prints `ferris`, `native` or `unavailable`.
- **Remembered mode.** An explicit selection writes or removes
  `${XDG_STATE_HOME:-~/.local/state}/mirroros/keyboard/ferris`; `mirroros-keyboard-mode.service` re-applies Ferris at
  the next graphical login only when that marker exists. Locking and the emergency chord never change it.
- **Lock.** `lock-screen` stops the instance without waiting before hyprlock (prototype: 58–69 ms added before the
  lock) and restarts it after unlock only if it was active. Kanata needs about 2.6 s to grab the keyboard again, so
  the first keys after unlocking are native. A failure never prevents locking.
- **Native outside the session.** The instance is never enabled at boot and is bound to the selecting session's
  scope: boot, the greeter, SSH and logout are native, and ending the whole session stops it.
- **VT caveat (RISK-001).** Switching to a VT while the graphical session stays open keeps Kanata active, so a TTY
  login on that console types with the Ferris map.
- **Compositor-only crash.** If only Hyprland dies, the `start-hyprland` watchdog relaunches it in safe mode inside
  the same session; Kanata stays active without the MirrorOS bindings or bar.

Recovery:

1. Press Left Ctrl+Space+Escape on the built-in keyboard. Kanata exits, native input returns and the instance stays
   stopped; the marker is unchanged, so Ferris returns at the next login.
2. From an external keyboard in the session, run `keyboard-mode next` (or `SUPER+I`) until a native layout is
   selected; this also removes the marker.
3. From a TTY or SSH, where the polkit rule does not apply, stop it with
   `sudo systemctl stop 'mirroros-kanata@*.service'`.
4. To keep the next logins native without the session, remove the marker:
   `rm -f ~/.local/state/mirroros/keyboard/ferris`.

## Evidence-driven tuning decisions

The exploration gate approved only the A2DP reconnect preference, with Omarchy 4.0.6 (MIT) provenance and notice
in the audio step. Profile-memory behavior and hardware chords also cite Omarchy 4.0.6 in their governing sources.
No upstream copy belongs under vendor/archiso-releng.

- `wifi.powersave`: disabling it reduced exploratory idle RTT from about 21 to 5 ms, but did not remove the
  mt7921e hibernate restore error. TODO-005 was explicitly deferred: evidence only, no global NetworkManager
  setting, policy/profile change or delivery route adopted. Global policy awaits Framework battery evidence;
  a new T14s-specific delivery mechanism needs separate governance outside this plan.
- No ASUS keyboard-backlight hook: irrelevant hardware and no delivered keyboard-backlight keysym.
- No global USB autosuspend change and no targeted btusb setting: no supporting peripheral symptom was observed.
- Lock timing passed exploration, so no `InhibitDelayMaxSec` or immediate lid-close lock was added. Any later
  failure requires maintainer review before crossing the plan's lock boundary.
- CPU power (2027-01-01, `power-profiles-daemon 0.30-2`, `linux 7.3.11.arch1-2`): PPD keeps its default
  `battery_aware=true`, with no panel switch and no extra CPU tool. These were short exploratory runs.
  - **T14s:** BIOS 1.53 leaves CPPC disabled, so the driver is `acpi-cpufreq`, without EPP. PPD changes only
    `platform_profile`, and `battery_aware` has no effect. `openssl speed` (SHA-256) with 16 threads for 40 s:

    | Power source | Profile | Throughput | Chip power |
    | --- | --- | --- | --- |
    | Battery | `power-saver` | 18.4 and 18.5 GB/s | 10.5 and 10.6 W |
    | Battery | `balanced` | 20.8 and 20.9 GB/s | 15.4 and 15.3 W |
    | AC | `power-saver` | 18.1 GB/s | 10.7 W |
    | AC | `balanced` | 20.7 GB/s | 14.6 W |
    | AC | `performance` | 22.2 GB/s | 18.6 W |

    With one thread, the profiles performed the same on each power source. An earlier battery run measured 14.7 W in
    `power-saver`; it was not reproduced and its cause is not known. That run also gave the only `performance` result on
    battery: 22.4 GB/s at 18.6 W.
  - **Framework:** the driver is `amd-pstate-epp`. In `balanced` on battery, `battery_aware=false` changes EPP from
    `balance_power` to `balance_performance` without changing the profile. In two alternating runs of 150 short tasks,
    the median stayed at about 17 ms and the 95th percentile fell from about 28.5 to 22.5 ms, with no clear difference
    in battery power. Longer loads and everyday use were not measured.
  - Review this if `balanced` feels slow on the Framework on battery, or if a BIOS update enables CPPC on the T14s.

## Supervised delivery, diagnostics and rollback

Before touching an installed T14s, obtain approval for consequential operations, take a Snapper root snapshot
on a Snapper-managed installation, and back up the user configuration/state that will be touched separately.
A root snapshot does not replace a home backup. Keep both private and record only non-sensitive identifiers.
Do not assume exploration snapshot numbers exist on another machine.

Transfer a checksummed Git bundle of a clean candidate over SSH, verify it, and extract it into the candidate
checkout. Record its commit and verify that checkout succeeded before configuring. Plan 02-28 observed that running
configure as root left `.git/index` root-owned, preventing a later user checkout; configure then re-applied the old
candidate. Use a fresh verified checkout for the next candidate rather than assuming the switch succeeded; this finding
was not fixed in configure. Run `sudo operations/configure` there, not `/usr/local/bin/mirroros-configure`,
which is pinned to the installed ISO's code snapshot. No agent is installed on the T14s or reference VM.
Newly delivered Hyprland binding files are not picked up automatically by the running compositor: use a new login
or, only with explicit authorization, `hyprctl reload`. Restart the shell service separately after publication
(TODO-018), as described in the [desktop shell procedure](desktop-shell.md#session-delivery-and-lifecycle).
A changed unit in `/etc/systemd/user` applies to a running session only after `systemctl --user daemon-reload` or
a new boot; plan 02-29 observed the old Bluetooth agent stop settings until the maintainer-approved reload.
After the maintainer-approved re-login/reboot, perform the physical checks and a second no-change configure run.
Clean VM installation must independently exercise installer target context and installed running context.

Useful local diagnostics (inspect privately; do not export raw device/profile/journal dumps):

- Configure's named failed step, outcome and `/var/log/mirroros/configure/<run-id>/configure-run.tsv` and log.
  A later step marked `not_run` is not ready. Tracked-file conflicts require preserving the edited file before
  deliberately restoring the owned destination and rerunning.
- `systemctl status bluetooth.service power-profiles-daemon.service`; user status for pipewire, pipewire-pulse,
  wireplumber and mirroros-power-watch; `wpctl status` for audio. User services require a user session.
- `busctl --system get-property org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager HandlePowerKey`
  must report `ignore` after running configure; inspect administrator overrides if it does not. Never restart logind.
- UPower battery properties, `/sys/class/backlight`, and PPD's `Profiles`/`ActiveProfile` properties; test writes
  from the active graphical seat, not a plain SSH session. The exploration SSH brightness/polkit denial was not
  evidence of a failed seat-session provider.
- Hyprland binding registry/help and local monitor state; pass only `XDG_RUNTIME_DIR`, `WAYLAND_DISPLAY` and
  `HYPRLAND_INSTANCE_SIGNATURE` from the actual session for authorized graphical commands. Do not dump the
  session environment. Do not issue a compositor reload as an incidental diagnostic.
- After a supervised suspend/hibernate, reconnect and privately inspect the boot journal for lock-before-sleep,
  same-boot resume and mt7921e errors. Reconnection alone does not establish resume correctness or a safe lock.
- VPN plugin registration and offline recognition can be checked without a corporate profile; actual
  authentication, DNS and route acceptance must not enter configure logs.

If rollback is needed, stop applying changes and preserve sanitized failure evidence. From independent rescue
media, inspect the pre-change Snapper snapshot and restore `@` from it only after explicit confirmation. The kernel
and initramfs on the ESP are not part of the snapshot, so the initramfs may need to be regenerated.
For non-Snapper storage, use the external backup/rescue path instead of assuming snapshot rollback is available.
Restore the separately backed-up user files as that user after reviewing exactly what will be overwritten.
Review package/file/unit state and reboot or re-login under supervision; never restart logind to recover a session.
Do not delete paired devices, private VPN profiles or personal configuration as an automatic recovery action.

Raw evidence remains in ignored `evidence/`, including VM results under `evidence/reference-vm/`. Retain only
allowlisted summaries with date, commit and result. Redact SSIDs, MACs, VPN servers, certificates, credentials,
serials and internal addresses before collection; scan selected evidence with Gitleaks on the host. Do not commit
generated output. T14s-specific findings belong in its [target notes](../../targets/thinkpad-t14s-gen1-amd/README.md)
and local TODO-582784b9 without resolving the open Wi-Fi/fingerprint findings or changing the todo's existing
closed status. Plan 02-25 Task 8 finalized the matrix after the two acceptance checkpoints.
