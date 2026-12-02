import QtQuick

// Adapted from Omarchy v4.5.0 (MIT, Copyright (c) David Heinemeier Hansson).
Item {
  id: root

  required property real iconSize
  required property color color

  implicitWidth: iconSize
  implicitHeight: iconSize

  readonly property real dotSize: Math.max(2, iconSize * 0.24)
  readonly property real step: (iconSize - dotSize) / 2

  Repeater {
    model: 9
    delegate: Rectangle {
      required property int index
      x: (index % 3) * root.step
      y: Math.floor(index / 3) * root.step
      width: root.dotSize
      height: width
      radius: width / 2
      color: root.color
      opacity: index >= 3 && index < 6 ? 1 : 0.24
    }
  }
}
