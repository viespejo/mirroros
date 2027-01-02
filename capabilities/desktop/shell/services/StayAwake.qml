import QtQuick
import Quickshell
import Quickshell.Io

// MirrorOS Stay Awake service. New code; behavior reference: the Omarchy
// v4.5.0 (ac2690cd7be4f47e4a255f5e2e78d904d436b068) StayAwake indicator.
//
// One logind idle inhibitor, held by systemd-inhibit, while the toggle is on.
// The state lives in memory only and is off on every shell start; nothing is
// read from or written to disk. hypridle keeps owning idle detection and
// locking: it honours the inhibitor, so only the idle steps are suspended,
// while lock-session and lock before sleep are unchanged. A Wayland inhibitor
// is not used because Hyprland ignores it while its window is hidden or
// transparent, and a fullscreen window makes the bar transparent.
QtObject {
  id: root

  property bool enabled: false
  // True from a requested stop until the process has exited.
  property bool stopping: false

  function toggle() {
    root.enabled = !root.enabled
  }

  onEnabledChanged: {
    if (!root.enabled && root.inhibitor.running) root.stopping = true
    root.inhibitor.running = root.enabled
  }

  // cat waits on the open stdin pipe, so the inhibitor also ends when the shell
  // dies. After a requested stop, Process starts again by itself if the toggle
  // was turned on meanwhile; any other exit turns the toggle off, so the bar
  // never shows an inhibitor that is not held.
  property Process inhibitor: Process {
    command: ["systemd-inhibit", "--what=idle", "--mode=block", "--who=MirrorOS Stay Awake", "--why=Stay Awake is on", "cat"]
    stdinEnabled: true
    onRunningChanged: {
      if (running) return
      if (root.stopping) root.stopping = false
      else root.enabled = false
    }
  }
}
