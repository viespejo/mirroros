# Story 4.9 Battery Panel — Decision Log

The assistant proposed the details of DEC-002, DEC-004, DEC-006, DEC-007 and DEC-009 to DEC-012. The maintainer accepted
them together, with ADR 0059, when approving plan 01-11 on 2027-01-01.

## DEC-001
- **Question**: What does the battery panel gain?
- **Context/Nuances**: Reviewed against the Omarchy Power panel at `004bdadef`. MirrorOS adapts the v4.5.0 panel and shows
  the charge limit without being able to change it.
- **User Response**: "adelante...me parece bien", to the list of five items.
- **Decision**: Add a charge limit switch, a one-time full charge, a "limit reached" text with a warning when charging
  passes the limit, and three readings: battery health, a 24-hour history and the drain of the last sleep.
- **Status**: Accepted

## DEC-002
- **Question**: What stays out?
- **Context/Nuances**: Omarchy also tallies screen-on time in its own state file and ships `omarchy-battery-usage`, a guided
  drain test in a terminal.
- **Decision**: Leave both out, together with CPU settings such as `battery_aware`, which was decided separately in
  `docs/procedures/hardware.md`.
- **Status**: Accepted

## DEC-003
- **Question**: Which component changes the limit?
- **Context/Nuances**: The kernel files need root. UPower's `EnableChargeThreshold` is allowed without a password in the
  active local session, and UPower applies its stored choice again when it starts. The T14s firmware keeps its thresholds
  by itself; the Framework needs them sent again after each boot.
- **User Response**: Accepted as part of "the same button on both laptops".
- **Decision**: Both laptops use UPower. No MirrorOS code runs as root and no `sudo` or polkit rule is added.
- **Status**: Accepted

## DEC-004
- **Question**: Which thresholds are used?
- **Context/Nuances**: UPower 1.91.6 ships one default, `CHARGE_LIMIT=70,80`. The T14s holds 75-80 in the kernel, of unknown
  origin, while UPower considers the limit disabled. In the UPower source, every call writes the thresholds, whatever state
  it believes it is in.
- **Decision**: Keep UPower's packaged 70-80 without an override. The first time the switch is used, the T14s moves from
  75-80 to 70-80.
- **User Response**: "usemos el rango de upower, vale", after comparing it with 75-80.
- **Status**: Accepted

## DEC-005
- **Question**: How does the Framework get the standard control?
- **Context/Nuances**: Its firmware has a second limit of its own, set in the BIOS. At 100% that limit clears the standard
  one, and the kernel driver does not load by default. The measurements are in
  [ADR 0059](../adr/0059-battery-charge-limit-through-upower.md).
- **User Response**: Agreed to the test, and to the option after its result.
- **Decision**: Load the driver with `probe_with_fwk_charge_control=1` on the Framework only. The maintainer sets the BIOS
  limit to 99% once and disables Battery Extender.
- **Status**: Accepted

## DEC-006
- **Question**: Which source says whether the limit is on?
- **Context/Nuances**: UPower reports "disabled" on the T14s while the kernel holds 75-80.
- **Decision**: Use the kernel end threshold: below 100 means on. UPower answers only whether the control is supported.
- **Status**: Accepted

## DEC-007
- **Question**: Who restores the limit after a one-time full charge?
- **Context/Nuances**: Omarchy does it in the shell. MirrorOS already has `power-watch`, a user service that reacts to UPower
  events without the shell.
- **Decision**: `power-watch` restores it when the battery is full, or when the charger is removed after charging. The
  request is one file in the user's state directory, so it survives a reboot. A failed attempt is repeated on the next
  event.
- **Amendment (2027-01-01)**: `power-watch` no longer restores it when the battery is full, only when the battery is used below
  95% after charging. A full charge is for leaving with 100%, and on the Framework an active limit discharges a full battery
  while it is plugged in. The 95% keeps the full charge after a short power cut. A laptop left plugged in after a full
  charge stays at 100%.
- **Status**: Accepted

## DEC-008
- **Question**: What does the panel show at the limit?
- **Context/Nuances**: The T14s rests at 79.03% (37.16 of 47.02 Wh), so it shows 79%. The maintainer dislikes never seeing 80%.
  Raising the limit to 81 would need an override of UPower's defaults.
- **User Response**: "me parece bien", to the text.
- **Decision**: Keep the real percentage and add "Limit reached · 80%". Never show an invented 80%.
- **Amendment (2027-01-01)**: The text is now "Charging stopped · limit 80%". In the T14s test, "Limit reached · 80%" next to
  79% looked like a contradiction. The percentage stays real.
- **Status**: Accepted

## DEC-009
- **Question**: When does MirrorOS warn that the limit does not work?
- **Context/Nuances**: The Framework driver shows the last value it sent, not the one in the firmware. A BIOS update or reset
  can therefore leave the panel showing a limit that does nothing.
- **Decision**: Warn when the limit is on and the battery has been charging for 5 minutes at 3 points or more above it. The
  panel shows the text, and `power-watch` sends one notification per episode. On the Framework, the text points to the
  BIOS setting.
- **Status**: Accepted

## DEC-010
- **Question**: Where does the 24-hour history come from?
- **Context/Nuances**: UPower already records charge and state. Its history contains false 0% readings with an unknown state.
- **Decision**: Read `GetHistory` only while the panel is open, discard the unknown readings and draw one column per hour. Add
  no state file and no sampling.
- **Status**: Accepted

## DEC-011
- **Question**: How is sleep drain shown?
- **Context/Nuances**: `/var/lib/mirroros/sleep-history.tsv` (ADR 0058) mixes suspend and hibernation, which use very different
  amounts of energy. Few records are useful today: the T14s has one of more than 5 minutes on battery, a hibernation, and the
  Framework has none.
- **Decision**: Show the last suspend and the last hibernation separately, only for records on battery of 5 minutes or more.
  Show a dash when there is none.
- **Status**: Accepted

## DEC-012
- **Question**: What happens while the Framework discharges to the limit with the charger connected?
- **Context/Nuances**: When the limit is turned on above 80%, its firmware uses the battery although the charger is connected, and
  reports "Discharging". `idle-suspend-allowed` reads only that state, so the laptop would suspend after 15 idle minutes while
  plugged in, and the panel would look battery-powered.
- **User Response**: "yes"
- **Decision**: With an active limit, a connected charger and the battery above the limit, do not suspend for being idle and show
  "Draining to the limit · 80%". Without the charger nothing changes. The sleep record stays as it is, because the laptop
  really runs on the battery.
- **Status**: Accepted

## RISK-001
- **Context/Nuances**: The firmware drops the standard limit when the laptop powers off. The Framework may charge up to 99%
  while it is off and plugged in.
- **Result (2027-01-02)**: With the limit on, it did not charge in 9 h 47 min off and plugged in: 93% before, 90% after.
  Charging while off from below 70% was not tested.
- **Status**: Closed; not observed in one night

## RISK-002
- **Context/Nuances**: UPower reads whether the limit is supported when it first sees the battery. If the driver loads later
  in the boot, the switch would be missing until UPower restarts.
- **Result (2027-01-02)**: In three boots the driver loaded 7 to 9 seconds before UPower, and the limit was supported.
- **Status**: Closed; not observed in three boots

## TODO-001
- **Question**: Is the Framework control proven through the whole chain?
- **Context/Nuances**: The test of 2027-01-01 wrote to the kernel directly.
- **Decision**: After delivery, test UPower, stopping when charging from below the limit, reboot, suspend, and charging while off.
  Hibernation is blocked on the Framework (ADR 0055), so it is not tested there.
- **Result (2027-01-02)**: Yes. See [Attended checks of the charge limit](../procedures/hardware.md#attended-checks-of-the-charge-limit).
- **Status**: Closed

## TODO-002
- **Question**: Does a full charge reach 100% with the BIOS limit at 99%?
- **Context/Nuances**: Yes. On 2027-01-01 it reached 100% with the Framework limit at 99% and no Linux limit.
- **Status**: Closed
