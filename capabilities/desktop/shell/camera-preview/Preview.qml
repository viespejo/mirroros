pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui as Ui
import "Controls.js" as Controls

FloatingWindow {
  id: root

  readonly property string device: Quickshell.env("MIRROROS_CAMERA_DEVICE") || ""
  readonly property string cameraName: Quickshell.env("MIRROROS_CAMERA_NAME") || "Camera"
  readonly property string helper: "/usr/share/mirroros/camera/camera-control"
  readonly property int deviceIndex: {
    if (!/^\/dev\/video[0-9]+$/.test(device)) return -1
    return media.videoInputs.findIndex(input => String(input.id) === device)
  }
  property bool mirrored: false
  property bool showControls: false
  property bool confirmingReset: false
  property bool seenDevice: false
  property bool disconnected: false
  property string captureError: ""
  property string controlError: ""
  property string restoreError: ""
  property bool restoreRequested: false
  property bool restoreStarted: false
  property var controls: []
  property string controlCursor: ""
  property double pendingTopKey: 0
  property var pending: ({})
  readonly property bool busy: readControls.running || writeControls.running || restoreControls.running
    || (restoreRequested && !restoreStarted)
  property real fps: 0
  property double frameStart: 0
  property int frameCount: 0

  title: cameraName
  implicitWidth: 640
  implicitHeight: 420
  minimumSize: Qt.size(640, 420)
  maximumSize: minimumSize
  color: Commons.Color.background
  visible: true
  onVisibleChanged: if (!visible) Qt.quit()
  onDeviceIndexChanged: {
    if (deviceIndex >= 0) seenDevice = true
    else if (seenDevice) disconnected = true
  }

  function refreshControls() {
    if (!busy && deviceIndex >= 0 && !disconnected) readControls.running = true
  }

  function restoreAfterFrame() {
    if (!restoreRequested || restoreStarted || readControls.running || writeControls.running
        || disconnected || deviceIndex < 0) return
    restoreControls.running = true
    restoreStarted = true
  }

  function toggleControls() {
    showControls = !showControls
    if (showControls) {
      refreshControls()
      controlsList.forceActiveFocus()
    } else {
      confirmingReset = false
      controlsButton.forceActiveFocus()
    }
  }

  function beginReset() {
    if (confirmingReset || !resetButton.enabled) return
    confirmingReset = true
    cancelReset.forceActiveFocus()
  }

  function finishReset(confirmed) {
    confirmingReset = false
    controlsList.forceActiveFocus()
    if (confirmed) runWrite(["reset-controls", device])
  }

  function controlHint(row) {
    if (!row) return ""
    let action = row.type === "int" ? "h/l Adjust" : row.type === "bool" ? "Enter Toggle" : "Enter Open menu"
    if (Controls.changed(row)) action += " · r Reset"
    return action
  }

  function focusControl(index) {
    if (index < 0) return false
    controlCursor = controls[index].name
    controlsList.positionViewAtIndex(index, ListView.Contain)
    return true
  }

  function controlKey(event) {
    const index = controlsList.currentIndex
    const row = controls[index]
    const top = pendingTopKey
    pendingTopKey = 0
    if (event.key === Qt.Key_Tab && !event.modifiers)
      return focusControl(Controls.nextEditable(controls, index, 1))
    if ((event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab) && event.modifiers === Qt.ShiftModifier)
      return focusControl(Controls.nextEditable(controls, index, -1))
    if (event.key === Qt.Key_G && event.modifiers === Qt.ShiftModifier)
      return focusControl(Controls.nextEditable(controls, controls.length, -1))
    if (event.key === Qt.Key_R && event.modifiers === Qt.ShiftModifier) {
      if (!event.isAutoRepeat) beginReset()
      return true
    }
    if (event.modifiers) return false
    switch (event.key) {
    case Qt.Key_J:
    case Qt.Key_Down:
      focusControl(Controls.nextEditable(controls, index, 1))
      return true
    case Qt.Key_K:
    case Qt.Key_Up:
      focusControl(Controls.nextEditable(controls, index, -1))
      return true
    case Qt.Key_G:
      if (!event.isAutoRepeat) {
        if (top && Date.now() - top < 750) focusControl(Controls.nextEditable(controls, -1, 1))
        else pendingTopKey = Date.now()
      }
      return true
    case Qt.Key_H:
    case Qt.Key_Left:
    case Qt.Key_L:
    case Qt.Key_Right: {
      const value = Controls.stepValue(row, event.key === Qt.Key_H || event.key === Qt.Key_Left ? -1 : 1)
      if (value !== null) queueValue(row.name, value)
      return true
    }
    case Qt.Key_R:
      if (!event.isAutoRepeat && row && !row.inactive && Controls.changed(row))
        queueValue(row.name, row.default)
      return true
    case Qt.Key_Return:
    case Qt.Key_Enter:
    case Qt.Key_Space:
      if (!event.isAutoRepeat && !busy && !disconnected && row && !row.inactive) {
        if (row.type === "bool") queueValue(row.name, 1 - row.value)
        else if (row.type === "menu") {
          const item = controlsList.currentItem as ControlRow
          if (item) item.openMenu()
        }
      }
      return true
    }
    return false
  }

  function queueValue(name, value) {
    if (busy || disconnected || confirmingReset) return
    pending[name] = value
    Qt.callLater(flushValues)
  }

  function flushValues() {
    const pairs = Controls.batch(controls, pending)
    pending = ({})
    if (!busy && !disconnected && !confirmingReset && deviceIndex >= 0 && pairs.length)
      runWrite(["set-controls", device, ...pairs])
  }

  function runWrite(args) {
    if (busy || disconnected || deviceIndex < 0) return
    controlError = ""
    writeControls.command = [helper, ...args]
    writeControls.running = true
  }

  MediaDevices { id: media }

  // Do not start a default camera if the requested device is absent.
  Loader {
    active: root.deviceIndex >= 0 && !root.disconnected
    sourceComponent: CaptureSession {
      camera: Camera {
        cameraDevice: media.videoInputs[root.deviceIndex]
        active: true
        onErrorOccurred: function(error, errorString) { root.captureError = errorString }
      }
      videoOutput: video
    }
  }

  Process {
    id: readControls
    command: [root.helper, "controls", root.device]
    stdout: StdioCollector { id: controlsOutput }
    stderr: StdioCollector { id: readError }
    onExited: function(code) {
      const rows = code === 0 ? Controls.parse(controlsOutput.text) : null
      root.controls = rows || []
      if (!rows) root.controlError = readError.text.trim() || "Could not read camera controls."
      Qt.callLater(root.restoreAfterFrame)
    }
  }

  Process {
    id: writeControls
    stderr: StdioCollector { id: writeError }
    onExited: function(code) {
      if (code !== 0) root.controlError = writeError.text.trim() || "Could not change camera controls."
      Qt.callLater(root.restoreAfterFrame)
      Qt.callLater(root.refreshControls)
    }
  }

  Process {
    id: restoreControls
    command: [root.helper, "restore", root.device]
    onExited: function(code) {
      if (code !== 0) root.restoreError = "Could not restore saved camera controls."
      if (root.showControls) Qt.callLater(root.refreshControls)
    }
  }

  Item {
    id: content
    anchors.fill: parent
    focus: true
    Keys.onPressed: function(event) {
      if (event.modifiers !== Qt.NoModifier || event.isAutoRepeat) return
      switch (event.key) {
      case Qt.Key_Escape:
        if (root.confirmingReset) root.finishReset(false)
        else Qt.quit()
        break
      case Qt.Key_Q: Qt.quit(); break
      case Qt.Key_M: root.mirrored = !root.mirrored; break
      case Qt.Key_C: root.toggleControls(); break
      default: return
      }
      event.accepted = true
    }

    ColumnLayout {
      anchors.fill: parent
      anchors.margins: Commons.Style.space(12)
      spacing: Commons.Style.space(12)

      RowLayout {
        Layout.fillWidth: true
        Text {
          Layout.fillWidth: true
          text: root.cameraName
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: Commons.Color.foreground
          font.bold: true
        }
        Text {
          visible: root.fps > 0 && video.sourceRect.width > 0 && !root.disconnected && !root.captureError
          text: "%1 × %2 · %3 fps".arg(video.sourceRect.width).arg(video.sourceRect.height).arg(root.fps.toFixed(1))
          color: Commons.Color.muted
        }
        Ui.Button {
          text: "Mirror"
          tooltipText: "Mirror preview (M)"
          selected: root.mirrored
          focusable: true
          onClicked: root.mirrored = !root.mirrored
        }
        Ui.Button {
          id: controlsButton
          text: "⚙"
          tooltipText: "Camera controls (C)"
          selected: root.showControls
          focusable: true
          onClicked: root.toggleControls()
        }
      }

      RowLayout {
        Layout.fillHeight: true
        Layout.fillWidth: true
        spacing: Commons.Style.space(12)

        Rectangle {
          Layout.fillWidth: true
          Layout.fillHeight: true
          color: Commons.Color.background
          VideoOutput {
            id: video
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectFit
            mirrored: root.mirrored
            visible: !status.visible
          }
          Connections {
            target: video.videoSink
            function onVideoFrameChanged() {
              if (!root.restoreRequested && video.videoSink.videoSize.width > 0) {
                root.restoreRequested = true
                root.restoreAfterFrame()
              }
              const now = Date.now()
              if (!root.frameStart) root.frameStart = now
              else if (now - root.frameStart >= 1000) {
                root.fps = (root.frameCount + 1) * 1000 / (now - root.frameStart)
                root.frameStart = now
                root.frameCount = 0
              } else root.frameCount++
            }
          }
          Text {
            id: status
            anchors.centerIn: parent
            width: parent.width - 24
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            color: Commons.Color.foreground
            text: root.disconnected || root.deviceIndex < 0 ? "Camera unavailable." : root.captureError
            visible: text.length > 0
          }
        }

        ColumnLayout {
          visible: root.showControls
          Layout.preferredWidth: 220
          Layout.maximumWidth: Layout.preferredWidth
          Layout.fillHeight: true
          RowLayout {
            Layout.fillWidth: true
            Ui.Button {
              id: resetButton
              visible: !root.confirmingReset
              text: "Reset all"
              tooltipText: "Reset all camera controls (Shift+R)"
              focusable: true
              enabled: !root.busy && !root.disconnected && root.controls.length > 0
              onClicked: root.beginReset()
            }
            Ui.Button {
              id: cancelReset
              visible: root.confirmingReset
              text: "Cancel"
              focusable: true
              KeyNavigation.tab: confirmReset
              KeyNavigation.backtab: confirmReset
              KeyNavigation.right: confirmReset
              onClicked: root.finishReset(false)
            }
            Ui.Button {
              id: confirmReset
              visible: root.confirmingReset
              enabled: resetButton.enabled
              text: "Reset all"
              focusable: true
              KeyNavigation.tab: cancelReset
              KeyNavigation.backtab: cancelReset
              KeyNavigation.left: cancelReset
              onClicked: root.finishReset(true)
            }
          }
          Text {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.controlError || (!root.busy && !root.controls.length ? "No image controls available." : "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.controlError ? Commons.Color.urgent : Commons.Color.muted
          }
          ListView {
            id: controlsList
            Layout.fillWidth: true
            Layout.fillHeight: true
            // Keep the delegates and scroll position when only control data changes.
            model: root.controls.length
            currentIndex: {
              const selected = root.controls.findIndex(control => control.name === root.controlCursor && !control.inactive)
              return selected >= 0 ? selected : Controls.nextEditable(root.controls, -1, 1)
            }
            activeFocusOnTab: !root.confirmingReset
            keyNavigationEnabled: false
            spacing: Commons.Style.space(8)
            clip: true
            Keys.onPressed: function(event) { event.accepted = !root.confirmingReset && root.controlKey(event) }
            onActiveFocusChanged: if (!activeFocus) root.pendingTopKey = 0
            delegate: ControlRow {
              required property int index
              width: ListView.view.width
              control: root.controls[index]
              hasCursor: ListView.isCurrentItem && controlsList.activeFocus
              enabled: !root.busy && !root.disconnected && !root.confirmingReset && !control.inactive
              onMenuClosed: if (root.showControls) controlsList.forceActiveFocus()
              onEdited: function(value) {
                root.controlCursor = control.name
                controlsList.forceActiveFocus()
                root.queueValue(control.name, value)
              }
            }
          }
          Text {
            Layout.fillWidth: true
            Layout.minimumHeight: Commons.Style.space(28)
            text: root.confirmingReset ? "Tab Choose · Enter Activate\nEsc Cancel"
              : controlsList.activeFocus ? "j/k Move · gg/G Ends · R Reset all\n" + root.controlHint(root.controls[controlsList.currentIndex])
              : "Tab Controls\nC Hide · M Mirror · Esc Close"
            color: Commons.Color.muted
            font.pixelSize: Commons.Style.space(12)
            wrapMode: Text.Wrap
          }
        }
      }
      Text {
        visible: text.length > 0
        Layout.fillWidth: true
        text: root.restoreError
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: Commons.Color.urgent
      }
      Text {
        visible: !root.showControls
        Layout.fillWidth: true
        text: "C Controls · M Mirror · Esc Close"
        color: Commons.Color.muted
        font.pixelSize: Commons.Style.space(12)
      }
    }
  }
}
