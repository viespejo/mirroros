# Per-target configure settings: decision log

Interview started 2026-12-24. Entries are append-only.

## DEC-001
- **Question**: Which stage applies per-target settings?
- **Context/Nuances**: Today the only per-target setting (`hibernate_mode`, ADR 0023) is delivered by the installer, so an installed system never receives a later change. The installer already runs `operations/configure` against the target root, so `configure` reaches both new and existing systems.
- **User Response**: Chose option B (`configure`) over extending the installer.
- **Decision**: `configure` applies per-target settings.
- **Status**: Accepted

## DEC-002
- **Question**: Is this a single hibernation fix or a reusable mechanism?
- **Context/Nuances**: ADR 0023 rejected a catalog of adjustments because there was one use, and allowed reconsidering it if recurring needs appeared. The user asked whether the approach would serve other per-target configuration in the future.
- **User Response**: Accepted the reusable mechanism.
- **Decision**: Build a small reusable mechanism for several per-target settings.
- **Status**: Accepted

## DEC-003
- **Question**: Which settings use the mechanism first?
- **Context/Nuances**: On the Framework, `pm_async=0` passed 30 of 30 `pm_test=platform` cycles and 3 of 3 real hibernations; the default failed in `pm_test` cycle 5 and in 2 of 5 real cycles. It is a workaround, not a driver fix, and must be removable. The firmware does not report "Pro", so other Laptop 13 (AMD Ryzen AI 300 Series) machines match the same profile. The display need comes from local `TODO-371b7f7b`.
- **User Response**: Accepted both.
- **Decision**: `pm_async=0` for the Framework, and per-target display settings.
- **Status**: Accepted

## DEC-004
- **Question**: Does the existing T14s setting move to the same model?
- **Context/Nuances**: `HibernateMode=shutdown` is delivered by the installer through the plan format, engine, postconditions and contracts. Moving it changes part of accepted ADR 0023.
- **User Response**: Proposed the move, to follow one model.
- **Decision**: Migrate the T14s `HibernateMode=shutdown` setting to the `configure` mechanism.
- **Status**: Accepted

## DEC-005
- **Question**: How is the work planned?
- **Context/Nuances**: Splitting it into separate pieces was considered.
- **User Response**: "Plan everything together", with persistence active.
- **Decision**: One plan covers the mechanism, `pm_async`, the display settings and the T14s migration.
- **Status**: Accepted

## TODO-001
- **Context/Nuances**: `docs/procedures/hardware.md` says the cause of the 100 to 164 s hibernation cycles is not known. The maintainer confirmed taking longer to power the laptop on.
- **Decision**: Correct that sentence.
- **Status**: Pending

## TODO-002
- **Context/Nuances**: The Framework ESP keeps its FAT dirty flag after the forced power-offs. The installed system has no `fsck.fat`.
- **Decision**: Repair it from the live ISO.
- **Status**: Pending

## DEC-006
- **Question**: Is `pm_async` applied by a systemd service or by `tmpfiles.d`?
- **Context/Nuances**: The value is lost on every boot, so something must write it each time. A service with `ConditionFirmware=` was the first proposal and its conditions matched on the Framework. A one-line `tmpfiles.d` entry is simpler. If the disk moves to another machine the value stays, which only makes sleep transitions slightly slower.
- **User Response**: Agreed.
- **Decision**: Deliver a `tmpfiles.d` file, without a service. On a running system `configure` also applies it at once.
- **Status**: Accepted

## DEC-007
- **Question**: Where do the values live and how is the target recognized?
- **Context/Nuances**: `target.json` already holds the exact DMI identity.
- **User Response**: Agreed.
- **Decision**: Values live in `targets/<id>/configure.json`. `configure` matches the exact identity in `target.json`. An unknown key is an error; an unrecognized machine uses the normal defaults.
- **Status**: Accepted

## DEC-008
- **Question**: How is a setting withdrawn?
- **Context/Nuances**: `configure` has no shared helper that removes an earlier delivery. `pm_async=0` must go away when the kernel is fixed.
- **User Response**: Agreed.
- **Decision**: When a target stops declaring a setting, `configure` removes the file it delivered. If the file was edited locally, it reports the conflict and stops.
- **Status**: Accepted

## DEC-009
- **Question**: Which display settings does each screen get by default?
- **Context/Nuances**: The firmware does not say "Pro", but Hyprland rules can match the start of a screen's description, so each rule follows the screen, not the machine or connector. The full description of the external monitor contains its serial number, which must stay out of tracked files. Scales were chosen by eye on each screen on 2026-12-24 with the text sizes of DEC-014. Native resolution with a scale was preferred to a lower resolution at scale 1, which looks blurred. The greeter loads the same rules.
- **User Response**: Chose 1.25, 1.333 and 2.133, and asked to ship the external monitor rule too, because MirrorOS is for personal use and the rule would otherwise be repeated on every device.
- **Decision**: Ship description-based rules in the common `monitors.lua`, at native resolution: Framework Laptop 13 Pro panel 2.133, T14s panel 1.333, MSI MAG342CQR 1.25 (matched without its serial number). The virtual machine rule stays, and any other screen stays at 1. Add 1.333 and 2.133 to the scale steps of the shortcut and the display panel. Personal rules still win.
- **Status**: Accepted

## DEC-010
- **Question**: How does the T14s setting move?
- **Context/Nuances**: ADR 0023 installs no sleep drop-in when hibernation is disabled. `configure` would deliver it always on the T14s; without hibernation it has no effect.
- **User Response**: Agreed after the explanation.
- **Decision**: Remove `hibernate_mode` from the installation plan, which moves from format 6 to 7. `configure` delivers the drop-in on the T14s regardless of the hibernation choice and adopts the file that already exists.
- **Status**: Accepted

## DEC-011
- **Question**: How do installed systems get the target definitions?
- **Context/Nuances**: The live ISO embeds `targets/`; the installed revision and maintenance updates do not.
- **User Response**: Agreed.
- **Decision**: Include `targets/` in the installed revision and in maintenance deliveries.
- **Status**: Accepted

## DEC-012
- **Question**: In which order is the work delivered?
- **Context/Nuances**: The ADR changes part of accepted ADR 0023.
- **User Response**: Agreed.
- **Decision**: First an ADR, approved before any code. Then three commits: mechanism with `pm_async`, display, T14s migration.
- **Status**: Accepted

## DEC-013
- **Question**: What stays out of this plan?
- **Context/Nuances**: `dosfstools` is useful on every machine and is not a per-target setting. A manual `/etc/tmpfiles.d` file on the Framework would have to be removed later.
- **User Response**: Agreed.
- **Decision**: `dosfstools` goes in a separate change. No manual file is added; until the change is installed, the Framework uses suspend only after a reboot.
- **Status**: Accepted

## DEC-014
- **Question**: Which default text sizes go with those scales?
- **Context/Nuances**: The shell and foot start from 12 px, but the default interface font (`Adwaita Sans 11`, in points) is almost 15 px, so Chrome menus looked too large at any scale that suited the shell. At scale 1.25, whole foot sizes give whole-pixel letter widths; 11.5 squeezed the letters and 10 was tiring to read on the external monitor.
- **User Response**: Chose foot 11 and menus at 9; found Chrome page zoom fine at 100%.
- **Decision**: On every machine, foot uses size 11 and the interface font is `Adwaita Sans 9`. The shell and Chrome page zoom do not change.
- **Status**: Accepted

## DEC-015
- **Question**: How do the already installed machines receive `targets/`?
- **Context/Nuances**: The installed maintenance code stages and verifies exactly `operations`, `capabilities` and `image/builder`, so the first update that adds `targets/` to that list still arrives without the directory; the next one carries it. Placing the values under `capabilities/targets/` would need one update, but would duplicate the machine identity and break the rule that target overrides live under `targets/`. Moving all of `targets/` into `capabilities/`, or recording the target on disk at installation, were also considered and rejected.
- **User Response**: Preferred the cleaner long-term option and approved it.
- **Decision**: Keep the values in `targets/<id>/configure.json` (DEC-007 and DEC-011 stand). This replaces the commit order of DEC-012: the ADR is still approved first; update 1 brings the display settings, the text sizes and maintenance support for `targets/`; update 2 brings the per-target mechanism with `pm_async` and the T14s migration. If `configure` finds no `targets/`, it reports it and continues, without applying or removing per-target settings.
- **Status**: Accepted

## DEC-016
- **Question**: How are the MSI monitor and a laptop placed when used together?
- **Context/Nuances**: The laptop stands at the lower right corner of the MSI. At scale 1.25 the MSI measures 2752x1152 logical pixels, so one eighth of its height is 144. Hyprland 0.57.2 merges monitor rules only when their `output` is identical (read in its source, not tested live). Personal rules named by connector therefore keep their values when `display` acts on that connector, but the description-based rules of DEC-009 would lose scale and position after opening the lid, turning a screen on or changing its scale.
- **User Response**: Corrected the first proposal with a photo: only the top of the laptop screen meets the lowest eighth of the MSI's right edge. Approved common positions and automatic placement after a manual scale change.
- **Decision**: The common `monitors.lua` places the MSI at `0x0` and both laptop panels at `2752x1008`. `display` keeps mode, scale and position when it enables a screen or changes its scale. When the scale of a screen changes, the screen attached to its right edge moves with it and keeps its relative height. Manual changes stay at runtime, and a configuration reload restores the defaults.
- **Status**: Accepted

## DEC-017
- **Question**: Where does the laptop go, now that it stands on a support beside the MSI?
- **Context/Nuances**: Raised on 2026-12-27 during plan 01-07, Task 2, before any commit. The support holds either laptop to the right of the MSI with the bottom edges of both screens aligned. The positions of DEC-016 matched the earlier placement, and keeping the relative height of the top edge would break the new alignment after a scale change.
- **User Response**: Described the new support and approved the proposed positions and scale behavior.
- **Decision**: This replaces the laptop positions and the relative-height rule of DEC-016; the rest of DEC-016 stands. The MSI stays at `0x0`, the T14s panel goes to `2752x342` and the Framework panel to `2752x252`. When the scale of either screen changes, `display` keeps them attached with their bottom edges aligned. A different personal offset between the bottom edges is kept in proportion to the height of the left screen.
- **Status**: Accepted
