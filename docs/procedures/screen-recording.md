# Screen recording

Story 4.9 plan 01-05 delivers omacom Reel through `desktop/recording`: a recorder, a bar panel and an editor. It is
bounded by [ADR 0049](../adr/0049-screen-recording-with-reel.md) and, for clicks and shortcut keys, by
[ADR 0050](../adr/0050-compositor-sourced-input-telemetry-for-reel.md). See the
[capability sources](../../capabilities/desktop/recording/sources.md) for the pinned commit, patches and packages.

## Record

| Action | How |
| --- | --- |
| Start or stop a take | `ALT+PRINT`, or Capture → **Screen recording** / **Stop recording** |
| Pause or resume | `SUPER+ALT+O` |
| Open or close the panel | `SUPER+CTRL+PRINT`, its positional `SUPER+CTRL+<N>` chord, or a click on the bar widget |
| See earlier takes | Capture → **Recordings**, or the panel's History page |
| Save the replay buffer | `SUPER+ALT+R` |

- The picker accepts a click on a monitor or window, or a dragged area. A countdown runs before the take starts;
  `ALT+PRINT` during the countdown cancels it.
- Right-click the bar widget to start a take, pause or resume it, or save an armed replay. Middle-click opens the
  recordings folder.
- The menu aliases `record`, `recording` and `screenrecord` open Capture.
- Audio, frame rate, webcam, manual zoom and the other options are in the panel settings.
- The replay buffer is off by default. While it is armed, the bar widget shows it and Reel continuously keeps the last
  seconds of the screen.

### Zoom while recording

These chords need **Manual zoom** on and a monitor take. A window or area take records at 1×, and Reel's on-screen
warning about it is visible in the video.

| Chord | Action |
| --- | --- |
| `CTRL+ALT+=` / `CTRL+ALT+-` | Zoom in / out |
| `CTRL+ALT+0` | Reset |
| `CTRL+ALT+8` | Toggle |
| `CTRL+ALT+wheel` | Zoom in / out |
| Hold `CTRL+ALT+arrow` | Pan; add `SHIFT` to pan faster |

They are bound by key position and reserved globally, also when no take is running, so applications do not receive them.

A monitor take with Manual zoom on records through the desktop portal. Answer its picker within 15 seconds or the take
fails. Tick its remember option to avoid the picker next time.

## Edit and export

Open a take from History. Reel records the screen without the cursor, and the editor draws the cursor, click rings and
shortcut keys from the take's input data.

- **Click zooms** do not appear on their own in new takes. Use **Zoom → Regenerate zooms** to create them from the
  recorded clicks. Turn Manual zoom off before recording if you want them.
- **Shortcut keys** are hidden by default. Turn on **Keystrokes → Show keystrokes**.
- **GIF export is only for short clips.** The editor writes uncompressed frames to `$XDG_RUNTIME_DIR`, which is in
  memory. On the T14s, a 240-second take failed with "Unknown error" and a 6-second take exported. Use MP4 otherwise.

## Privacy

- Ordinary typing is not stored. A key is recorded only while Ctrl, Alt or Super is held. Shift alone and AltGr do
  not count.
- Shortcuts are stored in the take, including those pressed in sensitive applications. A key typed with Ctrl, Alt or
  Super held counts as a shortcut.
- The video shows whatever is on screen, including text as you type it.
- Input data is collected only during a take, by a temporary controller inside Hyprland. No input group, device
  permission or helper is added. If the controller cannot be installed, the take continues with the cursor only and the
  log says `input: controller unavailable`.
- A take folder (`.reel`) contains its input data in `input.jsonl`. Share the exported video, not the folder.

## Files

| Path | Contents |
| --- | --- |
| `~/Videos/reel` | Takes (`.reel` folders) and rendered videos |
| `~/.config/reel/reel.json` | Settings |
| `~/.local/state/reel/` | Previews and portal restore tokens |
| `$XDG_RUNTIME_DIR/reel` | Current state and `reel.log`; cleared when the session's runtime directory is removed |

`reel trash <take>` and the panel move a take and its rendered video to the trash.

## Troubleshooting

- **Tools:** run `reel doctor`. It reports `wf-recorder` as missing: this is upstream's fallback recorder and MirrorOS
  does not install it.
- **After a Hyprland update:** the `reel-capture-exclude` plugin only loads into the exact Hyprland build it was made
  for. Run `mirroros-configure` to rebuild `reel-hyprland-plugin`, then log in again. Maintenance plans that update
  Hyprland propose this rebuild ([maintenance](maintenance.md)). Until then takes work, but the cursor or Reel's
  overlays can appear in the video.
- **The laptop panel flashes with the lid closed:** loading the plugin reloads the Hyprland configuration, which turns
  the panel on for about 0.2 seconds. This happens on the first take of a session.
- **After Reel is killed:** the input controller removes itself within 20 seconds and the next take cleans up the rest.
  `gpu-screen-recorder` can keep running; stop it with `pkill -INT -f '^gpu-screen-recorder'`. The unfinished capture
  stays in its take folder, outside History.
- **Custom pinch gesture:** if your Hyprland configuration binds one, live zoom ends with a `hyprctl reload`, which can
  discard runtime state such as the display mirror. MirrorOS sets no pinch gesture. This path was not tested.
- **Low memory:** a recording runs as an application, so `systemd-oomd` can close it under memory pressure.
- **Virtual machine:** direct capture worked on the reference VM's virtio-gpu with CPU encoding, tested with the backend
  alone. If it fails on another virtual GPU, use `reel start --target portal`. Neither a full Reel take nor the portal
  route was tested in the VM.

## Update or roll back

1. Do not follow upstream `HEAD`. Re-pin to the first `omacom/reel` release tag after reviewing the diff from the current
   commit. Update both recipes, the patch series, `sources.md` and the tests together.
2. Run the [recording tests](../../tests/capabilities/desktop/recording/). Set `REEL_SOURCE_ARCHIVE` to the pinned
   archive so the patch series is applied to the real source.
3. Before configuring a native host: confirm a Snapper snapshot and bootable rescue media, write down the expected
   changes and the rollback, and run `sudo` only in a tmux window. Then run configure twice; the second run must
   change nothing.
4. Repeat the attended checks: a monitor, window and area take, audio, webcam, zoom, export, and a take with clicks and
   shortcuts while typing a dummy phrase. Check that `input.jsonl` has only keys pressed with Ctrl, Alt or Super.

To return to the previous package, stop any take or replay and install it from the build cache:

```bash
sudo pacman -U ~/.cache/mirroros/reel/reel-<version>-x86_64.pkg.tar.zst
```

To remove Reel, unload the plugin with `hyprctl plugin unload /usr/lib/reel/reel-capture-exclude.so`, then run
`sudo pacman -R reel reel-hyprland-plugin`. This keeps your takes and settings, and does not revert the shell and
Hyprland files. For a full rollback, boot rescue media and restore `@` from the earlier Snapper snapshot. The
kernel and initramfs on the ESP are not part of the snapshot, so the initramfs may need to be regenerated. Running
configure installs Reel again.

## Validation status

- **Reference VM (2026-12-22):** configure converged and an unchanged rerun changed nothing, with `reel 0.7.0-2`.
- **T14s, checkpoint A (2026-12-22):** monitor, window and area takes, audio, pause, webcam, replay, zoom, MP4 and short
  GIF export, panel, menu and Do Not Disturb for the saved notice.
- **T14s, checkpoint C (2026-12-22):** with `reel 0.7.0-5`: cursor, click rings, click zooms and shortcut keys; no typed
  text in the take, also in Ferris mode; recovery after a configuration reload and a forced kill; package rollback and
  return.
- **Not verified:** clicks while an application inhibits shortcuts, the exact offset between clicks and video, IR camera
  filtering with an IR camera in the list, error notices bypassing Do Not Disturb, the pinch-gesture reload and booting
  a snapshot.

T14s results are not Framework qualification. The clean installation is carried to the Story 4.8 closure. Local
evidence is in `evidence/story-4-9/recording-checkpoint-a.md` and `recording-checkpoint-c.md`.
