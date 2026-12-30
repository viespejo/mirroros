# Power sources and ownership

## Packages and interfaces

`upower`, `power-profiles-daemon`, `brightnessctl` and `libnotify` are official Arch `extra` packages; configure
records resolved versions in `packages.tsv`. Fingerprint still uses libnotify's `notify-send --wait`. D-Bus tools are
provided by the base systemd installation. PPD is driven over `net.hadess.PowerProfiles` with `busctl`, avoiding
powerprofilesctl's optional Python dependency. UPower owns power-source and battery state. Brightnessctl controls
a display backlight from the active seat; it never selects keyboard LEDs.

## MirrorOS delivery

`brightness`, `power-profile` and `power-watch` are independently written Bash commands delivered to
`/usr/share/mirroros/hardware/`. Invalid argv returns 2, unavailable providers return 4. Brightness calls the
existing measured-source OSD. OSD failure is reported without concealing a successful hardware action. The profile
command validates exposed profiles and atomically remembers explicit selections in the user's
`$XDG_STATE_HOME/mirroros/power-profiles/{ac,battery}` (default: `$HOME/.local/state`). AC defaults to performance
if exposed, otherwise balanced; battery defaults to balanced. Remembered unavailable profiles are reported rather
than silently overwritten. No private profile state is touched by privileged configure.

`brightness` also accepts an absolute `N%` (1..100) and a leading `--no-osd`, which suppresses every OSD call; the
display panel uses both so slider drags do not flood the OSD (plan 02-27).

`battery-status` is a read-only command for the power panel. It selects the first UPower `battery_` device marked
`power supply: yes` (peripherals are ignored) and prints tab-separated, untranslated values: `percentage`
(integer), `state` (UPower state, or `holding` when AC is online and a charge-end threshold holds the battery below
full), `rate` (W, unsigned, preferring the instantaneous sysfs `power_now` or `current_now`×`voltage_now`), `size`
(full energy, Wh), `cycles`, `threshold` (`end` or `start-end`, from the battery's
`charge_control_{start,end}_threshold`, falling back to UPower only when the battery exposes none) and `time` (minutes to empty, or to the charge limit while charging).
UPower is read in the C locale, since a decimal-comma `LC_NUMERIC` would otherwise drop `size` and `time`.
Keys without a reading are omitted rather than fabricated. No system battery or inaccessible UPower exits 4.

The watcher applies autodetect at login and queries UPower on monitor events. Following the reviewed Quattro
`bin/omarchy-battery-low` behavior, it sends one normal-urgency, 30-second notification per at-or-below-10%
discharging episode through the internal MirrorOS sender. It uses the `󱐋` glyph, the `battery-caution` theme
icon and the default `mirroros-action` identity to bypass Do Not Disturb. A failed or unavailable sender is
retried on the next refresh; a successful warning rearms only after leaving the low-discharge state. The
battery's own `Discharging` state decides, not `OnBattery`: on 2026-12-29 UPower on the Framework 13 Pro kept reporting AC
after the charger was unplugged. Profile autodetect still follows `OnBattery`. Absent batteries are
reported unavailable. UPower monitor failure reaches systemd's restart policy. The user service is enabled for
`graphical-session.target`, never started by configure. PPD is system-enabled and started only if inactive.

`60-mirroros-power-key.conf` owns only `HandlePowerKey=ignore`. Its tracked-file delivery triggers a logind
**reload**, never restart, only when changed in that step. Running postconditions check the effective D-Bus value
and PPD profiles; target postconditions check delivered files and unit links. Neither shell nor desktop nor
hypridle is started, restarted or reloaded. Lid suspend and lock behavior remain owned by existing logind/hypridle.

`60-mirroros-pm-async.conf` is an independently written `tmpfiles.d` entry that sets `/sys/power/pm_async` to `0`. It is
delivered only to a machine that matches a target declaring `pm_async` in `configure.json`, currently none
([ADR 0055](../../../docs/adr/0055-per-target-configure-settings.md)). The asset stays because the same code withdraws the
file from the Framework, where it partially mitigated unreliable hibernation: it neither fixes the driver nor prevents every failure. The [hardware procedure](../../../docs/procedures/hardware.md) records the
measurements. `systemd-tmpfiles` comes with the base systemd installation.

`60-mirroros-hibernate-mode.conf` is an independently written `sleep.conf.d` drop-in that sets `HibernateMode=shutdown`.
It is delivered only to a machine that matches a target declaring `hibernate_mode`, currently `thinkpad-t14s-gen1-amd`,
whose firmware aborts ACPI S4 entry ([ADR 0023](../../../docs/adr/0023-recognized-unqualified-targets-and-target-hibernate-mode.md)).
The installer delivered it before ADR 0055 without the managed header; `apply` accepts that exact content by its SHA-256
(`db983c5dd6ad1a29c78ad28097e26d455762a9db9adfac454f460da4b656eaef`).

`60-mirroros-hibernation.conf` is an independently written `sleep.conf.d` drop-in that sets `AllowHibernation=no`. It is
delivered only to a machine that matches a target declaring `hibernation`, currently `framework-13-pro-amd`. By
`sleep.conf.d(5)` (systemd 263-1), it also disables suspend-then-hibernate and hybrid sleep.

`60-mirroros-critical-action.conf` is an independently written UPower drop-in that sets `CriticalPowerAction=Hibernate` on
every machine. Facts from the unmodified `upower 1.91.6-1` on the T14s, read on 2026-12-30: the packaged action is
`HybridSleep` at 2%; an unavailable action falls to the next one, and `PowerOff` follows `Hibernate`; drop-in names
must match `^([0-9][0-9])-([a-zA-Z0-9-_])*\.conf$`. The fallback has not been checked on the Framework yet.

## Reference, approval and limits

`battery-status` is adapted from Omarchy v4.5.0 (`ac2690cd7be4f47e4a255f5e2e78d904d436b068`) `bin/omarchy-battery-status`
`--shell` mode (MIT, Copyright (c) David Heinemeier Hansson), read from the `~/code/omarchy` history clone. Its
battery selection, rate preference, time and holding logic are retained; translated durations and units,
`omarchy-i18n`, the human status line and the `BAT*` threshold fallback are removed, and absence exits 4 instead of
printing nothing. Upstream prefers UPower's thresholds; MirrorOS prefers the kernel's, because UPower publishes its
own policy values (for example an 80% end) even with `ChargeThresholdEnabled` false, which would show a limit the
firmware does not apply (T14s, plan 02-27). The MIT permission notice is retained in `capabilities/system/audio/OMARCHY-LICENSE` and delivered
as `/usr/share/mirroros/hardware/licenses/omarchy-audio` beside the commands.

Behavior references: Omarchy 4.0.6 (MIT, David Heinemeier Hansson), `bin/omarchy-powerprofiles-set`, its shell
battery service (10% warning), and `10-ignore-power-button.conf`. No literal upstream code is incorporated here;
only profile memory/defaults, threshold and power-key policy are adapted. Triggering is deliberately independent
of the shell (ADR 0012).

Provider gate approved 2026-11-03; ignored evidence is
`evidence/hardware/exploration-20261103T200419Z/REPORT.md`. T14s PPD exposed platform_profile with performance,
balanced and power-saver and allowed switching from the seat session. Brightnessctl was reconfirmed from Hyprland
at Task 3 start: 65535 -> 62258 -> 65535, with original brightness restored. The initial SSH-only permission failure
was a seat-session limitation. Lock timing passed, so no inhibit-delay or immediate-lock addition is delivered.
Keyboard-backlight hook rejected; no USB autosuspend or Wi-Fi power-save change. All T14s evidence remains
exploratory; Framework validation is pending. Actual warning, suspend and profile-switch acceptance is still
required under Tasks 6 and 7, not established by mocked tests.
