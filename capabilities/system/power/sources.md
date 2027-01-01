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

For the charge limit and the battery's condition it also prints:

| Key | Content |
| --- | --- |
| `state` = `draining` | The kernel end threshold is below 100, a Mains supply is online, and the battery discharges above the threshold. `time` then counts to the limit |
| `health` | Full against design capacity, 1 to 100, from the kernel's energy or charge; UPower's `capacity` is the fallback |
| `limit_supported` | `1` if UPower supports the limit and the kernel exposes its end threshold, otherwise `0` |
| `limit_state` | `on` if the kernel end threshold is below 100, `once` if it is not and a one-time full charge is pending, otherwise `off` |
| `limit_end` | The kernel end threshold while the limit is on, otherwise the one UPower would apply |
| `suspend_w`, `suspend_duration`, `hibernate_w`, `hibernate_duration` | Average W and seconds of the last suspend and the last hibernation without a charger and of 300 s or more, from columns 2, 3, 4, 11 and 12 of the sleep record. Hybrid sleep is ignored |

The state comes from the kernel because UPower 1.91.6 reports the limit as disabled on the T14s while the kernel holds
75-80 (read on 2027-01-01). The drain is not taken from `drain_w`, whose single decimal turns a hibernation of 0.019 W
into `0.0`.

`battery-limit on|off|once` changes the limit as the session user, through UPower's `EnableChargeThreshold` and with its
packaged range ([ADR 0059](../../../docs/adr/0059-battery-charge-limit-through-upower.md)). It then checks the kernel end
threshold; a denied call, a mismatch or a battery without support exits 4. `once` turns the limit off and creates
`$XDG_STATE_HOME/mirroros/charge-limit/full-once` (default: `$HOME/.local/state`); `on` and `off` remove that file. The
file changes only after UPower succeeds, and if it cannot be created the limit is turned on again. On the Framework the
kernel returns the last value sent, so this check cannot detect a limit that the firmware ignores.

The watcher applies autodetect at login and queries UPower on monitor events. Following the reviewed Quattro
`bin/omarchy-battery-low` behavior, it sends one normal-urgency, 30-second notification per at-or-below-10%
discharging episode through the internal MirrorOS sender. It uses the `󱐋` glyph, the `battery-caution` theme
icon and the default `mirroros-action` identity to bypass Do Not Disturb. A failed or unavailable sender is
retried on the next refresh; a successful warning rearms only after leaving the low-discharge state. The
battery's own `Discharging` state decides, not `OnBattery`: on 2026-12-29 UPower on the Framework 13 Pro kept reporting AC
after the charger was unplugged. Profile autodetect still follows `OnBattery`. Absent batteries are
reported unavailable. UPower monitor failure reaches systemd's restart policy. The user service is enabled for
`graphical-session.target`, never started by configure. PPD is system-enabled and started only if inactive.

The watcher also handles the charge limit, on the same events. A failure is reported, retried on the next event and never
stops the profiles or the low-battery warning:

- **One-time full charge:** while `full-once` exists, it runs `battery-limit on` when the battery discharges below 95% after
  charging, confirmed by a second reading 5 seconds later. A short power cut with a full battery does not end it. It writes
  `charging` in the file when charging starts, so the removal also counts after a reboot. A battery that is already full
  counts as charged; UPower can report one resting at the limit as full, so only 99% or more counts. A charger too weak for
  the load also ends the full charge below 95%.
- **Limit without effect:** one notification per episode, with the default identity, when the battery has been charging for
  5 minutes at 3 points or more above an active limit. If the `cros_charge_control` module is loaded, the text points to
  the BIOS setting. The time is checked only on UPower events, so the notification can come later.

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

`60-mirroros-charge-control.conf` is an independently written `modprobe.d` file that sets
`probe_with_fwk_charge_control=1` for `cros_charge_control`. It is delivered only to a machine that matches a target
declaring `charge_control`, currently `framework-13-pro-amd`
([ADR 0059](../../../docs/adr/0059-battery-charge-limit-through-upower.md)). The module and parameter names come from
`modinfo` on the unmodified `linux 7.3.11.arch1-2` of the T14s, read on 2027-01-01. Configure does not reload the module; the
file takes effect at the next boot. The required BIOS settings and the measurements are in
[hardware.md](../../../docs/procedures/hardware.md#framework-charge-limit).

`60-mirroros-critical-action.conf` is an independently written UPower drop-in that sets `CriticalPowerAction=Hibernate` on
every machine. Facts from the unmodified `upower 1.91.6-1` on the T14s, read on 2026-12-30: the packaged action is
`HybridSleep` at 2%; an unavailable action falls to the next one, and `PowerOff` follows `Hibernate`; drop-in names
must match `^([0-9][0-9])-([a-zA-Z0-9-_])*\.conf$`. The fallback has not been checked on the Framework yet.

## Sleep record

`sleep-record` is delivered as `/usr/lib/systemd/system-sleep/mirroros-sleep-record` on every machine, within the limits
of [ADR 0058](../../../docs/adr/0058-sleep-record-hook.md). systemd runs it as root before and after each sleep. It is
stopped after 4 seconds and always exits successfully.

Each sleep adds one line to `/var/lib/mirroros/sleep-history.tsv`, which keeps the last 200. The file has no header.
Fields are separated by one tab and can be empty, so read it with `cut` or `awk -F '\t'`: Bash's `read` merges empty
fields.

| Column | Field | Content |
| --- | --- | --- |
| 1 | `timestamp` | Unix time after resuming |
| 2 | `mode` | Kernel sleep mode (`s2idle`), `hibernate` or `hybrid-sleep` |
| 3 | `duration_s` | Seconds between both readings |
| 4 | `ac_plugged` | `1` if a charger was seen before or after, or the energy increased |
| 5 to 8 | `delta_pct`, `delta_wh`, `drain_pct_hr`, `drain_w` | Battery use: percentage, Wh, percentage per hour and W. Empty with a charger; the last two are also empty under 5 minutes |
| 9 | `s0ix_pct` | Share of the time in hardware sleep, only for `s2idle` |
| 10 | `phase` | `SYSTEMD_SLEEP_ACTION`; suspend-then-hibernate adds one entry per phase |
| 11, 12 | `energy_before_uwh`, `energy_after_uwh` | Energy of the system batteries, also with a charger |
| 13 | `wake_irq` | Interrupt number and its handlers, for example `9 acpi,pinctrl_amd` |

Adapted from Omarchy `004bdadef`, `default/systemd/system-sleep/omarchy-sleep-stats` (MIT, Copyright (c) David Heinemeier
Hansson), covered by the license copy named below. Columns 1 to 9 keep its order and units. Differences:

- The time limit, columns 10 to 13 and the 200 entries (Omarchy keeps 50) are added. `last-sleep` is not written.
- Battery use is empty with a charger, instead of `0`. Missing battery data leaves empty fields instead of no entry.
- A discharging battery outweighs a charger that is still reported, for the reason given above for the watcher.
- The hibernation phase of suspend-then-hibernate has the mode `hibernate`, not the suspend mode.
- `s0ix_pct` uses the difference in `suspend_stats/total_hw_sleep`, which does not keep the value of an earlier sleep if
  this one fails. Omarchy's fallbacks for Intel counters that wrap are removed, so on Intel this value can be too low
  after about 71 minutes.

Batteries that report charge are converted to energy with `voltage_min_design`, so their µWh values are an approximation.
The Framework reports charge. The hook recorded real suspends on both laptops on 2026-12-30, and a full night on the
Framework on 2026-12-31; the results are in
[hardware.md](../../../docs/procedures/hardware.md#sleep-and-idle-policy-validation).

## Reference, approval and limits

`battery-status` is adapted from Omarchy v4.5.0 (`ac2690cd7be4f47e4a255f5e2e78d904d436b068`) `bin/omarchy-battery-status`
`--shell` mode (MIT, Copyright (c) David Heinemeier Hansson), read from the `~/code/omarchy` history clone. Its
battery selection, rate preference, time and holding logic are retained; translated durations and units,
`omarchy-i18n`, the human status line and the `BAT*` threshold fallback are removed, and absence exits 4 instead of
printing nothing. Upstream prefers UPower's thresholds; MirrorOS prefers the kernel's, because UPower publishes its
own policy values (for example an 80% end) even with `ChargeThresholdEnabled` false, which would show a limit the
firmware does not apply (T14s, plan 02-27). The MIT permission notice is retained in `capabilities/system/audio/OMARCHY-LICENSE` and delivered
as `/usr/share/mirroros/hardware/licenses/omarchy-audio` beside the commands.

`battery-limit` and the health, limit and sleep readings of `battery-status` are adapted from Omarchy `004bdadef`,
`bin/omarchy-battery-limit` and `bin/omarchy-battery-status` (MIT, Copyright (c) David Heinemeier Hansson), covered by the
same notice. Differences: one system battery instead of all; no `status`, `toggle`, shell refresh or firmware-only mode;
the one-time request is an empty file; suspend and hibernation are reported separately, without an age limit, and
calculated from the energy columns.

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
