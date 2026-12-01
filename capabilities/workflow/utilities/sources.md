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

The mitmproxy version was checked against the official Arch package database. The preceding versions were
observed with `pacman -Si` in the reference VM. These observations are not pins.
