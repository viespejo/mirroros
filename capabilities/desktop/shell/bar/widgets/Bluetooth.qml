import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "../../panels/bluetooth/Model.js" as Model

// Adapted from Omarchy shell/plugins/panels/bluetooth/Panel.qml at v4.5.0
// (ac2690cd7be4f47e4a255f5e2e78d904d436b068) and the bar widget from
// 7075b61c6aaa5d8589f6e816867508fc96dc49d9 (MIT, Copyright (c) David Heinemeier
// Hansson). Changes: panel IPC lives in the bar (manageIpc false; no ShellIpc
// and no toggleBluetooth IPC); native Bluetooth state comes from the deferred
// BluetoothState.qml reader; device actions run the owned bluetooth-device
// command one at a time through a Process, show a pending state on the acting
// row, dim the other rows and surface a failure literal on non-zero exit (no
// pendingTimeout, no native device.disconnect()); the radio switch runs the
// owned bluetooth-power on|off with repeats ignored; the Bluetooth audio output
// is set natively and through audio-device by node name; any mouse button on
// the icon toggles the panel (no right-click radio action); an "Advanced…"
// action opens bluetoothctl with a KeyboardDisplay agent in foot. The panel
// never writes adapter visibility (pairable, discoverable) and never requests
// or shows a pairing code. Kept from MirrorOS: the missing/stopped-provider
// glyph and actionable reason, also stated in the panel. Added: a battery meter
// on connected rows, and an urgent bar icon and tooltip for low batteries.
Panel {
  id: root
  moduleName: "omarchy.bluetooth"
  manageIpc: false

  readonly property string deviceTool: "/usr/share/mirroros/hardware/bluetooth-device"
  readonly property string powerTool: "/usr/share/mirroros/hardware/bluetooth-power"
  readonly property string audioDevice: "/usr/share/mirroros/hardware/audio-device"

  // MirrorOS: one device action at a time panel-wide (DEC-072), as
  // { address, action } with action "pair" | "connect" | "disconnect" |
  // "forget", or null. It ends when bluetooth-device exits; a non-zero exit
  // leaves a failure literal on that row only until the next action.
  property var currentAction: null
  property var actionFailure: ({ address: "", text: "" })
  // Requested radio direction while bluetooth-power runs, and its failure.
  property bool powerTarget: false
  property string powerFailure: ""

  // MirrorOS: native state loads only after the name-only provider inventory
  // sees an acquired org.bluez name (see BluetoothState.qml).
  readonly property var providers: bar ? bar.providers : null
  Loader {
    id: nativeState
    active: !!root.providers && root.providers.ready && root.providers.bluezRunning
    source: "../BluetoothState.qml"
  }
  readonly property bool bluezAvailable: !!providers && providers.ready && providers.bluezRunning
  readonly property bool unavailable: providers && providers.ready && !providers.bluezRunning
  readonly property string unavailableReason: !providers || !providers.ready
    ? "Bluetooth availability unknown: provider inventory failed or is still loading; restart the shell to retry."
    : (!providers.bluezInstalled
      ? "Bluetooth unavailable: BlueZ is not installed; install bluez and start bluetooth.service."
      : "Bluetooth unavailable: BlueZ is installed but not running; start bluetooth.service.")

  readonly property var adapter: nativeState.item ? nativeState.item.adapter : null

  // True while this instance owes BlueZ a StopDiscovery: set when it starts
  // discovery (or opens onto a session already running) and cleared once
  // discovery is confirmed down after close. Ownership, not state — BlueZ's
  // Discovering property also reflects sessions other clients hold, which are
  // never this panel's to stop.
  property bool owesDiscoveryStop: false
  readonly property var devices: nativeState.item ? nativeState.item.devices : []
  readonly property var pipewireNodes: Pipewire.nodes ? Pipewire.nodes.values : []
  property var pendingAudioOutputDevice: null
  property int pendingAudioOutputAttempts: 0

  function deviceLabel(device) {
    return Model.deviceLabel(device)
  }

  function isUuidLike(value) {
    return Model.isUuidLike(value)
  }

  function isAddressLike(value) {
    return Model.isAddressLike(value)
  }

  function hasHumanName(device) {
    return Model.hasHumanName(device)
  }

  readonly property var deviceGroups: Model.deviceLists(devices)
  readonly property var connectedDevices: deviceGroups.connected || []
  readonly property var knownDevices: deviceGroups.known || []
  readonly property var discoveredDevices: deviceGroups.discovered || []

  readonly property string icon: {
    if (!adapter) return ""
    if (!adapter.enabled) return "󰂲"
    if (connectedDevices.length > 0) return "󰂱"
    return "󰂯"
  }

  // MirrorOS: connected devices with a low battery, one tooltip line each.
  readonly property string lowBatteryText: Model.lowBatteryText(connectedDevices, Commons.I18n.formatNumber)

  property int phraseIndex: 0
  readonly property var activePhrases: [
    Commons.I18n.t("bluetooth.phrase1"),
    Commons.I18n.t("bluetooth.phrase2"),
    Commons.I18n.t("bluetooth.phrase3"),
    Commons.I18n.t("bluetooth.phrase4"),
    Commons.I18n.t("bluetooth.phrase5"),
    Commons.I18n.t("bluetooth.phrase6"),
    Commons.I18n.t("bluetooth.phrase7"),
    Commons.I18n.t("bluetooth.phrase8")
  ]
  readonly property bool rotatingPhrases: adapter && adapter.enabled
  readonly property string heroStatusText: {
    if (!bluezAvailable) return "Unavailable"
    if (!adapter) return Commons.I18n.t("bluetooth.noAdapter")
    if (!adapter.enabled) return Commons.I18n.t("bluetooth.turnedOff")
    return activePhrases[phraseIndex % activePhrases.length]
  }

  // Single cursor model shared by keyboard and mouse. Sections:
  //   "connected"  — currently connected devices; Enter disconnects.
  //   "known"      — remembered devices; Enter connects.
  //   "discovered" — unremembered devices visible while scanning; Enter pairs.
  //   "advanced"   — MirrorOS: the trailing Advanced… action.
  // Visuals always come from CursorSurface (hasCursor / current),
  // never from containsMouse. Mouse hover updates root cursor state too,
  // guaranteeing one highlight on screen.
  property string focusSection: "connected"
  property int selectedIndex: 0
  property bool actionFocused: false
  property bool cursorActive: false

  // Stable identity for the focused device. Devices move between sections as
  // they connect, disconnect, pair, or get forgotten, so follow the BlueZ
  // address across section changes instead of preserving a stale row index.
  property string focusedDeviceAddress: ""

  // "header" is a virtual section for the hero Bluetooth on/off toggle; it
  // sits above the device sections so the adapter can be toggled by keyboard
  // even when it is off and no device rows exist.
  readonly property bool headerHasCursor: cursorActive && focusSection === "header"
  readonly property string toggleHint: root.adapter && root.adapter.enabled ? Commons.I18n.t("bluetooth.turnOff") : Commons.I18n.t("bluetooth.turnOn")

  readonly property color hoverFill: bar
    ? Style.hoverFillFor(bar.foreground, Commons.Color.accent)
    : "transparent"
  readonly property color selectedFill: bar
    ? Style.selectedFillFor(bar.foreground, Commons.Color.accent)
    : "transparent"

  function sectionCount(section) {
    if (section === "connected") return connectedDevices.length
    if (section === "known") return knownDevices.length
    if (section === "discovered") return discoveredDevices.length
    return 0
  }

  function sectionVisible(section) {
    if (section === "connected") return connectedDevices.length > 0
    if (section === "known") return knownDevices.length > 0
    if (section === "discovered") return adapter && adapter.discovering && discoveredDevices.length > 0
    return false
  }

  readonly property var visibleSections: {
    return Model.visibleSections(deviceGroups, adapter && adapter.discovering)
  }

  function devicesForSection(section) {
    return Model.sectionDevices(deviceGroups, section)
  }

  // Keep the section delegates free of live BlueZ wrappers during discovery.
  function deviceRowsForSection(section) {
    var devices = devicesForSection(section)
    var rows = []
    for (var i = 0; i < devices.length; i++)
      rows.push(Model.deviceRow(devices[i]))
    return rows
  }

  // Live BlueZ device behind a row. Rows carry primitives only, so actions
  // resolve the backend object here rather than holding a wrapper that can
  // dangle mid-incubation. `devices` is already the raw device array (see the
  // property declaration), so it is iterated directly.
  function deviceFor(row) {
    if (!row || !row.dev) return null
    return deviceByAddress(row.dev.address || "")
  }

  function deviceByAddress(addr) {
    var devs = devices || []
    for (var i = 0; i < devs.length; i++) {
      if ((devs[i].address || "") === addr) return devs[i]
    }
    return null
  }

  function audioSinks() {
    var sinks = []
    for (var i = 0; i < pipewireNodes.length; i++) {
      var node = pipewireNodes[i]
      if (node && node.isSink && !node.isStream) sinks.push(node)
    }
    return sinks
  }

  function bluetoothAudioSink(device) {
    var sinks = audioSinks()
    for (var i = 0; i < sinks.length; i++) {
      if (Model.bluetoothSinkMatchesDevice(sinks[i], device)) return sinks[i]
    }
    return null
  }

  // MirrorOS: native preference for the immediate UI state, then audio-device
  // persists the default by node name and moves streams, as the audio panel.
  function setDefaultAudioSink(sink) {
    if (!sink || !sink.name) return
    Pipewire.preferredDefaultAudioSink = sink
    if (audioDefaultProc.running) return
    audioDefaultProc.command = [audioDevice, "default", "output", String(sink.name)]
    audioDefaultProc.running = true
  }

  function scheduleAudioOutputSwitch(device) {
    pendingAudioOutputDevice = {
      address: device && device.address ? device.address : "",
      name: device && device.name ? device.name : "",
      deviceName: device && device.deviceName ? device.deviceName : ""
    }
    pendingAudioOutputAttempts = 0
    audioSwitchTimer.restart()
  }

  function switchPendingAudioOutput() {
    if (!pendingAudioOutputDevice) return

    var sink = bluetoothAudioSink(pendingAudioOutputDevice)
    if (sink) {
      setDefaultAudioSink(sink)
      pendingAudioOutputDevice = null
      audioSwitchTimer.stop()
      return
    }

    pendingAudioOutputAttempts += 1
    if (pendingAudioOutputAttempts >= 8) {
      pendingAudioOutputDevice = null
      return
    }
    audioSwitchTimer.restart()
  }

  function deviceAt(section, index) {
    var list = devicesForSection(section)
    return index >= 0 && index < list.length ? list[index] : null
  }

  function pendingAction(address) {
    return Model.pendingAction(currentAction, address)
  }

  function actionBlocked(address) {
    return Model.actionBlocked(currentAction, address)
  }

  function failureFor(address) {
    return address && actionFailure.address === address ? actionFailure.text : ""
  }

  // MirrorOS: every device action goes through the owned command, one at a
  // time; repeats and actions on other rows are ignored while it runs.
  function runDeviceAction(device, action) {
    if (!device || !device.address || deviceProc.running) return
    var next = Model.startAction(currentAction, device.address, action)
    if (!next) return
    actionFailure = ({ address: "", text: "" })
    currentAction = next
    deviceProc.command = [deviceTool, action, device.address]
    deviceProc.running = true
  }

  function finishDeviceAction(exitCode) {
    var finished = currentAction
    currentAction = null
    if (!finished) return
    var result = Model.actionResult(finished.action, exitCode)
    if (!result.ok) {
      actionFailure = ({ address: finished.address, text: result.failure })
      return
    }
    if (finished.action === "pair" || finished.action === "connect") {
      var device = deviceByAddress(finished.address)
      if (device && device.connected) scheduleAudioOutputSwitch(device)
    }
  }

  function connectDevice(device) {
    if (!device || device.connected) return
    if (device.paired || device.bonded || device.trusted) runDeviceAction(device, "connect")
    else runDeviceAction(device, "pair")
  }

  function disconnectDevice(device) {
    if (!device || !device.address) return
    if (!device.connected) return
    runDeviceAction(device, "disconnect")
  }

  function forgetDevice(device) {
    if (!device || !device.address) return
    runDeviceAction(device, "forget")
  }

  // MirrorOS: devices that need a code (numeric comparison, passkey, PIN)
  // pair from bluetoothctl in the terminal with its own agent.
  function openAdvanced() {
    Quickshell.execDetached(["mirroros-launch", "--", "foot", "-e", "bluetoothctl", "--agent", "KeyboardDisplay"])
    close()
  }

  // j/k navigates the hero toggle ("header") and the device sections
  // row-by-row.
  function moveCursor(delta) {
    var sections = visibleSections
    if (focusSection === "header") {
      if (delta > 0 && sections && sections.length > 0) {
        focusSection = sections[0]; selectedIndex = 0; actionFocused = false
      } else if (delta > 0 && bluezAvailable) {
        focusSection = "advanced"; actionFocused = false
      }
      return
    }
    // MirrorOS: Advanced… sits below the last device row.
    if (focusSection === "advanced") {
      if (delta < 0) {
        if (sections && sections.length > 0) {
          focusSection = sections[sections.length - 1]
          selectedIndex = Math.max(0, sectionCount(focusSection) - 1)
        } else {
          focusSection = "header"
        }
        actionFocused = false
      }
      return
    }
    if (!sections || sections.length === 0) { focusSection = "header"; actionFocused = false; return }
    var sIdx = sections.indexOf(focusSection)
    if (sIdx < 0) { focusSection = sections[0]; selectedIndex = 0; actionFocused = false; return }

    var idx = selectedIndex
    var max = sectionCount(focusSection) - 1

    if (delta > 0) {
      if (idx < max) { selectedIndex = idx + 1; actionFocused = false; return }
      if (sIdx < sections.length - 1) {
        focusSection = sections[sIdx + 1]
        selectedIndex = 0
        actionFocused = false
      } else if (bluezAvailable) {
        focusSection = "advanced"
        actionFocused = false
      }
    } else {
      if (idx > 0) { selectedIndex = idx - 1; actionFocused = false; return }
      if (sIdx > 0) {
        focusSection = sections[sIdx - 1]
        selectedIndex = sectionCount(focusSection) - 1
        actionFocused = false
      } else {
        focusSection = "header"; actionFocused = false
      }
    }
  }

  function setHeaderCursor() {
    cursorActive = true
    focusSection = "header"
    actionFocused = false
  }

  function moveCursorH(delta) {
    if (!cursorActive) { cursorActive = true; return }
    if (focusSection !== "known" && focusSection !== "connected") return
    var dev = deviceAt(focusSection, selectedIndex)
    if (!dev || !dev.address) return
    if (delta > 0) actionFocused = true
    else if (delta < 0) actionFocused = false
  }

  function activateCursor() {
    if (focusSection === "header") {
      toggleBluetooth()
      return
    }
    if (focusSection === "advanced") {
      openAdvanced()
      return
    }
    if (actionFocused) {
      deleteSelected()
      return
    }

    if (focusSection === "connected" || focusSection === "known") {
      var dev = deviceAt(focusSection, selectedIndex)
      if (!dev) return
      if (dev.connected) disconnectDevice(dev)
      else connectDevice(dev)
      return
    }
    if (focusSection === "discovered") {
      var d = discoveredDevices[selectedIndex]
      if (!d) return
      connectDevice(d)
    }
  }

  // 'x' forgets remembered devices. For connected devices this first
  // disconnects, then removes the BlueZ pairing record via bluetooth-device.
  function deleteSelected() {
    if (focusSection !== "known" && focusSection !== "connected") return
    var dev = deviceAt(focusSection, selectedIndex)
    if (!dev) return
    forgetDevice(dev)
  }

  onOpenedChanged: {
    if (opened) {
      // Adopt a discovery session that is already running — a popout handoff
      // from another monitor, or one leaked by an instance that could not
      // finish its own stop — so this close settles it either way.
      if (adapter !== null && adapter.discovering) owesDiscoveryStop = true
      // MirrorOS: failures from an earlier visit are not carried over.
      actionFailure = ({ address: "", text: "" })
      powerFailure = ""
      if (connectedDevices.length > 0) { focusSection = "connected"; selectedIndex = 0 }
      else if (knownDevices.length > 0) { focusSection = "known"; selectedIndex = 0 }
      else if (discoveredDevices.length > 0) { focusSection = "discovered"; selectedIndex = 0 }
      else { focusSection = "header" }
      actionFocused = false
      cursorActive = false
    }
  }

  // Another per-monitor instance of this widget whose panel is open, if any.
  // All instances share the default adapter, and switching the popout to a
  // different monitor closes one instance as it opens the next, so the
  // closing side has to leave the scan alone for the side still on screen.
  function openSibling() {
    if (!bar || typeof bar.moduleWidgets !== "function") return null
    var items = bar.moduleWidgets(moduleName)
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i] !== root && items[i].opened === true) return items[i]
    }
    return null
  }

  function updateFocusedAddress() {
    var d = deviceAt(focusSection, selectedIndex)
    focusedDeviceAddress = d ? (d.address || "") : ""
  }

  function reselectFocusedDevice() {
    if (focusedDeviceAddress === "") {
      clampCursor()
      return
    }

    var sections = ["connected", "known", "discovered"]
    for (var s = 0; s < sections.length; s++) {
      var section = sections[s]
      if (!sectionVisible(section)) continue
      var list = devicesForSection(section)
      for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].address === focusedDeviceAddress) {
          focusSection = section
          selectedIndex = i
          clampCursor()
          return
        }
      }
    }

    clampCursor()
  }

  onSelectedIndexChanged: updateFocusedAddress()
  onFocusSectionChanged: updateFocusedAddress()
  onConnectedDevicesChanged: reselectFocusedDevice()
  onKnownDevicesChanged: reselectFocusedDevice()
  onDiscoveredDevicesChanged: reselectFocusedDevice()
  onVisibleSectionsChanged: clampCursor()

  function clampCursor() {
    var sections = visibleSections
    // "header" is virtual and never appears in visibleSections, so it has to
    // be let through: toggling the adapter empties and refills the device
    // lists, and clamping would knock the cursor off the hero switch every
    // time it is used. MirrorOS: "advanced" is virtual too.
    if (focusSection === "header" || focusSection === "advanced") return
    if (!sections || !sections.length) {
      selectedIndex = 0
      return
    }
    if (sections.indexOf(focusSection) < 0) {
      focusSection = sections[0]
      selectedIndex = 0
      return
    }
    var count = sectionCount(focusSection)
    if (count === 0) {
      // Section emptied out — bounce to the previous visible one.
      var sIdx = sections.indexOf(focusSection)
      focusSection = sIdx > 0 ? sections[sIdx - 1] : sections[0]
      selectedIndex = Math.max(0, sectionCount(focusSection) - 1)
      return
    }
    if (selectedIndex > count - 1) selectedIndex = count - 1
    if (selectedIndex < 0) selectedIndex = 0
  }

  // MirrorOS: shown with an unavailable or unknown provider so the reason is
  // reachable; hidden when BlueZ runs without an adapter.
  visible: unavailable || !providers || !providers.ready || adapter !== null
  implicitWidth: visible ? button.implicitWidth : 0
  implicitHeight: visible ? button.implicitHeight : 0

  // BlueZ rejects StartDiscovery while the adapter is still powering up, and
  // discovery can also time out on its own. While the panel is open, keep
  // nudging it back on so an enabled adapter is always scanning.
  Timer {
    id: discoveryRetry
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: root.opened && root.adapter !== null && root.adapter.enabled && !root.adapter.discovering
    onTriggered: {
      root.owesDiscoveryStop = true
      root.adapter.discovering = true
    }
  }

  // The way back down. The BlueZ discovery session behind adapter.discovering
  // is held by quickshell's D-Bus connection, so nothing ends it at close:
  // without this timer, one visit to the panel left the radio in inquiry
  // until the next shell restart, starving A2DP audio on the same controller
  // into stutters.
  //
  // A timer bound to the confirmed state rather than a write at close time:
  // quickshell only forwards a discovering write that differs from the last
  // state BlueZ reported, so a stop issued while a just-fired StartDiscovery
  // is still awaiting confirmation would be swallowed and leak the session.
  // Binding to adapter.discovering means a confirmation landing at any point
  // after close re-arms the stop, and a reopen inside the first interval
  // keeps the scan running uninterrupted. Attempts are bounded so a session
  // some other BlueZ client keeps up cannot draw StopDiscovery fire forever.
  Timer {
    id: discoveryStop
    interval: 1000
    repeat: true
    property int attempts: 0
    running: !root.opened && root.owesDiscoveryStop && root.adapter !== null && root.adapter.discovering === true
    onRunningChanged: if (running) attempts = 0
    onTriggered: {
      // The scan now serves the open panel, so the debt moves with it — B may
      // have opened before BlueZ confirmed A's start, in which case B's own
      // open-time adoption saw nothing to adopt.
      var sibling = root.openSibling()
      if (sibling) {
        sibling.owesDiscoveryStop = true
        root.owesDiscoveryStop = false
        return
      }
      attempts += 1
      if (attempts > 3) { root.owesDiscoveryStop = false; return }
      root.adapter.discovering = false
    }
  }

  // The debt is settled the moment BlueZ reports discovery down — whether
  // because the stop above landed or the session ended some other way — so a
  // stale claim never touches a scan another client starts later. While the
  // panel is open, discoveryRetry re-incurs it as it restarts the scan.
  Connections {
    target: root.adapter
    function onDiscoveringChanged() {
      if (!root.adapter.discovering) root.owesDiscoveryStop = false
    }
  }

  // A destroyed instance cannot wait for BlueZ confirmations, so it hands any
  // debt to a surviving sibling — whose declarative stop catches even a start
  // confirmed after this object is gone — and only writes the stop directly
  // when it is the last one standing.
  Component.onDestruction: {
    if (!owesDiscoveryStop) return
    var items = bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : []
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i] !== root) { items[i].owesDiscoveryStop = true; return }
    }
    if (adapter !== null && adapter.discovering) adapter.discovering = false
  }

  // MirrorOS: the command's bounded BlueZ timeouts replace pendingTimeout.
  Process {
    id: deviceProc
    onExited: function(exitCode) { root.finishDeviceAction(exitCode) }
  }

  Process {
    id: powerProc
    onExited: function(exitCode) {
      if (exitCode !== 0) root.powerFailure = Model.powerFailureLiteral(root.powerTarget)
    }
  }

  Process {
    id: audioDefaultProc
  }

  Timer {
    id: audioSwitchTimer
    interval: 500
    repeat: false
    onTriggered: root.switchPendingAudioOutput()
  }

  Timer {
    id: phraseTimer
    interval: 2800
    running: root.opened && root.rotatingPhrases
    repeat: true
    onTriggered: phraseSwap.restart()
  }

  SequentialAnimation {
    id: phraseSwap
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 0.0; duration: Style.duration(150); easing.type: Easing.OutCubic
    }
    ScriptAction {
      script: root.phraseIndex = (root.phraseIndex + 1) % root.activePhrases.length
    }
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroStatus : null; property: "opacity"
      to: 1.0; duration: Style.duration(200); easing.type: Easing.OutCubic
    }
  }

  Connections {
    target: root
    function onRotatingPhrasesChanged() {
      if (!root.rotatingPhrases) {
        phraseSwap.stop()
        if (panel.loadedContent) panel.loadedContent.heroStatus.opacity = 1.0
      }
    }
  }

  // Not adapter.enabled: that writes BlueZ's Powered, which nothing persists, so
  // the adapter came back on at the next boot. bluetooth-power moves the
  // rfkill soft block instead, which systemd-rfkill restores across reboots.
  // Powered still follows the block, so the switch and icon read it as before.
  //
  // Asking for a direction rather than a toggle: the switch only moves once
  // BlueZ catches up, so a second click inside that window would re-read the
  // old state and undo the first. MirrorOS: the owned bluetooth-power runs as
  // a Process and repeats are ignored until it exits.
  function toggleBluetooth() {
    if (!adapter || powerProc.running) return
    powerTarget = !adapter.enabled
    powerFailure = ""
    powerProc.command = [powerTool, powerTarget ? "on" : "off"]
    powerProc.running = true
  }

  // MirrorOS: any mouse button toggles the panel; no right-click radio action.
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.bluezAvailable ? root.icon : "\uf071"
    active: root.bluezAvailable && root.lowBatteryText !== ""
    tooltipText: root.bluezAvailable ? root.lowBatteryText : root.unavailableReason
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
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      property alias heroStatus: heroStatus
      // Reserve room for the hero, three section headers and scroll cues,
      // spacing, and Advanced even when all sections are full.
      readonly property real deviceListBudget: Math.min(Style.space(420), panel.availableCardHeight > 0
        ? Math.max(0, panel.availableCardHeight - panel.verticalContentInset - Style.space(240)
          - (powerError.visible ? powerError.implicitHeight + column.spacing : 0))
        : Style.space(420))
      readonly property real sectionHeightCap: Math.min(Style.space(320),
        deviceListBudget / Math.max(1, root.visibleSections.length))
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) root.moveCursorH(dx)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onDeleteRequested: if (root.cursorActive) root.deleteSelected()
      onTextKey: function(t) {
        if (t === "b" || t === "B") root.toggleBluetooth()
      }

      Column {
        id: column
        anchors.fill: parent
        spacing: Style.space(14)

        // ---------- Hero: Bluetooth icon · status ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, powerSwitch.implicitHeight)

          // Status only — the switch owns toggling, mouse and keyboard alike.
          Text {
            id: heroIcon
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            opacity: root.adapter && root.adapter.enabled ? 1.0 : 0.5
          }

          // Compact on/off switch on the trailing edge of the hero, and the
          // header's only cursor target.
          ToggleSwitch {
            id: powerSwitch
            visible: !!root.adapter
            checked: !!root.adapter && root.adapter.enabled
            busy: powerProc.running
            hasCursor: root.headerHasCursor
            foreground: root.bar.foreground
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            onHovered: function(on) { if (on) root.setHeaderCursor() }
            onToggled: root.toggleBluetooth()

            PanelToolTip {
              visible: powerSwitch.containsMouse
              text: root.toggleHint
              fontFamily: root.bar.fontFamily
            }
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.rightMargin: powerSwitch.visible ? powerSwitch.width + Style.space(12) : 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: Commons.I18n.t("bluetooth.title")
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
        }

        // MirrorOS: a failed radio change, stated under the hero.
        Text {
          id: powerError
          textFormat: Text.PlainText
          visible: root.powerFailure !== ""
          text: root.powerFailure
          color: root.bar.urgent
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
          width: parent.width
        }

        // Scrollable device list — capped so a noisy neighborhood doesn't
        // grow the popup past the screen.
        PanelSeparator {
          foreground: root.bar.foreground
        }

        // MirrorOS: unavailable provider, stated in the panel as in the bar tooltip.
        Text {
          textFormat: Text.PlainText
          visible: !root.bluezAvailable
          text: root.unavailableReason
          color: Qt.darker(root.bar.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
          wrapMode: Text.WordWrap
          width: parent.width
        }

        Repeater {
          model: ["connected", "known", "discovered"]

          Column {
            id: deviceSection
            required property string modelData
            readonly property string sectionName: modelData
            width: column.width
            visible: root.sectionVisible(sectionName)
            spacing: Style.space(6)

            PanelSectionHeader {
              text: deviceSection.sectionName === "connected" ? Commons.I18n.t("bluetooth.connected")
                : deviceSection.sectionName === "known" ? Commons.I18n.t("bluetooth.paired")
                : Commons.I18n.t("bluetooth.available")
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
            }

            // Use the full measured column, not a virtualized row estimate.
            Flickable {
              id: deviceListView
              width: deviceSection.width
              height: Math.min(contentHeight, keyCatcher.sectionHeightCap)
              contentWidth: width
              contentHeight: deviceColumn.implicitHeight
              clip: true
              boundsBehavior: Flickable.StopAtBounds
              flickableDirection: Flickable.VerticalFlick
              interactive: contentHeight > height

              ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

              readonly property int currentIndex: root.focusSection === deviceSection.sectionName ? root.selectedIndex : -1
              onCurrentIndexChanged: Qt.callLater(keepCurrentVisible)
              onContentHeightChanged: Qt.callLater(clampScroll)
              onHeightChanged: Qt.callLater(keepCurrentVisible)

              function clampScroll() {
                var bounded = Math.max(0, Math.min(contentY, contentHeight - height))
                if (contentY !== bounded) contentY = bounded
              }

              function keepCurrentVisible() {
                var row = currentIndex >= 0 ? deviceRows.itemAt(currentIndex) : null
                if (row) {
                  if (row.y < contentY) contentY = row.y
                  else if (row.y + row.height > contentY + height) contentY = row.y + row.height - height
                }
                clampScroll()
              }

              Column {
                id: deviceColumn
                width: deviceListView.width
                spacing: Style.space(10)

                Repeater {
                  id: deviceRows
                  model: deviceSection.visible ? root.deviceRowsForSection(deviceSection.sectionName) : []

                  DeviceRow {
                    required property var modelData
                    required property int index
                    width: deviceColumn.width
                    dev: modelData
                    rowIndex: index
                    sectionName: deviceSection.sectionName
                    isDiscovered: sectionName === "discovered"
                  }
                }
              }
            }

            Text {
              width: parent.width
              visible: deviceListView.interactive
              opacity: deviceListView.atYEnd ? 0 : 1
              horizontalAlignment: Text.AlignHCenter
              text: "⌄"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: root.bluezAvailable && root.visibleSections.length === 0
          text: !root.adapter ? Commons.I18n.t("bluetooth.noBluetoothAdapter")
              : !root.adapter.enabled ? Commons.I18n.t("bluetooth.turnOnToScan")
              : Commons.I18n.t("bluetooth.scanning")
          color: Qt.darker(root.bar.foreground, 1.5)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
          width: parent.width
        }

        // MirrorOS: bluetoothctl in the terminal for devices that need a code
        // and anything beyond the panel.
        PanelSeparator {
          visible: root.bluezAvailable
          foreground: root.bar.foreground
        }

        Button {
          visible: root.bluezAvailable
          text: "Advanced…"
          bordered: true
          hasCursor: root.cursorActive && root.focusSection === "advanced"
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
          onHovered: function(isHovered) {
            if (!isHovered) return
            root.cursorActive = true
            root.focusSection = "advanced"
            root.actionFocused = false
          }
          onClicked: root.openAdvanced()
        }
      }
    }
  }

  // Two-line device row showing name + live status. Pending state is owned
  // by the panel so it survives rows moving between sections.
  component DeviceRow: CursorSurface {
    id: row
    required property var dev
    required property int rowIndex
    required property string sectionName
    required property bool isDiscovered

    readonly property bool isConnected: dev && dev.connected
    readonly property int devState: dev && dev.state !== undefined ? dev.state : -1
    readonly property string action: root.pendingAction(dev ? dev.address : "")
    // MirrorOS: another row's action is running; this row is dimmed and inert.
    readonly property bool blocked: root.actionBlocked(dev ? dev.address : "")
    readonly property string failureText: root.failureFor(dev ? dev.address : "")
    readonly property string actionTooltip: {
      if (!dev) return ""
      if (isConnected) return Commons.I18n.t("bluetooth.disconnect")
      if (isDiscovered) return Commons.I18n.t("bluetooth.pair")
      return Commons.I18n.t("bluetooth.connect")
    }

    readonly property bool rowSelected: root.cursorActive && root.focusSection === sectionName && root.selectedIndex === rowIndex
    readonly property bool forgetAvailable: (sectionName === "known" || sectionName === "connected") && !isDiscovered
    readonly property bool showForgetButton: forgetAvailable && (rowMouse.containsMouse || rowSelected)

    // MirrorOS: battery level of a connected device, -1 without a reading.
    readonly property int batteryPercent: Model.batteryPercent(dev)
    readonly property color batteryColor: Model.batteryLow(dev) ? root.bar.urgent : root.bar.foreground

    hasCursor: rowSelected && !root.actionFocused
    current: isConnected
    opacity: blocked ? 0.5 : 1.0
    foreground: root.bar.foreground
    fill: root.hoverFill
    currentFill: root.selectedFill

    readonly property string statusText: {
      if (!dev) return ""
      if (action === "forget") return Commons.I18n.t("bluetooth.forgetting")
      if (action === "disconnect" || devState === 2) return Commons.I18n.t("bluetooth.disconnecting")
      if (failureText !== "") return failureText
      if (isConnected) return sectionName === "connected" ? "" : Commons.I18n.t("bluetooth.connectedStatus")
      if (action === "pair" || action === "connect" || devState === 3 || dev.pairing === true) return Commons.I18n.t("bluetooth.connecting")
      if (isDiscovered) return ""
      return ""
    }

    readonly property color statusColor: {
      if (failureText !== "") return root.bar.urgent
      if (isConnected) return root.bar.foreground
      if (action !== "" || devState === 3 || dev.pairing === true) return root.bar.foreground
      return Qt.darker(root.bar.foreground, 1.5)
    }

    implicitHeight: rowContent.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: row.dev ? Qt.PointingHandCursor : Qt.ArrowCursor

      onContainsMouseChanged: if (containsMouse) {
        root.cursorActive = true
        root.focusSection = row.sectionName
        root.selectedIndex = row.rowIndex
        root.actionFocused = false
      }

      onClicked: function(mouse) {
        var dev = root.deviceFor(row)
        if (!dev) return
        if (mouse.button === Qt.RightButton) {
          if (row.isConnected) root.disconnectDevice(dev)
          else if (!row.isDiscovered) root.forgetDevice(dev)
          return
        }
        if (row.isConnected) root.disconnectDevice(dev)
        else root.connectDevice(dev)
      }
    }

    PanelToolTip {
      visible: row.actionTooltip !== "" && rowMouse.containsMouse && !root.actionFocused
      text: row.actionTooltip
      fontFamily: root.bar.fontFamily
    }

    Item {
      id: rowContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(deviceIcon.implicitHeight, info.implicitHeight, forgetBtn.implicitHeight)

      Text {
        id: deviceIcon
        textFormat: Text.PlainText
        text: row.isConnected ? "󰂱" : "󰂯"
        color: row.statusColor
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.heading
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        id: info
        spacing: row.batteryPercent >= 0 ? Style.space(5) : Style.space(1)
        anchors.left: deviceIcon.right
        anchors.leftMargin: Style.space(10)
        // MirrorOS: the Forget slot stays reserved, so nothing moves on hover.
        anchors.right: row.forgetAvailable ? forgetBtn.left : parent.right
        anchors.rightMargin: row.forgetAvailable ? Style.space(8) : 0
        anchors.verticalCenter: parent.verticalCenter

        Item {
          width: parent.width
          implicitHeight: deviceName.implicitHeight

          Text {
            id: deviceName
            textFormat: Text.PlainText
            text: root.deviceLabel(row.dev) || Commons.I18n.t("bluetooth.device")
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
            anchors.left: parent.left
            anchors.right: batteryLabel.visible ? batteryLabel.left : parent.right
            anchors.rightMargin: batteryLabel.visible ? Style.space(8) : 0
          }
          Text {
            id: batteryLabel
            textFormat: Text.PlainText
            visible: row.batteryPercent >= 0
            text: Commons.I18n.formatNumber(row.batteryPercent) + "%"
            color: row.batteryColor
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
          }
        }
        // MirrorOS: the read-only meter of the Resources panel.
        Rectangle {
          visible: row.batteryPercent >= 0
          width: parent.width
          height: Style.space(6)
          radius: height / 2
          color: Util.alpha(root.bar.foreground, 0.12)

          Rectangle {
            visible: row.batteryPercent > 0
            width: Math.max(height, parent.width * row.batteryPercent / 100)
            height: parent.height
            radius: parent.radius
            color: row.batteryColor
          }
        }
        Text {
          textFormat: Text.PlainText
          visible: row.statusText !== ""
          text: row.statusText
          color: row.statusColor
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          // MirrorOS: the failure literal wraps instead of eliding.
          elide: row.failureText !== "" ? Text.ElideNone : Text.ElideRight
          wrapMode: row.failureText !== "" ? Text.WordWrap : Text.NoWrap
          width: parent.width
        }
      }

      PanelActionButton {
        id: forgetBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: row.showForgetButton
        iconText: "󰅙"
        tooltipText: Commons.I18n.t("bluetooth.forget")
        foreground: root.bar.foreground
        hoverColor: root.bar.foreground
        fontFamily: root.bar.fontFamily
        hasCursor: row.rowSelected && root.actionFocused
        onHovered: function(isHovered) {
          if (!isHovered) {
            if (rowMouse.containsMouse) root.actionFocused = false
            return
          }
          root.cursorActive = true
          root.focusSection = row.sectionName
          root.selectedIndex = row.rowIndex
          root.actionFocused = true
        }
        onClicked: {
          var dev = root.deviceFor(row)
          if (!dev) return
          root.forgetDevice(dev)
        }
      }
    }
  }
}
