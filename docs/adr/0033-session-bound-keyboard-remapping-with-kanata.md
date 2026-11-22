# ADR 0033: Session-Bound Keyboard Remapping with Kanata

## Identifier and title

- **Identifier:** `0033`
- **Title:** Session-Bound Keyboard Remapping with Kanata

## Status

`Accepted`

The maintainer accepted this ADR on 2026-11-22 at the plan 02-44 Phase A gate (DEC-014), after approving the
privilege prototype evidence for the design amended by DEC-017 and DEC-018. The prototype was then removed from the
T14s. No product file under `capabilities/` changed before that approval.

## Date

`2026-11-22`

## Context and question

Story 4.1 DEC-013 left keyboard remapping as a Post-MVP candidate that enters through Story 6.5 or an ADR
([mvp-scope.md](../mvp-scope.md)). The maintainer types on a Ferris Sweep and validated, on the ThinkPad T14s, a
Kanata 1.12.0 port of that layout for the built-in keyboard: home-row modifiers, combos, NAV/FN/NUM layers,
US-layout Spanish Compose, capture and media shortcuts, cyclic Hyprland workspace navigation and a Left Alt overlap
workaround. The trial ran only in the foreground; it was never installed, enabled or validated under systemd.

Kanata must read the built-in keyboard event node and write `/dev/uinput`. Both are keystroke-reading and
key-injection capabilities that Wayland otherwise confines to the compositor through logind. The selected Ferris
state emits for the US layout, while SUPER+I currently cycles native layouts with `hyprctl switchxkblayout`, and
`lock-screen` locks in the configured layout ([ADR 0015](0015-greeter-keyboard-layout-switching.md) decision J(a)).

How can MirrorOS offer an opt-in Ferris mode for built-in keyboards on every target without letting any process
other than Kanata read the built-in keyboard or inject keys, and while boot, greeter, TTY, SSH and the lock screen
stay native?

## Constraints and decision criteria

- Only the Kanata process may read the built-in keyboard and write `/dev/uinput`; the session user joins no
  input-related group and no device is tagged `uaccess`.
- Input is native outside an explicit selection in the active graphical session: boot, greeter, TTY login, SSH,
  logout, compositor crash and the lock screen.
- No password prompt on each mode switch, no new root helper that parses arguments, and no unauthenticated control
  channel.
- `configure` has no target identity, and [ADR 0023](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
  rejected per-target assets; the capability must be general and report absence as unavailable, not as failure.
- Pinned, locked, reviewed supply chain with provenance; no AUR package.
- No new shared configure helper and no new bounded exception; existing helpers and contract tests stay unchanged.
- Privileged components stay out of the replaceable compositor provider.
- ADR 0015 lock-layout semantics and [ADR 0025](0025-shell-panels.md) stay unchanged.

## Alternatives considered

1. **Session-bound system service under a dedicated user, started through a narrow polkit rule (selected).** Only a
   different UID confines device access to Kanata; logind session binding keeps the mode inside one graphical
   session.
2. **Root system service controlled through Kanata's TCP server.** The TCP protocol is unauthenticated and bound
   only by address; any local process could change layers, act on fake keys or move the pointer (`SetMouse`). There
   is no Unix-socket option. Rejected.
3. **User service with `input`/`uinput` group membership (upstream documentation).** Grants permanent read access to
   every input device and injection to every process of the user, even outside the session; upstream itself warns
   about keylogging and injected keys. Rejected.
4. **User service with `TAG+="uaccess"` on the built-in keyboard and `/dev/uinput`.** Scoped to the active session,
   but every process of the user can still read the built-in keyboard and create virtual keyboards. This is the
   pattern criticised in ValveSoftware/steam-devices#71 as a local BadUSB and Flatpak sandbox-escape vector, and
   disabled by GNOME OS hardening guidance. Rejected.
5. **`pkexec` helper.** Without a rule it prompts on every SUPER+I; with a passwordless rule it adds a root helper
   that parses arguments. Rejected.
6. **T14s-only override.** Needs target identity in `configure` or a per-target asset, which ADR 0023 rejected.
   Rejected (DEC-003).
7. **Dedicated keyboard panel with SUPER+CTRL+I.** Adds nothing over a SUPER+I cycle for three states and would
   amend ADR 0025. Rejected (DEC-005).
8. **Install the privileged files from `apply` with a new shared helper, or a fourth bounded exception running
   `systemd-sysusers` and `udevadm` through `cfg_run`.** Widens `capabilities/lib/` or the exception list. Rejected
   in favour of shipping them in the local recipe package (DEC-015).
9. **AUR `kanata`, `kanata-bin` or `kanata-git`.** Unreviewed build input or upstream prebuilt binary. Rejected in
   favour of a local recipe (DEC-002).
10. **Activate `/dev/uinput` through `modprobe@uinput.service` pulled by the unit, or through `static_node=uinput`
    alone after a reboot.** The first races the asynchronous udev permission change against Kanata opening the
    device; the second leaves a fresh installation unusable until reboot. Rejected in favour of a `modules-load.d`
    entry plus a load in the package install scriptlet (DEC-017).
11. **Key the instance by user instead of by session.** Polkit could then match `subject.user`, but the unit loses
    `BindsTo=session-%i.scope`, so logout and compositor crash no longer return the keyboard to native without a
    custom watcher (RISK-002). Rejected (DEC-018).
12. **Accept a caller without `subject.session` when it is active and local, without checking the instance.** Any
    process of the user could bind Kanata to another session, including the greeter or another user's session.
    Rejected (DEC-018).

## Evidence

- The [technical interview log](../technical-interviews/kanata-ferris-mode_log.md) records DEC-001–DEC-018 and
  RISK-001–RISK-005; the [consolidated interview plan](../technical-interviews/kanata-ferris-mode_plan.md) records
  the resulting design, including the remembered-mode marker referenced as DEC-012.
- The local T14s trial (Kanata 1.12.0, tag `v1.12.0`, commit `02242ef761ef43b860eac30067ce86904be7d466`, built with
  `cargo build --locked --release --bin kanata`) validated the map and the physical emergency exit in the foreground
  only. Its private key-event trace is not evidence and is never read, packaged or committed.
- RISK-005 observation on the T14s (2026-11-22; polkit 128-1, systemd 262.1-1, uwsm 0.27.1-1, hyprland 0.57.0-3):
  Hyprland and hypridle run in the user manager outside `session-<id>.scope`, and only Hyprland's environment has
  `XDG_SESSION_ID`. What polkit attributes to these callers has not been observed.
- First prototype install on the T14s (2026-11-22, systemd 262.1-1): the hook operations granted the built-in
  keyboard node `root:mirroros-kanata 0660`, but `/dev/uinput` stayed `root:root 0600` because the `uinput` module
  was not loaded and its kmod static node has no device for udev to trigger. A diagnostic `modprobe uinput` created
  the device and the rule granted it immediately. DEC-017 adds the module load; the check is repeated. All seven
  polkit cases requested from SSH were denied; polkitd's notice log level hides the rule's `polkit.log()` lines.
- DEC-017 re-check on the T14s (2026-11-22): after reinstall and after a reboot, `uinput` was loaded from
  `modules-load.d` and both devices were `root:mirroros-kanata 0660`; the session user's groups were unchanged.
- First gate attempt on the T14s (2026-11-22; polkit 128-1, Hyprland 0.57 under uwsm): `keyboard-mode start`
  through `hyprctl dispatch 'hl.dsp.exec_cmd("...")'` resolved the graphical session correctly but was denied.
  With polkitd temporarily at debug level without `--no-debug`, the rule logged `session=null active=true
  local=true`: polkit attributes no session to user-manager callers, so the session match could never succeed.
  DEC-018 replaces it with a logind check of the requested instance; the gate is repeated.
- Phase A privilege prototype: [`prototypes/kanata-session/`](../../prototypes/kanata-session/README.md), raw
  results under ignored `evidence/prototypes/kanata-session/` (run `20261122T145524Z`). Gate approved by the
  maintainer on 2026-11-22 on the T14s (polkit 128-1, systemd 262.1-1, Hyprland 0.57 under uwsm):
  - session binding (RISK-002): on logout the instance stopped about 100 ms after `session-<id>.scope` ended and the
    greeter was native; when the whole compositor session was killed (`start-hyprland` and Hyprland), the scope
    ended, `BindsTo=` stopped the instance and the greeter was native. Killing only Hyprland did not end the
    session: the Hyprland 0.57 `start-hyprland` watchdog relaunched `Hyprland --safe-mode` in the same logind
    session, so the instance stayed active by design (accepted caveat);
  - polkit authorization (RISK-005, RISK-003, DEC-018): start and stop succeeded without a prompt through
    `hyprctl dispatch 'hl.dsp.exec_cmd("...")'` and from a `systemd-run --user` app-slice unit, also with a
    concurrent SSH session; polkit saw `session=null active=true local=true`; the `polkit.spawn` of `loginctl` worked
    inside the polkitd sandbox in 3–4 ms; no `manage-unit-files` request blocked the start; 7/7 denied cases from
    SSH and 6/6 from the graphical session fell through, including a stop of the SSH session's instance rejected
    by the logind check;
  - device-permission activation (DEC-015, DEC-017): with the `uinput` load before the hook operations both devices
    were `root:mirroros-kanata 0660` after install without an extra trigger, and again after a reboot through
    `modules-load.d`; the session user's groups never changed;
  - lock delay (DEC-007): over five runs hyprlock started 58–69 ms after the `stop --no-block` request, and Kanata
    was inactive 21–62 ms before hyprlock reported the session locked, so the lock surface always received native
    input. After a restart Kanata needs about 2.6 s to grab the device, so input stays native briefly after unlock;
  - VT and emergency exit (RISK-001, DEC-008): a text VT login with the graphical session open received Ferris; the
    emergency chord exited Kanata with `Result=success` and no restart, leaving the instance stopped;
  - removal: after uninstall no `mirroros-kanata` user, group, file or unit remained, the devices were back to
    `root:root 0600` and `root:input 0660`, and only the `uinput` module stayed loaded until the next boot.

## Decision

- **Product scope (DEC-001, DEC-003):** The Ferris map is MirrorOS product content derived from the accepted T14s
  trial map. Ferris mode is a general capability for every target whose built-in keyboard is the i8042 device
  (`ID_PATH=platform-i8042-serio-0`); elsewhere it is reported as unavailable. This brings the Story 4.1 DEC-013
  Post-MVP candidate forward.
- **Supply (DEC-002, DEC-015):** A reviewed local recipe package `mirroros-kanata` builds tag `v1.12.0`, commit
  `02242ef761ef43b860eac30067ce86904be7d466`, with `cargo build --locked --release --bin kanata`, default features
  and without the `cmd` feature. The package also ships the `sysusers.d` entry, the udev rule, the template unit and
  the polkit rule under system paths, activated by Arch's systemd pacman hooks and by polkitd re-reading rules. It
  also ships `/usr/lib/modules-load.d/mirroros-kanata.conf` loading `uinput` at boot, and its install scriptlet
  runs `modprobe uinput` on install and upgrade so that the following hooks grant `/dev/uinput` without a reboot
  (DEC-017).
- **Map (DEC-004, DEC-008):** FN is held on both physical Ctrl keys (`lctl`, `rctl`) in one static map for every
  target; Caps Lock is fully native; the trial's `normal` layer and Caps toggle are removed because "off" means the
  service is stopped. Kanata's physical emergency chord (Left Ctrl+Space+Escape) is kept.
- **Privilege model (DEC-006):**
  - A dedicated system user and group `mirroros-kanata` from `sysusers.d`; the session user joins no group.
  - A udev rule grants that group mode `0660` only on the built-in i8042 keyboard event node and on `/dev/uinput`
    (`static_node=uinput`). Hyprland is unaffected because it opens devices through logind.
  - A template system unit `mirroros-kanata@.service` whose instance is a logind session ID, with
    `BindsTo=session-%i.scope` and `After=session-%i.scope`, never enabled, `Restart=no`, no `--port`,
    `PrivateNetwork=yes`, `ProtectSystem=strict`, `ProtectHome=yes`, an empty `CapabilityBoundingSet`,
    `NoNewPrivileges=yes`, `DevicePolicy=closed` with `DeviceAllow` for the two devices only and
    `SystemCallFilter=@system-service`. Its configuration is root-owned under `/usr/share`.
  - A polkit rule, the first owned by MirrorOS, returns `YES` only for `start` or `stop` of
    `mirroros-kanata@<id>.service` with a numeric `<id>`, requested by a local, active subject whose
    `subject.session` is unset or equal to `<id>`, when `loginctl show-session <id>` run through `polkit.spawn`
    reports `Name` equal to `subject.user`, `Class=user`, `Type=wayland`, `Seat=seat0`, `Remote=no` and
    `Active=yes` (DEC-018). Polkit attributes no session to the user-manager processes that run Hyprland, hypridle
    and their children, so the instance is checked against logind instead. A spawn failure and every other
    request fall through to the default policy.
- **Session resolution (RISK-005):** The owned mode command asks logind for the user's active, local `wayland`
  session on `seat0` and uses that ID as the instance; it never trusts `$XDG_SESSION_ID`. It calls `systemctl`
  without `pkexec` or a prompt.
- **Selection and indicator (DEC-005, DEC-011):** No panel. SUPER+I, SUPER+SHIFT+I and the bar indicator click run
  the owned command, which cycles the configured native layouts plus "Ferris (US)" when available. Entering Ferris
  selects US on all keyboards and starts the instance; leaving it stops the instance and selects the adjacent native
  layout. Native layouts keep their text language code; Ferris shows only the `nf-linux-ferris` glyph (U+F323) with
  a tooltip naming the mode.
- **Remembered mode (DEC-009, DEC-012):** The preference is the marker
  `${XDG_STATE_HOME:-~/.local/state}/mirroros/keyboard/ferris`, written or removed atomically only on an explicit
  selection. An enable-only oneshot user unit `mirroros-keyboard-mode.service`, bound to `graphical-session.target`,
  runs `keyboard-mode restore`, which re-applies Ferris only when the marker exists and Ferris is available. Locking
  and the emergency exit never change the marker.
- **Lock, suspend and hibernate (DEC-007):** `lock-screen` stops the session instance without blocking before
  hyprlock and restarts it after unlock only if it was active; a failure never prevents locking. ADR 0015 J(a) is
  unchanged.
- **Ownership (DEC-013):** A new `system/keyboard` capability, configure step 19 after `system/vpn`, owns the recipe,
  map, privileged integration files, `keyboard-mode` and the user unit. The Hyprland provider only rebinds SUPER+I
  and SUPER+SHIFT+I, `desktop/shell` updates the `KeyboardLayout` widget, and `desktop/lock` extends `lock-screen`.

## Consequences and trade-offs

- Keystroke reading of the built-in keyboard and key injection are confined to an unprivileged UID without network,
  home access or capabilities, limited to two devices. A compromised Kanata process cannot reach the network or user
  files.
- Residual exposure: any process of the user in the active local session can start or stop remapping for that
  session, but cannot read keystrokes or inject arbitrary keys.
- The polkit rule is a new privileged surface. It is governed here and in the architecture privilege section and
  covered by automated scope tests (RISK-003). It runs `loginctl` synchronously inside polkitd on each start or
  stop request, so its correctness depends on logind's session properties and its latency adds to mode switches.
- Switching to a VT while the graphical session stays open keeps Kanata active on the console; this is documented
  and recoverable with the emergency chord (RISK-001).
- If only Hyprland crashes, the `start-hyprland` watchdog relaunches it in safe mode within the same logind session,
  which keeps Kanata active without the MirrorOS bindings or bar; the emergency chord or an external keyboard
  recovers native input. Ending the whole session stops Kanata.
- Upstream is concentrated on one maintainer, has no security policy and pulls 282 locked crates; the pin, the
  locked build, the review and the confinement are the mitigations (RISK-004). Configure gains a Rust build and a
  crate download, like the existing local recipes.
- Locking stops Kanata, so the lock screen always receives native input; the measured delay before hyprlock starts
  is 58–69 ms. After unlock, Ferris returns about 2.6 s after the restart request, once Kanata grabs the device.

## Replacement or reversal boundary

- A failed Phase A check (session binding, polkit authorization of the graphical session, device-permission activation
  without a reboot through the package operations, or an unacceptable lock delay) stops plan 02-44 and requires a
  new decision before acceptance.
- Any need for `uaccess`, input-related group membership, a TCP control channel, a `pkexec` helper or the `cmd`
  feature requires a superseding ADR.
- Replacing Kanata with another remapper changes only the recipe, map and unit `ExecStart` within the same privilege
  model; widening that model requires a new ADR.

## Required validation

- Before acceptance: the Phase A prototype evidence above, reviewed and approved by the maintainer; the prototype is
  then removed from the T14s.
- After acceptance: focused tests for the map invariants, unit hardening, recipe pin, `keyboard-mode` behaviour and
  every allowed and denied polkit case; reference-VM and T14s validation of the cycle, indicator, lock, logout to a
  native greeter, marker restore, emergency chord and `systemd-analyze security`.

## References

- [Technical interview log](../technical-interviews/kanata-ferris-mode_log.md)
- [Consolidated interview plan](../technical-interviews/kanata-ferris-mode_plan.md)
- [Prototype track 6](../../prototypes/README.md#track-register)
- [Architecture privilege model](../architecture.md#authentication--security)
- [Ferris mode procedure](../procedures/hardware.md#ferris-mode)
- [Keyboard remapping sources](../../capabilities/system/keyboard/sources.md)
- [ADR 0015: Greeter Keyboard Layout Switching](0015-greeter-keyboard-layout-switching.md)
- [ADR 0023: Recognized Unqualified Targets and Target Hibernate Mode](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
- [ADR 0025: Shell Panels](0025-shell-panels.md)
- [Kanata](https://github.com/jtroo/kanata), tag `v1.12.0`; upstream discussion jtroo/kanata#130
- ValveSoftware/steam-devices#71

## Superseded by

None.
