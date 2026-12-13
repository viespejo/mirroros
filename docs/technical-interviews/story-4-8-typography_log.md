# Story 4.8 Typography — Decision Log

## DEC-001
- **Question**: Which typography should Story 4.8 preserve, and which generic families should it align with Omarchy?
- **Context/Nuances**: The running MirrorOS host was inspected read-only. Its generic aliases resolve to Noto Sans, Noto Serif, and Noto Sans Mono. The installed MirrorOS GTK3 and GTK4 theme imports the Strata-derived typography stylesheet, whose family list resolves to JetBrainsMono Nerd Font. The alias policy is not intended to make every application use the same typeface.
- **User Response**: Keep the current GTK typography and use the proposed generic alias policy; confirmed registration in both interview artifacts.
- **Decision**: Leave GTK3 and GTK4 typography CSS unchanged. Set `monospace` to JetBrainsMono Nerd Font, `sans-serif` and `system-ui` to Liberation Sans, and `serif` to Liberation Serif. Retain Noto Color Emoji as a fallback. Use this running host as a read-only reference.
- **Status**: Accepted

## DEC-002
- **Question**: Should the first plan deliver only the Fontconfig policy or address the full typography scope?
- **Context/Nuances**: Closing typography does not require changing every component or expanding into unrelated Story 4.8 criteria.
- **User Response**: Address everything related to typography in this plan; confirmed registration in both interview artifacts.
- **Decision**: Deliver the Fontconfig policy, migrate Quickshell to the `monospace` alias, and configure Hyprland group-bar typography. Review foot, hyprlock, SDDM, and notifications and document whether each should use an alias or keep an explicit family. Preserve GTK CSS and verify without changing the running host. Palette, cursor, icons, and the other Story 4.8 criteria are out of scope.
- **Status**: Accepted

## DEC-003
- **Question**: Should foot use the generic `monospace` alias or retain its explicit Nerd Font Mono family?
- **Context/Nuances**: `monospace` is a Fontconfig alias; `Mono` in the Nerd Font family name denotes a variant whose patched glyphs fit a single terminal cell. The generic alias retains the non-Mono-suffixed family already used by Quickshell.
- **User Response**: Confirmed keeping the explicit family in foot and registering the decision in both artifacts.
- **Decision**: Keep foot's existing explicit `JetBrainsMono Nerd Font Mono` family and its configured size. Document the exception for terminal-cell alignment; do not change the generic `monospace` mapping.
- **Status**: Accepted

## DEC-004
- **Question**: Should hyprlock follow the generic `monospace` alias?
- **Context/Nuances**: The proposed stock alias resolves to the same JetBrainsMono Nerd Font family that hyprlock currently requests explicitly.
- **User Response**: Confirmed the alias migration and registration in both artifacts.
- **Decision**: Have hyprlock request `monospace`. Verify lock-screen text and the fingerprint glyph visually in the reference VM; no fingerprint authentication validation is implied by the typography check.
- **Status**: Accepted

## DEC-005
- **Question**: Should SDDM follow the generic `monospace` alias or retain its explicit family?
- **Context/Nuances**: The greeter runs outside the user's desktop session. Keeping its family explicit preserves the login screen's typography independently of future changes to generic aliases.
- **User Response**: Confirmed keeping the explicit family in SDDM and registering the decision in both artifacts.
- **Decision**: Keep `JetBrainsMono Nerd Font` explicit in the owned SDDM theme. Verify that the reference VM greeter loads the intended font.
- **Status**: Accepted

## DEC-006
- **Question**: Should notification toasts retain their explicit font family?
- **Context/Nuances**: Omarchy's notification toasts explicitly request Liberation Sans. Their typography should not change when the shared Quickshell font moves to `monospace` or if the generic sans-serif mapping changes later.
- **User Response**: Confirmed keeping the explicit family in notifications and registering the decision in both artifacts.
- **Decision**: Keep `Liberation Sans` explicit in `Toast.qml`.
- **Status**: Accepted

## DEC-007
- **Question**: How should the policy be verified without applying it to the running host?
- **Context/Nuances**: The running host provides a read-only baseline; verification of the changed policy belongs in the reference VM and contract tests.
- **User Response**: Confirmed the verification approach and registration in both artifacts.
- **Decision**: Use contract tests for the running-system and installer target-root paths. In the reference VM, check alias resolution and emoji fallback with Fontconfig, confirm a configure rerun makes no unnecessary changes, and inspect GTK, Quickshell, Hyprland group bar, foot, hyprlock, SDDM, and notifications after a fresh login.
- **Status**: Accepted
