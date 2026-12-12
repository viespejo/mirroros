# Installation engine (`install/engine/apply`)

`ENGINE_RUN_FORMAT_VERSION: 4` and `ENGINE_STATE_FORMAT_VERSION: 3`. Version `4` adds engine timing;
readers also accept pre-timing run version `3` without transforming it or inventing durations. Version `3` adds the final configure phase,
its outcome and evidence fields, the outcome `not_configured`, and configure-step progress. Version `2` added the
postconditions phase, the `postconditions` field of the run record, and the outcome `not_verified`; records and
state files of versions `1` and `2` are historical evidence that is neither read nor transformed. `install/engine/apply` applies one approved
[installation plan](installation-plan.md) (format 6) to the confirmed target with the native Arch commands
selected by [ADR 0002](../docs/adr/0002-installation-engine-selection.md). It is an internal boundary: it is
invoked only by the guided assistant after the bound confirmation, the password entry, and the final
revalidation described in [`installation-confirmation.md`](installation-confirmation.md), and it is not a public
command ([ADR 0008](../docs/adr/0008-installation-engine-execution-boundary.md)). There is no `apply`
subcommand, no non-interactive mode, and no flag that bypasses any of those steps.

The engine is a Bash orchestrator (`install/engine/apply`, `install/engine/lib/*.sh`) with two Node ESM helpers:
`load-plan.mjs` (validation, digest, and the step stream) and `engine-record.mjs` (atomic record writing). It
reuses `install/plan/validate-plan.mjs` and `install/plan/digest-plan.mjs`; it has no second hashing
implementation and no `jq` dependency.

Conventions: JSON fields use `snake_case`; fields that do not apply are omitted. No secret value, hash of a
secret, or length hint appears in any document, log, or record of the engine.

## Invocation and inputs

```text
install/engine/apply --plan <file> --digest <hex> --output <dir>
```

| Input | Description |
| --- | --- |
| `--plan <file>` | The `installation-plan.json` of the confirmed `plans/NN/` directory of the run. Read once into memory; the engine works from that copy only. |
| `--digest <hex>` | The digest confirmed by the user. It is integrity binding, not authorization: root on the live system can call the engine directly, and authorization rests on the single tested path of [ADR 0008](../docs/adr/0008-installation-engine-execution-boundary.md). |
| `--output <dir>` | The `engine/` directory of the run. Created with `0700` when missing; it must not already contain `engine-run.json`. |
| fd 3 | The `account_password`, one line, written by the assistant (see [Password](#password)). |
| fd 4 | The inherited installer lock (see [Run exclusion](#run-exclusion)). |

Standard input is `/dev/null`: the engine never prompts and never returns control to ask for anything. An unknown
option, a missing option, or an unreadable plan exits `2` on stderr, before anything else.

Neither `install/plan/policy.json` nor any other mutable source is ever opened by the engine. Its values come
only from the plan's `parameters` and `resolved_at_apply` entries, from values resolved during apply, and from
the engine constants enumerated per kind below. Constants are fixed in code, recorded in `engine-run.json`, and
bound to the plan by the code identity check.

## Run exclusion

The assistant takes a non-blocking exclusive lock on `/run/mirroros/install.lock` (tmpfs) right after its
terminal gate and before its own-mount cleanup, discovery, and run-directory creation, and holds it until the
flow and the engine end. The engine inherits the descriptor as fd 4 and verifies in its first step that fd 4 refers
to that file and that `flock -n` on it succeeds, so it holds the lock. Invoked without fd 4 it opens and tries to
lock the file itself. When another process holds the lock, the engine exits `2` with `install_already_running`
on stderr only: no output directory, no record, and no mount touched. Neither fd 3 nor fd 4 is inherited by the
external commands the engine runs, so a dying engine releases the lock. `discover` and `plan` take no lock.

## Pre-check order

One order, fixed. Steps 1 to 6 write nothing to the target disk; a failure at any of them leaves the disk
untouched and the password discarded.

| # | Step | Failure |
| --- | --- | --- |
| 1 | Inherited or self-taken installer lock (above). | `install_already_running`, exit `2`, stderr only. |
| 2 | Code identity. The plan is read once into memory. The engine reads its own embedded `identity.json` (the same reading as `install/discovery/discover`) and requires the plan's `facts_binding.commit` and `facts_binding.dirty` to equal it. | `engine_version_mismatch`, `blocked`, exit `2`. A missing or unreadable identity is exit `6`. |
| 3 | Plan validation with `validate-plan.mjs` (format 6), digest recomputed and equal to `--digest`, and rejection of any unknown kind and of any operation set or order other than the plan contract's for the plan's storage option and hibernation state. | `digest_mismatch`: `invalidated`, exit `2`. Validator codes pass through: `blocked`, exit `2`. |
| 4 | Keyring ready, without waiting: `pacman-init.service` is `active`. The engine never waits; the wait belongs to live preparation. | `live_keyring_not_ready`, `blocked`, exit `2`. |
| 5 | The password is read once from fd 3 and fd 3 is closed. It must be present, non-empty, a single line, and free of NUL. | `password_unavailable`, `blocked`, exit `2`. |
| 6 | Final block, immediately before the first destructive operation: (a) re-read the disk with the read-only `install/discovery/discover-storage` collector and compare the identity (`path`, `by_id`, `wwn`, `serial`, `model`, `size_bytes`), `current_layout`, and eligibility with the plan by reusing `install/confirmation/compare-safety.mjs`; (b) in whole-disk mode, check occupancy: no partition of the disk is mounted or used as swap, and neither the disk nor its partitions have holders (empty `/sys/block/<dev>/holders` and `/sys/class/block/<part>/holders`, no `lvm`, `crypt`, or `raid*` children in `lsblk`). A leftover mount of the engine's own target mount point on the disk counts as in use. | (a) `target_identity_changed` or `target_layout_changed`, `invalidated`, exit `2`, password discarded. (b) `target_disk_in_use`, `blocked`, exit `2`, with a `next_step` naming what to release manually. |
| 7 | `wipe_disk_signatures` in whole-disk mode, or `wipe_partition_signatures` in replacement mode, is the first destructive operation. | See [Failure](#failure-interruption-and-cleanup). |

In `replace_installation` mode, step 6 also requires the freshly rediscovered installation to equal the
plan's `target.installation`, including its ESP/root binding, identities and sizes. Plan validation enforces
policy minimums and the selected layout requirements. The engine reads `sfdisk --dump` and requires the GPT
identifier, sector size, partition count, and each entry's start, size, type GUID and PARTUUID to match the
reviewed layout before any destructive operation. It records the dump excluding only the selected ESP/root
entries, plus the non-target partition identities. Occupancy checks cover the selected ESP/root; their mounts,
swap use and holders are never released automatically. Unrelated holders are not treated as target holders;
conservative discovery eligibility and candidate rules still apply to the disk.

The engine never unmounts or releases anything outside its own mount point, and it does not unmount at the start
of a direct invocation: the start-of-run cleanup of `/run/mirroros/target` and of a swapfile beneath it belongs
to the assistant (see [`installation-confirmation.md`](installation-confirmation.md#run-exclusion-and-start-of-run-cleanup)).
Anything left mounted by a dead attempt shows up as `target_disk_in_use`, whose `next_step` is to run
`mirroros-install` again.

## Mount point

The target is mounted at `/run/mirroros/target`, created by the engine with mode `0700` on the live tmpfs, owned
by root. Everything beneath it is created by MirrorOS. `/mnt` is not used.

## Execution

Operations run in plan order through a `kind → function` dispatch table, one at a time. A kind absent from the
table is rejected in step 3, never skipped. Native commands run with stdin `/dev/null` and with stdout and stderr
appended to `engine.log`. After each operation the engine checks that operation's immediate effect (the right
column below) and then updates `state.json`.

After `create_partitions` the engine synchronizes before formatting: `blockdev --flushbufs`, `partprobe`, and
`udevadm settle`. Partition device nodes are resolved from the kernel after that, in partition-number order, so
disks named like `nvme0n1` and `vda` are handled alike.

### Operations, values, and checks

The tools used on the live side are the ones the live image already carries (`sfdisk`, `wipefs`, the
filesystem tools, `btrfs-progs`, `arch-install-scripts`, `util-linux`, `e2fsprogs`). Inside the target the
engine uses `arch-chroot` and only tools that `install_packages` has installed, and never a tool before the
operation that installs it.

| Kind | Behavior and engine constants | Immediate-effect check |
| --- | --- | --- |
| `record_disk_partuuids` | Whole-disk only: retain the pre-wipe PARTUUID set from the plan, checked against the final live disk read. Record the set as a constant before wiping. | The plan and current layout already agree. |
| `remove_stale_uefi_entries` | Whole-disk only, after partition creation: use the shared UEFI library to delete only entries referencing the recorded pre-wipe PARTUUIDs. | Unrelated entries and their relative ordering remain unchanged. |
| `wipe_partition_signatures` | Replacement only: `wipefs --all` on the selected ESP and root partition nodes, never the disk. No partition-table write, resize, move or partition creation. | Neither selected partition retains signatures. |
| `format_partitions` | Replacement equivalent of `format_filesystems`, using the selected existing nodes; preserves PARTUUIDs and partition types. | Same filesystem checks; final table/identity comparison below. |
| `register_uefi_boot_entry` | Both modes: run the shared UEFI library from the live environment, then deliver `mirroros-boot-first`. | Exactly one matching entry first, other entries preserved, selected loader and fallback files non-empty, command delivery succeeds. |
| `wipe_disk_signatures` | `wipefs --all` over the partitions of the disk and then the disk itself. | `wipefs` finds no signature on the disk. |
| `create_partition_table` | Write an empty GPT. | The disk reports a `gpt` partition table. |
| `create_partitions` | `sfdisk` with one ESP of `esp_size_bytes` (type EFI System) and one root partition on the remaining space (type Linux filesystem). Then the sync steps above. | Exactly two partitions with the expected sizes and types, both nodes present. |
| `format_filesystems` | FAT32 on the ESP and the plan's root filesystem (`ext4` or `btrfs`) on the root partition, with the label `mirroros` on the root. Resolves `partition_uuids` with `blkid`. | The ESP volume id and the root UUID are well formed; the filesystems are of the planned types. |
| `create_btrfs_subvolumes` | Mount the top-level volume, create the plan's `subvolumes` flat at the top level, unmount. `@swap` exists only when the plan lists it. | Every planned subvolume exists. |
| `mount_target` | ext4: root at the mount point, ESP at `/boot` with `umask=0077`. Btrfs: `subvol=@` at the mount point with the plan's `mount_options`; `@home` at `/home`, `@log` at `/var/log`, `@pkg` at `/var/cache/pacman/pkg`, `@snapshots` at `/.snapshots`, `@swap` at `/swap` only when planned; the ESP at `/boot` with `umask=0077`. | Every planned mount is present beneath the mount point. |
| `install_packages` | `pacstrap -K` with the plan's `packages` followed by its `rule_packages` (one transaction, and no rule or policy is read: the lists come from the plan's parameters), using the live mirrorlist unchanged and with signature verification always on. No reflector, no ranking, no `-M`, no `SigLevel` change. After success the engine records the active `Server =` lines of the target mirrorlist and its SHA-256, and stores the target's `pacman -Q` as `target-packages.txt`. `packages_installed` in `state.json` counts the entries of the target's local package database. | `pacstrap` succeeds; the kernel and initramfs files named by the plan exist under `/boot`; the target mirrorlist equals the live one. |
| `configure_zram`, `configure_memory_reclaim` | Copy the allowlisted asset to the plan's `destination` only when the SHA-256 of the source equals the plan's `source_sha256`; otherwise fail before writing. | The destination's SHA-256 equals `source_sha256`. |
| `generate_fstab` | `genfstab -U` into `/etc/fstab`. For Btrfs, `subvolid=` is removed so a rollback of `@` cannot leave a stale subvolume id; subvolume paths stay. | Every planned mount appears by UUID; no `subvolid=`. |
| `create_swapfile` | Only with hibernation. ext4: `/swapfile` created with `mkswap --file` of `size_mib`. Btrfs: `/swap/swapfile` in `@swap`, created with `btrfs filesystem mkswapfile` (NOCOW), because the swap volume is mounted at `/swap`; the plan's `path` is `/swapfile` for every option and the engine places it there on Btrfs. The fstab line carries `pri=<priority>` (`0`). Resolves `resume_offset`: ext4 from the first physical extent reported by `filefrag`; Btrfs from `btrfs inspect-internal map-swapfile -r`. | `resume_offset` is a positive integer; the swapfile has mode `0600` and the expected size; the fstab line is present. |
| `configure_hibernate_mode` | Only when planned (hibernation enabled and mode `shutdown`): immediately after `create_swapfile`, copy the allowlisted `install/plan/assets/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernate-mode.conf` to `/usr/lib/systemd/sleep.conf.d/60-mirroros-hibernate-mode.conf` beneath the target root, using the same `copy_asset` path as zram: verify `source_sha256` before writing, mode `0644`, root ownership. Never activate it in the live system; `/etc/systemd/sleep.conf.d/` remains for administrator overrides. | The destination's SHA-256 equals `source_sha256`. |
| `configure_locale_time_console` | Enable the plan's `locales` in `/etc/locale.gen` (allow blanks after the comment marker and at the end of commented entries) and run `locale-gen`; write `/etc/locale.conf` from `locale_categories`; write `/etc/vconsole.conf` with `KEYMAP`; link `/etc/localtime` to `timezone`; `hwclock --systohc` for the UTC hardware clock. | The files hold the planned values; the timezone link resolves. |
| `configure_hostname_network` | Write `/etc/hostname`. NetworkManager gets no predefined connection. | `/etc/hostname` holds the hostname. |
| `create_user` | `useradd` with the plan's name, groups, and the shell resolved as `/usr/bin/<shell>`; password set through `chpasswd` (see [Password](#password)). | The user exists in the target with the planned groups and shell and a non-locked password entry. |
| `configure_root_account` | `locked`: `passwd -l root`. `password`: the same password through `chpasswd`. | The root entry is locked, or has a password hash, accordingly. |
| `configure_sudo_sysrq_pacman` | Write the plan's `sudoers` line to `/etc/sudoers.d/10-mirroros-wheel` (mode `0440`, checked with `visudo -cf`); write the plan's `sysrq` line to `/etc/sysctl.d/90-sysrq.conf`; apply `pacman_options` only to the target `/etc/pacman.conf`, never to the live one. | `visudo -cf` passes; each option is active in the target `pacman.conf`. |
| `install_bootloader` | Per option, see [Boot](#boot). | Per option. |
| `install_limine_snapshot_tools` | `btrfs-limine` only, see [Limine](#limine-btrfs-limine). | See there. |
| `configure_snapper` | Btrfs only. Replace the mount of `@snapshots` around `snapper --no-dbus -c root create-config /`, delete the subvolume Snapper created, recreate `/.snapshots` with mode `0750`, and mount `@snapshots` again. Configuration constants: `TIMELINE_CREATE=no`, `NUMBER_CLEANUP=yes`, `NUMBER_LIMIT=10`. Root only, `@` only, no timeline, no `@home` configuration. `snap-pac` stays installed; the engine runs package transactions after this point with `SNAP_PAC_SKIP=y` when they happen inside the chroot. | `/etc/snapper/configs/root` holds the constants as `KEY="value"` lines; `/.snapshots` is the `@snapshots` subvolume. |
| `enable_services` | `systemctl enable` inside the chroot of the plan's `services` (NetworkManager, the time sync service, `fstrim.timer`) plus the option's services: `systemd-boot` options `systemd-boot-update.service`; both Btrfs options `snapper-cleanup.timer` (and `snapper-timeline.timer` disabled); `btrfs-limine` also `limine-snapper-sync.service` (and not `systemd-boot-update.service`). | `systemctl is-enabled` agrees for every service. |
| `create_baseline_snapshot` | Btrfs only. `snapper --no-dbus -c root create --type single --description "post-install baseline"`. | The snapshot is listed. |
| `sync_limine_snapshot_entries` | `btrfs-limine` only, see [Limine](#limine-btrfs-limine). | See there. |

Before completing the final `register_uefi_boot_entry` operation, replacement mode re-reads `sfdisk --dump` and `lsblk` without writing.
The GPT entries must still agree with the reviewed plan, and the filtered table and non-target partition
identities must equal the pre-run record. A mismatch fails the run; this is not a byte-level checksum of
non-target contents. The engine then runs the [postconditions phase](#postconditions) before terminal cleanup.

`engine-run.json` records every constant used, per kind, so that a run can be understood without the source at
that commit.

Apply-time values are validated when resolved: UUIDs and volume ids are well formed, and `resume_offset` is a
positive integer. A malformed value fails the operation that resolved it.

### Password

The engine reads fd 3 exactly once, in step 5, into a local non-exported variable, then closes the descriptor.
It reaches the target only on stdin of `chpasswd`, run inside the chroot, through a pipe fed by the `printf`
builtin: `create_user` sends `<user>:<password>`; `configure_root_account` sends `root:<password>` only when the
plan's mode is `password`. The target's `shadow` hashes it with its default method; no hashing happens on the live
side. The value is never placed in argv, in an exported variable, in a file, in `engine.log`, in
`engine-run.json`, or in terminal output. `xtrace` is never enabled. The variable is unset after its last use or
when the engine ends. A password is never retried or re-read.

### Boot

**`ext4-systemd-boot` and `btrfs-rescue` (systemd-boot).** `install_bootloader` runs `bootctl install
--esp-path=/boot --variables=no` inside the chroot and writes:

- `/boot/loader/loader.conf` with `default mirroros.conf`, `timeout` from the plan's `bootloader_options.timeout`,
  and `editor no` when `bootloader_options.editor` is `false` (`yes` otherwise).
- `/boot/loader/entries/mirroros.conf`: `title MirrorOS`, `linux /vmlinuz-linux`, `initrd /initramfs-linux.img`,
  and `options` set to the plan's `kernel_cmdline` with `<root>` replaced by the root UUID and, only when
  hibernation is enabled, `<resume_offset>` replaced by the resolved offset. For `btrfs-rescue` the options also
  carry `rootflags=subvol=@`. `zswap.enabled=0` is always present.
- When `bootloader_options.fallback_entry` is `true`, `/boot/loader/entries/mirroros-fallback.conf` with the title
  `MirrorOS (fallback initramfs)` and `initrd /initramfs-linux-fallback.img`, with the same options. Before
  writing that entry, the engine writes `/etc/mkinitcpio.d/linux.preset` with `ALL_kver="/boot/vmlinuz-linux"`,
  `PRESETS=("default" "fallback")`, `default_image="/boot/initramfs-linux.img"`,
  `fallback_image="/boot/initramfs-linux-fallback.img"`, and `fallback_options="-S autodetect"`, then runs
  `mkinitcpio -p linux` inside the target. This preserves the distribution's default hooks and makes both image
  generation and future kernel-update regeneration independent of whether the shipped preset includes fallback.

Check: the files exist with the expected content, no `resume=` or `resume_offset=` appears when hibernation is
disabled, and `bootctl status` inside the chroot reports the loader installed. The initramfs policy is the
distribution's default mkinitcpio hooks without UKI (`mkinitcpio-default-hooks-no-uki`).

### Explicit UEFI registration and installed recovery command

[ADR 0022](../docs/adr/0022-installer-coexistence-and-uefi-boot-entry.md) governs both modes.
`register_uefi_boot_entry` runs after the loader's files have been deployed (after snapshot entry synchronization
for Limine). The engine sources `operations/lib/uefi-boot-entry.sh` from its code root and uses the live
`efibootmgr`, not a chroot invocation. It resolves the ESP PARTUUID with `blkid` and its partition number with
`lsblk`; replacement additionally checks both against the approved identities. Limine uses `Limine MirrorOS`
and `\EFI\BOOT\BOOTX64.EFI`; systemd-boot uses `MirrorOS` and
`\EFI\systemd\systemd-bootx64.efi`. Both keep `EFI/BOOT/BOOTX64.EFI`.

Lookup uses PARTUUID plus loader path. Duplicates fail without NVRAM mutation. Missing entries are created
with `--create-only`, then explicitly placed first while the remaining BootOrder entries retain their relative
order. No whole-NVRAM operation is allowed. Deletion is limited to the whole-disk pre-wipe PARTUUID set.
The engine records the ESP PARTUUID, loader path, label, resulting BootOrder and delivered command path as
`register_uefi_boot_entry` constants. See [boot-first](boot-first.md) for shared-library semantics.

Before postconditions, the engine delivers `operations/boot-first` (0755) and
`operations/lib/uefi-boot-entry.sh` (0644) under `/usr/local/lib/mirroros/operations/`, root-owned, with
`/usr/local/bin/mirroros-boot-first` linked to the command. This independent delivery leaves the existing
configure delivery and invocation unchanged. There is no automatic BootOrder service.

### Limine (`btrfs-limine`)

The plan's order is `install_bootloader`, `install_limine_snapshot_tools`, `configure_snapper`,
`enable_services`, `create_baseline_snapshot`, `sync_limine_snapshot_entries`. Responsibilities are split as
follows, and no operation invokes a Limine or snapshot tool before `install_limine_snapshot_tools` installs it.

- **`install_bootloader`** writes only `/etc/default/limine`: `ESP_PATH="/boot"`, `SKIP_UEFI=yes` (the binary
  goes to the fallback path and package hooks create no firmware entry; the engine registers it explicitly later), and `KERNEL_CMDLINE` set to the plan's
  `kernel_cmdline` (resolved as above) plus `rootflags=subvol=@`, written as the `KERNEL_CMDLINE[default]`
  array entry the tool reads. It deploys no EFI binary, runs no tool, and
  verifies only the content of that file.
- **`install_limine_snapshot_tools`** reads `/usr/local/lib/mirroros/packages/packages.json` of the running
  artifact and verifies the SHA-256 of every listed package file against it, before installing anything. A
  missing or invalid manifest, or a mismatching hash, ends the run `failed` with `engine_asset_mismatch`, exit
  `6`, without installing. It then writes `/etc/mkinitcpio.conf.d/10-mirroros-limine.conf` with
  `HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block filesystems sd-btrfs-overlayfs fsck)`
  immediately before `pacman -U` of the verified packages inside the chroot with `SNAP_PAC_SKIP=y`. Their runtime
  dependencies come signed from the official repositories; signature verification is never disabled. The
  package transaction regenerates the initramfs, deploys the EFI binary to the fallback path, and writes the
  normal entries of the Limine configuration. The engine then verifies, and fails without trying any other
  mechanism when something is missing:
  - `/boot/EFI/BOOT/BOOTX64.EFI` exists and is not empty;
  - the Limine configuration `/boot/limine.conf` written by the tool contains a normal entry (above the
    `//Snapshots` line) whose `cmdline:` carries `root=UUID=<root>`, `rootflags=subvol=@`, `zswap.enabled=0`,
    and `resume=` and `resume_offset=` only when hibernation is enabled, and a global `timeout:` equal to the
    plan's `bootloader_options.timeout`;
  - the kernel and initramfs files that entry references (`path:` and `module_path:` lines of the form
    `boot():/<machine-id>/linux/...`) exist on the ESP;
  - no unified kernel image exists on the ESP.

  The `/boot/vmlinuz-linux` and `/boot/initramfs-linux.img` files that `pacstrap` leaves on the ESP are not
  referenced by the Limine entries and are neither verified nor removed.

  The engine never calls `limine-update`, never deploys the EFI binary itself, and never writes `limine.conf` by
  hand.
- **`configure_snapper`** and **`enable_services`** behave as for `btrfs-rescue` plus the service constant above.
- **`sync_limine_snapshot_entries`** runs `limine-snapper-sync` after the baseline and verifies at least one
  snapshot entry that points to the baseline snapshot, and that the files it references exist. The snapshot
  entries are written by the tool below the `//Snapshots` line, with `rootflags=subvol=/@snapshots/<N>/snapshot`
  and kernel and initramfs copies under `/boot/<machine-id>/limine_history/`. The service needs `inotifywait`
  (package `inotify-tools`, part of the option's `additional_packages`) to stay active.

The configuration path, the entry syntax, and the behavior described above were observed against the pinned
packages in a development check before this option was implemented.

#### Mapping of `bootloader_options`

| Option | systemd-boot | Limine |
| --- | --- | --- |
| `timeout` | `timeout` in `loader.conf`. | Applies through the tool's default (3 seconds): the engine verifies that the `timeout:` of the generated configuration equals the plan's value and fails the operation otherwise; it does not rewrite the file. |
| `editor` | `editor no` when `false`. | Does not apply: the pinned tools offer no supported key for it, so the Limine menu editor stays enabled. The engine records `not_applicable_to_limine`. |
| `fallback_entry` | A second entry using the fallback initramfs. | Does not apply as an extra entry: the fallback-path binary on the ESP and the snapshot entries are the recovery path of this option, and the pinned tools write no fallback-initramfs entry. The engine records `not_applicable_to_limine`. |

## Evidence and state

The engine writes its own evidence inside `--output` (the run's `engine/`), with `0700` directories and `0600`
files. Configure writes separate evidence inside the target (see [Configure phase](#configure-phase)).

| Path | Content |
| --- | --- |
| `engine.log` | Plain text, no ANSI sequences, no secret. Each operation or fixed phase starts with a `== <id> ==` header; configure output includes `== <k>/<total> <step> ==` markers; the native stdout and stderr of every command follow, and each logged command line is its argv. Commands that receive the password on stdin are logged by name only. |
| `state.json` | Progress for the assistant; rewritten atomically after each change. |
| `engine-run.json` | The run record, written atomically at the end and on every terminal path. |
| `partition-table-before.sfdisk`, `partition-table-after.sfdisk` | Replacement only: read-only GPT dumps before and after execution. |
| `untouched-partitions-before.json`, `untouched-partitions-after.json` | Replacement only: filtered dumps and non-target identities compared by the engine; the before record is also retained in `constants.precheck.untouched_partitions` as JSON text. `constants.format_partitions.untouched_partitions_verified` is `true` text only after a matching final comparison. |
| `target-packages.txt` | The target's `pacman -Q` after `install_packages`. A description, not a pinning policy. |
| `configure/configure-run.tsv`, `configure/packages.tsv`, `configure/sources.tsv` | Copies of the native configure records from this invocation, when available. Only these regular, non-symlink files are retained; no arbitrary target content or temporary files. Existing VM collection retains them recursively. Copy failures are diagnostic and never replace the configure outcome. |

Each JSON file is written to a temporary file in the same directory, re-read, validated, and renamed.

### `state.json`

| Field | Description |
| --- | --- |
| `format_version` | Always `3`. |
| `status` | `running`, `installed`, `not_verified`, `not_configured`, `failed`, `blocked`, or `invalidated`. |
| `current` | The `id` of the running operation, `postconditions`, or `configure`; omitted when none is running. |
| `index` | One-based current position, or the number completed at the end. For `N` plan operations: postconditions use `N`, configure and terminal `installed` use `N+1`. |
| `total` | Number of operations of the plan plus one for configure; postconditions add no progress unit. |
| `operations` | In plan order: `id`, `description` (from the plan), and `status` (`pending`, `running`, `completed`, or `failed`). |
| `packages_installed` | Present only while `install_packages` runs: the count of installed packages. An informational count, never a fraction. |
| `configure_step` | Optional string: the current capability path from a configure marker. |
| `configure_position` | Optional string `k/total`, with positive integers and `k` no greater than `total`. |
| `updated_at` | RFC 3339 time of the last update. |

### `engine-run.json`

| Field | Description |
| --- | --- |
| `format_version` | New writers emit `4`; readers also accept `3`. |
| `timing` | Required in version `4`: `total` measurement and reached `intervals`; absent in legacy version `3`. |
| `started_at`, `finished_at` | RFC 3339 times. |
| `plan_digest` | The digest of the plan that was applied. |
| `code_identity` | `commit` and `dirty` of the running artifact. |
| `storage_option`, `hibernation` | From the plan. |
| `outcome` | `installed`, `not_verified`, `not_configured`, `blocked`, `invalidated`, or `failed`. |
| `exit_status` | The exit status of the engine. |
| `reasons` | Structured reasons as in [Reasons](#reasons); may be empty. |
| `completed`, `not_started` | Operation ids. |
| `failed_operation` | Present on failure: `id`, `command` (argv, non-secret), and `child_exit_status` (the original status). |
| `resolved` | Apply-time values: `partition_uuids` and, when hibernation is enabled, `resume_offset`. |
| `postconditions` | The result document of [`installation-postconditions.md`](installation-postconditions.md#result), stored unchanged. Present when the postconditions phase ran, that is, when every operation completed; absent for `blocked`, `invalidated`, and for a `failed` run that stopped earlier. |
| `configure_outcome` | Integer configure outcome: `0` for `installed`, `2`–`6` for `not_configured`; absent when the phase was not reached. |
| `configure_failed_step` | String on `not_configured`: the failed capability path, or empty if no step was reached. |
| `configure_evidence` | String on `not_configured`: target-relative evidence directory under `/var/log/mirroros/configure/`, or empty when evidence could not be created. |
| `mirrors` | `servers` (the active `Server =` lines) and `mirrorlist_sha256`. |
| `constants` | The engine constants used, per kind. |
| `constants.install_limine_snapshot_tools.package.<name>` | `btrfs-limine` only: the `version` and `sha256` of each verified package. The AUR and upstream pins stay in the embedded `packages.json` and the artifact metadata. |
| `cleanup` | The cleanup actions taken and their results; present when cleanup ran. |

The record contains no secret and no value derived from one.

### Engine timing

The `timing` shape and safe availability reasons are the same as
[guided timing](installation-confirmation.md#guided-timing): a `total` measurement plus an `intervals` array.
Engine intervals have `id` and `measurement`, without guided interaction classification. Values use integer
milliseconds at 10 ms effective resolution from the first `/proc/uptime` value; no wall-clock fallback or
per-sample external process is used. Measurement failure produces `unavailable` with a fixed safe reason and
no `duration_ms`, never a fabricated zero. Supported legacy run version `3` has no timing fields.

The total starts after argument validation, before the lock, and stops after terminal cleanup and before final
record serialization. `prechecks` contains lock acquisition, output setup, identity, plan loading and validation,
keyring, password-channel validation, and the final read-only block. Its identifiable nested subintervals are
`precheck.lock`, `precheck.identity`, `precheck.plan`, `precheck.keyring`, `precheck.password`, and
`precheck.final_block`. No password-derived value is measured or recorded. Early argument or lock rejection
continues to write no record.

Each `operation.<plan-operation-id>` starts before its state update and ends after its operation and immediate
effect checks. `postconditions` includes checking and validation of the result. `configure` includes recovery
code delivery, the configure invocation, progress/evidence handling, and retention of its native records.
`cleanup` covers the existing best-effort swapoff/unmount cleanup, including an empty cleanup attempt.
Reached intervals close on handled failure or signals; unstarted phases and operations have no entry and no
duration. Blocked/invalidated runs still do not run cleanup.

These are nested measurements: `precheck.*` is inside `prechecks`, configure's own total and steps are inside
engine `configure`, and all engine phases are inside engine total and guided `engine`. Never add nested totals
together. Phase sums can differ from their parent because of orchestration overhead and quantization.
No deadline, trap, exit status, readiness requirement, secret channel, or presentation changes. Hard kills and
unwritable evidence gain no persistence guarantees.

## Reasons

Every reason uses the architecture's structured error shape: `code`, `stage` (`engine`), `operation` (the
operation or pre-check step), `message`, `next_step`, and `child_exit_status` (only when a child exists).

| Code | Outcome and exit | Condition |
| --- | --- | --- |
| `install_already_running` | exit `2`, stderr only | Another process holds the installer lock. |
| `engine_version_mismatch` | `blocked`, `2` | The plan's code identity differs from the engine's own. `next_step`: generate a new plan with this artifact. |
| `digest_mismatch` | `invalidated`, `2` | The plan fails its digest or differs from `--digest`. |
| Validator codes | `blocked`, `2` | The plan fails `validate-plan.mjs` or the operation set and order rules; the code passes through, including unknown kinds. |
| `live_keyring_not_ready` | `blocked`, `2` | `pacman-init.service` is not active when the engine checks. |
| `password_unavailable` | `blocked`, `2` | fd 3 is missing, empty, multi-line, or invalid. |
| `target_identity_changed` | `invalidated`, `2` | The disk behind the plan's path no longer matches the confirmed identity. The password is discarded. |
| `target_layout_changed` | `invalidated`, `2` | The disk's layout or eligibility changed. The password is discarded. |
| `target_disk_in_use` | `blocked`, `2` | A partition is mounted or used as swap, or the disk has `lvm`, `crypt`, or `raid*` holders. |
| `engine_asset_mismatch` | `failed`, `6` | A configuration asset or a prebuilt package fails its hash, or the Limine manifest is missing or invalid. Nothing is written or installed from it. |
| `stage_failed` | `failed`, `5` | An operation failed or its immediate-effect check failed; `operation` names it and `child_exit_status` keeps the original status. |
| `postcondition_failed` | `not_verified`, `4` | The postconditions suite finished with at least one failed check. `operation` is `postconditions`; `message` names the first failed check by its id and states what was expected and observed (the non-secret `detail`); `next_step` states that the installed system must not be relied on, that the run directory holds the full result, and that a new installation attempt is a new run. One reason per failed check, in suite order. |
| `engine_interrupted` | `failed`, `128+n` | A signal arrived outside the configure phase. Configure interruptions use `not_configured` and the configure fields instead. |

## Exit statuses

| Status | Meaning |
| --- | --- |
| `0` | `installed`: every operation of the plan completed with status `0`, its apply-time values were validated, every base postcondition passed, and configure returned `0`. |
| `2` | `blocked` or `invalidated` before the first destructive operation, or an argument error. The disk is untouched. |
| `4` | `not_verified`: every operation completed but at least one base postcondition failed. `not_configured`: base postconditions passed but configure returned `2`–`6`. Neither reports success; normal cleanup unmounts the target and retains records. |
| `5` | An external tool failed unexpectedly, including a postconditions checker that did not return a valid result. |
| `6` | Damaged code, embedded identity, configuration asset, or prebuilt package. |
| `128+n` | Termination by signal `n` outside the configure phase. |

Exit `4` is allowed only for `not_verified` and `not_configured`: the base operations completed, but verification
or environment configuration did not establish readiness. A configure command failure is recorded as
`not_configured`/`4`, preserving its own outcome rather than reporting an engine operation failure.
`not_verified` is never converted into `installed` or into `5`.

## Postconditions

After the last operation of the plan completes and before any terminal cleanup, the engine sets `state.json`
`current` to `postconditions` and runs, while the target is still mounted at `/run/mirroros/target`:

```text
install/postconditions/check --plan <plan> --digest <digest> --target-root /run/mirroros/target
```

The component is read-only and is defined in [`installation-postconditions.md`](installation-postconditions.md);
the engine passes it no password, no apply-time value, and no policy. The engine validates the returned result
document and stores it in `engine-run.json` `postconditions`.

| Checker status | Engine result |
| --- | --- |
| `0` | Continue to the configure phase; do not report `installed` yet. |
| `4` | Outcome `not_verified`, exit `4`, with one `postcondition_failed` reason per failed check. |
| Any other status, a missing or invalid result | Outcome `failed`, exit `5`, reason `stage_failed`, operation `postconditions`, with the checker's status in `child_exit_status`. |

The engine runs its terminal cleanup after configure when the checker passes, or immediately when the checker
fails or returns an invalid result: `swapoff` of an active swapfile beneath the
mount point and `umount -R` of the mount point, recorded in `cleanup`. A `not_verified` run therefore leaves the
target disk written and unmounted, with the engine records under `--output`. There is no retry of the phase, no
repair of a failed check, no remounting by the assistant, and no resume.

The user-facing message for `installed` states "Base system verified and graphical environment configured."
It never claims that the installed system was booted or that every capability works. For `not_verified` the
message states that installation finished but could not be verified, names the failed check, and states that the
disk was modified.

## Configure phase

Only after the base postconditions pass, while the target remains mounted and the installer lock held, the
engine sets `current` to `configure`. This is a fixed engine phase, not an installation-plan operation; it is
bound to approval through the artifact's code identity and does not change the plan schema or format.

Before invoking configure, the engine publishes `operations/configure`, `operations/lib/lifecycle-discovery.sh`,
`operations/lib/timing.sh`, `capabilities/`, and `identity.json` from its embedded code into a root-owned
revision under `/usr/local/lib/mirroros/revisions/`. A clean medium uses its recorded commit as the directory
name; a dirty medium uses an inexact `installer-` identifier and retains its recorded identity. Directories
and executables are `0755`, other files `0644`. The engine publishes `current` with an atomic link replacement
and points `/usr/local/bin/mirroros-configure` to `/usr/local/lib/mirroros/current/operations/configure`.
The initial copy is available for recovery even if the first configure fails. Subsequent revision changes
are governed by the [maintenance contract](maintenance.md), not by an automatic synchronization.

The engine invokes its live embedded entry point, not the target copy:

```text
operations/configure --target-root /run/mirroros/target --user <create_user user_name>
```

Standard input is `/dev/null`, and neither fd 3 nor fd 4 is inherited. Helpers enter the target through
`arch-chroot` for package, user, and unit commands; package transactions use `SNAP_PAC_SKIP=y` to avoid
installation-time snap-pac snapshots. SDDM is enabled, never started. See the
[configure procedure](../docs/procedures/configure.md) for validation and helper boundaries.

The boot files described in [Boot](#boot) and [Limine](#limine-btrfs-limine) are the base installation: the
postconditions verify them exactly before configure runs, and neither the approved plan, its `kernel_cmdline`,
nor the base policy changes afterwards. The configure step `system/boot-splash` then applies an additive overlay
that configure owns and verifies ([ADR 0014](../docs/adr/0014-native-login-and-boot-presentation.md),
[greeter and Plymouth procedure](../docs/procedures/greeter-plymouth.md)): `quiet` and `splash`, each once, appended
to the normal systemd-boot entry or to `KERNEL_CMDLINE[default]` in `/etc/default/limine`, with every other
parameter kept (the systemd-boot fallback entry and existing Limine snapshot entries keep the base command line);
`/etc/mkinitcpio.conf.d/90-mirroros-plymouth.conf` with the `plymouth` hook inserted into the recognized hook
sequence; and boot images regenerated by `mkinitcpio -p linux` or `limine-update` inside the target. The engine
itself still never calls `limine-update` or rewrites a boot entry. A configured system therefore holds the base
plus this overlay; the base checks are not relaxed to accept it and are not rerun after configure.

Combined output is appended line by line to `engine.log`. Markers `== <k>/<total> <step> ==` update the optional
`configure_step` and `configure_position` state fields. The engine locates evidence created by this invocation
under the target's `/var/log/mirroros/configure/` and reads the failed step from `configure-run.tsv`.

Outcome `0` continues to `installed`/`0`. Outcomes `2`–`6` end `not_configured`/`4`, recording
`configure_outcome`, `configure_failed_step`, and `configure_evidence`. This outcome requires passed base
postconditions and no pending plan operation. Code-copy failure is recorded with configure outcome `6`;
step and evidence strings can be empty when failure precedes their creation. Normal cleanup runs on every
terminal path. Configure never runs after a failed base postcondition, and no live-medium retry is offered:
boot the installed system, log in at the console, and run `sudo mirroros-configure`.

During configure, SIGINT, SIGTERM, and SIGHUP reach configure in the engine's process group. The engine does not
invoke its normal `on_signal` path or forward a duplicate signal: it waits for configure to finish before
cleanup and records `not_configured` with configure's outcome (`3` for SIGINT; `5` for SIGTERM or SIGHUP).
An unhandled child signal status is normalized correspondingly; other unexpected child statuses become `6`.

## Failure, interruption, and cleanup

The sequence is linear, so the first failing operation stops every later one. `engine-run.json` keeps the original
status, the failed operation, the child command, and the completed and not-started operations. Nothing hides or
overwrites the original failure.

When the failure happens after `wipe_disk_signatures` or `wipe_partition_signatures` started, the user-facing message states that the disk was
partially modified and that installation did not complete. A failure before that point states that the disk is
untouched.

On a failure or a signal the engine runs best-effort, non-destructive cleanup: `swapoff` of an active swapfile
beneath the mount point and `umount -R` of the mount point. It never wipes again, never undoes changes, and never
touches a mount outside its own. A cleanup failure is recorded without masking the original error.

Outside the configure phase, SIGINT, SIGTERM, and SIGHUP received by the engine run that cleanup and end the run `failed` with
`engine_interrupted` and the status `128+n`. The assistant starts the engine in its own process group, forwards
those signals to it during the engine phase, and waits for its cleanup.

There is no automatic retry and no resume from an operation. Retrying is a new run: `mirroros-install` cleans its
own leftovers, rediscovers the disk (which now shows the new layout), generates a new plan, and requires a new
confirmation and password.

## Out of scope

Runtime readiness verification after the first boot (Epic 5), encryption, Secure Boot, unified kernel images, kernels other
than `linux`, an offline package repository, and a read-only factory snapshot are not part of the engine.
`SigLevel = Never` is not used anywhere.
