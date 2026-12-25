# Story 4.9 Resource Monitoring — Consolidated Plan

## Scope

This plan covers the Story 4.9 resource-monitoring group: CPU, memory, temperature and disk usage. The battery panel
review and the multi-monitor and HDR work stay outside it.

## Surfaces

MirrorOS presents resource usage at three depths: a compact bar indicator, a dedicated panel and btop. This keeps the
quick view the maintainer relies on in polybar without adding a second bar. [DEC-002]

The indicator takes about 80-150 px. It always shows per-core CPU bars, temperature and RAM, while swap and disk appear
only above a threshold, which limits the risk of overloading the single bar. [DEC-002, RISK-001]

The panel covers everything in the maintainer's polybar view plus GPU, history, top processes and a button that opens
btop. A second bottom bar, a panel without an indicator and btop alone were rejected. A toggleable bottom strip is not
included, but can be added later. [DEC-002]

## Full monitor

Btop is delivered exactly as Arch ships it, including `cap_dac_read_search` and `cap_perfmon`. Running it without them
would lose CPU watts. The trade-off is a binary that can bypass file read permissions, so an ADR must accept those two
capabilities and MirrorOS adds no others. [DEC-001, DEC-017]

`rocm-smi-lib` is not delivered. On the T14s, btop reads the AMD GPU correctly through sysfs, while the library broke GPU
power and PCIe traffic because btop prefers it whenever it is installed. Once the Framework runs MirrorOS, btop is
compared there with and without it. The library is added only for that machine if it brings a useful value that sysfs
lacks and breaks none that already work. The comparison does not block this plan. [DEC-015, TODO-002]

## Governance

ADR 0053, "Resource Monitoring with a Shell Panel and btop", precedes implementation. It starts as Proposed, and work
stops until the maintainer accepts it. It partially supersedes ADR 0025 only to remove CPU and memory statistics from
its exclusions, and it admits the indicator and panel without a resident service. It accepts exactly
`cap_dac_read_search` and `cap_perfmon` as Arch packages them, with a check that fails if the set changes. It records the
remaining risk: btop can read files outside the user's permissions, so a flaw in it could be abused from the session.
[DEC-001, DEC-002, DEC-017]

The first task updates the `AGENTS.md` rule on package facts, in its own commit. The development host becomes the first
source when it runs MirrorOS, otherwise the reference VM, with the Arch repositories for packages not installed there.
Facts come only from unmodified package files and are recorded with source, version and date. [DEC-016]

## Validation

Sensor-dependent behaviour is validated on the T14s as supervised, non-qualifying evidence, because the reference VM
exposes no `hwmon` sensors. The VM covers `configure` and its no-change rerun. Framework Laptop 13 Pro validation stays
pending until it runs MirrorOS. [DEC-003, TODO-002]

## Keyboard access

`SUPER + CTRL + T` opens the panel and `SUPER + SHIFT + T` opens btop, following the existing panel and application
conventions with one letter. The btop chord matches Omarchy; the panel chord is Omarchy's alternate theme switcher,
which MirrorOS never adopted, so `UPSTREAM.md` records its new use. [DEC-004]

## Btop window

Btop opens in a floating, centered Foot window with the app id `mirroros-btop`, so a quick check does not rearrange the
workspace. The shortcut and the panel button share one instance: they focus the existing window, even on another
workspace, or open it when none exists. `SUPER + T` tiles it when it should stay in view, and `q` or the close-window
binding closes it. The size starts at about 1200x750 logical pixels and is confirmed on the T14s display. Running btop
by hand in a terminal is unaffected. [DEC-005]

## Btop theme

Btop follows the active MirrorOS theme with exact colours. Every published theme gains a required `btop.theme`, and
`~/.config/btop/themes/mirroros.theme` links to the active one. `theme-set` sends `SIGUSR2` to the session user's btop
processes, so open windows change live, including those started by hand. [DEC-006]

Btop rewrites `btop.conf` on exit, so the file belongs to the user. Configure creates it only when absent, with
`color_theme = "mirroros"` as its only setting, and never modifies an existing one. Foreign content at the link path is
preserved and reported, and another theme chosen inside btop is kept. [DEC-006]

The reload may discard options changed inside btop and not yet saved. This is inferred from the source, so
implementation tests it and documents the result. [RISK-002]

## Panel contents

The panel is one 380 px column, the usual MirrorOS panel width. From top to bottom it shows: [DEC-007]

1. CPU usage, frequency and temperature, per-core bars and a 60-second history.
2. RAM and swap, with a 60-second history.
3. GPU usage, memory, temperature and power; and the root filesystem. Network rates stay in the Network panel. [DEC-018]
4. Five top processes, switchable between CPU and memory.
5. An action that opens btop.

`B` opens btop, `C` and `M` order the processes by CPU or memory, `Esc` closes the panel and `Tab` moves to the next
panel, as elsewhere in MirrorOS. The panel is read-only, so ending a process stays in btop. Missing sensors or GPU data
are hidden rather than shown as zero. CPU watts, which need privileges the panel will not have, and other filesystems
also stay in btop. [DEC-007, DEC-008]

The finish mixes the two reference panels and was chosen in a disposable prototype with live T14s data. From the Omarchy
Power panel it takes the hero with a large CPU figure, the column histories with hover details and the compact
label/value pairs. From Reel it takes the hairlines, the keycaps and the fixed key-hint footer, with `B` for btop
emphasised. RAM and swap sit side by side, and values over their threshold use the urgent colour. The mix keeps the
panel at about 510 px tall, against about 700 px for the pure Power style. [DEC-008, DEC-009]

The GPU row shows the total memory the GPU uses, dedicated plus shared. Dedicated VRAM alone reads as almost always full
on integrated graphics. [DEC-009]

## Bar indicator

The indicator shows one bar per physical core, valued by its busiest thread, then the temperature and the RAM
percentage. Swap and disk alerts appear only as an icon, which keeps the indicator at about 106 px idle and 140 px with
both alerts in the prototype; numeric alerts exceeded 215 px. Only the value over its threshold turns to the urgent
colour. [DEC-002, DEC-010, RISK-001]

Hovering shows the CPU, temperature, RAM, swap and disk figures, and a click opens the panel, which keeps one bar per
thread. Implementation replaces the prototype's RAM glyph, which looks like a CPU chip. [DEC-010]

## Sampling and alerts

CPU, temperature, RAM and swap are read every two seconds from `/proc` and `/sys` without spawning processes, and disk
usage every 60 seconds. GPU, frequency and processes are read every two seconds only while the panel is open.
The 60-second histories use 30 two-second columns and are already filled when the panel opens. Sampling stops while the
session is locked. [DEC-011]

By default, total CPU at 90%, temperature at 90 °C and RAM at 90% alert after 10 sustained seconds, and the root
filesystem alerts at 90%. Swap alerts when more than 256 MiB sits in disk-backed swap, because using zram is healthy. An
alert clears five points below its threshold. Individual core bars never turn red, since short peaks are normal, and
alerts only change colour or show an icon, without notifications. [DEC-010, DEC-011]

The user can change the thresholds by device and moment. The 90 °C default is a starting point for the T14s, which
publishes no critical CPU temperature, and is revisited on the Framework. [DEC-011, TODO-002]

`S` opens a settings view inside the panel, with one row per threshold. Up and down select a row, left and right adjust
it, `R` restores its default and `Esc` returns to the panel. Percentages and temperature move in steps of 5, disk-backed
swap moves through 128, 256, 512, 1024 and 2048 MiB, and each alert can be turned off past its maximum. Changes apply at
once and persist as sparse overrides in the existing `~/.config/mirroros/shell.json`, which stays editable by hand and
separate on each machine. The 10-second duration and the clearing margin are fixed. Named profiles are not included, but
can be added on top later. [DEC-012]

## Placement and menu

The indicator sits at the start of the right panel group, before Tailscale, so alerts grow away from the other panel
icons. The numbered shortcuts count panels by position: the resource panel becomes number 1 and the eight existing
panels move up by one, which uses the whole `SUPER + CTRL + 1` to `9` range. [DEC-013]

The menu gains `System › Resources`, which opens the panel, and `System › btop`, which focuses or opens the floating
btop window. The packaged btop entry is hidden from the application launcher so there is only one way to open it, and
searching for `btop` in the menu finds the MirrorOS entry. [DEC-005, DEC-013]

## Data collection

The shell reads CPU, RAM, swap and temperature directly from `/proc` and `/sys`, which costs about 0.1% of one core on
the T14s at the two-second cadence. A small Bash and `awk` helper lists the processes only while the panel is open, at
about 0.9% of one core with some 410 processes. There is no resident service. [DEC-011, DEC-014]

CPU sensors are found by `hwmon` name, `k10temp` or `coretemp`, because their numbers can change between boots. GPU data
comes from AMD sysfs without `rocm-smi-lib` or extra permissions, and the GPU rows are hidden on other vendors. An
unreadable value is hidden while the rest keeps working. Calculations and alert rules live in a pure JavaScript model
with automated tests, as in other panels. [DEC-014]
