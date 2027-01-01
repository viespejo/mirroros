# ADR 0059: Battery Charge Limit through UPower

## Identifier and title

- **Identifier:** `0059`
- **Title:** Battery Charge Limit through UPower

## Status

`Accepted`

The maintainer accepted this decision on 2027-01-01 when approving plan 01-11. Implementation and validation remain with
that plan.

## Date

`2027-01-01`

## Context and question

Story 4.9 adds a charge limit and a one-time full charge to the battery panel. Writing the kernel thresholds needs root,
and [ADR 0025](0025-shell-panels.md) keeps panels unprivileged.

The T14s exposes the standard kernel thresholds. The Framework has two limits in its firmware: the standard one, and its
own, set in the BIOS. The kernel driver refuses to load there by default because both can conflict.

How does MirrorOS offer one control on both laptops, and with which privilege?

## Constraints and decision criteria

- The same control and the same code on both laptops.
- No MirrorOS code running as root, and no new `sudo` or polkit rule.
- The panel must not claim a limit that the firmware ignores.
- Machines without support show no control.

## Alternatives considered

- **A root helper that sets Framework's own limit.** It works on the running system, but needs new privileged code and a second
  implementation. Several reports say that the value returns to the BIOS setting on reboot.
- **The BIOS limit only.** The simplest option, but a full charge needs a reboot into the BIOS.
- **The driver option alone, with the BIOS limit at 100%.** The firmware ignores the standard limit while the system shows it
  as active. Measured below.

## Evidence

Measured on the Framework on 2027-01-01, with BIOS 04.02, kernel `7.3.11-arch1-2` and the charger connected. The limits were
written to the kernel directly, not through UPower.

| Framework limit | Linux limit | Result |
| --- | --- | --- |
| 100% | 70-80% | Ignored for 90 s: no discharge at 100% |
| 99% | 70-80% | At 97%, went from charging to discharging within 5 s, and kept discharging for 90 s |
| 99% | none | Charging resumed from 95% and reached 100% |

- The second result was taken below 99%, so Framework's own limit does not explain it.
- The battery gauge lags: under load it stayed at 100% and then fell to 95% in one step.
- **Firmware source analysis and other reports:** [Framework issue 85](https://github.com/FrameworkComputer/SoftwareFirmwareIssueTracker/issues/85).
- **Prior art:** [Omarchy pull request 24979](https://github.com/omacom/omarchy/pull/24979), open when read, tried the driver
  option and replaced it with a root helper.
- **Driver source, Linux 7.3.11:** it never reads the limit back from the firmware, and sends it again after sleep.
- **UPower 1.91.6:** `org.freedesktop.UPower.enable-charging-limit` is allowed in the active local session, and its packaged
  range is 70-80%. Its source applies the stored choice when it finds the battery.

**Not tested yet:** UPower on the Framework, stopping when charging from below the limit, reboot, suspend, and charging while
the laptop is off.

## Decision

- **Control:** the panel and `power-watch` change the limit only through UPower's `EnableChargeThreshold`, as the session
  user, with UPower's packaged policy and range.
- **Framework driver:** `targets/framework-13-pro-amd/configure.json` declares `charge_control: "standard"`. It is a new key
  with that single value, under the rules of [ADR 0055](0055-per-target-configure-settings.md). It delivers one `modprobe.d`
  file with `probe_with_fwk_charge_control=1`, effective at the next boot.
- **BIOS:** the maintainer sets the battery limit to 99% and disables Battery Extender, once. MirrorOS documents this and never
  writes firmware settings.
- **Honesty:** the panel and a notification warn when the battery keeps charging well above an active limit.

## Consequences and trade-offs

- One control and one implementation cover both laptops.
- The Framework depends on a manual BIOS setting. If a BIOS update resets it, the limit stops working until it is set again; the
  warning makes this visible.
- The Framework may charge up to 99% while it is off.
- When the limit is turned on above 80%, the Framework uses its battery although the charger is connected. Idle suspend and the
  panel must not treat that as battery power.
- `framework_tool` and the BIOS must not be used to set another limit while this is active.
- The identity also matches other Laptop 13 machines with the Ryzen AI 300 Series, where the same BIOS setting is needed.

## Replacement or reversal boundary

Removing the key withdraws the file, and the driver stops loading at the next boot. Withdraw it if the hardware validation
fails. Root code, a polkit or `sudo` rule, or writing firmware settings requires a new ADR.

## Required validation

- Test delivery, withdrawal and machines without a match.
- On the Framework, test the switch through UPower, stopping at the limit from below, a full charge, reboot, suspend, and
  charging while off.
- On the T14s, test the switch and a full charge.

## References

- [Interview log](../technical-interviews/story-4-9-battery-panel_log.md) and
  [consolidated plan](../technical-interviews/story-4-9-battery-panel_plan.md)
- [Story 4.9](../epics.md#story-49-close-daily-use-gaps)

## Superseded by

`None`
