# Consolidated Plan: Kanata Ferris mode for built-in keyboards

## Scope and source
MirrorOS adopts the Ferris Sweep layout port validated on the T14s as product content. The accepted trial map
`t14s-ferris.kbd` (Kanata 1.12.0, foreground use only) is the starting point; the private key-event trace and trial
variants are not product inputs, and the trace on the T14s should be deleted by the maintainer once useful inputs are
kept. [DEC-001, TODO-003]

Ferris mode is a general capability rather than a T14s adjustment, because `configure` has no target identity and
ADR 0023 rejected per-target assets. It applies to every target whose built-in keyboard is the i8042 device
(`ID_PATH=platform-i8042-serio-0`), including the Framework and the reference VM; elsewhere Ferris mode is reported as
unavailable rather than failed. This brings forward the Post-MVP candidate of Story 4.1 DEC-013 and therefore needs a
new ADR, which also updates the architecture's privilege section; ADR 0025 is untouched. [DEC-003, DEC-010]

## Binary supply
Kanata is not in the official repositories. A reviewed local recipe builds the official tag `v1.12.0`
(`02242ef761ef43b860eac30067ce86904be7d466`) with `cargo build --locked --release --bin kanata`, without the `cmd`
feature, following the Strata and Sesh recipe pattern; AUR packages are rejected. Upstream is active but concentrated
on one maintainer, has no security policy and pulls 282 locked crates; the pinned, locked, reviewed build and the
service confinement are the mitigations. [DEC-002, RISK-004]

## Layout map
The product map keeps the trial's Ferris behaviour but holds FN on both physical Ctrl keys with one static map for
every target; an absent right Ctrl simply never fires, and key-presence detection is rejected as unreliable. Caps Lock
is fully native and no longer toggles modes, and the trial's `normal` layer and Caps toggle disappear because "off" now
means the service is stopped. Kanata's physical emergency chord (Left Ctrl+Space+Escape) stays. [DEC-004, DEC-008]

## Privilege and service model
Kanata runs as a session-bound system service so that only the Kanata process can read the built-in keyboard and
inject keys. A dedicated `mirroros-kanata` system user from `sysusers.d` receives, through a udev rule, access to only
the built-in keyboard event node and `/dev/uinput`; the session user joins no group. The template unit
`mirroros-kanata@.service` takes the logind session ID as its instance, binds to `session-%i.scope`, is never enabled
at boot, uses `Restart=no`, exposes no TCP port, and is hardened with a private network, a read-only system, no home
access, no capabilities, `NoNewPrivileges`, a closed device policy limited to the two devices, and a system-call
filter. Its configuration is root-owned under `/usr/share`. [DEC-006]

A polkit rule, the first owned by MirrorOS, allows only `start` and `stop` of an instance whose session logind reports
as the caller's own active, local `wayland` user session on `seat0`, for a local, active caller; every other request
falls through. The owned mode command uses plain `systemctl` against
`mirroros-kanata@<session>.service`, with no `pkexec` and no prompt. Because uwsm runs Hyprland, hypridle and their
children in the user manager rather than the session scope, and hypridle lacks `XDG_SESSION_ID`, the command resolves
`<session>` from logind as the user's active, local `wayland` session on `seat0` instead of trusting the environment.
The prototype showed that polkit attributes no session to these user-manager callers (`session=null`, `active` and
`local` true), so the rule cannot compare the instance with the caller's session; it instead runs `loginctl
show-session <id>` through `polkit.spawn` and checks the owner, class, type, seat, remoteness and activity of the
requested session. [DEC-006, RISK-005, DEC-018] Root plus TCP, user services with
`input`/`uinput` groups or `uaccess`, and a `pkexec` helper were rejected because they expose keystroke reading or
injection to other processes or add privileged code. The remaining exposure is that a process of the user can toggle
remapping for its own session. The rule needs automated scope tests, and session binding on logout and crash must be
proven in the prototype; a VT switch with the session still open keeps Kanata active on the console, which is
documented and recoverable with the emergency chord. [DEC-006, RISK-001, RISK-002, RISK-003]

## Mode selection and indicator
There is no keyboard panel. An owned command bound to SUPER+I and SUPER+SHIFT+I, and to the bar indicator click,
cycles through the native layouts in their configured order plus a "Ferris (US)" state shown only when available.
Entering Ferris switches all keyboards to US and starts the session instance; leaving it stops the instance and
selects the next native layout, so the US/ES mismatch does not arise. The bar widget's handling of the Kanata virtual
keyboard must be verified. [DEC-005]

The indicator keeps the text language code for native layouts and shows only the monochrome Nerd Font glyph
`nf-linux-ferris` (U+F323), Ferris the Rust crab, in Ferris mode, with a tooltip naming the mode. It reuses the bar's
existing JetBrainsMono Nerd Font, so it follows the theme and adds no SVG or asset; the color crab emoji and
per-language flag-like icons were rejected. The glyph's presence is confirmed on the reference VM and recorded in the
shell `sources.md`. [DEC-011]

The selected mode is remembered and re-applied when the next graphical session starts; boot, the greeter and TTY logins
stay native regardless. Only whether Ferris was active is remembered, so native sessions still start in the configured
layout under ADR 0015. The preference is the marker `${XDG_STATE_HOME:-~/.local/state}/mirroros/keyboard/ferris`,
created or removed atomically only by the mode command on an explicit selection. An enable-only oneshot user unit,
`mirroros-keyboard-mode.service`, bound to `graphical-session.target` like the fingerprint invitation, runs
`keyboard-mode restore`, which selects US and starts the session instance when the marker exists and Ferris is
available, and otherwise does nothing without failing. The lock path and the emergency exit leave the marker untouched:
after an emergency exit the instance stays stopped and the indicator shows the native layout for that session, and the
preference applies again next session. [DEC-009, DEC-012, DEC-008]

## Lock, suspend and hibernate
`lock-screen` already locks in the configured layout and restores the previous one afterwards (ADR 0015 J(a)); suspend
and hibernate reach it through `loginctl lock-session`. It will also stop the session's Kanata instance without blocking
before hyprlock and restart it after unlocking only if it was active, so the lock screen is always native. The added
lock delay is expected to be negligible and is measured in the prototype. [DEC-007]

## Ownership and configure order
A new `system/keyboard` capability owns everything privileged or Kanata-specific: the local recipe, the Ferris map,
the `sysusers.d` entry, the udev rule, the hardened template unit, the polkit rule, the Bash `keyboard-mode` command
(cycle, restore, status), `mirroros-keyboard-mode.service` and its `sources.md`. It runs as configure step 19, after
`system/vpn` and before the Hyprland provider, keeping system steps ahead of their bindings. The Hyprland provider only
rebinds SUPER+I and SUPER+SHIFT+I to `keyboard-mode`, `desktop/shell` updates the `KeyboardLayout` widget, and
`desktop/lock` extends `lock-screen`; no declaration is copied between owners, and the replaceable compositor provider
holds no privileged component. [DEC-013]

## Plan structure
The work is one plan, 02-44, split into two phases by a blocking checkpoint. Phase A writes the ADR as `Proposed` and
temporarily installs only the privilege model on the T14s by hand, outside configure and with sudo in a tmux window,
to measure session binding, polkit session attribution and the lock delay; evidence stays local and the prototype is
removed afterwards. The maintainer then reviews the evidence: a pass accepts the ADR and opens Phase B, a failure stops
the plan and returns to the interview. Phase B implements the capability, the owner changes, tests, documentation,
architecture and provenance, and validates on the reference VM and the T14s. Its task details may move if the
prototype yields a new decision. [DEC-014, RISK-002, RISK-005, DEC-007]

## Packaging and activation
The `mirroros-kanata` local recipe package carries the binary and all privileged integration files (`sysusers.d`,
udev rule, template unit, polkit rule), so Arch's systemd pacman hooks and polkitd activate them without new helpers or
exceptions; their sources remain under `capabilities/system/keyboard/`. `apply` installs only the map, `keyboard-mode`
and the user unit with existing helpers. The prototype showed that the hooks grant the built-in keyboard node but not
`/dev/uinput`, because the `uinput` module is not loaded. The package therefore also ships a `modules-load.d` entry
for `uinput` and loads the module in its install scriptlet, before the sysusers and udev-reload hooks apply the grant;
the device check is repeated, including after a reboot. [DEC-015, DEC-017, DEC-013]

## Execution constraints
Tasks run only the tests that cover the files they change, never unaffected full suites. Lab access and sudo follow
`.agents/lab-access.md`. [DEC-016]
