# Story 4.8 Typography — Consolidated Interview Plan

Preserve the Strata-derived GTK3 and GTK4 typography CSS while aligning generic Fontconfig families with Omarchy. Prefer JetBrainsMono Nerd Font for `monospace`, Liberation Sans for `sans-serif` and `system-ui`, and Liberation Serif for `serif`; retain Noto Color Emoji as a fallback. The policy does not require every application to render with the same typeface. [DEC-001]

Use the running MirrorOS host as a read-only baseline: its generic aliases resolve to Noto families, while the installed GTK theme imports the typography stylesheet whose family list resolves to JetBrainsMono Nerd Font. Do not apply the proposed configuration to that host for verification. [DEC-001]

A single plan closes Story 4.8 typography: deliver the Fontconfig policy, migrate Quickshell to `monospace`, configure Hyprland group-bar typography, and decide and document whether foot, hyprlock, SDDM, and notifications should use aliases or keep explicit families. Preserve GTK typography. Palette, cursor, icons, and the other Story 4.8 criteria are out of scope. [DEC-002]

Keep foot's explicit `JetBrainsMono Nerd Font Mono` family and its configured size so patched glyphs fit terminal cells. The generic `monospace` alias remains `JetBrainsMono Nerd Font`, without the `Mono` suffix. [DEC-003]

Have hyprlock request `monospace`, which resolves to its existing JetBrainsMono Nerd Font family under the new default policy. Inspect lock-screen text and the fingerprint glyph in the reference VM; the typography check does not qualify fingerprint authentication. [DEC-004]

Keep `JetBrainsMono Nerd Font` explicit in the owned SDDM theme so the greeter's typography does not depend on future generic alias changes. Verify the intended font in the reference VM greeter. [DEC-005]

Keep `Liberation Sans` explicit in `Toast.qml`, matching Omarchy and leaving notification typography independent of the shared Quickshell font and generic aliases. [DEC-006]

Keep the running host read-only. Add contract coverage for both running-system and installer target-root application. In the reference VM, check alias resolution and emoji fallback with Fontconfig, confirm a configure rerun makes no unnecessary changes, and inspect GTK, Quickshell, the Hyprland group bar, foot, hyprlock, SDDM, and notifications across a fresh graphical login. [DEC-007]
