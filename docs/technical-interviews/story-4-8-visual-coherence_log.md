# Story 4.8 Visual Coherence — Decision Log

## DEC-001
- **Question**: Should plan 01-03 ratify Osaka Jade (`default`) as the sole MVP palette (without adding a multi-theme switcher) and scope the plan to closing palette, icons, cursor, and wallpaper?
- **Context/Nuances**: Inspection of the codebase showed that Osaka Jade (`capabilities/visual/theme/default/`), the native icon theme (`MirrorOS-default` in `capabilities/visual/gtk4/icons/default/` + `desktop/portal` dconf), the neutral SDDM greeter theme (ADR 0014/0021), and the Quickshell wallpaper display/selector (ADR 0020, 6 backgrounds, IPC, libvips thumbnails) are already implemented and working in MirrorOS. Cursor configuration is not yet present anywhere, `docs/mvp-scope.md` still leaves palette and cursor/icons open, and `docs/procedures/desktop-shell.md` still marks wallpaper deployment validation as pending. Omarchy reference (`~/code/omarchy`, commit `2ddeb691a`) uses `adwaita-cursors`, `XCURSOR_SIZE=24` / `HYPRCURSOR_SIZE=24`, and neutral Hyprland groupbar colors matching MirrorOS's current `defaults.lua`.
- **User Response**: Confirmed, explicitly including wallpaper in plan 01-03 since it is already implemented and working in MirrorOS.
- **Decision**: Plan 01-03 closes the complete visual coherence slice of Story 4.8: color palette, icons, cursor, and wallpaper (acknowledging SDDM is already closed and VM-qualified under ADR 0014/0021). Osaka Jade (`default`) is ratified as the sole MVP palette without adding a multi-theme switcher or theming framework. The plan closes the visual rows in `docs/mvp-scope.md`, adds the missing cursor configuration aligned with Omarchy (`2ddeb691a`), resolves remaining palette/icon loose ends, and closes pending wallpaper documentation/validation. Global Story 4.8 closure (FR64 frequent-action freeze, MVP scope coverage check, clean-install first-login verification) stays outside this plan.
- **Status**: Accepted (the "without adding a multi-theme switcher" clause is superseded by DEC-003)

## DEC-002
- **Question**: How should MirrorOS configure the cursor (theme, size and Hyprland cursor behavior) to close the cursor part of Story 4.8 in line with Omarchy?
- **Context/Nuances**: No cursor configuration exists today in any capability (no package, dconf key, `XCURSOR_*`/`HYPRCURSOR_*` variable or Hyprland `cursor` block besides the runtime mirror and zoom handling). Omarchy `2ddeb691a` installs `adwaita-cursors` (`install/omarchy-base.packages`), sets only `XCURSOR_SIZE=24` and `HYPRCURSOR_SIZE=24` (`default/hypr/envs.lua`) and configures `cursor = { hide_on_key_press = true, warp_on_change_workspace = 1, sync_gsettings_theme = false }` (`default/hypr/looknfeel.lua`); its comment explains that syncing with GSettings synchronously D-Bus-activates gvfsd, gvfsd-fuse and dconf-service during Hyprland startup. MirrorOS deviates by also naming the theme explicitly (`XCURSOR_THEME` and the dconf `cursor-theme` key), so the choice does not depend on an implicit system default. The provider's existing `display` helper already records and restores `cursor:no_hardware_cursors` while mirroring; that behavior is unchanged.
- **User Response**: Approved as proposed.
- **Decision**: (1) The Hyprland provider declares `adwaita-cursors` (`extra`) explicitly in `capabilities/desktop/compositor/providers/hyprland/packages`. (2) `defaults.lua` sets `XCURSOR_THEME=Adwaita`, `XCURSOR_SIZE=24` and `HYPRCURSOR_SIZE=24` through `hl.env`, and `capabilities/desktop/portal/00-mirroros-appearance` adds `cursor-theme='Adwaita'` beside `gtk-theme` and `icon-theme` as a system default that user values override. (3) `defaults.lua` adopts Omarchy's `cursor` block: `hide_on_key_press = true`, `warp_on_change_workspace = 1`, `sync_gsettings_theme = false`.
- **Status**: Accepted

## TODO-001
- **Question**: Which cursor facts still need evidence before implementation?
- **Context/Nuances**: During the interview it was stated without verification that the SDDM greeter already inherits the Adwaita cursor. Repository rules require vendor package facts to come from the reference VM or current Arch repositories, never the development host.
- **Update**: The user authorized this development host, itself a MirrorOS installation, as a source for vendor package versions and contents, overriding the repository rule's development-host exclusion for this work. Observed on this host: `adwaita-cursors 51.0-1`, installed as a dependency of `adwaita-icon-theme`; `/usr/share/icons/default/index.theme` contains `Inherits=Adwaita`.
- **Decision**: Implementation records the observed facts above in the governing `sources.md` and still verifies which cursor the SDDM greeter (Hyprland greeter compositor) actually shows. Any greeter change is out of scope unless that verification shows a visible inconsistency, which then returns for review.
- **Status**: Pending

## DEC-003
- **Question**: Does Story 4.8 deliver a theme-switching engine even though only one theme exists?
- **Context/Nuances**: The selection foundation already exists: the per-user `current/theme` link, `resolve-current`, publication under `/usr/share/mirroros/themes/<slug>`, native `MirrorOS-<theme>` GTK and icon entries, `theme.name`, `omarchy-bridge`, `libadwaita-link`, and consumers that follow the link (shell palette and wallpaper, foot, hyprlock, HeidiSQL, Strata/Omasnap). Several documents already state that "Story 4.8 theme selection" changes the link together with `gtk-theme`, `icon-theme`, the theme name and the browser color. What is missing is the switching engine, the equivalent of Omarchy's `omarchy-theme-set`.
- **User Response**: The intent was always to deliver the engine in this story, based on the existing `current` mechanism, so another theme can be created and activated when needed.
- **Decision**: Plan 01-03 includes a theme-switching engine built on the existing `current/theme` link and published-theme catalog. The rest of DEC-001 stands: Osaka Jade (`default`) is the MVP palette, no external theming framework is added, and palette, icons, cursor and wallpaper are in scope. The existing "Story 4.8 theme selection" statements are fulfilled by this engine rather than reworded.
- **Status**: Accepted

## DEC-004
- **Question**: Should a second theme be delivered together with `default`?
- **Context/Nuances**: With one theme the engine never changes anything, so it cannot be proven. A second theme must satisfy the full per-theme contract: `colors.toml`, `shell.toml`, `foot.ini`, `hyprland.lua`, `hyprlock.conf`, `libadwaita.css`, `heidisql.colors`, `chromium.theme`, `neovim.lua`, `theme.name`, `backgrounds/`, GTK3/GTK4 palette files with `MirrorOS-<theme>` entries, and a regenerated `MirrorOS-<theme>` icon theme. The costly part is GTK: `default` retains 211 (GTK3) and 114 (GTK4) exact Osaka/Yaru declaration colors, and Omarchy themes ship palettes, not GTK themes. A light theme would additionally exercise the theme-derived `color-scheme` deferred to Story 4.8 in `desktop/portal/sources.md`.
- **User Response**: Approved delivering another theme with `default` so that everything is proven.
- **Decision**: Plan 01-03 delivers a second published theme alongside `default` to prove the engine end to end. Which theme, whether it is dark or light, and how its GTK colors are derived are open questions for later decisions.
- **Status**: Accepted

## DEC-005
- **Question**: Is the work split across plans?
- **Context/Nuances**: The scope now covers cursor, documentation closure, the switching engine, its user interface and a second theme, which is large for one plan.
- **User Response**: One single plan, with distinct phases inside it.
- **Decision**: All the work stays in plan 01-03, organized into clearly separated internal phases; their order and boundaries are defined as the design is settled.
- **Status**: Accepted

## DEC-006
- **Question**: How does the user switch themes?
- **Context/Nuances**: Omarchy `2ddeb691a` opens a shell picker (grid previews from `preview.<ext>` or the theme's first background) from the menu's Style → Theme entry and from `SUPER + SHIFT + CTRL + SPACE` / `SUPER + CTRL + T` (`default/hypr/bindings/utilities.lua`), with `omarchy-theme-set` doing the work. MirrorOS already has the equivalent for backgrounds: Style → Background in `menu/MirrorMenu.js`, `style.background` on `SUPER + CTRL + SPACE` in `shell-bindings.lua`, and `WallpaperPicker.qml`. Neither `SUPER + CTRL + SHIFT + SPACE` nor `SUPER + CTRL + T` is bound in MirrorOS. Theme switching is occasional, like power-profile switching, which was not made a frequent action.
- **User Response**: Approved as proposed.
- **Decision**: An owned `theme-set <slug>` command is the single implementation of a switch; every interface only invokes it, so it is testable without the shell. The shell gains a theme picker following the `WallpaperPicker.qml` pattern: a grid previewing each published theme with its `preview.<ext>` when present, otherwise its first background. It is reachable from a Style → Theme entry next to Style → Background in `MirrorMenu.js` and from `SUPER + CTRL + SHIFT + SPACE`, registered as `style.theme` in `shell-bindings.lua` and shown in the shortcut help. `SUPER + CTRL + T` stays unbound. Theme switching is not added to the frequent-action list in `docs/mvp-scope.md`.
- **Status**: Accepted

## DEC-007
- **Question**: What does `theme-set` do for each theme consumer?
- **Context/Nuances**: Today the shell resolves the theme only at startup (`Commons/Color.qml` runs `resolve-current` once), and `current/background` would keep pointing at the previous theme's image. Omarchy `omarchy-theme-set` reloads Hyprland, retints running foot terminals by writing OSC sequences to their ptys (`omarchy-theme-set-foot`), sets `gtk-theme`, `icon-theme` and `color-scheme` from the theme mode (`omarchy-theme-set-gnome`), remembers a background per theme, and reports failed consumer commands without failing the switch. The existing dconf contract says a user `gtk-theme`/`icon-theme` value takes precedence.
- **User Response**: Approved, except that running foot terminals are not retinted: only new terminals take the new theme.
- **Decision**: `theme-set <slug>` validates the slug as a published theme (same rule as the resolver), takes a lock against concurrent switches and atomically replaces `current/theme`; `theme.name`, `omarchy-bridge` and `libadwaita-link` follow the link. It sets `gtk-theme` and `icon-theme` to `MirrorOS-<slug>` and `color-scheme` from the `mode` in `colors.toml` through `gsettings`, but only when the key is unset or already a MirrorOS value; a personal value is preserved and reported. It runs `hyprctl reload` so `theme-runtime.lua` applies the new borders. A new shell IPC `theme refresh` re-runs the resolver and reloads the palette and `shell.toml` live. The background follows Omarchy: the background used with each theme is remembered, and the remembered one, otherwise the new theme's first background, is applied through the existing `wallpaper-set`/IPC path. Foot is not retinted: new terminals pick up the theme through the existing `current/theme` include. hyprlock, HeidiSQL, Strata and libadwaita applications take it at their next lock or launch, documented without forced restarts. SDDM and Plymouth stay neutral (ADR 0021). Chrome is decided separately. A failed consumer step does not roll the switch back; it is reported by name and the command exits non-zero.
- **Status**: Accepted

## DEC-008
- **Question**: How does a theme switch apply Chrome's theme color, which is a root-owned system policy?
- **Context/Nuances**: `/usr/share/mirroros/browser/browser-theme-color --user <login>` runs as root, validates the product theme's `chromium.theme` and atomically replaces `/etc/opt/chrome/policies/managed/color.json`; `docs/procedures/browser.md` defers to Story 4.8 a "separately reviewed sudo or pkexec integration", deriving the login from `SUDO_USER` (or `PKEXEC_UID`), and ships no authorization grant. Omarchy uses `sudo` when it has a TTY or passwordless sudo, otherwise `pkexec`. No MirrorOS session helper elevates today; the VPN pattern opens an interactive Foot terminal for user input but never elevates. The theme switch itself is per-user and unprivileged; only the Chrome policy needs root, and as a system policy the last applied color applies across users. The installed user is in `wheel` with `%wheel ALL=(ALL:ALL) ALL` (`install/plan/policy.json`).
- **User Response**: Approved running it through the terminal, as the VPN opens Foot; confirmed that a user without sudo can still switch themes.
- **Decision**: When Chrome is installed and the theme's color differs, `theme-set` runs `sudo /usr/share/mirroros/browser/browser-theme-color --user …` in its own terminal when it has a TTY, or in an interactive `uwsm app -- foot -e …` terminal when invoked from the shell picker; the login comes from `SUDO_USER`. A cancelled prompt, a user without sudo, or a failed helper leaves the theme switch valid and is reported as a non-fatal failed consumer step (DEC-007): Chrome keeps its previous color. No polkit action, `sudoers` rule or other authorization grant is shipped. This fulfills the reviewed sudo integration deferred in `browser.md` within existing privilege boundaries, so no ADR is required.
- **Status**: Accepted

## DEC-009
- **Question**: Which second theme ships with `default`?
- **Context/Nuances**: Omarchy themes in `~/code/omarchy/themes` (MIT) ship `colors.toml`, `preview.png` and `neovim.lua`, some also `hyprland.lua` or `chromium.theme`, and none ships backgrounds in the repository. Omarchy's `neovim.lua` is a colorscheme plugin spec, unlike MirrorOS's owned highlight code, so in practice only `colors.toml` is adapted (as for Osaka Jade) and the other contract files are MirrorOS-owned and derived from that palette. A theme far from jade makes any consumer that fails to switch obvious. A dark theme keeps engine validation separate from light-mode support.
- **User Response**: Approved `tokyo-night`.
- **Decision**: The second published theme is Tokyo Night, adapted from Omarchy `2ddeb691a` `themes/tokyo-night/colors.toml` with retained MIT notice, published under the `tokyo-night` directory slug. It is dark. Its other contract files are MirrorOS-owned and derived from its palette. Background sourcing and GTK color derivation are decided separately.
- **Status**: Accepted

## TODO-002
- **Question**: When is light-theme support delivered?
- **Context/Nuances**: The engine already sets `color-scheme` from the theme `mode` (DEC-007), but no light theme is delivered, so light libadwaita values, light `heidisql.colors` and the light `color-scheme` path are not exercised.
- **Decision**: Light-theme support is later work outside plan 01-03; the plan documents that only dark themes are exercised.
- **Status**: Pending

## DEC-010
- **Question**: Where do the `tokyo-night` backgrounds come from?
- **Context/Nuances**: Omarchy's repository ships no theme backgrounds; its packaged backgrounds have undocumented provenance and rights, and for a theme without backgrounds Omarchy draws its logo in the accent color on the background color. MirrorOS `default/backgrounds/` carries a provenance table (SHA-256, size, origin), including `2-mirroros-jade.png`, composed from the shared symbol with ImageMagick and documented in `capabilities/visual/theme/sources.md`. ADR 0020 requires rights review before publishing assets.
- **User Response**: Approved as proposed.
- **Decision**: `tokyo-night` ships at least one MirrorOS-composed background made with the `2-mirroros-jade.png` method in Tokyo Night colors (shared symbol in the accent over the palette background with a subtle glow), recorded with SHA-256, size, origin and method in the theme `sources.md`. The maintainer may add self-provided images with recorded provenance; they do not block the plan. Omarchy's packaged backgrounds are excluded. The first background serves as the picker preview, so no separate `preview.png` is required.
- **Status**: Accepted

## DEC-011
- **Question**: How are the GTK3/GTK4 palette files of a new theme such as `tokyo-night` derived?
- **Context/Nuances**: `default/gtk-4.0.css` retains 114 Osaka/Yaru tokens (59 hex, only 9 of them palette colors; 53 `rgba`; 2 named) and `default/gtk-3.0.css` 211 (110 hex, 10 in the palette; 98 `rgba`; 3 named). Most are intermediate Osaka shades and alpha variants, so palette substitution is not enough. The rest of the per-theme contract (`libadwaita.css`, `heidisql.colors`, `foot.ini`, `hyprlock.conf`, `chromium.theme`, icons through the existing generator) derives directly from palette roles. Alternatives considered: hand-written per-theme values (not reusable, error-prone), an automatic hue transform (opaque), or only the 15 semantic aliases over Adwaita dark for non-default themes (inconsistent GTK look and entry structure).
- **User Response**: Approved as proposed.
- **Decision**: A reviewed token-to-role table maps each GTK4 and GTK3 token once to an expression over palette roles: a role, a mix of two roles with a ratio, or a role with alpha. A development generator, like the existing icon generator, produces each theme's `gtk-4.0.css` and `gtk-3.0.css` from its `colors.toml`. `default` keeps its literal values, preserving the byte-for-byte Osaka reconstruction and its attribution. A test checks that the table applied to the Osaka palette approximates the retained literals within a tolerance, validating the mapping. The table is proposed semi-automatically (nearest role or role mix for each Osaka value) and reviewed by the maintainer; it is the contract for any future theme.
- **Status**: Accepted

## DEC-012
- **Question**: What does closing the wallpaper capability mean in plan 01-03?
- **Context/Nuances**: `docs/procedures/desktop-shell.md` still titles its section "Wallpaper interface (deployment validation pending)" and says the source is not permanently deployed or visually qualified, although configure delivers it and it is in daily use. Recorded evidence: an attended single-output smoke test on the reference VM (chord, menu and double-click access, selection and cancellation, persistence across shell restart and one VM reboot, IPC) and real libvips decoding. Still open under ADR 0020: multi-output lifecycle and hotplug, blocked because the VM has no second output, although `docs/procedures/hardware.md` records external-monitor tests on the T14s for the display panel. Parts of the procedure still describe Nautilus where Strata is now the file manager.
- **User Response**: Approved as proposed.
- **Decision**: (1) Update the documentation: drop "deployment validation pending" from the title, describe the delivered state, replace stale Nautilus statements with Strata where they describe current behavior, and keep the historical evidence unchanged. (2) Plan verification includes an attended multi-output check on the laptop with an external monitor: connect and disconnect, `open` on the focused output, and the correct background on each output. If no external monitor is available when the plan runs, the check is recorded as pending target-laptop availability, which Story 4.8 allows, without blocking closure. (3) The background change on a theme switch (DEC-007) is validated as part of the engine test.
- **Status**: Accepted

## DEC-013
- **Question**: How is theme switching reconciled with accepted ADRs and the frozen MVP scope?
- **Context/Nuances**: ADR 0012 bounds the owned shell to the bar, launcher, notifications, OSD and session menu, amended only by ADR 0020 (wallpaper), ADR 0025 (panels) and ADR 0030 (polkit agent). ADR 0020 explicitly states that "a theme manager, theme-switching gestures" are outside its proposal, and the `docs/mvp-scope.md` wallpaper row says "no separate wallpaper daemon or theme manager". Adding a capability to `docs/mvp-scope.md` is a scope change. PRD NFR49 requires no additional theming framework. Accepted ADRs are normative and are never rewritten; changing an explicit exclusion needs a successor or amending ADR. The maintainer considers this product evolution rather than an architecture change: no new language, daemon, framework or privilege grant is introduced, and the existing `current/theme` mechanism is reused.
- **User Response**: Approved, noting that it is product evolution, not an architecture change.
- **Decision**: The first phase of plan 01-03 drafts ADR 0046 "Theme switching", framed as bounded product evolution. It amends ADR 0012 with a bounded shell theme picker, lifts ADR 0020's theme-switching exclusion for this capability only, defines `theme-set` and its limits (only themes published by configure; no user-installed themes and no theme code execution beyond the existing trusted-path rules), justifies NFR49, and records the terminal `sudo` path for Chrome (DEC-008). The maintainer accepts it before the engine and picker are implemented. `docs/mvp-scope.md` gains a "Theme selection" row under Visual as a scope change citing Story 4.8 and ADR 0046. DEC-003, DEC-006, DEC-007 and DEC-008 are implemented under that ADR. Cursor, icons, wallpaper closure and documentation work do not depend on it.
- **Status**: Accepted

## DEC-014
- **Question**: How do the visual rows of `docs/mvp-scope.md` close, and what palette loose ends remain?
- **Context/Nuances**: The palette and cursor/icons rows still read "open — selected by Story 4.8". The Hyprland group bar uses neutral literals (`rgb(ffffff)`, `rgba(ffffff90)`, `rgba(00000040)`, `rgba(00000020)`) identical to Omarchy `2ddeb691a` `default/hypr/looknfeel.lua`. `capabilities/desktop/portal/sources.md` states that `portal-check` does not yet check the Settings `gtk-theme` and `icon-theme` answers, which the engine now changes.
- **User Response**: Approved as proposed.
- **Decision**: As a reviewed update, "Coherent color palette across components" names the published MirrorOS themes (`visual/theme`), Osaka Jade `default` and Tokyo Night, with its consumers (shell, foot, Hyprland, hyprlock, GTK3/GTK4 `MirrorOS-<theme>` entries, libadwaita under ADR 0034, HeidiSQL under ADR 0038, Chrome, Strata/Omasnap), neutral SDDM and Plymouth (ADR 0021) and dark themes only. "Cursor and icons" names the Adwaita cursor (`adwaita-cursors`, size 24) and the native `MirrorOS-<theme>` icon theme over Adwaita, as dconf defaults that user values override. The new "Theme selection" row (owned `theme-set` and shell picker, published themes only, Story 4.8, ADR 0046) is the DEC-013 scope change. The wallpaper row keeps its provider and only gains the multi-output qualification status (DEC-012). The Hyprland group bar colors stay unchanged, matching Omarchy, so `theme-validation.lua` is not extended. `portal-check` is extended to check the Settings `gtk-theme`, `icon-theme` and `cursor-theme` answers.
- **Status**: Accepted

## TODO-003
- **Question**: What does `portal-check` expect for `gtk-theme`, `icon-theme` and `cursor-theme` once themes are switchable?
- **Context/Nuances**: The expected GTK and icon values depend on the selected theme, and DEC-007 preserves personal values.
- **Decision**: To be settled before or during plan drafting: whether the expected value follows the selected theme and whether a personal value is a failure or a notice.
- **Status**: Resolved by DEC-015

## DEC-015
- **Question**: What does `portal-check` expect for `gtk-theme`, `icon-theme`, `cursor-theme` and `color-scheme` with switchable themes? (resolves TODO-003)
- **Context/Nuances**: `portal-check` currently requires the Settings `color-scheme` answer `1` and reports user-level preference files as notices on stdout. DEC-007 preserves personal values by design.
- **User Response**: Approved as proposed.
- **Decision**: `gtk-theme` and `icon-theme` are expected to be `MirrorOS-<selected theme slug>`, resolved through the existing resolver; a `MirrorOS-*` value naming another theme is a failure (selection and GTK out of sync), and a personal non-MirrorOS value is a notice. `cursor-theme` is expected to be `Adwaita`, with a personal value as a notice. `color-scheme` is expected to match the selected theme's `mode` (today dark, `1`), and a personal value becomes a notice instead of a failure.
- **Status**: Accepted

## DEC-016
- **Question**: What are the internal phases of plan 01-03 and how is it verified?
- **Context/Nuances**: DEC-005 keeps one plan with separate phases. DEC-013 gates the engine and picker on ADR 0046 acceptance; cursor, wallpaper closure, GTK generation and the Tokyo Night theme do not depend on it.
- **User Response**: Approved as proposed.
- **Decision**: Phases, in order: (1) cursor (DEC-002, TODO-001); (2) wallpaper documentation closure (DEC-012); (3) ADR 0046 with an acceptance gate before phases 6 and 7 (DEC-013); (4) generated GTK palettes (DEC-011); (5) Tokyo Night theme with its GTK entries, `MirrorOS-tokyo-night` icons and composed background, published by configure while `default` stays selected (DEC-009, DEC-010); (6) `theme-set` engine with the shell `theme refresh` IPC, remembered per-theme background and Chrome through terminal `sudo` (DEC-007, DEC-008); (7) shell picker, Style → Theme entry and `style.theme` binding in the shortcut help (DEC-006); (8) closure: `docs/mvp-scope.md` rows, `portal-check`, procedures and `sources.md` (DEC-014, DEC-015). Verification: host contract tests per phase under `tests/capabilities/` (GTK generator and tolerance, complete `tokyo-night` contract, `theme-set` validation, lock, personal-value preservation and exit codes, `portal-check`, binding registry, `qmllint` of changed QML); on the reference VM, configure on the running system followed by an unchanged rerun, then an attended `default` ↔ `tokyo-night` switch checking every consumer in the DEC-007 table (GTK, icons, Hyprland, shell, background, new foot, hyprlock, Chrome with `sudo` and with cancellation, unchanged SDDM and Plymouth); and the laptop multi-output check, or its pending record (DEC-012).
- **Status**: Accepted
