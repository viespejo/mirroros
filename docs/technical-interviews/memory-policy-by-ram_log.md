# Memory policy by installed RAM: decision log

Interview started 2026-12-29. Entries are append-only.

## DEC-001
- **Question**: Which `zram-size` does MirrorOS use?
- **Context/Nuances**: ADR 0007 sets `zram-size = ram`. The size is a logical capacity, not a reservation. On the Framework (63.6 GB usable) it gives 62.1 GB, with an estimated fixed table cost of about 250 MB, against about 65 MB for 16 GB. An oversized zram can also hold most of the RAM when data compresses poorly. The T14s (15.2 GB usable) benefits from a full-RAM zram. Omarchy uses `min(ram / 2, 16384)` with an exception of `ram` for machines of up to 16 GB; the chosen formula gives the same sizes at 16, 32 and 64 GB without an exception. Trade-off: MirrorOS keeps the hibernation swapfile active, so a smaller zram overflows to disk earlier. No pressure test was run.
- **User Response**: "si, lo damos por bueno."
- **Decision**: `zram-size = min(ram, 16384)` on every machine.
- **Status**: Accepted

## DEC-002
- **Question**: Which `vm.watermark_scale_factor` does MirrorOS use?
- **Context/Nuances**: ADR 0007 sets 125 everywhere. The margin is proportional to RAM: on the Framework `kswapd` starts below about 0.84 GB free and stops at about 1.6 GB, against about 0.25 and 0.45 GB on the T14s. With 25 the Framework gets about 0.22 and 0.37 GB. Most of the lower "used" figure is accounting, because that memory was already free; the real gain is up to about 1.2 GB when RAM is nearly full. Trade-off: a smaller margin can cause stalls in very fast allocation bursts. sysctl accepts no formulas, so a component must choose the number. 30 was considered and dropped in favor of the Omarchy tiers.
- **User Response**: "vale, usemos los tramos de Omarchy...y que se haga en configure".
- **Decision**: Use the Omarchy tiers by detected `MemTotal`: 125 up to 17825792 KiB (16 GB machines), 50 up to 35651584 KiB (32 GB), 25 up to 71303168 KiB (64 GB) and 10 above. `configure` selects the tier. It depends on RAM, not on the target identity.
- **Status**: Accepted

## DEC-003
- **Question**: Which component owns the zram and memory sysctl files?
- **Context/Nuances**: Today only the installer delivers them, so installed systems never receive a change. The installer already runs `operations/configure` against the target root. Keeping both writers would create two owners that can disagree. The user requires control on installed systems too. On 2026-12-29 both files on the Framework and the T14s matched the repository assets by SHA-256. ADR 0055 moved `HibernateMode` in the same way.
- **User Response**: "si, me parece bien."
- **Decision**: `configure` is the only owner of both files, on new installations and installed systems. It keeps the current `/usr/lib` paths, adopts the installer's files by their known SHA-256, reports local edits as conflicts, and leaves `/etc` overrides in force. The installer stops delivering both files but still installs `zram-generator`. The sysctl value applies at once on a running system; the zram size applies at the next boot. A later configure run recalculates the tier if the RAM changes.
- **Status**: Accepted

## TODO-001
- **Question**: Which records must change with these decisions?
- **Context/Nuances**: DEC-001 to DEC-003 change values and ownership fixed by accepted ADR 0007. The tiers come from Omarchy (MIT), commit `748159d4a` of 2026-12-15, read at `004bdadef`.
- **Decision**: Prepare one ADR at the end with all the decisions, and record the Omarchy provenance.
- **Status**: Pending

## TODO-002
- **Question**: Which topics are still open?
- **Context/Nuances**: Raised in the comparison with Omarchy and not decided: `ttm.pages_limit`, zram `discard=pages`, compression algorithm, `vm.swappiness`, transparent huge pages, and whether the swapfile stays active outside hibernation.
- **Status**: Pending

## RISK-001
- **Context/Nuances**: Removing the two installer operations affects the plan format (currently 7), policy, engine, postconditions, confirmation, contracts, the reference VM checks and many test fixtures.
- **Status**: Pending

## RISK-002
- **Context/Nuances**: With the swapfile active and zram limited to 16 GB, heavy pressure on the Framework reaches the disk earlier. Review it with the swapfile topic in TODO-002.
- **Status**: Pending

## DEC-004
- **Question**: Which Omarchy memory-pressure protections does MirrorOS adopt?
- **Context/Nuances**: On 2026-12-29 `systemd-oomd` was disabled on both laptops and no slice had a memory limit or protection. Omarchy has four protections: `systemd-oomd` killing only under `app.slice`, a 1 GB `MemoryMin` for `session.slice`, a memory cap on `app-graphical.slice` for machines of 64 GB or more, and a separate slice for models. In MirrorOS the shell, hypridle, the keyring, the SSH agent and the clipboard watchers run in `app.slice`, so they would be kill candidates and the essential ones must move first. Each tmux pane has its own scope, but the tmux server shares the scope of the foot window that started it. The cap was rejected because Chrome runs outside `app-graphical.slice`, GPU memory does not appear in the slice statistics, and it could stop a legitimate build.
- **User Response**: "si", after asking to incorporate the protections.
- **Decision**: Adopt `systemd-oomd` and the desktop session protection on both machines. Reject the application memory cap. Defer the model slice and tie it to `ttm.pages_limit`.
- **Status**: Accepted

## DEC-005
- **Question**: How is the work divided into plans?
- **Context/Nuances**: The protections change what is closed when memory runs out and need their own pressure tests, so they should not delay the memory values.
- **User Response**: "si".
- **Decision**: One interview covers everything, with two plans: 01-09 for the memory values and 01-10 for the protections.
- **Status**: Accepted

## TODO-003
- **Question**: Which protection details are still open?
- **Context/Nuances**: The exact services that move to `session.slice`, where `hyprlock` runs so that it is never killed while the screen is locked, the pressure threshold (Omarchy's 60% for 10 s is the starting point), the notice after a kill, the isolation of the tmux server, and the pressure tests in the VM and on the T14s.
- **Status**: Pending

## DEC-006
- **Question**: Does MirrorOS also adopt the application memory cap?
- **Context/Nuances**: Supersedes the rejection of the cap in DEC-004. One reason given there was wrong: Chrome does start in `app-graphical.slice` but moves itself to its own scope directly under `app.slice`, and Omarchy fixes this with a `Slice=app-graphical.slice` drop-in for `app-.scope` (commit `1033753dc`, 2026-12-15). Omarchy applies the cap at boot only from 58720256 KiB of `MemTotal`: `MemoryMax` is the total minus 11264 MiB and `MemorySwapMax` is 8192 MiB. This gives about 51 GB on the Framework and leaves the T14s without a cap. It contains bursts that are too fast for `systemd-oomd`. Trade-offs: graphical applications and terminals together cannot exceed the cap even with free RAM, and GPU memory does not appear in the slice statistics, so the cap probably does not count it. Deferring the cap until a pressure test showed the need was recommended and not chosen.
- **User Response**: "queremos tambien ese tope de aplicaciones como en Omarchy...por qué no tener cubiertas las mismas opciones?"
- **Decision**: Adopt the cap with Omarchy's threshold and values, together with the drop-in that keeps self-scoped applications such as Chrome inside `app-graphical.slice`. It belongs to plan 01-10.
- **Status**: Accepted

## DEC-007
- **Question**: Does MirrorOS raise `ttm.pages_limit`, and to which value?
- **Context/Nuances**: The kernel default is half of RAM: 31 GB on the Framework. It is a limit, not a reservation, so raising it does not lower memory use or speed anything up today; it only lets larger models fit on the GPU, and the user has not decided whether to run local models. 48 GB as a Framework setting under `targets/` was recommended and not chosen. Omarchy's rule (`omarchy-apply-gpu-memory`) is `MemTotal` minus 8 GiB for integrated GPUs, skipped when a discrete AMD GPU is present or when the result does not exceed the default. It gives 54 GB on the Framework and no change on the T14s. Trade-off: only 8 GB remain for everything else when the GPU uses its full limit, and the application cap (51 GB) plus the GPU limit exceed the installed RAM, so zram, the swapfile and `systemd-oomd` must absorb a coincidence of both.
- **User Response**: "vamos mejor como Omarchy".
- **Decision**: Adopt Omarchy's rule, computed from RAM and GPU type instead of the target identity. It belongs to plan 01-10, after the protections.
- **Status**: Accepted

## TODO-004
- **Question**: Which `ttm.pages_limit` details are still open?
- **Context/Nuances**: Delivery through `modprobe.d` with an initramfs rebuild or through the kernel command line, as Omarchy does; whether to round the value, because `MemTotal` can change slightly between kernels and would force needless boot changes; and the check for integrated graphics. The model slice deferred in DEC-004 also needs a final answer now that the limit is raised.
- **Status**: Pending

## RISK-003
- **Context/Nuances**: Hibernation is already unreliable on the Framework. A large model in GPU memory adds to the hibernation image and was never tested there.
- **Status**: Pending

## DEC-008
- **Question**: Which zram compression algorithm does MirrorOS use?
- **Context/Nuances**: ADR 0007 sets zstd everywhere. zstd compresses better (about 3:1 against about 2:1 for lzo-rle, not measured here), while lzo-rle has lower swap-in latency. With 16 GB of zram full, this is about 5 against 8 GB of RAM. Keeping zstd on both machines was recommended, because the Framework would use zram mainly when a large model leaves little RAM, and was not chosen. The zram file therefore has two variants.
- **User Response**: "sigamos el ejemplo de Omarchy en la compresión".
- **Decision**: zstd up to 17825792 KiB of `MemTotal` (16 GB machines) and lzo-rle above. The size stays `min(ram, 16384)` in both cases (DEC-001).
- **Status**: Accepted

## DEC-009
- **Question**: Are these values fixed for a target or resolved on each machine?
- **Context/Nuances**: Applies to DEC-001, DEC-002, DEC-006, DEC-007 and DEC-008. The figures given for the Framework and the T14s are only the results of the rules.
- **User Response**: Asked for confirmation that nothing is hardcoded for the Framework and that the numbers depend on the hardware.
- **Decision**: Every value is resolved on each machine from its detected RAM and, for `ttm.pages_limit`, its GPU type. None depends on the target identity or is declared under `targets/`.
- **Status**: Accepted

## DEC-010
- **Question**: Does zram swap use `discard=pages`?
- **Context/Nuances**: The default `discard` also discards the whole empty device when swap is activated; `discard=pages` skips that and still frees pages at runtime. Omarchy reports more than 1 s on machines with much RAM. The last boot measured here on 2026-12-29 took 154 ms on the T14s (15 GB zram) and 268 ms on the Framework (62 GB zram), and the smaller zram of DEC-001 already lowers the second one. Whether it shortens the whole boot is unknown, because other units run in parallel.
- **User Response**: "yes".
- **Decision**: Set `options = discard=pages` for zram on every machine.
- **Status**: Accepted

## DEC-011
- **Question**: Does the swapfile stay active outside hibernation?
- **Context/Nuances**: ADR 0007 chose the swapfile as lower-priority fallback swap as well. Omarchy stopped doing that on 2026-12-13 (commit `636d11a4e`): with disk swap, the desktop freezes while applications wait for the disk, and pressure does not hold long enough for `systemd-oomd` (DEC-004) to act. Its fstab entry is `noauto`, a oneshot service enables the swapfile before the hibernation services and disables it after resume, and a `systemd-logind` drop-in allows hibernation while the swapfile is off. Trade-offs: total memory loses the disk margin (15 GB on the T14s, 63 GB on the Framework), so under heavy load applications close earlier instead of slowing down, mostly on the T14s. Hibernation works on the T14s today and must be tested again. The installer writes the fstab line, so `configure` must change it on installed systems. Installations without hibernation have no swapfile and are not affected.
- **User Response**: "yes".
- **Decision**: On every machine with hibernation enabled, the swapfile is active only while hibernating. zram is the only everyday swap. It belongs to plan 01-10.
- **Status**: Accepted

## TODO-005
- **Question**: Which details of the hibernation-only swapfile are still open?
- **Context/Nuances**: How `configure` recognizes and changes the installer's fstab line, support for `/swapfile` (ext4) and `/swap/swapfile` (Btrfs), whether the installer writes `noauto` from the start and its postconditions, the exact logind drop-in, the behavior when `swapoff` fails after resume, and attended hibernation cycles on the T14s.
- **Status**: Pending

## RISK-002 update
- **Context/Nuances**: DEC-011 removes the disk overflow that RISK-002 described. The remaining effect is that memory runs out earlier, which the DEC-004 and DEC-006 protections handle.
- **Status**: Closed by DEC-011

## DEC-012
- **Question**: Which `vm.swappiness` does MirrorOS use?
- **Context/Nuances**: ADR 0007 sets 180, which prefers compressing application memory almost always. With zram as the only everyday swap (DEC-011), 180 fills it earlier, and applications then start to close. Swappiness compares the cost of swap-in with the cost of reading files again, so it does not depend directly on RAM. Omarchy uses RAM as an approximation of the cache contents: on 16 GB machines the remaining cache is mostly code in use, and on larger machines much of it is stale, such as the file of a closed model. The 16 GB limit is a heuristic, and no measurement for the exact values was found in the Omarchy code. A single value of 100 was considered: simpler, but on the Framework it would compress applications as readily as it drops stale cache.
- **User Response**: "yes".
- **Decision**: 100 up to 17825792 KiB of `MemTotal` (16 GB machines) and 60 above. It must reach a machine with the swapfile change of DEC-011 or before it, never after.
- **Status**: Accepted

## DEC-013
- **Question**: Which transparent huge page (THP) policy does MirrorOS use?
- **Context/Nuances**: Both laptops run the kernel default `always`, which gives 2 MiB pages whenever possible and wastes the unused part. On 2026-12-29 huge pages held 252 of 331 MiB of the shell's anonymous memory on the T14s and 236 of 348 MiB on the Framework, and about 524 and 494 MiB in the whole system. Those totals are an upper bound; the real saving is unknown until measured. This is the only general setting here that can lower the memory really in use after boot. Omarchy sets `enabled=madvise`, `defrag=defer` and `khugepaged/defrag=0` at boot through `tmpfiles.d`; deferring also avoids direct compaction, which counts as memory pressure and could mislead `systemd-oomd`. Trade-off: programs that use much memory without requesting huge pages may use more CPU.
- **User Response**: "yes".
- **Decision**: Adopt Omarchy's three values on every machine, in plan 01-09. Measure the shell and the system total before and after a reboot, and withdraw the change if the saving is negligible.
- **Status**: Accepted

## TODO-002 update
- **Context/Nuances**: Every topic listed there was decided in DEC-007, DEC-008 and DEC-010 to DEC-013.
- **Status**: Closed

## DEC-014
- **Question**: Is the work one plan or two?
- **Context/Nuances**: Supersedes DEC-005, which was registered from an answer that covered another question at the same time; the user did not recall deciding it. Two plans would deliver the memory values earlier and isolate failures better, and were recommended. One plan keeps settings that depend on each other together and needs one ADR, but nothing starts until the open details are closed. References to plan 01-10 in DEC-006, DEC-007, DEC-011 and DEC-013 now mean the later phases of this plan.
- **User Response**: "un plan".
- **Decision**: One plan, 01-09, with one ADR. Its phases keep the order by risk: memory values first, then the protections and the hibernation-only swapfile, then the GPU limit.
- **Status**: Accepted

## DEC-015
- **Question**: Which services move from `app.slice` to `session.slice`?
- **Context/Nuances**: On 2026-12-29 every user service on both laptops was reviewed, active or not. `hyprlock` runs inside `hypridle.service`, in `app.slice`, so `systemd-oomd` could close the lock screen while the session is locked and leave no way to unlock it. Already in `session.slice`: Hyprland, Xwayland, PipeWire, WirePlumber, D-Bus, the accessibility bus, the document, permission, main and Hyprland portals, and gvfs. The `uwsm` helper runs in `background.slice`, outside the kill candidates. The packaged units set no slice, so they need a drop-in. Trade-off: `systemd-oomd` no longer closes a shell with a memory leak.
- **User Response**: "yes", asking to check that every service important for the session is included.
- **Decision**: Set `Slice=session.slice` on `mirroros-shell`, `hypridle` (with `hyprlock`), `gnome-keyring-daemon`, `gcr-ssh-agent`, `gpg-agent`, `xdg-desktop-portal-gtk`, `mirroros-power-watch`, `mirroros-bt-agent`, `mirroros-clipboard-text` and `mirroros-clipboard-image`. It applies at the next login. The accessibility registry, short one-shot services, timers and Podman stay in `app.slice`. The programs that the user opens must run in `app-graphical.slice`, so those that the shell or Hyprland start directly today must use the normal application launch.
- **Status**: Accepted

## TODO-006
- **Question**: Which direct launches must change after DEC-015?
- **Context/Nuances**: Found so far: the wallpaper folder (`xdg-open` in `WallpaperActions.qml`), links opened from notifications, `reel`, and the screenshot commands. They run inside the shell or Hyprland units. Whether `reel` recordings count as an application or as protected desktop work is open. Check `browser-open` and `files-cwd` as well.
- **Status**: Pending

## TODO-003 update
- **Context/Nuances**: DEC-015 answers the list of services and the location of `hyprlock`. Still open: the pressure threshold, the notice after a kill, the tmux server and the pressure tests.
- **Status**: Pending

## DEC-016
- **Question**: Do `reel` recordings count as an application or as protected desktop work?
- **Context/Nuances**: `reel` starts from the shell or Hyprland units today, so after DEC-015 it would be protected and share the 1 GB of `session.slice` with them. Encoding and editing video can use much memory, and an armed replay works continuously. `systemd-oomd` chooses the group with the most memory reclaim, so a build or Chrome would normally be closed first. Trade-off: in an extreme case a recording in progress can be lost.
- **User Response**: "yes".
- **Decision**: Run `reel` as a normal application in `app-graphical.slice`. The wallpaper folder, links opened from notifications and the screenshot commands follow the same rule from DEC-015.
- **Status**: Accepted

## TODO-006 update
- **Context/Nuances**: `browser-open` and `files-cwd` already use the normal application launch, and `reel` is decided in DEC-016. The remaining work is implementation.
- **Status**: Closed

## DEC-017
- **Question**: Which notices does MirrorOS show when a program is closed or fails?
- **Context/Nuances**: Without a notice, a program closed by `systemd-oomd` or by the kernel looks like its own failure. Omarchy's `omarchy-crash-watch` follows the journal for `systemd-oomd` kills, kernel OOM kills and core dumps. Memory notices alone were recommended to limit the scope and not chosen. On 2026-12-29 the journals held 16 core dumps on the T14s and 37 on the Framework, mostly Hyprland and Quickshell, and no OOM kills. At least one group on the Framework, with `hyprlock`, Hyprland and `hypridle` within 4 seconds, looks like a session end and should not produce useless notices.
- **User Response**: "lo haría completo como Omarchy".
- **Decision**: Add a user service in `session.slice` that announces memory kills and program crashes of this user through the shared MirrorOS sender, with its default application name so that it bypasses Do Not Disturb. It names the application, distinguishes a stopped process from a closed application, shows at most one notice per minute and application, and omits crashes that follow a memory kill.
- **Status**: Accepted

## TODO-007
- **Question**: What does a click on a crash notice do?
- **Context/Nuances**: In Omarchy it starts a diagnosis with the selected AI agent, crash notices need an agent to be selected, and each program can be muted.
- **Status**: Pending

## TODO-008
- **Question**: Why does Quickshell crash repeatedly?
- **Context/Nuances**: 16 core dumps on the Framework and 5 on the T14s. Outside this plan.
- **Status**: Pending

## DEC-018
- **Question**: What does a click on a crash notice do?
- **Context/Nuances**: `mirroros-notification-send` rejects executable actions on purpose, so opening a terminal or starting an agent from a notice needs a security exception. Omarchy starts an agent diagnosis and shows crash notices only when an agent is selected.
- **User Response**: "yes".
- **Decision**: Crash notices are informative and need no agent. They show the program name and the command `coredumpctl info <PID>`. The security boundary of the sender does not change.
- **Status**: Accepted

## TODO-007 update
- **Status**: Closed by DEC-018

## TODO-009
- **Question**: Should a crash notice start a diagnosis with an agent?
- **Context/Nuances**: Future improvement with its own plan and security review: which action a notice may run, agent selection, permissions and muting per program. Outside this plan.
- **Status**: Pending

## DEC-019
- **Question**: What happens to a terminal when one of its processes is killed for lack of memory?
- **Context/Nuances**: `foot` windows and tmux panes use `OOMPolicy=stop` today, so when the kernel kills a build, systemd closes the whole pane with its shell and agent. Omarchy starts terminals with `OOMPolicy=continue`. The application cap (DEC-006) makes kernel kills more likely on machines of 64 GB or more. `systemd-oomd` still closes the whole group, which in tmux is one pane. The tmux server shares the scope of the `foot` window that started it. That scope uses little memory, so it is an unlikely victim. Moving the server to `session.slice` would probably move its panes there as well, protected and without a cap.
- **User Response**: "yes".
- **Decision**: Deliver drop-ins with `OOMPolicy=continue` for the `foot` scopes and the tmux pane scopes. Leave the tmux server where it is, and isolate it only if the pressure tests close it.
- **Status**: Accepted

## DEC-020
- **Question**: When does `systemd-oomd` act?
- **Context/Nuances**: The Arch defaults are 60% pressure for 30 s; Omarchy uses 60% for 10 s. A shorter time ends a stall earlier but can close something that would have recovered. Without disk swap (DEC-011), pressure that lasts this long is unlikely to resolve itself. A swap-use trigger would choose the application with the most swapped memory, often an idle browser instead of the cause.
- **User Response**: "yes".
- **Decision**: 60% memory pressure for 10 s, on `app.slice` only, with no swap-use trigger. Adjust it if the pressure tests show premature kills.
- **Status**: Accepted

## TODO-003 update
- **Context/Nuances**: Answered by DEC-015, DEC-017, DEC-019 and DEC-020. The pressure tests in the VM and on both laptops belong to the plan's verification.
- **Status**: Closed

## DEC-021
- **Question**: How is `ttm.pages_limit` delivered?
- **Context/Nuances**: The value must be set before the graphics driver loads, early in the boot. Omarchy writes it to the kernel command line through its own tool, which keeps one file per setting, and its local AI assistant reads it. No stated reason against `modprobe.d` was found. MirrorOS has no such tool and would have to edit the boot entry directly. AMD's `amd-ttm` tool also writes to `modprobe.d`. Omarchy recalculates only at installation, in migrations or on request, while `configure` checks on every run, so a small change of `MemTotal` between kernels would rebuild the boot image without need.
- **User Response**: "yes".
- **Decision**: `configure` delivers a `modprobe.d` file and rebuilds the boot image through the existing boot-splash regeneration, which must also track this file. The value is rounded down to whole GiB, which gives 54 GiB on the Framework. As in DEC-007, nothing is delivered with a discrete AMD GPU or when the result does not exceed the kernel default.
- **Status**: Accepted

## TODO-004 update
- **Context/Nuances**: DEC-021 answers the delivery and the rounding. Still open: whether the model slice deferred in DEC-004 is adopted.
- **Status**: Pending

## DEC-022
- **Question**: Does this plan add a separate slice for models?
- **Context/Nuances**: Omarchy's `app-models.slice` stays outside the application cap, has a lower CPU weight and remains a `systemd-oomd` candidate. Its local AI assistant starts models there. MirrorOS has no program that runs models, so the slice would be empty and could not be tested. Until it exists, a model started from a terminal counts inside the application cap, at least the part that is not in GPU memory.
- **User Response**: "yes".
- **Decision**: Leave the model slice out of this plan and add it together with a program that runs models.
- **Status**: Accepted

## TODO-004 update
- **Context/Nuances**: Closed by DEC-021 and DEC-022. No firmware change is needed: on 2026-12-29 both laptops reserved 512 MiB for the GPU, which is the minimum option on the Framework. A larger fixed reservation would remove RAM from everything else.
- **Status**: Closed

## DEC-023
- **Question**: Which component makes the swapfile hibernation-only, and how?
- **Context/Nuances**: The installer writes `<swapfile> none swap defaults,pri=<priority> 0 0` in `/etc/fstab`, and its postconditions run before `configure`, so they stay valid if only `configure` changes the line. An error in `fstab` can prevent booting. The logind setting `SYSTEMD_BYPASS_HIBERNATION_MEMORY_CHECK=1` skips the check for active swap and also the check for space; according to Omarchy, the kernel then fails the hibernation and the machine stays awake.
- **User Response**: "yes".
- **Decision**: Only `configure` makes the change, on new and installed systems; the installer's swapfile operation does not change. Order: the hibernation swap service, then the logind drop-in, and `fstab` last, so that a failure leaves the current behavior. `configure` changes only the exact line that MirrorOS wrote, for `/swapfile` or `/swap/swapfile`, keeps a copy, replaces the file atomically and touches no other line. An edited line is reported and left alone. The change applies at the next boot, without a live `swapoff`. Real hibernations are tested on the T14s, one of them with much memory in use. The Framework keeps the advice not to hibernate.
- **Status**: Accepted

## TODO-005 update
- **Status**: Closed by DEC-023
