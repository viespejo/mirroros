# Desktop portal sources and ownership

Story 4.5 delivers the desktop portal stack, the Secret service, the default viewers and the desktop's default
application associations as a neutral capability (DEC-012). No upstream code or configuration is copied; every file here is original MirrorOS
configuration. Configure records the installed package versions in `packages.tsv`.

| Package | Repository | License (SPDX) | Role |
|---|---|---|---|
| `xdg-desktop-portal` | Arch **extra** | `LGPL-2.1-or-later` | Portal frontend (`org.freedesktop.portal.Desktop`), D-Bus-activated user unit |
| `xdg-desktop-portal-gtk` | Arch **extra** | `LGPL-2.0-or-later` | GTK backend: FileChooser fallback after Strata (`strata;gtk`, the Story 4.5 outcome), Settings and other GTK interfaces |
| `gnome-keyring` | Arch **extra** | `GPL-2.0-or-later AND LGPL-2.1-or-later` | `org.freedesktop.secrets` and the `Secret` portal backend |
| `dconf` | Arch **extra** | `LGPL-2.1-or-later` | System defaults database read by the GTK backend's Settings answer |
| `imv` | Arch **extra** | `MIT` | Default image viewer (`imv.desktop`) |
| `papers` | Arch **extra** | `GPL-2.0-or-later` | Default PDF viewer (`org.gnome.Papers.desktop`) |
| `mpv` | Arch **extra** | `GPL-2.0-or-later AND LGPL-2.1-or-later` | Default video player (`mpv.desktop`) |

The Hyprland backend (`xdg-desktop-portal-hyprland`, Screenshot and ScreenCast with `hyprland-share-picker`), the
portal preferences in `/etc/xdg/xdg-desktop-portal/hyprland-portals.conf` and the portal-dialog window rules belong
to the Hyprland provider; see its [UPSTREAM.md](../compositor/providers/hyprland/UPSTREAM.md). The file manager,
its FileManager1 and FileChooser integrations and its desktop entry belong to `desktop/files`.

## Session environment

uwsm exports `WAYLAND_DISPLAY`, `XDG_CURRENT_DESKTOP=Hyprland`, `XDG_SESSION_TYPE`, `DISPLAY` and
`HYPRLAND_INSTANCE_SIGNATURE` to the user manager, and the frontend and backends run as D-Bus-activated user units in
that environment (verified in the reference VM during planning). MirrorOS adds no environment propagation code.
Configure never starts, restarts or reloads a user or portal service: a running frontend keeps its configuration, so
portal changes take effect at the next login (DEC-019).

## Keyring boundary

gnome-keyring is unlocked and started at SDDM login by the `pam_gnome_keyring.so` lines that the `sddm` package
ships in `/etc/pam.d/sddm` (`auth`, `password use_authtok`, `session auto_start`). MirrorOS does not add, edit or
replace any PAM file (DEC-011); configure only reads those lines once SDDM is installed, and reports them as
unavailable earlier in the step order because `desktop/login` installs SDDM. A missing integration is a finding
routed through review, not a MirrorOS PAM change.

The keyring and its contents are runtime state under the user's home: no password, secret, collection or item is
delivered, read, logged or stored in the repository or in evidence. `passwd` does not re-encrypt the `login`
keyring; after a password change the keyring keeps the old password until it is changed or recreated, as the
[portals and files procedure](../../../docs/procedures/portals-and-files.md) describes. The screen lock does not lock
the keyring. `gcr-ssh-agent`, KeePassXC and cloud password managers are out of scope.

## Default applications

`/etc/xdg/mimeapps.list` is the single owner of the desktop's system default associations (DEC-014). This plan
declares `inode/directory=io.github.lgse.Strata.desktop`. Story 4.5's [browser capability](../browser/sources.md)
adds HTTP, HTTPS, HTML and XHTML defaults for `google-chrome.desktop` here rather than creating another
association file. The browser step checks the selected user's HTTPS handler and reports other choices as notices.
A user `mimeapps.list` keeps precedence and is a user choice:
`portal-check` reports it as a notice and configure never fails on it. In running context configure checks the
system association with `xdg-mime query default inode/directory` in an environment without user directories, once
the Strata desktop entry exists.

### Default viewers

Story 4.5's final Area 7 plan adds imv for JPEG, PNG, GIF, WebP, BMP and TIFF, Papers for PDF and mpv for MP4,
WebM, Matroska, QuickTime, AVI and MPEG video. No audio type, `application/ogg` or `mailto` default is declared;
those stay with the packaged entries or the user's choice. The step installs the packages and publishes the file;
it adds no postcondition on the resolved viewer, and a user `mimeapps.list` keeps precedence.

The package facts were read on `mirroros-ref` (`pacman -Si`, then the packages downloaded from the configured Arch
mirror and extracted under `/tmp` without installing them):

| Package | Version | Package SHA-256 | Desktop entry and relevant `MimeType=` entries |
|---|---|---|---|
| `imv` | `5.0.1-3` | `d0550620203ccf89bf91211410b7eec11ba6dc0d1a59e9575a1f764605d54334` | `imv.desktop` (`NoDisplay=true`): `image/jpeg`, `image/png`, `image/gif`, `image/webp`, `image/bmp`, `image/tiff` |
| `papers` | `51.1-1` | `3870074d36ebef72c5d888a4bebd92efde62204c0659b6680dcc182e2a0e3e61` | `org.gnome.Papers.desktop`: `application/pdf` |
| `mpv` | `1:0.42.0-3` | `7b04b820ad1649732e7dbc27707c656101e5a694944f6606376004ca774384e4` | `mpv.desktop`: `video/mp4`, `video/webm`, `video/x-matroska`, `video/quicktime`, `video/vnd.avi`, `video/x-msvideo`, `video/mpeg` |

Names were checked against `shared-mime-info 2.5.1-2` on the same VM. All selected image, PDF, MP4, WebM,
QuickTime, AVI and MPEG names are canonical except as noted. The canonical Matroska type is `video/matroska`, but
`mpv.desktop` declares only its alias `video/x-matroska`; AVI's canonical type is `video/vnd.avi`, and its alias
`video/x-msvideo` is what `file --mime-type` reports. The file therefore maps both the canonical name and that
alias for Matroska and AVI: GIO resolves aliases, while the generic `xdg-mime` lookup matches keys literally. No
other alias is added. `imv.desktop` is hidden from application menus but remains a valid default. Papers also
advertises `image/tiff`; the system default keeps TIFF on imv.

## Dark Settings answer

`/etc/dconf/profile/user` (`user-db:user`, `system-db:local`) and
`/etc/dconf/db/local.d/00-mirroros-appearance` (`org/gnome/desktop/interface color-scheme='prefer-dark'`) make the
GTK backend's Settings portal answer dark (`1`) unless the user sets a value (DEC-010). Configure compiles
`/etc/dconf/db/local` with `dconf update` through `cfg_run` only when one of those files changed or the database is
missing. `cfg_run` uses umask `022` even during guided installation. Configure checks that the compiled database is
an owned regular file, not a symlink, and repairs its mode to `0644` when needed without rebuilding it. On
`mirroros-ref`, the clean guided installation had left this database at `0600`; restoring read access made both
GTK and icon preferences resolve to `MirrorOS-default` for the session user. Configure never writes user dconf
or GSettings. Story 4.8's session `theme-set` command derives `color-scheme` from the published theme's `mode`
without replacing a personal setting.

The same key file sets `gtk-theme='MirrorOS-default'`, so native GTK3 and GTK4 applications use the MirrorOS theme
without a global `GTK_THEME` or per-application launcher. The value names the native lookup entry
`/usr/share/themes/MirrorOS-<theme>` that `visual/gtk4` and `visual/gtk3` publish for each theme, named after the
theme directory that `current/theme` and the theme resolver use ([theme sources](../../visual/theme/sources.md)).
This file remains the single dconf owner; a user `gtk-theme` value takes precedence. `theme-set` changes
`current/theme` and updates the setting if unset or MirrorOS-owned. GTK reloads running applications when that key
changes; libadwaita applications follow their own stylesheet rather than this key. Configure checks the compiled
value without a bus.

It also sets `icon-theme='MirrorOS-default'`, the native icon theme `/usr/share/icons/MirrorOS-<theme>` published by
`visual/gtk4`: the neutral default-device check and palette-colored folder, file-type and device icons over
Adwaita, every other icon unchanged ([GTK4 sources](../../visual/gtk4/sources.md#native-icon-theme)). A personal
`icon-theme` value is preserved; `theme-set` otherwise changes it together with `gtk-theme`. Configure checks the
compiled value without a bus.

### Cursor default

The same dconf key file sets `cursor-theme='Adwaita'` as an unlocked system default; a user value takes precedence.
Story 4.8 (DEC-002) names Adwaita explicitly here and in `XCURSOR_THEME` rather than relying on the system cursor
alias. Omarchy `2ddeb691a`, `default/hypr/envs.lua` and `default/hypr/looknfeel.lua`, supplies the size and cursor
behavior, not this dconf key; see the [Hyprland cursor provenance](../compositor/providers/hyprland/UPSTREAM.md#cursor-defaults-story-48).

[Arch Extra](https://archlinux.org/packages/extra/any/adwaita-cursors/) lists `adwaita-cursors 51.0-1` as a split
package of `adwaita-icon-theme`. The [maintainer-authorized TODO-001 observation](../../../docs/technical-interviews/story-4-8-visual-coherence_log.md#todo-001)
records that this version was installed as a dependency of `adwaita-icon-theme` on the MirrorOS development host
and that `/usr/share/icons/default/index.theme` contained `Inherits=Adwaita`. MirrorOS does not write that file.
On the reference VM (`mirroros-ref`, candidate `9a93f923`), the first running-system configure pass changed six
steps with all postconditions passing; the immediate rerun passed with all 42 steps unchanged. The VM had
`adwaita-cursors 51.0-1` installed. In the new session, `dconf read -d` returned `'Adwaita'` for `cursor-theme`,
while the effective value remained `'default'`. This confirms that the system default is overridable; the
initial session did not test GTK with an effective value of `'Adwaita'`. The maintainer reported no visible cursor
change at the SDDM greeter. Its configuration was not changed.

The Story 4.8 follow-up found `'default'` explicitly in the VM's user dconf database. The source for the installed
`hyprland 0.57.2-5` ([upstream commit `11cbc6c5`](https://github.com/hyprwm/Hyprland/blob/11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947/src/managers/XCursorManager.cpp))
can write that value when cursor synchronization is enabled; the exact writer was not recorded. With synchronization
now disabled, the maintainer authorized resetting only the VM's user cursor key. The effective GSettings value and
the Settings portal both then returned `Adwaita`. MirrorOS does not migrate or clear user cursor values.

## portal-check

`/usr/share/mirroros/portal/portal-check` (0755, tracked delivery) is the read-only session verifier run as the user
after a new login (DEC-019). It checks the uwsm-exported activation environment; the effective preference file in
the frontend's search order (`~/.config`, `/etc/xdg`, `/usr/share`; `<desktop>-portals.conf` before `portals.conf`,
the first file found winning whole); for FileChooser, Screenshot, ScreenCast, Settings and Secret, the routed
backend's `.portal` declaration and its owned or activatable bus name; the appearance answers described below;
`org.freedesktop.secrets` owned by `gnome-keyring-daemon` with the `login` collection's `Locked` property false; and
the `org.freedesktop.FileManager1` owner or single activatable service being Strata. User-level preference files,
`.portal` files, FileManager1 services and `inode/directory` choices are notices on stdout. It exits 0 on pass and 1
on failure, naming the element and the expected owner, and it never prints secret values, item labels or attributes.
Epic 5 independent verification may reuse it.

Story 4.8 DEC-015 compares the Settings `gtk-theme` and `icon-theme` replies with `MirrorOS-<slug>` from the
existing trusted theme resolver. Another `MirrorOS-*` value fails as out of sync. `cursor-theme` is expected to
be `Adwaita`; `color-scheme` is expected to be `1` for the published dark mode. Valid personal alternatives are
notices, while missing or malformed answers fail.
