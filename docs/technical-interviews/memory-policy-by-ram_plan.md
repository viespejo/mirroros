# Memory policy by installed RAM: consolidated plan

## Purpose

MirrorOS fits its memory settings to the installed RAM and keeps them current on installed systems. Today the installer
writes the same values on every machine once, and nothing updates them later [DEC-003].

The high "used" figure on the Framework does not come from zram contents: swap was empty on both laptops. Most of the
difference is the reclaim margin, which grows with RAM, and memory kept by the GPU driver. These changes therefore lower
the reported figure more than they free memory [DEC-002].

## Settings

Every value in this plan is resolved on each machine from its detected RAM and, for the GPU limit, its GPU type. None is
tied to a target identity; the figures for the Framework and the T14s are only results of the rules [DEC-009].

`zram-size` becomes `min(ram, 16384)` on every machine. The T14s keeps its current size and the Framework goes from 62 to
16 GB. This saves an estimated 185 MB of tables and limits the worst case with data that compresses poorly. In exchange,
the Framework has less swap capacity under heavy pressure [DEC-001].

The compression algorithm follows Omarchy: zstd up to 17825792 KiB of `MemTotal`, where RAM is scarce, and lzo-rle above,
for a faster swap-in at the cost of poorer compression [DEC-008].

zram swap uses `discard=pages` on every machine. It skips the discard of the empty device at activation, which took 154 ms
on the T14s and 268 ms on the Framework, so the gain is small [DEC-010].

`vm.watermark_scale_factor` follows the Omarchy tiers by detected `MemTotal` [DEC-002]:

| Machine | `MemTotal` up to | Value |
| --- | --- | --- |
| 16 GB | 17825792 KiB | 125 |
| 32 GB | 35651584 KiB | 50 |
| 64 GB | 71303168 KiB | 25 |
| Larger | no limit | 10 |

A smaller margin recovers up to about 1.2 GB on the Framework when RAM is nearly full, but leaves less room for very fast
allocation bursts [DEC-002].

`vm.swappiness` goes from 180 to 100 up to 17825792 KiB of `MemTotal` and to 60 above. RAM is only an approximation of
what the file cache holds: mostly code in use on small machines, and much stale data on large ones, such as the file of a
closed model. The lower values also keep zram from filling early now that it is the only everyday swap, so they must
arrive with the swapfile change or before it [DEC-012, DEC-011].

Transparent huge pages change from `always` to `madvise` on every machine, with `defrag=defer` and
`khugepaged/defrag=0`, as in Omarchy. Only programs that request huge pages get them, so less memory is wasted. The shell
is the main candidate: huge pages hold about three quarters of its anonymous memory. The system totals of about 500 MiB
are an upper bound, so the plan measures the result before and after a reboot and withdraws the change if the saving is
negligible. Some programs may use more CPU [DEC-013].

## Ownership and delivery

`operations/configure` becomes the only owner of the zram drop-in and the memory sysctl file, on new installations and on
installed systems. It keeps their `/usr/lib` paths, adopts the files delivered by the installer through their known
SHA-256, and reports a local edit as a conflict. Administrator overrides in `/etc` keep precedence. The installer stops
delivering both files and still installs `zram-generator` [DEC-003, RISK-001].

On a running system the sysctl value applies at once. The zram size applies at the next boot, because changing it live
would require disabling swap in use. If the RAM changes, the next configure run selects the tier again [DEC-003].

## Protection under memory pressure

All the work is one plan, 01-09, with phases ordered by risk: the memory values first, then the protections and the
hibernation-only swapfile, then the GPU limit [DEC-014]. On both machines, `systemd-oomd` closes one application under
`app.slice` before the whole session stalls, and `session.slice` gets protected memory so that the desktop keeps
responding. It acts after 60% memory pressure for 10 seconds and ignores swap use, which
would point to an idle browser instead of the cause. The pressure tests can change these values [DEC-004, DEC-020].

The desktop services that run in `app.slice` today move to `session.slice` before `systemd-oomd` is enabled: the shell,
`hypridle`, the keyring, the SSH and GPG agents, the GTK portal, and the power, Bluetooth and clipboard helpers. This is
essential for `hypridle`, because `hyprlock` runs inside its unit and closing it would leave a locked session without a way
to unlock it. Programs that the user opens stay in `app-graphical.slice`, so the few that the shell or Hyprland start
directly today must use the normal application launch: the wallpaper folder, links from notifications, screenshots and
`reel`. A recording can therefore be lost in an extreme case [DEC-016]. In exchange, `systemd-oomd` no longer closes a shell with a memory
leak [DEC-015].

Terminal windows and tmux panes use `OOMPolicy=continue`, so when the kernel kills a build, the shell and the agent beside
it keep running. `systemd-oomd` still closes a whole pane. The tmux server stays in the scope of the terminal that started
it, because moving it to the protected slice would probably move its panes as well; the pressure tests check that it
survives [DEC-019].

A user service in `session.slice` announces when `systemd-oomd` or the kernel closes something for lack of memory, and
also when a program crashes. It follows the journal, uses the shared notification sender and bypasses Do Not Disturb,
because work may be lost. It limits repeated notices and omits crashes that follow a memory kill. Crash notices are
included because both laptops already hold 16 and 37 core dumps that went unannounced; those from the end of a session
should not produce notices [DEC-017]. A crash notice shows the program and the `coredumpctl info` command, without a
clickable action, because the sender rejects executable actions on purpose [DEC-018]. An agent diagnosis is left for a
separate plan [TODO-009].

Machines with at least 58720256 KiB of `MemTotal` also cap `app-graphical.slice`, with Omarchy's values: the total minus
11264 MiB of RAM, and 8192 MiB of swap. This is about 51 GB on the Framework; the T14s has no cap. The cap contains bursts
that are too fast for `systemd-oomd`. A drop-in keeps applications that create their own scope, such as Chrome, inside the
capped slice. In exchange, graphical applications and terminals together cannot exceed the cap even with free RAM, and it
probably does not count GPU memory [DEC-006].

## Swapfile only for hibernation

The second phase also makes the swapfile active only while hibernating, on every machine with hibernation enabled. zram becomes
the only everyday swap. Disk swap can freeze the desktop and keep `systemd-oomd` from acting, so this change makes the
other protections effective, and it keeps the whole swapfile free for the hibernation image. In exchange, applications
close earlier under heavy load instead of slowing down, mostly on the T14s. It changes the fallback role that ADR 0007
gave the swapfile, and hibernation on the T14s, which works today, must be tested again [DEC-011].

Only `configure` makes this change, because the installer checks its own work before it runs `configure`. It installs the
service that enables the swapfile before hibernation, then the logind setting that allows hibernation without active swap,
and changes `/etc/fstab` last, so a failure leaves the current behavior. It changes only the exact line that MirrorOS
wrote, keeps a copy and replaces the file atomically; an edited line is reported and left alone. The change applies at
the next boot [DEC-023].

## GPU memory limit

After the protections, the last phase raises `ttm.pages_limit` with Omarchy's rule: `MemTotal` minus 8 GiB on machines with
only integrated graphics, and no change when the result does not exceed the kernel default. The Framework goes from 31 to
54 GB and the T14s does not change. It is a limit, not a reservation: it brings no benefit until a model needs it. When
the GPU uses all of it, only 8 GB remain for everything else, and the application cap does not compensate for that
[DEC-007, RISK-003].

The value is rounded down to whole GiB and delivered in a `modprobe.d` file, followed by a rebuild of the boot image through
the existing boot-splash step. This avoids editing the boot entry, and the rounding avoids needless rebuilds when
`MemTotal` changes slightly [DEC-021].

The firmware settings do not change: both laptops already reserve only 512 MiB for the GPU. A separate slice for models is
left out until MirrorOS has a program that runs them [DEC-022].

## Records

One ADR will amend ADR 0007 with all the decisions, and the Omarchy provenance will be recorded [TODO-001].

## Open topics

No decision is open. TODO-001 is work for the plan. TODO-008 and TODO-009 are outside it.
