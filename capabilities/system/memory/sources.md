# Memory policy sources and ownership

[ADR 0057](../../../docs/adr/0057-memory-policy-by-installed-ram.md) governs this step. Every value depends on `MemTotal`
and, for the GPU memory limit, on the GPU type, never on the target identity.

## Packages and interfaces

`zram-generator` is an official Arch `extra` package. The development inspection on 2026-12-29 used `zram-generator`
1.2.1-1 and `systemd` 263-1 on the T14s running MirrorOS; `pacman -Qkk` reported no altered `zram-generator` file. This is
an observation, not a pin. `systemd-sysctl` and `systemd-tmpfiles` come with the base systemd installation.

## MirrorOS delivery

| Destination | Takes effect | Administrator override |
|---|---|---|
| `/usr/lib/systemd/zram-generator.conf.d/60-mirroros.conf` | Next boot | `/etc/systemd/zram-generator.conf.d/` |
| `/usr/lib/sysctl.d/60-mirroros-memory.conf` | At once on a running system | `/etc/sysctl.d/` |
| `/usr/lib/tmpfiles.d/60-mirroros-huge-pages.conf` | Next boot | Same file name in `/etc/tmpfiles.d/` |
| `/usr/lib/systemd/{system,user}/<unit>.d/60-mirroros-*.conf` | Next boot | Drop-ins under `/etc/systemd/{system,user}/` |
| `/usr/share/mirroros/hardware/hibernation-swap`, `mirroros-hibernation-swap.service` and its drop-ins | Next boot | Drop-ins under `/etc/systemd/system/` |
| `/usr/lib/modprobe.d/60-mirroros-gpu-memory.conf` | Next boot, after `system/boot-splash` rebuilds the boot image | Same file name in `/etc/modprobe.d/`, then rebuild the boot image |
| `noauto` in the swapfile line of `/etc/fstab` | Next boot | Edit the line; configure then keeps it |
| Enablement of `systemd-oomd.service` | Next boot | `systemctl mask systemd-oomd.service` |
| `/usr/share/mirroros/hardware/crash-watch` and `/etc/systemd/user/mirroros-crash-watch.service` | Next graphical login | `systemctl --user mask mirroros-crash-watch.service` |

All files except `/etc/fstab` are tracked. Earlier installers delivered the first two without the managed header; `apply` accepts that
exact content by its SHA-256:

- zram: `b6aa35ad3b4ee26a9296a50a45f215fd7e008fff05ad2fdbde67ba2a7f55f9cd`
- sysctl: `efa0ad6cc81d44518d21a8c9eca61635ca7dbacc55463d01ae74cded970ac678`

The reclaim values are applied with `systemd-sysctl`, not `sysctl -p`, so a file in `/etc` keeps precedence.

## Session protection

The files under `systemd/` are delivered with the same relative path under `/usr/lib/systemd/`:

- `MemoryMin=1G` for `user.slice`, `user-.slice`, `user@.service` and `session.slice`. A level without it would cancel
  the protection below it.
- `Slice=session.slice` for the packaged keyring, SSH agent, GPG agent and GTK portal. The units that MirrorOS owns set
  it themselves, and `desktop/lock` sets it for hypridle and its child hyprlock.
- `systemd-oomd` acts only on `app.slice`, after 60% memory pressure for 10 seconds and without a swap trigger. Both
  numbers are in that drop-in; `oomd.conf` keeps its defaults.
- Every `app-*.scope` runs in `app-graphical.slice`, including those that applications such as Chrome create.
- `OOMPolicy=continue` for the scopes that uwsm names `app-Hyprland-foot-*` and tmux names `tmux-spawn-*`.

- `OOMScoreAdjust=100` for the uwsm unit that runs Hyprland. The shell and hypridle units set it themselves. The user
  manager runs at 100, so it cannot set less, and gives its services 200. `mirroros-launch`, from `desktop/terminal`,
  gives applications 200 again.

From 58720256 KiB `apply` also writes `app-graphical.slice.d/60-mirroros-memory-cap.conf`, and withdraws it below.

`apply` enables `systemd-oomd` last and does not start it, because the lock screen of the running session may still be
in `app.slice`. The scope names, slices and properties were read on the T14s with `uwsm` 0.28.0-1, `tmux` 3.8_a-1 and
`systemd` 263-1 on 2026-12-29.

## Hibernation swapfile

`apply` delivers `hibernation/` only when fstab has a swap line for `/swapfile` or `/swap/swapfile` and that file exists;
otherwise it withdraws an earlier delivery. The order is the program, its service, the drop-ins of the three hibernation
services, the logind drop-in and fstab last, so an earlier failure leaves the swapfile on at boot.

- The hibernation services require the unit and start after it, so a failed activation keeps the machine awake.
- `/run/mirroros-hibernation-swap` marks swap that the program turned on. Swap that was already on has no marker and is
  not turned off. After a failed cleanup the marker stays, and swap that an administrator turns off and on again before
  the next cycle cannot be told apart.
- Cleanup uses `ExecStopPost`, which also runs after a failed or interrupted start.
- `SYSTEMD_BYPASS_HIBERNATION_MEMORY_CHECK` lets logind accept hibernation without active swap. It was read in
  `src/shared/hibernate-util.c` of systemd v263 on 2026-12-29. The kernel must reject an image that does not fit.

## GPU memory limit

`apply` writes `options ttm pages_limit=<pages>` with `MemTotal` minus 8 GiB, rounded down to whole GiB, only when that
exceeds the kernel default and every display device is integrated graphics. Otherwise it withdraws the file.

- An AMD device is integrated when `amdgpu` labels its `in1` sensor `vddnb`. An Intel device is integrated at
  `0000:00:02.0` on `xe`. Any other display device, or one whose driver is not loaded, keeps the kernel default.
- The default is computed as half of `MemTotal`, because `/sys/module/ttm/parameters/pages_limit` shows the raised value
  after a boot with this file.
- The `modconf` hook of `mkinitcpio` copies `/usr/lib/modprobe.d` into the boot image.

On 2026-12-29, with `linux` 7.3.11.arch1-2, both laptops had only an AMD device with `vddnb`, and the default was half of
`MemTotal`: 1945357 pages for 15562856 KiB on the T14s and 8137026 pages for 65096208 KiB on the Framework. The rule gives
no file on the T14s and 14155776 pages (54 GiB) on the Framework.

## Memory kill and crash notices

`crash-watch` follows the user's journal from its start and needs no extra group. It accepts three message IDs, and only
from origins that other processes of the user cannot forge:

| Event | Origin required in the trusted journal fields |
|---|---|
| Core dump | `_UID` of the user and `systemd-coredump`'s system slice |
| `systemd-oomd` kill of a unit | `_UID` of the user and `init.scope` of the user manager |
| Kernel memory kill in a unit | `_UID` of the user and `init.scope` of the user manager |

- A crash waits 5 seconds. It is dropped if a memory kill is recorded up to 5 seconds after it or 15 seconds before it, or
  if `graphical-session.target` is no longer active.
- An application has at most one notice in 60 seconds, counted from the last delivered one.
- A notice that cannot be delivered, for example while the shell restarts, is retried for 60 seconds and then logged.
- Kills recorded for a slice are ignored. A kernel kill in a unit with `OOMPolicy=continue` that is still active is
  announced as a stopped process.
- Names lose control characters, markup characters and slashes, and are passed to the sender after `--`.

The journal fields were read from real core dump and user manager records on the T14s with `systemd` 263-1 on 2026-12-29.
`jq` is an official Arch `extra` package.

## Reference

The RAM limits and values are adapted from [Omarchy](https://github.com/omacom/omarchy) (`MIT`, Copyright (c) David
Heinemeier Hansson), read at `004bdadef89afbae57a3e05bc0a44b9d349183fa` from the `~/code/omarchy` history clone on
2026-12-29:

- `install/hardware/low-memory.sh`: RAM limits, compression algorithm, swappiness and watermark scale.
- `default/systemd/zram-generator.conf.d/90-omarchy.conf`: 16384 MiB limit and `discard=pages`.
- `etc/sysctl.d/99-omarchy-sysctl.conf`: page cluster and watermark boost.
- `etc/tmpfiles.d/omarchy-thp.conf`: the three huge page values.
- `etc/systemd/system/user.slice.d/`, `user-.slice.d/` and `user@.service.d/`, and `etc/systemd/user/session.slice.d/`:
  the delegated `MemoryMin=1G`. MirrorOS leaves out `MemorySwapMax=0` and `CPUWeight=500`.
- `default/systemd/user/app.slice.d/10-oomd.conf` and `etc/systemd/oomd.conf.d/10-omarchy.conf`: the only candidate,
  the pressure limit and its duration.
- `etc/systemd/user/app-.scope.d/10-omarchy.conf`: the slice for self-scoped applications, without its `CPUWeight`.
- `bin/omarchy-apply-high-memory`: threshold, reserve and swap limit of the application cap. Omarchy computes it at
  every boot; MirrorOS computes it when configure runs.
- `bin/omarchy-apply-gpu-memory`: the 8 GiB reserve, the comparison with the default and the detection of integrated
  graphics. MirrorOS rounds to whole GiB, uses `modprobe.d` instead of the kernel command line, and keeps the default with
  any other GPU present; Omarchy does so only with a discrete AMD GPU.
- Commit `8872cffd79c18a5e21e2c6e917289e2f587b5cb4` on the branch `fix/session-survives-kernel-oom`, not merged when read
  on 2026-12-29: a score of 100 for the shell and the restored score for what it launches. MirrorOS also lowers Hyprland
  and hypridle, after a VM test in which the kernel killed the shell and then Hyprland, and restores the score in one
  launcher.
- `bin/omarchy-launch-terminal`: `OOMPolicy=continue` for terminals, which MirrorOS sets with a drop-in.
- `bin/omarchy-hibernation-setup`, `default/systemd/system/omarchy-hibernate-swap.service` and its logind drop-in: the
  hibernation-only swapfile. MirrorOS changes only its installer's exact line, uses `ExecStopPost`, keeps the marker for a
  retry and announces a failed cleanup.
- `bin/omarchy-crash-watch`: message IDs, application names from units and desktop entries, the repeat limit, the 15
  seconds after a kill and the stopped process case. MirrorOS adds the origin checks, the wait before a crash notice and
  the retries, and leaves out the agent diagnosis and muting.

MirrorOS uses `min(ram, 16384)` on every machine; Omarchy uses half of the RAM above 17825792 KiB. Apart from
the parts of `crash-watch` listed above, the scripts are independently written.
