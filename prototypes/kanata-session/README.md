# Kanata session-bound privilege prototype

## Status

Executed by plan 02-44 Phase A (track 6); the gate was approved on 2026-11-22 and
[ADR 0033](../../docs/adr/0033-session-bound-keyboard-remapping-with-kanata.md) is Accepted. The prototype was removed
from the T14s the same day. Not a MirrorOS product component: configure does not deliver it and production code never
sources it.

## Question

On the T14s, under uwsm, does the session-bound privilege model of ADR 0033 hold?

1. Does `mirroros-kanata@<session>.service` stop on logout and on compositor session crash, leaving the greeter
   native (RISK-002)?
2. Does the rule authorize start and stop without a prompt for callers started through
   `hyprctl dispatch 'hl.dsp.exec_cmd("...")'` (SUPER+I and bar path) and from a `systemd-run --user` app-slice unit
   (hypridle and `lock-screen` path), also with a concurrent SSH session, by checking the requested session through
   `loginctl` inside polkitd, and how long does that check take (RISK-005, DEC-018)? Are all other requests left
   unauthorized (RISK-003)?
3. Do the udev grants reach `/dev/uinput` and the built-in keyboard node through the package-equivalent operations
   (`uinput` load, then the Arch systemd pacman hook operations), without a reboot or an extra `udevadm trigger`, and
   do they hold after a reboot (DEC-015, DEC-017)?
4. How long does stopping the instance with `--no-block` add before the hyprlock surface (DEC-007)?
5. What happens on a VT switch with the session open, and does the emergency chord leave the instance stopped
   (RISK-001, DEC-008)?

## Scenario

- ThinkPad T14s Gen 1 AMD running MirrorOS with uwsm and Hyprland; access per `.agents/lab-access.md`.
- Trial inputs on the T14s, not committed: Kanata 1.12.0 (tag `v1.12.0`, commit
  `02242ef761ef43b860eac30067ce86904be7d466`) at `~/code/kanata/.kanata-build/target/release/kanata` and the accepted
  trial map `~/code/kanata/.kanata-build/staging/t14s-ferris.kbd`. The private `typing-trace.*.log` is never read,
  copied or collected.

## Design

The files mirror the ADR 0033 product design, installed under `/etc` and `/usr/local` instead of package paths:

| File | Installed as | Purpose |
| --- | --- | --- |
| `mirroros-kanata.sysusers` | `/etc/sysusers.d/mirroros-kanata.conf` | Dedicated system user and group. |
| `60-mirroros-kanata.rules` | `/etc/udev/rules.d/60-mirroros-kanata.rules` | Group `0660` on the `platform-i8042-serio-0` event node and `/dev/uinput` (`static_node=uinput`). |
| `mirroros-kanata@.service` | `/etc/systemd/system/mirroros-kanata@.service` | Session-bound, hardened template unit without `[Install]`. |
| `mirroros-kanata.modules-load` | `/etc/modules-load.d/mirroros-kanata.conf` | Loads `uinput` at boot (DEC-017). |
| `50-mirroros-kanata.polkit.rules` | `/etc/polkit-1/rules.d/50-mirroros-kanata.rules` | `start`/`stop` of an instance whose session `loginctl` reports as the subject user's active, local `wayland` user session on `seat0`, for local, active subjects (DEC-018); logs every systemd unit request and the session check. |
| `keyboard-mode` | `/usr/local/share/mirroros-proto/keyboard-mode` | `start`, `stop [--no-block]`, `status`; resolves the session from logind and logs it with tag `mirroros-kanata-proto`. |
| `install`, `uninstall` | run from the copied track | Root-only; add or remove exactly these files plus the trial binary and map copied root-owned to `/usr/local/share/mirroros-proto/`. |
| `probe` | run from the copied track | Unprivileged evidence collector. |
| `polkit-debug` | run from the copied track | Root-only; `on` adds a runtime drop-in that runs polkitd at debug level without `--no-debug`, `off` removes it; both restart polkit. |

Design notes:

- `60-persistent-input.rules` imports `ID_PATH` but sorts after `60-mirroros-kanata.rules`, so the rule imports
  `path_id` itself when `ID_PATH` is missing. The product rule must keep this or sort later.
- `install` and `uninstall` activate through `/usr/share/libalpm/scripts/systemd-hook` (`sysusers`,
  `daemon-reload-system`, `udev-reload`), the same operations the product package triggers. `udev-reload` runs
  `udevadm trigger -c change` unless `/etc/systemd/do-not-udevadm-trigger-on-update` exists; `probe` records that.
- The first run left `/dev/uinput` ungranted: `uinput` was not loaded and its kmod static node has no device for udev
  to trigger. Like the package install scriptlet (DEC-017), `install` now runs `modprobe uinput` before the hook
  operations, so `udev-reload` grants the new device; `uninstall` leaves the module loaded until the next boot.
- The first gate attempt showed that polkit attributes no session to user-manager callers (`session=null`, `active`
  and `local` true), so the rule checks the requested session through `polkit.spawn` of `loginctl` (DEC-018).
  polkitd's default `--no-debug --log-level=notice` hides `polkit.log()` output; `polkit-debug on` exposes it.
- `keyboard-mode` and `probe` call `systemctl --no-ask-password`, so an authorization can only come from the rule,
  never from the shell polkit agent.
- `uninstall` restores `/dev/uinput` to `root:root 0600` and the event node to `root:input 0660` if the grant is still
  visible, before deleting the group, so no dangling GID remains.

Nothing enables the unit, adds the user to a group or tags a device `uaccess`.

## Procedure

`<host>` is the T14s hostname verified over non-interactive SSH first. `<run>` is a UTC timestamp. Evidence is written
on the T14s under `~/mirroros-proto/evidence/<run>/` and copied to the development host's ignored
`evidence/prototypes/kanata-session/<run>/`.

1. Copy `prototypes/kanata-session/` to `~/mirroros-proto/kanata-session/` on the T14s.
2. Non-interactive SSH: `probe baseline --out ~/mirroros-proto/evidence/<run>/baseline`.
3. Named tmux window, one-shot `ssh -tt`: `sudo ~/mirroros-proto/kanata-session/install --expect-host <host>`.
4. Non-interactive SSH: `probe collect --baseline .../baseline --out .../collect` (device permissions before any
   reboot, unit security, polkit cases from SSH), then `probe journal --since <install time> --out .../journal-ssh`.
   Kanata is never started from SSH against the graphical session.
   After a reboot, run `probe collect` again into `.../collect-reboot` to check the boot path (DEC-017).
5. Gate (maintainer, in the graphical session). First, named tmux window:
   `sudo ~/mirroros-proto/kanata-session/polkit-debug on --expect-host <host>`. Hyprland 0.57 evaluates the
   `hyprctl dispatch` argument as Lua, so the SUPER+I path is `hyprctl dispatch 'hl.dsp.exec_cmd("<command>")'`.
   - `hyprctl dispatch 'hl.dsp.exec_cmd("/usr/local/share/mirroros-proto/keyboard-mode start")'` and `stop`;
   - `systemd-run --user --slice=app.slice /usr/local/share/mirroros-proto/keyboard-mode start` and `stop`;
   - both again with an SSH session open;
     `hyprctl dispatch 'hl.dsp.exec_cmd("<track>/probe polkit-cases --out .../polkit-graphical")'`;
   - typing on the built-in (Ferris) and an external keyboard (native); logout and compositor-kill cases; VT switch;
     emergency chord Left Ctrl+Space+Escape;
   - `probe lock-run --runs 5 --out .../lock` from a terminal in the session;
   - `probe journal --since <gate start> --out .../journal-gate`;
   - named tmux window: `sudo ~/mirroros-proto/kanata-session/polkit-debug off --expect-host <host>`.
6. Named tmux window: `sudo ~/mirroros-proto/kanata-session/uninstall --expect-host <host>`; then non-interactive SSH:
   `probe uninstalled --baseline .../baseline --out .../uninstalled` and remove `~/mirroros-proto/`.

## Gate checks

- The session user's groups equal the baseline; only `mirroros-kanata` holds the two devices.
- The device grants are visible right after install, without reboot or extra trigger, and again after a reboot.
- The rule authorizes the SUPER+I and `lock-screen` paths without a prompt after `loginctl` reports the graphical
  session as the user's active, local `wayland` session on `seat0`, with and without SSH; the spawn latency is
  recorded; every `probe polkit-cases` record is `PASS`; polkitd debug logging is off again.
- The instance is inactive after logout and after a compositor session crash, and the greeter is native.
- The emergency chord leaves the instance stopped.
- The lock delay is recorded for at least five runs.
- `probe uninstalled` reports no leftovers and no device difference from the baseline.

## Outcome

Gate approved by the maintainer on 2026-11-22 on the T14s (polkit 128-1, systemd 262.1-1, Hyprland 0.57 under uwsm).
Raw results: `evidence/prototypes/kanata-session/20261122T140824Z/` (first install) and
`evidence/prototypes/kanata-session/20261122T145524Z/` (DEC-017 re-check, gate and removal; `findings.txt`).

1. Session binding: on logout the instance stopped about 100 ms after the session scope ended and the greeter was
   native. Killing `start-hyprland` and Hyprland ended the session, stopped the instance and left the greeter native.
   Killing only Hyprland did not end the session: the `start-hyprland` watchdog relaunched `Hyprland --safe-mode` in
   the same session and Ferris stayed active; the maintainer accepted this as a documented caveat.
2. Authorization: the first attempt failed because polkit gives user-manager callers `session=null`; DEC-018 added
   the logind check. With it, the SUPER+I and app-slice paths started and stopped the instance without a prompt, also
   with an SSH session open; the `loginctl` spawn took 3–4 ms; every `probe polkit-cases` record passed (7 from SSH,
   6 from the graphical session).
3. Device permissions: the first install left `/dev/uinput` ungranted because `uinput` was not loaded. With the
   DEC-017 module load before the hook operations, both devices were granted after install without an extra
   `udevadm trigger`, and again after a reboot; no `uaccess` or group grant was needed.
4. Lock delay: hyprlock started 58–69 ms after `stop --no-block` in five runs, and Kanata was inactive before
   hyprlock reported the lock in every run. Kanata needs about 2.6 s to grab the device after a restart, so input is
   native briefly after unlock.
5. VT and emergency exit: a text VT login with the graphical session open received Ferris (RISK-001); the emergency
   chord exited Kanata and the instance stayed stopped (`Result=success`, no restart).

Removal: `uninstall` ran on 2026-11-22 and `probe uninstalled` found no leftover user, group, file or unit, no group
change and no device difference from the baseline other than the `uinput` module staying loaded until the next boot.
`~/mirroros-proto/` was deleted from the T14s.

The Caps Lock toggle seen during the gate comes from the trial map; the product map removes it (DEC-008).
