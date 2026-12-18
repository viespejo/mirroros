# ADR 0046: Theme switching

## Identifier and title

- **Identifier:** `0046`
- **Title:** Theme switching

## Status

`Accepted`

## Date

`2026-12-17`

## Context and question

Story 4.8 needs a coherent desktop palette and a way to select another MirrorOS-published theme without
introducing an additional theming framework. Configure already publishes a product theme and initializes the
user's `current/theme` link; several native consumers already resolve it. Should the owned shell expose a
bounded theme picker, and how should a switch update those consumers without overriding personal preferences
or expanding privileges?

## Constraints and decision criteria

- NFR49 requires supported desktop components to use the declared typography, color, and density choices where
  no additional theming framework is needed. A switch should reuse the native settings and files already
  delivered by MirrorOS, not replace those interfaces.
- Keep existing language, compositor-provider, and privilege boundaries. Add no daemon, framework, or
  authorization grant. SDDM and Plymouth stay neutral under ADR 0021.
- Select only dark themes published by configure. The user's selection link is not a trust authority. Do not
  support user-installed themes, downloads, or execution beyond the existing trusted-path rules.
- Preserve personal settings and do not force restarts. Keep the command usable without the shell picker or
  sudo rights.

## Alternatives considered

1. **Keep the default fixed.** Minimal coordination, but no supported way to select a second published palette.
2. **Add a bounded command and shell picker (proposed).** Reuses the current link and existing consumers;
   MirrorOS must coordinate refreshes and report partial failures.
3. **Adopt a general theme manager.** Offers broader customization, but adds an unnecessary framework and
   expands the trust and maintenance boundaries beyond Story 4.8.

## Evidence

- The existing [theme contract](../../capabilities/visual/theme/sources.md) documents `current/theme`, its
  resolver and trusted-path checks. The wallpaper picker already provides a shell interaction pattern under
  ADR 0020. These are existing integration points, not proof of end-to-end theme switching.
- The Story 4.8 interview (DEC-006, DEC-007, DEC-008 and DEC-013) records the Omarchy reference at `2ddeb691a`,
  the selected consumer behavior and the maintainer's scope and privilege decisions.
- The [browser procedure](../procedures/browser.md) documents the existing privileged Chrome policy helper.
  The proposed terminal invocation and cancellation behavior have not yet been validated end to end.

## Decision

If accepted, this ADR amends ADR 0012 to permit the bounded theme picker in the owned Quickshell shell and lifts
ADR 0020's exclusion of a theme manager and theme-switching gestures only to the extent needed for this picker
and its binding. A general theme manager remains excluded. Record the scope change under Story 4.8 in the MVP
scope. This is bounded product evolution, not a new language, service, framework, or authorization model.

- **Picker:** Preview configure-published themes using `preview.<ext>` or the first background. Style → Theme
  and `SUPER + CTRL + SHIFT + SPACE` open the picker; the binding is `style.theme` and appears in shortcut help.
  `SUPER + CTRL + T` stays unbound, and theme switching is not a frequent action. Selection only invokes
  `theme-set <slug>`; the shell does not implement switching or prompt for credentials.
- **Selection:** The unprivileged `theme-set` command accepts only a valid slug for a configure-published direct
  child of `/usr/share/mirroros/themes`, using the resolver's slug rule and the existing trusted-path checks.
  Reject unknown or untrusted selections without changing state. Serialize switches with a session runtime
  lock and replace the user's `current/theme` link atomically. Do not copy themes into user state or load user
  theme code.
- **Native consumers:** Use GSettings for `gtk-theme`, `icon-theme`, and the theme mode's `color-scheme` only
  when the key is unset or MirrorOS-owned; report and preserve personal values. Reload Hyprland and send an
  explicit shell `theme refresh` IPC to re-resolve the palette and shell surfaces. Remember each theme's
  background and apply it, or the first background, through the existing wallpaper interface. New Foot
  terminals use the selected theme; open terminals are not retinted. hyprlock, HeidiSQL, Strata and libadwaita
  applications use the selection at their next lock or launch, without forced restarts.
- **Chrome:** Only when Chrome is installed and the policy color differs, invoke
  `sudo /usr/share/mirroros/browser/browser-theme-color --user <login>` in the invoking terminal, or open an
  interactive terminal with `uwsm app -- foot -e …` when there is no TTY. Bind the login to the invoking user
  (`SUDO_USER` on the elevated side), not to an arbitrary login supplied by the caller. Only the existing
  Chrome helper runs with elevated privileges; ship no polkit action, sudoers rule, or other grant.
- **Failures:** Once the link changes, consumer failures do not roll it back. Report failed steps by name and
  return non-zero. Cancelled or denied sudo leaves the session theme switched and Chrome's prior policy in place.

## Consequences and trade-offs

One command provides the same behavior in the shell and terminal. Reusing the link and native appearance
interfaces satisfies the palette portion of NFR49 without a new framework or changes to the declared typography
and density. Updates across consumers are not transactional; the link can point at the new theme while a failed
consumer still displays the old one. Chrome's last applied color is a system policy, not a per-user setting.

## Replacement or reversal boundary

Revisit this ADR before admitting user-installed themes, untrusted code, broader privileges, or a general theme
manager. If coordinated refreshes cannot be maintained reliably, remove the picker and command integration rather
than broaden those boundaries; the configure-published default and existing resolver remain usable.

## Required validation

- Obtain maintainer acceptance before implementing the engine or picker.
- Test publication and unchanged configure reruns, slug rejection without changes, locking and atomic replacement,
  personal settings, named failures, and the terminal invocation paths. Test the picker, IPC and binding wiring.
- In an attended reference VM session, verify `default` ↔ `tokyo-night`, live and next-launch consumer behavior,
  background restoration, neutral SDDM and Plymouth, Chrome application and cancellation, and `portal-check` on
  both selections. Record any unverified behavior explicitly.

## References

- [ADR 0012: Owned Quickshell Desktop Shell](0012-owned-quickshell-desktop-shell.md)
- [ADR 0020: Wallpaper Display and Selection](0020-wallpaper-selection.md)
- [ADR 0021: Neutral greeter and themed lock](0021-neutral-greeter-and-themed-lock.md)
- [Story 4.8 technical interview](../technical-interviews/story-4-8-visual-coherence_log.md)
- [PRD (NFR49)](../prd.md)
- [MVP scope and change control](../mvp-scope.md)

## Superseded by

`None`
