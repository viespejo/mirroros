# Sleep and idle policy: consolidated plan

Current state of the design. Decisions are in the [decision log](sleep-and-idle-policy_log.md).

## Scope

One plan covers four parts, in this order: Framework protection, idle policy, suspend record, and suspend-then-hibernate
on the T14s [DEC-001, DEC-002]. The plan stays open until the T14s tests finish [DEC-002].

## Behavior on both laptops

Both laptops keep s2idle. After 5 minutes idle the session locks, 30 seconds later the screen turns off, and after 15
minutes the laptop suspends, only on battery. With the charger connected it never suspends for inactivity. Stay Awake
prevents the three steps, but a session that is already locked still turns its screen off [DEC-007]. Long unattended
work on battery therefore needs Stay Awake [DEC-001, RISK-001].

The idle suspend is a native hypridle step with a condition: the battery is discharging, by its own reported state, and
there are no remote sessions. While the laptop stays idle, the condition is checked again every 60 seconds, which also
covers unplugging the charger later. A forgotten SSH session therefore keeps the laptop awake [DEC-006, RISK-003]. The
end of the retries and the inhibitors are checked on the laptops [TODO-005].

hypridle does not check inhibitors on those retries, so an application that asks to stay awake at that point may not
prevent the suspend; the case is rare [RISK-004].

The screen turns off after 5 minutes and 30 seconds idle, or after 30 seconds idle if the session is already locked, so
a manual lock also turns it off soon. Both rules apply with the charger connected, and Stay Awake prevents only the
first. The screen turns on with keyboard or pointer input, after resuming, and on unlock, because a fingerprint may not
count as activity [DEC-007, TODO-006].

Lid, external monitor and power button behavior does not change. ASPM, USB and NVMe settings stay unchanged until there
are measurements [DEC-001, TODO-001].

A systemd sleep hook records each suspend in `/var/lib/mirroros/sleep-history.tsv`, readable without root, and keeps the
last 200 entries. It stores Omarchy's fields plus the phase, the battery energy before and after without rounding, and
the wake interrupt, which does not always identify the cause [DEC-008, RISK-005]. A user script started by hypridle
could be frozen before its first reading when the session is already locked, so the hook runs as root. It only reads
system data and writes that file, has a short time limit, and never prevents sleep. A short ADR must be accepted before
it is implemented [DEC-008, TODO-007]. Showing the data belongs to the later battery panel plan [TODO-008].

One common UPower drop-in sets `CriticalPowerAction=Hibernate` and keeps the 2% threshold. The T14s hibernates; the
Framework falls back to `PowerOff` while its hibernation is blocked. It takes effect after a reboot, because UPower has
no configuration reload. The fallback is checked on the laptop; if it fails, the action becomes a per-target setting
[DEC-005, TODO-004]. UPower does not act during suspend, so a suspended Framework can run out of battery and lose
unsaved work [RISK-002].

## Framework 13 Pro

Hibernation is blocked and disappears from the menu, `pm_async=0` is withdrawn, and the laptop powers off at 2% battery.
Maintenance keeps watching for the `amdgpu` fix, which is the condition for testing hibernation again [DEC-001].

The block is a new per-target key, `"hibernation": "disabled"`, the only accepted value. It delivers a `sleep.conf.d`
drop-in with `AllowHibernation=no` to every machine with the Framework's firmware identity. The swapfile and `resume=`
stay, so the block is reverted by removing one setting. Root can still write to `/sys/power` to test a fixed kernel
[DEC-003]. The effect on the menu and on UPower's critical action is checked on the laptop [TODO-002].

Only the declaration of `pm_async` is removed. Its key, source file and tests stay, because the same code removes the
file already installed on the laptop and the key may be useful when a fixed kernel is tested. The kernel default returns
at the next boot [DEC-004, TODO-003]. ADR 0055, the target README and `hardware.md` are updated, and the check for
returning to hibernation withdraws the block instead of `pm_async`. If the fixed kernel works without the key, it is
removed then [DEC-004].

## ThinkPad T14s

`HibernateMode=shutdown` stays, and the laptop hibernates at 2% battery [DEC-001]. Suspend-then-hibernate is tested here
first, with a short temporary delay. Until it passes, the lid, the menu and the idle step keep using `suspend` on both
laptops; if it fails, they stay that way [DEC-009].

The test uses a temporary 2-minute delay: five cycles on battery with the lid closed, one with the charger that must not
hibernate, and one opened before the delay that must not hibernate afterwards. One real night with the 2-hour delay
follows. The first failure stops the test and keeps normal suspend; a Wi-Fi error that recovers by itself does not count
[DEC-011].

The test waits for memory plan 01-09, which makes the swapfile active only while hibernating, as Omarchy does. The file
keeps its size and its reserved disk space. That plan must keep hibernation available to logind; otherwise `sleep` would
only suspend, without a warning. The other parts of this plan, numbered 01-10, do not wait [DEC-012, DEC-013, RISK-008].

## Sleep action after the T14s test

If the test passes, the lid, the menu and the idle step request the systemd `sleep` action, and systemd chooses. One
common drop-in sets `HibernateDelaySec=2h` and `HibernateOnACPower=no`, so the T14s suspends and hibernates after 2
hours on battery, or earlier if the battery falls below 5%. The Framework only suspends, because its hibernation is
blocked [DEC-003, DEC-009, TODO-009]. No new T14s key is needed, and withdrawing the block gives the Framework the same
behavior. A new laptop that can hibernate would also do so without having been tested; if it fails, it gets the same
block [RISK-006]. The menu keeps the name "Suspend" [DEC-009].

## Hibernation on an unencrypted disk

With automatic hibernation, the T14s copies all RAM to an unencrypted disk after every suspend longer than 2 hours on
battery, including secrets that are normally only in memory. This is accepted for now, and the Framework gets the same
risk when its block is withdrawn [DEC-010, RISK-007]. The clipboard texts are
updated: a sleep hook now exists, and hibernation can be automatic.
LUKS encryption is separate work [DEC-010].

## Findings, not decisions

- [ADR 0055](../adr/0055-per-target-configure-settings.md) allows a new typed per-target key within its limits without a
  new ADR.
- The session menu asks logind whether hibernation is available. The effect of `AllowHibernation=no` on the menu still
  has to be checked on the Framework.
- The upstream-fix watch does not depend on `pm_async`, but its guide and withdrawal check mention it.
