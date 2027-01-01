# Story 4.9 Battery Panel — Consolidated Plan

## Scope

This plan covers the battery panel group of Story 4.9. The panel gains a charge limit switch, a one-time full charge,
battery health, a 24-hour history and the drain of the last sleep. Screen-on time, a guided drain test and CPU settings
stay out. [DEC-001, DEC-002]

## Charge limit

The same switch works on both laptops through UPower, without a password and without MirrorOS code running as root. It uses
UPower's packaged 70-80% range. The kernel's end threshold decides whether the switch shows on or off. Where the limit is
not supported, the switch is hidden. [DEC-003, DEC-004, DEC-006]

The Framework needs two things first: a driver option, delivered only to that machine, and its BIOS limit set to 99% by
the maintainer. ADR 0059 accepts both. [DEC-005]

## One-time full charge

The panel removes the limit and records the request. `power-watch` restores the limit when the battery is full or the
charger is removed after charging, also after a reboot and without the shell. [DEC-007]

## Honest state

The panel keeps the real percentage and adds "Limit reached · 80%". If the battery keeps charging well above the limit, the
panel says so and one notification is sent, because the Framework's kernel value does not prove that the firmware obeys.
[DEC-008, DEC-009]

When the limit is turned on above 80%, the Framework uses its battery although the charger is connected. MirrorOS does not
suspend it for being idle in that case, and the panel shows that it is draining to the limit. [DEC-012]

## Readings

Health compares the full capacity with the design capacity, up to 100%. The history comes from UPower and is read only
while the panel is open. The last suspend and the last hibernation appear separately, and a missing value is a dash, never
a zero. [DEC-010, DEC-011]

## Validation

Logic is tested with simulated batteries. The reference VM has no battery, so the behaviour is confirmed on both laptops
with the maintainer. The Framework also needs the checks of TODO-001.
