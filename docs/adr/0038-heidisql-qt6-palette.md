# ADR 0038: HeidiSQL Qt6 Palette

## Identifier and title

- **Identifier:** `0038`
- **Title:** HeidiSQL Qt6 Palette

## Status

Accepted. Installed-product validation passed on the reference VM through running-system configure.

## Date

2026-12-04

## Context and question

HeidiSQL 12.22 uses Qt6 widgets that do not follow the MirrorOS GTK3 or GTK4 theme. In Automatic mode, HeidiSQL leaves the Qt palette in place and detects light or dark from the `Window` role at startup. It then selects its own editor and grid presets and records its last detected mode. Explicit Light and Dark replace most palette roles with upstream colors but retain `Highlight` and `HighlightedText` from the base palette. Which mechanism should make HeidiSQL's widget chrome follow the selected MirrorOS theme?

## Constraints and decision criteria

Activate the adapter only for HeidiSQL, without redirecting the user's configuration home or changing session defaults. Preserve pre-set user Qt variables, personal Qt configuration and existing HeidiSQL settings. If the adapter or a valid scheme is unavailable, launch stock without adding Qt variables. Keep upstream Automatic, Light and Dark semantics. Theme menus, dialogs, controls and selection without changing SQL editor or grid colors and presets, launcher icons or window decorations. Only the missing font settings named in the decision may be initialized. Check readability, font size, clipping and contrast before adoption.

## Alternatives considered

- **Tier B: Official qt6ct with a static scheme per theme.** Selected with explicit missing-only profile initialization. The lab also proved a read-only patch; delivery rejects maintaining and rebuilding that fork.
- **Tier A: Portal + Fusion.** Needs no new package and supports Automatic dark detection, but uses generic Fusion colors rather than the MirrorOS palette. It is not the fallback.
- **Stock HeidiSQL.** Needs no adapter but leaves Automatic widget chrome independent of the selected MirrorOS theme.
- **Kvantum.** Not prototyped; adds a dependency and another theme surface to maintain.
- **Qt stylesheet.** Not prototyped; adds style-engine and Lazarus widget interactions and depends on command-line arguments reaching Qt.
- **Launch-time generation through `resolve-current`.** Adds runtime work and failure paths where a static scheme is sufficient.
- **Copied palettes.** Can drift from the selected theme; the selected mechanism stores a reference, not a palette copy.

## Evidence

The [research record](../technical-interviews/heidisql-qt6-theme-research.md) records the Automatic theme switch,
stock 9 pt typography, and the initialization path that gave 12 pt without an explicit qt6ct font configuration.
The candidate probe resolved JetBrainsMono Nerd Font (UI) and JetBrainsMono Nerd Font Mono (fixed) at 9 pt and
met the specified palette-role contrast thresholds. The maintainer preferred `lighter_background` for `Window`:
it makes the Automatic filter close glyph locatable at rest without replacing the icon, but the measured glyph
contrast remains low (approximately 1.47:1 in the sampled screenshot). Explicit Light and Dark retain upstream
palette behavior, including the selection pair inherited from the adapter. The original HeidiSQL SQL dialogs worked
with the synthetic fixture; the separate HeidiSQL portal trial did not reach Strata. DEC-018 excludes that trial's
patch and helper from delivery. All of this is lab evidence, not installed-product validation.

## Decision

Adopt Tier B with the official Arch `qt6ct` package and an unmodified HeidiSQL executable. The guarded launcher
checks the plugins, their load-time dependencies, the system template and the selected scheme. It creates
`<config>/qt6ct/qt6ct.conf` only if absent, pointing to the scheme through `current/theme`. An existing personal
file always stays untouched. The only added environment override is `QT_QPA_PLATFORMTHEME=qt6ct`, scoped to
HeidiSQL and inherited by its children. The launcher does not change XDG variables or set extraction-only paths.

Use Fusion and the approved 9 pt UI and fixed families in the shared default. The default scheme uses
`lighter_background` for `Window` and retains the third button variant: `#2a3d35` matches the GTK 4 normal fill,
while `#303d36` and neutral `#878982` distinguish disabled buttons while meeting the required contrast.
These are scheme values, not new `colors.toml` keys. Keep the application-owned SQL dialogs, icon packs and presets.
After the launcher passes its precedence and fallback guards, initialize only missing HeidiSQL editor and grid
font settings: `FontName` and `DataFontName` to JetBrainsMono Nerd Font Mono, and `FontSize` and `DataFontSize`
to 9 pt. Preserve each existing value independently, leave a complete profile unchanged and make repeat launches
idempotent. This is the only approved exception for missing HeidiSQL settings. Do not seed on step-aside or when
an adapter prerequisite fails.

DEC-020 relaxes DEC-004's no-creation target for the missing `qt6ct.conf` only and explicitly allows the shared
file to be read by other qt6ct consumers. Existing settings remain protected:

| Target | Installed evidence |
| --- | --- |
| Preserve pre-set user `QT_*` variables | The installed launcher stepped aside for platform-theme and style overrides with the input environment unchanged. |
| Preserve existing personal Qt configuration | A clean profile received the default once; relaunches and a pre-existing personal file preserved its bytes. |
| Keep upstream mode behavior and preserve existing HeidiSQL settings | The maintainer reviewed all three modes after relaunch. Upstream Light and Dark retain the selection pair, and seeding preserved existing synthetic font values. |
| Launch stock without added `QT_*` if prerequisites fail | Missing or malformed scheme or template, missing plugins and an unresolved plugin symbol triggered stock Wayland fallback without seeding. |
| No session-wide Qt changes | Quickshell's environment and mappings stayed unchanged, and a concurrent unwrapped HeidiSQL did not map qt6ct. A separate Qt probe could read the initialized file when explicitly selecting qt6ct. |

See the [installed evidence](../technical-interviews/heidisql-qt6-theme-research.md#installed-running-system-validation-task-7) for test scope and limitations.

## Consequences and trade-offs

Each published theme provides `heidisql.colors` through the selected `current/theme` link. The database-client
capability owns the [launcher and package contracts](../../capabilities/workflow/database-client/sources.md). Changes apply on relaunch; the integration neither overrides
user preferences nor makes application-owned SQL syntax and grid colors follow all MirrorOS hues. MirrorOS does
not build or patch qt6ct. Review the shared user configuration if future MirrorOS software also uses qt6ct.
Validate the installed path without lab-only `LD_LIBRARY_PATH` or `QT_PLUGIN_PATH`.

## Replacement or reversal boundary

Revisit the proposal if correct typography and readable contrast cannot be achieved without compromising user precedence, HeidiSQL-only scope or stock fallback, or if Qt compatibility makes the adapter impractical to maintain. A change to these constraints requires an explicit decision rather than silently weakening them.

## Required validation

- The maintainer approved the mechanism, typography and missing-only editor/grid scope at the plan 02-60
  delivery checkpoint ([DEC-019](../technical-interviews/heidisql-qt6-theme_log.md#dec-019));
  [DEC-020](../technical-interviews/heidisql-qt6-theme_log.md#dec-020) replaced the patched package and revised the clean-profile contract.
- Before closure, validate the installed launcher and repeat the precedence, fallback and concurrent Qt checks.
  Review all three modes after relaunch, including label fit, keyboard focus, disabled controls and the filter
  close affordance. Confirm standard Qt icon and cursor effects, native Wayland, Spanish, the unchanged launcher
  icon and SQL open/save plus the two-row SQLite smoke with HeidiSQL's own dialogs.
- Record package provenance, focused regressions, build and hygiene checks, and attended installed sign-off in
  the delivery record. Update the architecture only where the delivered mechanism changes it.

## References

- [HeidiSQL Qt6 theme research](../technical-interviews/heidisql-qt6-theme-research.md)
- [HeidiSQL Qt6 theme interview plan](../technical-interviews/heidisql-qt6-theme_plan.md), including DEC-004, DEC-017 and DEC-018
- [ADR 0034: Libadwaita Palette Stylesheet](0034-libadwaita-palette-stylesheet.md), a per-toolkit palette precedent

## Superseded by

None.
