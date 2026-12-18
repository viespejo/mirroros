pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons

Item {
  id: root

  property var targetScreen: null
  property bool opened: false
  property var themes: []
  property string status: ""

  // Fixed scanner; argv supplies the installed paths. A missing thumbnail
  // does not drop a published theme from the catalog.
  readonly property string catalogScript: [
    "set -eu",
    "export LC_ALL=C",
    "shopt -s nullglob",
    "anchor=$1; owner=$2; helper=$3; base=usr/share/mirroros/themes",
    "for dir in \"${anchor%/}/$base\"/*; do",
    "  slug=${dir##*/}",
    "  [[ $slug =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || continue",
    "  trust() { bash \"${anchor%/}/$base/check-trusted-path\" \"$anchor\" \"$base/$slug/$1\" \"$owner\" file; }",
    "  trust .mirroros-manifest 2>/dev/null || continue",
    "  preview=; thumbnail=",
    "  for path in \"$dir\"/preview.* \"$dir\"/backgrounds/*; do",
    "    case ${path,,} in *.jpg|*.jpeg|*.png|*.gif|*.bmp|*.webp) ;; *) continue ;; esac",
    "    trust \"${path#\"$dir/\"}\" 2>/dev/null || continue",
    "    preview=$path; break",
    "  done",
    "  if [[ -n $preview ]]; then",
    "    while IFS= read -r -d '' image && IFS= read -r -d '' cached; do",
    "      if [[ $image == \"$preview\" ]]; then thumbnail=$cached; fi",
    "    done < <(bash \"$helper\" \"$dir\" \"$dir/backgrounds\")",
    "  fi",
    "  printf '%s\\0%s\\0' \"$slug\" \"$thumbnail\"",
    "done"
  ].join("\n")

  function open(): bool {
    if (opened) return true
    if (scanner.running || switcher.running) return false
    var screens = Quickshell.screens
    var monitor = Hyprland.focusedMonitor
    var screen = screens.find(function(output) { return monitor && output.name === monitor.name })
    targetScreen = screen || screens[0] || null
    if (!targetScreen) return false
    themes = []
    status = "Loading themes…"
    opened = true
    scanner.running = true
    Qt.callLater(list.forceActiveFocus)
    return true
  }

  function cancel() {
    opened = false
    targetScreen = null
  }

  function applySelected() {
    var theme = themes[list.currentIndex]
    if (!theme || switcher.running) return
    cancel()
    switcher.command = ["/usr/share/mirroros/themes/theme-set", theme.slug]
    switcher.running = true
  }

  Connections {
    target: Quickshell
    function onScreensChanged() {
      if (root.opened && Quickshell.screens.indexOf(root.targetScreen) < 0) root.cancel()
    }
  }

  Process {
    id: scanner
    command: ["bash", "-c", root.catalogScript, "theme-catalog", "/", "0",
      Quickshell.shellPath("services/wallpaper-thumbnails")]
    stdout: StdioCollector { id: catalogOutput; waitForEnd: true }
    stderr: StdioCollector { id: catalogError; waitForEnd: true }
    onExited: function(code) {
      if (catalogError.text) console.warn(catalogError.text)
      if (!root.opened) return
      var fields = catalogOutput.text.split("\u0000")
      var entries = []
      if (code !== 0 || fields.pop() !== "" || fields.length % 2 !== 0) {
        root.status = "Could not load themes"
        return
      }
      for (var i = 0; i < fields.length; i += 2) {
        if (/^[a-z0-9]+(-[a-z0-9]+)*$/.test(fields[i]))
          entries.push({ slug: fields[i], thumbnail: fields[i + 1] })
      }
      root.themes = entries
      list.currentIndex = entries.length ? 0 : -1
      root.status = entries.length ? "" : "No published themes found"
    }
  }

  Process {
    id: switcher
    stderr: StdioCollector { id: switchError; waitForEnd: true }
    stdout: StdioCollector { id: switchOutput; waitForEnd: true }
    onExited: function(code) {
      if (switchOutput.text) console.info(switchOutput.text)
      if (code !== 0 || switchError.text) console.warn("theme-set exited with status " + code + ": " + switchError.text)
    }
  }

  PanelWindow {
    screen: root.targetScreen
    visible: root.opened && !!root.targetScreen
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "mirroros-theme-picker"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.background
      opacity: 0.92
    }
    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel()
    }

    Text {
      anchors.bottom: list.top
      anchors.bottomMargin: 12
      anchors.horizontalCenter: list.horizontalCenter
      color: Commons.Color.foreground
      font.family: Commons.Style.fontFamily
      font.pixelSize: 20
      text: root.status || "Choose a theme"
    }

    ListView {
      id: list
      anchors.centerIn: parent
      width: Math.min(parent.width * 0.85, 900)
      height: Math.min(parent.height * 0.6, 300)
      orientation: ListView.Horizontal
      spacing: 12
      clip: true
      focus: true
      keyNavigationWraps: true
      model: root.themes
      Keys.onEscapePressed: root.cancel()
      Keys.onReturnPressed: root.applySelected()
      Keys.onEnterPressed: root.applySelected()

      delegate: Rectangle {
        id: card
        required property int index
        required property var modelData
        width: Math.min(list.width, 420)
        height: list.height
        color: Commons.Color.background
        border.width: 2
        border.color: list.currentIndex === index ? Commons.Color.accent : Commons.Color.muted

        Image {
          anchors.fill: parent
          anchors.margins: card.border.width
          source: card.modelData.thumbnail ? Commons.Util.fileUrl(card.modelData.thumbnail) : ""
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          clip: true
        }
        Rectangle {
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: card.border.width }
          height: label.implicitHeight + 16
          color: Commons.Color.background
          Text {
            id: label
            anchors.fill: parent
            anchors.margins: 8
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Commons.Color.foreground
            font.family: Commons.Style.fontFamily
            font.pixelSize: 16
            elide: Text.ElideRight
            text: card.modelData.slug
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            list.currentIndex = card.index
            root.applySelected()
          }
        }
      }
    }
  }
}
