# Resource monitoring

Story 4.9 plan 01-06 shows resource usage at three depths: an indicator in the bar, a shell panel and Arch's btop.
[ADR 0054](../adr/0054-resource-monitoring-with-a-shell-panel-and-btop.md) sets the boundaries. See the
[btop sources](../../capabilities/desktop/monitoring/sources.md) and the
[shell sources](../../capabilities/desktop/shell/sources.md#resource-indicator-and-panel-story-49-plan-01-06).

## Open

| Surface | How |
| --- | --- |
| Panel | `SUPER+CTRL+T`, a click on the indicator, or its positional chord (`SUPER+CTRL+1` by default) |
| btop | `SUPER+SHIFT+T`, `B` in the panel, or Apps → **Activity Monitor** |

btop opens in one floating window of 1200x750, or smaller when the display does not fit that size. Opening it again focuses that window, also from another workspace. The packaged
btop entry is hidden from the launcher because it would open an ordinary window; Activity Monitor replaces it. If btop cannot be opened, a
notification says so.

## Indicator

The indicator shows one bar per physical core, the CPU temperature and the RAM percentage. Each core bar follows its
busiest thread. Hover over it for the CPU, temperature, RAM, swap and disk figures. Swap and disk appear in the bar only
as icons while they alert.

## Panel

The panel shows CPU, RAM, swap, GPU and root filesystem usage, 60-second histories and the five top processes.

| Key | Action |
| --- | --- |
| `C` / `M` | Order processes by CPU / RAM |
| `B` | Open btop |
| `S` | Open the alert thresholds |
| `Tab` / `Shift+Tab` | Next / previous panel |
| `Esc` | Close |

The panel is read-only except for its thresholds. End processes in btop.

A value that cannot be read is hidden, never shown as zero. GPU values need an AMD GPU.

## Alerts

| Alert | Default | Range | `shell.json` key |
| --- | --- | --- | --- |
| CPU | 90% | 50–95 | `cpuAlert` |
| Temperature | 90 °C | 50–105 | `temperatureAlert` |
| RAM | 90% | 50–95 | `memoryAlert` |
| Swap on disk | 256 MiB | 128–2048 | `swapAlert` |
| Disk `/` | 90% | 50–95 | `diskAlert` |

- CPU, temperature and RAM alert after 10 seconds over their threshold. Swap and disk alert on the first reading.
- An alert clears 5 points below its threshold, or 5% below it for swap.
- Swap on disk does not count zram.
- Alerts change a colour or show an icon in the bar. They send no notification.

In the threshold view, the up and down arrows select, the left and right arrows adjust, `R` restores the default and
`Esc` returns to the panel. Going past the maximum turns the alert off. Changes apply at once.

Only values that differ from the default are stored, in `~/.config/mirroros/shell.json`:

```json
{ "version": 1, "bar": { "widgets": { "mirroros.resources": { "temperatureAlert": 85, "diskAlert": "off" } } } }
```

An invalid value falls back to its default. If the file cannot be read or is not valid, the threshold view says that
changes cannot be saved; correct the file first.

## Sampling

The shell reads CPU, temperature, RAM and swap every 2 seconds and disk usage every 60 seconds. GPU, frequency and
processes are read only while a panel is open. No service is added.

Sampling stops while the session is locked and the histories start again after unlocking, so they need one minute to
fill. The pause relies on hypridle: if it is not running, sampling continues while locked.

## btop theme and configuration

- Configure creates `~/.config/btop/btop.conf` only when it is absent, with `color_theme = "mirroros"` as its only
  setting. It never changes an existing file.
- To use the MirrorOS colours with an existing configuration, select the `mirroros` theme in btop's options.
- `~/.config/btop/themes/mirroros.theme` links to the active theme. Anything else at that path is kept and reported.
- A theme change recolours open btop windows. It also discards options changed inside btop and not yet saved. btop saves
  them when it exits.

## Privileges

Arch packages `/usr/bin/btop` with `cap_dac_read_search` and `cap_perfmon`. The first lets btop read files that your
user cannot, so a flaw in btop could expose them. ADR 0054 accepts this risk. MirrorOS sets no capability itself.

Configure fails if the installed set differs from those two. Do not correct it with `setcap`. Check it first:

```bash
getcap /usr/bin/btop    # expected: /usr/bin/btop cap_dac_read_search,cap_perfmon=ep
pacman -Qkk btop
```

If the package is unmodified, Arch changed the set and it needs a new review under ADR 0054.

## Limits

- CPU watts and filesystems other than `/` are only in btop.
- `rocm-smi-lib` is not delivered.
- `SUPER+CTRL+1` to `9` are all in use when every default panel is visible. A tenth panel would have no number.

## Remove

`sudo pacman -R btop` removes btop and its capabilities. The panel stays, but its btop actions then fail. Running
configure installs btop again. Your `btop.conf` and `shell.json` are kept.

To hide the indicator and the panel, remove `mirroros.resources` from a personal `bar.layout.right` list in
`shell.json`.

## Validation status

- **Reference VM (2026-12-25, `e1a5537`):** configure passed and its rerun reported all 46 steps unchanged, with
  `btop` 1.4.8-1 and exactly the two accepted capabilities. In the graphical session: the panel by IPC, global
  shortcut and position; its keys, thresholds and restoring a default; Tab to the next panel; one btop window from the
  panel, the menu search and another workspace; and a live theme change in the same btop process, with `btop.conf`
  unchanged. The process helper was seen while the panel was open and not while it was closed.
- **Reference VM, final code (2026-12-25, `49a8fd1`):** after the btop window size and the height of the core bars
  changed, configure passed again and its rerun reported all 46 steps unchanged. At 1920x1080 and scale 1.6 the
  installed window rule gives 1152x601, fully visible.
- **Not verified in the VM:** physical key chords, temperature and GPU values (the VM has no such sensors), alerts, and
  the pause while locked.
- **T14s (2026-12-25, `ee88271`, supervised and non-qualifying):** configure passed and its rerun reported all 46 steps
  unchanged. The maintainer approved the values against btop, the physical shortcuts and panel keys, the single btop
  window and the live theme change. A real temperature alert, a threshold kept after a shell restart and the pause while
  locked were measured. The swap and disk icons were seen together, at 138 px, only in a temporary copy with lowered
  limits. Sampling used about 0.2% of one core with the panel closed and 2.3% with it open, without drawing the panel.
- **Framework Laptop 13 Pro:** pending.

Local evidence is in `evidence/story-4-9/plan-01-06-vm/` and `evidence/story-4-9/resource-monitoring-t14s.md`.
