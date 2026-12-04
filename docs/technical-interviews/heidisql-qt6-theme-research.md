# HeidiSQL Qt6 theme research

## Scope and sources

Attended stock baseline on the fixed Hyprland reference VM, followed by HeidiSQL-only Qt6 prototypes. Widget chrome is in scope. Editor and grid colors are observed, not seeded or edited. The test process used a disposable profile and a local SQLite fixture with two synthetic rows. Mode changes were made in Preferences and measured after relaunch. Screenshots are local evidence only.

- [Technical interview log](heidisql-qt6-theme_log.md) and [technical interview plan](heidisql-qt6-theme_plan.md)
- HeidiSQL v12.22, pinned upstream source: [`platformtheme.pas`](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/platformtheme.pas) and [`heidisql.lpr`](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/heidisql.lpr)

## Environment

| Package | Reference VM version (`pacman -Q`) |
| --- | --- |
| `qt6-base` | `6.12.1-1` |
| `qt6pas` | `6.2.10-4` |
| `qt6-wayland` | `6.12.1-1` |
| `hyprland` | `0.57.2-2` |
| `heidisql-qt6-bin` | `12.22-1.1` (About: `12.22.1.841`) |
| `sqlite` | `3.54.1-1` |
| `qt6ct`, `kvantum` | Not installed |

- The stock launches inherited no `QT_*` variables. The initial Automatic launch had only lab diagnostics (`QT_DEBUG_PLUGINS=1`) in the process environment. The initial Light and Dark launches also had `QT_LOGGING_RULES=qt.qpa.*=true`. There were no platform, platform theme, plugin path or style overrides.
- `hyprctl clients` matched the test process and reported `xwayland=false` in all three modes. The mapped libraries included `libqwayland.so` and `libxdg-shell.so`; no external platform-theme or widget-style plugin was observed in the sampled mappings. The HeidiSQL Qt diagnostic logs were empty, so the exact effective platform theme was not identified.
- A separate Qt Widgets probe, using the same session and disposable environment without theme overrides, reported `wayland` and `fusion`. This establishes the default for the probe, not the live `QStyle` object in HeidiSQL. HeidiSQL's widget style was not independently confirmed.

## Baseline

Qualitative observations after relaunch; no contrast ratios were measured. The query editor and result grid were observed using the same synthetic fixture in all three modes.

| Surface | Automatic | Light | Dark |
| --- | --- | --- | --- |
| Menus | Session menu nearly white with dark labels. | Nearly white menu with dark labels. | Charcoal menu with light labels; the highlighted item was blue with white text. |
| Dialogs | Preferences has a pale panel with dark labels. | Pale Preferences panel with dark labels. | Dark gray Preferences panel with light labels. |
| Controls | Pale inputs and buttons; gray placeholders are visible. | Pale inputs and buttons; gray placeholders are visible. | Inputs are nearly black and buttons are dark gray. Placeholder text in empty inputs and filters has low contrast. |
| Tabs | Pale active tab stands out against the gray tab strip. | Pale active tab stands out against the gray tab strip. | Dark tabs with light labels; the active query tab is lighter than the tab beside it. |
| Toolbars | Colored icons on a light gray strip. | Colored icons on a light gray strip. | Colored icons on a charcoal strip. |
| Selection and focus | Preferences button has a blue focus outline; selected grid cell has white text on blue. | Blue focus outline and white-on-blue cell selection. | Blue focus outlines and white-on-blue selection in the menu and a numeric field; no selected result cell captured. |
| Disabled state | Unavailable session actions and Apply are visibly muted. | Unavailable session actions and Apply remain muted. | Unavailable actions remain muted against dark buttons. |
| Tree and list backgrounds | Session list and database tree are nearly white with dark labels. | Session list and database tree are nearly white with dark labels. | Session list and database tree are nearly black, with light tree labels and a lighter gray parent row. |
| SQL editor | Nearly white canvas with blue keywords and an olive identifier. | Nearly white canvas with blue keywords and an olive identifier. | Nearly black canvas with light keywords and an orange identifier; the Preferences preview also showed contrasting green strings and comments. |
| Result grid | Near-white canvas, light gray headers, blue integers and green `NULL`. | Near-white canvas, light gray headers, blue integers and green `NULL`. | Nearly black canvas, gray headers, blue integers and green text and `NULL`. |

Stock Automatic rendered light in this session, including after switching back from Dark and relaunching. Explicit Dark changed both the widget chrome and the editor/grid rendering without changes to their color settings. Blue selection was visible in all three modes, though not on the same surface in Dark.

## Prototype tiers

Tier A (Portal + Fusion) loaded the `xdgdesktopportal` plugin and ran on native Wayland. The two Qt overrides were present only in the HeidiSQL test process. The portal reported `color-scheme=1` (prefer dark). In Automatic (`ThemeMode=0`), the disposable profile initially still reported `CurrentThemeIsDark=false`; a later read during the attended run reported `true`.

The Automatic main window resembled stock Dark: charcoal menu bar and toolbars, dark tabs, muted filter placeholders, and dark tree and list backgrounds with light labels. Preferences showed dark inputs and buttons, a blue focus outline, and a muted disabled Apply button. The editor used a dark canvas with light keywords and an orange identifier. The grid used a dark canvas, gray headers, blue integers, green `NULL`, and white text on a blue selected cell. The synthetic SQLite query returned two rows. The open menu was not captured.

After relaunch in explicit Light (`ThemeMode=1`), the maintainer reported that rendering returned to the stock Light appearance. This was an overall comparison, not a separate observation of every surface. The portal plugin remained loaded and the window used native Wayland. In explicit Dark (`ThemeMode=2`), the portal plugin also loaded and the window used native Wayland; the maintainer reported that rendering matched stock Dark overall.

Tier B uses Arch `extra` package `qt6ct 0.11-10` (`BSD-2-Clause`). The package was downloaded from the repository URL reported by `pacman`, verified against the Arch keyring, and extracted into the lab without installation. `pacman -Sw` required elevated privileges, so the package and detached signature were downloaded directly instead. The package's `.BUILDINFO` records `qt6-base 6.12.1-1`, matching the VM. With only `QT_PLUGIN_PATH` and `QT_QPA_PLATFORMTHEME`, HeidiSQL launched without loading `qt6ct`: the extracted platform theme could not resolve `libqt6ct-common.so.0.11`. Adding the extracted library directory to HeidiSQL's `LD_LIBRARY_PATH` loaded the platform theme, its style plugin and its common library on native Wayland. The configuration used Fusion and a custom palette from the lab link. In a separate Qt Widgets probe, setting `XDG_CONFIG_DIRS` for the process loaded the lab scheme with `XDG_CONFIG_HOME` unset and an empty disposable HOME. With a conflicting `qt6ct.conf` in the probe's user config directory, its light scheme won over the lab default; the file remained byte-identical. This establishes process-local configuration lookup without redirecting `XDG_CONFIG_HOME` in the probe. It does not establish an attended HeidiSQL launch against a real user's configuration.

With the default scheme in Automatic, the main window and Preferences used dark green surfaces and cream-toned text. The filters and disabled controls had low contrast. Widget text was visibly larger than in Tier A, truncating labels in Preferences and the main window; this was not a measured font-size comparison. The SQL editor showed light keywords and an orange identifier on a dark green canvas. The two-row SQLite result had blue integers, green text and a green selected cell with cream text. The disposable profile reported `CurrentThemeIsDark=true`.

In explicit Light with the default dark scheme still selected, the session manager rendered with light tabs, backgrounds and controls. Disabled labels were gray. An open menu had a light background and retained the scheme's green selection with cream text. The editor and grid were not captured for this run. Explicit Dark loaded the same plugins on native Wayland, restored stock-like charcoal and gray surfaces with light labels, and retained a green selected grid cell with cream text. The dark SQL editor still showed light keywords and an orange identifier. The font size and muted green filter text did not revert to stock.

### Tier × mode × surface coverage

`Overall` means the maintainer reported a stock match but individual surfaces were not inspected separately. `—` means not independently observed. All Tier B cells in this table use the default dark scheme.

| Surface | A Automatic | A Light | A Dark | B Automatic | B Light | B Dark |
| --- | --- | --- | --- | --- | --- | --- |
| Menus | Charcoal menu bar; open menu not captured | Overall Light | Overall Dark | Green menu bar; open menu not captured | Light menu; green highlight | Charcoal menu bar |
| Dialogs | Dark Preferences | Overall Light | Overall Dark | Green Preferences; labels clip | Light session manager | — |
| Controls | Dark inputs and buttons | Overall Light | Overall Dark | Dark inputs; muted placeholders | Pale inputs and buttons | Dark filters; muted green placeholders |
| Tabs and toolbars | Charcoal with colored icons | Overall Light | Overall Dark | Green tabs and toolbar; colored icons | Light session-manager tabs; toolbar not captured | Charcoal tabs and toolbar; colored icons |
| Selection and focus | Blue cell selection and focus outline | Overall Light | Overall Dark | Green grid selection; focus outline not isolated | Green menu selection; grid not captured | Green grid selection |
| Disabled state | Muted Apply button | Overall Light | Overall Dark | Low-contrast disabled Apply button | Gray disabled session controls | Muted unavailable toolbar actions |
| Trees and lists | Dark tree and list with light labels | Overall Light | Overall Dark | Dark green with cream labels | Light session list | Dark gray with light labels |
| SQL editor | Dark canvas; light keywords and orange identifier | Overall Light | Overall Dark | Dark green canvas; light keywords and orange identifier | — | Dark canvas; light keywords and orange identifier |
| Result grid | Dark canvas; blue integers and green `NULL` | Overall Light | Overall Dark | Dark green canvas; blue integers and green text | — | Dark gray canvas; blue integers and green text |

### Tier B default role mapping

Revised in plan 02-60; the prototype observations above describe the original mapping. Each value names a key in the [default `colors.toml`](../../capabilities/visual/theme/default/colors.toml). `NoRole` is a positional placeholder, not a rendered role.

| Qt role | Active | Disabled | Inactive |
| --- | --- | --- | --- |
| WindowText | `foreground` | `dark_foreground` | `foreground` |
| Button | `selection` | `selection` | `selection` |
| Light | `light_foreground` | `light_foreground` | `light_foreground` |
| Midlight | `muted` | `muted` | `muted` |
| Dark | `darker_background` | `darker_background` | `darker_background` |
| Mid | `dark_background` | `dark_background` | `dark_background` |
| Text | `foreground` | `dark_foreground` | `foreground` |
| BrightText | `bright_foreground` | `bright_foreground` | `bright_foreground` |
| ButtonText | `foreground` | `dark_foreground` | `foreground` |
| Base | `dark_background` | `dark_background` | `dark_background` |
| Window | `background` | `background` | `background` |
| Shadow | `darker_background` | `darker_background` | `darker_background` |
| Highlight | `accent` | `selection` | `accent` |
| HighlightedText | `darker_background` | `foreground` | `darker_background` |
| Link | `cyan` | `muted` | `cyan` |
| LinkVisited | `magenta` | `muted` | `magenta` |
| AlternateBase | `background` | `background` | `background` |
| NoRole | `darker_background` | `darker_background` | `darker_background` |
| ToolTipBase | `lighter_background` | `lighter_background` | `lighter_background` |
| ToolTipText | `light_foreground` | `dark_foreground` | `light_foreground` |
| PlaceholderText | `accent` | `accent` | `accent` |
| Accent | `accent` | `muted` | `accent` |

## Precedence and fallback

| DEC-004 target | Tier A | Tier B |
| --- | --- | --- |
| Preserve pre-set user `QT_*` | Not proven. The raw launch assigns its two Qt variables unconditionally; a delivery launcher would need to preserve pre-set values. | Not proven. The raw launch assigns its two Qt variables unconditionally; a delivery launcher would need to preserve pre-set values. |
| Never create, edit or replace personal configuration | Not applicable to `qt6ct.conf`; Tier A did not use qt6ct or a scheme. No real personal configuration was used. | Pass in the probe: the conflicting disposable user configuration took precedence and its hash did not change. The original lab config also retained its hash across launches. No real personal configuration was used. |
| Automatic follows the adapter; explicit modes retain upstream behavior | Pass for observed modes: portal dark in Automatic, stock-like Light and Dark when explicit. Automatic selection was blue; Highlight retention was not isolated in explicit modes. No adapter edited HeidiSQL settings. | Pass for observed modes: scheme palette in Automatic, stock-like light/dark surfaces in the explicit modes. Green selection remained in the Light menu and Dark grid. No adapter edited HeidiSQL settings. |
| Missing/invalid scheme or missing adapter launches stock without added `QT_*` | Scheme cases are not applicable. A missing portal plugin was not exercised; the raw launch has no fallback guard. | Fail for the raw launch. The Qt Widgets probe kept the qt6ct style and 12 pt font with missing or invalid schemes, although `Window` and `Highlight` returned to stock colors. With a missing plugin path, it returned to Fusion and 9 pt, but the added Qt variables remained in the process environment. No guard was prototyped. |
| Other Qt apps are unchanged | Environment assignments were process-local; concurrent Qt shell rendering was not independently verified. | Environment assignments and the additional library path were process-local; concurrent Qt shell rendering was not independently verified. |

The Qt Widgets probe measured 9 pt with stock Fusion and Portal + Fusion, and 12 pt under the extracted qt6ct plugin. This matches the direction of the attended font-size observation but is not a measurement of HeidiSQL's widget font.

## Theme switch

For Tier B, the maintainer confirmed that the open Automatic-mode window stayed dark after the lab link switched from the default scheme to the contrasting light scheme. After relaunch, the window, editor and grid became light. SQL keywords changed from light to blue and the orange identifier became olive; the selected grid cell changed from green to light blue. The disposable profile kept `ThemeMode=0` and changed `CurrentThemeIsDark` from `true` to `false`. The SHA-256 hash of the lab `qt6ct.conf` was unchanged. No adapter edited HeidiSQL's settings. Tier A does not read the lab scheme link.

## Smoke

The maintainer removed the MariaDB requirement from AC-5: the original HeidiSQL integration already exercised the client/server connection, and repeating that test would not inform this Qt palette decision. Tier B ran the query against the existing synthetic SQLite fixture and displayed the two result rows. Hyprland reported native Wayland. In a separate smoke launch after setting Spanish through Preferences in the disposable profile, the maintainer confirmed the translated interface and the usual launcher icon. The installed desktop entry still declared `Icon=heidisql`. The explicit Dark mode saved in the disposable profile remained selected.

## Outcome

The maintainer selected Tier B (qt6ct with a static scheme per theme) for [Proposed ADR 0038](../adr/0038-heidisql-qt6-palette.md). No DEC-004 targets were relaxed. Tier B demonstrated that HeidiSQL's widget palette can follow the MirrorOS theme in Automatic mode on relaunch, unlike Tier A's generic Fusion palette. The current rendering is not ready for adoption: larger text, clipped labels and low-contrast controls need correction and attended review. The editor and grid keep HeidiSQL's own presets.

The raw prototype failed stock fallback without added Qt variables. User environment precedence and concurrent Qt shell non-interference remain unverified. These are delivery validation requirements, not exceptions. No delivery changes were made.

## Acceptance validation (plan 02-60)

### Reference VM and package provenance

`pacman -Q` reported `qt6-base 6.12.1-1`, `qt6pas 6.2.10-4`, `qt6-wayland 6.12.1-1`, `hyprland 0.57.2-2`, and `heidisql-qt6-bin 12.22-1.1`. The lab directory under `XDG_RUNTIME_DIR` had mode `0700`. `HOME` and `XDG_CONFIG_HOME` were redirected for test processes only.

`pacman -Sp` identified [Arch extra qt6ct 0.11-10](https://archlinux.org/packages/extra/x86_64/qt6ct/), licensed `BSD-2-Clause`. The package and detached signature were downloaded to the lab. GnuPG verified the signature using a disposable import of the shipped Arch keyring; the signer was not listed in the shipped revocation file. `.BUILDINFO` reported `qt6-base-6.12.1-1-x86_64`, matching the VM. The archive was extracted only in the lab; `qt6ct` remained uninstalled.

The archive places the platform theme at `/usr/lib/qt6/plugins/platformthemes/libqt6ct.so`, the proxy style under `/usr/lib/qt6/plugins/styles`, and `libqt6ct-common.so.0.11` under `/usr/lib`. `readelf -d` on the platform plugin reports `NEEDED` for `libqt6ct-common.so.0.11` and no `RPATH` or `RUNPATH`. An installed package is therefore expected to find the common library on the standard loader path without `LD_LIBRARY_PATH`; this is an installed-layout inference, not an installed-package test. `QT_PLUGIN_PATH` and `LD_LIBRARY_PATH` were set only for the extracted-plugin probe runs.

### Typography and adapter configuration

The C++ probe was built inside the lab with `g++` and `pkg-config --cflags --libs Qt6Widgets` (Qt `6.12.1`). The lab `qt6ct.conf` requests Fusion and a custom palette via a link to the default scheme, sets `standard_dialogs=xdgdesktopportal`, and pins `[Fonts]` to the resolved stock families and sizes. The proxy reports its own object name even with Fusion selected underneath. No HeidiSQL font setting was changed.

| Probe run | Platform | Style object | General font | Fixed font |
| --- | --- | --- | --- | --- |
| Stock | `wayland` | `fusion` | Noto Sans, 9 pt | Noto Sans Mono, 9 pt |
| qt6ct without `[Fonts]` | `wayland` | `qt6ct-style` | Noto Sans, 12 pt | Noto Sans, 12 pt |
| qt6ct with stock-matching fonts | `wayland` | `qt6ct-style` | Noto Sans, 9 pt | Noto Sans Mono, 9 pt |
| qt6ct requesting JetBrains Mono at 9 pt | `wayland` | `qt6ct-style` | Noto Sans Mono, 9 pt | Noto Sans Mono, 9 pt |

The [Arch packaging recipe](https://gitlab.archlinux.org/archlinux/packaging/packages/qt6ct/-/blob/e6463ca6/PKGBUILD) builds the upstream `0.11` tag. In that tag, [`Qt6CTPlatformTheme::readSettings()`](https://www.opencode.net/trialuser/qt6ct/-/blob/0.11/src/qt6ct-qtplugin/qt6ctplatformtheme.cpp) initializes both fonts from `QGuiApplication::font()` and uses that value as the default for missing font entries. The platform theme returns and applies those fonts. This is not a direct `QFont()` fallback in qt6ct: the plugin captures the application font during initialization, which empirically resolves to 12 pt in this run rather than the stock Wayland platform theme's 9 pt. Pinning the fonts removed the difference in the probe. Clipping is still an attended check. The informational config differs only in the font family; Fontconfig also matched Noto Sans Mono instead of JetBrains Mono on the VM. The variant cannot yet demonstrate JetBrains Mono rendering.

### Measured contrast

The revised role table above uses only existing default palette keys. Disabled text moves to `dark_foreground`, placeholders to `accent`, and buttons to `selection`. Active and inactive selections use `accent` with dark text. Ratios were calculated from the scheme's sRGB values using WCAG relative luminance and cross-checked against the loaded probe palette. These are role-pair ratios, not measurements of rendered pixels or HeidiSQL editor/grid presets.

| Pair | Color group | Ratio | Minimum |
| --- | --- | ---: | ---: |
| Text / Base | Active, inactive | 10.26:1 | 4.5:1 |
| WindowText / Window | Active, inactive | 9.65:1 | 4.5:1 |
| ButtonText / Button | Active, inactive | 5.53:1 | 4.5:1 |
| HighlightedText / Highlight | Active, inactive | 5.37:1 | 4.5:1 |
| ToolTipText / ToolTipBase | Active, inactive | 8.53:1 | 4.5:1 |
| PlaceholderText / Base | All | 5.16:1 | 3:1 |
| WindowText / Window | Disabled | 7.78:1 | 3:1 |
| ButtonText / Button | Disabled | 4.45:1 | 3:1 |
| Text / Base | Disabled | 8.27:1 | 3:1 |
| HighlightedText / Highlight | Disabled | 5.53:1 | — |

HeidiSQL's pinned [`platformtheme.pas`](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/platformtheme.pas) does not overwrite `HighlightedText` or `Highlight` in explicit Light. The retained pair is therefore 5.37:1 in active/inactive and 5.53:1 in disabled, inferred from the source and confirmed scheme values; the Light rendering has not yet been reviewed. The probe reports 22 Qt color roles, with `Accent` at index 21. The [qt6ct 0.11 scheme loader](https://www.opencode.net/trialuser/qt6ct/-/blob/0.11/src/qt6ct-common/qt6ct.cpp) also accepts legacy 21-entry lists on Qt 6.6 and later by appending `Highlight` as `Accent`; the lab scheme supplies all 22 explicitly.

### Configuration side effect found during setup

Both adapter runs started without a user `qt6ct.conf`. Both created a byte-identical copy of the shared config in the disposable user configuration directory. The `0.11` platform theme constructor calls `Qt6CT::initConfig()`, which locates the shared config through `QStandardPaths::GenericConfigLocation` and copies it into the writable config location if no user file exists. Thus the raw `XDG_CONFIG_DIRS` approach already fails AC-3's no-creation case; seeing the palette load from a shared default in plan 02-59 did not establish absence of a user copy. No real user profile was used. No portal dialog or attended behavior was validated in this setup.

### Guarded launch and DEC-004 matrix

The lab-only Bash wrapper first steps aside if `QT_QPA_PLATFORMTHEME` or `QT_STYLE_OVERRIDE` is non-empty. Otherwise it checks the extracted platform plugin and its common library with the dynamic loader, then checks the adapter config and its scheme. The scheme must contain one `[ColorScheme]` section and one list per color group, each with 22 six-digit RGB hex entries. This validates the lab format, not every format accepted by qt6ct 0.11. Any failed check runs the original command unchanged. On success the wrapper exports `QT_QPA_PLATFORMTHEME=qt6ct` and prepends the adapter directory to `XDG_CONFIG_DIRS`, retaining the existing search list or using `/etc/xdg` when unset. It does not change `XDG_CONFIG_HOME`. The matrix runner sets `QT_PLUGIN_PATH` and `LD_LIBRARY_PATH` separately for the extracted package; these are not wrapper exports or part of the installed-layout proposal.

Each case used a fresh disposable profile. The runner compared HeidiSQL's `/proc` environment against an unwrapped launch with the same input and checked whether its mappings included `libqt6ct.so`. The widget probe reported the resulting platform, style and fonts. Environment values and library paths other than the adapter contract were not recorded.

| Case | Expected | Observed |
| --- | --- | --- |
| `QT_QPA_PLATFORMTHEME=xdgdesktopportal` | Preserve input; no qt6ct | Environment unchanged; no qt6ct; probe reported Wayland and Fusion at 9 pt |
| `QT_STYLE_OVERRIDE=Windows` | Preserve input and Windows style; no qt6ct | Environment unchanged; no qt6ct; probe reported Windows at 9 pt |
| Missing scheme | Unchanged stock | Environment unchanged; no qt6ct; Fusion at 9 pt |
| Truncated scheme | Unchanged stock | Environment unchanged; no qt6ct; Fusion at 9 pt |
| Plugin not resolvable | Unchanged stock | Environment unchanged; no qt6ct; Fusion at 9 pt. The runner supplied a nonexistent plugin path to the guard; the package was not installed or removed |
| Missing adapter config | Unchanged stock | Environment unchanged; no qt6ct; Fusion at 9 pt |
| Valid prerequisites, simulated personal config | Only the two wrapper variables change; personal config wins without modification | qt6ct mapped; SHA-256 unchanged; probe serialized the personal 10 pt setting and reported a resolved size of 9.75 pt rather than the adapter's 9 pt |
| Valid prerequisites, clean profile, existing config dirs | Only the two wrapper variables change; existing dirs retained; no personal config created | qt6ct mapped and prepend verified; probe resolved Noto Sans and Noto Sans Mono at 9 pt; file absent before launch, byte-identical copy of the shared config present afterward |
| Valid prerequisites, clean profile, unset config dirs | Only the two wrapper variables change; `/etc/xdg` used after the adapter; no personal config created | qt6ct mapped and default search path verified; probe resolved both stock fonts at 9 pt; file absent before launch, byte-identical copy present afterward |

`XDG_CONFIG_HOME` was unchanged in all cases. Clean-profile launches reproduced qt6ct's copy-on-first-use behavior through the guard, so **AC-3 is not met**. The wrapper was not used with a real profile, and no DEC-004 target was relaxed. Future launches in the same profile would find the copy as user configuration, ahead of the shared default.

During the successful clean-profile launch, Quickshell's process environment and set of mapped library paths matched before and after the concurrent unwrapped probe. That probe reported Wayland, stock Fusion, Noto Sans and Noto Sans Mono at 9 pt while HeidiSQL was still running. Visual confirmation remains for the attended session. By normal process inheritance, a child HeidiSQL launches without replacing its environment would receive `QT_QPA_PLATFORMTHEME=qt6ct` and the prepended `XDG_CONFIG_DIRS`; in the lab it would also receive the two extracted-package paths. This follows from HeidiSQL's observed environment, not from exercising a HeidiSQL action that spawns an external program. No inheritance filtering was added.

### Attended style study (in progress)

The maintainer expanded the lab-only comparison from palette legibility to visual consistency across the application, including icon proportions and the distinction between enabled, disabled and selected controls. This does not authorize changes to the launcher, icon packs, installed software, shared GTK styles or product files. The baseline uses the stock-matching fonts and the revised default scheme above; exploratory schemes are isolated and do not replace it.

- In Automatic, `Grid formatting` in Preferences clips a control at the initial dialog height. The maintainer confirmed that enlarging the dialog reveals it. The General tab did not show the same clipping in the reviewed view, and the maintainer reported that its drop-down was readable and navigable with the keyboard. The vertical clipping in `Grid formatting` also reproduced with the third variant. Stock at an equivalent dialog height has not been compared for this issue.
- The side-by-side stock and adapter session managers show similarly prominent icons relative to button text. In the pinned HeidiSQL source, [the session-manager form](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/connections.lfm) assigns the New, Save, Delete and More images from the application's `MainForm.ImageListMain`; [the main form](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/main.pas) populates that list from HeidiSQL's chosen icon pack. These are not desktop theme icons. No size change was tested.
- Stock distinguished disabled Save, Delete and Open more clearly. The baseline's mint-green disabled label looked actionable to the maintainer, and the button fills were too similar. The first variant kept the enabled roles and used `muted` on `darker_background` for disabled buttons (3.22:1); the maintainer rejected the nearly black fill. The second used `bright_foreground` on `muted` for enabled buttons (4.90:1) and neutral `#878982` on `lighter_background` for disabled buttons (3.59:1). It weakened the enabled icons against the lighter fill, lightened other surfaces, and still made disabled buttons look like inputs.
- A third variant took the normal button fill `#2a3d35` from the default GTK 4 palette, with `foreground` (6.39:1), and used neutral `#878982` on `#303d36` for disabled buttons (3.21:1). These extra Qt scheme values are lab data, not new palette keys. The probe confirmed that `Window`, `Base` and `Highlight` stayed unchanged. On the follow-up session-manager comparison, the maintainer reported that the buttons looked better. This supports keeping the third variant as the Automatic candidate; it is not evidence that the icon size changed or that disabled controls are distinguishable on every surface.
- The attended adapter launch mapped qt6ct, used native Wayland (`xwayland=false`), and the installed entry declared `Icon=heidisql`. The maintainer confirmed the usual launcher icon. The concurrent unwrapped probe still resolved Fusion at 9 pt. The maintainer confirmed that the Quickshell bar and panels looked unchanged during the attended test.
- The original font query used `JetBrains Mono`, not the installed family name. The VM has `ttf-jetbrains-mono-nerd 3.5.1-2`. Fontconfig resolves `JetBrainsMono Nerd Font` (Quickshell's family) in the disposable profile and `JetBrainsMono Nerd Font Mono` for the family requested by Foot. An isolated Automatic launch used the third palette variant with only the qt6ct font families changed. The probe resolved `JetBrainsMono Nerd Font` (general) and `JetBrainsMono Nerd Font Mono` (fixed) at 9 pt. The maintainer reported that the interface looked better and `Grid formatting` no longer clipped in this run. This does not establish that the main window was checked for clipping with the new font or that its separate editor and grid fonts changed. The [pinned main form](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/main.pas) reads `asFontName` and `asFontSize` for the SQL editor, and `asDataFontName` and `asDataFontSize` for data and result grids. The maintainer requested MirrorOS-provided defaults for both surfaces rather than manual setup. The maintainer explicitly expanded the lab scope to allow missing-only font defaults in disposable profiles. The lab test added `FontName` and `DataFontName` as `JetBrainsMono Nerd Font Mono` and their sizes at 9 pt only where absent: four additions in a fresh profile, one in a partial profile, and none in a complete profile. Existing values were preserved, the complete file remained byte-identical, and a second pass was byte-identical in all three cases. The maintainer reported that the editor and grid looked good in the launched fresh profile, but that long labels in some menus and tabs occupied too much horizontal space with the monospaced UI family. An isolated hybrid launch resolved Noto Sans at 9 pt for the UI and retained JetBrainsMono Nerd Font Mono at 9 pt for fixed text, the editor, and the grid. The maintainer chose the full Nerd Font combination for closer MirrorOS integration despite the wider labels: JetBrainsMono Nerd Font for the UI, and JetBrainsMono Nerd Font Mono for fixed text, SQL, and the grid, all at 9 pt. No separate hybrid clipping result was reported. This is the attended preference for the checkpoint, not a change to the ADR status. No real profile or product defaults were changed.

#### Cross-toolkit comparison targets

The references are the [GTK 3 base](../../capabilities/visual/gtk3/base.css), [GTK 4 base](../../capabilities/visual/gtk4/base.css), [default GTK 4 palette](../../capabilities/visual/theme/default/gtk-4.0.css), [Pavucontrol override](../../capabilities/visual/gtk4/apps/pavucontrol.css) and [Quickshell network panel](../../capabilities/desktop/shell/bar/widgets/Network.qml). Compare visual hierarchy and interaction cues, not pixel parity between toolkits.

| Surface | MirrorOS reference | HeidiSQL lab check |
| --- | --- | --- |
| Windows, dialogs and panel separation | Dark green surfaces, separated by restrained steps and thin borders | Inspect the session manager, main window and Preferences together. Changing `Button` alone visibly affected other surfaces; do not assume `Window` alone controls panel fill |
| Menus, tabs and toolbars | Dark bars; the selected tab or menu gets a local cue rather than a brighter entire strip | Open menus and inspect selected and inactive tabs, normal and disabled toolbar items, and keyboard focus |
| Buttons, toggles and text fields | GTK normal buttons and entries use separate fills. GTK 4 reduces disabled icon opacity. Pavucontrol reserves jade fill for checked, enabled toggles; the Quickshell DNS picker distinguishes selection without brightening all available choices | Distinguish enabled, disabled, checked and focused states. Do not equate enabled with selected or give disabled buttons the input fill. GTK's direct disabled button colors give only 2.57:1 and do not meet the lab's 3:1 floor |
| Trees, lists and result grid | Dark content surfaces with clear selected-row and focus cues | Compare focused and unfocused selection and readable headers, values and alternate rows; keep HeidiSQL grid presets unchanged |
| Typography, icons and spacing | Quickshell uses JetBrainsMono Nerd Font; controls keep icon and text hierarchy without relying on glyph brightness alone | Compare stock and the real MirrorOS font at 9 pt, label clipping at initial dialog size, and app icons separately from Qt standard icons and cursor |
| Editor and file dialog | Readable content and the desktop file chooser when the portal is used | Read the synthetic query and its two-row result, test the portal route, and leave the editor presets and desktop configuration unchanged |

The palette can tune shared colors, but cannot independently set per-widget border, icon size or icon opacity as the GTK rules do. If those limitations prevent a satisfactory result, document the gap instead of silently adopting a different styling mechanism. The attended mode results and remaining coverage gaps are listed below.

#### File chooser observations

The maintainer reported that the SQLite database picker did not look like Strata and became sluggish while browsing. Pasting the fixture path let the maintainer open the database. The separate Load SQL File action showed the same non-Strata picker. A timed session-bus monitor matching the portal and implementation `FileChooser.OpenFile` methods recorded no matching calls during that second attempt and reported no startup error. The monitor was not independently exercised with a known portal request. The [pinned HeidiSQL handler](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/main.pas) constructs `TExtFileOpenDialog` for Load SQL File. The observation establishes that Strata was not shown in this trial; it is consistent with the application or its widget bridge bypassing the portal, but does not identify the exact cause. No portal routing or backend configuration was changed.

#### Automatic main window and SQLite smoke

With the third variant in Automatic, the maintainer ran `SELECT id, label FROM sample ORDER BY id;` in HeidiSQL. The result grid showed two rows, `1 | Alpha` and `2 | Beta`, and the session reported no query warnings. This validates the SQLite smoke independently of the unsuccessful Strata check; loading the query from the `.sql` file was not confirmed.

The main window shows a dark menu bar and toolbar, green-gray query and result tabs and headers, and darker tree, editor and result surfaces. Menu-bar labels and tree labels are readable in the reviewed view. The maintainer subsequently reported that both the File menu and the table tree's context menu looked good in Automatic. The toolbar still has prominent multicolored icons, with some unavailable actions shown in gray. The tree shows a subdued highlight on the session while the editor has the caret. SQL keywords and orange identifiers are readable, as are the blue integers and green strings in the grid. The grid's headers and values are visible without clipping in this fixture. The maintainer subsequently confirmed that the selected grid cell remains distinguishable and readable both with grid focus and after returning focus to the editor. The small close icon to the left of the result filter label is barely visible against the surrounding panel. The [pinned main form](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/main.lfm) declares `btnCloseFilterPanel` as a flat `TSpeedButton` backed by the application's image list. The attended side-by-side comparison showed the dark close glyph clearly on the light stock filter strip but barely visible on the dark Nerd Font adapter strip. The palette has no role for this individual image. A targeted fix would need an application-side change or an explicitly approved alternative mechanism; no replacement image or broader surface change was made. Hover, keyboard focus rings, and disabled-state behavior across more controls are still pending.

#### Explicit Light

After saving `ThemeMode=1`, HeidiSQL was relaunched with the same disposable Nerd Font profile and third palette variant; qt6ct was still mapped. Asked to inspect the session manager controls and icons, the File menu highlight and selected grid cell, and any unexpectedly dark surface, the maintainer reported that everything was legible. This is an overall report for the requested views; it does not independently establish every surface or a rendered-pixel measurement of the retained highlight.

#### Explicit Dark and Spanish UI

After selecting Dark and Spanish through Preferences in the disposable profile, HeidiSQL was relaunched and `ThemeMode=2` and the qt6ct mapping were verified. Asked to inspect the translated menus and Preferences, tabs, disabled buttons, and the grid selection, the maintainer reported that everything looked good, including the filter close glyph. This is an overall attended report; the better glyph visibility in Dark does not resolve its low contrast in Automatic.

#### Attended comparison coverage

`Overall` means the maintainer reported the requested views as legible without describing the surface separately. A gap is not a pass. The stock-matching baseline was reviewed first; the retained Automatic candidate uses the third button variant and the Nerd Font combination. Light and Dark were tested on relaunch with that candidate, not with separate MirrorOS schemes.

| Surface | Automatic | Light | Dark |
| --- | --- | --- | --- |
| Menus | File and table context menus looked good | File menu and highlight: overall legible | Translated menus: overall good |
| Dialogs | Preferences drop-down readable; `Grid formatting` initially clipped with Noto Sans, no longer clipped in the Nerd Font trial. File picker was not Strata | Session manager: overall legible; other dialogs not separately checked | Translated Preferences: overall good; file picker not repeated |
| Controls and disabled state | Third variant improved session-manager buttons; filter close glyph nearly invisible | Session buttons and icons: overall legible | Disabled buttons: overall good; filter close glyph visible |
| Tabs and toolbars | Tabs readable; some long labels wider with Nerd Font; toolbar icons prominent | Not separately checked | Tabs: overall good; toolbar not separately checked |
| Selection and focus | Selected grid cell readable with grid or editor focus; keyboard focus rings not isolated | Menu and grid highlight: overall legible | Grid selection: overall good |
| Trees and lists | Tree labels readable and inactive tree selection visible | Not separately checked | Not separately checked |
| SQL editor and result grid | Two-row result and query readable; Nerd Font defaults looked good | Grid selection: overall legible; SQL editor not separately checked | Grid selection: overall good; SQL editor not separately checked |

HeidiSQL's embedded imagery was compared against stock and remained prominent; the launcher icon was unchanged. No isolated stock-versus-adapter test of Qt standard icons or cursor shape was captured, so their platform-theme effects remain unverified. The attached findings do not establish full AC-5 or AC-6 coverage.

### Task 4: Profile isolation and Strata routing

The reference VM still reported `qt6-base 6.12.1-1`, `qt6pas 6.2.10-4` and `heidisql-qt6-bin 12.22-1.1`.
`qt6ct` remained uninstalled; these tests reused its extracted files and fresh disposable profiles.

- **Profile isolation:** The [qt6ct 0.11 common code](https://www.opencode.net/trialuser/qt6ct/-/blob/0.11/src/qt6ct-common/qt6ct.cpp)
  returns early when the personal file exists; otherwise `initConfig()` locates the shared configuration, creates the
  writable configuration directory and copies the shared file. The [platform theme](https://www.opencode.net/trialuser/qt6ct/-/blob/0.11/src/qt6ct-qtplugin/qt6ctplatformtheme.cpp)
  calls `initConfig()` at construction, then `readSettings()` reads the writable `configFile()` rather than the
  shared file. The dialog probe again created a byte-identical personal copy in the fresh disposable profile. Moving
  or hiding the shared file alone would also remove the adapter defaults. Unmodified qt6ct with a shared default
  does not meet AC-3; no replacement or new precedence/fallback matrix was tested.
- **Portal positive control:** A direct D-Bus `OpenFile` request returned a request handle. The same header-only
  monitor captured both the public FileChooser call and its forwarding to `org.freedesktop.impl.portal.desktop.strata`.
  A Qt Widgets `QFileDialog` probe on Wayland also reached the same Strata owner both with the direct portal platform
  theme and through qt6ct's `standard_dialogs=xdgdesktopportal`. The initial probe constructed its dialog too early
  and recorded no call. Constructing it after the event loop had run resolved that failure, consistent with the
  [Qt 6.12.1 portal theme](https://github.com/qt/qtbase/blob/v6.12.1/src/plugins/platformthemes/xdgdesktopportal/qxdgdesktopportaltheme.cpp)
  querying the FileChooser version asynchronously before it can create the portal dialog helper.
- **HeidiSQL boundary:** The [pinned SQL handlers](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/main.pas)
  use `TExtFileOpenDialog` and `TExtFileSaveDialog`. In the [dialog implementation](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/extfiledialog.pas),
  both derive from a custom form with a shell tree, file list and encoding or line-ending controls. `Execute()`
  calls `ShowModal` on that form; it never asks Qt for a native file-dialog helper. This explains the earlier
  attended negative result without implicating Strata or Qt's delegation. No fresh HeidiSQL UI trace was taken in
  this task. AC-5 remains unmet for HeidiSQL; changing the platform theme alone cannot route those actions to Strata.

The next mechanism decision must address both boundaries: a read-only default with personal precedence for the
palette adapter, and an application-level portal path that preserves SQL encodings, line endings, multi-selection
and cancellation. Neither a profile redirect nor a portal configuration change was made. No package was installed
and no real profile was used.

#### Read-only qt6ct fallback prototype

With maintainer authorization, the lab built the qt6ct 0.11 common library, platform theme and proxy style against
Qt 6.12.1. In the prototype, an explicit `MIRROROS_QT6CT_DEFAULT_CONFIG` opts out of `initConfig()`'s copy and lets
both plugin consumers read that path when no personal configuration exists. Existing personal configuration still
wins; leaving the variable unset preserves upstream behavior. The guarded launcher checks the same prerequisites as
Task 2, then exports the new path and `QT_QPA_PLATFORMTHEME=qt6ct` instead of prepending to `XDG_CONFIG_DIRS`.
The name, packaging and maintenance of this interface are not product decisions.

The nine-case HeidiSQL matrix passed: both user overrides stepped aside, and missing scheme, malformed scheme,
unresolved plugin and missing adapter config fell back without environment changes or qt6ct mapping. The fallback
probe resolved Fusion at 9 pt. On the three successful paths only the two expected variables changed; both XDG
configuration variables retained their input values, including an unset `XDG_CONFIG_DIRS`. Neither clean profile
acquired a qt6ct directory or file. The personal profile kept its SHA-256 and the probe selected its serialized
10 pt setting rather than the shared 9 pt setting. A separate probe also compared the before/after profile listings
and confirmed the shared configuration hash did not change. Quickshell's environment and mapped libraries matched;
the concurrent unwrapped probe resolved Fusion at 9 pt. This is lab evidence for the revised mechanism, not installed
validation or approval of a patched dependency.

#### HeidiSQL portal prototype prerequisite

The reference VM and development host did not have Free Pascal or Lazarus. The reference runtime directory did not
have enough space for an unpacked build toolchain. No packages were installed and no HeidiSQL patch was compiled.
The next candidate is an application-level FileChooser call with filters, multi-selection and `choices` for
encoding or line endings, preserving cancellation and the internal fallback. [Strata 1.2.1's chooser documentation](https://github.com/lgse/strata/blob/v1.2.1/docs/portal-file-chooser.md#local-test-tools)
describes returning application choices; this must still be verified through HeidiSQL's actual Open and Save
handlers before AC-5 can pass. A disposable build environment should match the reference VM's Qt and qt6pas ABI.

The maintainer authorized a disposable rootless Arch build container and ruled out upstream submissions. The
container's Qt (`6.12.1-1`) and Qt6Pas (`6.2.10-4`) matched the reference VM; build-only tools were Free Pascal
`3.2.2-11` and Lazarus Qt6 `4.8-1`. The first compilation stopped because `lazbuild` did not discover the
Lazarus source directory. An explicit `--lazarusdir=/usr/lib/lazarus` retry built both the pristine and patched copies. Both linked directly
against `libQt6Pas.so.6`, `libX11.so.6` and `libc.so.6`. The patched binary resolved its runtime dependencies and
started under Wayland from the VM lab with a fresh disposable profile. This was a bounded startup check, not an
attended exercise of either SQL handler.

A small lab GIO client compiled on the VM and sent both `OpenFile` and `SaveFile` with the SQL filter and an
application choice. The monitor recorded forwarding to Strata for both calls. The client was ended by a test
timeout; this proves routing, not that Strata returned the requested choices, saved anything or correctly handled
user cancellation. A separate disposable HeidiSQL source copy adds opt-in calls for Load SQL and Save SQL As
across two Pascal files, using the existing SQL handlers to apply any returned choice and paths. It is not a
product packaging decision. Before adoption, replace or validate the lab transport, implement and test proper
window parenting and responsive waiting, verify file/default-extension behavior, preserve choice semantics and
cancellation, and exercise the real handlers in an attended session. No product file or installed VM package was
changed.

The attended SQL load attempts showed only HeidiSQL's internal picker, including Ctrl+O and the menu action. The
instrumented handler attempted the helper, but the live monitor did not capture a HeidiSQL-originated FileChooser
call. A direct helper control with the same process environment did reach Strata; the maintainer confirmed the brief
Strata window they saw was that control. The application-to-helper fault was not resolved, and Save and cancellation
were not verified. The maintainer decided not to carry a HeidiSQL patch for this benefit [DEC-018]. Keep upstream
HeidiSQL and its own dialogs; do not treat the trial as a portal pass or ship the experimental helper.

### Task 5: Attended candidate review

The reference VM ran the packaged HeidiSQL `12.22-1.1` with Qt `6.12.1-1`, `ttf-jetbrains-mono-nerd 3.5.1-2`,
Fusion, and the Task 4 read-only qt6ct 0.11 prototype. The shared configuration used `standard_dialogs=default`;
no HeidiSQL patch or portal helper was used. All profiles were disposable. The probe resolved JetBrainsMono Nerd
Font (general) and JetBrainsMono Nerd Font Mono (fixed) at 9 pt. Stock and the source-backed explanation for the
12 pt result without `[Fonts]` are retained above.

#### Automatic filter close and final scheme

The third button variant alone left the close glyph effectively lost until hover. The pinned form's filter panel
has no custom background and its flat close button uses an application image. Changing only `Window` across all
three palette groups improved visibility without replacing the icon, but also changed other surfaces including the
menu and status bars. The maintainer found `#3b5044` unnecessarily light, compared `selection` (`#32473b`) with
`lighter_background` (`#23372b`), and chose `lighter_background`. The focused test window's PID confirmed the
selected variant. The maintainer found the glyph sufficiently easy to locate at rest in that variant. A local
screenshot sample puts even the darkest glyph pixel at about 1.47:1 against the strip; this is a visual mitigation,
not a recolored icon or a claim that the glyph meets 3:1. The screenshot also shows ellipsized narrow columns; the
maintainer did not observe clipped labels in the main window or Preferences in the earlier third-variant review.

Ratios below are from the Qt Widgets probe: the final variant differs from the measured third variant only in
`Window`. The three button-specific values from the third variant are retained: `#2a3d35` matches the GTK 4
normal button fill, while `#303d36` and neutral `#878982` distinguish disabled buttons at the required contrast.
These are scheme values, not new `colors.toml` keys.

| Pair | Color group | Ratio |
| --- | --- | ---: |
| Text / Base | Active, inactive | 10.26:1 |
| WindowText / Window | Active, inactive | 7.02:1 |
| ButtonText / Button | Active, inactive | 6.39:1 |
| HighlightedText / Highlight | Active, inactive | 5.37:1 |
| ToolTipText / ToolTipBase | Active, inactive | 8.53:1 |
| PlaceholderText / Base | All | 5.16:1 |
| WindowText / Window | Disabled | 5.66:1 |
| ButtonText / Button | Disabled | 4.45:1 |
| Text / Base | Disabled | 8.27:1 |
| HighlightedText / Highlight | Disabled | 5.53:1 |

#### Mode, dialogs and desktop checks

- **Automatic:** With the third variant before the `Window` adjustment, the maintainer confirmed the original
  SQL open and Save As dialogs worked with the synthetic fixture and the query returned `1 | Alpha` and
  `2 | Beta`. The saved statement differed only by one space. Hyprland reported `xwayland=false`, the packaged
  desktop entry still declared `Icon=heidisql`, and the disposable profile acquired no qt6ct configuration.
  The final variant was then reviewed for the filter and overall appearance as described above.
- **Light and Dark:** The final variant was relaunched after each mode was set in Preferences. The maintainer
  confirmed the toolbar, tree and editor in both modes and the tabs in Light looked as expected. Pinned upstream
  [`platformtheme.pas`](https://github.com/HeidiSQL/HeidiSQL/blob/816a8192f7056388fca29226948a66421420efa6/source/platformtheme.pas)
  replaces `Window` in both explicit modes; neither selection role was changed by the Automatic adjustment.
  Light therefore retains the measured 5.37:1 active/inactive and 5.53:1 disabled selection pair. These are
  scheme ratios backed by upstream role retention and the earlier attended Light review, not pixel measurements
  of the running Light menu or grid. Spanish and the Dark filter glyph were confirmed in the earlier attended run.
- **Qt effects:** Stock and the final candidate returned the same `hicolor` icon and fallback themes and identical
  pixels for the standard close, open, warning and directory icons at the sampled size. `document-open` from the
  named theme was absent in both. The logical arrow and I-beam cursor shapes and 1000 ms cursor flash interval
  matched. This does not measure compositor-rendered cursor pixels. The adapter does not replace HeidiSQL's
  application icon packs or the launcher icon.
- **Editor and grid:** The attended synthetic profile was explicitly seeded with the four 9 pt font values;
  the launcher does not write those settings. The earlier fresh, partial and complete synthetic cases established
  preservation and idempotence for a missing-only prototype, not approval of any product writes.

#### Remaining evidence gaps

The lab probe and attended observations are not installed verification. In particular, the preferred variant
still needs the installed three-mode walkthrough, including Preferences label fit, keyboard focus rings,
selection, disabled controls and the SQL dialog and two-row smoke on the final launcher. Recheck the
precedence/failure and concurrent Qt results from Task 4 without extraction-only variables on the validation image.
If the filter affordance is not reliably discoverable there, reopen the design question rather than treating
hover visibility or the role ratios as sufficient. No product files, real profiles or system packages were changed.

## Installed running-system validation (Task 7)

- With maintainer authorization, ran `operations/configure` on the existing reference VM without `--refresh`.
  No ISO was built or booted. Package queries confirmed HeidiSQL `12.22-1.2` and official Arch qt6ct `0.11-10`.
  The installed desktop entry uses `/usr/lib/mirroros/heidisql/launch` and preserves `Icon=heidisql`.
  The launcher and published default scheme matched the reviewed source by SHA-256.
- A clean synthetic profile invoked the installed desktop entry's `Exec` without lab extraction variables.
  The original HeidiSQL executable mapped the native Qt Wayland plugin but no qt6ct plugin, and no
  personal `qt6ct.conf` was created. This is a stock fallback, not an integrated launch. No real Qt or
  HeidiSQL profile was tested.
- **Blocker:** The launcher checks the delivery digest at `qt6ct.conf`, but `cfg_tracked_file` publishes
  `qt6ct.conf.sha256` under the configure delivery ledger. The launcher test fixture used the same wrong
  path as the launcher.
- **Correction and retest:** The launcher now reads `qt6ct.conf.sha256`. The regression publishes its
  fixture through the real `cfg_tracked_file` helper and failed before the fix. After all 16 focused
  Bats tests and six palette tests passed, the maintainer authorized a second running-system configure
  without `--refresh`; it exited 0 and installed the corrected launcher. A new clean synthetic profile
  mapped the official qt6ct platform theme and style alongside native Wayland. The generated `qt6ct.conf`
  points to the published scheme through the test theme link, and HeidiSQL settings contain the approved
  editor/grid font family at 9 pt. Fontconfig finds both approved families; that does not establish their
  actual widget metrics or clipping. The process used `es_ES.UTF-8`; translation still needs visual review.
- **Installed fonts and contrast:** A Qt Widgets probe against the installed libraries reported stock Fusion
  with Noto Sans and Noto Sans Mono at 9 pt, and the official qt6ct style with JetBrainsMono Nerd Font
  and JetBrainsMono Nerd Font Mono at 9 pt. Active/inactive Text/Base, WindowText/Window, ButtonText/Button,
  HighlightedText/Highlight and ToolTipText/ToolTipBase measured 10.26, 7.02, 6.39, 5.37 and 8.53:1;
  PlaceholderText/Base measured 5.16:1. Disabled WindowText/Window, ButtonText/Button and Text/Base
  measured 5.66, 3.21 and 8.27:1. These are Qt role measurements, not rendered pixel contrast for every
  control. Explicit Light retains the 5.37:1 active/inactive selection roles per the pinned upstream code;
  installed selection legibility was reviewed visually, not sampled in pixels. Qt icon theme and four sampled
  standard icon images, logical arrow and I-beam shapes, and cursor flash interval matched stock. HeidiSQL
  remained the original executable with its application-owned dialogs and icon packs and `Icon=heidisql`.
- **Attended smoke:** The maintainer confirmed the Spanish translation in Automatic (a test-only locale
  override), no visible issues in Preferences, and a successful SQL smoke with the filter affordance reviewed
  once a SQLite session was available. The saved SQL copy exists and a read-only query verified `(1, first)`
  and `(2, second)`. The maintainer confirmed Light and Dark after relaunch with the session's normal English
  locale, including the requested control and selection checks. No per-control measurements were taken.
- **Precedence and isolation:** Installed cases preserved the input environment on platform/style step-aside,
  missing or invalid scheme and unusable personal configuration; a readable personal qt6ct file and existing
  HeidiSQL font values stayed byte-identical. Read-only mount namespace overlays confirmed stock Wayland
  fallback for missing or invalid system template, missing platform or style plugin, and an unresolved plugin
  symbol; none seeded the profile. A concurrent unwrapped HeidiSQL did not map qt6ct; Quickshell's environment
  and mapped libraries stayed unchanged. The Qt Widgets probe independently read the seeded personal file
  when it explicitly selected qt6ct. Children of the integrated process can inherit its Qt platform-theme
  variable; no session-wide activation or separately spawned HeidiSQL child was observed.
- **Package hygiene:** HeidiSQL `12.22-1.2` and official qt6ct `0.11-10` are intentional. The reference VM had
  no `qt6ct-mirroros`, FPC, Lazarus or Lazarus Qt6 package. With separate maintainer authorization, removed only
  `/run/user/1000/mirroros-heidisql-02-60.7YF8MCsG` and verified its absence and the unchanged intentional package
  state. No profiles, other directories or packages were removed. Focused tests, whitespace checks, local link
  targets, redacted Gitleaks review and generated-output tracking checks passed.
