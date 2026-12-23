# Screen recording sources

## Reel

- Provider: [omacom/omareel](https://github.com/omacom/omareel), branch `feat/reel-merge`, commit
  `0d8ed4d2ea6a6071ef864fee9d717a9c2a1a9dd2` (`0d8ed4d`), MIT. The merged tree contains the `tahadx` Go
  recorder and panel and the Omareel Qt/Rust editor and capture-exclusion plugin.
- Archive: <https://codeload.github.com/omacom/omareel/tar.gz/0d8ed4d>, SHA-256
  `413c03465d9023181c7f2400ed45edc74a457486bb86ca07b9738d09cae3cff7`.
- [PR #52](https://github.com/omacom/omareel/pull/52) was open with bot reviews and waiting for the repository
  rename at the 2026-12-21 interview observation. Re-pin to the first `omacom/reel` release tag after reviewing
  the diff from this pin. Reopen the provider decision if PR #52 closes unmerged (TODO-005, RISK-003 and
  [ADR 0049](../../../docs/adr/0049-screen-recording-with-reel.md)).
- Delivery: `reel/PKGBUILD` uses the pinned tree's `editor/pkg/PKGBUILD` and CMake project as references. It
  builds `recorder/cmd/reel` from source without the bundled `bin/reel-native`, using `go mod verify` and
  read-only module builds with the checked-in `go.sum`. The editor uses `cargo fetch --locked` and the
  pinned CMake project's `LOCKED` Cargo import, with Cargo offline during compilation, and disables the plugin
  target. It installs no shell plugin-host
  QML and uses the Arch desktop database and icon cache hooks instead of upstream `reel.install`.
- Plugin: `reel-hyprland-plugin/PKGBUILD` builds only `editor/plugin` from the same commit and archive, without
  local patches, against `/usr/include/hyprland`. It ships `reel-capture-exclude.so` and its exact commit sidecar
  in `/usr/lib/reel`, and the upstream MIT notice. Update both recipes together when re-pinning. Configure
  compares the sidecar with the installed headers and rebuilds only this package when they differ. `reel` up to
  `0.7.0-3` owned these files, so configure installs both packages in one transaction when moving from it.
- Installation: the ISO build compiles both recipes ([ADR 0053](../../../docs/adr/0053-prebuilt-local-packages-in-the-iso.md)).
  Configure uses them only in an installation, when the recipe and the exact versions of the packages listed in
  `image/builder/prebuilt-packages` match, and compiles otherwise.
- Maintenance: both packages are in `system/maintenance/external-packages.json`. The plugin's `rebuild_with`
  makes a plan that updates `hyprland` propose its rebuild as the `recipe-rebuild-reel-hyprland-plugin` risk.
- Licences installed under `/usr/share/licenses/reel`: upstream MIT notice, `THIRD-PARTY.md` and the complete
  upstream `licenses/` directory, including Lucide, Inter, CXX-Qt CMake, Rust crates and Go/module notices.

## Integration patch series

The `reel` recipe verifies each local patch by SHA-256 and applies the series in order to the pinned archive. Configure
passes the recipe and patches to the selected build user in both contexts; only package installation is privileged.

1. `0001-capture-region.patch`: call the owned Hyprland picker with `smart --match-monitor`.
2. `0002-notifications.patch`: send errors through the shared sender with its `mirroros-action` default. The opt-in
   saved notice identifies as `reel` to respect Do Not Disturb, with duration and thumbnail but no action buttons
   (the shared sender does not support actions). Use History to open a take.
3. `0003-camera-ir-filter.patch`: list named cameras through the owned `/usr/share/mirroros/camera/webcam-list`
   (upstream's preferred Omarchy list), keep upstream's GSR fallback, then map `camera-control ir-nodes` PipeWire
   IDs to `api.v4l2.path` and remove those paths from either list. A failed classification returns no camera
   choices. GSR 6.2.3 reports one line per mode, so the fallback is only used when the owned list finds nothing.
   Camera labels drop the trailing bus suffix before upstream's first-colon cut, so USB paths do not truncate
   names such as `HD Pro Webcam C920`.
4. `0004-doctor-and-hints.patch`: check the owned picker and sender and direct missing-editor users to rerun
   `mirroros-configure`. The upstream QML hint is updated but that QML is not packaged.
5. `0005-editor-background.patch`: read the active background from `$XDG_STATE_HOME/mirroros/current/background`
   (default `~/.local/state`), falling back to the bridged theme's first background.
6. `0006-reel-paths.patch`: share `$XDG_CONFIG_HOME/reel/reel.json` between recorder and editor, and use
   `$XDG_STATE_HOME/reel` for durable state and the runtime fallback. The editor uses the same fallback to find
   the live recorder lock; legacy settings and recording lookup are unchanged.
7. `0007-compositor-input-telemetry.patch`: replace every `/dev/input` reader with a take-scoped Hyprland controller
   ([ADR 0050](../../../docs/adr/0050-compositor-sourced-input-telemetry-for-reel.md)). `internal/inputsource` embeds
   `controller.lua`, installs it with `hyprctl eval` once the encoder runs, reinstalls it after `configreloaded`, and
   removes it and its `0600` file `$XDG_RUNTIME_DIR/reel/session.input` on every way out of the take. The controller
   also removes itself 20 seconds after its last renewal, in case Reel is killed. Reel samples `cursorpos` at up to
   125 Hz with or without the controller. The session files keep upstream's format, so saving and the editor are
   unchanged.
   - The presses of Ctrl, Alt and Super themselves are recorded, as upstream does: without a readable layout, the
     editor shows Alt shortcuts only when it sees Left Alt pressed.
   - The controller recognises modifiers by physical key. Reel repeats the filter with the active layout, which
     discards typing when that layout turns one of those keys into AltGr. If the layout cannot be read, only the
     controller's filter applies. A modifier moved to another key is not recognised, so its shortcuts are missing.
   - Mouse binds carry no time, so events are stamped when read, every 8 ms.

## Arch packages

Observed with `pacman -Si` on the reference VM on 2026-12-21. These are provenance observations, not repository
version pins. `base-devel` and `pkgconf` are in `core`, not `extra`. Hyprland is declared here as an explicit
runtime and header dependency because the recording step runs before the compositor provider.

| Repository | Packages and versions |
| --- | --- |
| extra | `gpu-screen-recorder 6.2.3-1`, `ffmpeg 2:9.1-4`, `gifsicle 1.100-1`, `hyprland 0.57.2-5` |
| extra | `qt6-base 6.12.1-2`, `qt6-declarative 6.12.1-1`, `qt6-multimedia 6.12.1-1`, `qt6-svg 6.12.1-1` |
| extra | `libva 2.24.1-1`, `libdrm 2.4.134-1`, `mesa 1:26.3.2-1`, `xdg-desktop-portal 1.22.2-1`, `hicolor-icon-theme 0.18-1` |
| extra | `go 2:1.27.5-1`, `rust 1:1.100.1-2`, `cmake 4.5.1-1`, `corrosion 0.6.1-1`, `ninja 1.13.2-3`, `qt6-shadertools 6.12.1-1` |
| core | `base-devel 1-2`, `pkgconf 3.0.11-1` |

`pacman -Q` and `/usr/include/hyprland/src/version.h` on the VM showed installed Hyprland `0.57.2-5` at
`11cbc6c577b84ffb1edf4df3fc5b6128c3ae6947`. `gifsicle` optimizes GIF exports. The official
`gpu-screen-recorder 6.2.3-1` package's `.INSTALL`, read from the archive reported by the VM's `pacman -Sp`,
applies `cap_sys_admin=ep` to `usr/bin/gsr-kms-server` on install and upgrade. This is a vendor-applied capability
bounded by ADR 0049; MirrorOS grants no additional capability.
