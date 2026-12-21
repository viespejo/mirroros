# Music procedure

Story 4.9 plan 01-04 delivers cliamp, yt-dlp and Spotify through `desktop/music`. See the
[capability sources](../../capabilities/desktop/music/sources.md) for the reviewed recipe and package provenance.

## cliamp

- Press `SUPER+SHIFT+ALT+M` to open cliamp in Foot. Press it again to focus the existing `mirroros-cliamp` window.
- Use cliamp to open a local audio file, a radio stream URL or a YouTube URL. The YouTube path uses `yt-dlp`.
- cliamp uses the terminal's theme colours. The existing media keys address MPRIS players; no new media bindings or
  service are installed. MirrorOS does not ship a cliamp configuration, welcome track or browser-cookie integration.

## Spotify

Start Spotify from the application launcher; it has no dedicated binding. Arch's `spotify-launcher` authenticates
Spotify's repository metadata with the pinned key and downloads the client into the user's home. Sign in yourself
and keep credentials, account screenshots and playback details out of validation evidence. Existing media keys
control the player through MPRIS.

MirrorOS configures `/etc/spotify-launcher.conf` to request native Wayland without forcing a device scale. Configure
preserves local system edits and does not change `~/.config/spotify-launcher.conf` (or its XDG equivalent), which the
launcher reads in preference to the system file. The same arguments were previously tested as a local override in the
reference VM at scale 1.6; that check did not validate product delivery.

After configure, fully quit and reopen Spotify. Check the Spotify window with
`hyprctl clients -j | jq '.[] | select(.class == "Spotify") | .xwayland'`: `false` means native Wayland. If it is still
blurry or reports `true`, check for an overriding user file or preserved system settings before changing display scale.

## Recipe updates

1. Review the author's exact AUR revision and matching tagged release. Compare the candidate `PKGBUILD` with the
   upstream recipe, verify the release archive's SHA-256, and record the revision, version and local deviations in
   `sources.md`. Keep the CGO PIE build, shipped binary, desktop entry, icons and license; do not reintroduce the
   browser-cookie dependency or add user configuration.
2. Build as an unprivileged user through `build-cliamp`. Confirm `makepkg --packagelist` returns only the runtime
   package with the reference VM defaults; keep `!debug` local to the recipe, not a global makepkg override.
3. Run the [music configure contract](../../tests/capabilities/desktop/music/configure.contract.bats) in both running
   and installer target contexts, then verify configure and an unchanged rerun on an existing reference VM. Repeat
   attended launch/focus, local file, radio, YouTube and MPRIS checks. Record any new dependency need rather than
   installing it silently.

The approved Story 4.9 checkpoint recorded configure convergence, cliamp launch/focus and local, radio and YouTube
playback, plus Spotify playback and physical media-key control. The separate `yt-dlp-ejs` JavaScript-runtime need
was not determined. Local evidence is in `evidence/story-4-9/about-music-checkpoint.md`. Clean reference-VM installation
is carried to the Story 4.8 closure.
