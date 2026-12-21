# Camera sources

- `v4l-utils` 1.32.0-2 and `jq` 1.8.2-1: Arch Linux `extra`, observed with `pacman -Si v4l-utils jq` in the existing sync index on the `mirroros-ref` lab VM. Neither package is pinned by configure.
- `camera-control`: MirrorOS-owned Bash command under [ADR 0047](../../../docs/adr/0047-camera-panel.md), adapted from [Nine Point Labs' `webcamctl` at `3d0477f`](https://github.com/ninepointlabs/omarchy-webcam/blob/3d0477f/bin/webcamctl) (MIT). Retains the V4L2 parsing, mode-aware writes, private per-camera state and preview identity patterns. Uses cached PipeWire formats instead of opening devices for discovery; does not manage a default camera. The upstream copyright and license are retained in the command.
  MirrorOS reads back valid saved controls after restoration and reports partial application without rewriting the saved state.
- `tests/fixtures/camera/pw-dump.json`: reduced reconstruction from the RGB and IR observations in the [Story 4.9 interview](../../../docs/technical-interviews/story-4-9-daily-use-essentials_log.md), with representative C920s and negative cases; not a raw capture.
- `pw-dump` comes from PipeWire, already delivered by `system/audio`. Quickshell and the preview QML are delivered by `desktop/shell`.
