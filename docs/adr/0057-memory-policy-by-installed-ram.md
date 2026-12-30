# ADR 0057: Memory Policy by Installed RAM

## Identifier and title

- **Identifier:** `0057`
- **Title:** Memory Policy by Installed RAM

## Status

`Accepted`

The maintainer accepted this decision on 2026-12-29 at the plan 01-09 ADR checkpoint. Implementation and validation
remain with that plan.

## Date

`2026-12-29`

## Context and question

[ADR 0007](0007-zram-and-hibernation-policy.md) fixes one set of zram and sysctl values for every machine. The installer
writes them once, so an installed system never receives a later change. The values suit 16 GB of RAM but are oversized on
64 GB. Nothing protects the desktop session when memory runs out, and the swapfile that serves hibernation is also
active as fallback swap, which can freeze the desktop while applications wait for the disk.

Which memory settings does each machine receive, which component owns them, and what happens when memory runs out?

## Constraints and decision criteria

- One path must serve new installations and installed systems.
- Values depend on the detected RAM or GPU type, never on the target identity.
- Memory pressure must close an application, not the session or the lock screen.
- Hibernation remains an essential capability. A failure while changing its swap setup must keep the current behavior.
- Local edits and administrator overrides in `/etc` keep precedence.
- Native systemd and kernel mechanisms are preferred over project-owned services.
- The shared notification sender keeps rejecting executable actions.

## Alternatives considered

- **Keep the ADR 0007 values.** No work, but installed systems stay without updates or protection.
- **Values per target under `targets/`.** Allows hand-picked numbers, such as a 48 GB GPU limit for the Framework, but
  ties a RAM decision to a machine identity.
- **Keep the installer as a second writer.** Two owners of one file can disagree.
- **Swappiness 100 on every machine.** Simpler, but on large machines it compresses applications as readily as it drops
  stale file cache.
- **zstd on every machine.** Compresses better, but swap-in is slower than with lzo-rle.
- **Keep the swapfile as fallback swap.** Gives more total memory, but disk waits can freeze the desktop and keep
  pressure from holding long enough for `systemd-oomd` to act.
- **No application cap until a test shows the need.** Avoids limiting legitimate work, but leaves bursts that are too
  fast for `systemd-oomd` uncontained.
- **A swap-use trigger for `systemd-oomd`.** Would often choose an idle browser instead of the cause.
- **GPU limit on the kernel command line.** Works in Omarchy through its own tool. MirrorOS has no such tool and would
  have to edit the boot entry directly.
- **An agent diagnosis from crash notices.** Needs an exception to the sender's security boundary; left for separate work.

## Evidence

- **Decision record:** DEC-001 to DEC-023 of the
  [interview log](../technical-interviews/memory-policy-by-ram_log.md). DEC-006 replaces the rejection of the application
  cap in DEC-004, and DEC-014 replaces DEC-005.
- **Laptops, 2026-12-29:** the installer's zram and sysctl files matched the repository assets by SHA-256 on both. Swap
  was empty, `systemd-oomd` was disabled and no slice had a memory limit or protection. `hyprlock` ran inside
  `hypridle.service`, under `app.slice`. The journals held 16 core dumps on the T14s and 37 on the Framework, and no
  out-of-memory kills.
- **Huge pages, same day:** they held 252 of 331 MiB of the shell's anonymous memory on the T14s and 236 of 348 MiB on
  the Framework. The saving from changing the policy is not measured.
- **Prior art:** the values and most mechanisms come from [Omarchy](https://github.com/omacom/omarchy) (`MIT`), read at
  `004bdadef`. The upstream commits that explain them include `748159d4a` (RAM tiers), `1033753dc` (self-scoped
  applications) and `636d11a4e` (hibernation-only swapfile). Its reasoning is not a MirrorOS measurement.
- **Not available yet:** no pressure test, hibernation cycle or workload comparison has run with this policy.

## Decision

### Values by RAM

`operations/configure` reads `MemTotal` from `/proc/meminfo` and fails before any change if it is missing.

| `MemTotal` up to | zram algorithm | `vm.swappiness` | `vm.watermark_scale_factor` |
| --- | --- | --- | --- |
| 17825792 KiB (16 GB machines) | zstd | 100 | 125 |
| 35651584 KiB (32 GB) | lzo-rle | 60 | 50 |
| 71303168 KiB (64 GB) | lzo-rle | 60 | 25 |
| No limit | lzo-rle | 60 | 10 |

On every machine:

- `zram-size = min(ram, 16384)`, with `options = discard=pages`. The zram priority stays 100.
- `vm.page-cluster = 0` and `vm.watermark_boost_factor = 0` do not change.
- Transparent huge pages use `enabled=madvise`, `defrag=defer` and `khugepaged/defrag=0`, set at boot through
  `tmpfiles.d`. The change is withdrawn if the measured saving is negligible.

### Ownership

- Configure is the only owner of the zram and memory sysctl files, at their current `/usr/lib` paths. It adopts the
  installer's unmodified files by SHA-256. It keeps a locally edited file and reports the conflict.
- On a running system the sysctl values apply at once. The zram and huge page changes wait for the next boot, because
  recreating zram would disable swap in use.
- The installer drops `configure_zram` and `configure_memory_reclaim` with their assets, policy keys, checks and review
  text. Installation plans move to format 8, and format 7 is rejected with regeneration guidance.
- The installer still installs `zram-generator`, sets `zswap.enabled=0`, creates the optional swapfile and binds the
  plan to `memory_total_bytes`.

### Session protection

- These services run in `session.slice`: the shell, `hypridle` with `hyprlock`, `gnome-keyring-daemon`,
  `gcr-ssh-agent`, `gpg-agent`, `xdg-desktop-portal-gtk`, the power watch, the Bluetooth agent and both clipboard
  watchers.
- `MemoryMin=1G` is delegated through `user.slice`, `user-.slice`, `user@.service` and `session.slice`. It protects
  memory from reclaim and does not prevent a kill by the kernel.
- `systemd-oomd` acts only on `app.slice`, after 60% memory pressure for 10 seconds, without a swap-use trigger. It is
  enabled last and is not started in the current session, whose lock screen is still a candidate. Pressure tests may
  change these two numbers.
- Programs that the user opens run in `app-graphical.slice`. The wallpaper folder, links from notifications,
  screenshots and Reel move to the normal application launch.
- **Amended 2026-12-29, approved by the maintainer after the VM pressure tests:** Hyprland, the shell and `hypridle` with
  `hyprlock` use `OOMScoreAdjust=100`, and applications keep the user manager's 200, so the kernel closes an application
  first. Applications would inherit the lower value from the session, so MirrorOS opens all of them through one command,
  `mirroros-launch`, which restores 200 and runs `uwsm app`. With equal scores, many small processes made the kernel kill
  the shell and Hyprland. This lowers the risk and does not guarantee survival, for example of a shell with a large leak.

### Application containment

- From 58720256 KiB of `MemTotal`, `app-graphical.slice` has `MemoryMax` of `MemTotal` minus 11264 MiB and
  `MemorySwapMax` of 8192 MiB. Below that threshold MirrorOS sets no aggregate cap.
- Applications that create their own scope, such as Chrome, stay inside that slice.
- `foot` and tmux pane scopes use `OOMPolicy=continue`, so a kernel kill of one process leaves the rest of the terminal
  running. `systemd-oomd` still closes a whole scope. The tmux server stays where it is unless the pressure tests close it.

### Notices

- A user service in `session.slice` follows the journal and announces `systemd-oomd` kills, kernel memory kills and
  crashes of this user's programs.
- It uses the shared sender with its default application name, so notices bypass Do Not Disturb. It shows at most one
  per minute and application.
- Crashes that follow a memory kill or belong to the end of the session show no notice.
- A crash notice shows the `coredumpctl info` command as text and offers no executable action.

### Swapfile only for hibernation

- With hibernation enabled, the swapfile is active only while hibernating. zram is the only everyday swap.
- A oneshot service enables the swapfile before hibernation and disables it afterward. A `systemd-logind` drop-in allows
  hibernation to start while the swapfile is off. That setting also skips the check for enough space, so in that case the
  kernel must reject the hibernation.
- Only configure makes this change, in this order: the service, the logind drop-in and `/etc/fstab` last. It changes only
  the exact line that the installer wrote for `/swapfile` or `/swap/swapfile`, adds `noauto`, keeps a copy and replaces
  the file atomically. It reports an edited line and leaves it unchanged.
- The change applies at the next boot. Configure never runs `swapoff`.
- If activation fails, the machine does not enter sleep. Cancellation or failure triggers cleanup of the swap enabled
  for that attempt. Swap that an administrator enabled is never disabled.
- If cleanup fails, the swapfile stays active, the state is logged and announced, and the next cycle retries it without
  a manual reset.
- These changes must reach a machine together with the new swappiness, or after it.

### GPU memory limit

- On machines with only integrated graphics, `ttm.pages_limit` is `MemTotal` minus 8 GiB, rounded down to whole GiB.
  Nothing is delivered with a discrete AMD GPU, an unknown GPU or a result that does not exceed the kernel default.
- Configure delivers it through `modprobe.d` and rebuilds the boot image through the existing boot-splash step, only
  when the file changes or is withdrawn.

### Relationship to ADR 0007

This ADR partially supersedes ADR 0007. It replaces:

- **Clause 9:** the role of the swapfile as active, lower-priority fallback swap. Priority 0 in the installer's line does
  not change.
- **Clauses 11 and 12:** the zram size and the single algorithm. The values are still not editable in the installer.
- **Clause 14:** the swappiness and watermark scale values, and the exclusion of a project-owned service, only for the
  services named here.
- **Clauses 15 to 17:** installer ownership of both files, their two operations and the asset hashes in the plan.
- **Clause 18:** the current plan format, now 8.

Optional hibernation, swapfile sizing, `zswap.enabled=0`, the explicit `zram-generator` package and the RAM binding of
the plan stay in force. The live ISO memory policy does not change.

### Exclusions

This decision adds no slice or program for models, no change to firmware settings, `pm_async` or `HibernateMode`, and no
qualification of either laptop.

## Consequences and trade-offs

- Installed systems receive memory changes through normal maintenance, and a RAM upgrade selects new values at the next
  configure run.
- The figure for used memory falls more than the memory really freed, because part of the difference is the reclaim
  margin.
- **Less total memory:** without disk swap, applications close earlier under heavy load instead of slowing down, mostly
  on the T14s.
- **Smaller margins on large machines** leave less room for very fast allocation bursts.
- **The cap limits legitimate work:** graphical applications and terminals together cannot exceed it, even with free RAM.
- **The cap and the GPU limit can exceed the installed RAM together.** The cap probably does not count GPU memory, and
  the GPU limit leaves only 8 GiB for everything else when it is fully used.
- `systemd-oomd` no longer closes a shell with a memory leak, and a Reel recording can be lost under pressure.
- Programs that use much memory without requesting huge pages may use more CPU.
- Hibernation gains more steps that can fail, but the whole swapfile stays free for its image. The Framework keeps the
  advice not to hibernate.
- Existing format 7 plans must be regenerated.

## Replacement or reversal boundary

- Withdraw the huge page change if the measured saving is negligible.
- Adjust the `systemd-oomd` threshold and duration only with evidence from pressure tests. This needs no new ADR.
- Return to active disk swap if hibernation on the T14s becomes unreliable because of this change.
- Review the cap if it stops legitimate work, or the GPU limit if it starves the desktop.

A slice for models, executable notice actions, values per target or another everyday swap device require a new ADR.

## Required validation

- Obtain explicit acceptance before changing any implementation file.
- Record a workload baseline on both laptops before any policy change, and compare it after configure and a reboot.
- Test every RAM limit and one KiB above it, adoption, a local edit, a missing `MemTotal`, an unchanged rerun and target
  context.
- Test plan format 8, the rejection of format 7, and that a clean installation and an updated system reach the same state.
- Run pressure tests in the VM first, then on each laptop with the maintainer present, unlocked and locked. Force a
  global out-of-memory kill only in the VM.
- Test the swapfile with failed activation, cancellation, insufficient space, failed cleanup and a retry.
- On the T14s complete three hibernation cycles, one with high memory use, and confirm that zram is the only active swap
  after each.
- Confirm the GPU limit after a reboot, and that an unchanged rerun does not rebuild the boot image.

## References

- [Interview log](../technical-interviews/memory-policy-by-ram_log.md) (DEC-001 through DEC-023) and
  [consolidated plan](../technical-interviews/memory-policy-by-ram_plan.md)
- [ADR 0007: Zram and Default-Enabled Hibernation Policy](0007-zram-and-hibernation-policy.md)
- [ADR 0055: Per-Target Configure Settings](0055-per-target-configure-settings.md)
- [Hardware procedure](../procedures/hardware.md)
- [Omarchy](https://github.com/omacom/omarchy)

## Superseded by

`None`
