// SPDX-License-Identifier: MIT
// Adapted from ninepointlabs/omarchy-webcam Webcam.qml at 3d0477f.
// Copyright (c) 2026 Nine Point Labs
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "../../panels/camera" as Camera
import "../../panels/camera/Model.js" as Model

Panel {
  id: root

  moduleName: "mirroros.camera"
  readonly property var barContext: bar
  readonly property Camera.CameraState cameraState: barContext && barContext.shell ? barContext.shell.cameraState || null : null
  readonly property var cameras: cameraState ? cameraState.cameras : []
  readonly property string glyph: "\u{F05A0}"
  readonly property var typography: Style.font
  property string cursorKey: ""
  property bool handingOff: false
  readonly property int cursor: {
    var index = cameras.findIndex(function(camera) { return camera.key === cursorKey })
    return index >= 0 ? index : (cameras.length ? 0 : -1)
  }

  visible: cameras.length > 0
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: button.implicitHeight
  onVisibleChanged: if (!visible && opened) close()
  onOpenedChanged: if (opened) cursorKey = cameras.length ? cameras[0].key : ""

  function selectCamera(camera) {
    if (!cameraState || !cameraState.preview(camera)) return
    handingOff = true
    close()
  }

  Connections {
    target: root.cameraState
    function onPreviewFinished(success) {
      if (!root.handingOff) return
      root.handingOff = false
      if (!success && root.visible) root.open()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph
    active: !!root.cameraState && root.cameraState.previewRunning
    tooltipText: active ? "Camera · Preview open" : "Camera"
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(440))

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!dy) return
        var index = Model.moveCursor(root.cursor, dy, root.cameras.length)
        if (index < 0) return
        root.cursorKey = root.cameras[index].key
        reveal(index)
      }
      onActivateRequested: root.selectCamera(root.cameras[root.cursor])
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      function reveal(index) {
        var row = rows.itemAt(index)
        if (!row) return
        if (row.y < list.contentY) list.contentY = row.y
        else if (row.y + row.height > list.contentY + list.height)
          list.contentY = row.y + row.height - list.height
      }

      Flickable {
        id: list
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        Column {
          id: column
          width: list.width
          spacing: Style.space(6)

          PanelSectionHeader {
            text: "CAMERAS"
            foreground: root.barForeground
            fontFamily: root.typography.family
          }

          Text {
            width: parent.width
            visible: !!text
            text: root.cameraState ? root.cameraState.discoveryError || root.cameraState.actionError
              || (root.cameraState.busy ? "Working…" : "") : ""
            textFormat: Text.PlainText
            color: root.barForeground
            font.family: root.typography.family
            font.pixelSize: root.typography.bodySmall
            wrapMode: Text.WordWrap
          }

          Repeater {
            id: rows
            model: root.cameras

            delegate: CursorSurface {
              id: row
              required property var modelData
              required property int index
              width: column.width
              implicitHeight: Style.space(38)
              hasCursor: index === root.cursor
              foreground: root.barForeground
              enabled: !!root.cameraState && !root.cameraState.busy
              Accessible.role: Accessible.Button
              Accessible.name: "Preview " + modelData.label
              Accessible.onPressAction: if (enabled) root.selectCamera(modelData)

              Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(3)
                height: Style.space(18)
                radius: width / 2
                color: row.foreground
                visible: row.hasCursor
              }

              Text {
                anchors.fill: parent
                anchors.leftMargin: Style.space(16)
                anchors.rightMargin: Style.space(8)
                verticalAlignment: Text.AlignVCenter
                text: row.modelData.label
                textFormat: Text.PlainText
                color: root.barForeground
                font.family: root.typography.family
                font.pixelSize: root.typography.body
                font.bold: row.hasCursor
                elide: Text.ElideRight
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.cursorKey = row.modelData.key
                onClicked: root.selectCamera(row.modelData)
              }
            }
          }
        }
      }
    }
  }
}
