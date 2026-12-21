import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import "Model.js" as Model

Item {
  id: root

  readonly property string tool: "/usr/share/mirroros/camera/camera-control"
  readonly property var nodeModel: Pipewire.nodes
  readonly property var videoNodes: (nodeModel ? nodeModel.values : []).filter(function(node) {
    return node.type === PwNodeType.VideoSource
  })
  readonly property var candidates: Model.candidates(videoNodes)
  readonly property string cameraSet: JSON.stringify(candidates.map(function(camera) { return camera.key }))
  readonly property var cameras: Model.cameraRows(candidates.filter(function(camera) {
    return classifiedKeys.includes(camera.key)
  }), [])
  readonly property bool previewRunning: ToplevelManager.toplevels.values.some(function(window) {
    return window.appId === "mirroros-camera-preview"
  })
  readonly property bool busy: previewProc.running || restoreProc.running || restoreQueue.length > 0
  property string discoveryError: ""
  property string actionError: ""
  signal previewFinished(bool success)

  property var classifiedKeys: []
  property string requestedSet: "[]"
  property var previousCameras: []
  property var restoreQueue: []

  function classify() {
    if (classifyProc.running || cameraSet === requestedSet) return
    requestedSet = cameraSet
    discoveryError = ""
    if (!candidates.length) {
      classifiedKeys = []
      return
    }
    classifyProc.running = true
  }

  function restoreNext() {
    if (restoreProc.running || previewProc.running || !restoreQueue.length) return
    var camera = restoreQueue[0]
    restoreQueue = restoreQueue.slice(1)
    restoreProc.command = [tool, "restore", camera.device]
    restoreProc.running = true
  }

  function preview(camera) {
    if (busy) return false
    if (!camera || !cameras.some(function(current) { return current.key === camera.key })) return false
    var argv = Model.previewCommand(tool, camera)
    if (!argv.length) return false
    actionError = ""
    previewProc.command = argv
    previewProc.running = true
    return true
  }

  PwObjectTracker { objects: root.videoNodes }

  Component.onCompleted: Qt.callLater(classify)
  onCameraSetChanged: Qt.callLater(classify)
  onCamerasChanged: {
    restoreQueue = restoreQueue.filter(function(queued) {
      return cameras.some(function(camera) { return camera.key === queued.key })
    }).concat(Model.appeared(previousCameras, cameras))
    previousCameras = cameras
    Qt.callLater(restoreNext)
  }

  Process {
    id: classifyProc
    command: [root.tool, "ir-nodes"]
    stdout: StdioCollector { id: classification }
    onExited: function(code) {
      if (root.cameraSet === root.requestedSet) {
        const ids = code === 0 ? Model.irIds(classification.text) : null
        if (ids === null) root.discoveryError = "Could not identify cameras"
        else root.classifiedKeys = root.candidates.filter(function(camera) { return !ids.includes(camera.id) })
          .map(function(camera) { return camera.key })
      }
      Qt.callLater(root.classify)
    }
  }

  Process {
    id: restoreProc
    onExited: function(code) {
      if (code !== 0) root.actionError = "Could not restore saved camera controls"
      Qt.callLater(root.restoreNext)
    }
  }

  Process {
    id: previewProc
    onExited: function(code) {
      if (code !== 0) root.actionError = "Could not open camera preview"
      root.previewFinished(code === 0)
      Qt.callLater(root.restoreNext)
    }
  }
}
