# Keyboard remapping source and ownership

Ferris mode keeps the Ferris Sweep layout on the built-in i8042 keyboard of any target through
[Kanata](https://github.com/jtroo/kanata), run as a confined, session-bound system service
([ADR 0033](../../../docs/adr/0033-session-bound-keyboard-remapping-with-kanata.md), plan 02-44). The privilege model
was validated by the Phase A prototype on the T14s before this capability existed.

## Identity

| Item | Value |
|---|---|
| Upstream | `https://github.com/jtroo/kanata`, `LGPL-3.0-only` (`Cargo.toml` at the tag) |
| Release | `v1.12.0`, the version of the accepted T14s trial build |
| Tag | lightweight tag `v1.12.0` pointing at commit `02242ef761ef43b860eac30067ce86904be7d466` (`git ls-remote`, 2026-11-22) |
| Source archive | `https://github.com/jtroo/kanata/archive/refs/tags/v1.12.0.tar.gz`, SHA-256 `7081073d1d22fe4e404cf8e7d1dfa3f72562fb2d96538367c07f64877dcbf87a` |
| Features | upstream defaults `tcp_server`, `win_sendinput_send_scancodes` and `zippychord`; `cmd` (configuration-driven command execution) is not a default and is never enabled. The TCP server is compiled in but stays disabled because the unit passes no `--port` |

The trial binary built from the same commit with the same command links only `libgcc_s.so.1` and `libc.so.6`
(`readelf -d` on the T14s) and reports `kanata was compiled to never allow cmd`.

## Recipe

`kanata/PKGBUILD` builds `mirroros-kanata` from the source archive with `cargo fetch --locked` in `prepare()` and
`cargo build --locked --release --bin kanata` in `build()`, so the 1.12.0 `Cargo.lock` fixes every crate. It is built
by the selected user through `build-kanata` (adapted from `desktop/files/build-strata`, cache
`~/.cache/mirroros/kanata`) and installed by configure with `cfg_local_package_ensure mirroros-kanata`; the source is
recorded with `cfg_source_record`. `makepkg` runs without `-s`, so `packages` declares `base-devel`, `rust` and the
recipe's runtime `depends`, resolved by validation before any mutation.

An installation uses the package compiled by the ISO build when it matches
([ADR 0053](../../../docs/adr/0053-prebuilt-local-packages-in-the-iso.md)). It requires the exact `glibc` of that
build, because the binary cannot run with an older one.

The package carries every privileged integration file, so Arch's systemd pacman hooks and polkitd activate them
without new helpers or exceptions (DEC-015). Because configure transmits only the PKGBUILD and its scriptlet to the builder, these files
are inline heredocs in `package()`:

| Installed path | Purpose |
|---|---|
| `/usr/bin/kanata` | the binary; `provides=kanata`, conflicts with the AUR `kanata`, `kanata-bin` and `kanata-git` |
| `/usr/lib/sysusers.d/mirroros-kanata.conf` | the `mirroros-kanata` system user and group |
| `/usr/lib/udev/rules.d/60-mirroros-kanata.rules` | mode `0660` and group `mirroros-kanata` on the event node with `ID_PATH=platform-i8042-serio-0` and on `uinput` (`static_node=uinput`); imports `path_id` itself because it sorts before `60-persistent-input.rules` |
| `/usr/lib/modules-load.d/mirroros-kanata.conf` | loads `uinput` at boot (DEC-017) |
| `/usr/lib/systemd/system/mirroros-kanata@.service` | the hardened template whose instance is a logind session ID, bound to `session-%i.scope`, `Restart=no`, no `[Install]` |
| `/usr/share/polkit-1/rules.d/50-mirroros-kanata.rules` | start and stop only, for a local, active subject, when `loginctl show-session` reports the instance as that user's active, local `wayland` session on `seat0` (DEC-018); the prototype's `polkit.log` calls are removed |

The `kanata/mirroros-kanata.install` scriptlet travels beside the recipe: `post_install` and `post_upgrade` run
`modprobe uinput`, which happens before the `20-systemd-sysusers` and `35-systemd-udev-reload` PostTransaction hooks
grant the devices; a failed load (for example inside an installation chroot with another kernel) only warns, and the
modules-load entry loads the module at the next boot. Nothing unloads `uinput` on removal. The unit, udev and polkit
contents are those validated in Phase A, with `ExecStart=/usr/bin/kanata --cfg /usr/share/mirroros/keyboard/ferris.kbd`.

To update, select a new tag, verify its commit and archive hash, review the changelog for `defcfg`, device and
feature changes, check `ferris.kbd` with `kanata --check`, and bump `pkgver`/`pkgrel` with this record. A change to an
inline integration file or to the scriptlet must bump `pkgrel`, because only a version change
triggers a rebuild.

Maintenance registers `mirroros-kanata` under [ADR 0039](../../../docs/adr/0039-installed-system-maintenance-boundary.md). The candidate revision's configure capability builds it from the reviewed recipe; the registry records the identity inputs and functional check.

### Rejected alternatives

Kanata is not in the official Arch repositories (archlinux.org search, 2026-11-22). The AUR offers `kanata` 1.12.0-1,
`kanata-bin` 1.12.0-1 (upstream prebuilt binary) and `kanata-git`; they are rejected as unreviewed build input or an
unverified prebuilt binary, and none ships the MirrorOS privilege integration (DEC-002).

## Arch package facts

Taken from the current Arch repositories on 2026-11-22, because the reference VM was not reachable:

| Package | Version | Fact used |
|---|---|---|
| `rust` (`extra`) | `1:1.100.0-1` | provides `cargo`; `rustc --print host-tuple` for `cargo fetch` |
| `polkit` (`extra`) | `128-1` | ships `/usr/share/polkit-1/rules.d` as `0755 root:root` (only `/etc/polkit-1/rules.d` is `0750 root:polkitd`), so the rule installs with plain `install -Dm644` |
| `systemd` (`core`) | `262.2-1` | ships the `20-systemd-sysusers`, `30-systemd-daemon-reload-system` and `35-systemd-udev-reload` hooks that activate the packaged files; provides `/usr/bin/loginctl` |
| `glibc`, `libgcc` (`core`) | current | runtime libraries of the binary |

## Ferris map

`ferris.kbd` derives from the accepted trial map `t14s-ferris.kbd` (SHA-256
`790ed16fa05256978aec3a5ba7ba7383fef2ae68ce9052999761e14f5d06903e`, kept outside the repository on the T14s and
validated with the trial binary). Changes (DEC-004, DEC-008): MirrorOS header; `caps` removed from `defsrc` and from the
`ferris` layer, so Caps Lock is native; the `normal` layer, the `to-normal`/`to-ferris` aliases and the Caps toggle are
removed, and `normal` is dropped from the chords' disabled-layer lists. Both physical Ctrl keys already held FN in the
trial and are kept; every other behaviour and the `linux-dev` by-path node are unchanged, and there is no
`danger-enable-cmd`. The edited map passes `kanata --check` with the trial 1.12.0 binary. No key-event trace was used.

Story 4.8 replaces the navigation layer's wheel emulation with the compositor's workspace chords. The final
mapping sends `M-pgdn` from `Z` for the previous workspace and `M-pgup` from `/` for the next, preserving the
`Z` function-layer `F10` branch. The external ZMK map is not owned by this capability.

## Session integration

`keyboard-mode` (delivered to `/usr/share/mirroros/keyboard/`) is the only caller of the unit: it resolves the session
from logind, never from `XDG_SESSION_ID`, and uses `systemctl --no-ask-password`, so authorization can only come from
the polkit rule. The remembered preference is `${XDG_STATE_HOME:-~/.local/state}/mirroros/keyboard/ferris`, changed only
by `next` and `prev`; `lock-stop` keeps its state in `$XDG_RUNTIME_DIR/mirroros/keyboard/lock-active`.
Every command except `status` holds `flock` (util-linux) on `$XDG_RUNTIME_DIR/mirroros/keyboard/mode.lock` for up to
3 s, so a quick second SUPER+I acts on the state the first one left. Every Ferris change raises the Hyprland custom
event `mirroros-keyboard-mode` through `hyprctl dispatch 'hl.dsp.event("mirroros-keyboard-mode")'`, which socket2
delivers as `custom>>mirroros-keyboard-mode` (verified with Hyprland 0.57.2-1 on the reference VM, 2026-11-22); the
bar indicator refreshes on it, since leaving Ferris for the `us` layout it already selected raises no `activelayout`.
`mirroros-keyboard-mode.service` runs `keyboard-mode restore` at each graphical session start and is enabled only.
