// Adapted from omacom/omareel qml/Service.qml at 0d8ed4d (MIT).
// Copyright (c) 2026 Ryan Hughes and Taha Sadough. See shell/UPSTREAM.md.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Scope {
  id: root

  property var state: null
  property var recents: []
  property int recentVersion: 0
  property string outputDir: ""
  readonly property int elapsed: state && Number.isFinite(state.elapsed) ? state.elapsed : 0
  readonly property string phase: Model.phase(state)
  readonly property bool taking: ["starting", "recording", "paused"].includes(phase)

  function refreshStatus() {
    if (!poll.running) {
      statusDeadline.restart()
      poll.running = true
    }
  }

  function refresh() {
    root.refreshStatus()
    if (!recent.running) recent.running = true
    if (!output.running) output.running = true
  }

  Component.onCompleted: refresh()
  Timer {
    running: true
    repeat: true
    interval: root.taking || root.phase === "saving" ? 1000 : 5000
    onTriggered: root.refreshStatus()
  }
  Timer {
    id: statusDeadline
    interval: 4000
    onTriggered: { poll.running = false; root.state = null }
  }
  Process {
    id: poll
    command: Model.command("status")
    stdout: StdioCollector { id: statusOutput }
    onExited: function(code) {
      statusDeadline.stop()
      var before = root.phase
      var previousSaves = root.state && Array.isArray(root.state.saves) ? root.state.saves.length : 0
      root.state = code === 0 ? Model.parse(statusOutput.text) : null
      var saves = root.state && Array.isArray(root.state.saves) ? root.state.saves.length : 0
      if ((previousSaves > saves || (before !== root.phase && ["idle", "armed"].includes(root.phase))) && !recent.running)
        recent.running = true
    }
  }
  Process {
    id: recent
    command: Model.command("recent")
    stdout: StdioCollector { id: recentOutput }
    onExited: function(code) {
      if (code !== 0) return
      root.recents = Model.rows(Model.parse(recentOutput.text), "recordings", "path")
      root.recentVersion++
    }
  }
  Process {
    id: output
    command: Model.command("output")
    stdout: StdioCollector { id: outputPath }
    onExited: function(code) {
      var path = outputPath.text.trim()
      if (code === 0 && path.startsWith("/")) root.outputDir = path
    }
  }
}
