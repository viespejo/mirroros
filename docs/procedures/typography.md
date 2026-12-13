# Typography

## Scope

Story 4.8 typography defines MirrorOS's default generic font families with one native Fontconfig policy and
aligns the desktop components that should follow them. It does not force every application onto one typeface,
add a theming framework or font manager, or change personal Fontconfig files. Palette, cursor, icon, wallpaper
and other Story 4.8 criteria are outside this procedure. Decisions are recorded in the
[typography decision log](../technical-interviews/story-4-8-typography_log.md) (DEC-001 to DEC-007).

## Generic families

`visual/typography` installs `/etc/fonts/conf.d/55-mirroros-typography.conf`. It runs after `visual/gtk3` and
before the desktop consumers.

| Generic family | Preferred family | Package |
|---|---|---|
| `monospace` | JetBrainsMono Nerd Font | `ttf-jetbrains-mono-nerd` |
| `sans-serif`, `system-ui` | Liberation Sans | `ttf-liberation` |
| `serif` | Liberation Serif | `ttf-liberation` |

Noto Color Emoji (`noto-fonts-emoji`) is accepted after each generic family as the emoji fallback. The rules
are `<alias><prefer>` entries: they prepend to the generic family only. Explicit family requests are not
rewritten, personal rules loaded by `50-user.conf` keep precedence, and the distribution fallbacks from
`60-latin.conf` still follow. Delivery, ownership, package facts and Omarchy attribution are in the
[typography sources record](../../capabilities/visual/typography/sources.md).

Configure creates an absent policy, leaves an identical one unchanged on rerun, and fails with the path of an
edited, unknown or linked file at that destination without overwriting it. The same behavior applies to the
running system and to an installer target root. Applications read Fontconfig rules when they initialize it, so
running applications see the policy at their next start; nothing is restarted or reloaded.

## Consumers

| Component | Requested family | Source | Reason |
|---|---|---|---|
| Quickshell shared font | `monospace` | `capabilities/desktop/shell/Commons/Style.qml` | Follows the generic alias; sizes and theme overrides are unchanged |
| Hyprland group bar | `monospace` | `capabilities/desktop/compositor/providers/hyprland/defaults.lua` | Previously had no explicit family |
| hyprlock | `monospace` | `capabilities/desktop/lock/hyprlock.conf` | Resolves to the family it previously requested explicitly (DEC-004); layout, glyphs and authentication are unchanged |
| GTK3 and GTK4 | `"JetBrains Mono", "JetBrainsMono Nerd Font", monospace` | `capabilities/visual/gtk{3,4}/typography.css` | Strata-derived CSS retained (DEC-001) |
| foot | `JetBrainsMono Nerd Font Mono`, size 9 | `capabilities/desktop/terminal/{defaults,foot}.ini` | The `Mono` variant keeps patched glyphs within one terminal cell (DEC-003) |
| SDDM greeter | `JetBrainsMono Nerd Font` | `capabilities/desktop/login/sddm/mirroros/theme.conf` | Runs outside the user session; stays independent of future alias changes (DEC-005) |
| Notification toasts | `Liberation Sans` | `capabilities/desktop/shell/notifications/Toast.qml` | Matches Omarchy's toasts and stays independent of the shared Quickshell font (DEC-006) |

## Verification

```bash
bats tests/capabilities/visual/typography/configure.contract.bats
node --test tests/capabilities/visual/typography/consumers.test.mjs
```

The Bats contract covers installation in the running and target-root contexts, postconditions, an unchanged
rerun and rejection of an unmanaged conflict. The Node test checks the three alias consumers and the four
retained exceptions in source. Neither qualifies rendering.

In the reference VM, as the default user and after configure:

```bash
for family in monospace sans-serif system-ui serif; do fc-match "$family"; done
for family in monospace sans-serif system-ui serif; do fc-match -s "$family" family | grep -n 'Noto Color Emoji'; done
printf 'Aa \xf0\x9f\x98\x80\n' > /tmp/emoji.txt
LC_ALL=C.UTF-8 pango-view -q --font='sans-serif 28' -o /tmp/emoji-sans-serif.png /tmp/emoji.txt
```

Applications pick the first font in the sorted list that covers a character, so the emoji fallback is checked in
the sorted list and in rendering. A single `fc-match '<alias>:charset=1f600'` result names the preferred family
and does not show the fallback.

The running MirrorOS host is a read-only reference and is not used for qualification. Its pre-policy baseline
resolves `sans-serif` and `system-ui` to Noto Sans, `serif` to Noto Serif and `monospace` to Noto Sans Mono.

## Reference VM qualification record

Qualification used the existing laboratory installation (`mirroros-lab`, guest `mirroros-ref`) instead of a clean
installation; the absence of a prior policy file was checked before the first configure run. Evidence, if any,
stays in ignored or temporary locations and is not committed.

Checkpoint of 2026-12-13, running context, as the default user. Before the policy, the VM resolved the aliases
like the host baseline, had no personal `~/.config/fontconfig`, and already had the four packages at the
reviewed versions.

| Check | Expected | Result |
|---|---|---|
| Candidate revision | Recorded | `66210d8` (temporary ref `refs/mirroros-candidates/01-01-lab-a`, clean checkout from a verified bundle) |
| Policy absent before first run | No `/etc/fonts/conf.d/55-mirroros-typography.conf` | Passed |
| First configure run | Exit 0; policy installed | Passed: outcome 0, `visual/typography` changed with postcondition passed; installed hash matches source and delivery record |
| Configure rerun | Exit 0; policy not rewritten | Passed: outcome 0, every step unchanged, guard not needed; policy inode and mtime unchanged |
| `fc-match monospace` | JetBrainsMono Nerd Font | Passed |
| `fc-match sans-serif`, `system-ui` | Liberation Sans | Passed |
| `fc-match serif` | Liberation Serif | Passed |
| U+1F600 fallback | Noto Color Emoji | Passed in rendering: Pango renders the color emoji with all four aliases, and Noto Color Emoji, the only font covering U+1F600, is in each sorted fallback list. A single `fc-match '<alias>:charset=1f600'` result now names the preferred family instead |
| Quickshell | Monospace alias rendered; sizes unchanged | Passed (maintainer observation) |
| Hyprland grouped window | Group bar title rendered with the monospace alias | Passed: `group:groupbar:font_family` is `monospace`; title rendered monospace |
| GTK3 and GTK4 | Strata-derived typography unchanged | Passed with pavucontrol and Strata |
| foot | Nerd Font Mono at size 9; patched glyph within one cell | Passed |
| hyprlock | Text and fingerprint glyph rendered | Text passed; the fingerprint glyph is not shown without a reader, so it was not observed and was accepted by the maintainer as a waiver |
| SDDM greeter | JetBrainsMono Nerd Font | Passed (maintainer observation) |
| Notification toast | Liberation Sans | Passed |

The lock-screen check inspects rendering only; it does not qualify fingerprint authentication or laptop
hardware. The fingerprint glyph waiver should be confirmed by observation on hardware with a reader.
