# Desktop shell lint environment

The checked-in diagnostic baseline uses `qmllint` from Qt 6.12.0. The reviewed environment used Arch packages
`qt6-base` 6.12.0-3 and `qt6-declarative` 6.12.0-4, plus tooling metadata from Quickshell 0.3.2 and QtMultimedia
6.12.1. Qt 6.12.1 with Quickshell 0.3.2 cannot resolve the `Quickshell.Hyprland` re-export in `qmllint`
([Quickshell #1558](https://github.com/quickshell-mirror/quickshell/issues/1558)). This does not make the shell's
runtime imports invalid. Do not switch to private submodule imports or suppress diagnostics to work around it.

## Run on a newer host without changing installed packages

Use trusted Arch package archives from the package cache or the Arch Linux Archive. From the repository root,
with the two Qt 6.12.0 archives available in the cache and the Quickshell and QtMultimedia tooling directories
present on the host:

```bash
mkdir -p build
lint_root=$(mktemp -d "$PWD/build/qmllint-qt6120.XXXXXX")
for package in qt6-base-6.12.0-3 qt6-declarative-6.12.0-4; do
    bsdtar -xf "/var/cache/pacman/pkg/$package-x86_64.pkg.tar.zst" -C "$lint_root"
done
for module in Quickshell QtMultimedia; do
    cp -a "/usr/lib/qt6/qml/$module" "$lint_root/usr/lib/qt6/qml/"
done
MIRROROS_QMLLINT_ROOT="$lint_root" node tests/capabilities/desktop/shell/qmllint-check.mjs
```

The override supplies the executable, matching libraries and QML import path only for the lint subprocess. This
extracts files under ignored `build/`; it does not install or downgrade anything. Reuse an existing lint root
when available. Do not commit the extracted toolchain or its logs.

## Baseline review

The Story 4.9 recheck compared pristine HEAD and the candidate using the same Qt 6.12.0 environment. Both had
2,514 diagnostic occurrences and no errors. Camera files had no diagnostics. The candidate shifted the anchor
of the existing `shell.qml` `PostReloadHook` import warning and line numbers of existing `PanelSlider.qml`
warnings; the latter now use content-based keys because that file is adapted. The older checked-in baseline
had 2,294 occurrences. Most drift was inherited from Tailscale, Bluetooth and Network (unqualified access and
unresolved properties); it also includes existing Tailscale shadowing, property override and block-scope warnings.
Those warnings are tracked, not suppressed or claimed as fixed.

Use `--capture` only to produce a candidate for review. Compare it with the checked-in baseline and with a clean
reference revision using the same tools before refreshing the baseline. Normal checks reject both new and stale
entries, and import/parser failures are not eligible for baselining.
