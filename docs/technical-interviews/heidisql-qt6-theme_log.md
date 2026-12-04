# HeidiSQL Qt6 theme — Decision Log

Source: TODO-5e20b9c9. Standalone plan (no hub). Out of scope: other follow-ups in
`tmp/story-4-6-follow-ups-roadmap.md`.

## DEC-001
- **Question**: Should plan 02-59 cover only discovery, lab prototype and an ADR proposal, leaving product delivery
  to a later plan, or include delivery gated on ADR acceptance?
- **Context/Nuances**: HeidiSQL 12.22 (`platformtheme.pas`, upstream commit `816a8192`) leaves the Qt palette untouched
  in Automatic mode and infers dark mode at startup from the `Window` role luminance, switching its editor/grid
  presets and persisting `asCurrentThemeIsDark`; explicit Light/Dark overwrite ~18 roles with fixed Breeze-like
  values but keep `Highlight`/`HighlightedText`; changes need a relaunch; no custom palette support. No desktop-wide
  Qt6 integration exists in MirrorOS. Arch extra offers `qt6ct 0.11-10` (BSD-2-Clause) and `kvantum 1.1.9-1`
  (GPL-3.0-or-later); `qt6-base 6.12.1-1`. ADR 0034 precedent: a new per-toolkit palette mechanism required an ADR and
  rejected per-application launchers for libadwaita. Any Qt6 mechanism, especially with a new dependency or launcher,
  likely meets ADR criteria.
- **User Response**: Agreed (split).
- **Decision**: Plan 02-59 is limited to reference-VM baseline measurement, a HeidiSQL-scoped lab prototype of
  standard Qt6 mechanisms and an ADR proposal (or a documented no-go). Product delivery (configure, contracts,
  provenance, documentation) belongs to a separate later plan based on the accepted ADR.
- **Status**: Accepted

## DEC-002
- **Question**: Which standard Qt6 mechanisms does the HeidiSQL-scoped lab prototype compare?
- **Context/Nuances**: Candidates: (A) `xdgdesktopportal` platform theme with Fusion, set only in HeidiSQL's process
  (as omasnap does), no new dependency, follows the portal's dark `color-scheme` so HeidiSQL Automatic switches its
  editor/grid presets, but yields Fusion's generic dark palette, not MirrorOS colors; (B) `qt6ct` with a color scheme
  generated from `colors.toml`, full MirrorOS Qt roles including selection, but a new dependency whose configuration
  lives in `$XDG_CONFIG_HOME/qt6ct` (per user, not per app; no per-app config mechanism found in archived upstream
  0.10); (C) Kvantum via `QT_STYLE_OVERRIDE`, new dependency with a larger maintained theme surface; (D) a Qt
  `-stylesheet` passed by a launcher, no dependency but changes the style engine, conflicts with LCL per-widget
  colors and depends on LCL forwarding `argv` to `QApplication`.
- **User Response**: Agreed.
- **Decision**: Prototype A as the minimal tier and B as the MirrorOS-palette candidate. B's discovery must establish
  whether qt6ct can be scoped to HeidiSQL without altering `XDG_CONFIG_HOME` or personal configuration; if not, that
  is recorded as evidence against it. C and D are not prototyped; the ADR records them as rejected alternatives
  (maintenance surface and fragility respectively).
- **Status**: Accepted

## DEC-003
- **Question**: How does the qt6ct tier obtain the selected theme's MirrorOS colors?
- **Context/Nuances**: Options: (1) a static per-theme Qt color scheme file in qt6ct's native format, referenced through
  the `current/theme` link, following the `hyprlock.conf`/`chromium.theme` pattern: data rather than code, so no
  trusted-path resolver is needed, theme changes apply on relaunch, and a test can tie each role to `colors.toml` as
  for `libadwaita.css`; (2) generation at launch from `colors.toml` through `resolve-current`, adding launcher
  translation logic and a per-launch failure surface; (3) a one-time copy into user configuration, which drifts on
  theme change and touches personal configuration.
- **User Response**: Agreed.
- **Decision**: Option 1. In the lab prototype the file is hand-written in a temporary directory with a documented Qt
  role to `colors.toml` key mapping. The final file name, path and the "every future theme must publish this file"
  obligation are settled by the ADR and the delivery plan, not by this plan.
- **Status**: Accepted

## DEC-004
- **Question**: Which precedence and fallback rules must the prototype demonstrate?
- **Context/Nuances**: The TODO requires preserving user preferences and a working stock fallback. Proposed rules:
  (1) user-set `QT_QPA_PLATFORMTHEME` or `QT_STYLE_OVERRIDE` in the session environment are never overridden;
  (2) an existing `$XDG_CONFIG_HOME/qt6ct/qt6ct.conf` or other personal Qt configuration is personal and is never
  created, edited or replaced by the adapter; (3) HeidiSQL Automatic follows the adapter palette, explicit Light/Dark
  are respected as upstream defines them, with the observed effect documented (upstream keeps the base palette's
  `Highlight`/`HighlightedText`), and HeidiSQL settings, including `asThemeMode` and editor/grid presets, are never
  modified; (4) a missing or invalid theme scheme file or a missing adapter launches HeidiSQL stock, with no added
  `QT_*` variables, rather than falling back to the portal/Fusion tier (a darker intermediate fallback was weighed
  against an extra path to test and maintain); (5) other Qt applications in the session, such as the Quickshell
  shell, remain unchanged.
- **User Response**: Agreed, noting that the final decision belongs to the maintainer and validation may be relaxed
  in that decision.
- **Decision**: The prototype validates rules 1–5 as its target. They are evidence targets, not binding product
  requirements: the ADR records which rules hold and the maintainer may relax any of them in the final decision.
- **Status**: Accepted

## DEC-005
- **Question**: Which HeidiSQL surfaces are in scope for the prototype and the ADR?
- **Context/Nuances**: The TODO targets widget chrome first and treats SQL editor/grid colors and other Qt apps as
  separate scope. HeidiSQL switches its own editor/grid presets when it detects a dark palette; seeding them would
  modify HeidiSQL settings, which DEC-004 rule 3 excludes.
- **User Response**: Agreed.
- **Decision**: In scope: menus, dialogs, controls, tabs, toolbars, selection/focus, disabled state and surfaces painted
  from the Qt `Window`, `Base` and `Button` roles (for example tree and list backgrounds). Observed and documented
  only: SQL editor (SynEdit) and grid colors, measured for contrast and readability with each tier but neither seeded
  nor modified; unreadable results are recorded as surfaces that do not follow the theme and as possible future
  work. Out of scope: HeidiSQL internal icon packs, the launcher icon (unchanged), every other Qt application except
  for non-interference checks, and window decorations (drawn by Hyprland).
- **Status**: Accepted

## DEC-006
- **Question**: How does the prototype verify theme switching when only the `default` theme is published?
- **Context/Nuances**: Options: (1) a contrasting lab-only light qt6ct scheme in the temporary directory, switching a
  temporary link between two schemes to verify relaunch-time application and HeidiSQL's Automatic dark-to-light
  detection (preset switch and `asCurrentThemeIsDark` write), without publishing a theme or touching
  `/usr/share/mirroros/themes`; (2) test only `default` and document theme following as untested until Story 4.8.
  HeidiSQL writes its settings on detection, so tests need a disposable profile.
- **User Response**: Agreed.
- **Decision**: Option 1. Every prototype launch uses a disposable HeidiSQL profile (temporary `HOME`/`XDG_CONFIG_HOME`
  for the test process only), so preset and `asCurrentThemeIsDark` writes never reach the VM user's real
  configuration. This redirect is a test-isolation harness only: the qt6ct tier must not depend on it, and its
  HeidiSQL-only scoping (DEC-002) is evaluated as if the profile had the real layout.
- **Status**: Accepted

## DEC-007
- **Question**: Where are prototype evidence and the outcome recorded?
- **Context/Nuances**: Precedent: `docs/technical-interviews/wallpaper-selection-research.md`. `evidence/` is ignored and
  never committed. ADR README: record a prototype outcome as an ADR when it creates a new constraint or validates a
  critical choice; a no-go creates no new constraint. The latest ADR is 0037.
- **User Response**: Agreed.
- **Decision**: A tracked research record `docs/technical-interviews/heidisql-qt6-theme-research.md` holds observed VM
  versions (Qt, qt6pas, qt6ct, Hyprland), effective variables and platform theme, the tier × mode
  (Automatic/Light/Dark) × surface matrix, DEC-004 rule outcomes and the role mapping, limited to allowlisted
  observations (no personal configuration, credentials or MariaDB connection data). Screenshots stay only in the
  ignored local `evidence/` for attended review. If a tier is selected, `docs/adr/0038-…` is drafted as `Proposed`;
  maintainer acceptance (possibly relaxing DEC-004 rules) opens the delivery plan. A no-go creates no ADR: the
  outcome is recorded in the research record and TODO-5e20b9c9 is updated. The temporary directory, disposable
  profile and rootless MariaDB container are removed and their absence verified.
- **Status**: Accepted

## DEC-008
- **Question**: How is qt6ct made available on the reference VM for the qt6ct tier prototype?
- **Context/Nuances**: Options: (1) download the official Arch package into a temporary cache (`pacman -Sw --cachedir`),
  extract it in the lab directory and load it only in the test process through `QT_PLUGIN_PATH`, leaving the system
  and pacman database unchanged; platform-theme plugins use Qt private API, so the `qt6-base` version qt6ct was built
  against must match the VM's; (2) a temporary pacman installation removed with `pacman -Rns`, closer to real delivery
  but modifying the VM, possibly pulling dependencies and requiring cleanup verification.
- **User Response**: Agreed.
- **Decision**: Option 1. The Qt version match is checked and recorded; a mismatch is a finding. The observed qt6ct
  version, source repository and license (BSD-2-Clause) go into the research record. Real installation is deferred to
  the delivery plan if the ADR selects this tier.
- **Status**: Accepted

## DEC-009
- **Question**: (Plan 02-60, ADR 0038 acceptance validation) Where is the widget font fixed under the qt6ct tier, and
  which reference value does it target?
- **Context/Nuances**: Plan 02-59 observed larger widget text and clipped labels under qt6ct; the separate Qt Widgets
  probe measured 9 pt with stock Fusion and 12 pt with the extracted qt6ct plugin. The working hypothesis, to be
  confirmed on the reference VM and in qt6ct 0.11 source, is that qt6ct falls back to the `QFont()` default when its
  `[Fonts]` section is absent. MirrorOS has no Qt typography policy; GTK typography uses JetBrains Mono but retains
  application widget sizing. HeidiSQL's own font settings are excluded by DEC-004 rule 3.
- **User Response**: Agreed, and also try how it would look with the MirrorOS font.
- **Decision**: Diagnose and record the cause, then set `[Fonts] general` and `fixed` in the adapter's
  theme-independent `qt6ct.conf` (not in the per-theme scheme) to the family and size that Qt resolves for stock on
  the reference VM. Acceptance criterion: the Qt Widgets probe under the adapter resolves the same family and size as
  stock, and the attended comparison shows no clipped labels in Preferences or the main window. If `fixed` does not
  affect HeidiSQL, record that and leave it unchanged. In addition, an informational variant with the MirrorOS family
  (JetBrains Mono at the stock point size, isolating the family change) is shown in the attended review; adopting it
  would be an explicit maintainer decision recorded in the ADR. HeidiSQL font settings are rejected.
- **Status**: Accepted

## DEC-010
- **Question**: How is the Qt role to `colors.toml` mapping revised for readable controls, and how is contrast
  measured?
- **Context/Nuances**: The 02-59 mapping uses `muted` (`#53685B`) for disabled and placeholder text, roughly 3:1 on
  `dark_background` and 2:1 on `lighter_background` buttons, matching the maintainer's low-contrast finding. Active
  text and selection pairs look adequate but were not measured. WCAG exempts disabled controls from contrast
  requirements, but the maintainer flagged them as unreadable.
- **User Response**: Agreed.
- **Decision**: Compute WCAG contrast ratios from the scheme hex values for Text/Base, WindowText/Window,
  ButtonText/Button, HighlightedText/Highlight, ToolTipText/ToolTipBase, PlaceholderText/Base and disabled text on
  Window, Button and Base, for both the `default` scheme and the lab light scheme. Targets: at least 4.5:1 for active
  text and selection, and at least 3:1 for placeholder and disabled text (a project target, not a WCAG requirement).
  The attended review remains the final gate. Remap to existing `colors.toml` keys first; only if no key meets a
  target, use an extra value as theme data inside the scheme, with its justification and ratio recorded in the
  research record. No new `colors.toml` key is added in this plan; that contract belongs to delivery. The computed
  ratios and revised mapping replace the role table in the research record.
- **Status**: Accepted

## DEC-011
- **Question**: Should plan 02-60 derive a lab light scheme (for example from an upstream Omarchy light palette) to
  validate the revised mapping in light mode?
- **Context/Nuances**: MirrorOS publishes a single, dark theme. The 02-59 lab light scheme existed only to prove that
  the adapter follows the selected-theme link on relaunch and that HeidiSQL Automatic detects a dark-to-light change
  (DEC-006); both were demonstrated in 02-59. ADR 0034 left a light theme open until one exists. HeidiSQL explicit
  Light already renders upstream's stock light palette and only retains the scheme's `Highlight`/`HighlightedText`.
- **User Response**: MirrorOS has one dark theme and no light one; light should simply be stock. Agreed with the
  resulting proposal.
- **Decision**: Plan 02-60 validates only the `default` scheme, in HeidiSQL Automatic, Light and Dark. No lab light
  scheme is created and the relaunch switch is not repeated; it stands as demonstrated by 02-59. A light theme is
  recorded as open until MirrorOS publishes one (ADR 0034 precedent); the delivery contract then requires light
  values for that theme's scheme. In explicit Light, the retained `default` selection colors are checked for
  readability on upstream's light surfaces (computed `HighlightedText`/`Highlight` ratio plus attended review). This
  narrows DEC-010's ratio computation to `default`. The outcome proposes amending ADR 0038's required-validation text,
  which names the lab light scheme; the maintainer decides.
- **Status**: Accepted

## DEC-012
- **Question**: Is a launch wrapper needed for the qt6ct tier, and how does it step aside for user choices and missing
  prerequisites?
- **Context/Nuances**: An unconditional `Exec=env QT_QPA_PLATFORMTHEME=qt6ct …` cannot check prerequisites; plan 02-59
  showed that the raw launch with a missing or invalid scheme keeps qt6ct's style and 12 pt font, and with a missing
  plugin keeps the added Qt variables, failing DEC-004 rule 4. Qt offers no conditional fallback. The architecture
  selects Bash for small bounded process composition. Partial step-aside (honor only the variable the user set and
  add the other) would mix user and MirrorOS choices with hard-to-predict results.
- **User Response**: Agreed.
- **Decision**: A guarded Bash wrapper is prototyped in the lab. (1) If `QT_QPA_PLATFORMTHEME` or `QT_STYLE_OVERRIDE`
  is already non-empty, it executes stock HeidiSQL with the environment unchanged (full step-aside). (2) Before adding
  any variable it checks that the qt6ct plugin and its common library are resolvable, that the `default` scheme exists,
  is readable and is structurally valid (`[ColorScheme]` with `active_colors`, `disabled_colors` and
  `inactive_colors`, each with the expected number of `#hex` values), and that the adapter's `qt6ct.conf` exists; any
  failure executes stock with no added variables. (3) Only then it sets `QT_QPA_PLATFORMTHEME=qt6ct` and prepends the
  adapter directory to `XDG_CONFIG_DIRS`, preserving an existing value or defaulting to `/etc/xdg`; `XDG_CONFIG_HOME`
  is never changed and a personal `qt6ct.conf` keeps precedence untouched. (4) Inheritance of these variables by
  processes HeidiSQL spawns is observed and documented, not resolved. In the lab the wrapper lives in the temporary
  directory; its final name and path belong to delivery. `QT_PLUGIN_PATH` and any `LD_LIBRARY_PATH` are lab
  scaffolding for the extracted package and are recorded separately from the wrapper's installed-package behavior.
- **Status**: Accepted

## DEC-013
- **Question**: Should the validation also cover file dialogs through the desktop portal and other platform-theme
  integration, and does that reopen Tier A (`xdgdesktopportal`)?
- **Context/Nuances**: The maintainer clarified that the end goal is full HeidiSQL integration into MirrorOS, not only
  the palette; a detour is welcome if the integration result is more complete. Only one Qt platform theme can be
  loaded. Qt 6's `xdgdesktopportal` theme (Tier A, prototyped in 02-59) reads only `color-scheme` and `contrast` from
  the portal and routes file dialogs to the portal FileChooser, which MirrorOS serves with `strata;gtk`
  (`hyprland-portals.conf`); it rendered 9 pt and readable contrast but generic Fusion colors, so Tier B was selected
  for MirrorOS hues. qt6ct offers `[Appearance] standard_dialogs=xdgdesktopportal`, used publicly together with a
  custom palette (for example Stylix), so Tier B can carry both MirrorOS colors and portal dialogs. Whether HeidiSQL's
  LCL dialogs are native `QFileDialog`s that honor the platform theme is unverified.
- **User Response**: Agreed.
- **Decision**: Keep Tier B and add portal file dialogs: the adapter's `qt6ct.conf` sets
  `standard_dialogs=xdgdesktopportal`, and the lab verifies that a HeidiSQL open or save dialog (for example, opening
  an SQL file) reaches Strata. The lab also inventories what else the platform theme changes against stock (Qt
  standard icons, cursor). If portal dialogs work, they are proposed as part of the adapter and ADR 0038 widens its
  scope and title from palette to HeidiSQL Qt6 desktop integration, for the maintainer to decide. If they fail (for
  example, LCL uses a non-native dialog), the finding is documented and a separate TODO is created; this never blocks
  palette acceptance. When the wrapper steps aside (DEC-012), dialogs revert to Qt's own, an accepted and documented
  consequence. Tier A remains a rejected alternative and is not reopened unless Tier B typography or contrast proves
  impossible to correct, as ADR 0038's reversal boundary already provides. HeidiSQL icon packs and the launcher icon
  stay out of scope (DEC-005).
- **Status**: Accepted

## DEC-014
- **Question**: How is each DEC-004 target proven on the wrapper launch path, and how is the `LD_LIBRARY_PATH` question
  answered without installing qt6ct?
- **Context/Nuances**: Plan 02-59 left user `QT_*` precedence, stock fallback without added variables and concurrent
  Qt shell non-interference unverified or failed for the raw launch. qt6ct cannot be installed on the reference VM in
  this plan (DEC-008), so the plugin-absent case and the library-path question can only be approached through the
  lab extraction.
- **User Response**: Agreed.
- **Decision**: Every case launches HeidiSQL through the wrapper with the disposable profile. (1) User precedence: two
  launches with `QT_QPA_PLATFORMTHEME=xdgdesktopportal` and with `QT_STYLE_OVERRIDE=Windows` pre-set; the process
  environment (`/proc/<pid>/environ`) equals the input environment with no added `XDG_CONFIG_DIRS`, qt6ct is not
  mapped (`/proc/<pid>/maps`) and rendering follows the user's choice. (2) Personal configuration: a simulated personal
  `qt6ct.conf` in the disposable profile wins and keeps its SHA-256; when none exists, none is created (listing before
  and after). (3) Upstream modes: covered by the attended Automatic/Light/Dark review (DEC-010, DEC-011); only
  HeidiSQL writes its settings. (4) Stock fallback: missing scheme, invalid (for example truncated) scheme and missing
  plugin each yield a process environment identical to the input, no qt6ct mapping, and stock Fusion at 9 pt. In the
  lab, "missing plugin" means the wrapper cannot resolve the extracted plugin; it tests wrapper logic, not an
  uninstalled package. (5) Non-interference: with Quickshell running, HeidiSQL is launched through the adapter and the
  Qt Widgets probe is launched concurrently without the wrapper; Quickshell's environment and mapped libraries are
  unchanged and it looks unchanged in the attended session, and the concurrent probe resolves stock (Fusion, 9 pt).
  `LD_LIBRARY_PATH`: answered by static analysis of the package file list (expected `libqt6ct-common.so.0.11` under
  `/usr/lib`) and the plugin's `NEEDED`/`RUNPATH` via `readelf`; if the library sits on a standard linker path, an
  installed package needs no `LD_LIBRARY_PATH` and the lab need is attributed to extraction. This is recorded as an
  inference, not an installed-package proof.
- **Status**: Accepted

## DEC-015
- **Question**: Which database smoke and integration checks run in the attended session?
- **Context/Nuances**: Plan 02-59 removed MariaDB from its smoke criterion because the client/server connection was
  already exercised by the HeidiSQL integration and does not depend on the Qt platform theme. The maintainer may still
  request MariaDB.
- **User Response**: Agreed (SQLite).
- **Decision**: Smoke uses a synthetic SQLite fixture in the lab (two synthetic rows, as in 02-59), run with the adapter
  active through the wrapper. The same attended session checks native Wayland (`hyprctl clients` reports
  `xwayland=false`; `libqwayland` mapped), Spanish translation selected in the disposable profile's Preferences, the
  usual launcher icon with the installed desktop entry still declaring `Icon=heidisql`, and the portal file dialog
  through Strata by opening the fixture's `.sql` file (DEC-013). No MariaDB container is created, so there is no
  MariaDB cleanup.
- **Status**: Accepted

## DEC-016
- **Question**: How are the research record, ADR 0038, the architecture and TODO-5e20b9c9 updated with the outcome?
- **Context/Nuances**: Precedent: ADR 0034 was accepted after a laboratory prototype (commit `b47d4b9`) without
  changing `docs/architecture.md`; the architecture changed when delivery created the mechanism. ADR 0038 already
  states that the delivery plan updates the architecture on acceptance. Renaming an ADR file would break links.
- **User Response**: Agreed.
- **Decision**: The research record gains an "Acceptance validation (plan 02-60)" section (typography cause and fix,
  contrast ratios, wrapper and DEC-004 matrix, portal dialogs, platform-theme inventory, `LD_LIBRARY_PATH` inference,
  smoke); the role table is replaced by the revised mapping (DEC-010) and other 02-59 content is kept as history.
  ADR 0038 updates Evidence, the Decision target table and Consequences, and rewrites Required validation into what
  was demonstrated and what remains for delivery, dropping the lab light scheme (DEC-011). If portal dialogs are
  adopted, the title widens to "HeidiSQL Qt6 Desktop Integration" without renaming the file, and the README index
  entry is updated. Status follows the maintainer's decision (Accepted, still Proposed, or Rejected if the gate is
  not met), recording any relaxed target and the acceptance date in the index as for other ADRs.
  `docs/architecture.md` is not changed by this plan; it belongs to delivery. TODO-5e20b9c9 receives the 02-60
  outcome and stays open for delivery if accepted; a separate TODO is created if portal dialogs fail (DEC-013).
  Hygiene: `git diff --check`, local links and sensitive-pattern checks; no generated outputs tracked; screenshots
  stay in `evidence/`; only the exact lab directory is removed, with explicit maintainer authorization, and its
  absence and qt6ct's non-installation are verified on the reference VM.
- **Status**: Accepted

## DEC-017
- **Question**: Should plan 02-60 close after lab validation or continue through product delivery?
- **Context/Nuances**: The reviewed checkpoint kept ADR 0038 Proposed, preferred the attended JetBrainsMono Nerd
  Font UI and Nerd Font Mono fixed/editor/grid variant at 9 pt, did not adopt portal dialogs and did not relax
  DEC-004. The clean-profile write and unproven Strata route prevented completion.
- **Decision**: Continue in plan 02-60 through remediation, explicit ADR approval, product implementation and
  attended installed verification. This supersedes DEC-001's separate-delivery boundary for 02-60 and DEC-013's
  separate portal TODO as a closure path. Preserve the earlier lab evidence. Keep ADR 0038 Proposed pending the
  new checkpoint. Keep all DEC-004 targets; any missing-only editor/grid defaults require explicit scope approval.
  Do not close the plan with required integration work pending. Deployment and exact lab cleanup require separate
  authorization.
- **Status**: Accepted

## DEC-018
- **Question**: Is Strata integration for HeidiSQL's SQL open and save actions worth maintaining a patched HeidiSQL package?
- **Context/Nuances**: A positive control reached Strata, but HeidiSQL owns its SQL dialogs. The lab-only application
  prototype built and ran; attempts from HeidiSQL showed the internal selector without a FileChooser call. The maintainer
  ruled out upstream submissions and judged the limited benefit not worth owning the application patch.
- **Decision**: Keep the unmodified HeidiSQL package and its original file dialogs. Remove Strata routing for HeidiSQL
  from 02-60's product completion gate. Preserve the negative investigation; do not ship the patch or helper or open a
  separate portal TODO. Verify ordinary SQL open/save in the installed smoke. Continue delivery of the palette and
  typography integration, subject to the ADR checkpoint. Keep all DEC-004 targets.
- **Status**: Accepted

## DEC-019
- **Question**: Is ADR 0038 approved for delivery, and are missing-only editor and grid font defaults in scope?
- **User Response**: The maintainer asked for the editor and grid to match the tested candidate and explicitly approved
  the reviewed launcher and qt6ct mechanism with missing-only font initialization.
- **Decision**: Accept ADR 0038. Deliver the guarded HeidiSQL launcher, the read-only qt6ct default and static theme
  scheme, Fusion, JetBrainsMono Nerd Font for the interface and JetBrainsMono Nerd Font Mono for fixed text at 9 pt.
  Initialize only absent editor and grid family and size settings to the tested fixed family and 9 pt; preserve each
  existing value. Step-aside and stock fallback must not initialize settings. DEC-018 remains in force. Installed
  verification, deployment authorization and cleanup authorization are separate.
- **Status**: Accepted

## DEC-020
- **Decision**: The maintainer approved replacing the patched dependency from DEC-019 with official Arch qt6ct.
  The guarded HeidiSQL launcher may create a missing personal `qt6ct.conf` pointing to the active theme, but must
  never replace or edit an existing one. Do not select qt6ct session-wide. The file is shared by any application
  that uses qt6ct; evaluate that interaction when adding future MirrorOS consumers. This supersedes DEC-004's
  no-creation target for this one file only. HeidiSQL stays unmodified; typography and DEC-018 remain unchanged.
- **Status**: Accepted
