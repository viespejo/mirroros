# ADR 0054: Resource Monitoring with a Shell Panel and btop

## Identifier and title

- **Identifier:** `0054`
- **Title:** Resource Monitoring with a Shell Panel and btop

## Status

`Accepted`

The maintainer accepted this decision on 2026-12-24 at the plan 01-06 ADR checkpoint. Implementation and validation
remain with that plan. On 2026-12-25 the maintainer removed the network rates from the panel, because the Network
panel already shows them.

## Date

`2026-12-24`

## Context and question

Story 4.9 adds CPU, memory, temperature and disk usage. The maintainer relies on seeing these values at a glance
and sometimes needs the detail of a full monitor. [ADR 0025](0025-shell-panels.md) excludes CPU and memory
statistics from the shell, and the full monitor, btop, is packaged by Arch with two file capabilities that no
accepted ADR covers. Which surfaces present resource usage, how are the readings collected, and which privileges
does MirrorOS accept for them?

## Constraints and decision criteria

- Keep the single bar readable: the indicator stays within 150 px, including its alerts.
- Add no resident service, no `sudo`, `pkexec` or polkit rule, and no privilege granted by MirrorOS.
- Keep the permanent cost low, and take no samples while the session is locked.
- Never overwrite personal configuration, and never show an unreadable value as zero.
- Prefer unmodified Arch packages and the existing shell components, panel navigation and `shell.json` overrides.

## Alternatives considered

- **btop only.** Lowest cost, but gives no view at a glance.
- **A second, bottom bar.** Matches the maintainer's previous polybar setup, but takes permanent screen space and
  adds another surface to maintain.
- **A panel without an indicator.** Keeps the bar unchanged, but usage is visible only on request.
- **`htop` or `bottom`.** Neither carries file capabilities in Arch, but the maintainer's established tool is btop.
- **btop without its capabilities.** It still reads temperatures and AMD GPU data, but loses CPU watts, and
  MirrorOS would have to modify a packaged file and repeat that after every update.
- **One permanent helper for every reading.** Leaves another process to supervise.
- **Adapting an existing Quickshell monitoring project.** The projects studied are young and some depend on Python.
- **`rocm-smi-lib` for AMD GPU data.** On the T14s, btop prefers the library whenever it is installed, and GPU power
  and PCIe traffic then failed. Without it, btop read the GPU through sysfs.

## Evidence

- **Package facts:** `btop` 1.4.8-1 from Arch `extra`, downloaded on 2026-12-24 with a valid packager signature. Its
  only file capabilities are `cap_dac_read_search` and `cap_perfmon`, permitted and effective, on `/usr/bin/btop`. It
  has no install script, and `rocm-smi-lib` is an optional dependency.
- **Interview measurements on the T14s:** reading CPU, memory, swap and temperature from QML took about 2 ms of CPU
  per pass, or about 0.1% of one core every two seconds. Listing about 410 processes took about 19 ms, or about 0.9%
  of one core at the same rate.
- **Disposable prototype on the T14s:** the indicator took about 106 px at rest and 140 px with both alert icons,
  while the variants with numeric alerts exceeded 215 px. The chosen panel finish was about 510 px tall.
- **Theme test on the T14s:** a link to the active theme plus `SIGUSR2` changed the colours of a running btop.

These results informed the design. They do not validate the delivered capability, and the Framework Laptop 13 Pro has
not been tested.

## Decision

Present resource usage at three depths: a bar indicator, a shell panel and btop.

This ADR partially supersedes [ADR 0025](0025-shell-panels.md) only by removing CPU and memory statistics from its
exclusions and adding the resource panel to its panel list. Its other exclusions and boundaries remain in force,
including those on a general control panel, background management services and a resident shell daemon.

- **Indicator:** Show one bar per physical core, the temperature and the memory percentage at the start of the right
  panel group. Swap and disk appear only as alert icons. Alerts change colour or show an icon and send no notification.
- **Panel:** Show CPU, memory, swap, GPU and root filesystem readings, 60-second histories and the five top
  processes. The panel is read-only except for its own alert thresholds. Ending a process stays in btop.
- **Sampling:** The shell reads CPU, temperature, memory and swap from `/proc` and `/sys` every two seconds, and disk
  usage every 60 seconds with a short-lived `df`. GPU and frequency are read only while a panel is open.
  Sampling stops while the session is locked. Pausing it must never prevent or delay locking.
- **Process list:** A Bash and `awk` helper takes one pass and exits. It runs only while a panel is open, as the
  session user and without extra privilege.
- **btop:** Deliver Arch's package unmodified, in one floating window that is focused when it is already open. Do not
  deliver `rocm-smi-lib`.
- **Privilege:** Accept exactly `cap_dac_read_search` and `cap_perfmon` on `/usr/bin/btop`, as Arch packages them.
  MirrorOS never calls `setcap` for btop. Configure compares the installed set with this one and fails with an
  actionable message on any difference, so a change in the package requires a new review.
- **User state:** Store threshold changes as sparse overrides in the existing `~/.config/mirroros/shell.json`.
  `~/.config/btop/btop.conf` belongs to the user: configure creates it only when absent, with the MirrorOS theme as
  its only setting, and never modifies an existing one.
- **Theme:** Every published theme provides a `btop.theme`. A link in the user's btop themes directory follows the
  active theme, and foreign content at that path is preserved and reported. A theme change sends `SIGUSR2` only to
  the btop processes of the calling user.

## Consequences and trade-offs

- Usage is visible at a glance, in detail with one shortcut and in full through btop, without a second bar.
- **Accepted risk:** `cap_dac_read_search` lets btop bypass file read permissions. A flaw in btop, or a program in
  the session that exploits one, could use it to read files the user cannot, including other users' and root's
  files. `cap_perfmon` similarly widens access to performance data. MirrorOS accepts this risk in exchange for the
  full monitor as Arch ships it, and adds no mitigation beyond checking the capability set.
- The capability check can stop configure after a legitimate package change until the new set is reviewed.
- The shell gains a permanent, low-cost sampling loop, and another panel and model to maintain.
- Reloading btop for a theme change may discard options changed inside it and not yet saved. This is inferred from
  its source and must be tested.
- GPU rows are available only for AMD GPUs through sysfs and are hidden elsewhere.

## Replacement or reversal boundary

Review this decision through a new ADR if btop's packaged capabilities change, if MirrorOS would need to grant a
privilege, if sampling requires a resident service, or if the panel would end processes or manage the system. Adding
`rocm-smi-lib` for one machine after the planned Framework comparison stays within this decision if the library adds a
useful reading and breaks none.

The surfaces can be removed separately. Removing btop also removes its accepted capabilities. Removal does not
permit deleting the user's `btop.conf` or `shell.json`.

## Required validation

- Obtain explicit acceptance before changing any implementation file.
- Test the model, process helper, alerts, threshold overrides, missing sensors and btop window handling.
- Test both configure contexts, an existing `btop.conf`, foreign content at the theme link, a changed capability set
  and an unchanged rerun. Confirm configure and its unchanged rerun on the reference VM.
- On the T14s, compare the readings with btop and check the indicator width, keyboard use, live theme change, pause
  while locked and CPU cost. Record the results as supervised and non-qualifying, because the T14s remains a
  recognized unqualified target under
  [ADR 0023](0023-recognized-unqualified-targets-and-target-hibernate-mode.md).
- Framework Laptop 13 Pro validation is pending. Its exploratory installation under ADR 0051 allows revisiting the
  default temperature threshold and comparing btop with and without `rocm-smi-lib` there; neither blocks plan 01-06.

## References

- [Story 4.9](../epics.md), its [resource-monitoring interview log](../technical-interviews/story-4-9-resource-monitoring_log.md)
  (DEC-001 through DEC-017, RISK-001 and RISK-002) and
  [consolidated plan](../technical-interviews/story-4-9-resource-monitoring_plan.md). Both reserved number 0053, which
  was allocated to another decision before this ADR was written.
- [ADR 0012: Owned Quickshell Desktop Shell](0012-owned-quickshell-desktop-shell.md)
- [ADR 0025: Shell Panels](0025-shell-panels.md)
- [ADR 0049: Screen Recording with Reel](0049-screen-recording-with-reel.md) for the precedent of accepting a packaged
  capability
- [ADR 0051: Exploratory Framework Installation Before Known-Good Promotion](0051-exploratory-framework-installation.md)
- [Arch `btop` package](https://archlinux.org/packages/extra/x86_64/btop/)

## Superseded by

`None`
