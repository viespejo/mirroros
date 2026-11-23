# ADR 0034: Libadwaita Palette Stylesheet

## Identifier and title

- **Identifier:** `0034`
- **Title:** Libadwaita Palette Stylesheet

## Status

`Accepted`

The maintainer accepted this ADR on 2026-11-23 during plan 02-44 Task 3, after reviewing the laboratory prototype
evidence, as an approved deviation from that plan. No product file implementing it changed before that approval.

## Date

`2026-11-23`

## Context and question

MirrorOS styles native GTK4 and GTK3 applications through the system `gtk-theme` default `MirrorOS-default`
([GTK4 theme procedure](../procedures/gtk4-theme.md)). That procedure delivers no `GTK_THEME`, user dconf, user CSS
or per-application launcher, and [GTK4 sources](../../capabilities/visual/gtk4/sources.md) records that no
libadwaita adaptation is introduced.

Plan 02-44 made Papers (`papers 51.1-1`) the default PDF viewer. Papers uses libadwaita, which ships its own
Adwaita stylesheets, ignores `gtk-theme` and only follows the appearance preferences of the Settings portal. On
`mirroros-ref` Papers therefore rendered in Adwaita dark with the blue accent, including its "Save Changes to a
Copy?" alert dialog, while the rest of the desktop uses the selected palette. Every later libadwaita application
would inherit the same gap.

How can libadwaita applications follow the selected MirrorOS palette without a theming framework, without breaking
libadwaita, and without taking away the user's own GTK customization?

## Constraints and decision criteria

- [Story 4.8](../epics.md) requires the declared palette without an additional theming framework; each maintained
  deviation from upstream defaults needs daily value or negligible maintenance cost.
- [ADR 0021](0021-neutral-greeter-and-themed-lock.md): user surfaces follow the selected theme through the
  `current/theme` link.
- Use only interfaces libadwaita documents as overridable; do not restyle widgets or replace its stylesheet.
- A user's own GTK4 CSS keeps precedence; configure never overwrites unmarked user files
  ([configure procedure](../procedures/configure.md)).
- Native GTK4 and GTK3 applications already styled by `MirrorOS-default` must not change.
- No daemon, hot reload, forced restart, new privilege, `GTK_THEME` or per-application launcher.

## Alternatives considered

1. **Document the gap.** No cost, but every libadwaita application stays visibly foreign to the desktop.
2. **System accent color** (`org.gnome.desktop.interface accent-color`). Changes only accent-colored elements, is
   limited to libadwaita's nine fixed accents, and on `mirroros-ref` the Settings portal
   (`xdg-desktop-portal-gtk 1.15.3`) did not expose `org.freedesktop.appearance accent-color` ("Requested setting
   not found"). Insufficient.
3. **Palette stylesheet as GTK4 user CSS (selected).** libadwaita 1.6+ colors its widgets through documented CSS
   variables (`--window-bg-color`, `--accent-bg-color`, `--dialog-bg-color`, …) that may be redeclared in `:root`.
   GTK4 loads `$XDG_CONFIG_HOME/gtk-4.0/gtk.css` at user priority in every GTK4 application. GTK4 has no system-wide
   equivalent of that path.
4. **`GTK_THEME` or a replacement libadwaita stylesheet.** `GTK_THEME` is a debugging tool that breaks libadwaita's
   light, dark and high-contrast switching; a replacement stylesheet would track libadwaita's widget CSS release by
   release. Rejected.
5. **Avoid libadwaita applications** (for example zathura for PDF). Reopens the plan 02-44 viewer decision and does
   not cover later libadwaita applications. Not selected; it may still be chosen per application.

## Evidence

- libadwaita documents its color variables and their redeclaration in `:root`, and states that the GTK3
  compatibility named colors (`@theme_bg_color`, `@accent_bg_color`, …) do not pick up overrides
  ([CSS variables](https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/css-variables.html)). Importing the
  existing `gtk-4.0.css` palette, which uses `@define-color`, is therefore not enough.
- Laboratory prototype on `mirroros-ref`, 2026-11-23 (`libadwaita 1:1.10.0-1`, `gtk4 1:4.24.1-1`, `papers 51.1-1`,
  `pavucontrol` and Strata under `MirrorOS-default`): a stylesheet that redeclared only libadwaita color variables
  from the default theme's `colors.toml` was placed in `/tmp/02-44-adw/gtk-4.0/gtk.css`, and applications were
  launched with `XDG_CONFIG_HOME=/tmp/02-44-adw`; the user's configuration was not changed. Papers, including its
  alert dialog, followed the palette. The maintainer reported the result as satisfactory and no difference in
  `pavucontrol` or Strata. The prototype was temporary and is not product content.
- High contrast, a light theme, theme switching while applications run, and other libadwaita applications were not
  exercised.

## Decision

1. Each published theme provides `libadwaita.css` beside its existing per-theme files. It contains only `:root`
   redeclarations of color variables that libadwaita documents, derived from that theme's palette: window, view,
   header bar, sidebar, secondary sidebar, card, dialog, popover, thumbnail, overview, active toggle, accent,
   destructive, success, warning and error. It contains no widget selectors, fonts, sizes, radii or opacities.
2. Configure makes the selected theme's `libadwaita.css` the user's GTK4 user stylesheet
   (`$XDG_CONFIG_HOME/gtk-4.0/gtk.css`) through the existing user-file mechanisms, resolved through the
   `current/theme` link so that a theme selection changes it together with `gtk-theme`. An existing unmarked file or
   link at that path is user-owned: configure leaves it untouched and reports it. A user who wants personal CSS
   replaces the managed entry, and may `@import` the theme stylesheet.
3. This is a narrow exception to the "no user CSS" rule of the GTK4 theme procedure and to the "no libadwaita
   adaptation" note in GTK4 sources. Native GTK4 and GTK3 theming, the dconf defaults and the portal configuration
   are unchanged. No accepted ADR is superseded.

## Consequences and trade-offs

- libadwaita applications (Papers now) match the palette in window, header bar, dialogs, popovers, cards and
  semantic colors, at the cost of one stylesheet per theme.
- The GTK4 user stylesheet location is shared with the user's own customization; a managed entry occupies it until
  the user replaces it, and then that user's libadwaita applications stop following theme changes.
- User-priority CSS also overrides colors an application sets for itself; an application with intentional custom
  colors may lose them.
- The variables are documented API but have changed across libadwaita releases (CSS variables in 1.6, retinted
  grays in 1.7); each libadwaita update needs a visual check.
- A light theme needs a light stylesheet and the matching `color-scheme`; high contrast may be overridden by the
  palette unless the stylesheet scopes itself.

## Replacement or reversal boundary

Replace this decision if the Settings portal or libadwaita offers a supported system-wide palette or stylesheet
interface, if libadwaita stops honoring user-priority variable overrides, or if the stylesheet must restyle widgets
to stay coherent. Reverse it if it breaks high contrast or application-defined colors in a way that scoping cannot
fix.

## Required validation

Before acceptance:

- Maintainer review of the prototype evidence and of this boundary.

After adoption, in the implementing plan:

- Contract tests: only documented color variables in every `libadwaita.css`, values traceable to the theme palette,
  user-owned path preserved, both configure contexts.
- On the reference VM after a fresh login: Papers and its alert dialog follow the palette; `pavucontrol` and Strata
  are unchanged; an unmarked user `gtk.css` is preserved.
- Record as open, unless exercised: high contrast, theme selection while applications run, a light theme, and other
  libadwaita applications.

## References

- [GTK4 theme procedure](../procedures/gtk4-theme.md) and [GTK4 sources](../../capabilities/visual/gtk4/sources.md)
- [ADR 0021: Neutral Greeter and Themed Lock](0021-neutral-greeter-and-themed-lock.md)
- [Portal sources — default viewers](../../capabilities/desktop/portal/sources.md#default-viewers)
- libadwaita [CSS variables](https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/css-variables.html) and
  [styles and appearance](https://gnome.pages.gitlab.gnome.org/libadwaita/doc/main/styles-and-appearance.html)
- Plan 02-44 Task 3 execution log (prototype on `mirroros-ref`)

## Superseded by

`None`
