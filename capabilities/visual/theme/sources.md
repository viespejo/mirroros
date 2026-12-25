# Published theme sources

The initial palette in `default/colors.toml` adapts Osaka Jade from
[Omarchy](https://github.com/omacom/omarchy/blob/237f1b4071a0bff2296c6d740ba2b9fd695ebfa0/themes/osaka-jade/colors.toml)
`v4.0.6`, commit `237f1b4071a0bff2296c6d740ba2b9fd695ebfa0`. It retains the
reference keys and values with an added provenance comment. Omarchy's MIT license
and copyright notice are retained in `default/LICENSE.omarchy`.

The reference VM reported `omarchy 4.0.6-1`. A text comparison of its installed
palette and the fetched source showed only an extra trailing blank line in the
fetched copy. This does not establish the package's build commit or byte identity.

The second palette, `tokyo-night/colors.toml`, adapts [Omarchy's Tokyo Night palette](https://github.com/omacom/omarchy/blob/2ddeb691a80461c233759516d9ae3ecc971b6d36/themes/tokyo-night/colors.toml)
(DEC-009), with the MIT notice retained in `tokyo-night/LICENSE.omarchy`. It omits `splash_*` because
MirrorOS keeps the splash neutral. It changes `accent` from `#7aa2f7` to `#5b7ec4`, `dark_foreground`
from `#565f89` to `#979fba`, and `cyan` from `#449dab` to `#5eabb7` to meet the icon generator's background
and selected-row contrast thresholds while preserving readable text over the accent in HeidiSQL.
The rest of the theme is MirrorOS-owned. It uses the same consumer roles as Osaka Jade where those roles
are shared. The inactive border uses `muted`, the Neovim cursor line blends 30% `lighter_background` into
`background`, and HeidiSQL uses `selection` for normal buttons and `lighter_background`/`dark_foreground`
for disabled buttons. Both published themes are dark.

The `apply` step checks the catalog contract and destination conflicts before publishing any theme in
running and target contexts. The isolated `install-theme` publisher stages and checks each theme tree,
including its license. `prepare-current` continues to select `default` for a new user selection. Shared GTK3
and GTK4 resources have separate owners at
[`../gtk3/`](../gtk3/sources.md) and [`../gtk4/`](../gtk4/sources.md), outside the selectable-theme catalog. The shell reads five validated colors from the published palette and the
MirrorOS-owned `default/shell.toml` surface settings; their values correspond to the reviewed Omarchy reference,
but the file is not copied from it. Personal surface settings are optional and take precedence per valid key.
Foot and the
Hyprland provider use separately reviewed native values, with tests checking their consistency with the palette.
The MirrorOS-owned `default/hyprland.lua` returns the same two border values. The provider resolves the selected
theme's product path through the resolver, loads text in an empty global environment and validates both border strings before applying
them, with provider literals as fallback. The user-controlled selection link is not itself a trust authority. Validating
returned data does not make executing untrusted Lua safe, and the empty environment is not a resource sandbox.
Isolated config verification and the attended Hyprland border switch passed. The shared native GTK4 consumer is documented in [GTK4 sources](../gtk4/sources.md). `default/neovim.lua` is MirrorOS-owned highlight code, not copied from
Omarchy: it changes only the four tested background roles and preserves the existing highlight attributes;
`CursorLineNr` is left untouched. It is
published but not automatically executed. Integration belongs to the independent Neovim configuration and must
validate the entire trusted product path before loading it; a user-writable theme link is not a trust authority.
It rejects unknown or modified destination trees but does not establish trust in
ancestor directories or protect against concurrent privileged changes. The separate
`check-trusted-path` checks each component below a trusted anchor for owner,
permissions and symlinks; running-system callers must use `/` as the anchor. It
is a point-in-time check, not an atomic open-and-execute operation. The product resolver follows the selection
link only to a direct child of `/usr/share/mirroros/themes/` named as a slug (`[a-z0-9]+(-[a-z0-9]+)*`) whose files
required by the consumer (the palette, plus `hyprland.lua` in its explicit mode) pass
`check-trusted-path`. Any other link, including one to a published helper, warns and selects the default theme,
whose files are then checked the same way. The shell and Hyprland accept only resolver output of that form. Every
theme in that directory is published by configure, so a selection chooses among reviewed themes and cannot
introduce user content; `default` and `tokyo-night` are published. These checks do not
establish file-content integrity or protect against concurrent
privileged modification; the resolver is not a general executable-theme trust guarantee. The configure step checks theme-parent directories before publication; its
configure root and the ancestors above that root remain the caller's
responsibility. These boundaries must be reviewed before executing theme code. No compatibility with arbitrary
Omarchy themes is claimed. The theme's backgrounds are described below; opacity and application-specific
presentation remain separate decisions.

## Native GTK3/GTK4 palettes and consumers

`default/gtk-4.0.css` supplies the palette-specific native GTK colors and GTK aliases. Tests tie its roles to
`colors.toml`; the additional reviewed disabled-text color is `#7e8467`. The `mirroros_osaka_NNN` definitions
retain 114 exact declaration colors from the selected Osaka Jade GTK4 theme, derived from Ubuntu Yaru. Their
stable first-use order allows tests to reconstruct the pinned upstream stylesheet byte for byte. These values
retain upstream's GPL-3.0 / CC BY-SA attribution rather than becoming original MirrorOS or MIT-only material.
The detailed revision, modifications, asset inventory and retained notices are recorded by the implementation
owner. Shared implementation, resources, Osaka/Yaru and Strata attribution and validation belong to
[visual/gtk4](../gtk4/sources.md), with delivery and
session-integration limits in the [GTK4 procedure](../../../docs/procedures/gtk4-theme.md).

`default/gtk-3.0.css` similarly retains 211 exact declaration colors as independent
`mirroros_osaka_gtk3_NNN` tokens from the same Osaka revision's GTK3 stylesheet. It does not change GTK4's tokens
or the shared `colors.toml` palette. Its implementation, 126 unchanged widget assets, upstream reconstruction
hash and retained Yaru/Osaka and Strata notices belong to [visual/gtk3](../gtk3/sources.md). The
[GTK3 procedure](../../../docs/procedures/gtk3-theme.md) records its validation and limits.

For themes other than `default`, the maintainer-reviewed [token-to-role table](gtk-sources/token-roles.json)
(Story 4.8, DEC-011) maps those same tokens in first-use order. The proposal compared the retained values
against the Osaka palette's roles and integer-percent two-role mixes, minimizing the largest RGB channel
error. Translucent tokens keep their original alpha and use one role, including neutral black or white for
shadows and highlights. Six translucent destructive-action tokens use red instead of the numerically closer
brown so the destructive state follows the theme's error hue.

Run `node capabilities/visual/theme/gtk-sources/generate.mjs <theme>` during development to write both palettes
from that theme's `colors.toml`. Configure publishes the checked-in output without running the generator.
The test bounds the Osaka approximation to 61 per sRGB channel (0–255), or 102 for the six intentional red
overrides, with exact alpha. These bounds apply to the generated approximation only. The literal `default`
palettes and the upstream reconstruction hashes remain byte-for-byte unchanged.

GTK cannot follow the per-user `current/theme` link from a system stylesheet, so each published theme has a system
native GTK entry named `MirrorOS-<theme directory>` under `/usr/share/themes`, published
by `visual/gtk4` and `visual/gtk3` and importing that theme's `gtk-4.0.css` or `gtk-3.0.css`. The GTK theme name is
derived from the directory, not from `theme.name`, so the link, the resolver and GTK share one identifier. The
session default is the `gtk-theme` dconf value owned by [desktop/portal](../../desktop/portal/sources.md). The
native icon theme `/usr/share/icons/MirrorOS-<theme directory>`, published by `visual/gtk4`, follows the same rule and
is selected by the `icon-theme` dconf value. Every future theme must publish both GTK palette files and gain
matching entries and an icon theme. The session command coordinates the link with `gtk-theme` and `icon-theme`.

## Session switching

Configure installs the MirrorOS-owned `/usr/share/mirroros/themes/theme-set` (0755), governed by
[ADR 0046](../../../docs/adr/0046-theme-switching.md) and DEC-007/DEC-008. Omarchy's `bin/omarchy-theme-set`
and `bin/omarchy-theme-set-browser-policy` at `2ddeb691a` are behavioral references; no code is copied.
The command checks the published manifest and theme inputs with the existing trusted-path checker, takes a
non-blocking per-session lock, and atomically renames a staged link over `current/theme`. Configure initializes a missing selection to
`default` and preserves an existing selection whose slug is in the verified catalog. The command saves the previous
background as a link under `$XDG_STATE_HOME/mirroros/theme-backgrounds/`, keyed by catalog slug. The selected
theme uses that saved background if it still exists, or its first published image in byte order.

The command reads explicit values from MirrorOS's dconf user database before applying the native GSettings
keys. `MirrorOS-*` GTK/icon selections can be updated; personal settings are reported and left alone. All
published themes are dark. After replacing the theme link, it reloads Hyprland, asks the shell to refresh,
signals the user's running btop windows,
and writes the background through the shared wallpaper helper before requesting display. Shell IPC acknowledges
requests asynchronously. Failed steps are named and reported without rolling back the link. A new Foot uses
the selected theme; open Foot terminals are not retinted and other launch-time consumers are not restarted.
Chrome failure or cancellation also sends a persistent notice through the shared MirrorOS notification sender.

Story 4.8 reference VM: both running-system configure candidates passed and reran with all 42 steps unchanged.
The initial candidate `b94d7aa3` retained `default`; the corrected candidate `f18243cc` preserved the already active
`tokyo-night`. The maintainer verified the theme switch and restored background, and confirmed that dismissing or
cancelling the Chrome policy step did not revert the desktop. `portal-check` passed with both theme names, and
`theme-set nope` rejected the unknown published slug without switching. The independent Neovim configuration
adopted the resolver in commit `33e5338`; the reference VM confirmed Tokyo Night backgrounds in a new editor.

## Theme name

The MirrorOS-owned `default/theme.name` names the theme in one slug line (`osaka-jade`, the slug of the Omarchy
reference palette). `install-theme` rejects a source tree without a valid name and publishes it inside the manifest,
so it is checked like the rest of the tree. Its first consumer is Strata's theme bridge
([desktop/files sources](../../desktop/files/sources.md)), which links `omarchy/current/theme.name` to the name in
the selected theme; Story 4.8 theme selection changes the theme and its name together. Every future theme must
publish this file.

## Chromium color

Every future theme must also publish `chromium.theme`: one line of decimal `R,G,B` components (0–255).
`default/chromium.theme` tracks the palette's background. The [browser capability](../../desktop/browser/sources.md)
validates the published theme path and converts the color to a Chrome platform policy; the Story 4.8 invocation
contract is in the [browser procedure](../../../docs/procedures/browser.md#policy-theme-and-password-storage).

## Shared theme bridge

`omarchy-bridge` is MirrorOS-owned code extracted from `desktop/files/prepare-strata` by screenshot plan 02-40
(DEC-010), preserving the existing initialize-only bridge algorithm. Consumers invoke the reviewed source through
`cfg_user_script` with `apply|check --session|--default`; no installed helper or shared-helper change is needed.
`desktop/files` invokes it independently of `prepare-strata`, which retains only first-launch offer suppression.
Each consumer must ensure and check the bridge rather than rely on another application being configured.

The fixed upstream lookup home is `~/.local/state/omarchy`: its only entries are `current/theme` linking to
`<MirrorOS state>/mirroros/current/theme` and `current/theme.name` linking to that theme's `theme.name`.
Session state/configuration homes come from the target user's manager environment; target configuration uses
the XDG defaults, never the administrator's environment. Relative homes are rejected. An absent bridge is staged
beside its destination and atomically published; an identical bridge is unchanged. Any conflicting file,
directory, symlink or extra entry is preserved and reported with exit 4. `check` does not create state.
Bridge tests cover the shared contract; the Strata theme contract continues to pin its upstream paths and keys.

## Lock colors

The MirrorOS-owned `default/hyprlock.conf` defines only five hyprlock color variables for the lock screen
([ADR 0021](../../../docs/adr/0021-neutral-greeter-and-themed-lock.md)): `$background`, `$field` (the background at
80%), `$foreground`, `$accent` and `$failure` (the palette's `red`). It is not copied from Omarchy's theme files; a
test checks it against `colors.toml`. The managed lock configuration sources it through the `current/theme` link,
like Foot, after its own neutral fallbacks; it is data for hyprlock, not executable Lua, so no trusted-path
resolution is involved. Every future theme must publish this file.

## Libadwaita colors

The MirrorOS-owned `default/libadwaita.css` is one `:root` block that redeclares only libadwaita's documented color
variables ([ADR 0034](../../../docs/adr/0034-libadwaita-palette-stylesheet.md)): window, view, header bar, sidebar,
secondary sidebar, card, dialog, popover, thumbnail, overview and active-toggle pairs, the header bar border and
backdrops, and the accent, destructive, error, success and warning colors. Each value carries a comment naming its
`mirroros_*` role in `gtk-4.0.css`, and a test checks the exact variable set and every value against that role. It
contains no widget selectors, fonts, sizes or opacities and is not copied from libadwaita or Omarchy.

`libadwaita-link` is MirrorOS-owned code following `omarchy-bridge`'s interface and home resolution; `visual/gtk4`
invokes it through `cfg_user_script` with `apply|check --session|--default`. It links
`<config>/gtk-4.0/gtk.css` to `<state>/mirroros/current/theme/libadwaita.css` only while that path is absent. Unlike
the bridge, any existing path there is the user's stylesheet: it is preserved and reported, never a conflict.
Every future theme must publish this file, with light values for a light theme.

## HeidiSQL Qt6 palette

Each published theme provides `heidisql.colors` in qt6ct's three-group, 22-role format. The existing theme manifest
publishes it beside `colors.toml`. The MirrorOS-owned default scheme follows the role mapping and final attended
variant in the [research record](../../../docs/technical-interviews/heidisql-qt6-theme-research.md#task-5-attended-candidate-review)
([ADR 0038](../../../docs/adr/0038-heidisql-qt6-palette.md)). `Window` uses `lighter_background`. The normal button
fill `#2a3d35` matches GTK4; `#303d36` and `#878982` distinguish disabled buttons while preserving contrast. These
are scheme-only values, not new palette keys. The focused palette test checks role provenance and contrast.

## btop colors

Each published theme provides `btop.theme`, MirrorOS-owned data in btop's theme format. Every value is a role of the
theme's `colors.toml`, and a test checks the exact key set and role mapping for all published themes. The key names come
from btop 1.4.8; no upstream theme is copied. Load gradients run from `green` through `bright_yellow` to `red`, because
Osaka Jade's `yellow` is a green. [desktop/monitoring](../../desktop/monitoring/sources.md) links the user's btop theme
to this file through `current/theme`.

`theme-set` sends `SIGUSR2` to the btop processes of the calling user after replacing the link. No running btop is a
success. The reload discards options changed inside btop and not yet saved
([test record](../../desktop/monitoring/sources.md#reload-behaviour)). A btop that receives the signal in the brief moment
before it installs its handler would exit. Every future theme must publish this file.

## Backgrounds

The images in `default/backgrounds/` are the default theme's reviewed backgrounds, displayed and selected by the shell
wallpaper capability ([ADR 0020](../../../docs/adr/0020-wallpaper-selection.md)). They share the theme's jade
palette and style. They are distributed under the project license (GPL-3.0, see [`LICENSE`](../../../LICENSE)) to
the extent that copyright or related rights exist in them; machine-generated output may not be protected. No
third-party image material is knowingly incorporated. The committed PNG files are the authoritative sources: they
are not rebuilt by configure, and their bytes must not be recompressed or edited without a new review. As in
Omarchy's themes, a numeric filename prefix sets the catalog order. The maintainer selected the logo image
`2-mirroros-jade.png` as the initial background. Existing names are retained so saved image paths remain valid;
`prepare-current` selects this explicit default only when no selection exists.

| File | SHA-256 | Size | Origin |
|---|---|---|---|
| `1-phase-space-jade.png` | `f1fde4145b25d4b91196cb87077fa20c1bdc530d6bb0c06ba82e9f5bd12a3494` | 2560×1440, 8-bit RGB | MirrorOS-generated |
| `2-mirroros-jade.png` | `07785f03f617942df63eaec3511f54c0bd420af804191938ba8f12f4a1835745` | 2560×1440, 16-bit RGB | MirrorOS-composed from the shared symbol, approved default |
| `3-emerald-circuit-cathedral.png` | `3e9ac7e4f465e7b6c49202a82748bc5060a423c438ea5e7b33247c96aec9fc42` | 1672×941, 8-bit RGB | Maintainer-generated with ChatGPT |
| `4-emerald-mobius-valley-of-mist.png` | `8640f33c8f893b51183e781ff06d246d52760156d76bf86497afb1d8aa2a8422` | 1672×941, 8-bit RGB | Maintainer-generated with ChatGPT |
| `5-emerald-night-over-seville.png` | `e6902df271830e3af7c00bbc361394c6617dd9f9c842ba54f8c15e739014effc` | 1672×941, 8-bit RGB | Maintainer-generated with ChatGPT |
| `6-emerald-penguin-mountain-at-dusk.png` | `d6f0346b6d6ab42a787b7e98605bf91318e20e81ee9d3dfd3133df399f401b63` | 1672×941, 8-bit RGB | Maintainer-generated with ChatGPT |

### Phase space

`1-phase-space-jade.png` was produced for MirrorOS by a one-off Pillow script (Python 3.13.1, Pillow 11.1.0) that
was recovered and reproduced the file byte for byte. The script is not part of the repository because the
architecture does not admit project-owned Python. Method: a 2560×1440 near-black background with an elliptical
exponential jade glow; 100 trajectories, seed 37, of the unforced damped Duffing system `x' = y`,
`y' = x - x³ - 0.16y`, integrated with RK4 (step 0.025, at most 1350 steps) and drawn as translucent jade lines;
a Gaussian-blurred copy (radius 9) is composited beneath the lines. The description documents the method; it is not
a byte-reproducible specification.

### Minimal symbol

`2-mirroros-jade.png` places the original [`mirroros-symbol.svg`](../branding/mirroros-symbol.svg) in `#79b396` at the
center of a `#111c18` background, over a subtle blurred `#509475` glow. It was composed with ImageMagick 7.1.1-43;
the exact command was not retained. The symbol is MirrorOS material ([branding sources](../branding/sources.md)),
so the image introduces no external material.

### Tokyo Night symbol

The theme's first background serves as its preview. `1-mirroros-tokyo-night.png` uses the same composition
as the Jade symbol image: the original MirrorOS symbol recolored to `accent` (`#5b7ec4`) over `background`
(`#1a1b26`). It was rasterized at 160×160 with librsvg 2.63.5, centered over a copy whose alpha was blurred
(Gaussian σ 68) and scaled to 45% with ImageMagick 7.1.2-38, then exported as 16-bit RGB PNG without metadata.
No Omarchy background, preview image, or other external imagery was used.

| File | SHA-256 | Size | Origin |
|---|---|---|---|
| `tokyo-night/backgrounds/1-mirroros-tokyo-night.png` | `31205f82fa6091fb363210a1d2cacfebbe34b3715b1950ee0006d762366722d2` | 2560×1440, 16-bit RGB | MirrorOS-composed from the shared symbol |

### Emerald images

The maintainer generated the four `*-emerald-*` images in ChatGPT from a text prompt asking for original dark-jade
mathematical scenes in the understated style of Omarchy's Osaka Jade theme, without text, logos or watermarks, and
reports that no reference images were supplied. Only that general style was requested; no Omarchy image or other
work was provided as input. The files were renamed without changing their bytes.

Each file embeds one C2PA manifest (`caBX` chunk, specification 2.2.0) naming claim generator
`OpenAI Media Service API`, software agent `ChatGPT` `gpt-image`, digital source type `trainedAlgorithmicMedia`,
`c2pa.created` actions on 2026-10-29 and a signing chain for `OpenAI OpCo, LLC`; no ingredient assertion is present.
The signatures were not cryptographically validated. The manifest is retained deliberately: any byte change would
invalidate its data-hash binding. OpenAI's [terms of use](https://openai.com/policies/terms-of-use/) assign output
rights to the user to the extent permitted by law, while noting that output may not be unique. Further evidence is
in the [wallpaper research record](../../../docs/technical-interviews/wallpaper-selection-research.md).

### Background delivery

| Item | Location | Owner |
|---|---|---|
| Theme backgrounds | `/usr/share/mirroros/themes/default/backgrounds/*.png` | MirrorOS, inside the theme tree and manifest |
| Personal backgrounds | `~/.config/mirroros/backgrounds/<theme>/` | User; created only on request from the menu |
| Selection | `$XDG_STATE_HOME/mirroros/current/background` (fallback `~/.local/state`) | Link; created by configure only if absent, then written by the shell |

As in Omarchy, backgrounds live inside the theme, and the theme step publishes them with the rest of the tree, so
modified, removed, extra or linked images are reported as conflicts without being overwritten. Like
`omarchy-theme-set`, the step selects the theme's first background, but only when no selection exists; any
existing link or path is left untouched. Configure neither validates image decoding nor reloads a running shell.
