# HeidiSQL Qt6 theme — Consolidated Plan

Origin: TODO-5e20b9c9, an unowned follow-up from the Story 4.6 P11 reference-VM checkpoint. Standalone plan with
no hub; other follow-ups in `tmp/story-4-6-follow-ups-roadmap.md` are out of scope.

## Scope and shape

Plan 02-59 is a discovery and decision plan. It measures how the stock HeidiSQL 12.22 Qt6 build renders under
Hyprland on the reference VM in Automatic, Light and Dark modes, prototypes HeidiSQL-scoped standard Qt6 theming
mechanisms in the laboratory, and ends with an ADR proposal for the selected mechanism or a documented no-go.
It does not change product files; delivery through configure, with contracts, provenance and documentation,
is a separate later plan that consumes the accepted ADR [DEC-001].

## Known upstream behavior

HeidiSQL 12.22 leaves the Qt application palette untouched in Automatic mode and infers dark mode once at startup
from the luminance of the `Window` role; a detected change switches its SQL editor and grid presets and persists
`asCurrentThemeIsDark` in the user's settings. Explicit Light and Dark overwrite most palette roles with fixed
values but keep the base palette's `Highlight` and `HighlightedText`. Theme changes take effect after relaunch,
and the application offers no custom palette. Any adapter therefore acts through the Qt palette/style seen in
Automatic mode, while explicit user choices keep precedence over most roles [DEC-001].

## Candidate mechanisms

The prototype compares two standard Qt6 mechanisms, each scoped to the HeidiSQL process. The minimal tier selects
the `xdgdesktopportal` platform theme with Fusion, as omasnap already does for its own binary: it adds no dependency
and lets HeidiSQL's Automatic mode detect the portal's dark scheme and switch its editor and grid presets, but it
renders Fusion's generic dark palette rather than MirrorOS colors. The palette tier uses `qt6ct` with a color scheme
derived from the selected theme's `colors.toml`, which can carry every Qt role including selection; its discovery
must establish whether qt6ct can be confined to HeidiSQL without redirecting `XDG_CONFIG_HOME` or touching personal
configuration, and a negative answer counts against it [DEC-002].

Kvantum and a launcher-supplied Qt stylesheet are not prototyped. The ADR records them as rejected alternatives:
Kvantum for its new dependency and maintained theme surface, the stylesheet for replacing the style engine,
conflicting with LCL's per-widget colors and depending on LCL forwarding `argv` to `QApplication` [DEC-002].

## Palette source

The qt6ct tier reads a static, per-theme Qt color scheme in qt6ct's native format, referenced through the
`current/theme` selection link, in the same way the lock screen sources `hyprlock.conf` and the browser reads
`chromium.theme`. Because the file is data rather than executable code, it does not need the trusted-path resolver;
a theme change takes effect at HeidiSQL's next launch, and a later test can tie each Qt role to `colors.toml` as the
libadwaita stylesheet test does. Launch-time generation through `resolve-current` and one-time copies into user
configuration were rejected for their runtime failure surface and drift respectively. In the lab the file is
hand-written in a temporary directory, with its Qt role to `colors.toml` key mapping documented; the final name, path
and publication obligation for every theme are left to the ADR and the delivery plan [DEC-003].

## Precedence and fallback targets

The prototype aims to show that the adapter steps aside for the user's own Qt choices: Qt platform-theme or style
variables already set in the session environment are never overridden, and an existing personal qt6ct or other Qt
configuration is never created, edited or replaced. HeidiSQL's Automatic mode follows the adapter palette, while
explicit Light and Dark behave as upstream defines them; the observed result, including upstream's retention of the
adapter's selection colors, is documented, and HeidiSQL's own settings, including its theme mode and editor and grid
presets, are never modified. When the theme's scheme file is missing or invalid, or the adapter itself is absent,
HeidiSQL launches stock without added Qt variables instead of degrading to the portal/Fusion tier, trading a darker
intermediate fallback for one fewer path to test and maintain. Other Qt applications in the session, including the
shell, must remain unchanged [DEC-004].

These rules are evidence targets for the prototype rather than binding product requirements. The ADR records which
of them hold, and the maintainer may relax any of them in the final decision [DEC-004].

## Surfaces

The themed target is HeidiSQL's widget chrome: menus, dialogs, controls, tabs, toolbars, selection and focus, the
disabled state, and any surface painted from Qt's window, base and button roles, such as tree and list backgrounds.
The SQL editor and the data grids keep HeidiSQL's own color presets, which it switches itself when it detects a dark
palette; the prototype measures their contrast and readability under each tier but never seeds or edits them, and
records unreadable results as surfaces that do not follow the theme and as candidate future work [DEC-005, DEC-004].
HeidiSQL's internal icon packs, the shipped launcher icon, window decorations drawn by Hyprland and every other Qt
application are out of scope, the latter apart from non-interference checks [DEC-005].

## Theme-switch verification

Only the `default` theme is published, so the prototype adds a contrasting, lab-only light qt6ct scheme beside the
default one in its temporary directory and switches a temporary link between them. This verifies that the adapter
follows the link, that a change appears only after relaunch, and how HeidiSQL's Automatic detection reacts to a
dark-to-light transition, without publishing a theme or touching `/usr/share/mirroros/themes` [DEC-006].

Because HeidiSQL writes its presets and its last detected mode on startup, every prototype launch runs with a
disposable profile through a temporary home and configuration directory for the test process only, so nothing
reaches the VM user's real settings. That redirect is purely a test harness: the qt6ct tier must not depend on it,
and its HeidiSQL-only scoping is judged as if the profile had the real layout [DEC-006, DEC-002].

## Evidence and outcome

Observations go into a tracked research record, `docs/technical-interviews/heidisql-qt6-theme-research.md`, following
the wallpaper research precedent: observed VM versions of Qt, qt6pas, qt6ct and Hyprland, the effective Qt variables
and platform theme, a tier by mode by surface matrix, the outcome of each precedence and fallback target, and the Qt
role mapping. Only allowlisted observations are recorded, never personal configuration, credentials or database
connection data; screenshots for the attended review stay in the ignored local `evidence/` directory [DEC-007].

If a tier is selected, the plan drafts ADR 0038 with status `Proposed`; its acceptance by the maintainer, who may relax
any precedence target, is what opens the separate delivery plan. A no-go creates no new constraint and therefore no
ADR: the research record states the conclusion and TODO-5e20b9c9 is updated accordingly. The temporary directory,
disposable profile and rootless MariaDB container are removed and their absence verified [DEC-007, DEC-004, DEC-001].

## Obtaining qt6ct in the lab

The reference VM is not modified to host qt6ct. The official Arch package is downloaded into a temporary cache,
extracted inside the lab directory and loaded only by the test process through Qt's plugin path, so the system and
the pacman database stay unchanged and no uninstall or residue check is needed. Because platform-theme plugins use
Qt private API, the `qt6-base` version that qt6ct was built against is compared with the VM's and recorded, and a
mismatch is itself a finding. The experiment also shows whether qt6ct can be confined to the HeidiSQL process without
a global installation. The observed version, repository and BSD-2-Clause license are recorded in the research record,
and real installation is left to the delivery plan should the ADR select this tier [DEC-008, DEC-002, DEC-007].

## Acceptance validation (plan 02-60)

A follow-up plan closes the "before acceptance" validation gate of Proposed ADR 0038 with lab-only work on the
reference VM; product delivery remains a separate later plan [DEC-001].

### Typography

The larger text and clipped labels seen under qt6ct are first diagnosed, with the cause recorded in the research
record; the working hypothesis is that qt6ct falls back to the `QFont()` default when its font settings are absent.
The correction lives in qt6ct's own configuration, not in HeidiSQL's settings: the adapter's theme-independent
`qt6ct.conf` pins the general and fixed fonts to the family and size Qt resolves for stock on the reference VM, so the
per-theme scheme stays colors-only. The criterion is that the Qt Widgets probe resolves the same font under the adapter
as under stock and the attended comparison shows no clipped labels in Preferences or the main window; if the fixed
font does not reach HeidiSQL, that is recorded and left alone. The attended review also shows an informational
variant with the MirrorOS family, JetBrains Mono at the stock point size, so that only the family changes; adopting
it would be an explicit maintainer decision recorded in the ADR [DEC-009, DEC-004].

### Contrast

The low-contrast controls trace mainly to disabled and placeholder text mapped to `muted`. The revision is measured,
not judged by eye alone: WCAG contrast ratios are computed from the scheme values for active text on window, base,
button and tooltip roles, for selected text on the highlight, and for placeholder and disabled text, in the `default`
scheme [DEC-011]. Active text and selection must reach 4.5:1; placeholder and disabled text
must reach 3:1, a project target since WCAG exempts disabled controls. The attended review remains the final gate
[DEC-010].

The mapping is first revised among existing `colors.toml` keys. Only when no key meets a target may the scheme carry
an extra value, treated as theme data with its justification and ratio recorded in the research record; no new
`colors.toml` key is introduced, since that contract belongs to delivery. The computed ratios and the revised mapping
replace the role table in the research record [DEC-010, DEC-003].

### Guarded launch

A direct environment assignment in the desktop entry cannot meet the stock fallback target, as plan 02-59 showed, so a
small Bash wrapper decides before HeidiSQL starts. If the user has already chosen a Qt platform theme or style in the
session environment, the wrapper steps aside entirely and launches HeidiSQL with that environment unchanged, rather
than mixing the user's choice with MirrorOS's. Otherwise it checks that qt6ct is resolvable, that the selected theme's
scheme exists and is structurally valid, and that the adapter's own qt6ct configuration exists; any failure launches
stock with no added variables. Only when every check passes does it select qt6ct for the HeidiSQL process and prepend
the adapter directory to the configuration search path, preserving any existing value and never redirecting the
user's configuration home, so a personal qt6ct configuration still wins untouched [DEC-012, DEC-004].

Variables inherited by programs HeidiSQL launches are observed and documented but not resolved here. In the lab the
wrapper lives in the temporary directory, and the plugin and library paths needed by the extracted package are kept
apart as test scaffolding from what the wrapper would do with an installed package; its final name and path belong to
delivery [DEC-012, DEC-008].

### Desktop integration beyond the palette

The end goal is HeidiSQL fully integrated into MirrorOS, so the validation reaches past colors where the same adapter
allows it. Qt loads a single platform theme: the portal theme that Tier A used reads only the light/dark preference and
contrast and sends file dialogs to the portal, where MirrorOS serves them with Strata, but it cannot carry MirrorOS
colors. qt6ct can delegate its standard dialogs to the portal as well, so the adapter's qt6ct configuration requests
portal dialogs and the lab checks that a HeidiSQL open or save dialog reaches Strata, which depends on HeidiSQL's
Lazarus dialogs honoring the platform theme. The lab also inventories other platform-theme effects against stock, such
as Qt standard icons and the cursor; HeidiSQL's own icon packs and launcher icon stay out of scope [DEC-013, DEC-005].

If portal dialogs work, they are proposed as part of the adapter and ADR 0038 widens from a palette decision to
HeidiSQL Qt6 desktop integration, subject to the maintainer; if not, the finding is documented and a separate TODO
created, without blocking palette acceptance. When the wrapper steps aside, dialogs revert to Qt's own, an accepted
consequence. Tier A stays rejected unless Tier B's typography or contrast proves impossible to correct, as the ADR's
reversal boundary already provides [DEC-013, DEC-012].

### Precedence, fallback and non-interference evidence

Every DEC-004 target is proven on the wrapper's launch path with the disposable profile. User precedence is shown by
pre-setting a platform theme and, separately, a style: HeidiSQL's process environment must equal the input
environment, qt6ct must not be loaded and rendering must follow the user's choice. A simulated personal qt6ct
configuration must win with an unchanged hash, and none may be created where none existed. Upstream mode behavior is
covered by the attended review. The missing scheme, invalid scheme and missing plugin cases must each leave the
environment untouched, qt6ct unloaded and stock font and style in place; in the lab the missing plugin is simulated
by the wrapper failing to resolve the extracted copy, which tests the wrapper's logic rather than an uninstalled
package. Non-interference is shown with the shell running while HeidiSQL starts through the adapter and the Qt Widgets
probe starts concurrently without it: the shell's environment, libraries and appearance stay unchanged and the probe
resolves stock [DEC-014, DEC-004, DEC-012].

Whether an installed package still needs an extra library path is answered statically, from the package file list
and the plugin's dynamic dependencies: a common library on a standard linker path means the lab requirement came from
extraction alone. This is recorded as an inference rather than an installed-package proof [DEC-014, DEC-008].

### Functional smoke

The functional check uses a synthetic SQLite fixture with two rows, queried with the adapter active through the
wrapper. MariaDB stays out: the client/server path was exercised by the original HeidiSQL integration and does not
depend on the Qt platform theme, so no container is created or cleaned up. The same attended session confirms native
Wayland, the Spanish translation chosen in the disposable profile, the unchanged launcher icon and desktop entry, and
the portal file dialog by opening the fixture's SQL file through Strata [DEC-015, DEC-013].

### Outcome

The research record gains a section for this validation, covering the typography cause and fix, the contrast ratios,
the wrapper and precedence matrix, portal dialogs, the platform-theme inventory, the library-path inference and the
smoke; the revised mapping replaces the earlier role table while the rest of the 02-59 record stays as history. ADR
0038 updates its evidence, target table and consequences and splits its required validation into what was
demonstrated and what remains for delivery, without the lab light scheme. If portal dialogs are adopted its title
widens to HeidiSQL Qt6 desktop integration while the file keeps its name so links survive, and the ADR index follows.
The maintainer sets the status, accepting it, leaving it Proposed or rejecting it, and any relaxed target and the
acceptance date are recorded [DEC-016, DEC-011, DEC-013].

Following the ADR 0034 precedent, the architecture document is not changed here; delivery updates it once the
mechanism exists. TODO-5e20b9c9 records the outcome and stays open for delivery if the ADR is accepted, and a separate
TODO is opened if portal dialogs fail. Only the exact lab directory is removed, with explicit authorization, and its
absence and qt6ct's non-installation are verified on the reference VM [DEC-016, DEC-013].

## Revised completion boundary (plan 02-60)

The preceding sections describe the original lab phase. Plan 02-60 now continues through product delivery and
attended verification of the installed integration [DEC-017]. Tasks 1–3 remain reviewed historical work. Resolve
qt6ct's clean-profile write and prove the Strata FileChooser route with a positive control before the next ADR
checkpoint. ADR 0038 remains Proposed; DEC-004 targets are unchanged. The preferred trial uses JetBrainsMono Nerd
Font for UI and Nerd Font Mono for fixed text at 9 pt; editor/grid defaults require explicit scope approval.
Product implementation follows mechanism approval. Neither a lab-only result nor a portal TODO closes the plan.
Deployment and cleanup remain separately authorized operations.

DEC-018 narrows the product gate after the portal investigation: keep the unmodified HeidiSQL package and its own
SQL open/save dialogs. Do not ship the experimental application patch or helper, submit it upstream, or open a
portal TODO. Preserve the negative result and verify the original dialogs in the installed smoke. The plan still
ends with delivered, attended validation of the agreed palette and typography integration.

DEC-019 accepted ADR 0038 and approved the tested missing-only editor/grid font settings. DEC-020 supersedes
its patched dependency: use official Arch qt6ct, create `qt6ct.conf` only when absent, and keep activation scoped
to the HeidiSQL desktop launcher. The personal file remains shared with any other qt6ct consumer. Installed
validation must cover one-time initialization, unchanged existing files, unwrapped Qt behavior, and fallback.
