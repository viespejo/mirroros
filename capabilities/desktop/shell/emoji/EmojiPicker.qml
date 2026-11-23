pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "EmojiSearch.js" as EmojiSearch
import "EmojiCatalog.js" as EmojiCatalog

// Adapted from Omarchy 2eb7eb320a4eb03a721cbaf3fb3af1bc726404d6
// shell/plugins/emojis/Emojis.qml (MIT, Copyright (c) David Heinemeier
// Hansson). The clipboard picker's FilterInput, focus and pointer patterns
// replace the plugin host, OMARCHY_PATH and the insert helper. The bundled
// catalog and its Spanish keywords are read beside this file; search ignores
// case and Spanish accents. Enter copies the exact sequence with wl-copy and
// closes; nothing is pasted or typed.
Item {
  id: root

  property bool opened: false
  property string filterText: ""
  property int selectedIndex: -1
  property bool copying: false
  property bool copyFailed: false
  property var englishEmojis: []
  property var spanishKeywords: []
  readonly property var emojis: EmojiCatalog.withKeywords(root.englishEmojis, root.spanishKeywords)
  readonly property var rows: EmojiSearch.filterEmojis(root.emojis, EmojiCatalog.fold(root.filterText), root.emojis.length)
  readonly property var activeRow: root.selectedIndex >= 0 && root.selectedIndex < root.rows.length
    ? root.rows[root.selectedIndex] : null
  readonly property color background: Commons.Color.menu.background
  readonly property color foreground: Commons.Color.menu.text
  readonly property color selectedBackground: Commons.Color.menu.selectedBackground
  readonly property color selectedText: Commons.Color.menu.selectedText
  readonly property string emojiFamily: "Noto Color Emoji"
  readonly property int contentMargin: Style.spacing.panelPadding
  readonly property int headerHeight: Math.max(Style.space(34), Style.font.title + Style.spacing.controlPaddingY * 2)
  readonly property int cellWidth: Math.max(Style.space(44), Style.font.display + Style.spacing.md)
  readonly property int cellHeight: Math.max(Style.space(44), Style.font.display + Style.spacing.md)
  readonly property int columns: Math.max(1, Math.floor(resultGrid.width / root.cellWidth))
  readonly property int visibleRows: Math.max(1, Math.floor(resultGrid.height / root.cellHeight))

  function open() {
    if (root.opened) return
    root.filterText = ""
    filterInput.text = ""
    root.selectedIndex = root.rows.length ? 0 : -1
    root.copyFailed = false
    pointerGate.reset()
    root.opened = true
    Qt.callLater(function() { filterInput.forceActiveFocus() })
  }

  function close() {
    root.opened = false
    root.copyFailed = false
    root.filterText = ""
    filterInput.text = ""
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function setFilter(value) {
    root.filterText = value
    if (filterInput.text !== value) filterInput.text = value
    root.selectedIndex = root.rows.length ? 0 : -1
    root.copyFailed = false
    pointerGate.reset()
    resultGrid.positionViewAtBeginning()
  }

  function select(value, absolute) {
    if (!root.rows.length) return
    var next = absolute ? value : Math.max(0, root.selectedIndex) + value
    root.selectedIndex = Math.max(0, Math.min(root.rows.length - 1, next))
    pointerGate.reset()
    resultGrid.positionViewAtIndex(root.selectedIndex, GridView.Contain)
  }

  function activate() {
    if (root.copying || !root.activeRow) return
    root.copyFailed = false
    root.copying = true
    copyProcess.command = ["wl-copy", "--type", "text/plain", "--", root.activeRow.e]
    copyProcess.running = true
  }

  onRowsChanged: {
    if (!root.rows.length) root.selectedIndex = -1
    else if (root.selectedIndex < 0 || root.selectedIndex >= root.rows.length) root.selectedIndex = 0
  }

  Process {
    id: copyProcess
    onExited: function(code) {
      root.copying = false
      if (!root.opened) return
      if (code === 0) root.close()
      else root.copyFailed = true
    }
  }

  FileView {
    path: Quickshell.shellPath("emoji/emojis.json")
    printErrors: false
    onLoaded: root.englishEmojis = EmojiSearch.parseEmojis(text())
  }

  FileView {
    path: Quickshell.shellPath("emoji/emojis-es.json")
    printErrors: false
    onLoaded: root.spanishKeywords = EmojiCatalog.parseKeywords(text())
  }

  PointerMoveGate { id: pointerGate; referenceItem: card }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "mirroros-emoji"

    Rectangle { anchors.fill: parent; color: Commons.Color.menu.scrim }
    MouseArea { anchors.fill: parent; onClicked: root.close() }

    BorderSurface {
      id: card
      width: Math.min(Style.space(400), panel.width - Style.gapsOut * 2)
      height: Math.min(Style.space(500), panel.height - Style.gapsOut * 2)
      anchors.centerIn: parent
      radius: Style.cornerRadius
      color: root.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
      padding: root.contentMargin

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.close()
          } else if (event.key === Qt.Key_Left) root.select(-1, false)
          else if (event.key === Qt.Key_Right) root.select(1, false)
          else if (event.key === Qt.Key_Up) root.select(-root.columns, false)
          else if (event.key === Qt.Key_Down) root.select(root.columns, false)
          else if (event.key === Qt.Key_PageUp) root.select(-root.columns * root.visibleRows, false)
          else if (event.key === Qt.Key_PageDown) root.select(root.columns * root.visibleRows, false)
          else if (event.key === Qt.Key_Home) root.select(0, true)
          else if (event.key === Qt.Key_End) root.select(root.rows.length - 1, true)
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
              root.activate()
          } else {
            event.accepted = false
            return
          }
          event.accepted = true
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: Style.spacing.md

        Item {
          width: parent.width
          height: root.headerHeight
          FilterInput {
            id: filterInput
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            keyHandler: keyCatcher
            color: root.foreground
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.heading
            onTextChanged: if (text !== root.filterText) root.setFilter(text)
          }
          Text {
            anchors.fill: filterInput
            textFormat: Text.PlainText
            text: I18n.t("emojis.search")
            visible: !filterInput.text && !filterInput.preeditText
            color: root.foreground
            opacity: 0.58
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.heading
            verticalAlignment: Text.AlignVCenter
          }
        }

        Item {
          width: parent.width
          height: parent.height - root.headerHeight - Style.spacing.md

          GridView {
            id: resultGrid
            anchors.fill: parent
            clip: true
            model: root.rows
            cellWidth: root.cellWidth
            cellHeight: root.cellHeight
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
              id: cell
              required property int index
              required property var modelData
              width: root.cellWidth
              height: root.cellHeight
              radius: Style.cornerRadius
              color: index === root.selectedIndex ? root.selectedBackground : "transparent"

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: cell.modelData.e
                font.family: root.emojiFamily
                font.pixelSize: Style.font.display
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
              }
              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: function(mouse) {
                  if (pointerGate.moved(cell, mouse)) root.selectedIndex = cell.index
                }
                onClicked: {
                  root.selectedIndex = cell.index
                  root.activate()
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            visible: root.copyFailed || !root.rows.length
            text: root.copyFailed ? "Could not copy the emoji. Try again."
              : I18n.t("emojis.noMatches").arg(root.filterText)
            color: root.foreground
            font.family: Style.font.menuFamily
            font.pixelSize: Style.font.title
            wrapMode: Text.WordWrap
          }
        }
      }
    }
  }
}
