# Attribution

## Screenshot core

- **Projects:** [Omasnap](https://github.com/omacom/omasnap),
  [Omarchy packages](https://github.com/omacom/omarchy-pkgs), [Omarchy](https://github.com/omacom/omarchy).
- **Licenses (SPDX):** `MIT`; Omasnap's bundled fonts retain `OFL-1.1`, and its Lucide assets retain `ISC`.
- **Incorporated material:** Omasnap's reviewed local PKGBUILD derived from Omarchy packages, retaining its maintainer
  line; Omasnap source downloaded/checksummed during build with upstream license installation and the explicitly
  approved local two-file Save As portal patch (`editor-save-as.cpp`, `main.cpp`) and launcher Name/Keywords patch
  (`omasnap.desktop`, Screenshot → Omasnap with descriptive search keywords) embedded in the recipe. The
  recommended layer rule follows Omasnap's README. Capture key choices, descriptions and menu rows adapt Omarchy's
  utilities.lua and omarchy-menu.jsonc; annotation row and fixed neutral dispatch are MirrorOS additions.
- **Notices and provenance:** Omarchy's MIT text remains in the shell's `LICENSE.omarchy`; the package installs
  Omasnap/font license notices through upstream CMake. Exact source/recipe revisions, deviations and update contract:
  [provider sources](../capabilities/desktop/compositor/providers/hyprland/omasnap/sources.md);
  [shell record](../capabilities/desktop/shell/UPSTREAM.md#capture-menu-additions-plan-02-40).

## Direct capture extras

- **Project:** [Omarchy](https://github.com/omacom/omarchy), `MIT`.
- **Incorporated material:** Direct region OCR and QR scripts, the Color picker toggle, the Color and OCR
  shortcut choices, and the Text, QR Code and Color menu rows. MirrorOS adds neutral dispatch, managed model
  selection, and content-free diagnostics and notifications. The webcam list script is adapted as the camera
  capability's `webcam-list` with its notice retained ([camera sources](../capabilities/system/camera/sources.md)).
- **Notices and provenance:** [Provider record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md#direct-capture-extras-plan-02-41),
  [shell record](../capabilities/desktop/shell/UPSTREAM.md#capture-extras-plan-02-41), and
  [MIT notice](../capabilities/desktop/compositor/providers/hyprland/capture-extras/LICENSE.omarchy).

## Screen recording

- **Projects:** [Reel/Omareel](https://github.com/omacom/omareel), [Omarchy](https://github.com/omacom/omarchy).
- **License (SPDX):** `MIT`. Reel's bundled third-party components keep their own licenses.
- **Incorporated material:** Reel's bar widget, panel, countdown, webcam preview and paste helper, adapted into the
  desktop shell; its suggested key choices, adapted into the Hyprland bindings; and local patches over its source, which
  is downloaded and checksum-verified at build time, not stored. Omarchy's region picker, adapted as the Hyprland
  provider's `capture-region`.
- **Notices and provenance:** The packages install Reel's MIT notice, and `reel` also installs its third-party licenses.
  See the [recording sources](../capabilities/desktop/recording/sources.md),
  [shell record](../capabilities/desktop/shell/UPSTREAM.md),
  [Reel MIT notice](../capabilities/desktop/shell/sources.md#reel-mit-notice),
  [picker record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md#reel-region-picker-story-49-plan-01-05) and
  [Omarchy MIT notice](../capabilities/desktop/compositor/providers/hyprland/capture-extras/LICENSE.omarchy).

## Resource monitoring

- **Projects:** [Omarchy](https://github.com/omacom/omarchy), [Reel/Omareel](https://github.com/omacom/omareel).
- **License (SPDX):** `MIT`.
- **Incorporated material:** The hero, column history and label/value pairs of Omarchy's Power panel, and Reel's key
  hints and fixed footer, adapted into the shell's `bar/widgets/Resources.qml`. Omarchy's Activity Monitor desktop
  entry, adapted as btop's launcher entry. The readings, process helper, alerts and
  btop themes are MirrorOS-owned. Arch's btop is installed unmodified and none of its code is stored.
- **Notices and provenance:** Omarchy's MIT text remains in the shell's `LICENSE.omarchy`. See the
  [shell record](../capabilities/desktop/shell/UPSTREAM.md),
  [Reel MIT notice](../capabilities/desktop/shell/sources.md#reel-mit-notice) and
  [btop sources](../capabilities/desktop/monitoring/sources.md).

## Policy

This index covers all externally incorporated material in the repository. Each entry records the project, its SPDX license identifier, the material incorporated into MirrorOS, and a link to a detailed provenance record. Version-specific values belong in that provenance record and are not duplicated in this index.

Original MirrorOS material is licensed under `GPL-3.0-only` unless a document states otherwise. Incorporated material keeps its own license terms and required notices; incorporation does not convert it to the MirrorOS license.

Idea references without incorporated material receive no entry here; they are recorded in the owning sources record. For example, the Omarchy SDDM and Plymouth themes are idea references for the independently written MirrorOS login and boot themes ([login sources](../capabilities/desktop/login/sources.md), [branding sources](../capabilities/visual/branding/sources.md)).

The shared installer-derived SVG symbol and its delivery code are original MirrorOS material under
`GPL-3.0-only`, with no additional external incorporation ([branding sources](../capabilities/visual/branding/sources.md),
[ADR 0019](adr/0019-shared-symbol-and-live-splash.md)). The historical banner and wordmark remain intact.

The default theme's product backgrounds are MirrorOS material under `GPL-3.0-only` to the extent rights exist:
one MirrorOS-generated image, one composed from the shared symbol and four maintainer-generated with ChatGPT from a
text prompt, without supplied input images. Omarchy's Osaka Jade was a style reference only; no Omarchy image is
incorporated. The published Tokyo Night background is also MirrorOS material composed from the shared symbol,
without Omarchy imagery ([theme sources](../capabilities/visual/theme/sources.md#backgrounds)).

At this baseline there is no external incorporation entry. The applicable entry is added with the first vendor merge, together with its detailed provenance record.

## Entry format

Add one entry per externally incorporated project:

```markdown
### <Project name>

- **License (SPDX):** `<SPDX identifier>`
- **Incorporated material:** <paths or other material included in MirrorOS>
- **Detailed provenance:** [<provenance record>](<relative path>)
```

Keep this index stable and concise. Record changing tags, commits, package versions, digests, dates, acquisition methods, and integrity evidence only in the linked provenance record.

### Archiso

- **License (SPDX):** `GPL-3.0-or-later`
- **Incorporated material:** Official `releng` profile at `image/archiso/`, locally modified for MirrorOS installer integration, reviewed live-package reduction, UEFI-only media, live branding, firmware/kernel-selected live display and the ADR 0019 Plymouth package/hook/boot-argument integration; the shared theme and build-time asset preparation are original MirrorOS material, with no external theme incorporation; upstream license and technical references remain intact; architecture-specific upstream Memtest86+ EFI entries are retained without expanding the x86_64 UEFI/OVMF support scope
- **Detailed provenance:** [Archiso upstream record](../image/archiso/UPSTREAM.md)

### Omarchy ISO configurator presentation

- **License (SPDX):** `MIT`
- **Incorporated material:** Presentation function, palette, and layout adapted from the Omarchy ISO configurator, preserved as a reference at `prototypes/frontend/guided-installer/` (never sourced by production) and reimplemented at `install/confirmation/`; ADR 0018 replaces the production logo/palette/centering and welcome with original MirrorOS presentation while retaining adapted screen text and behavior; the individually reviewed connection, Ethernet, Wi-Fi, clock, keyring, machine check, disk selection, and storage layout screens also adopt the welcome spacing, short-console symbol omission, and shared selector without a generic header; Ethernet and Wi-Fi use secondary-gray instructions and separated error and option blocks; clock and keyring failure explanations use secondary gray with a blank line before the selector, while keyring waiting retains its secondary-gray status; Wi-Fi's instruction pager uses the blue-gray border accent with unchanged text and behavior; disk instructions and storage recovery explanations use secondary gray and separated blocks, with machine identity, experimental warning, compatibility disclaimer, choices, and authorization limits preserved; the approved hibernation/timezone/language/formats/installed-keyboard batch, including conditional swapfile sizing, uses the same heading gap and short-console symbol omission, shared headerless selectors, and separated secondary-gray instructions; the swapfile input keeps its prompt and value, with the unchanged red validation error after the instructions and separated from the input; all text, options, RAM-derived bounds, provider validation, branching, size resets, navigation, and live-versus-installed keyboard boundaries remain intact; separately approved swapfile-size, hostname, and username inputs use blue-gray prompts/cursors and secondary-gray placeholders with unchanged principal-foreground values, wording, validation, and navigation; the same input-accent criterion applies to remaining editable fields during individual review without changing password or authorization semantics; the approved hostname/username/root-policy batch adopts the same heading gap and short-console symbol omission, separated retry-error blocks (username errors after instructions), secondary-gray root explanations, and a separated shared headerless root selector; both root variants retain the conditional shared-password disclaimer, original text, options, current values, provider validation, navigation, and password-after-approval boundary; account review used synthetic data only without changing accounts or collecting passwords; the approved review screen omits the symbol while retaining the two-line top margin, complete rows and safety text, uses separated secondary explanations and the shared headerless selector, and wraps all yellow warnings within the 80-column form or available narrower width with aligned continuations and no truncation; the complete-plan pager uses the blue-gray border with unchanged text, navigation, and return statuses; synthetic no-warning and multiple-warning review grants no authorization; the subsequently approved adaptive review measures rendered height at redraw, retains separate rows when they fit, conditionally groups Hostname/Username/Root and Timezone/Language/Locales only within the form width, and otherwise pages the full review before navigation with a conditional Inspect review option; rows and explanations wrap without truncation, answers and authorization boundaries remain unchanged, and disposable forced-height hooks are excluded from production; attended original-size 149x41, a simulated two-line deficit, and doubled-font 74x20 do not qualify arbitrary geometries, all long values, live widget reflow, or the complete installer at doubled size; Gum 2.0.2 choose source was consulted for menu/help sizing only, without incorporating Go code; the approved confirmation screen adopts the reviewed heading gap and short-console symbol omission, aligned review-style principal rows with form-width wrapping, separated disk/warning/control/input blocks, and a blue-gray confirmation selection without inverse video while retaining No by default; its device-name field adopts the approved prompt/cursor accent and secondary placeholder, with its unchanged instruction rendered as a separate secondary-gray block and a blank line before the input rather than Gum's internal header; text, cancellation, no-retry mismatch handling, provider boundaries, and authorization binding remain unchanged; synthetic review does not qualify all long values, the unqualified variant's fit, complete doubled-size usability, or password screens; separately approved password navigation makes Esc in Confirm discard both values and restart Password within the same stage, while Esc in Password returns to review and clears approval, Ctrl+C cancels, and bound approval and mandatory final revalidation remain unchanged; the subsequently approved password presentation adds the reviewed heading gap and short-console symbol omission, separated secondary-gray account and safety explanations, unchanged red validation errors after those explanations, and blue-gray prompts/cursors with secondary placeholders on both masked inputs, without an extra blank line between fields; Esc in Confirm also clears the displayed error, while non-empty/matching validation, unlimited attempts, secret handling, and mandatory final revalidation remain intact; review used synthetic values only, the subsequently approved progress composition is reimplemented from visual mechanisms observed in the verified Omarchy 4.0.4 ISO dashboard (hashes and inspected functions recorded in install/confirmation/UPSTREAM.md): vertical/horizontal centering, a 34-column principal/secondary block bar, and static symbol with dynamic status updates; MirrorOS retains its own symbol/palette, short-console symbol omission, complete wrapped status text, operation-based progress, and cursor/layout reset on exit; no upstream timed estimator, supervisor, tips, animation, installation implementation, power action, or disposable repeat loop is incorporated; the subsequently approved success composition is informed by the same dashboard's render_finish and reboot_prompt, retaining the MirrorOS symbol and duration title centered, short-console symbol omission, and unchanged outcome gates while removing the redundant configuration-success explanation; MirrorOS keeps its vertical Restart now / Return to shell selector with native help aligned to the title's left margin, rather than importing Omarchy's button, animation, or power logic; approval used synthetic success only with no power action; the subsequently approved engine-failure composition omits the symbol and keeps the two-line top margin, separated operation/status, red disk warning, complete sanitized 15-line log tail, secondary run directory, and shared accent-only selector with Return to shell selected; diagnostics wrap within the 80-column form or available narrower width, and the unchanged full log uses the slot-4 pager border; no additional external code, diagnosis, log upload, retry, or automatic power action is introduced; both partially-modified and no-disk-modification variants were individually approved with synthetic failures and logs only and no disk or power actions, retaining the principal-foreground no-modification statement; the later approved nine-scenario batch covers verification failure with multiple checks, configuration failure with known/unknown steps, missing/invalid engine records, recoverable discovery, rejected plan combinations, blocked discovery, invalidated approval, and unexpected phase failure; these use compact top spacing without a symbol, separated complete blocks, form-width wrapping, shared accent-only selectors with original options/defaults and native help, and slot-4 full/configure-only log pager borders; error Evidence labels align to the form in secondary gray while success/cancellation evidence output remains unchanged; text, recovery, outcome/status normalization, invalidation, filtering, and explicit power semantics are preserved; no additional external code or disposable navigator, Enter pause, or synthetic data is incorporated; the later approved adaptive-error presentation is original MirrorOS work with no additional external code: complete wrapped diagnostics are measured with menu/help or terminal Evidence space, remain inline when they fit, and otherwise open in the slot-4 pager before an outcome or phase/next-action summary; at 32 or more rows the symbol and two-line gap appear only if the complete inline composition fits, while the post-inspection summary receives an independent symbol budget including its conditional Inspect diagnostic choice; disk/verification warnings, configure recovery, every diagnostic detail, the sanitized 15-line tail, and evidence paths remain inspectable, with original options/defaults and full/configure-only log scope preserved; inspection repeats no discovery or planning and grants no authorization, terminal-only errors gain no menu or retry, and existing terminal or recorded error outcomes survive inspector failure; private transient render files are not retained evidence or authority; attended approval used synthetic long paths, logs, and failures at original and saved-font-doubled sizes only, without disk or power actions; preview controls, pauses, and fixtures remain excluded; arbitrary geometries, unbounded summary text, other screen families, and complete doubled-size installer usability remain unqualified
- **Later visual review:** The remaining displayed screen-family batches were approved with Original x2 on the live VM, completing the planned synthetic review together with the earlier adaptive review/error passes, without further product changes or external material. This does not qualify every branch, unbounded values, arbitrary geometries, hardware or a rebuilt ISO. Preview-only providers, masked synthetic values, timing, navigation and font controls are not incorporated; no installation, account change, disk operation or power action ran. Earlier pending notes describe historical checkpoints.
- **Detailed provenance:** [Guided installer reference upstream record](../prototypes/frontend/guided-installer/UPSTREAM.md) and [Guided installer presentation upstream record](../install/confirmation/UPSTREAM.md)

### Omarchy System > About

- **Project:** [Omarchy](https://github.com/omacom/omarchy), MIT.
- **Incorporated material:** The section layout from Omarchy `36426992c` `etc/fastfetch/config.jsonc`, adapted
  into `capabilities/workflow/utilities/about.jsonc`. The terminal launcher and shared-symbol rendering are
  MirrorOS-owned. See [utilities sources](../capabilities/workflow/utilities/sources.md#system--about).

### Nine Point Labs webcam plugin

- **Project:** [ninepointlabs/omarchy-webcam at `3d0477f`](https://github.com/ninepointlabs/omarchy-webcam/tree/3d0477f), MIT, Nine Point Labs.
- **Incorporated material:** `bin/webcamctl` patterns adapted into the owned `camera-control`, and the webcam glyph
  and anchored picker pattern from `Webcam.qml` adapted into the shell Camera widget. The upstream copyright and
  license notices remain in both files. See [camera sources](../capabilities/system/camera/sources.md) and the
  [shell upstream record](../capabilities/desktop/shell/UPSTREAM.md).

### Omarchy desktop shell fragments

- **License (SPDX):** `MIT`
- **Additional application artwork:** 86 unchanged Papercraft templates and two development-time semantic-palette tools from Omarchy `c0c63402abee6e8335f9bd3c6da85348b9269b11`, rendered with the MirrorOS palette into the native `MirrorOS-default` icon theme; upstream `printer` excluded to preserve the existing device icon. MIT notice retained. Foot's footprint: Lennard Hofmann, CC BY-SA 4.0; Neovim mark: Jason Long, CC BY 3.0; descriptions, license texts and adaptation attribution are distributed under `icons/default/licenses/papercraft/`. Eleven additional Papercraft-inspired templates are original MirrorOS artwork (GPL-3.0-only), not upstream designs. See [GTK4 sources](../capabilities/visual/gtk4/sources.md#application-icons).
- **Additional Apps behavior:** queued icon rescans, nominal PNG-size ordering and bounded scroll restoration adapted from Omarchy `520c3ed969d30b58defe03eb19d603f32b4cb002` (`shell/services/AppLibrary.qml`, `shell/plugins/dock/AppGrid.qml`), MIT, David Heinemeier Hansson. Native theme/inheritance indexing, file signatures and shared-model reuse are MirrorOS integration; no dock or uninstall import.
- **Incorporated material:** Selective menu (including the Apps launcher and selector, with grid geometry/icon/label fragments from v4.5.0 `shell/plugins/dock/AppGrid.qml` and a three-id launcher visibility subset from v4.5.0 `default/omarchy/launcher.hides`, read through the parser and FileView watcher reused from v4.5.0 `shell/services/AppLibrary.qml`), bar, notification, OSD, background-surface, wallpaper-picker/model, wallpaper-enumeration, selection-link writer, personal-folder installer and libvips thumbnail-generator fragments, plus the unchanged screen-position remap guard copied or adapted into the owned shell at `capabilities/desktop/shell/`; key choices, binding descriptions and dispatcher shapes adapted into `capabilities/desktop/compositor/providers/hyprland/shell-bindings.lua` and `window-bindings.lua` (no upstream file copied); background menu rows and chord and the provider's logo/splash suppression settings are also adapted from the individually hashed installed Omarchy reference; the shared panel container, bar panel coordination, Bluetooth, network, audio, display and power panels, the unchanged clock calendar panel, its model and wall clock with the adapted bar clock that hosts them, the network and Bluetooth models, the unchanged `Ui/TextField.qml`, panel chords, the Stay Awake indicator, the microphone indicator, the active window widget and the weather pill, panel and model (open-meteo only, with the saved-location rows, hover "×" and add button following the design of Omarchy's Elsewhen world clock, MIT, Jason Fried) and the world clock (Omarchy's Elsewhen, MIT, Jason Fried: unchanged hero, daylight strip, city search, greetings, sun and globe-model files with an adapted model, panel, city row and mini globe, hosted by an owned bar widget, without people, GitHub avatars, the big globe or the time-zone change) and the quick reminders (the prompt with its unchanged model, the bar indicator over an owned shared service, and the `omarchy-reminder` command adapted into `capabilities/desktop/reminders/reminder`) are copied or adapted from Omarchy v4.5.0 (`ac2690c`); the power panel's 24-hour chart is adapted, through `bar/widgets/Resources.qml`, from the column history of Omarchy's Power panel at `2ddeb691a`, and its charge limit mark and battery saver section from `004bdadef`; the world clock's unchanged `world.json` land outlines derive from Natural Earth 110m (public domain); copyright holders David Heinemeier Hansson, Neil Jagdish Patel (Omapager notification-engine origin) and Jason Fried (Elsewhen world clock and design reference)
- **License texts:** Omarchy's MIT text and Omapager's complete MIT text (Copyright (c) 2026 Neil Jagdish Patel) are retained unchanged as `LICENSE.omarchy` and `LICENSE.omapager` in `capabilities/desktop/shell/`; Omarchy's MIT text is also retained at `capabilities/desktop/reminders/OMARCHY-LICENSE` (delivered as `/usr/share/mirroros/reminders/licenses/omarchy-reminders` with the reminder command); the Omapager text was verified externally as license evidence only (not a code-source pin or full license audit)
- **Detailed provenance:** [Desktop shell upstream record](../capabilities/desktop/shell/UPSTREAM.md), [Reminders sources](../capabilities/desktop/reminders/sources.md) and [Hyprland bindings upstream record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md)
- **Emoji picker:** the unchanged emoji catalog and search module and the adapted picker overlay and SUPER+Ctrl+E key choice from Omarchy `2eb7eb32`; the catalog derives from GitHub gemoji (see below). See [Emoji picker](../capabilities/desktop/shell/UPSTREAM.md#emoji-picker-plan-02-44)

### GitHub gemoji

- **Project:** [GitHub gemoji](https://github.com/github/gemoji)
- **License (SPDX):** `MIT`
- **Incorporated material:** Emoji sequences, descriptions, aliases and tags of `db/emoji.json`, as flattened into Omarchy's emoji catalog and copied unchanged to `capabilities/desktop/shell/emoji/emojis.json`
- **License text:** Copyright (c) 2019 GitHub, Inc.; retained unchanged at `capabilities/desktop/shell/LICENSE.gemoji` and delivered with the shell runtime
- **Detailed provenance:** [Emoji picker](../capabilities/desktop/shell/UPSTREAM.md#emoji-picker-plan-02-44)

### Unicode CLDR

- **Project:** [Unicode CLDR](https://github.com/unicode-org/cldr)
- **License (SPDX):** `Unicode-3.0`
- **Incorporated material:** Spanish emoji annotations (`common/annotations/es.xml`, `common/annotationsDerived/es.xml`), matched to the emoji catalog's sequences, lowercased and deduplicated into `capabilities/desktop/shell/emoji/emojis-es.json`
- **License text:** Copyright © Unicode, Inc.; the repository `LICENSE` is retained unchanged at `capabilities/desktop/shell/LICENSE.unicode-cldr` and delivered with the shell runtime
- **Detailed provenance:** [Emoji picker](../capabilities/desktop/shell/UPSTREAM.md#emoji-picker-plan-02-44)

### Omarchy hardware integration

- **License (SPDX):** `MIT`
- **Incorporated material:** A2DP auto-connect rule block at `capabilities/system/audio/bluetooth-a2dp-autoconnect.conf`; hardware chord choices and options adapted into `capabilities/desktop/compositor/providers/hyprland/hardware-bindings.lua`; audio default-device, availability and output-cycle helpers adapted from Omarchy v4.5.0 (`ac2690c`) into `capabilities/system/audio/audio-device`; battery details adapted from Omarchy v4.5.0 `omarchy-battery-status` into `capabilities/system/power/battery-status`, with its health, limit and sleep readings from `004bdadef`; charge limit control adapted from Omarchy `004bdadef` `omarchy-battery-limit` into `capabilities/system/power/battery-limit`; network status, band and DNS helpers adapted from Omarchy v4.5.0 into `capabilities/system/network/network-status`, `network-band` and `network-dns`; Bluetooth power control and the pairing-agent user unit adapted from Omarchy v4.5.0 `omarchy-bluetooth-power` and `bt-agent.service` into `capabilities/system/bluetooth/bluetooth-power` and `mirroros-bt-agent.service`, with `bluetooth-device` independently written after `omarchy-bluetooth-device`'s action sequence
- **License text:** Copyright and permission notice retained at `capabilities/system/audio/OMARCHY-LICENSE` and `capabilities/system/network/OMARCHY-LICENSE` (delivered as `/usr/share/mirroros/hardware/licenses/omarchy-network` for network commands) and `capabilities/system/bluetooth/OMARCHY-LICENSE` (delivered as `/usr/share/mirroros/hardware/licenses/omarchy-bluetooth`)
- **Detailed provenance:** [Audio sources](../capabilities/system/audio/sources.md), [Power sources](../capabilities/system/power/sources.md), [Network sources](../capabilities/system/network/sources.md), [Bluetooth sources](../capabilities/system/bluetooth/sources.md) and [Hyprland bindings upstream record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md)

### Omarchy memory policy

- **License (SPDX):** `MIT`
- **Incorporated material:** RAM limits, zram, reclaim and transparent huge page values, session memory protection and OOM score, `systemd-oomd` policy, application cap, GPU memory limit, hibernation-only swapfile and memory kill and crash notices adapted from Omarchy `004bdadef` into `capabilities/system/memory/memory.sh`, `capabilities/system/memory/60-mirroros-huge-pages.conf`, `capabilities/system/memory/systemd/`, `capabilities/system/memory/hibernation/` and `capabilities/system/memory/crash-watch`
- **License text:** Copyright and permission notice retained at `capabilities/system/audio/OMARCHY-LICENSE`
- **Detailed provenance:** [Memory sources](../capabilities/system/memory/sources.md)

### Omarchy Osaka Jade and Tokyo Night palettes

- **License (SPDX):** `MIT`
- **Incorporated material:** Osaka Jade and Tokyo Night palettes adapted at `capabilities/visual/theme/default/colors.toml` and `capabilities/visual/theme/tokyo-night/colors.toml`; no Omarchy Tokyo Night images or Neovim code are incorporated
- **Detailed provenance:** [Published theme sources](../capabilities/visual/theme/sources.md) and MIT notices for [Osaka Jade](../capabilities/visual/theme/default/LICENSE.omarchy) and [Tokyo Night](../capabilities/visual/theme/tokyo-night/LICENSE.omarchy)

### Osaka Jade GTK3/GTK4 / Ubuntu Yaru

- **License (SPDX):** `GPL-3.0-only` (theme software), `CC-BY-SA-4.0` (inherited artwork); upstream also supplies an `MIT` notice explicitly excluding the Yaru-derived theme/artwork from MIT-only coverage
- **Incorporated material:** Osaka Jade's Yaru-derived GTK3 and GTK4 CSS adapted at `capabilities/visual/gtk3/base.css` and `capabilities/visual/gtk4/base.css`, exact color values moved to `capabilities/visual/theme/default/gtk-3.0.css` and `gtk-4.0.css`, and unchanged widget assets in each runtime's `assets/`; no GTK2 theme, application icon pack or installer is incorporated
- **License texts and attribution:** Upstream GPL and CC BY-SA texts, Yaru author list and Osaka Jade notice retained unchanged in both runtimes' `licenses/` directories and delivered with them; upstream's declaration is recorded without claiming an independent per-asset license audit
- **Detailed provenance:** [Shared native GTK3 sources](../capabilities/visual/gtk3/sources.md) and [Shared native GTK4 sources](../capabilities/visual/gtk4/sources.md)

### Strata

- **License (SPDX):** `MIT`
- **Incorporated material:** Selective font-stack and sizing adaptation in `capabilities/visual/gtk4/typography.css` and the matching GTK3 `capabilities/visual/gtk3/typography.css`; the former form-control adaptation is superseded by Osaka Jade; the folder-icon composition parameters in `capabilities/visual/gtk4/icon-sources/generate.mjs`, without copied code. The pavucontrol adapter and neutral application-icon drawings remain original MirrorOS material
- **License text:** Original notice retained as `STRATA-LICENSE` in both shared GTK runtimes and in the generated icon theme's `licenses/`, and delivered with them
- **Detailed provenance:** [Shared native GTK3 sources](../capabilities/visual/gtk3/sources.md) and [Shared native GTK4 sources](../capabilities/visual/gtk4/sources.md)

### Lucide

- **License (SPDX):** `ISC AND MIT` (Feather-derived icons under MIT)
- **Incorporated material:** Unmodified SVGs in `capabilities/visual/gtk4/icon-sources/lucide/`, recolored and composed into the generated folder and device icons under `capabilities/visual/gtk4/icons/default/scalable/`
- **License text:** Upstream `LICENSE` retained unchanged beside the sources and delivered as `licenses/LICENSE.lucide` in the icon theme
- **Detailed provenance:** [Shared native GTK4 sources](../capabilities/visual/gtk4/sources.md#generated-icon-sources)

### Catppuccin VSCode Icons

- **License (SPDX):** `MIT`
- **Incorporated material:** Unmodified SVGs in `capabilities/visual/gtk4/icon-sources/catppuccin/`, with color variables resolved to the theme palette in the generated file-type icons under `capabilities/visual/gtk4/icons/default/scalable/mimetypes/`
- **License text:** Upstream `LICENSE` retained unchanged beside the sources and delivered as `licenses/LICENSE.catppuccin` in the icon theme
- **Detailed provenance:** [Shared native GTK4 sources](../capabilities/visual/gtk4/sources.md#generated-icon-sources)

### Tokyo Night terminal palette

- **License (SPDX):** `MIT` for the explicitly licensed terminal extra; other upstream repository material has its own terms
- **Incorporated material:** Palette translated to Foot at `capabilities/desktop/terminal/foot.ini`, with reviewed bright-color overrides, and to the Tmux theme at `capabilities/workflow/tmux/tmux.theme.conf`; no upstream Lua code
- **Detailed provenance:** [Terminal sources and notice scope](../capabilities/desktop/terminal/sources.md) and [MIT notice](../capabilities/desktop/terminal/LICENSE.tokyonight)

### Prezto history options

- **License (SPDX):** `MIT`
- **Incorporated material:** History option choices adapted into the `setopt` block of `capabilities/workflow/shell/zshrc`; no other Prezto code
- **Detailed provenance:** [Shell sources and notice scope](../capabilities/workflow/shell/sources.md) and [MIT notice](../capabilities/workflow/shell/LICENSE.prezto)

### vim-tmux-navigator pane navigation

- **License (SPDX):** `MIT`
- **Incorporated material:** Neovim-aware pane navigation bindings adapted into `capabilities/workflow/tmux/tmux.navigator.conf`; the plugin itself is not installed
- **Detailed provenance:** [Tmux sources and notice scope](../capabilities/workflow/tmux/sources.md) and [MIT notices](../capabilities/workflow/tmux/LICENSE.notices)

### catppuccin-tmux status layout

- **License (SPDX):** `MIT`
- **Incorporated material:** Status and window layout of the omerxx fork reproduced in `capabilities/workflow/tmux/tmux.theme.conf`; the plugin itself is not loaded
- **Detailed provenance:** [Tmux sources and notice scope](../capabilities/workflow/tmux/sources.md) and [MIT notices](../capabilities/workflow/tmux/LICENSE.notices)

### Sesh and the sesh-bin recipe

- **License (SPDX):** `MIT` for Sesh; the AUR recipe it derives from declares no separate license
- **Incorporated material:** Recipe adapted from the AUR package `sesh-bin` into `capabilities/workflow/tmux/sesh/PKGBUILD`, keeping its maintainer line; the upstream release binary is downloaded and checksum-verified at build time, not stored
- **Detailed provenance:** [Tmux sources and notice scope](../capabilities/workflow/tmux/sources.md)

### Strata and the strata-bin recipe

- **License (SPDX):** `MIT` for Strata and its packaging template; the release binary bundles UnRAR under `LicenseRef-UnRAR` (non-free, accepted)
- **Incorporated material:** First-party `packaging/aur/PKGBUILD.in` rendered and adapted into `capabilities/desktop/files/strata/PKGBUILD`, keeping its maintainer line; the attested release binary and its integration files are downloaded and checksum-verified at build time, not stored, and installed with Strata's `LICENSE`, `UnRAR.txt` and `THIRD_PARTY_LICENSES.md`; the theme-state paths and Quattro keys read by Strata are documented and pinned by a contract test, with no Strata code copied
- **Detailed provenance:** [File manager source and ownership](../capabilities/desktop/files/sources.md)

### Omarchy file manager integration

- **License (SPDX):** `MIT`
- **Incorporated material:** `bin/omarchy-cmd-terminal-cwd` adapted into `capabilities/desktop/files/files-cwd` (tmux-aware, opens Strata); file manager chords and descriptions from `default/hypr/bindings/applications.lua` adapted into `capabilities/desktop/compositor/providers/hyprland/window-bindings.lua`
- **License text:** Copyright and permission notice retained at `capabilities/desktop/files/OMARCHY-LICENSE`
- **Detailed provenance:** [File manager source and ownership](../capabilities/desktop/files/sources.md) and [Hyprland bindings upstream record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md)

### Omarchy portal integration

- **License (SPDX):** `MIT`
- **Incorporated material:** From Omarchy `origin/quattro` (`2d33fd5973eb349c3f7e3ae56e6c293516cc4e18`): `config/hypr/xdph.conf` without its custom picker, adapted into `capabilities/desktop/compositor/providers/hyprland/xdph.conf`; the floating rule and 875×600 size for `xdg-desktop-portal-gtk` windows from `default/hypr/apps/system.lua`, adapted into the `mirroros-portal-dialogs` and `mirroros-portal-gtk-size` rules of `capabilities/desktop/compositor/providers/hyprland/defaults.lua` through the native window-rule API, extended to the share picker and the Strata chooser
- **License text:** Omarchy's MIT text retained unchanged at `capabilities/desktop/shell/LICENSE.omarchy`
- **Detailed provenance:** [Hyprland bindings upstream record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md#story-45-portal-additions)

### Omarchy clipboard integration

- **License (SPDX):** `MIT`
- **Incorporated material:** `default/hypr/bindings/clipboard.lua` adapted into `capabilities/desktop/compositor/providers/hyprland/clipboard-bindings.lua`, with the Foot-only terminal tag rule following `default/hypr/apps/terminals.lua`; `shell/plugins/clipboard/Clipboard.qml` and `ClipboardHistory.js` adapted into `capabilities/desktop/shell/clipboard/{ClipboardPicker.qml,ClipboardHistoryModel.js}`; `shell/Ui/ConfirmDialog.qml`, `SizedImage.qml` and the used English strings adapted into the owned shell. The URL/domain heuristic from `bin/omarchy-clipboard-open` and the UTF-16 detection heuristic from `shell/plugins/clipboard/capture.sh` are independently reimplemented in `capabilities/desktop/clipboard/clipboard-history` with shell tools, without copying those scripts or using Perl; no capture script, JSON store or auto-paste is incorporated
- **License text:** Omarchy's MIT text (David Heinemeier Hansson) retained unchanged at `capabilities/desktop/shell/LICENSE.omarchy`
- **Detailed provenance:** [Clipboard sources](../capabilities/desktop/clipboard/sources.md), [Desktop shell upstream record](../capabilities/desktop/shell/UPSTREAM.md), [Shell sources](../capabilities/desktop/shell/sources.md#clipboard-picker-plan-02-38) and [Hyprland bindings upstream record](../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md#story-45-clipboard-additions)

### Omarchy polkit agent and fingerprint integration

- **License (SPDX):** `MIT`
- **Incorporated material:** From Omarchy `7075b61`, under [ADR 0030](adr/0030-shell-hosted-polkit-agent-and-fingerprint.md): `shell/plugins/polkit/PolkitModel.js` copied unchanged and `PolkitAgent.qml` adapted into `capabilities/desktop/shell/polkit/`; the `polkit` section of `shell/Commons/Color.qml` and the English `polkit.*` strings adapted into the shell's `Commons/Color.qml` and `Commons/i18n-en.json`; the `setup`, `setup.security` and `setup.security.fingerprint` rows of `default/omarchy/omarchy-menu.jsonc` adapted into `capabilities/desktop/shell/menu/MirrorMenu.js`; `bin/omarchy-hw-laptop-closed`, `bin/omarchy-hw-fingerprint`, the enroll and verify part of `bin/omarchy-setup-security-fingerprint` and `install/user/first-run/setup-fingerprint.hook` adapted into `capabilities/system/fingerprint/{lid-closed,fingerprint-reader,fingerprint-setup,fingerprint-invite}`; the PAM layout of that setup command adapted into the complete managed `capabilities/system/fingerprint/{polkit-1,sudo}` stacks
- **License text:** Omarchy's MIT text retained unchanged at `capabilities/desktop/shell/LICENSE.omarchy`; copyright and permission notice retained at `capabilities/system/fingerprint/OMARCHY-LICENSE` (delivered as `/usr/share/mirroros/hardware/licenses/omarchy-fingerprint` with the fingerprint commands)
- **Detailed provenance:** [Desktop shell upstream record](../capabilities/desktop/shell/UPSTREAM.md) and [Fingerprint sources](../capabilities/system/fingerprint/sources.md)

### Kanata

- **License (SPDX):** `LGPL-3.0-only`
- **Incorporated material:** Kanata built from the pinned upstream source by the reviewed local recipe `capabilities/system/keyboard/kanata/PKGBUILD` into the `mirroros-kanata` package, under [ADR 0033](adr/0033-session-bound-keyboard-remapping-with-kanata.md); the source is downloaded and checksum-verified at build time, not stored, and no Kanata code is copied into the repository. The Ferris map `capabilities/system/keyboard/ferris.kbd` and the packaged integration files are MirrorOS material written in Kanata's configuration format
- **Detailed provenance:** [Keyboard remapping sources](../capabilities/system/keyboard/sources.md)

### Nerd Fonts `nf-linux-ferris` glyph

- **License (SPDX):** `OFL-1.1-no-RFN` (Arch `ttf-jetbrains-mono-nerd` package)
- **Incorporated material:** The Ferris mode indicator in `capabilities/desktop/shell/bar/widgets/KeyboardLayoutModel.js` references the `nf-linux-ferris` codepoint U+F323, rendered from the JetBrainsMono Nerd Font already installed by `desktop/terminal`; no font file or glyph outline is copied
- **Detailed provenance:** [Shell sources](../capabilities/desktop/shell/sources.md#ferris-mode-indicator-plan-02-44)
