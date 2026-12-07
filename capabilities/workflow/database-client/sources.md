# HeidiSQL sources and recipe review

Story 4.7 review: the official [HeidiSQL 12.22 Qt6 asset](https://github.com/HeidiSQL/HeidiSQL/releases/download/v12.22/build-qt6-v12.22.tgz)
at tag commit `1e3ac71095c136be08289d2af34148ec8f830718` matches the GitHub release asset SHA-256
`4ac33af44f36b581e395674dda5cff38eb0f7a388d3d046dbe7c84bd734c7cd5` (no author signature or attestation). The recipe retains the executable, database metadata, translations, PNG,
and GPL-2.0 license in the upstream tree and ships an owned desktop entry. There is no separate translation
fetch and the executable is not stripped. The selected user builds and pacman installs; configure checks the
recipe version and link-time resolution without opening the GUI.

The official Arch database reported Extra `qt6pas` `6.2.10-4`, `libx11` `1.8.14-1`, `mariadb-clients` `13.1.2-1`,
`postgresql-libs` `18.7-1`, and `freetds` `1.6-1`, and Core `sqlite` `3.54.1-1`. These versions are observations, not
pins. `readelf` on the verified asset reports `libQt6Pas.so.6`, `libX11.so.6`, and `libc.so.6`; the official
[qt6pas file list](https://archlinux.org/packages/extra/x86_64/qt6pas/files/) includes `usr/lib/libQt6Pas.so.6`.
Database libraries are loaded at runtime. Matching the soname and passing `ldd` do not qualify the Qt6Pas
runtime ABI or test a database connection.

The [AUR Qt6 recipe](https://aur.archlinux.org/cgit/aur.git/commit/?h=heidisql-qt6&id=30a8061f5a2292d3734ae9916a25f2e55f684ec0)
was rejected in favor of repackaging the verified upstream asset rather than compiling with Lazarus/FPC. The
[AUR meta package](https://aur.archlinux.org/cgit/aur.git/commit/?h=heidisql&id=5c037495c573d53904be41ddb0e3a525bc4c9005)
was not used; the delivery does not use a separate unchecked translation download. `hicolor` carries the upstream
PNG as a fallback for the [original MirrorOS theme icon](../../visual/gtk4/sources.md#application-icons).

Maintenance registers `heidisql-qt6-bin` under [ADR 0039](../../../docs/adr/0039-installed-system-maintenance-boundary.md). The candidate revision's configure capability builds it from the reviewed recipe; the registry records the identity inputs and functional check.

## Qt6 desktop integration (ADR 0038)

Release `12.22-1.2` changes the owned desktop entry's `Exec` only. It retains `Icon=heidisql`, the verified upstream
asset and the stock `/usr/bin/heidisql` entry point. Configure publishes `launch` and `seed-fonts` under
`/usr/lib/mirroros/heidisql` as tracked files; neither runs under configure or with privilege at launch.

Configure installs [official Arch Extra qt6ct](https://archlinux.org/packages/extra/x86_64/qt6ct/) (reviewed
at `0.11-10`, BSD-2-Clause) and tracks the MirrorOS-owned template at `/usr/share/mirroros/heidisql/qt6ct.conf`.
There is no local qt6ct build or patch. The reference lab used Qt `6.12.1-1` and `ttf-jetbrains-mono-nerd 3.5.1-2`;
these are observations, not version pins.

The launcher verifies both plugins and their relocations with `ldd -r`, the packaged read-only default and the
three 22-role lists in `<state>/mirroros/current/theme/heidisql.colors`. The [theme capability](../../visual/theme/sources.md#heidisql-qt6-palette)
owns publication. The launcher steps aside for either pre-set Qt selector, including an empty one; missing or
invalid prerequisites fall back with no added overrides. On the integrated path it creates the personal
`qt6ct.conf` only if absent, pointing to the live theme link. It passes `QT_QPA_PLATFORMTHEME=qt6ct` only to
HeidiSQL and its children. Other applications opting into qt6ct can read that shared file ([DEC-020](../../../docs/technical-interviews/heidisql-qt6-theme_log.md#dec-020)).
There are no extraction-only variables. Light and Dark retain upstream semantics; SQL dialogs stay
application-owned and no portal helper ships.

The supported non-portable profile uses `<config>/heidisql/settings.json` via the pinned upstream
[`TAppSettings`](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/apphelpers.pas)
and [FPC 3.2.2 `GetAppConfigDir`](https://github.com/fpc/FPCSource/blob/release_3_2_2/rtl/unix/sysutils.pp).
After all adapter guards pass, `seed-fonts` inserts only missing `FontName`, `FontSize`, `DataFontName` and
`DataFontSize` at the JSON root, in accordance with [DEC-019](../../../docs/technical-interviews/heidisql-qt6-theme_log.md#dec-019).
It uses Arch `jq` only to validate and detect keys, not to reserialize existing data; a complete profile is never
rewritten. Malformed or linked settings cause stock fallback, and portable settings are never seeded. Focused tests
use disposable profiles and simulated installed plugins. Installed validation of the real plugin and launcher is
still required by [ADR 0038](../../../docs/adr/0038-heidisql-qt6-palette.md).
