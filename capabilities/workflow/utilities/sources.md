# Command-line utilities workflow sources

| Arch `extra` package | Observed version | Role |
|---|---|---|
| [openbsd-netcat](https://archlinux.org/packages/extra/x86_64/openbsd-netcat/) | `1.239_1-1` | Provides `nc` for TCP connectivity checks (Story 4.6 D-031) |
| [bind](https://archlinux.org/packages/extra/x86_64/bind/) | `9.20.31-1` | Provides `dig` for DNS queries |
| [lsof](https://archlinux.org/packages/extra/x86_64/lsof/) | `4.99.7-1` | Lists open files and sockets |
| [strace](https://archlinux.org/packages/extra/x86_64/strace/) | `7.3-1` | Traces system calls |
| [wget](https://archlinux.org/packages/extra/x86_64/wget/) | `1.25.0-6` | Downloads files |
| [rsync](https://archlinux.org/packages/extra/x86_64/rsync/) | `3.5.2-3` | Synchronizes files |
| [pv](https://archlinux.org/packages/extra/x86_64/pv/) | `1.12.7-1` | Reports pipeline progress |
| [go-yq](https://archlinux.org/packages/extra/x86_64/go-yq/) | `4.54.1-1` | Provides the Go implementation of `yq`, not the Python `yq` |
| [libisoburn](https://archlinux.org/packages/extra/x86_64/libisoburn/) | `1.5.8.2-1` | Provides `xorriso` for ISO image operations |
| [mitmproxy](https://archlinux.org/packages/extra/any/mitmproxy/) | `12.3.1-2` | HTTP proxy CLI; no service or trust configuration |
| [fastfetch](https://archlinux.org/packages/extra/x86_64/fastfetch/) | `2.72.0-1` | Renders System > About; pulls in `yyjson` as a package dependency |

The mitmproxy version was checked against the official Arch package database. The fastfetch version was
observed with `pacman -Si fastfetch` on the lab VM using its existing `extra` database (2026-12-17),
without resynchronizing. The other versions were observed with `pacman -Si` in the reference VM. These
observations are not pins.

## System > About

- `about.jsonc` adapts [Omarchy's fastfetch configuration](https://github.com/omacom/omarchy/blob/36426992c/etc/fastfetch/config.jsonc) (MIT): it retains the section layout but uses MirrorOS data and native fastfetch modules.
- `about` is a MirrorOS-owned terminal launcher. It uses only the explicit About config and does not change `/etc/os-release`, `/etc/fastfetch`, or the user's fastfetch configuration. It polls the terminal size, as Omarchy's `omarchy-launch-about` does, because Bash can miss a resize while `read` blocks.
- The Terminal font row reads the `font` of MirrorOS's Foot defaults and then of the user's `foot.ini`, because fastfetch 2.73.1 does not follow Foot's `include` and reports Foot's built-in font (observed on the T14s, 2026-12-28). A font set in another included file is not seen.
- `about-logo.txt` is a checked-in, 3× enlargement of `install/confirmation/symbol.txt`, the shared symbol governed by [ADR 0019](../../../docs/adr/0019-shared-symbol-and-live-splash.md).
