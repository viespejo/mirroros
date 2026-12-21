import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import qs.Commons as Commons
import qs.Ui as Ui
import "Controls.js" as Controls

ColumnLayout {
  id: root

  required property var control
  property bool hasCursor: false
  signal edited(int value)
  signal menuClosed()
  opacity: enabled ? 1 : 0.55
  spacing: Commons.Style.space(4)

  function openMenu() {
    choices.forceActiveFocus()
    choices.popup.open()
  }

  RowLayout {
    Layout.fillWidth: true
    Text {
      id: label
      Layout.fillWidth: true
      text: root.control.label + (root.control.inactive ? " (locked)" : "")
      textFormat: Text.PlainText
      color: root.hasCursor ? Commons.Color.accent : Commons.Color.foreground
      font.bold: root.hasCursor
      elide: Text.ElideRight
      TapHandler {
        enabled: Controls.changed(root.control)
        onDoubleTapped: root.edited(root.control.default)
      }
      HoverHandler { id: labelHover }
      QQC.ToolTip.visible: labelHover.hovered && label.truncated
      QQC.ToolTip.text: label.text
    }
    Rectangle {
      visible: Controls.changed(root.control)
      implicitWidth: 6
      implicitHeight: 6
      radius: 3
      color: Commons.Color.accent
    }
    Text {
      visible: slider.visible
      text: slider.liveValue
      color: Commons.Color.muted
    }
    Ui.ToggleSwitch {
      visible: root.control.type === "bool"
      checked: root.control.value === 1
      onToggled: root.edited(checked ? 0 : 1)
    }
    Ui.Button {
      text: "↶"
      tooltipText: "Reset to driver default (r)"
      Accessible.name: "Reset " + root.control.label + " to driver default"
      visible: Controls.changed(root.control)
      horizontalPadding: Commons.Style.space(5)
      verticalPadding: 0
      onClicked: root.edited(root.control.default)
    }
  }

  Ui.PanelSlider {
    id: slider
    Layout.fillWidth: true
    visible: root.control.type === "int"
    integer: true
    wheelEnabled: false
    minimum: root.control.min
    maximum: root.control.max
    step: root.control.step
    value: root.control.value
    fillColor: Commons.Color.accent
    onReleased: function(value) { root.edited(value) }
  }

  QQC.ComboBox {
    id: choices
    Layout.fillWidth: true
    focusPolicy: Qt.NoFocus
    wheelEnabled: false
    visible: root.control.type === "menu"
    model: root.control.options
    textRole: "label"
    valueRole: "value"
    currentIndex: root.control.options.findIndex(option => option.value === root.control.value)
    palette.button: Commons.Color.background
    palette.buttonText: Commons.Color.foreground
    palette.base: Commons.Color.background
    palette.text: Commons.Color.foreground
    palette.highlight: Commons.Color.accent
    palette.highlightedText: Commons.Color.background
    onActivated: function(index) { root.edited(root.control.options[index].value) }
  }

  Connections {
    target: choices.popup
    function onClosed() { root.menuClosed() }
  }
}
