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
