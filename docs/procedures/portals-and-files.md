# Portals and file manager procedure

Story 4.5 delivers the desktop portal stack, the Secret service and the Strata file manager through configure
(plan 02-35, no ADR). Results come from the reference VM only; no hardware qualification is claimed.

## Ownership and environment

| Interface or role | Owner | Delivered by |
|---|---|---|
| Portal frontend `org.freedesktop.portal.Desktop` | `xdg-desktop-portal` | `desktop/portal` |
| FileChooser | Strata (`strata --portal`), `gtk` when `strata.portal` is absent | `desktop/files` (backend files), Hyprland provider (preference) |
| Screenshot, ScreenCast | `xdg-desktop-portal-hyprland` with `hyprland-share-picker` and `grim` | Hyprland provider |
| Settings and other GTK interfaces | `xdg-desktop-portal-gtk`, dark answer from the system dconf default | `desktop/portal` |
| Secret and `org.freedesktop.secrets` | `gnome-keyring` | `desktop/portal` |
| `org.freedesktop.FileManager1`, `inode/directory` | Strata | `desktop/files`, `desktop/portal` (`/etc/xdg/mimeapps.list`) |

The preferences are `/etc/xdg/xdg-desktop-portal/hyprland-portals.conf`: `default=hyprland;gtk`,
`org.freedesktop.impl.portal.FileChooser=strata;gtk` and `org.freedesktop.impl.portal.Secret=gnome-keyring`. That file
replaces the `hyprland` package's copy whole; no generic `portals.conf` is delivered. The share picker defaults are the
user file `~/.config/hypr/xdph.conf` (`allow_token_by_default = true`), and portal dialogs float and center through
the provider's window rules. uwsm exports `WAYLAND_DISPLAY`, `XDG_CURRENT_DESKTOP`, `XDG_SESSION_TYPE`, `DISPLAY` and
`HYPRLAND_INSTANCE_SIGNATURE` to the user manager; the frontend and backends are D-Bus-activated user units, and
MirrorOS adds no environment propagation. Provenance: [portal sources](../../capabilities/desktop/portal/sources.md),
[file manager sources](../../capabilities/desktop/files/sources.md) and the
[Hyprland provider record](../../capabilities/desktop/compositor/providers/hyprland/UPSTREAM.md#story-45-portal-additions).

## Applying and checking the session

Run `sudo mirroros-configure` as usual (see the [configure procedure](configure.md)). Configure checks declared state
only and never starts, restarts or reloads portal or user services; a running frontend keeps its old configuration,
so portal changes take effect at the next login. After logging out and back in, run as the session user:

```bash
/usr/share/mirroros/portal/portal-check
```

It is read-only. It checks the activation environment, the effective preference file, the routed backend and bus
name of FileChooser, Screenshot, ScreenCast, Settings and Secret, the dark Settings answer, the gnome-keyring owner of
`org.freedesktop.secrets` with the `login` collection unlocked, the FileManager1 owner, `grim` and the share-picker
defaults. Lines start with `ok:`, `notice:` or `FAIL:`. User-level preference files, `.portal` files, FileManager1
services, `xdph.conf` copies and `inode/directory` choices are notices, not failures. Exit 0 is a pass; exit 1 names
the failing element and the expected owner. It never prints secret values, item labels or attributes.

## Nautilus migration

Configure never uninstalls packages. On a system that still has Nautilus, `desktop/files` fails with outcome 4
because two packaged services declare `org.freedesktop.FileManager1`. The terminal shows the generic postcondition
message; `configure.log` names both service files with their packages and the action:

```bash
sudo pacman -Rns nautilus
```

Then rerun configure. `-s` also removes Nautilus dependencies that nothing else requires. In the reference VM this
removed 91 packages, including `xdg-user-dirs` (reinstalled by the rerun, now declared), `ffmpeg` (a Strata optional
dependency, still declared by `workflow/pi`) and `localsearch`. Without `localsearch` the GTK file chooser logs
`Could not init tracker3 search engine` on each opening, as on an Omarchy fresh install; Strata is the selected
chooser, so the GTK chooser appears only as the fallback. Review the transaction before confirming it.

## Keyring

The `sddm` package ships optional `pam_gnome_keyring.so` lines in `/etc/pam.d/sddm`; a password login through SDDM
unlocks the `login` keyring and starts the daemon. MirrorOS never edits PAM. See the
[browser procedure](browser.md#policy-theme-and-password-storage) for Chrome's configured password store and
its verification status. Sandboxed applications can use the Secret portal.

- The keyring and its contents are runtime state under `~/.local/share/keyrings`. No password or secret is delivered,
  read, logged, stored in the repository or recorded in evidence.
- The screen lock (hyprlock) does not lock the keyring; it stays unlocked until logout.
- `passwd` does not re-encrypt the `login` keyring. After a password change the keyring keeps the old password, so it
  is no longer unlocked at login and applications that need a secret ask for it. Recovery, not exercised in the
  laboratory, is a user decision: either install a keyring manager such as `extra/seahorse` (not delivered by
  MirrorOS), unlock the Login keyring with the old password and change its password to the new one; or, from a text
  console while logged out, move `~/.local/share/keyrings/login.keyring` aside, accepting that its saved secrets are
  lost, and log in again so that a new `login` keyring is created with the new password.

## Strata updates

Strata is built from the reviewed recipe in `capabilities/desktop/files/strata/` and installed as the pacman package
`strata-bin`. The packaged `install-source.toml` marker makes Strata's update check show a notice only; it never
replaces the binary. Ignore any AUR helper command in that notice. To update, follow the recipe update steps in the
[file manager sources](../../capabilities/desktop/files/sources.md#recipe): select a new stable tag, verify its asset
and attestation, update the recipe, rerun `strata-theme-contract.test.mjs` against the new upstream source and rerun
configure.

## Theme bridge

Strata reads Omarchy's theme state only. `desktop/files` therefore creates
`~/.local/state/omarchy/current/theme` and `theme.name`, linking to the current MirrorOS theme, only while
`~/.local/state/omarchy` is absent. An identical bridge is unchanged. Any other existing content there is reported as
a conflict, preserved, and fails the step with outcome 4: move it aside deliberately, or keep it and accept that
Strata follows it instead of the MirrorOS theme, which leaves the step failing. Strata's own `settings.toml` is never
written; the first-launch integration offer is suppressed once through `strata --dismiss-portal-prompt`, which only
creates `~/.config/strata/portal-opt-in-v1`.

## FileChooser outcome and revert

The FileChooser is `strata;gtk`, selected by the maintainer after the DEC-006 laboratory evaluation. Five criteria
passed; the quiet criterion failed under its literal reading and was explicitly accepted (sporadic GTK4 warnings,
Strata tracing `WARN` lines, and a `strata@` activation unit failing when the session ends inside its 120 s idle
window). There is no live failover: if the Strata backend fails, file selection fails for every portal client; the
frontend falls back to `gtk` only when `strata.portal` is absent.

The chooser's URL download cannot be disabled and is accepted (DEC-004): in an open request, an `http(s)` URL pasted
in **Name** is fetched and returned as a file in a user-only `/tmp/strata-download-*` folder that persists until
upstream's sweep. Do not paste URLs you do not want fetched.

To revert to the GTK chooser:

- Product change: set `org.freedesktop.impl.portal.FileChooser=gtk` in the Hyprland provider's
  `hyprland-portals.conf` through review, update `tests/capabilities/desktop/portal/portal-preferences.test.mjs` and
  the records, rerun configure, log in again and run `portal-check`. Removing Strata's portal files from the recipe
  is a separate recipe change.
- Local, user-level: create `~/.config/xdg-desktop-portal/hyprland-portals.conf` with the complete `[preferred]`
  section and `org.freedesktop.impl.portal.FileChooser=gtk`, because the first file found replaces the system file
  whole; log in again. `portal-check` reports it as a user override notice. Remove it to return to the product
  preference.

Do not move or delete the packaged `strata.portal`: pacman owns it.

## Default viewers

Plan 02-44 installs imv, Papers and mpv and adds their system defaults to `/etc/xdg/mimeapps.list`
([portal sources](../../capabilities/desktop/portal/sources.md#default-viewers)):

| Formats | Default |
|---|---|
| JPEG, PNG, GIF, WebP, BMP, TIFF | `imv.desktop` |
| PDF | `org.gnome.Papers.desktop` |
| MP4, WebM, Matroska (`video/matroska`, `video/x-matroska`), QuickTime, AVI (`video/vnd.avi`, `video/x-msvideo`), MPEG | `mpv.desktop` |

Strata, Omasnap and other clients open files through these associations. imv is hidden from application menus but
remains the image default. No audio, `application/ogg` or `mailto` default is published; those types resolve through
the packaged desktop entries. Because mpv is the only installed handler that advertises `audio/mpeg` and
`application/ogg`, GIO and `xdg-mime` still resolve them to mpv through `mimeinfo.cache`; that is a fallback, not a
MirrorOS default.

A user choice always wins. Set one with Strata's Open With, or with
`xdg-mime default <application>.desktop <type>`, which writes `~/.config/mimeapps.list`. Configure never edits that
file. Remove the user entry to return to the system default. Check the effective handler with
`gio mime <type>` or `xdg-mime query default <type>`.

Papers is a libadwaita application. It follows the theme palette through the GTK4 user stylesheet link of
[ADR 0034](../adr/0034-libadwaita-palette-stylesheet.md); see the
[GTK4 procedure](gtk4-theme.md#libadwaita-applications) for keeping personal CSS or returning to Adwaita.

Strata previews and thumbnails use the declared `ffmpeg`, `ffmpegthumbnailer` and `gst-plugins-good`
([file manager sources](../../capabilities/desktop/files/sources.md#media-previews)). Strata 1.2.1 could not play
video or audio previews with FFmpeg 9.1 and reported "The file is truncated or damaged"; the recipe's Strata 1.2.2
contains the upstream fix. Its Diagnostics page shows previews as working even when playback fails, so check an
actual MP4 or WebM preview; if one still fails, open the file in mpv instead.

Omasnap 1.26.2 has an **Open** button only in the notification that `omasnap --notify` sends through
`omarchy-notification-send` with executable actions. MirrorOS keeps Omasnap's timed preview, and the shared
MirrorOS sender rejects executable actions, so there is no Open action. The maintainer chose not to add one in
plan 02-44. A saved capture opened from Strata uses imv.

## Laboratory evidence

Reference VM `mirroros-ref`, Hyprland 0.57.1, xdg-desktop-portal 1.22.1, -gtk 1.15.3, -hyprland 1.5.0, gnome-keyring
1:51.1, strata-bin 1.2.1-1.1, laboratory Chromium (removed afterwards). Candidates `d5a12ba`, `edaad28` and
`2c56a10`; records in `evidence/portals/lab-02-35/checkpoint.md` (ignored, not committed).

- Phase A, `FileChooser=gtk` (2026-11-12):
  - configure failed on the two FileManager1 owners as designed; after `sudo pacman -Rns nautilus` the rerun passed
    and a second rerun reported all 21 steps unchanged;
  - `portal-check` exited 0 after a new login;
  - a disposable Chromium password filled after logout and login without an unlock prompt and was deleted;
  - Google Meet window and full-screen sharing worked with a floating picker and the shell sharing snooze;
  - the GTK chooser worked for open, multiple upload, Save as and folder selection, floating and centered on the
    monitor at 875×600 rather than over its parent (accepted as Omarchy-equivalent);
  - `SUPER+SHIFT+F`, `SUPER+ALT+SHIFT+F` (zsh, tmux active pane, `$HOME` fallback), `SUPER+K` and the shell's
    background folder action opened Strata in the MirrorOS palette.
- Phase B, `FileChooser=strata;gtk` (2026-11-13): routing with `version` 4 and fallback to `gtk`; all dedicated
  `portal-test.py` requests with correct URIs and cancellation `1`; Chromium; keyboard-only use in Columns, Icons and
  List; coexistence with sharing and FileManager1, and backend exit after the idle timeout. Quiet failed as described
  above.
- Amendments made during the campaign: `xdph.conf` with `allow_token_by_default = true` (Chromium otherwise prompted
  twice), `grim` for the Screenshot backend, and the 875×600 GTK chooser size (it otherwise exceeded the
  1536×864 logical screen).

A later Chrome check on `mirroros-ref` confirmed the `gnome-libsecret` launch option and a Chrome Safe Storage
item in the unlocked `login` collection, without inspecting its secret. A fresh password write was not tested,
and the old Chromium backend could not be established from its metadata. See the
[browser procedure](browser.md#reference-vm-results).

Limits and findings:

- Workspace sharing timed out waiting for PipeWire buffers and region selection looped in the VM;
  `hyprland-share-picker` 1.5.0 crashed twice (upstream). Chromium's source tabs are only a hint; the xdg-desktop-
  portal-hyprland picker decides.
- dbus-broker warns that `io.github.lgse.Strata.FileManager1.service` is not named after its D-Bus name; activation
  works.
- The GTK3 chooser dialog and other GTK3/Qt applications stay light, and text is large at runtime scale 1.25; both
  are Story 4.8 findings.
- The DEC-030 quiet-check exception is narrowed to named portal diagnostics; see the
  [desktop shell procedure](desktop-shell.md#open-failures-and-limits).

### Plan 02-44 viewers (2026-11-23)

Reference VM `mirroros-ref`; uncommitted lab candidates `2f2a118`, `6b7b92a` and `bd9a901` (temporary refs, git
bundle verified by SHA-256). Running configure exited 0 for each applied candidate; one attempt stopped before any
step because `sudo` failed and was repeated. Samples were generated under `/tmp/02-44-samples` (ffmpeg test
pattern PNG, MP4 and WebM, and a one-page PDF) and contained no personal data.

Observed:

- `imv 5.0.1-3`, `papers 51.1-1` and `mpv 1:0.42.0-3` were installed. `xdg-mime query default` returned the
  approved handler for all 15 published types; Strata and Chrome defaults were unchanged; `mailto` had no handler.
- With an isolated `XDG_CONFIG_HOME` whose `mimeapps.list` mapped PNG to mpv and PDF to imv, `gio mime` returned
  the user choice for those types and the system defaults for the rest.
- In a new session, the PNG, PDF and MP4 samples opened from Strata in imv, Papers and mpv.
- After `gst-plugins-good`, `ffmpegthumbnailer` and `ffmpeg` were installed, GStreamer discovered both samples without
  missing plugins, and Strata's Diagnostics reported thumbnails, previews and PulseAudio output as working. Strata
  preview playback still failed; the cause was reproduced with Strata's FFmpeg arguments (upstream issue
  [#2663](https://github.com/lgse/strata/issues/2663)). `gst-libav`, installed by the second candidate before it
  was withdrawn, remains on the VM.
- With the ADR 0034 link, Papers and its "Save Changes to a Copy?" dialog followed the palette after a new login.
  `pavucontrol` and Strata were unchanged. `libadwaita-link` left a user `gtk.css` untouched in a temporary home.

Not run or not applicable: an Omasnap Open action (none exists in MirrorOS), the target-context configure on the VM
(covered by contract tests), Strata preview playback with a fixed release, other libadwaita applications, high
contrast and theme switching.

Browser checks still open from plan 02-43 were neither repeated nor required here: workspace sharing, Chrome multiple
upload and folder selection, clipboard and password-manager history behavior, Omasnap drag-and-drop into Chrome,
HTTPS/PDF fallback, the fresh-profile case, a new disposable credential write, the remaining recommended defaults and
overrides, and mouse activation of the update notification's default button
([browser procedure](browser.md#reference-vm-results)).

### Story 4.5 closure record (plan 02-45)

**Status:** approved by the maintainer on 2026-11-23; Story 4.5 is Done.

Reference VM `mirroros-ref` (2026-11-23), not reinstalled: google-chrome 158.0.8127.36-1.1, xdg-desktop-portal
1.22.1-2, -hyprland 1.5.0-1, -gtk 1.15.3-2, strata-bin 1.2.1-1.1, Hyprland 0.57.2-1, foot 1.28.0-2, cliphist
1:0.7.0-2. The deployed state was the 02-44 candidate `bd9a901`. Running configure for this plan ran from a
checksummed Git bundle of HEAD `bddf2ec`, not from the installed snapshot, whose `identity.json` still reports the
guided-install ISO revision `9f09968` (dirty). Records are in `evidence/story-4-5/02-45/browser-checks.md`
(ignored, not committed).

**Clean-install limit:** the only guided installation with Chrome is the 02-43 install from an explicitly approved
dirty-tree ISO. A guided installation from the final commit was not repeated, and no earlier result is a
final-commit clean-install pass. Target-context configure for later slices is covered by contract tests only.

| Criterion | New in 02-45 | Prior accepted evidence | Exception or limit |
|---|---|---|---|
| Portals match the session; file selection and desktop integration; polkit agent | Chrome selected three files and one folder through the Strata chooser from a local test page | 02-35 phases A and B (`portal-check` exit 0, GTK and Strata choosers, FileManager1, Secret); 02-37 G3 polkit agent on the VM ([ADR 0030](../adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)) | DEC-030 quiet-check exception as recorded in the [desktop shell procedure](desktop-shell.md#open-failures-and-limits) |
| Service ownership and environment propagation documented and verifiable | — | [Ownership and environment](#ownership-and-environment) and `portal-check`; clipboard watcher lifecycle in 02-38; screenshot `environment.d` and fresh user manager in 02-40 | Verified on the reference VM only |
| Clipboard copy, paste and history through keyboard paths; no unapproved resident service | Synthetic text pasted from Foot into Chrome and from Chrome into Foot; the maintainer saw the entries in the shell clipboard panel | 02-38 checkpoint: keys, terminal and graphical routes, picker, history, sensitive exclusion, watcher logout ([clipboard procedure](clipboard.md)) | — |
| Screenshot output without secret-bearing metadata, or an actionable error; provider independence | — | 02-40 and 02-41 checkpoints ([screenshots procedure](screenshots.md)) | Reference VM only; no hardware, fractional-scale or multi-monitor claim |
| File manager and browser start through keyboard paths; portal, clipboard and file-selection integrations; providers in `mvp-scope.md` | Chrome clipboard and multiple-file and folder selection (above) | 02-35 Strata chords and folder actions; 02-43 Chrome shortcuts, Wayland, Strata Open and Save as, window and entire-screen sharing (not repeated); [MVP scope](../mvp-scope.md) rows | Workspace sharing exception (below) |
| Accounts, profiles and browsing data stay external; missing account state does not fail the capability | Disposable `--user-data-dir` profile without sign-in or import; `mirroros-chrome-update-check` succeeded without offer or marker change; authorized running configure exited 0, created no `chrome-flags.conf` and managed no profile | 02-43 policy, libsecret launch option and update flow ([browser procedure](browser.md)) | Chrome wrote Crashpad data under the default `~/.config/google-chrome/Crash Reports` despite `--user-data-dir`; left in place. Disposable laboratory runs must also use a temporary `HOME` and `XDG_CONFIG_HOME` and close Chrome normally rather than with `pkill` |
| Provider replacement needs no unrelated redesign; checks and provenance follow the provider | — | Neutral commands and launchers, provider-owned portal configuration, Chromium alternative in the MVP scope, and provider `sources.md` files | Declaration and contract evidence only; no live provider replacement was performed |

**Workspace sharing exception** (approved by the maintainer during plan 02-45): Workspace sharing in Chrome remains
failed (02-43, cause not established) and is accepted as a bounded Story 4.5 exception; window and entire-screen
sharing are the supported paths; tracked as a follow-up.

The checks left open by 02-43 were closed by maintainer disposition during plan 02-45:

- Credited from laboratory Chromium evidence, which the maintainer accepted as equivalent for these engine,
  keyring and clipboard paths: a disposable credential write that filled after logout and login (02-35 phase A);
  password-manager copies entering clipboard history, a known limit rather than isolation (02-38); and Omasnap
  drag-and-drop, whose 02-40 record names "Strata or Chromium" without specifying the destination.
- The HTTPS path is credited from 02-43, where the browser shortcuts opened the default HTTPS handler (Chrome). PDF
  and images now open in the [default viewers](#default-viewers), so the former PDF fallback to Chrome no longer
  applies.
- Maintainer-reported Chrome passes, not recorded in the 02-43 evidence: overrides of the recommended defaults,
  and mouse activation of the update notification's default button.

Follow-ups, not closure conditions: workspace sharing and Strata preview playback (upstream).

**Verdict:** Story 4.5 meets its acceptance criteria on the reference VM with the workspace sharing exception and
the limits above. This is not a claim of full Epic 4 common-contract qualification or of a final-commit clean
installation.
