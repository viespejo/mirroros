# Resource monitoring sources

## btop

- Package: Arch `extra/btop` 1.4.8-1, unmodified, Apache-2.0, from [aristocratos/btop](https://github.com/aristocratos/btop).
- Observed on 2026-12-24 in the package downloaded from the Arch repositories, because btop was not installed on the
  development host. The packager signature was valid. SHA-256:
  `a64c95e16a7d11cc9cb1100cf94844ce43b57f50063f247a66e96fcf2984b907`. The version is an observation, not a pin.
- File capabilities: exactly `cap_dac_read_search,cap_perfmon=ep` on `/usr/bin/btop`, accepted by
  [ADR 0054](../../../docs/adr/0054-resource-monitoring-with-a-shell-panel-and-btop.md). `apply` compares the output of
  `getcap` with that set and fails on any difference. MirrorOS never calls `setcap`.
- Observed again on 2026-12-25 on the reference VM, installed by configure from `extra`: 1.4.8-1, `pacman -Qkk` with no
  altered files, and the same file capabilities. A running btop had exactly those two as permitted and effective.
- `rocm-smi-lib` is an optional dependency of the package and is not delivered (ADR 0054).

## Launcher entry

`mirroros-activity-monitor.desktop` adapts `applications/Activity Monitor.desktop` from
[Omarchy `2ddeb691a`](https://github.com/omacom/omarchy/blob/2ddeb691a80461c233759516d9ae3ecc971b6d36/applications/Activity%20Monitor.desktop)
(MIT, David Heinemeier Hansson; text in the shell's [`LICENSE.omarchy`](../shell/LICENSE.omarchy)). It keeps the name,
comment, icon and categories. `Exec` runs the owned `monitor-open`, so the launcher focuses the same single window as
`SUPER+SHIFT+T`. The `btop` keyword keeps the application searchable by that name. Omarchy's titlebar icon key is omitted.
The packaged `btop` entry stays hidden by `launcher.hides`.

## User configuration

`prepare-btop` is MirrorOS-owned code that follows the interface and home resolution of
[`libadwaita-link`](../../visual/theme/sources.md#libadwaita-colors).

| Path | Rule |
| --- | --- |
| `~/.config/btop/btop.conf` | Created only when absent, with `color_theme = "mirroros"` as its only setting. An existing file is never modified. |
| `~/.config/btop/themes/mirroros.theme` | Link to `btop.theme` in the active theme. Created only when absent; foreign content is preserved and reported. |

If `~/.config/btop` or its `themes` directory is a link or not a directory, nothing below it is created or changed, and
the path is reported. The theme files and the live reload belong to
[visual/theme](../../visual/theme/sources.md#btop-colors).

## Reload behaviour

btop reads its configuration again on `SIGUSR2`. Tested on 2026-12-24 with the 1.4.8-1 binary in an isolated
configuration: with a complete `btop.conf`, the options changed inside btop and not yet saved returned to the values in
the file. `update_ms` went from 2100 to 2000 and `proc_reversed` from `true` to `false`. The reload did not write the
file. btop saves its options when it exits, so a theme change discards only those changed since it started or last saved.
Options missing from the file kept their current value, as with the file MirrorOS creates until btop first saves it.
The extracted binary had no file capabilities, which do not take part in reading the configuration.

On 2026-12-25 the installed binary, with its capabilities, changed colours live on the reference VM: `theme-set` found
and signalled it, the process stayed the same and `btop.conf` was unchanged.
