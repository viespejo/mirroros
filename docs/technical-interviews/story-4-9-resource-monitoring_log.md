# Story 4.9 Resource Monitoring — Decision Log

## DEC-001
- **Question**: Which full resource monitor does MirrorOS deliver, and does it keep the file capabilities Arch grants it?
- **Context/Nuances**: Arch ships `btop` 1.4.8-1 with `cap_dac_read_search` and `cap_perfmon` on its binary; `htop` and `bottom` carry none. The maintainer has always used btop exactly as Arch ships it, and Omarchy runs it the same way without mitigation. Unprivileged btop, tested on the T14s, still reads temperatures and AMD GPU data through sysfs but loses CPU watts. The capabilities let the binary bypass file read permissions. ADR 0049 accepts capabilities only for `gsr-kms-server`, so it does not cover btop.
- **User Response**: Confirmed.
- **Decision**: Deliver Arch's btop unmodified with its two packaged capabilities. MirrorOS adds no further privilege. An ADR must accept those two capabilities, and only those.
- **Status**: Accepted

## DEC-002
- **Question**: Which surfaces present resource usage in daily use?
- **Context/Nuances**: The maintainer relies heavily on a quick view in an i3/polybar bottom bar, but does not want to overload the single MirrorOS bar. Noctalia and eight Quickshell projects were studied as references only; their dominant pattern is a compact indicator that opens a panel, sometimes with btop access. Omarchy ships no equivalent surface. ADR 0025 excludes the CPU and memory statistics panel. Alternatives: btop only (no quick view); B, a second bottom bar; C, a shortcut-opened panel without an indicator; D, option A plus a toggleable bottom strip.
- **User Response**: Option A, with the recommended always-visible data.
- **Decision**: Deliver a compact bar indicator, a dedicated panel and btop. The indicator takes about 80-150 px and always shows per-core CPU bars, temperature and RAM; swap and disk appear only above a threshold. The panel covers everything in the maintainer's polybar view plus GPU, history, top processes and a button that opens btop. Btop only, B and C are rejected; D is not included and can be added later. An ADR must lift the ADR 0025 exclusion.
- **Status**: Accepted

## DEC-003
- **Question**: Where is the capability validated?
- **Context/Nuances**: The reference VM exposes no `hwmon` sensors. The T14s runs an updated MirrorOS installation with real sensors and AMD integrated graphics, but it is not a qualified physical target.
- **User Response**: Confirmed.
- **Decision**: Validate sensor-dependent behaviour on the T14s as supervised, non-qualifying evidence. Use the VM for `configure` and its no-change rerun.
- **Status**: Accepted

## TODO-001
- **Question**: What must the ADR cover?
- **Context/Nuances**: A new shell surface and accepted capabilities both require an ADR before implementation.
- **User Response**: Confirmed.
- **Decision**: Scope resolved by DEC-017; the ADR itself is written and accepted within the plan.
- **Status**: Closed

## TODO-002
- **Question**: When is the Framework Laptop 13 Pro validated?
- **Context/Nuances**: Its arrival is expected on 2026-12-23.
- **User Response**: Confirmed.
- **Decision**: Keep its hardware-dependent validation pending until it runs MirrorOS. ADR 0051 allows an exploratory, non-qualifying installation there, which is enough for this check.
- **Status**: Pending

## TODO-003
- **Question**: Is `rocm-smi-lib` delivered for AMD GPU data?
- **Context/Nuances**: The maintainer does not want it ruled out a priori. On the T14s the library (about 22 MB) gave worse results than sysfs: GPU power and PCIe traffic failed, and btop prefers the library whenever it is installed.
- **User Response**: Confirmed as pending.
- **Decision**: Resolved by DEC-015.
- **Status**: Closed

## TODO-004
- **Question**: Should `AGENTS.md` accept package facts from an updated MirrorOS installation?
- **Context/Nuances**: The proposed rule requires unmodified package files and a recorded machine and date; local configuration still cannot serve as a default.
- **User Response**: Confirmed as pending.
- **Decision**: Wording resolved by DEC-016.
- **Status**: Closed

## RISK-001
- **Question**: Can the indicator overload the single bar?
- **Context/Nuances**: This is the maintainer's main concern about a permanent indicator.
- **User Response**: Confirmed.
- **Decision**: Mitigate with the bounded width and threshold-only swap and disk.
- **Status**: Accepted

## DEC-004
- **Question**: Which shortcuts open the resource panel and btop?
- **Context/Nuances**: MirrorOS panels use `SUPER + CTRL + <letter>` and applications usually use `SUPER + SHIFT + <letter>`. Both `T` chords are free. Omarchy opens btop with `SUPER + SHIFT + T` and uses `SUPER + CTRL + T` as an alternate theme switcher, which `UPSTREAM.md` records as not adopted. Alternatives: a panel shortcut only, with btop reached from the panel or menu; or `SUPER + SHIFT + T` for the panel, which breaks the panel convention.
- **User Response**: Option A.
- **Decision**: `SUPER + CTRL + T` opens the resource panel and `SUPER + SHIFT + T` opens btop. Record the new use of `SUPER + CTRL + T` in `UPSTREAM.md`. The key that opens btop from inside the panel is decided with the panel contents.
- **Status**: Accepted

## DEC-005
- **Question**: How is the btop window presented?
- **Context/Nuances**: Music focuses or opens a tiled Foot window; About uses a floating, centered, fixed-size Foot window. Alternatives: a tiled single window, which rearranges the workspace on every quick check; or a new tiled window each time, which accumulates instances.
- **User Response**: Option A.
- **Decision**: Open btop in a floating, centered, single Foot window with `--app-id=mirroros-btop`. `SUPER + SHIFT + T` and the panel button focus the existing window, even on another workspace, or open it when none exists. `SUPER + T` can tile it, and it closes with `q` or the close-window binding. Its size starts at about 1200x750 logical pixels and is confirmed on the T14s display. Running btop by hand in a terminal is unaffected.
- **Status**: Accepted

## DEC-006
- **Question**: How does btop follow the active theme without overwriting personal configuration?
- **Context/Nuances**: Btop rewrites `~/.config/btop/btop.conf` on exit, so that file belongs to the user. A link to the active theme plus `SIGUSR2` was tested on the T14s and changes colours live. Alternatives: seed btop's `TTY` theme, which needs no theme files but loses gradients and leaves open windows with the old colours because Foot is not retinted; or no integration.
- **User Response**: Option A.
- **Decision**: Each published theme gains a required `btop.theme`, like `foot.ini`. `~/.config/btop/themes/mirroros.theme` links to the active theme's file; foreign content at that path is preserved and reported. Configure creates `btop.conf` only when absent, with `color_theme = "mirroros"` as its only setting, and never modifies an existing one. `theme-set` sends `SIGUSR2` to the session user's btop processes, including those started by hand. A different theme chosen inside btop is kept.
- **Status**: Accepted

## RISK-002
- **Question**: Can a theme switch discard options changed inside a running btop?
- **Context/Nuances**: `SIGUSR2` makes btop reload `btop.conf`, while btop normally saves its options on exit. The loss is inferred from the source, not tested.
- **User Response**: Accepted with DEC-006.
- **Decision**: Test it during implementation and document the observed behaviour.
- **Status**: Accepted

## DEC-007
- **Question**: What does the panel show, and how is it organised?
- **Context/Nuances**: The Network panel already shows live download and upload rates, so a summary row is enough here. CPU watts need privileges the panel will not have. Alternatives: tabs, which need navigation and duplicate btop; or a minimal panel without history or processes, which reduces DEC-002.
- **User Response**: Option A; the content and layout are liked very much. The visual finish and key help should draw on the Reel panel and on the battery graphs in the latest Omarchy Power panel, explored through a prototype before deciding the final look.
- **Decision**: Use one 380 px column, in this order: CPU (usage, frequency, temperature, per-core bars, 60 s history); RAM and swap with a 60 s history; GPU (usage, VRAM, temperature, power), root filesystem and network rates; five top processes, switchable between CPU and memory; and an Open btop action. `B` opens btop, `Tab` switches the process order and `Esc` closes. The panel is read-only: ending processes stays in btop. Missing sensors or GPU data are hidden rather than shown as zero. CPU watts and other filesystems stay in btop.
- **Status**: Accepted

## TODO-005
- **Question**: What is the final visual finish of the panel and its key help?
- **Context/Nuances**: References: the MirrorOS Reel panel and the latest Omarchy Power panel, whose battery graphs MirrorOS has not adopted. The battery panel itself stays out of scope.
- **User Response**: Compare options in a prototype before deciding.
- **Decision**: Resolved for the panel by DEC-009 after the prototype review.
- **Status**: Closed

## DEC-008
- **Question**: How is the visual finish explored, and which keys order the process list?
- **Context/Nuances**: DEC-007 gave `Tab` to the process order, but `Tab` already moves to the next panel across MirrorOS panels. The Omarchy Power panel at `2ddeb691a` offers a large hero figure, rounded progress bars, column history with hover details and paired label/value rows. Reel offers a fixed key-hint footer, keycaps beside actions, hairlines and a compact finish.
- **User Response**: Yes.
- **Decision**: Build a disposable prototype under `/tmp`, outside the repository, as a standalone window on the T14s that installs nothing and does not touch the running shell. It uses copies of the MirrorOS components with real `/proc` and `/sys` readings, and compares a Power style, a Reel style and a mix of both, plus bar indicator versions and a simulated high load. In the panel, `C` orders processes by CPU and `M` by memory; `Tab` keeps moving to the next panel. This supersedes only the `Tab` assignment in DEC-007.
- **Status**: Accepted

## DEC-009
- **Question**: Which visual finish does the panel use?
- **Context/Nuances**: The prototype compared three finishes with live T14s data. The Power style was about 700 px tall, against about 510 px for the Reel style and the mix. It also showed that dedicated VRAM is misleading on integrated graphics: the T14s reserves 512 MB, which reads as almost always full while the GPU also uses shared RAM.
- **User Response**: Option 3, the mix.
- **Decision**: Use the mix: the Power hero with a large CPU figure, per-core bars, 60 s column histories with hover details, RAM and swap side by side, and compact label/value pairs, with Reel's hairlines, keycaps and fixed key-hint footer (`Tab`, `Esc` and an emphasised `B` for btop). Values over their threshold use the urgent colour. The GPU row shows the total memory used by the GPU, dedicated plus shared, instead of dedicated VRAM alone.
- **Status**: Accepted

## DEC-010
- **Question**: Which indicator goes in the bar?
- **Context/Nuances**: Measured in the prototype: A, 16 threads with numeric alerts, takes 122 px idle and 233 px with both alerts; B, 8 cores with numeric alerts, takes 106 px and 217 px; C, 8 cores with icon-only alerts, takes about 106 px and 140 px. Only C stays inside the 80-150 px agreed in DEC-002.
- **User Response**: Option C, with the proposed rules.
- **Decision**: Show one bar per physical core, valued by its busiest thread, then temperature and RAM percentage. Swap and disk alerts appear as an icon without a figure. Only the value over its threshold turns to the urgent colour. Hovering shows CPU, temperature, RAM, swap and disk figures, and a click opens the panel. The panel keeps per-thread bars. The prototype's RAM glyph looks like a CPU chip, so implementation chooses a clearer one.
- **Status**: Accepted

## DEC-011
- **Question**: Which alert thresholds and refresh rate are used?
- **Context/Nuances**: The T14s swap combines zram (14.8 GiB, priority 100) and a disk swapfile (15 GiB, hibernation and fallback). Using zram is healthy, so a percentage of total swap is a poor signal. The T14s publishes no critical CPU temperature. Alternatives: a 1 s cadence, which doubles the permanent readings; or configurable thresholds, first offered as a separate option with a maintenance cost.
- **User Response**: Option A, but with thresholds configurable by device and moment.
- **Decision**: Defaults: total CPU at 90%, temperature at 90 °C and RAM at 90%, each sustained for 10 s; more than 256 MiB used in disk-backed swap; and the root filesystem at 90%. An alert clears 5 points below its threshold. Per-core bars never turn red on their own. This replaces the prototype's 50% swap threshold. Thresholds are user-configurable; the mechanism is decided next. CPU, temperature, RAM and swap are read every 2 s from `/proc` and `/sys` without spawning processes, and disk every 60 s. GPU, network, frequency and processes are read every 2 s only while the panel is open. The 60 s history uses 30 two-second columns and is already filled when the panel opens. Sampling stops while the session is locked. There are no notifications. The 90 °C default is revisited on the Framework.
- **Status**: Accepted

## DEC-012
- **Question**: Where are the alert thresholds changed?
- **Context/Nuances**: The shell already stores sparse per-widget overrides in `~/.config/mirroros/shell.json`, which reloads live and belongs to each machine. That covers the device; changing thresholds for the moment needs quicker access. Alternatives: editing the file only; or the settings view plus named profiles, which adds state and names to maintain and can be layered on later.
- **User Response**: Option B.
- **Decision**: Add a settings view inside the panel, opened with `S` and shown in the key-hint footer. Up and down select a row, left and right adjust it, `R` restores that row's default and `Esc` returns to the panel. CPU, temperature, RAM and disk move in steps of 5; disk-backed swap moves through 128, 256, 512, 1024 and 2048 MiB. Past the maximum, an alert can be turned off. Changes apply and persist at once through the existing `shell.json` mechanism, and manual edits keep working. The 10-second duration and the 5-point clearing margin are fixed. No profiles.
- **Status**: Accepted

## DEC-013
- **Question**: Where do the bar indicator and the menu entries go?
- **Context/Nuances**: `SUPER + CTRL + 1` to `9` open the right-section panels by position; eight exist, so the new one fits as the ninth. The btop package ships its own desktop entry, which would open an ordinary window instead of the DEC-005 one. Alternatives: the far right after Power, which keeps the current numbers but moves the other icons when an alert appears; or the center, which is the clearest area today.
- **User Response**: Option B; the numbered shortcuts are not memorised yet, so shifting them does not matter.
- **Decision**: Place the indicator at the start of the right panel group, before Tailscale. The panel becomes number 1 and the existing panels move up by one. Alerts then grow away from the other panel icons. The menu gains `System › Resources`, which opens the panel, and `System › btop`, which focuses or opens the DEC-005 window. The packaged btop entry is hidden from the application launcher, and searching for `btop` in the menu finds the MirrorOS entry.
- **Status**: Accepted

## DEC-014
- **Question**: How are the readings collected?
- **Context/Nuances**: Measured on the T14s: reading CPU, RAM, swap and temperature directly from QML costs about 2 ms of CPU per pass, or about 0.1% of one core at a 2 s cadence. Listing about 410 processes with an `awk` pass costs about 19 ms, or about 0.9% of one core. Alternatives: one permanent helper for every reading, which leaves another process to supervise; or adapting a studied Quickshell project, which are young and partly depend on Python.
- **User Response**: Option A.
- **Decision**: The shell reads the permanent values directly through `FileView`. A small Bash and `awk` helper lists processes only while the panel is open; there is no resident service. CPU sensors are found by `hwmon` name (`k10temp` or `coretemp`), never by number. GPU data comes from AMD sysfs without `rocm-smi-lib` or extra permissions, and the GPU rows are hidden on other vendors. Calculations and alert rules live in a pure JavaScript model with automated tests. An unreadable value is hidden while the rest keeps working.
- **Status**: Accepted

## DEC-015
- **Question**: Is `rocm-smi-lib` delivered?
- **Context/Nuances**: It only affects btop, because the panel reads the GPU through sysfs. On the T14s, btop without the library showed GPU usage, memory, temperature, frequency and power; with it, GPU power and PCIe traffic failed, because btop prefers the library whenever it is installed. Alternatives: include it on every AMD machine, as Omarchy does; or reject it for good without testing the Framework.
- **User Response**: Option A.
- **Decision**: Do not deliver it now. Once the Framework runs MirrorOS, compare btop there with and without the library, and include it only for that machine if it adds a useful value that sysfs lacks and breaks none that already work. The comparison does not block this plan.
- **Status**: Accepted

## DEC-016
- **Question**: Which sources of package facts does `AGENTS.md` accept, and in what order?
- **Context/Nuances**: The current rule accepts only the reference VM and the Arch repositories, which excludes the T14s although it runs an updated MirrorOS. A first proposal added MirrorOS installations as a third source with extra conditions.
- **User Response**: More direct: prioritise the host when it runs MirrorOS, otherwise use the VM. The shorter wording was then approved.
- **Decision**: Replace the rule with: "Derive vendor package facts (versions, packaged file contents and hashes, defaults) from the development host when it runs MirrorOS, otherwise from the reference VM. Use the current Arch repositories for packages not installed there. Take facts only from unmodified package files (`pacman -Qkk <package>`), never from local configuration. Record the source, version and date in the governing `sources.md`." Apply it as the first task of the plan, in its own commit. The rule does not change validation: `configure` and its no-change rerun stay on the VM (DEC-003).
- **Status**: Accepted

## DEC-017
- **Question**: What is the ADR scope?
- **Context/Nuances**: Alternatives: two ADRs, one for the panel and one for the capabilities, which reviews the risk separately but splits one capability across two documents. ADR 0049 already combined recording, its panel and its privileges. The question proposed number 0051, but 0051 and 0052 were allocated on 2026-12-23, so the next unused number applies.
- **User Response**: Option A, with the checkpoint.
- **Decision**: Write one ADR, 0053, "Resource Monitoring with a Shell Panel and btop". It partially supersedes ADR 0025 only to remove CPU and memory statistics from its exclusions; admits the indicator and panel with in-shell sampling, no resident service and the on-demand process helper; and accepts exactly `cap_dac_read_search` and `cap_perfmon` as Arch packages them, with a check that fails if the set changes. It records the accepted risk that btop can read files outside the user's permissions and that a btop flaw, or a program exploiting it from the session, could abuse this. It also records the user state: thresholds in `shell.json` and a user-owned `btop.conf`. The ADR starts as Proposed and implementation stops until the maintainer accepts it.
- **Status**: Accepted

## DEC-018
- **Question**: Does the resource panel show network rates?
- **Context/Nuances**: Raised on 2026-12-25 during plan 01-06. In the prototype, the maintainer had read the download and upload rates as GPU values. They are network rates, which the Network panel already shows. Alternative: keep them as a summary row.
- **User Response**: Remove them.
- **Decision**: The resource panel shows no network rates and the shell does not read them for it. This supersedes only the network rates in DEC-007 and DEC-011.
- **Status**: Accepted
