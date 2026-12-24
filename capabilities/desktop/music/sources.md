# Music sources

## cliamp

- [`cliamp` v3.0.2](https://github.com/bjarneo/cliamp/tree/v3.0.2), bjarneo, MIT. The reviewed local `cliamp/PKGBUILD` is
  derived from [bjarneo's AUR recipe 3.0.2-1](https://aur.archlinux.org/cgit/aur.git/commit/?h=cliamp&id=fa8abc0b21f0da8836385a2f04092dcdd5acbfdc).
  The tagged source archive is pinned by SHA-256 `0172ae9c88a69f76834c0d90fa6be5049b921ed67f3e9e93c6cef27663f777fd`.
  The local recipe adds attribution, drops `python-secretstorage` from the optional dependencies and sets `!debug`
  so `makepkg --packagelist` returns only the runtime package even with Arch's default `debug` option. The CGO PIE
  build, binary, desktop entry, icons and MIT license installation are unchanged. MirrorOS ships no player
  configuration, welcome track or browser-cookie integration.
- `build-cliamp` follows the MirrorOS-owned `desktop/files/build-strata` pattern. The target user builds with `makepkg`
  in `$XDG_CACHE_HOME/mirroros/cliamp` (default: `~/.cache/mirroros/cliamp`), without dependency installation. Configure
  installs only the resulting package with privileges, including when building inside the installer target.
- An installation uses the package compiled by the ISO build when it matches
  ([ADR 0053](../../../docs/adr/0053-prebuilt-local-packages-in-the-iso.md)), including the exact versions of the five
  audio libraries that the binary links.
- `cliamp` is registered in `system/maintenance/external-packages.json`; maintenance rebuilds it when its recipe or
  builder changes.

## Arch packages

Versions observed with `pacman -Si` in `mirroros-ref` on 2026-12-20 using its existing sync database. These are
observations, not pins. `desktop/files` already ensures `ffmpeg`; `system/audio` provides the PipeWire ALSA output.

| Package | Repository | Observed version |
| --- | --- | --- |
| `base-devel` | core | `1-2` |
| `go` | extra | `2:1.27.5-1` |
| `alsa-lib` | extra | `1.2.16.1-1` |
| `flac` | extra | `1.5.0-1` |
| `libvorbis` | extra | `1.3.7-4` |
| `libogg` | extra | `1.3.6-1` |
| `mpg123` | extra | `1.34.1-1` |
| `ffmpeg` | extra | `2:9.1-4` |
| [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) | extra | `2026.12.12-1` |
| [`spotify-launcher`](https://github.com/kpcyrd/spotify-launcher/tree/v0.6.7) | extra | `0.6.7-3` |

## Spotify runtime download

MirrorOS installs only Arch's `spotify-launcher`. At launch it downloads the proprietary client from Spotify's APT
repository into the user's home, authenticating the release metadata with Spotify's pinned OpenPGP key
`5384CE82BA52C83A` and checking the package against the authenticated hashes. Configure does not download the client,
launch Spotify, or manage its user state or account.

## Spotify launcher configuration

`spotify-launcher.conf` is a MirrorOS default based on the Wayland arguments documented by
[upstream v0.6.7](https://github.com/kpcyrd/spotify-launcher/blob/v0.6.7/contrib/spotify-launcher.conf).
The [Arch extra 0.6.7-3 recipe](https://gitlab.archlinux.org/archlinux/packaging/packages/spotify-launcher/-/blob/0.6.7-3/PKGBUILD)
installs that upstream file verbatim as the pacman backup file `/etc/spotify-launcher.conf`. Its SHA-256, calculated
from the upstream tag, is `83c3c6057a71cf501dc8933914cb79edcb49844634958bcd0e63d4166fa4c1b2`.
Configure adopts only that pristine vendor file on first delivery, updates its own unedited delivery, and creates the
file if absent. Other contents and symlinks are preserved. [Upstream config lookup](https://github.com/kpcyrd/spotify-launcher/blob/v0.6.7/src/config.rs)
prefers the user's configuration directory to `/etc`. The default does not force a device scale factor.
