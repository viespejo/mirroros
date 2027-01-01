# ADR 0055: Per-Target Configure Settings

## Identifier and title

- **Identifier:** `0055`
- **Title:** Per-Target Configure Settings

## Status

`Accepted`

The maintainer accepted this decision on 2026-12-27 at the plan 01-07 ADR checkpoint, including the withdrawal of
delivered files on a machine without a match. On the same day, before any commit, the maintainer moved the laptops to a
stand beside the MSI and approved aligning the bottom edges of the screens. Implementation and validation remain with that plan.

## Date

`2026-12-27`

## Context and question

[ADR 0023](0023-recognized-unqualified-targets-and-target-hibernate-mode.md) delivers the only target-specific setting,
`HibernateMode=shutdown` for the T14s, through the installer. An installed system never receives a later change to it.
The Framework Laptop 13 Pro now needs its own setting: hibernation is unreliable there with the kernel defaults, and
`pm_async=0` is the best workaround found. ADR 0023 rejected a catalog of adjustments while there was a single use and
allowed reconsidering it when needs recurred.

How do new and already installed systems receive target-specific settings, and how are those settings withdrawn? Do
screen defaults belong to the same mechanism?

## Constraints and decision criteria

- One path must serve new installations and installed systems.
- Settings stay typed, closed and reviewable, and apply only to an exact identity match.
- A workaround must be removable without deleting local edits.
- Target overrides live only under `targets/`, as the [architecture](../architecture.md) requires.
- The maintenance code protects root-owned installations, so its list of delivered directories stays closed.
- Personal configuration keeps precedence, and private identifiers such as serial numbers stay out of source control.

## Alternatives considered

- **Extend the installer.** Keeps one existing path, but installed systems still miss later changes.
- **A single fix for the Framework.** Smaller, but leaves two models for the same kind of setting.
- **Arbitrary files per target.** Flexible, but bypasses the typed and reviewable boundary.
- **A systemd service for `pm_async`.** Could check the firmware identity at each boot, but a one-line `tmpfiles.d`
  entry is simpler. If the disk moves to another machine, the value only makes sleep transitions slightly slower until
  configure withdraws it.
- **Values under `capabilities/targets/`, or all of `targets/` under `capabilities/`.** The first needs one update
  instead of two, but duplicates the machine identity. Both break the rule that target overrides live under `targets/`.
- **Record the target on disk at installation.** Adds state that can disagree with the machine.
- **Screen settings per target.** The firmware does not identify the "Pro" model, and an external monitor belongs to no
  target. Rules that match the screen follow it to any machine or connector.
- **A lower resolution at scale 1.** Looks blurred compared with the native resolution and a scale.

## Evidence

- **Framework hibernation:** with `pm_async=0`, 30 of 30 `pm_test=platform` cycles and 3 of 3 real hibernations passed.
  With the default, `pm_test` failed in cycle 5 and 2 of 5 real hibernations failed. The results are recorded in the
  [hardware procedure](../procedures/hardware.md). Three real cycles do not prove reliability, and the workaround does
  not fix the driver.
- **Framework result after delivery (2026-12-28):** with `pm_async=0` delivered, one hibernation passed and the next one,
  after two suspends, failed with the same kind of GPU restore error. The setting is a partial mitigation and does not
  prevent the fault. Kernel, systemd and firmware had changed since the first tests.
- **T14s result after delivery (2026-12-28):** configure adopted the installer's drop-in, `HibernateMode=shutdown` was
  effective and one hibernation resumed. The known Wi-Fi restore error remains.
- **Delivery:** the live ISO embeds `targets/`. The installed revision and the maintenance updates carry only
  `operations`, `capabilities` and `image/builder`.
- **Screens:** the maintainer chose the scales and text sizes by eye on each screen on 2026-12-24.
- **Hyprland 0.57.2:** its source merges monitor rules only when their `output` is identical. A runtime rule for a
  connector therefore ignores a rule based on the description. This was read in the source and not tested live.

## Decision

`operations/configure` applies target-specific settings, on new installations and on installed systems.

### Per-target settings

- **Values:** a target may declare settings in `targets/<id>/configure.json`, from a closed list of keys and values. An
  unknown key or an invalid value fails before any change.
- **Matching:** configure compares the machine with the exact DMI identity in `target.json`. A machine without a match
  receives no per-target setting and keeps the normal defaults.
- **Withdrawal:** when a target stops declaring a setting, configure removes the file it delivered. If that file was
  edited locally, configure keeps it, reports the conflict and stops. The same applies on a machine without a match, or
  with a different one, that still has a file delivered for another target, for example after moving the disk.
- **First settings:**
  - `pm_async: 0` for `framework-13-pro-amd`, delivered as a `tmpfiles.d` file. On a running system configure also
    applies it at once; in target context it does not touch the live system. After a withdrawal, the kernel default
    returns at the next boot.
  - `hibernate_mode: shutdown` for `thinkpad-t14s-gen1-amd`, delivered as the sleep drop-in at its current path.
    Configure adopts the file that the installer delivered earlier.
- **Amended 2026-12-30 (plan 01-10):** after two more failed hibernations on 2026-12-29, `framework-13-pro-amd` declares
  `hibernation: "disabled"` instead of `pm_async: 0`. The new key accepts only that value and delivers a sleep drop-in with
  `AllowHibernation=no`. The `pm_async` key and its asset stay, so that configure can withdraw the delivered file.
- **Amended 2027-01-01 (plan 01-11):** `framework-13-pro-amd` also declares `charge_control: "standard"`. The new key accepts
  only that value and delivers a `modprobe.d` file with `probe_with_fwk_charge_control=1`, effective at the next boot.
  [ADR 0059](0059-battery-charge-limit-through-upower.md) records the reasons and the required BIOS setting.

The Framework identity also matches other Laptop 13 machines with the Ryzen AI 300 Series. They receive the same
workaround.

### Relationship to ADR 0023

This ADR partially supersedes ADR 0023. It replaces:

- the `hibernate_mode` policy key and plan override, and the `configure_hibernate_mode` operation with its asset;
- the related postconditions and review label;
- plan format 6: plans move to format 7, and format 6 plans are rejected with regeneration guidance;
- the rule that disabled hibernation installs no sleep drop-in: the matched T14s always receives it, and it has no
  effect without hibernation;
- the rejection of a reusable mechanism for typed adjustments.

The recognized unqualified profile, exact identity matching, the `hostname` override and the qualification boundary stay
in force. Arbitrary per-target files stay excluded.

### Screen and text defaults

Screen rules follow the screen, not the target. They live in the common `monitors.lua`, which the session and the greeter
load, and match the start of the screen description.

| Screen | Scale | Position |
| --- | --- | --- |
| Framework Laptop 13 Pro panel | 2.133 | `2752x252` |
| T14s panel | 1.333 | `2752x342` |
| MSI MAG342CQR, matched without its serial number | 1.25 | `0x0` |

- All three use their native resolution. The virtual machine rule does not change, and any other screen uses scale 1.
- The positions place the laptop to the right of the MSI, with the bottom edges of both screens aligned.
- A personal rule that names the connector or the description wins over these defaults.
- The scale shortcut and the display panel also offer 1.333 and 2.133.
- `display` keeps mode, scale and position when it enables a screen. When a scale changes, screens that sit side by
  side stay attached with their bottom edges aligned; a different personal offset is kept in proportion. These changes stay at runtime, and a
  configuration reload restores the defaults.
- On every machine foot uses size 11 and the interface font is `Adwaita Sans 9`. Shell font sizes and Chrome page zoom
  do not change.

### Delivery in two updates

The installed maintenance code stages and verifies only the directories it already knows, so the update that teaches it
about `targets/` cannot carry that directory.

1. **Update 1** brings the screen and text defaults, and support for `targets/` in maintenance and in the installed
   revision.
2. **Update 2** brings the per-target mechanism with `pm_async`, and the T14s migration.

If configure finds no `targets/`, it reports it and continues, without applying or removing any per-target setting.

## Consequences and trade-offs

- Installed systems receive, change and lose target-specific settings through normal maintenance.
- Installed machines need two updates before the first per-target setting arrives. Until then the Framework uses only
  suspend after a reboot.
- With `pm_async=0` the kernel handles devices one at a time, so sleep transitions are slightly slower.
- Hibernation stays unreliable on the Framework, and the warning not to use it remains. On 2026-12-28 the maintainer
  decided to keep `pm_async=0` as a partial mitigation.
- The T14s keeps the loss of firmware S4 wake sources that ADR 0023 accepted.
- The installer no longer shows or verifies the hibernate mode. Configure and its delivery record take over that role.
- The common configuration contains rules for the maintainer's own screens. This suits a personal project and avoids
  repeating them on every device.
- Each new setting needs its own key, validation and tests.

## Replacement or reversal boundary

Withdraw the hibernation block when an Arch kernel includes the amdgpu fix and passes the
[withdrawal check](../procedures/hardware.md#framework-hibernation-finding) without `pm_async=0`. The maintainer approved
on 2026-12-28 that maintenance watches the upstream reports and the Arch kernel and sends a notice; the withdrawal itself
stays a reviewed change.
Withdrawing a setting, or adding a typed key within these limits, does not need a new ADR.

Arbitrary per-target files, wider hardware matching, a resident service or a broader qualification promise require a new
ADR.

## Required validation

- Obtain explicit acceptance before changing any implementation file.
- Test a match, no match, an unknown key, an invalid value, a missing `targets/`, an unchanged rerun, a withdrawal, a
  local edit and a file delivered for another target.
- Test maintenance delivery with tampered, missing and extra `targets/` entries.
- Test the screen rules, personal precedence, turning screens off and on, and scale changes. Confirm description matching
  on the installed Hyprland version.
- Test plan format 7, the rejection of format 6 and the adoption of the existing T14s drop-in.
- On the Framework, confirm that `/sys/power/pm_async` is 0 after a reboot and run attended cycles of suspend and
  hibernation. On the T14s, confirm the effective `HibernateMode=shutdown` and hibernate once. These checks qualify
  neither laptop.

## References

- [Interview log](../technical-interviews/per-target-configure-settings_log.md) (DEC-001 through DEC-017) and
  [consolidated plan](../technical-interviews/per-target-configure-settings_plan.md)
- [ADR 0023: Recognized Unqualified Targets and Target Hibernate Mode](0023-recognized-unqualified-targets-and-target-hibernate-mode.md)
- [ADR 0039: Installed-system maintenance boundary](0039-installed-system-maintenance-boundary.md)
- [ADR 0051: Exploratory Framework Installation Before Known-Good Promotion](0051-exploratory-framework-installation.md)
- [Hardware procedure](../procedures/hardware.md)

## Superseded by

`None`
