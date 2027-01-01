import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../../panels/power/Model.js" as Model

// Adapted from Omarchy shell/plugins/panels/power/Panel.qml at v4.5.0
// (ac2690cd7be4f47e4a255f5e2e78d904d436b068) and the bar widget from
// 7075b61c6aaa5d8589f6e816867508fc96dc49d9 (MIT, Copyright (c) David Heinemeier
// Hansson). Changes: panel IPC lives in the bar (manageIpc false; no
// togglePercentage IPC); battery details come from the owned battery-status
// command; profiles are read through native PowerProfiles and written with
// `power-profile set <ac|battery> <profile>` so the power watcher keeps the
// choice per source; no system statistics process. MirrorOS keeps the
// provider-inventory unavailable glyph and reason, and shows a pending profile
// selection distinctly. MirrorOS adds the charge limit, health, 24-hour history
// and sleep readings (ADR 0059); the chart comes from Resources.qml, and the
// limit mark, the battery saver section and the section order from Omarchy
// 004bdadef.
Panel {
  id: root
  moduleName: "omarchy.power"
  manageIpc: false

  readonly property string powerProfileCommand: "/usr/share/mirroros/hardware/power-profile"
  readonly property string batteryStatusCommand: "/usr/share/mirroros/hardware/battery-status"
  readonly property var providers: bar ? bar.providers : null
  readonly property bool unavailable: providers && providers.ready && !providers.upowerAvailable
  readonly property bool inventoryUnknown: !providers || !providers.ready
  readonly property string batteryLimitCommand: "/usr/share/mirroros/hardware/battery-limit"
  property var batteryInfo: ({})
  // UPower's own readings, oldest first, and the time they are compared with.
  property var historyPoints: []
  property real now: 0
  readonly property var historyHours: Model.hourlyHistory(historyPoints, now)
  readonly property bool historyAvailable: historyHours.some(function(hour) { return hour.value !== null })
  readonly property string historyDevicePath: {
    var devices = UPower.devices.values
    for (var i = 0; i < devices.length; i++)
      if (devices[i].isLaptopBattery) return Model.historyPath(devices[i].nativePath)
    return ""
  }
  // A limit change runs until battery-limit exits; the switches keep showing
  // the state read from the kernel.
  property string pendingLimit: ""
  property bool limitFailed: false
  property bool refreshAgain: false
  property bool frameworkDriver: false
  readonly property bool limitSupported: batteryInfo.limit_supported === "1"
  readonly property string limitEnd: batteryInfo.limit_end ? Commons.I18n.formatNumber(Number(batteryInfo.limit_end)) : ""
  readonly property string limitStatus: Model.limitStatus(batteryInfo, discharging, UPower.onBattery)
  readonly property bool overLimit: {
    var device = UPower.displayDevice
    return Model.overLimit(batteryInfo, !!device && device.state === UPowerDeviceState.Charging, historyPoints, now)
  }
  readonly property var cursorSections: Model.cursorSections(batteryInfo)
  property string requestedSection: "profiles"
  readonly property string cursorSection: Model.cursorSection(requestedSection, cursorSections)
  property int profileIndex: 0
  property bool cursorActive: false
  // A profile selection runs until power-profile exits; it is shown apart from
  // the active profile and further selections are ignored meanwhile.
  property string pendingProfile: ""
  readonly property var profiles: {
    var list = ["power-saver", "balanced"]
    if (PowerProfiles.hasPerformanceProfile) list.push("performance")
    return list
  }
  readonly property string activeProfile: {
    var profile = PowerProfiles.profile
    if (profile === PowerProfile.PowerSaver) return "power-saver"
    if (profile === PowerProfile.Balanced) return "balanced"
    if (profile === PowerProfile.Performance) return "performance"
    return ""
  }
  readonly property bool showPercentage: setting("showPercentage", false) === true
  // With the percentage shown the button paints a text block wider than an
  // icon, so the open-panel mark takes the painted width instead of the
  // icon-sized fraction of the slot the fallback assumes.
  readonly property real openPanelIndicatorWidth: showPercentage && !button.vertical ? button.glyphPaintedWidth : 0
  readonly property bool batteryPresent: {
    var device = UPower.displayDevice
    return !!(device && device.isPresent)
  }

  function upowerStates() {
    return {
      Charging: UPowerDeviceState.Charging,
      Discharging: UPowerDeviceState.Discharging,
      FullyCharged: UPowerDeviceState.FullyCharged,
      PendingCharge: UPowerDeviceState.PendingCharge
    }
  }

  function selectProfileByDelta(delta) {
    profileIndex = Model.selectProfileIndex(profileIndex, delta, profiles)
  }

  function activateSelectedProfile() {
    if (profileIndex < 0 || profileIndex >= profiles.length) return
    setProfile(profiles[profileIndex])
  }

  function moveCursor(dx, dy) {
    if (dy !== 0) requestedSection = Model.moveSection(cursorSection, dy, cursorSections)
    else if (cursorSection === "profiles") selectProfileByDelta(dx)
  }

  function activateCursor() {
    if (cursorSection === "limit") toggleLimit()
    else if (cursorSection === "once") toggleFullOnce()
    else activateSelectedProfile()
  }

  function setLimit(action) {
    if (pendingLimit !== "" || limitProc.running) return
    limitFailed = false
    pendingLimit = action
    limitProc.command = [batteryLimitCommand, action]
    limitProc.running = true
  }

  function toggleLimit() {
    setLimit(batteryInfo.limit_state === "on" ? "off" : "on")
  }

  // Cancelling a one-time full charge turns the limit on again.
  function toggleFullOnce() {
    setLimit(batteryInfo.limit_state === "once" ? "on" : "once")
  }

  function batteryIcon() {
    var device = UPower.displayDevice
    return Model.batteryIcon(device, root.discharging, upowerStates())
  }

  function modeLabel() {
    var device = UPower.displayDevice
    return Model.modeLabel(device, root.discharging, upowerStates(), Commons.I18n.t)
  }

  function profileIcon(name) {
    return Model.profileIcon(name)
  }

  readonly property bool fullyCharged: {
    var device = UPower.displayDevice
    return device && device.isPresent && device.state === UPowerDeviceState.FullyCharged && !root.chargeThresholdActive
  }
  readonly property bool discharging: {
    var device = UPower.displayDevice
    return Model.discharging(device, UPower.onBattery, upowerStates())
  }
  readonly property bool chargeThresholdActive: {
    var device = UPower.displayDevice
    return Model.chargeThresholdActive(device, root.discharging, upowerStates())
  }
  readonly property bool batteryFull: fullyCharged || (!root.discharging && batteryFraction >= 1)
  readonly property bool batteryFlowIdle: batteryFull || chargeThresholdActive

  // 0..1 charge level, used by the visual progress bar.
  readonly property real batteryFraction: {
    var d = UPower.displayDevice
    return Model.batteryFraction(d)
  }

  readonly property bool charging: {
    var d = UPower.displayDevice
    return d && d.isPresent && !root.discharging && !root.batteryFlowIdle
  }

  readonly property color batteryFillColor: {
    return root.bar ? root.bar.foreground : Commons.Color.foreground
  }

  // Cute agent-flavored phrases shown in the hero status line, rotated on a
  // timer so the panel feels alive when current is flowing (either direction).
  readonly property var chargingPhrases: [
    Commons.I18n.t("power.chargingPhrase1"),
    Commons.I18n.t("power.chargingPhrase2"),
    Commons.I18n.t("power.chargingPhrase3"),
    Commons.I18n.t("power.chargingPhrase4"),
    Commons.I18n.t("power.chargingPhrase5"),
    Commons.I18n.t("power.chargingPhrase6"),
    Commons.I18n.t("power.chargingPhrase7"),
    Commons.I18n.t("power.chargingPhrase8"),
    Commons.I18n.t("power.chargingPhrase9")
  ]
  readonly property var onBatteryPhrases: [
    Commons.I18n.t("power.dischargingPhrase1"),
    Commons.I18n.t("power.dischargingPhrase2"),
    Commons.I18n.t("power.dischargingPhrase3"),
    Commons.I18n.t("power.dischargingPhrase4"),
    Commons.I18n.t("power.dischargingPhrase5"),
    Commons.I18n.t("power.dischargingPhrase6"),
    Commons.I18n.t("power.dischargingPhrase7"),
    Commons.I18n.t("power.dischargingPhrase8"),
    Commons.I18n.t("power.dischargingPhrase9")
  ]
  property int phraseIndex: 0

  // Whichever list is "active" given the current power state.
  readonly property var activePhrases: {
    if (fullyCharged || overLimit || limitStatus !== "") return []
    if (charging) return chargingPhrases
    if (discharging) return onBatteryPhrases
    return []
  }
  readonly property bool rotatingPhrases: activePhrases.length > 0

  // battery-status readings with their units, in the current language's
  // digits; the time is formatted by the model from minutes.
  function reading(raw) {
    return Model.localizeReading(raw, Commons.I18n.formatNumber)
  }

  readonly property string heroStatusText: {
    if (overLimit) return Commons.I18n.t("power.overLimit")
    if (limitStatus === "draining") return Commons.I18n.t("power.drainingToLimit").arg(limitEnd)
    if (limitStatus === "reached") return Commons.I18n.t("power.limitReached").arg(limitEnd)
    if (fullyCharged) return Commons.I18n.t("power.fullyCharged")
    if (rotatingPhrases) return activePhrases[phraseIndex % activePhrases.length]
    return modeLabel()
  }

  function refresh() {
    if (!batteryPresent) return

    if (!batteryProc.running) batteryProc.running = true
    else refreshAgain = true
  }

  function refreshHistory() {
    if (historyDevicePath !== "" && !historyProc.running) historyProc.running = true
  }

  function updateHistory(raw) {
    var points = Model.parseHistory(raw)
    if (points === null) return
    now = Date.now() / 1000
    historyPoints = points
  }

  function updateBattery(raw) {
    var next = Model.withUnits(Model.parseKeyValue(raw))
    // Keep last known good data if a refresh briefly returns nothing — happens
    // around AC plug/unplug events. Avoids the section collapsing mid-transition.
    if (Object.keys(next).length === 0) return
    now = Date.now() / 1000
    batteryInfo = next
  }

  function setProfile(profile) {
    if (!profile || pendingProfile !== "" || actionProc.running) return
    pendingProfile = String(profile)
    actionProc.command = [powerProfileCommand, "set", UPower.onBattery ? "battery" : "ac", pendingProfile]
    actionProc.running = true
  }

  function togglePercentage() {
    root.settings = Object.assign({}, root.settings, { showPercentage: !root.showPercentage })
    if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, root.settings)
  }

  onOpenedChanged: {
    if (opened) {
      if (!batteryPresent) {
        // Deferred: closing here writes the very property whose change
        // is being notified, which QML reports as a binding loop for
        // Panel.opened on every open attempt without a battery.
        Qt.callLater(function() { root.close() })
        return
      }

      refresh()
      refreshHistory()
      limitFailed = false
      requestedSection = "profiles"
      var idx = profiles.indexOf(activeProfile)
      profileIndex = idx >= 0 ? idx : 0
      cursorActive = false
    }
  }

  onActiveProfileChanged: {
    if (opened && !cursorActive) {
      var idx = profiles.indexOf(activeProfile)
      if (idx >= 0) profileIndex = idx
    }
  }

  onDischargingChanged: if (opened) refresh()
  onBatteryPresentChanged: if (!batteryPresent) close()

  visible: unavailable || inventoryUnknown || batteryPresent
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: visible ? button.implicitHeight : 0

  Process {
    id: batteryProc
    command: [root.batteryStatusCommand]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateBattery(text) }
    onRunningChanged: if (!running && root.refreshAgain) {
      root.refreshAgain = false
      Qt.callLater(root.refresh)
    }
  }

  // A low resolution would average the false 0% readings into the real ones.
  Process {
    id: historyProc
    command: ["busctl", "--system", "--json=short", "call", "org.freedesktop.UPower", root.historyDevicePath,
      "org.freedesktop.UPower.Device", "GetHistory", "suu", "charge", "86400", "10000"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.updateHistory(text) }
  }

  Process {
    id: limitProc
    property bool succeeded: false
    onStarted: succeeded = false
    onExited: function(exitCode) { succeeded = exitCode === 0 }
    onRunningChanged: if (!running) {
      root.limitFailed = !succeeded
      root.pendingLimit = ""
      root.refresh()
    }
  }

  // Same test as power-watch: only the Framework loads this driver.
  FileView {
    path: root.opened ? "/sys/module/cros_charge_control/initstate" : ""
    printErrors: false
    onLoaded: root.frameworkDriver = true
  }

  Process {
    id: actionProc
    onRunningChanged: if (!running) {
      root.pendingProfile = ""
      root.refresh()
    }
  }

  Timer { interval: 5000; running: root.opened; repeat: true; onTriggered: root.refresh() }
  Timer { interval: 60000; running: root.opened; repeat: true; onTriggered: root.refreshHistory() }

  // Rotate the status phrase while the panel is open and we're in a
  // rotating state (charging or on battery). The text swap is wrapped in a
  // fade so the changeover reads as one organism rather than a hard cut.
  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && root.rotatingPhrases
    repeat: true
    triggeredOnStart: false
    onTriggered: phraseSwap.restart()
  }

  SequentialAnimation {
    id: phraseSwap
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 0.0; duration: Style.duration(150); easing.type: Easing.OutCubic
    }
    ScriptAction {
      script: {
        var n = root.activePhrases.length
        if (n > 0) root.phraseIndex = (root.phraseIndex + 1) % n
      }
    }
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 1.0; duration: Style.duration(200); easing.type: Easing.OutCubic
    }
  }

  // If we leave a rotating state mid-swap, halt the animation and snap back
  // to full opacity so "FULLY CHARGED" is legible immediately rather than
  // appearing dimmed.
  Connections {
    target: root
    function onRotatingPhrasesChanged() {
      if (!root.rotatingPhrases) {
        phraseSwap.stop()
        if (panel.loadedContent) panel.loadedContent.heroStatus.opacity = 1.0
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.unavailable || root.inventoryUnknown ? "\uf071" : root.batteryIcon()
    labelText: !root.unavailable && !root.inventoryUnknown && root.showPercentage && !vertical
      ? Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%" : ""
    slotSize: Style.bar.iconSlot * (root.showPercentage && !vertical ? 2 : 1)
    tooltipText: root.inventoryUnknown
      ? "Power availability unknown: provider inventory failed or is still loading; restart the shell to retry."
      : (root.unavailable ? "Power unavailable: UPower has no bus service; install upower and check its D-Bus service registration." : "")
    onPressed: function(b) {
      if (root.unavailable || root.inventoryUnknown || !root.batteryPresent) return
      root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.batteryPresent
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias heroStatus: heroStatus
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dx, dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        // ---------- Hero: battery icon · title/status · percentage ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroPercent.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: root.batteryIcon()
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: Style.duration(200) } }
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroPercent.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: Commons.I18n.t("power.battery")
              textFormat: Text.PlainText
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              id: heroStatus
              textFormat: Text.PlainText
              text: root.heroStatusText.toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }

          Text {
            id: heroPercent
            textFormat: Text.PlainText
            text: root.reading(root.batteryInfo.percentage) || "—"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.displayLarge
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: Style.duration(200) } }
          }
        }

        // ---------- Battery progress bar ----------
        Item {
          width: parent.width
          implicitHeight: Style.space(12)

          Rectangle {
            id: barTrack
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(8)
            radius: height / 2
            color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
          }

          Rectangle {
            id: barFill
            anchors.left: barTrack.left
            anchors.verticalCenter: barTrack.verticalCenter
            height: barTrack.height
            radius: barTrack.radius
            color: root.batteryFillColor
            width: Math.max(barTrack.height, barTrack.width * root.batteryFraction)

            Behavior on width { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Style.duration(220) } }

            // Subtle pulse while charging — visible signal that energy is flowing in.
            SequentialAnimation on opacity {
              running: root.charging && !root.fullyCharged && root.opened && !Style.reduceMotion
              loops: Animation.Infinite
              alwaysRunToEnd: true
              NumberAnimation { from: 1.0; to: 0.55; duration: Style.duration(950); easing.type: Easing.InOutSine }
              NumberAnimation { from: 0.55; to: 1.0; duration: Style.duration(950); easing.type: Easing.InOutSine }
            }
          }

          // Marks the active charge limit on the bar.
          Rectangle {
            visible: root.batteryInfo.limit_state === "on" && root.limitEnd !== ""
            width: Math.max(2, Style.space(2))
            height: barTrack.height + Style.space(4)
            radius: 1
            x: Math.round(barTrack.width * Number(root.batteryInfo.limit_end || 0) / 100) - width / 2
            anchors.verticalCenter: barTrack.verticalCenter
            color: root.bar.foreground
            opacity: 0.65
          }
        }

        Text {
          visible: root.overLimit
          width: parent.width
          textFormat: Text.PlainText
          text: Commons.I18n.t("power.overLimitDetail").arg(root.limitEnd)
            + (root.frameworkDriver ? " " + Commons.I18n.t("power.overLimitBios") : "")
          color: Commons.Color.urgent
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.Wrap
        }

        // ---------- Stats ----------
        // Visibility is intentionally only gated by "we've ever loaded data" so
        // the section never collapses mid-transition. fullyCharged is *not* part
        // of the condition: UPower briefly reports FullyCharged on plug-in when
        // the battery sits above the charge-control start threshold, and we
        // refuse to flicker the whole panel for that ~1s window.
        Row {
          visible: root.batteryInfo.percentage !== undefined
          width: parent.width
          spacing: Style.space(20)

          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.spacing.labelGap
            InfoPair { label: Commons.I18n.t("power.batterySize"); value: root.reading(root.batteryInfo.size) || "—" }
            InfoPair { label: Commons.I18n.t("power.batteryHealth"); value: root.reading(root.batteryInfo.health) || "—" }
            InfoPair { label: Commons.I18n.t("power.chargeCycles"); value: root.reading(root.batteryInfo.cycles) || "—" }
          }

          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.spacing.labelGap
            InfoPair {
              label: root.chargeThresholdActive ? Commons.I18n.t("power.chargeLimit") : (root.discharging ? Commons.I18n.t(root.limitStatus === "draining" ? "power.timeToLimit" : "power.timeLeft") : Commons.I18n.t("power.timeToFull"))
              value: root.chargeThresholdActive ? (root.reading(root.batteryInfo.threshold) || "-") : (root.batteryFlowIdle ? "-" : (root.reading(root.batteryInfo.time) || "—"))
            }
            InfoPair {
              label: root.chargeThresholdActive ? Commons.I18n.t("power.batteryState") : (root.discharging ? Commons.I18n.t("power.discharging") : Commons.I18n.t("power.charging"))
              value: root.chargeThresholdActive ? Commons.I18n.t("power.holding") : (root.batteryFull ? "-" : root.reading(root.batteryInfo.rate))
            }
          }
        }

        // ---------- Last 24 hours ----------
        Column {
          visible: root.historyAvailable
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: Commons.I18n.t("power.batteryHistory")
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          History { height: Style.space(48) }
        }

        Column {
          visible: root.batteryInfo.percentage !== undefined
          width: parent.width
          spacing: Style.spacing.labelGap
          InfoPair { label: Commons.I18n.t("power.lastSuspend"); value: root.reading(Model.sleepReading(root.batteryInfo, "suspend")) || "—" }
          InfoPair { label: Commons.I18n.t("power.lastHibernation"); value: root.reading(Model.sleepReading(root.batteryInfo, "hibernate")) || "—" }
        }

        // ---------- Battery saver: charge limit and one-time full charge ----------
        Column {
          visible: root.limitSupported
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: Commons.I18n.t("power.batterySaver")
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Column {
            width: parent.width
            spacing: Style.spacing.labelGap

            LimitRow {
              section: "limit"
              label: root.limitEnd !== "" ? Commons.I18n.t("power.chargeLimitTo").arg(root.limitEnd + "%") : Commons.I18n.t("power.chargeLimit")
              hint: Commons.I18n.t("power.limitChargeHint")
              checked: root.batteryInfo.limit_state === "on"
              onToggled: root.toggleLimit()
            }

            LimitRow {
              visible: root.cursorSections.indexOf("once") >= 0
              section: "once"
              label: Commons.I18n.t("power.topUpOnce")
              hint: Commons.I18n.t("power.chargeOnceHint")
              checked: root.batteryInfo.limit_state === "once"
              onToggled: root.toggleFullOnce()
            }
          }

          Text {
            visible: root.limitFailed
            width: parent.width
            textFormat: Text.PlainText
            text: Commons.I18n.t("power.chargeLimitFailed")
            color: Commons.Color.urgent
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }
        }

        // ---------- Power profile picker ----------
        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader {
            text: Commons.I18n.t("power.powerProfile")
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
          }

          Row {
            id: profileRow
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: root.profiles.length > 0
              ? (width - spacing * (root.profiles.length - 1)) / root.profiles.length
              : 0

            Repeater {
              model: root.profiles
              Button {
                required property var modelData
                required property int index
                width: profileRow.cellWidth
                iconText: root.profileIcon(String(modelData))
                iconSize: Style.font.title
                text: Model.profileLabel(modelData, Commons.I18n.t)
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
                bordered: true
                active: root.activeProfile === modelData
                hasCursor: root.cursorActive && root.cursorSection === "profiles" && root.profileIndex === index
                // A pending selection is dimmed until power-profile exits.
                opacity: root.pendingProfile === modelData ? 0.55 : 1.0
                onClicked: root.setProfile(modelData)
                onHovered: function(h) {
                  if (h) {
                    root.cursorActive = true
                    root.requestedSection = "profiles"
                    root.profileIndex = index
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  component LimitRow: Item {
    id: limitRow
    property string section: ""
    property string label: ""
    property string hint: ""
    property bool checked: false
    signal toggled()

    width: parent.width
    implicitHeight: limitLabel.implicitHeight
    // A pending change is dimmed until battery-limit exits.
    opacity: root.pendingLimit !== "" ? 0.55 : 1.0

    InfoLabel {
      id: limitLabel
      anchors.left: parent.left
      anchors.right: limitSwitch.left
      anchors.rightMargin: Style.space(8)
      text: limitRow.label
      elide: Text.ElideRight
    }

    ToggleSwitch {
      id: limitSwitch
      trackHeight: Math.round(limitLabel.font.pixelSize * 1.2)
      cursorPad: Style.space(3)
      anchors.right: parent.right
      // The track, not its cursor ring, lines up with the values above.
      anchors.rightMargin: -cursorPad
      anchors.verticalCenter: parent.verticalCenter
      checked: limitRow.checked
      busy: root.pendingLimit !== ""
      hasCursor: root.cursorActive && root.cursorSection === limitRow.section
      foreground: root.bar.foreground
      onHovered: function(on) {
        if (!on) return
        root.cursorActive = true
        root.requestedSection = limitRow.section
      }
      onToggled: limitRow.toggled()

      PanelToolTip {
        visible: limitSwitch.containsMouse
        text: limitRow.hint
        fontFamily: root.bar.fontFamily
      }
    }
  }

  // One column per hour, oldest first; adapted from Resources.qml.
  component History: Item {
    id: history
    readonly property real slot: width / 24
    readonly property int hoveredIndex: historyMouse.containsMouse
      ? Math.max(0, Math.min(23, Math.floor(historyMouse.mouseX / slot))) : -1
    readonly property var hovered: hoveredIndex >= 0 ? root.historyHours[hoveredIndex] : null
    width: parent.width

    Repeater {
      model: 24
      Item {
        id: historyColumn
        required property int index
        readonly property var value: root.historyHours[index].value
        x: Math.round(index * history.slot)
        width: Math.round((index + 1) * history.slot) - x - 1
        height: history.height

        Rectangle {
          visible: history.hoveredIndex === historyColumn.index
          x: -1
          y: -Style.space(2)
          width: parent.width + 2
          height: parent.height + Style.space(4)
          radius: Style.space(2)
          color: Util.alpha(root.bar.foreground, 0.14)
        }
        // An hour without a reading is only a faint baseline.
        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: historyColumn.value === null ? 1 : Math.max(1, Math.round(parent.height * historyColumn.value / 100))
          radius: 1
          color: root.bar.foreground
          opacity: historyColumn.value === null ? 0.15 : 0.85
        }
      }
    }

    MouseArea {
      id: historyMouse
      anchors.fill: parent
      acceptedButtons: Qt.NoButton
      hoverEnabled: true
    }

    PanelToolTip {
      visible: history.hovered !== null && history.hovered.value !== null
      delay: 0
      fontFamily: root.bar.fontFamily
      x: Math.max(0, Math.min(history.width - width, (history.hoveredIndex + 0.5) * history.slot - width / 2))
      y: -height - Style.space(6)
      text: history.hovered && history.hovered.value !== null
        ? Commons.I18n.t("power.historyPoint")
          .arg(Qt.formatTime(new Date(history.hovered.time * 1000), "HH:mm"))
          .arg(Commons.I18n.formatNumber(Math.round(history.hovered.value)))
        : ""
    }
  }

  component InfoPair: Row {
    property string label: ""
    property string value: ""

    width: parent.width
    spacing: Style.space(8)

    InfoLabel { text: label }
    Item { width: Math.max(0, parent.width - parent.children[0].implicitWidth - parent.children[2].implicitWidth - parent.spacing * 2); height: 1 }
    InfoValue { text: value }
  }

  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    opacity: 0.6
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  component InfoValue: Text {
    textFormat: Text.PlainText
    color: root.bar.foreground
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
}
