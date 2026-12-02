import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../../panels/tailscale" as Tailscale
import "../../panels/tailscale/Model.js" as Model

// Adapted from Omarchy v4.5.0 (MIT, Copyright (c) David Heinemeier Hansson).
Panel {
  id: root

  moduleName: "mirroros.tailscale"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string userName: Quickshell.env("USER") || ""
  readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ""
  property string unit: "unknown"
  property var state: Model.snapshot("unknown", "", "", "")
  property string vpn: "unknown"
  property string pending: ""
  property string exitTarget: ""
  property string feedback: ""
  property string statusJson: ""
  property string prefsJson: ""
  property int readsPending: 0
  property bool authOpened: false
  property bool authTimedOut: false
  property int cursor: -1
  property string peerQuery: ""
  property var copyPeer: null
  property int copyIndex: 0
  property string pendingCopyKey: ""
  property string copiedPeerKey: ""
  readonly property var copyOptions: copyPeer ? Model.copyOptionsFor(copyPeer) : []
  readonly property color foreground: barForeground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: Style.font.family
  readonly property var actionRows: Model.rows(unit, state, vpn)
  readonly property var controls: actionRows.filter(function(row) { return row.action && row.action !== "exit" && !row.peer })
  readonly property var exits: actionRows.filter(function(row) { return row.action === "exit" })
  readonly property string exitMessage: actionRows.some(function(row) { return row.text === "Disconnect the VPN to change the exit node" })
    ? "Disconnect the VPN to change the exit node" : actionRows.some(function(row) { return row.text === "VPN state unavailable" })
    ? "VPN state unavailable" : ""
  readonly property var filteredPeers: {
    var query = peerQuery.trim().toLowerCase()
    return state.machines.filter(function(peer) {
      return !query || (peer.name + " " + peer.dns + " " + peer.ips.join(" ")).toLowerCase().indexOf(query) !== -1
    })
  }
  readonly property int peerOffset: controls.length + exits.length
  readonly property string statusLabel: Model.label(unit, state)
  readonly property bool reading: unitProc.running || readsPending > 0
  readonly property var vpnCommand: ["timeout", "5", "nmcli", "-g", "TYPE", "connection", "show", "--active"]

  function refresh() {
    if (!reading && pending !== "start" && pending !== "stop") unitProc.running = true
  }

  function setSnapshot(rawStatus, rawPrefs) {
    var next = Model.snapshot(unit, rawStatus, rawPrefs, userName)
    if (JSON.stringify(state) !== JSON.stringify(next)) state = next
  }

  function finishRead() {
    readsPending--
    if (!readsPending) setSnapshot(statusJson, prefsJson)
  }

  function checkVpn() {
    if (!vpnProc.running) vpnProc.running = true
  }

  function copyDetails(peer, value) {
    if (pending || copyProc.running || !peer || !value) return
    pendingCopyKey = peer.key
    copiedPeerKey = ""
    copyProc.command = Model.command("copy", userName, value)
    copyProc.running = true
  }

  function actionBusy(action) {
    return !!pending && !(pending === "login" && action === "stop")
  }

  function run(action, value) {
    if (!action || actionBusy(action) || (action === "login" && loginProc.running)) return
    if (!Model.actions(unit, state, vpn)[action]) return
    feedback = ""
    if (action === "exit") {
      pending = action
      exitTarget = value
      exitVpnProc.running = true
      return
    }
    var argv = Model.command(action, userName, value)
    if (!argv.length) return
    var cancelLogin = pending === "login" && action === "stop"
    pending = action
    if (cancelLogin) {
      authTimer.stop()
      loginProc.running = false
    }
    if (action === "login") {
      authOpened = false
      authTimedOut = false
      authTimer.restart()
      loginProc.command = argv
      loginProc.running = true
    } else {
      actionProc.command = argv
      actionProc.running = true
    }
  }

  function finishAction(message) {
    feedback = message
    pending = ""
    refresh()
  }

  function maybeOpenLogin(line) {
    if (pending !== "login" || authOpened) return
    var argv = Model.browserCommand(line)
    if (!argv.length) return
    authOpened = true
    authTimer.stop()
    browserProc.command = argv
    browserProc.running = true
  }

  function moveCursor(delta) {
    var count = peerOffset + filteredPeers.length
    var next = cursor < 0 && delta < 0 ? count - 1 : cursor + delta
    if (next >= 0 && next < count) cursor = next
  }

  Component.onCompleted: refresh()
  onOpenedChanged: if (opened) {
    cursor = -1
    feedback = ""
    refresh()
    if (unit === "active") checkVpn()
  }
  onUnitChanged: {
    if (unit !== "active") {
      vpn = "unknown"
      setSnapshot("", "")
    } else if (opened) checkVpn()
  }
  onActionRowsChanged: if (cursor >= peerOffset + filteredPeers.length) cursor = -1

  function openCopyMenuFor(peer, row) {
    if (!peer || !panel.loadedContent) return
    var popup = panel.loadedContent.sharedCopyPopup
    var point = row.mapToItem(panel.loadedContent, 0, 0)
    copyPeer = peer
    copyIndex = 0
    popup.x = Math.max(0, Math.min(panel.loadedContent.width - popup.width, point.x + row.width - popup.width))
    var below = point.y + row.height
    popup.y = Math.max(0, Math.min(panel.loadedContent.height - popup.height,
      below + popup.height <= panel.loadedContent.height ? below : point.y - popup.height))
    popup.open()
  }

  Timer {
    interval: root.opened ? 2000 : 5000
    running: true
    repeat: true
    onTriggered: {
      root.refresh()
      if (root.opened && root.unit === "active") root.checkVpn()
    }
  }

  Timer {
    id: copyIndicatorTimer
    interval: 1000
    onTriggered: root.copiedPeerKey = ""
  }

  Process {
    id: copyProc
    onExited: function(code) {
      if (code !== 0 || !root.opened) return
      root.copiedPeerKey = root.pendingCopyKey
      copyIndicatorTimer.restart()
    }
  }

  Process {
    id: unitProc
    command: ["timeout", "5", "systemctl", "show", "--property=ActiveState", "--value", "tailscaled.service"]
    stdout: StdioCollector { id: unitOutput }
    onExited: function(code) {
      if (root.pending === "start" || root.pending === "stop") return
      root.unit = code === 0 ? Model.unitState(unitOutput.text) : "unknown"
      var commands = Model.queries(root.unit)
      if (!commands.length) return
      root.readsPending = 2
      statusProc.command = commands[0]
      statusProc.running = true
      prefsProc.command = commands[1]
      prefsProc.running = true
    }
  }

  Process {
    id: statusProc
    stdout: StdioCollector { id: statusOutput }
    onExited: function(code) {
      root.statusJson = statusOutput.text
      root.finishRead()
    }
  }

  Process {
    id: prefsProc
    stdout: StdioCollector { id: prefsOutput }
    onExited: function(code) {
      root.prefsJson = code === 0 ? prefsOutput.text : ""
      root.finishRead()
    }
  }

  Process {
    id: vpnProc
    command: root.vpnCommand
    stdout: StdioCollector { id: vpnOutput }
    onExited: function(code) {
      if (root.pending !== "exit") root.vpn = root.unit === "active" ? Model.vpnState(code, vpnOutput.text) : "unknown"
    }
  }

  Process {
    id: exitVpnProc
    command: root.vpnCommand
    stdout: StdioCollector { id: exitVpnOutput }
    onExited: function(code) {
      root.vpn = root.unit === "active" ? Model.vpnState(code, exitVpnOutput.text) : "unknown"
      if (!Model.actions(root.unit, root.state, root.vpn).exit) {
        root.finishAction(root.vpn === "active" ? "Disconnect the VPN to change the exit node" : "Could not change the exit node")
        return
      }
      actionProc.command = Model.command("exit", root.userName, root.exitTarget)
      actionProc.running = true
    }
  }

  Process {
    id: actionProc
    onExited: function(code) {
      if (root.pending === "stop" && code === 0) {
        root.unit = "stopped"
        var argv = Model.discardCommand(root.runtimeDir)
        if (!argv.length) {
          root.finishAction("Could not discard the exit-node pause")
          return
        }
        discardProc.command = argv
        discardProc.running = true
        return
      }
      root.finishAction(code === 0 ? "" : "Could not complete the Tailscale action")
    }
  }

  Process {
    id: discardProc
    onExited: function(code) { root.finishAction(code === 0 ? "" : "Could not discard the exit-node pause") }
  }

  Timer {
    id: authTimer
    interval: 15000
    onTriggered: {
      root.authTimedOut = true
      loginProc.running = false
    }
  }

  Process {
    id: loginProc
    stdout: SplitParser { onRead: function(data) { root.maybeOpenLogin(data) } }
    stderr: SplitParser { onRead: function(data) { root.maybeOpenLogin(data) } }
    onExited: function(code) {
      if (root.pending !== "login") return
      authTimer.stop()
      if (root.authTimedOut || !root.authOpened) root.finishAction(!root.authTimedOut && code === 0 ? "" : "Could not get a Tailscale login link")
      else root.finishAction(code === 0 ? root.feedback : "Could not complete Tailscale login")
    }
  }

  Process {
    id: browserProc
    onExited: function(code) {
      if (code === 0) root.close()
      else root.feedback = "Could not open a web browser"
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: "Tailscale · " + root.statusLabel
    iconComponent: Component {
      Tailscale.TailscaleIcon {
        iconSize: button.iconSize
        color: root.state.exitActive ? Commons.Color.bar.active : root.barForeground
        opacity: root.state.state === "connected" ? 1 : 0.45
      }
    }
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(560))

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias sharedCopyPopup: sharedCopyPopup
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      blocked: sharedCopyPopup.opened || peerSearch.activeFocus
      onMoveRequested: function(dx, dy) { if (dy) root.moveCursor(dy) }
      onActivateRequested: {
        var cursor = root.cursor
        if (cursor < 0) return
        if (cursor < root.controls.length) root.run(root.controls[cursor].action)
        else if (cursor < root.peerOffset) root.run("exit", root.exits[cursor - root.controls.length].value)
        else if (peerList.currentItem) peerList.currentItem.openCopyMenu()
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "/" && peerSearch.visible) peerSearch.forceActiveFocus()
        var peer = root.filteredPeers[root.cursor - root.peerOffset]
        if (!peer) return
        if (t === "n" || t === "N") root.copyDetails(peer, peer.name)
        else if ((t === "c" || t === "C") && peer.ips.length) root.copyDetails(peer, peer.ips[0])
        else if ((t === "d" || t === "D") && peer.dns) root.copyDetails(peer, peer.dns)
      }

      function reveal(item) {
        var y = item.mapToItem(column, 0, 0).y
        if (y < panelFlick.contentY) panelFlick.contentY = y
        else if (y + item.height > panelFlick.contentY + panelFlick.height)
          panelFlick.contentY = Math.min(y, y + item.height - panelFlick.height)
      }

      Connections {
        target: root
        function onOpenedChanged() {
          if (root.opened) {
            peerSearch.text = ""
            panelFlick.contentY = 0
            peerList.rememberedY = 0
            peerList.positionViewAtBeginning()
          } else sharedCopyPopup.close()
        }
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          PanelHero {
            id: hero
            width: parent.width
            title: root.state.selfName || "Tailscale"
            meta: root.statusLabel + (root.unit === "active" && !root.state.operator ? " · Read-only" : "")
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: root.unit === "active" ? 1.0 : 0.5
            iconComponent: Component {
              Tailscale.TailscaleIcon {
                iconSize: Style.font.display
                color: root.foreground
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: !!text
            width: parent.width
            text: root.feedback || (root.pending === "login" ? "Waiting for Tailscale login…" : root.pending ? "Working…" : "")
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Column {
            visible: root.controls.length > 0
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: root.controls
              delegate: Item {
                id: actionRow
                required property int index
                required property var modelData
                readonly property bool serviceAction: modelData.action === "start" || modelData.action === "stop"
                readonly property bool toggleAction: serviceAction || modelData.action === "connect" || modelData.action === "disconnect"
                readonly property bool hasCursor: root.cursor === index
                width: parent.width
                implicitHeight: Math.max(actionLabels.implicitHeight, toggleAction ? actionSwitch.implicitHeight : actionButton.implicitHeight)
                onHasCursorChanged: if (hasCursor) keyCatcher.reveal(actionRow)

                Column {
                  id: actionLabels
                  anchors.left: parent.left
                  anchors.right: actionRow.toggleAction ? actionSwitch.left : actionButton.left
                  anchors.rightMargin: Style.space(12)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Text {
                    text: actionRow.serviceAction ? "SERVICE" : "TAILNET"
                    textFormat: Text.PlainText
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: actionRow.serviceAction ? (root.unit === "active" ? "Running" : "Stopped")
                      : actionRow.modelData.action === "allow" ? "Read-only access"
                      : actionRow.modelData.action === "login" ? "Login required" : root.statusLabel
                    textFormat: Text.PlainText
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }

                ToggleSwitch {
                  id: actionSwitch
                  visible: actionRow.toggleAction
                  checked: actionRow.serviceAction ? root.unit === "active" : root.state.state === "connected"
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  busy: root.actionBusy(actionRow.modelData.action)
                  foreground: root.foreground
                  hasCursor: actionRow.hasCursor
                  Accessible.role: Accessible.CheckBox
                  Accessible.name: actionRow.modelData.text
                  Accessible.checked: checked
                  Accessible.onPressAction: if (!busy) root.run(actionRow.modelData.action)
                  onHovered: function(isHovered) { if (isHovered) root.cursor = actionRow.index }
                  onToggled: root.run(actionRow.modelData.action)

                  PanelToolTip {
                    visible: actionSwitch.containsMouse
                    text: actionRow.modelData.text
                    fontFamily: root.fontFamily
                  }
                }

                Button {
                  id: actionButton
                  visible: !actionRow.toggleAction
                  anchors.right: parent.right
                  // Align the button edge with the switch track, not its focus ring.
                  anchors.rightMargin: actionSwitch.cursorPad
                  anchors.verticalCenter: parent.verticalCenter
                  enabled: !root.pending
                  bordered: true
                  text: actionRow.modelData.text
                  foreground: root.foreground
                  hasCursor: actionRow.hasCursor
                  onHovered: function(isHovered) { if (isHovered) root.cursor = actionRow.index }
                  onClicked: root.run(actionRow.modelData.action)
                }
              }
            }
          }

          PanelSeparator {
            visible: root.exits.length > 0 || !!root.exitMessage
            foreground: root.foreground
          }

          Column {
            visible: root.exits.length > 0 || !!root.exitMessage
            width: parent.width
            spacing: Style.space(10)

            ExitNodeRow {
              visible: !!peer
              width: parent.width
              peer: root.exits.length ? root.exits[0] : null
            }

            PanelSectionHeader {
              visible: root.exits.length > 1 || !!root.exitMessage
              text: "EXIT NODES"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Text {
              visible: !!text
              width: parent.width
              text: root.exitMessage
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
            }

            Column {
              id: exitNodeColumn
              width: parent.width
              spacing: Style.space(6)

              Repeater {
                model: root.exits.slice(1)
                ExitNodeRow {
                  required property var modelData
                  required property int index
                  width: exitNodeColumn.width
                  peer: modelData
                  rowIndex: index + 1
                }
              }
            }
          }

          PanelSeparator {
            visible: root.state.state === "connected" || root.state.state === "disconnected"
            foreground: root.foreground
          }

          Column {
            visible: root.state.state === "connected" || root.state.state === "disconnected"
            width: parent.width
            spacing: Style.space(10)

            PanelSectionHeader {
              text: root.state.machines.length ? "MACHINES (" + root.filteredPeers.length + ")" : "MACHINES"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            TextField {
              id: peerSearch
              visible: root.state.machines.length > 8
              width: parent.width
              foreground: root.foreground
              placeholderText: "Search machines"
              // Clear hidden queries so machines are not silently filtered out.
              onVisibleChanged: if (!visible && text !== "") text = ""
              onTextChanged: {
                root.peerQuery = text
                root.cursor = -1
                peerList.rememberedY = 0
                peerList.positionViewAtBeginning()
              }
              onAccepted: {
                if (root.filteredPeers.length) root.cursor = root.peerOffset
                keyCatcher.forceActiveFocus()
              }
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Down) {
                  if (root.filteredPeers.length) root.cursor = root.peerOffset
                  keyCatcher.forceActiveFocus()
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Up) {
                  // Unhandled Up propagates past the field and moves the
                  // panel's section cursor out from under the query.
                  keyCatcher.forceActiveFocus()
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Escape) {
                  if (peerSearch.text !== "") peerSearch.text = ""
                  else keyCatcher.forceActiveFocus()
                  event.accepted = true
                }
              }
            }

            Text {
              // Only claim an empty tailnet once a full peer fetch has
              // answered; before that the panel is simply still loading.
              visible: root.state.machines.length === 0
              width: parent.width
              text: "No machines found on this tailnet"
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              horizontalAlignment: Text.AlignHCenter
            }

            Text {
              visible: root.state.machines.length > 0 && root.filteredPeers.length === 0
              width: parent.width
              text: "No matching machines"
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              horizontalAlignment: Text.AlignHCenter
            }

            // Virtualized: only the visible slice of the tailnet exists as
            // delegates, and rows are pooled instead of destroyed on refresh.
            ListView {
              id: peerList
              visible: root.filteredPeers.length > 0
              width: parent.width
              height: Math.min(contentHeight, Style.space(300))
              clip: true
              spacing: Style.space(6)
              model: root.filteredPeers
              reuseItems: true
              currentIndex: root.cursor >= root.peerOffset ? root.cursor - root.peerOffset : -1
              onCurrentIndexChanged: if (currentIndex >= 0) {
                positionViewAtIndex(currentIndex, ListView.Contain)
                rememberPosition()
                keyCatcher.reveal(peerList)
              }
              boundsBehavior: Flickable.StopAtBounds
              flickableDirection: Flickable.VerticalFlick
              interactive: contentHeight > height
              // Qt resets contentY whenever a JS-array model is reassigned,
              // and any poll where a peer changed publishes a new array — so
              // without this a background refresh scrolls the list to the top
              // under the user's finger. Remember the position the user (or
              // keyboard cursor) chose and put it back; filter changes and
              // panel opens reset it explicitly instead.
              property real rememberedY: 0
              function rememberPosition() { rememberedY = contentY }
              onContentYChanged: if (moving || dragging) rememberedY = contentY
              onModelChanged: contentY = Math.max(0, Math.min(rememberedY, Math.max(0, contentHeight - height)))
              Controls.ScrollBar.vertical: Controls.ScrollBar {
                policy: Controls.ScrollBar.AsNeeded
                onPressedChanged: if (!pressed) peerList.rememberPosition()
              }

              delegate: PeerRow {
                required property var modelData
                required property int index
                width: peerList.width
                peer: modelData
                rowIndex: index
              }
            }
          }
        }
      }

      Controls.Popup {
        id: sharedCopyPopup
        parent: keyCatcher
        width: Math.min(keyCatcher.width, Style.space(280))
        popupType: Controls.Popup.Item
        padding: 0
        modal: false
        focus: true
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
        function choose(option) {
          if (option) root.copyDetails(root.copyPeer, option.value)
          close()
        }
        function handleKey(event) {
          if (event.key === Qt.Key_Escape) {
            close()
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Down || event.text === "j") {
            root.copyIndex = Math.min(root.copyOptions.length - 1, root.copyIndex + 1)
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Up || event.text === "k") {
            root.copyIndex = Math.max(0, root.copyIndex - 1)
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            choose(root.copyOptions[root.copyIndex])
            event.accepted = true
          }
        }
        onOpenedChanged: {
          if (opened) {
            Qt.callLater(function() { sharedCopyContent.forceActiveFocus() })
          } else if (root.opened) {
            Qt.callLater(function() { keyCatcher.forceActiveFocus() })
          }
        }
        background: BorderSurface {
          color: Commons.Color.popups.background
          borderSpec: panel.borderSpec
          radius: Style.cornerRadius
        }

        contentItem: Column {
          id: sharedCopyContent
          width: parent.width
          focus: true
          Keys.priority: Keys.BeforeItem
          Keys.onPressed: function(event) { sharedCopyPopup.handleKey(event) }

          Repeater {
            model: root.copyOptions
            CopyChoice {
              required property var modelData
              required property int index
              width: parent.width
              label: modelData.kind + ": " + modelData.value
              selected: root.copyIndex === index
              onHovered: root.copyIndex = index
              onChosen: sharedCopyPopup.choose(modelData)
            }
          }
        }
      }
    }
  }

  component PeerRow: CursorSurface {
    id: peerRow
    property var peer: null
    property int rowIndex: 0
    readonly property string peerName: peer ? peer.name : ""
    readonly property string peerIp: peer && peer.ips.length ? peer.ips[0] : ""
    readonly property string peerDns: peer ? peer.dns : ""
    readonly property bool offline: !!peer && peer.offline
    hasCursor: root.cursor === root.peerOffset + rowIndex
    foreground: root.foreground

    implicitHeight: Math.max(peerContent.implicitHeight, copyButton.implicitHeight) + Style.spacing.rowPaddingX

    function openCopyMenu() {
      root.openCopyMenuFor(peer, peerRow)
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      hoverEnabled: true
      cursorShape: Qt.ArrowCursor
      onContainsMouseChanged: if (containsMouse) root.cursor = root.peerOffset + peerRow.rowIndex
    }

    RowLayout {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: Model.osIcon(peer ? peer.os : "")
        color: peerRow.offline ? root.dim : root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }

      ColumnLayout {
        id: peerContent
        Layout.fillWidth: true
        spacing: Style.space(1)

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: peerRow.peerName + (peerRow.offline ? " · offline" : "")
          color: peerRow.offline ? root.dim : root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          Layout.fillWidth: true
          text: {
            var parts = []
            if (peerRow.peerIp !== "") parts.push(peerRow.peerIp)
            if (peerRow.peerDns !== "") parts.push(peerRow.peerDns)
            return parts.join(" · ")
          }
          color: root.dim
          opacity: peerRow.offline ? 0.75 : 1
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      PanelActionButton {
        id: copyButton
        iconText: peerRow.peer && root.copiedPeerKey === peerRow.peer.key ? "✓" : "󰆏"
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: !!peerRow.peer && !root.pending
        tooltipText: "Copy machine details"
        Layout.alignment: Qt.AlignVCenter
        onClicked: peerRow.openCopyMenu()
      }
    }
  }

  component CopyChoice: CursorSurface {
    id: copyChoice
    signal chosen()
    signal hovered()
    property string label: ""
    property bool selected: false

    visible: enabled
    foreground: root.foreground
    hasCursor: selected
    implicitHeight: Style.space(48)
    radius: 0

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: copyChoice.hovered()
      onClicked: copyChoice.chosen()
    }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(12)
      spacing: Style.space(10)

      Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: copyChoice.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      Text {
        text: "󰆏"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.alignment: Qt.AlignVCenter
      }
    }
  }

  component ExitNodeRow: CursorSurface {
    id: exitNodeRow
    property var peer: null
    property int rowIndex: 0
    readonly property bool activeExitNode: !!peer && peer.selected
    readonly property bool settingExitNode: !!peer && root.pending === "exit" && root.exitTarget === peer.value
    readonly property string peerName: peer ? peer.text : ""
    readonly property bool direct: !!peer && peer.value === ""
    readonly property string actionTooltip: direct ? "Use your current connection" : "Use this exit node"

    hasCursor: root.cursor === root.controls.length + rowIndex
    current: activeExitNode || settingExitNode
    enabled: !!peer && !root.pending
    onHasCursorChanged: if (visible && hasCursor && panel.loadedContent) panel.loadedContent.reveal(exitNodeRow)
    foreground: root.foreground

    implicitHeight: exitNodeInner.implicitHeight + Style.spacing.xl

    RowLayout {
      id: exitNodeInner
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(6)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(8)

      Text {
        id: exitNodeGlyph
        textFormat: Text.PlainText
        text: exitNodeRow.direct ? "󰖟" : "󱇢"
        color: exitNodeRow.activeExitNode || exitNodeRow.settingExitNode ? root.foreground : root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        Layout.preferredWidth: Style.space(22)
        horizontalAlignment: Text.AlignHCenter

        NumberAnimation on rotation {
          running: exitNodeRow.settingExitNode && !Style.reduceMotion
          from: 0
          to: 360
          duration: Style.duration(900)
          loops: Animation.Infinite
        }

        onRotationChanged: if (!exitNodeRow.settingExitNode && rotation !== 0) rotation = 0
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(2)

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: exitNodeRow.peerName
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: exitNodeRow.activeExitNode
          elide: Text.ElideRight
        }

        Text {
          visible: exitNodeRow.direct
          Layout.fillWidth: true
          text: "Use your current connection"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      Text {
        visible: exitNodeRow.activeExitNode
        text: "✓"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.icon
        Layout.preferredWidth: Math.round(Math.max(Style.space(22), font.pixelSize + Style.spacing.sm * 2)) | 1
        horizontalAlignment: Text.AlignHCenter
      }
    }

    MouseArea {
      id: exitNodeMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: root.cursor = root.controls.length + exitNodeRow.rowIndex
      onClicked: root.run("exit", exitNodeRow.peer.value)
    }

    PanelToolTip {
      visible: exitNodeRow.actionTooltip !== "" && exitNodeMouse.containsMouse
      text: exitNodeRow.actionTooltip
      fontFamily: root.fontFamily
    }
  }
}
