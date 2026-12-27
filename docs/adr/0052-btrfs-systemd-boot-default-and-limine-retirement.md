# ADR 0052: Btrfs with systemd-boot by Default and Limine Retirement

## Identifier and title

- **Identifier:** `0052`
- **Title:** Btrfs with systemd-boot by Default and Limine Retirement

## Status

`Accepted`

## Date

`2026-12-23`

## Context and question

[ADR 0009](0009-storage-option-promotion-and-esp-size.md) made `btrfs-limine` the default storage option because it can boot a snapshot from the boot menu. That option depends on two single-maintainer AUR packages, `limine-mkinitcpio-hook` and `limine-snapper-sync`, which every ISO build compiles with Gradle. Their update path also needs dedicated maintenance code ([ADR 0039](0039-installed-system-maintenance-boundary.md)).

ADR 0009 allows this decision to be revisited when maintaining three options costs more than the maintainer accepts. The question is whether MirrorOS keeps Limine, and which option is the default without it.

## Constraints and decision criteria

- Keep Btrfs, Snapper, `snap-pac`, and the baseline snapshot in the default option.
- Prefer official Arch packages and fewer build and update paths.
- An installation must not depend on compiling software after the disk has been erased.
- An existing Limine installation must stay bootable and maintainable until it is migrated.
- Partitions and firmware entries of other systems must not change.

## Alternatives considered

1. **Keep Limine as the default.** Snapshots can be booted from the menu, but all the build, provenance, and maintenance cost remains.
2. **Keep Limine as a non-default option.** It changes the default without removing any of that cost.
3. **Compile the Limine tools during installation.** ISO builds become shorter, but network, upstream, and Gradle failures move to a point where the disk is already erased. The recipe and its tests remain. Rejected.
4. **Retire Limine and use Btrfs with systemd-boot by default (chosen).** It uses official packages only. Snapshots can no longer be booted from the menu.

## Evidence

- The Limine tools took about 3 min 50 s of an 8 min 47 s ISO build on 2026-12-23.
- An upstream server error stopped one ISO build on the same day.
- [ADR 0003](0003-storage-and-recovery-baseline.md) records recovery of both prototype damages, and one resumed hibernation cycle, with Btrfs and systemd-boot in the reference VM.
- Limits: an installation of this option from the current ISO was still running in the reference VM when this record was written. Nothing here establishes behavior on physical hardware.
- Migration of the existing T14s installation, 2026-12-25 to 2026-12-27: the preserved Limine entry, the systemd-boot entry, its fallback entry, and the other system's entry all booted. One hibernation cycle resumed with the same boot ID before Limine was removed.
- Maintenance then completed on the migrated system on 2026-12-27 (candidate `3412719`, 104 Arch updates, status `0`, no Limine action). The updated system booted with kernel `7.3.11-arch1-2` and resumed from one more hibernation cycle. This meets the conditions for the third retirement step.
- The remaining Limine files and firmware entry were deleted afterwards. The other system's entry did not change. The system booted normally after that deletion, on 2026-12-27 at 21:36. Limit: restoring a snapshot from rescue media was not tested on this machine.
- The third retirement step was completed on 2026-12-27 with commit `ac04b12`. An ISO built from that commit (run `20261227T213326Z-abda5261-00fe-4a15-a0bf-e5e2d9fcdb6a`) passed bundle validation. The reference VM installed the default option from it, booted to the graphical session, and `mirroros-boot-first` succeeded. Limit: MirrorOS was already first in the VM boot order, so only contract tests cover reordering and the preservation of a foreign entry.
- The T14s then received the same commit through its installed runner, `3412719` (run `89f70d43-cac7-4e04-8851-a05963564fdf`, one Arch update, status `0`, no Limine action). The new runner reports the systemd-boot layout without blockers. Limit: the plan required no restart, so the previous runner closed the run and the machine was not rebooted. The new runner's plan validator accepted that plan, but its `verify` command was not exercised on a run started by the previous runner.

## Decision

- Btrfs with Snapper and systemd-boot becomes the default storage option. Its identifier changes from `btrfs-rescue` to `btrfs-systemd-boot`.
- `ext4-systemd-boot` stays supported and unchanged.
- `btrfs-limine` is retired. New plans cannot select it, and the ISO no longer builds or embeds its packages.
- Plans that use the retired identifiers are rejected and must be regenerated.
- Discovery still recognizes an existing Limine installation, so that replacement mode can reinstall over it. It is a source to replace, never an option to install.
- The ESP stays at 2 GiB. This keeps existing partitions reusable and does not reopen the ESP policy.

### Retirement order

1. Remove Limine from the installer and the ISO.
2. Migrate the existing Limine installation, attended by the maintainer.
3. Remove Limine from maintenance, configure, boot-first, and the package builder.

The third step starts only after the migrated system has booted and resumed from hibernation. Until then, the pinned recipe and the maintenance path of ADR 0039 remain in force for installed systems.

### Migration on a disk shared with another system

The existing installation shares its disk with another system that has its own ESP and Limine entry. The migration must:

- Preserve the current Limine binary before installing systemd-boot. The `Limine MirrorOS` entry uses `\EFI\BOOT\BOOTX64.EFI`, which `bootctl install` overwrites. The preserved copy needs a separate path and firmware entry, and must boot before the migration continues.
- Use `bootctl` with `--esp-path=/boot --variables=no`, and register the MirrorOS entry separately under [ADR 0022](0022-installer-coexistence-and-uefi-boot-entry.md).
- Leave the other system's ESP and firmware entry unchanged. That system remains available from the firmware boot menu, because systemd-boot does not list loaders from another ESP.
- Avoid maintenance and `mirroros-boot-first` while both boot configurations exist. Both tools reject an ambiguous layout.

## Consequences and trade-offs

- ISO builds are shorter and no longer need Gradle or AUR sources for the boot path.
- Restoring `@` from a snapshot requires rescue media. This is the main loss compared with ADR 0009.
- Kernels and initramfs images on the ESP are not part of a snapshot. Recovery may also need to regenerate the initramfs.
- Limine code stays in maintenance until the last retirement step.
- systemd-boot does not by itself provide Secure Boot. That needs a separate decision.

## Replacement or reversal boundary

Revisit this decision if the default option fails a qualification run, if recovery from rescue media proves unreliable, or if booting snapshots from the menu becomes a requirement.

## Required validation

- Installer and ISO: automated tests cover the new default, the renamed identifier, rejection of the retired ones, and recognition of an existing Limine installation. A new ISO installs and boots the default option in the reference VM.
- Migration: the preserved Limine entry, the systemd-boot entry, and the other system's entry all boot. MirrorOS completes one hibernation and resume cycle.
- Last step: maintenance completes on the migrated system before the Limine path is removed.

## References

- [Architecture](../architecture.md)
- [ADR 0003: Storage and Recovery Baseline](0003-storage-and-recovery-baseline.md)
- [ADR 0008: Installation Engine Execution Boundary](0008-installation-engine-execution-boundary.md)
- [ADR 0009: Storage Option Promotion and ESP Size](0009-storage-option-promotion-and-esp-size.md)
- [ADR 0022: Installer Coexistence and UEFI Boot Entry](0022-installer-coexistence-and-uefi-boot-entry.md)
- [ADR 0039: Installed-system Maintenance Boundary](0039-installed-system-maintenance-boundary.md)

## Superseded by

`None`
