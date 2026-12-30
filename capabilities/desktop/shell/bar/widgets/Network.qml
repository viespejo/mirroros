import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "../../panels/network/Model.js" as Model

// Adapted from Omarchy shell/plugins/panels/network/Panel.qml at v4.5.0
// (ac2690cd7be4f47e4a255f5e2e78d904d436b068) and the bar widget from
// 7075b61c6aaa5d8589f6e816867508fc96dc49d9 (MIT, Copyright (c) David Heinemeier
// Hansson). Changes: panel IPC lives in the bar (manageIpc false); the owned
// network-status, network-band and network-dns commands replace the Omarchy
// helpers and target an explicit profile UUID; DNS presets need an inline
// confirmation naming the header profile and Custom opens foot; band pills keep
// chosen, current and switching states distinct with Automatic as a pill;
// packet loss is urgent only past the ADR 0028 threshold and network-status
// (which pings) runs only while the panel is open; the captive-portal action
// pauses any Tailscale exit node before opening a fixed plain-HTTP URL with
// xdg-open; clipboard copy passes the value as argv. Removed: QR sharing, speed test, enterprise identity field and
// credential script (an Advanced action opens nmtui instead). Kept from
// MirrorOS: the missing-provider glyph and actionable tooltip. MirrorOS-owned
// with no upstream source: the VPN section (ADR 0025 G8, plan 02-30).
Panel {
  id: root
  moduleName: "omarchy.network"
  manageIpc: false

  readonly property string statusCommand: "/usr/share/mirroros/hardware/network-status"
  readonly property string bandCommand: "/usr/share/mirroros/hardware/network-band"
  readonly property string dnsTool: "/usr/share/mirroros/hardware/network-dns"
  readonly property string exitNodeCommand: "/usr/share/mirroros/hardware/tailscale-exit-node"
  readonly property string enterpriseHint: "Enterprise network: use Advanced…"
  // Custom DNS runs in foot: network-dns names the target profile and reads
  // the servers; empty input exits 6 without a change. Arguments arrive as
  // argv ($1 command, $2 profile UUID), never interpolated into the script.
  readonly property string customDnsScript: "\"$1\" set \"$2\" Custom; code=$?; echo; "
    + "if (( code == 0 )); then echo Done; elif (( code == 6 )); then echo Cancelled; else echo Failed; fi; read -rsn1"

  // Centralized close so callers can't forget to drop the passphrase prompt.
  function close() {
    root.controller.hide()
    cancelPasswordPrompt()
    dismissDnsConfirmation()
    portalError = ""
  }

  function cancelPasswordPrompt() {
    passwordSsid = ""
    passwordText = ""
  }

  // Live connection details from `ip` / /sys / iw.
  property var info: ({})  // { iface, type, ip, prefix, gateway, speed, duplex, ssid, signal, freq, bitrate, rx_bytes, tx_bytes, router_ping_ms, internet_ping_ms }

  // Throughput tracking. Rates are computed as deltas between successive
  // `network-status --verbose` samples (~1.5s apart via detailsPoll).
  // We hold "prev" alongside a timestamp so the first sample after open or
  // after an interface switch doesn't manufacture a spike.
  property real prevRxBytes: 0
  property real prevTxBytes: 0
  property real prevSampleTime: 0
  property string prevIface: ""
  property real downloadRate: 0  // bytes/sec
  property real uploadRate: 0    // bytes/sec
  property string pingIface: ""
  property var routerPingSamples: []
  property var internetPingSamples: []
  property real routerPingLatency: -1
  property real internetPingLatency: -1
  property int internetPingPacketLoss: 0
  readonly property int pingHistoryWindow: 24
  readonly property int pingAverageWindow: 5
  readonly property bool hasInternetPing: Model.internetPingReadable(internetPingSamples, connectivity)
  // Every stat row stays mounted whether or not there is data behind it, so a
  // sample arriving late never reflows the grid. This says whether the numbers
  // are real yet or the row should read "--".
  readonly property bool hasTransferStats: info.rx_bytes !== undefined
  property int connectionPhraseIndex: 0
  readonly property var connectionPhrases: [
    Commons.I18n.t("network.phrase1"),
    Commons.I18n.t("network.phrase2"),
    Commons.I18n.t("network.phrase3"),
    Commons.I18n.t("network.phrase4"),
    Commons.I18n.t("network.phrase5"),
    Commons.I18n.t("network.phrase6"),
    Commons.I18n.t("network.phrase7")
  ]
  readonly property string connectionPhrase: connectionPhrases[connectionPhraseIndex % connectionPhrases.length]
  readonly property bool networkManagerAvailable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property var networkDevices: Networking.devices ? Networking.devices.values : []
  readonly property var wifiDevice: findDevice(DeviceType.Wifi)
  readonly property var wifiNetworkObjects: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
  readonly property var connectedWifiNetwork: findConnectedWifiNetwork()
  property var wifiNetworks: []
  property bool scanning: false
  property bool wifiStationAvailable: false
  property string dnsProvider: ""
  property string pendingDnsProvider: ""
  // Wi-Fi band state from `network-band get`. `bandCurrent` is the band
  // the radio is actually on; `bandSelected` is the pinned choice ("auto" when
  // nothing is pinned), and the two differ whenever Auto is in effect.
  property string bandCurrent: ""
  property string bandSelected: "auto"
  property var bandAvailable: []
  property string pendingBand: ""
  // MirrorOS: the active Wi-Fi profile network-band reported for wifiDevice;
  // a band change targets exactly that device-UUID pair.
  property string bandUuid: ""
  // MirrorOS: a DNS preset waiting for explicit confirmation, bound to the
  // header profile it names ({ provider, uuid, name }). Focus starts on Cancel.
  property var dnsConfirmation: null
  property bool dnsConfirmApplyFocused: false
  property string portalError: ""

  // MirrorOS-owned VPN section (ADR 0025 G8, plan 02-30), no upstream source.
  // OpenConnect profiles come from `vpn-profile list`; Connect opens
  // vpn-connect in foot, so no VPN credential passes through QML. Disconnect
  // runs `vpn-profile disconnect`, which verifies the effective state.
  readonly property string vpnProfileCommand: "/usr/share/mirroros/hardware/vpn-profile"
  property var vpnProfiles: []  // [{ uuid, state, name }]
  property string vpnPendingUuid: ""
  property var vpnFailure: null  // { uuid, text }
  property int vpnIndex: 0
  readonly property bool vpnShown: networkManagerAvailable && vpnProfiles.length > 0
  readonly property bool vpnAnyBusy: vpnProfiles.some(function(p) { return p.state === "active" || p.state === "activating" })

  // Per-row in-flight state. `actionSsid` flips on for the row whose action
  // is currently running so it can render "Connecting…" / "Disconnecting…" /
  // "Forgetting…". `passwordSsid` is the row currently expanded into
  // password-entry mode; we keep it open across refresh cycles so a slow scan
  // doesn't collapse the input the user is typing into. Rows must gate
  // comparisons on the matching `*Kind`/`*Reason` being non-empty so a
  // hidden-SSID row (ssid == "") doesn't collide with the "" defaults.
  property string actionSsid: ""
  property string actionKind: ""  // "connect" | "disconnect" | "forget"
  property string failureSsid: ""
  property string failureReason: ""
  property string passwordSsid: ""
  property string passwordText: ""

  // ConnectionFailReason values as a plain object, so Model.js helpers stay
  // pure JS and Node-testable.
  readonly property var connectionFailReasons: ({
    NoSecrets: ConnectionFailReason.NoSecrets,
    WifiAuthTimeout: ConnectionFailReason.WifiAuthTimeout,
    WifiNetworkLost: ConnectionFailReason.WifiNetworkLost,
    WifiClientDisconnected: ConnectionFailReason.WifiClientDisconnected,
    WifiClientFailed: ConnectionFailReason.WifiClientFailed
  })

  // True while any wifi action is mid-flight. Rows
  // disable themselves on this so clicks on the other rows don't silently
  // no-op against runNetworkAction's serialized guard.
  readonly property bool busy: actionKind !== ""

  // Index into `wifiNetworks` for keyboard navigation. -1 = no selection.
  property int selectedIndex: -1
  property bool wifiActionFocused: false
  property bool cursorActive: false

  // Keyboard focus zone for the panel. j/k crosses row boundaries:
  // header actions ⇄ portal ⇄ band ⇄ DNS row ⇄ DNS confirmation ⇄ VPN rows ⇄
  // Wi-Fi networks ⇄ Advanced. h/l move within header actions, band pills, DNS
  // providers or the confirmation buttons.
  property string focusSection: "dns"  // "header" | "portal" | "band" | "dns" | "dnsConfirm" | "vpn" | "wifi" | "advanced"
  property int headerIndex: 0
  readonly property bool canDisconnect: !!connectedWifiNetwork
  readonly property bool headerHasDisconnect: false
  // The hero switch is the Wi-Fi radio, so it only exists when there is a
  // radio to switch. On a wired box it would otherwise sit there reading
  // "off" beside a perfectly live Ethernet connection.
  readonly property bool canToggleWifi: networkManagerAvailable && wifiStationAvailable
  readonly property int toggleHeaderIndex: canToggleWifi ? 0 : -1
  readonly property int headerActionCount: canToggleWifi ? 1 : 0
  readonly property bool toggleHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === toggleHeaderIndex
  readonly property string toggleHint: Networking.wifiEnabled ? Commons.I18n.t("network.turnWifiOff") : Commons.I18n.t("network.turnWifiOn")
  readonly property var dnsProviders: ["DHCP", "Cloudflare", "Google", "Custom"]
  property int dnsIndex: 0
  // ["2.4", "5", ...], or empty when there is nothing to choose between.
  // Wi-Fi only: on Ethernet the band of a secondary radio is not what the
  // panel is describing.
  // `bandBusy` keeps the section mounted across the reconnect a band change
  // causes: `kind` stops being "wifi" for a second or two in the middle of it,
  // and without this the whole segment would vanish and rebuild itself.
  // Worth showing when there is a real choice, or when a pin is in force even
  // though only one band answers right now -- otherwise the Automatic switch
  // vanishes and the pin becomes unclearable from the panel.
  readonly property bool canSelectBand: (kind === "wifi" || bandBusy)
    && (bandAvailable.length > 1 || bandSelected !== "auto")
  // MirrorOS (G14): Automatic is a pill beside the bands, so the chosen state
  // (profile band or Automatic) is always the one filled pill. A pinned band
  // that no longer answers stays listed so the pin remains visible.
  readonly property var bandOptions: {
    var list = ["auto"].concat(bandAvailable)
    if (bandSelected !== "auto" && list.indexOf(bandSelected) < 0) list.push(bandSelected)
    return list
  }
  readonly property bool bandBusy: pendingBand !== ""
  // The DNS pills show a choice the moment it's made, and fall back if it fails.
  readonly property string dnsEffective: pendingDnsProvider !== "" ? pendingDnsProvider : dnsProvider
  // MirrorOS: DNS applies only to the header profile (the default-route
  // device's active connection reported by network-status), and only to a
  // Wi-Fi or Ethernet profile.
  readonly property string dnsTargetUuid: info.uuid || ""
  readonly property bool dnsAvailable: dnsTargetUuid !== ""
    && (info.connection_type === "802-11-wireless" || info.connection_type === "802-3-ethernet")
  readonly property bool dnsBusy: pendingDnsProvider !== ""
  readonly property bool dnsConfirmationShown: Model.dnsConfirmationValid(dnsConfirmation, dnsTargetUuid)
  readonly property bool lossUrgent: hasInternetPing && Model.packetLossUrgent(internetPingSamples)
  property int bandIndex: 0

  onHeaderActionCountChanged: clampHeaderIndex()

  // Availability shifts as scans land, so the option list can shrink out from
  // under the cursor. Clamp the index and evacuate the section before it
  // disappears, or the panel is left highlighting nothing.
  onBandOptionsChanged: {
    if (bandIndex > bandOptions.length - 1) bandIndex = Math.max(0, bandOptions.length - 1)
  }

  onCanSelectBandChanged: {
    if (!canSelectBand && focusSection === "band") focusSection = "dns"
  }

  onDnsConfirmationShownChanged: {
    if (!dnsConfirmationShown && focusSection === "dnsConfirm") focusSection = "dns"
  }

  onVpnShownChanged: {
    if (!vpnShown && focusSection === "vpn") focusSection = "dns"
  }

  onVpnProfilesChanged: {
    if (vpnIndex > vpnProfiles.length - 1) vpnIndex = Math.max(0, vpnProfiles.length - 1)
  }

  function clampHeaderIndex() {
    var max = Math.max(0, headerActionCount - 1)
    if (headerIndex > max) headerIndex = max
    if (headerIndex < 0) headerIndex = 0
  }

  function selectHeaderByDelta(delta) {
    headerIndex = Math.max(0, Math.min(headerActionCount - 1, headerIndex + delta))
  }

  function toggleNetwork() {
    if (!networkManagerAvailable) return
    Networking.wifiEnabled = !Networking.wifiEnabled
    Qt.callLater(function() { root.refresh() })
  }

  function activateHeader() {
    if (headerIndex === toggleHeaderIndex) toggleNetwork()
  }

  function setHeaderCursor(index) {
    cursorActive = true
    focusSection = "header"
    headerIndex = index
  }

  function selectDnsByDelta(delta) {
    dnsIndex = Math.max(0, Math.min(dnsProviders.length - 1, dnsIndex + delta))
  }

  function activateDns() {
    if (dnsIndex < 0 || dnsIndex >= dnsProviders.length) return
    setDns(dnsProviders[dnsIndex])
  }

  function selectBandByDelta(delta) {
    bandIndex = Math.max(0, Math.min(bandOptions.length - 1, bandIndex + delta))
  }

  function activateBand() {
    if (bandIndex < 0 || bandIndex >= bandOptions.length) return
    setBand(bandOptions[bandIndex])
  }

  // Park the cursor on the chosen band (or Automatic), so opening the panel
  // highlights the pill the user would expect.
  function syncBandIndex() {
    var idx = bandOptions.indexOf(bandSelected)
    bandIndex = idx >= 0 ? idx : 0
  }

  function bandLabel(band) {
    return Model.bandLabel(band, Commons.I18n.t, Commons.I18n.formatNumber)
  }

  function bandTooltip(band) {
    return Model.bandTooltip(band, Commons.I18n.t, Commons.I18n.formatNumber)
  }

  // Single cursor model: exactly one highlighted spot across the whole
  // panel, located via `focusSection` + (`headerIndex` | `dnsIndex` |
  // `selectedIndex`). Mouse hover and keyboard nav both mutate this state
  // at the root; items never read containsMouse for visuals. See
  // CursorSurface for the shared chrome shared by rows and pills.
  readonly property color hoverFill: bar ? Style.hoverFillFor(bar.foreground, Commons.Color.accent) : "transparent"
  readonly property color selectedFill: bar ? Style.selectedFillFor(bar.foreground, Commons.Color.accent) : "transparent"

  // scannerEnabled lives on the shared WifiDevice, which has no reference
  // counting, and a bar widget is instantiated once per monitor. Tracking the
  // device this instance turned scanning on for keeps the release correct when
  // the panel closes, the device is replaced, or the widget is destroyed —
  // without a closed instance ever claiming the scanner.
  property var scannerDevice: null
  property bool otherNetworksOpen: false

  function toggleOtherNetworks() {
    if (!opened || !wifiDevice) return
    if (otherNetworksOpen) {
      stopOtherNetworks()
    } else {
      otherNetworksOpen = true
      scanning = true
      scanRestart.start()
    }
  }

  function stopOtherNetworks() {
    otherNetworksOpen = false
    scanRestart.stop()
    scanDone.stop()
    scanning = false
    setScannerEnabled(false)
    syncWifiNetworks()
  }

  function setScannerEnabled(enabled) {
    var nextDevice = enabled && opened && otherNetworksOpen ? wifiDevice : null

    if (scannerDevice && scannerDevice !== nextDevice)
      scannerDevice.scannerEnabled = false

    scannerDevice = nextDevice

    if (scannerDevice)
      scannerDevice.scannerEnabled = enabled
  }

  Component.onDestruction: {
    if (scannerDevice) scannerDevice.scannerEnabled = false
  }

  // KeyboardPanel primes layer-shell focus whenever the panel opens. That's
  // what makes the SUPER+CTRL+W keybind land here with navigation ready.
  onOpenedChanged: {
    if (opened) {
      refresh()
      selectedIndex = wifiNetworks.length > 0 ? 0 : -1
      wifiActionFocused = false
      focusSection = hasCaptivePortal ? "portal" : (wifiNetworks.length > 0 ? "wifi" : "dns")
      var idx = dnsProviders.indexOf(dnsProvider)
      dnsIndex = idx >= 0 ? idx : 0
      syncBandIndex()
      dismissDnsConfirmation()
      portalError = ""
      cursorActive = hasCaptivePortal
      refreshVpn()
    } else {
      // MirrorOS: VPN reads stop with the panel; rows and failure literals
      // are not carried over to the next open.
      vpnListProc.running = false
      vpnProfiles = []
      vpnFailure = null
      // MirrorOS (ADR 0028): network-status pings, so nothing may outlive the
      // open panel; a run still in flight is stopped and its output ignored.
      detailsProc.running = false
      stopOtherNetworks()
      // Reset throughput tracking so the next open doesn't compute a fake
      // rate from a sample taken minutes ago.
      prevSampleTime = 0
      downloadRate = 0
      uploadRate = 0
      pingIface = ""
      routerPingSamples = []
      internetPingSamples = []
      routerPingLatency = -1
      internetPingLatency = -1
      internetPingPacketLoss = 0
    }
  }

  // When the passphrase prompt closes (Esc / Cancel / success) restore
  // focus to the keyCatcher so j/k/Enter resume working without a click.
  // The KeyboardPanel's focusTarget covers initial popup-open; this handles
  // the inline-editor case where focus was handed off to a child.
  onPasswordSsidChanged: {
    if (passwordSsid === "" && opened) {
      passwordText = ""
      Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
    }
  }

  // Keep selectedIndex valid as scans refresh the network list.
  // If the list empties (station gone, e.g. wifi off), bounce the cursor
  // back to the DNS row so the panel doesn't end up with no cursor at all.
  onWifiNetworksChanged: {
    if (wifiNetworks.length === 0) {
      selectedIndex = -1
      wifiActionFocused = false
      if (focusSection === "wifi") focusSection = "dns"
    } else if (passwordSsid !== "") {
      var passwordIndex = wifiIndexForSsid(passwordSsid)
      if (passwordIndex >= 0) {
        selectedIndex = passwordIndex
        focusSection = "wifi"
      }
    } else if (selectedIndex >= wifiNetworks.length) {
      selectedIndex = wifiNetworks.length - 1
    } else if (selectedIndex < 0 && opened) {
      selectedIndex = 0
    }

    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length || !canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
    }
  }

  onWifiDeviceChanged: {
    stopOtherNetworks()
    if (focusSection === "otherNetworks" && !wifiDevice) focusSection = "advanced"
    resetActiveApSignal()
  }

  // MirrorOS: Quickshell removes unsaved networks one by one when the scanner
  // stops, so a synchronous sync per change rebuilt the list once per network
  // and blocked the shell for over a second with ~95 networks nearby (T14s);
  // one deferred sync per event-loop turn coalesces the burst.
  onWifiNetworkObjectsChanged: Qt.callLater(syncWifiNetworks)

  function selectByDelta(delta) {
    if (wifiNetworks.length === 0) { selectedIndex = -1; return }
    if (selectedIndex < 0) selectedIndex = delta > 0 ? 0 : wifiNetworks.length - 1
    else selectedIndex = Math.max(0, Math.min(wifiNetworks.length - 1, selectedIndex + delta))
    wifiActionFocused = false
  }

  function canForgetNetwork(net) {
    return Model.canForgetNetwork(net)
  }

  // MirrorOS: enterprise (802.1X) credentials are never collected here; such
  // networks are set up through nmtui (Advanced…).
  function isEnterpriseSecurity(security) {
    return security === WifiSecurityType.Wpa2Eap || security === WifiSecurityType.WpaEap
  }

  function selectWifiActionByDelta(delta) {
    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    if (!canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
      return
    }
    if (delta > 0) wifiActionFocused = true
    else if (delta < 0) wifiActionFocused = false
  }

  // Enter/Space on the highlighted row. Mirrors row-click semantics:
  // connected → disconnect, credentials-required/unknown → prompt,
  // passwordless/known → connect.
  function activateSelected() {
    if (busy || selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    var net = wifiNetworks[selectedIndex]
    if (!net) return
    if (wifiActionFocused && canForgetNetwork(net)) { forget(net); return }
    // Only act on a row that still resolves. disconnect() falls back to
    // connectedWifiNetwork when handed null, so a row left stale by scan churn
    // would otherwise tear down whatever is connected now instead.
    if (net.connected) { disconnectRow(net.ssid); return }
    if (requiresCredentials(net.security) && !net.known) {
      if (isEnterpriseSecurity(net.security)) openAdvanced()
      else openPasswordPrompt(net.ssid)
      return
    }
    connectDirectly(net.ssid)
  }

  // Bar pill state, derived from the native NetworkManager service so the
  // icon reflects connection changes without polling. Wired is preferred
  // when both are up, matching the default-route device.
  readonly property var wiredDevice: findDevice(DeviceType.Wired)
  readonly property string kind: {
    if (wiredDevice && wiredDevice.connected) return "ethernet"
    if (connectedWifiNetwork) return "wifi"
    // NetworkManager can leave the active profile out of the device's
    // AvailableConnections, and Quickshell only builds known networks from
    // that list. An OWE transition-mode network does this between scans: the
    // in-use access point carries the hidden "_owetm_" SSID, so the profile
    // for the open SSID looks out of range even while it is connected. Trust
    // the device's own state then instead of flickering to disconnected.
    if (wifiDevice && wifiDevice.connected) return "wifi"
    return "disconnected"
  }
  readonly property int signalStrength: kind === "wifi"
    ? Model.connectedSignalStrength(connectedWifiNetwork ? connectedWifiNetwork.signalStrength : 0, activeApSignal)
    : -1
  // Filled by activeApSignalPoll from nmcli while the connected network has no
  // strength of its own to report.
  property int activeApSignal: -1
  readonly property bool needsActiveApSignal: kind === "wifi"
    && !(connectedWifiNetwork && connectedWifiNetwork.signalStrength > 0)
  // Bumped whenever the cached reading stops describing the current link, so
  // an nmcli read still in flight from before cannot write a stale strength.
  property int activeApSignalGeneration: 0
  property int activeApSignalRequest: -1
  onKindChanged: if (kind !== "wifi") resetActiveApSignal()

  // Switching Wi-Fi networks always passes through a non-"wifi" kind (both the
  // device and the old network drop out of the connected state while the new
  // profile activates), so this also covers a change of network.
  function resetActiveApSignal() {
    activeApSignal = -1
    activeApSignalGeneration++
  }

  function pollActiveApSignal() {
    if (activeApSignalProc.running) return
    activeApSignalRequest = activeApSignalGeneration
    activeApSignalProc.running = true
  }

  function finishActiveApSignal(raw) {
    if (activeApSignalRequest !== activeApSignalGeneration) {
      // The link changed mid-read and the restarted poll skipped while this
      // one was running; read again now instead of a full interval later.
      if (needsActiveApSignal) activeApSignalPoll.restart()
      return
    }
    activeApSignal = Model.parseActiveApSignal(raw)
  }

  function copyToClipboard(value) {
    if (!value || !root.bar) return
    Quickshell.execDetached(["wl-copy", value])
  }

  // NetworkManager performs the HTTP probe (including unexpected page bodies,
  // not just redirects). Consume its native notifications rather than running
  // a second curl loop or mistaking an ordinary timeout for a captive portal.
  readonly property bool connectivityChecksEnabled: networkManagerAvailable
    && Networking.canCheckConnectivity && Networking.connectivityCheckEnabled
  readonly property string connectivity: Model.connectivityState(kind, Networking.connectivity, {
    Portal: NetworkConnectivity.Portal, Limited: NetworkConnectivity.Limited,
    Full: NetworkConnectivity.Full, None: NetworkConnectivity.None
  }, connectivityChecksEnabled)
  readonly property bool hasCaptivePortal: connectivity === "portal"
  readonly property bool restricted: hasCaptivePortal || connectivity === "limited"
  readonly property string icon: Model.connectionIcon(kind, signalStrength, connectivity)
  // Keyed on the device rather than the SSID: on an OWE transition-mode
  // network the listed network comes and goes with every scan while the link
  // stays up, and a real network switch already passes through "disconnected".
  readonly property string connectionKey: kind === "wifi" && wifiDevice
    ? kind + ":" + wifiDevice.name
    : (kind === "ethernet" && wiredDevice ? kind + ":" + wiredDevice.name : "")

  onConnectionKeyChanged: Qt.callLater(checkConnectivity)
  onConnectivityChecksEnabledChanged: Qt.callLater(checkConnectivity)
  onConnectivityChanged: Qt.callLater(restoreExitNode)
  onHasCaptivePortalChanged: {
    if (hasCaptivePortal && opened && passwordSsid === "") {
      focusSection = "portal"
      cursorActive = true
    } else if (!hasCaptivePortal && focusSection === "portal") {
      focusSection = headerActionCount > 0 ? "header" : "dns"
      headerIndex = 0
    }
    if (!hasCaptivePortal) portalError = ""
  }
  onRestrictedChanged: {
    connectionPhraseSwap.stop()
    if (panel.loadedContent) panel.loadedContent.heroMeta.opacity = 1.0
  }

  function checkConnectivity() {
    if (connectivityChecksEnabled && kind !== "disconnected") Networking.checkConnectivity()
  }

  function openCaptivePortal() {
    if (!hasCaptivePortal || pauseExitNodeProc.running || restoreExitNodeProc.running || portalProc.running) return
    portalError = ""
    pauseExitNodeProc.running = true
  }

  function restoreExitNode() {
    if (Model.shouldRestoreExitNode(connectivity, pauseExitNodeProc.running, restoreExitNodeProc.running)) {
      // The helper is a no-op without a marker, including at shell startup.
      restoreExitNodeProc.running = true
    }
  }

  Process {
    id: pauseExitNodeProc
    command: [root.exitNodeCommand, "pause"]
    onExited: function(exitCode) {
      const action = Model.captivePortalPauseAction(exitCode)
      if (action === "open") portalProc.running = true
      else if (action === "refused") root.portalError = "Turn off the Tailscale exit node to sign in"
      else root.portalError = "Could not pause the Tailscale exit node"
      // Full may have arrived while the pause request was still running.
      Qt.callLater(root.restoreExitNode)
    }
  }

  Process {
    id: restoreExitNodeProc
    command: [root.exitNodeCommand, "restore"]
  }

  Process {
    id: portalProc
    // Fixed HTTP URL: let the browser handle the redirect without trusting portal input.
    command: ["mirroros-launch", "--", "xdg-open", Model.captivePortalUrl]
    onExited: function(exitCode) {
      if (exitCode === 0) root.close()
      else root.portalError = "Could not open a web browser"
    }
  }

  // MirrorOS: enterprise networks and anything beyond the panel go through
  // nmtui in the terminal.
  function openAdvanced() {
    Quickshell.execDetached(["mirroros-launch", "--", "foot", "-e", "nmtui"])
    close()
  }

  // Keep checking while login is needed, even with the panel closed in favour
  // of the browser. Normal connected operation relies on NM's own schedule.
  Timer {
    id: connectivityPoll
    interval: 10000
    repeat: true
    running: root.restricted && root.connectivityChecksEnabled
    onTriggered: root.checkConnectivity()
  }

  function refresh() {
    checkConnectivity()
    // MirrorOS (ADR 0028): network-status pings the gateway and the internet
    // probe, so it and its dependants run only while the panel is open.
    if (opened) {
      if (!detailsProc.running) detailsProc.running = true
      refreshDns()
      refreshBand()
    }
    syncWifiNetworks()
  }

  function formatHeaderSpeed(mbps) {
    return Model.formatHeaderSpeed(mbps, Commons.I18n.formatNumber)
  }

  function formatHeaderFreq(mhz) {
    return Model.formatHeaderFreq(mhz, Commons.I18n.formatNumber)
  }

  function headerDetail() {
    return Model.headerDetail(info, Commons.I18n.formatNumber)
  }

  function updateDetails(raw) {
    var next = Model.parseKeyValue(raw)

    // A band change tears the link down and brings it back, and the status
    // command reports nothing at all while there is no route. Publishing that
    // would blank every stat and unmount the whole section mid-toggle, so the
    // last good sample stands until the reconnect settles. A real disconnect is
    // still reported, because nothing is in flight then.
    if (!opened) return
    if (bandBusy && !next.iface) return

    // MirrorOS: a different header profile invalidates a pending DNS
    // confirmation and the provider read for the previous one.
    var profileChanged = (next.uuid || "") !== dnsTargetUuid
    info = next
    if (profileChanged) {
      dismissDnsConfirmation()
      refreshDns()
    }
    updateThroughput(next)
    updatePingLatency(next)
  }

  function updateThroughput(next) {
    var state = Model.throughputState({
      prevIface: prevIface,
      prevRxBytes: prevRxBytes,
      prevTxBytes: prevTxBytes,
      prevSampleTime: prevSampleTime,
      downloadRate: downloadRate,
      uploadRate: uploadRate
    }, next, Date.now() / 1000)

    prevIface = state.prevIface
    prevRxBytes = state.prevRxBytes
    prevTxBytes = state.prevTxBytes
    prevSampleTime = state.prevSampleTime
    downloadRate = state.downloadRate
    uploadRate = state.uploadRate
  }

  function updatePingLatency(next) {
    var state = Model.pingLatencyState({
      pingIface: pingIface,
      routerPingSamples: routerPingSamples,
      internetPingSamples: internetPingSamples
    }, next, pingHistoryWindow, pingAverageWindow)

    pingIface = state.pingIface
    routerPingSamples = state.routerPingSamples
    internetPingSamples = state.internetPingSamples
    routerPingLatency = state.routerPingLatency
    internetPingLatency = state.internetPingLatency
    internetPingPacketLoss = state.internetPingPacketLoss
  }

  function formatBytes(bytes) {
    return Model.formatBytes(bytes, Commons.I18n.formatNumber)
  }

  function formatRate(bytesPerSec) {
    return Model.formatRate(bytesPerSec, Commons.I18n.formatNumber)
  }

  function formatPingLatency(ms) {
    return Model.formatPingLatency(ms, hasInternetPing, Commons.I18n.t, Commons.I18n.formatNumber)
  }

  function formatPacketLoss(percent) {
    return Model.formatPacketLoss(percent, hasInternetPing, Commons.I18n.formatNumber)
  }

  // Prefer a connected device: a machine can expose several NICs of the
  // same type (e.g. an idle onboard port alongside the active adapter),
  // and the first-enumerated one may be carrierless.
  function findDevice(type) {
    var devices = networkDevices || []
    var fallback = null
    for (var i = 0; i < devices.length; i++) {
      var device = devices[i]
      if (!device || device.type !== type) continue
      if (device.connected) return device
      if (!fallback) fallback = device
    }
    return fallback
  }

  function findConnectedWifiNetwork() {
    var networks = wifiNetworkObjects || []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].connected) return networks[i]
    }
    return null
  }

  function syncWifiNetworks() {
    var nets = []
    var networks = wifiNetworkObjects || []

    for (var i = 0; i < networks.length; i++) {
      var network = networks[i]
      if (!network) continue
      checkActionCompletion(network)
      var row = Model.wifiRow(network)
      if (row && (otherNetworksOpen || row.connected || row.known)) nets.push(row)
    }
    wifiNetworks = Model.sortWifiRows(nets)
    wifiStationAvailable = !!wifiDevice
    scanning = false
  }

  function wifiSectionTitle(index) {
    return Model.wifiSectionTitle(wifiNetworks, index, Commons.I18n.t)
  }

  function wifiIconFor(strength) {
    return Model.wifiIconFor(strength)
  }

  // MirrorOS: the provider is read for the header profile only; a refused or
  // stale read leaves no pill filled instead of claiming DHCP.
  function refreshDns() {
    if (dnsProc.running) return
    if (!dnsAvailable) {
      dnsProvider = ""
      return
    }
    dnsProc.target = dnsTargetUuid
    dnsProc.command = [dnsTool, "get", dnsTargetUuid]
    dnsProc.running = true
  }

  function updateDns(raw, target) {
    if (target !== dnsTargetUuid) {
      Qt.callLater(refreshDns)
      return
    }
    var value = String(raw || "").trim()
    dnsProvider = dnsProviders.indexOf(value) >= 0 ? value : ""
  }

  function refreshBand() {
    if (bandProc.running) return
    if (!wifiDevice) {
      updateBand("")
      return
    }
    bandProc.command = [bandCommand, "get", wifiDevice.name]
    bandProc.running = true
  }

  function updateBand(raw) {
    var status = Model.parseBandStatus(raw)

    // Mid-reconnect there is no connected station, so the command reports
    // nothing. Publishing that would empty the option list and unmount the
    // section on every toggle -- same guard as updateDetails.
    if (bandBusy && status.available.length === 0) return

    bandCurrent = status.band
    bandSelected = status.selected
    bandAvailable = status.available
    bandUuid = Model.parseKeyValue(raw).uuid || ""
  }

  // Pinning a band reassociates, but the panel deliberately stays open: the
  // reconnect is the thing you want to watch, and the details rows above
  // report it as it happens.
  // MirrorOS: the change targets the connected Wi-Fi device and the profile
  // network-band reported on it; the command refuses a pair that no longer
  // matches. Activations while a switch runs, and of the chosen band, are
  // ignored.
  function setBand(band) {
    if (!band || bandBusy || actionProc.running || !wifiDevice || bandUuid === "") return
    if (band === bandSelected) return

    root.pendingBand = band
    actionProc.command = [bandCommand, "set", wifiDevice.name, bandUuid, band]
    actionProc.running = true
  }

  // MirrorOS: presets change nothing until confirmed for the header profile;
  // Custom changes nothing until the terminal reads servers, so it opens
  // directly.
  function setDns(provider) {
    if (!provider || dnsBusy || actionProc.running || !dnsAvailable) return

    if (provider === "Custom") {
      dismissDnsConfirmation()
      Quickshell.execDetached(["mirroros-launch", "--", "foot", "-e", "bash", "-c", root.customDnsScript,
        "network-dns", root.dnsTool, root.dnsTargetUuid])
      root.close()
      return
    }

    dnsConfirmation = { provider: provider, uuid: dnsTargetUuid, name: info.connection || info.iface || "" }
    dnsConfirmApplyFocused = false
    cursorActive = true
    focusSection = "dnsConfirm"
  }

  // The panel stays open, so the choice can be seen taking hold and another
  // tried without reopening it.
  function applyDnsConfirmation() {
    if (!dnsConfirmationShown || dnsBusy || actionProc.running) return
    var confirmation = dnsConfirmation
    dismissDnsConfirmation()
    focusSection = "dns"
    root.pendingDnsProvider = confirmation.provider
    actionProc.command = [dnsTool, "set", confirmation.uuid, confirmation.provider]
    actionProc.running = true
  }

  function dismissDnsConfirmation() {
    dnsConfirmation = null
    dnsConfirmApplyFocused = false
    if (focusSection === "dnsConfirm") focusSection = "dns"
  }

  function vpnProfileFor(uuid) {
    for (var i = 0; i < vpnProfiles.length; i++)
      if (vpnProfiles[i].uuid === uuid) return vpnProfiles[i]
    return null
  }

  function vpnActionFor(profile) {
    return profile ? Model.vpnRowAction(profile.state, vpnAnyBusy, vpnPendingUuid, profile.uuid) : "none"
  }

  function vpnFailureFor(uuid) {
    return vpnFailure && vpnFailure.uuid === uuid ? vpnFailure.text : ""
  }

  // Polling, not events: Quickshell.Networking (0.3.2) exposes no VPN or
  // active-connection API. Revisit if a future Quickshell exposes VPN
  // connections. A tick is skipped while a read is still running.
  function refreshVpn() {
    if (!opened || vpnListProc.running) return
    vpnListProc.running = true
  }

  // A failed read hides the section rather than showing stale rows. A failure
  // literal clears once its profile reads inactive (or is gone). Rows are only
  // replaced when they change, so polling does not rebuild the list.
  function updateVpn(exitCode, raw) {
    if (!opened) return
    var rows = exitCode === 0 ? Model.parseVpnProfiles(raw) : []
    if (JSON.stringify(rows) !== JSON.stringify(vpnProfiles)) vpnProfiles = rows
    if (vpnFailure) {
      var failed = vpnProfileFor(vpnFailure.uuid)
      if (!failed || failed.state === "inactive") vpnFailure = null
    }
  }

  // Connect hands the whole authentication to vpn-connect in a terminal and
  // closes the panel; the wrapper reports Connected, Cancelled or Failed.
  function connectVpn(uuid) {
    if (vpnActionFor(vpnProfileFor(uuid)) !== "connect") return
    Quickshell.execDetached(["mirroros-launch", "--", "foot", "-e", "bash", "-c", Model.vpnConnectScript, "vpn-connect", "/usr/share/mirroros/hardware/vpn-connect", uuid])
    root.close()
  }

  // The panel stays open to show the verified result on the acting row; one
  // Disconnect at a time, repeats ignored.
  function disconnectVpn(uuid) {
    if (vpnDisconnectProc.running || vpnActionFor(vpnProfileFor(uuid)) !== "disconnect") return
    vpnFailure = null
    vpnPendingUuid = uuid
    vpnDisconnectProc.command = [vpnProfileCommand, "disconnect", uuid]
    vpnDisconnectProc.running = true
  }

  function finishVpnDisconnect(exitCode) {
    var uuid = vpnPendingUuid
    vpnPendingUuid = ""
    if (exitCode !== 0 && opened) vpnFailure = { uuid: uuid, text: Model.vpnDisconnectFailure(exitCode) }
    refreshVpn()
  }

  // Enter on a VPN row presses its only button; nothing without an action.
  function activateVpn() {
    if (vpnIndex < 0 || vpnIndex >= vpnProfiles.length) return
    var profile = vpnProfiles[vpnIndex]
    var action = vpnActionFor(profile)
    if (action === "connect") connectVpn(profile.uuid)
    else if (action === "disconnect") disconnectVpn(profile.uuid)
  }

  function requiresCredentials(security) {
    return Model.requiresCredentials(security, WifiSecurityType.Open, WifiSecurityType.Owe)
  }

  function openPasswordPrompt(ssid) {
    if (passwordSsid !== ssid) passwordText = ""
    passwordSsid = ssid
  }

  function networkForSsid(ssid) {
    var networks = wifiNetworkObjects || []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].name === ssid) return networks[i]
    }
    return null
  }

  function wifiIndexForSsid(ssid) {
    for (var i = 0; i < wifiNetworks.length; i++) {
      if (wifiNetworks[i] && wifiNetworks[i].ssid === ssid) return i
    }
    return -1
  }

  function runNetworkAction(kind, network, callback) {
    if (actionKind !== "" || !network) return
    var ssid = network.name || ""
    actionSsid = ssid
    actionKind = kind
    failureSsid = ""
    failureReason = ""
    callback(network)
    // Safety net: if onExited never fires (process death, signal handler
    // throws, etc.), clear the busy state so the row doesn't get stuck on
    // "Connecting…" / "Disconnecting…" forever.
    actionTimeout.restart()
  }

  function clearNetworkAction() {
    actionTimeout.stop()
    if (actionKind === "connect") passwordSsid = ""
    failureSsid = ""
    failureReason = ""
    actionSsid = ""
    actionKind = ""
    refresh()
  }

  function failNetworkAction(network, reason) {
    if (!network || actionKind === "" || actionSsid !== (network.name || "")) return
    actionTimeout.stop()
    failureSsid = actionSsid
    // MirrorOS: a saved enterprise profile without secrets is completed in nmtui.
    failureReason = isEnterpriseSecurity(network.security) && reason === ConnectionFailReason.NoSecrets
      ? enterpriseHint : networkFailureReason(reason, requiresCredentials(network.security))
    actionSsid = ""
    actionKind = ""
    refresh()
  }

  function networkFailureReason(reason, needsCredentials) {
    return Model.networkFailureReason(reason, needsCredentials, connectionFailReasons, Commons.I18n.t)
  }

  function shouldRepromptPassphrase(reason, needsCredentials) {
    return Model.shouldRepromptPassphrase(reason, needsCredentials, connectionFailReasons)
  }

  function checkActionCompletion(network) {
    if (!network || actionKind === "" || actionSsid !== (network.name || "")) return
    if (actionKind === "connect" && network.connected) clearNetworkAction()
    else if (actionKind === "disconnect" && !network.connected && !network.stateChanging) clearNetworkAction()
    else if (actionKind === "forget" && !network.known && !network.stateChanging) clearNetworkAction()
  }

  function connectDirectly(ssid) {
    runNetworkAction("connect", networkForSsid(ssid), function(network) { network.connect() })
  }

  function connectWithPassphrase(ssid, passphrase) {
    runNetworkAction("connect", networkForSsid(ssid), function(network) { network.connectWithPsk(passphrase) })
  }

  function disconnect(network) {
    runNetworkAction("disconnect", network || connectedWifiNetwork, function(net) { net.disconnect() })
  }

  // Disconnect from a row's SSID. Rows are primitive snapshots that can outlive
  // their WifiNetwork, and disconnect()'s null fallback targets whatever is
  // connected now, so a stale row must do nothing rather than hit an unrelated
  // network. Callers that mean "drop the current connection" call disconnect().
  function disconnectRow(ssid) {
    var network = networkForSsid(ssid)
    if (network) disconnect(network)
  }

  function forget(net) {
    runNetworkAction("forget", net ? networkForSsid(net.ssid) : null, function(network) { network.forget() })
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: {
    refresh()
    Qt.callLater(restoreExitNode)
  }

  // Pulls everything we want about the active route's interface in one shot.
  Process {
    id: detailsProc
    command: [root.statusCommand, "--verbose"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateDetails(text)
    }
  }

  // Reads the in-use access point's strength without triggering a scan, for
  // the connected network that has none of its own (see signalStrength).
  Process {
    id: activeApSignalProc
    command: ["nmcli", "-t", "-f", "IN-USE,SIGNAL", "device", "wifi", "list", "ifname", root.wifiDevice ? root.wifiDevice.name : "", "--rescan", "no"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.finishActiveApSignal(text)
    }
  }

  Timer {
    id: activeApSignalPoll
    interval: 5000
    repeat: true
    triggeredOnStart: true
    running: root.needsActiveApSignal
    onTriggered: root.pollActiveApSignal()
  }

  Timer {
    id: scanRestart
    interval: 100
    repeat: false
    onTriggered: {
      if (root.opened && root.otherNetworksOpen && root.wifiDevice) {
        root.setScannerEnabled(true)
        scanDone.start()
      }
    }
  }

  Timer {
    id: scanDone
    interval: 1500
    repeat: false
    onTriggered: root.syncWifiNetworks()
  }

  Process {
    id: dnsProc
    property string target: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateDns(text, dnsProc.target)
    }
  }

  Process {
    id: bandProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateBand(text)
    }
  }

  // Slower than detailsPoll on purpose: this shells out to nmcli several times,
  // and band availability only moves when a scan turns up a new BSSID.
  Timer {
    id: bandPoll
    interval: 4000
    repeat: true
    running: root.opened
    onTriggered: root.refreshBand()
  }

  // MirrorOS: VPN profile reads, only while the panel is open (DEC-084).
  Process {
    id: vpnListProc
    command: [root.vpnProfileCommand, "list"]
    stdout: StdioCollector { id: vpnListStdout; waitForEnd: true }
    onExited: function(exitCode) { root.updateVpn(exitCode, vpnListStdout.text) }
  }

  Timer {
    id: vpnPoll
    interval: 2000
    repeat: true
    running: root.opened
    onTriggered: root.refreshVpn()
  }

  Process {
    id: vpnDisconnectProc
    onExited: function(exitCode) { root.finishVpnDisconnect(exitCode) }
  }

  // Action runner for DNS provider changes. Wi-Fi actions use the
  // Quickshell.Networking NetworkManager backend directly.
  Process {
    id: actionProc
    stdout: StdioCollector { id: actionStdout; waitForEnd: true }
    stderr: StdioCollector { id: actionStderr; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.pendingDnsProvider !== "") {
        if (exitCode === 0) root.dnsProvider = root.pendingDnsProvider
        root.pendingDnsProvider = ""
      }
      if (root.pendingBand !== "") {
        // A refused or reverted pin leaves bandSelected alone, so the pills
        // keep showing what is actually in force rather than what was asked.
        if (exitCode === 0) root.bandSelected = root.pendingBand
        root.pendingBand = ""
        // The panel stayed open through the reconnect, so pull fresh state now
        // instead of leaving stale readings until the next poll tick.
        root.refresh()
      }
    }
  }

  // Poll details while the panel is open so the IP/route header catches up
  // as soon as NetworkManager finishes activating a connection.
  Timer {
    id: detailsPoll
    interval: 1500
    repeat: true
    running: root.opened
    onTriggered: if (!detailsProc.running) detailsProc.running = true
  }

  Timer {
    id: connectionPhraseTimer
    interval: 2800
    running: root.opened && !root.restricted && (root.info.type === "ethernet" || (root.info.type === "wifi" && root.canDisconnect))
    repeat: true
    onTriggered: connectionPhraseSwap.restart()
  }

  SequentialAnimation {
    id: connectionPhraseSwap
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroMeta : null; property: "opacity"
      to: 0.0; duration: Style.duration(150); easing.type: Easing.OutCubic
    }
    ScriptAction {
      script: root.connectionPhraseIndex = (root.connectionPhraseIndex + 1) % root.connectionPhrases.length
    }
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroMeta : null; property: "opacity"
      to: 1.0; duration: Style.duration(200); easing.type: Easing.OutCubic
    }
  }

  Connections {
    target: root
    function onInfoChanged() {
      if (!(root.info.type === "ethernet" || (root.info.type === "wifi" && root.canDisconnect))) {
        connectionPhraseSwap.stop()
        if (panel.loadedContent) panel.loadedContent.heroMeta.opacity = 1.0
      }
    }
  }

  Timer {
    id: actionTimeout
    // Must outlast NetworkManager's 25s supplicant timeout: a wrong saved
    // PSK fails with WifiAuthTimeout at ~25s, and that failure has to land
    // while the action is still tracked to show "Wrong password" and reopen
    // the passphrase prompt.
    interval: 30000
    repeat: false
    onTriggered: {
      if (!root.actionKind) return
      var reason
      if (root.actionKind === "connect") reason = Commons.I18n.t("network.timedOutConnecting")
      else if (root.actionKind === "disconnect") reason = Commons.I18n.t("network.timedOutDisconnecting")
      else reason = Commons.I18n.t("network.timedOutForgetting")
      root.failureSsid = root.actionSsid
      root.failureReason = reason
      root.actionSsid = ""
      root.actionKind = ""
      root.refresh()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.networkManagerAvailable ? root.icon : "\uf071"
    active: root.restricted
    tooltipText: !root.networkManagerAvailable
      ? "Network unavailable: NetworkManager backend is missing; install and start NetworkManager."
      : (root.hasCaptivePortal ? Commons.I18n.t("network.signInToNetwork")
        : (root.restricted ? Commons.I18n.t("network.limitedAccess") : ""))

    onPressed: function(b) {
      if (root.opened) root.close()
      else root.open()
    }
  }

  // Keyboard-driven popup anchored to the bar widget icon. The shared
  // KeyboardPanel handles the layer-shell PanelWindow scaffolding
  // (focus priming on open, screen binding, anchored-to-icon positioning,
  // outside-click via an overlay MouseArea + Region mask that lets the bar
  // remain clickable, fade animation, popout coordination). What stays
  // here is the wifi-specific UI inside.
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    // Catches all unhandled keys for keyboard navigation. AfterItem priority
    // lets the passphrase TextField (a child via focus chain) get its keys
    // first; only events the focused subtree ignores bubble back here.
    content: PanelKeyCatcher {
      id: keyCatcher
      property alias heroMeta: heroMeta
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      // Freeze the cursor model while the inline password prompt is open;
      // the TextField inside owns input until Esc/Enter/Cancel.
      blocked: root.passwordSsid !== ""

      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) {
          root.cursorActive = true
          if (dy >= 0) return
        }
        if (dy !== 0) {
          // Hidden sections drop out of the keyboard chain entirely.
          if (root.focusSection === "header") {
            if (dy > 0) {
              if (root.hasCaptivePortal) {
                root.focusSection = "portal"
              } else if (root.canSelectBand) {
                root.focusSection = "band"
              } else {
                root.focusSection = "dns"
              }
            }
          } else if (root.focusSection === "portal") {
            if (dy < 0 && root.headerActionCount > 0) {
              root.focusSection = "header"
              root.headerIndex = 0
            } else if (dy > 0) {
              root.focusSection = root.canSelectBand ? "band" : "dns"
            }
          } else if (root.focusSection === "band") {
            // MirrorOS: Automatic is the first pill, so the section is one row.
            if (dy < 0) {
              if (root.hasCaptivePortal) {
                root.focusSection = "portal"
              } else if (root.headerActionCount > 0) {
                root.focusSection = "header"
                root.headerIndex = 0
              }
            } else {
              root.focusSection = "dns"
            }
          } else if (root.focusSection === "dns") {
            // k from DNS moves up into the band section when it's on screen,
            // then the disconnect button; otherwise stays put. j drops into the
            // confirmation, the wifi list or Advanced.
            if (dy < 0) {
              if (root.canSelectBand) {
                root.focusSection = "band"
              } else if (root.hasCaptivePortal) {
                root.focusSection = "portal"
              } else if (root.headerActionCount > 0) {
                root.focusSection = "header"
                root.headerIndex = 0
              }
            } else if (root.dnsConfirmationShown) {
              root.focusSection = "dnsConfirm"
            } else if (root.vpnShown) {
              root.focusSection = "vpn"
              root.vpnIndex = 0
            } else if (root.wifiNetworks.length > 0) {
              root.focusSection = "wifi"
              if (root.selectedIndex < 0) root.selectedIndex = 0
            } else {
              root.focusSection = root.wifiStationAvailable ? "otherNetworks" : "advanced"
            }
          } else if (root.focusSection === "dnsConfirm") {
            if (dy < 0) {
              root.focusSection = "dns"
            } else if (root.vpnShown) {
              root.focusSection = "vpn"
              root.vpnIndex = 0
            } else if (root.wifiNetworks.length > 0) {
              root.focusSection = "wifi"
              if (root.selectedIndex < 0) root.selectedIndex = 0
            } else {
              root.focusSection = root.wifiStationAvailable ? "otherNetworks" : "advanced"
            }
          } else if (root.focusSection === "vpn") {
            // MirrorOS: vertical keys walk the VPN rows, then leave the section
            // up to DNS (or its confirmation) and down to Wi-Fi or Advanced.
            if (dy < 0) {
              if (root.vpnIndex > 0) root.vpnIndex--
              else root.focusSection = root.dnsConfirmationShown ? "dnsConfirm" : "dns"
            } else if (root.vpnIndex < root.vpnProfiles.length - 1) {
              root.vpnIndex++
            } else if (root.wifiNetworks.length > 0) {
              root.focusSection = "wifi"
              if (root.selectedIndex < 0) root.selectedIndex = 0
            } else {
              root.focusSection = root.wifiStationAvailable ? "otherNetworks" : "advanced"
            }
          } else if (root.focusSection === "advanced" || root.focusSection === "otherNetworks") {
            if (dy > 0 && root.focusSection === "otherNetworks") {
              root.focusSection = "advanced"
            } else if (dy < 0) {
              if (root.focusSection === "advanced" && root.wifiStationAvailable) {
                root.focusSection = "otherNetworks"
              } else if (root.wifiNetworks.length > 0) {
                root.focusSection = "wifi"
                root.selectedIndex = root.wifiNetworks.length - 1
                root.wifiActionFocused = false
              } else if (root.vpnShown) {
                root.focusSection = "vpn"
                root.vpnIndex = root.vpnProfiles.length - 1
              } else {
                root.focusSection = root.dnsConfirmationShown ? "dnsConfirm" : "dns"
              }
            }
          } else {  // wifi
            // k from the top row escapes back up to the DNS row rather than
            // wrapping around to the bottom of the list; j from the last row
            // reaches Other networks or Advanced.
            if (dy < 0 && root.selectedIndex <= 0) {
              if (root.vpnShown) {
                root.focusSection = "vpn"
                root.vpnIndex = root.vpnProfiles.length - 1
              } else {
                root.focusSection = root.dnsConfirmationShown ? "dnsConfirm" : "dns"
              }
              root.wifiActionFocused = false
            } else if (dy > 0 && root.selectedIndex >= root.wifiNetworks.length - 1) {
              root.focusSection = root.wifiStationAvailable ? "otherNetworks" : "advanced"
              root.wifiActionFocused = false
            }
            else root.selectByDelta(dy)
          }
        }
        if (dx !== 0) {
          if (root.focusSection === "header") root.selectHeaderByDelta(dx)
          else if (root.focusSection === "band") root.selectBandByDelta(dx)
          else if (root.focusSection === "dns") root.selectDnsByDelta(dx)
          else if (root.focusSection === "dnsConfirm") root.dnsConfirmApplyFocused = dx < 0
          else if (root.focusSection === "wifi") root.selectWifiActionByDelta(dx)
        }
      }
      onActivateRequested: {
        if (root.cursorActive) {
          if (root.focusSection === "header") root.activateHeader()
          else if (root.focusSection === "portal") root.openCaptivePortal()
          else if (root.focusSection === "band") root.activateBand()
          else if (root.focusSection === "dns") root.activateDns()
          else if (root.focusSection === "dnsConfirm") {
            if (root.dnsConfirmApplyFocused) root.applyDnsConfirmation()
            else root.dismissDnsConfirmation()
          }
          else if (root.focusSection === "vpn") root.activateVpn()
          else if (root.focusSection === "otherNetworks") root.toggleOtherNetworks()
          else if (root.focusSection === "advanced") root.openAdvanced()
          else root.activateSelected()
        }
      }
      // MirrorOS: Escape cancels a pending DNS confirmation before closing.
      onCloseRequested: {
        if (root.dnsConfirmation) root.dismissDnsConfirmation()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refresh()
        else if (t === "w" || t === "W") root.toggleNetwork()
      }

    Column {
      id: column
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: Style.space(12)

      // ---------- Hero: network icon · SSID + state · actions ----------
      Item {
        width: parent.width
        implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroActions.implicitHeight)

        // Status only — the switch owns toggling, mouse and keyboard alike.
        Text {
          id: heroIcon
          textFormat: Text.PlainText
          text: root.networkManagerAvailable ? root.icon : "\uf071"
          color: root.restricted ? root.bar.urgent : root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.display
          opacity: root.networkManagerAvailable ? 1.0 : 0.5
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
        }

        // The QR and speed-test actions are removed; the radio switch is the
        // only hero action left.
        RowLayout {
          id: heroActions
          spacing: Style.space(8)
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter

          ToggleSwitch {
            id: powerSwitch
            visible: root.canToggleWifi
            checked: Networking.wifiEnabled
            hasCursor: root.toggleHeaderHasCursor
            foreground: root.bar.foreground
            Layout.alignment: Qt.AlignVCenter
            onHovered: function(on) { if (on) root.setHeaderCursor(root.toggleHeaderIndex) }
            onToggled: root.toggleNetwork()

            PanelToolTip {
              visible: powerSwitch.containsMouse
              text: root.toggleHint
              fontFamily: root.bar.fontFamily
            }
          }
        }

        Column {
          id: heroLabels
          anchors.left: heroIcon.right
          anchors.leftMargin: Style.space(14)
          anchors.right: parent.right
          anchors.rightMargin: heroActions.width > 0 ? heroActions.width + Style.space(12) : 0
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          // Link detail rides inline after the name — "Ethernet (2.5gbit)" —
          // rather than in a pill, which crowded the on/off switch.
          Text {
            id: heroSsid
            textFormat: Text.PlainText
            width: parent.width

            readonly property string title: {
              // The HTTP restriction does not undo association. Show the live
              // SSID even before route/details polling has returned anything.
              if (root.kind === "wifi" && root.connectedWifiNetwork) return root.connectedWifiNetwork.name || "Wi-Fi"
              if (root.info.type === "wifi") return root.info.ssid || "Wi-Fi"
              if (root.info.type === "ethernet") return Commons.I18n.t("network.ethernet")
              return root.info.iface || (root.kind === "disconnected" ? Commons.I18n.t("network.disconnected") : Commons.I18n.t("network.noConnection"))
            }
            readonly property string detail: root.headerDetail()

            text: heroSsid.detail !== "" ? heroSsid.title + " (" + heroSsid.detail + ")" : heroSsid.title
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            id: heroMeta
            textFormat: Text.PlainText
            width: parent.width
            text: {
              // The sign-in button right below already says what a portal needs.
              if (root.hasCaptivePortal) return ""
              if (root.restricted) return Commons.I18n.t("network.limitedAccessHeader")
              if (root.info.type === "wifi") {
                if (root.canDisconnect) return root.connectionPhrase.toUpperCase()
                if (root.kind === "disconnected") return Commons.I18n.t("network.notConnected")
                return ""
              }
              if (root.info.type === "ethernet") return root.connectionPhrase.toUpperCase()
              if (root.kind === "disconnected") return Commons.I18n.t("network.notConnected")
              return ""
            }
            visible: text !== ""
            color: root.restricted ? root.bar.urgent : Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.2
            elide: Text.ElideRight
          }
        }

      }

      // MirrorOS: unavailable provider, stated in the panel as in the bar tooltip.
      Text {
        visible: !root.networkManagerAvailable
        width: parent.width
        textFormat: Text.PlainText
        text: "Network unavailable: NetworkManager backend is missing; install and start NetworkManager."
        color: Qt.darker(root.bar.foreground, 1.4)
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        wrapMode: Text.WordWrap
      }

      Button {
        id: portalAction
        visible: root.hasCaptivePortal
        width: parent.width
        text: Commons.I18n.t("network.openCaptivePortal")
        iconText: "󰏌"
        foreground: root.bar.urgent
        accent: root.bar.urgent
        fontFamily: root.bar.fontFamily
        verticalPadding: Style.space(10)
        bordered: true
        active: true
        hasCursor: root.cursorActive && root.focusSection === "portal"
        onHovered: function(on) {
          if (!on) return
          root.cursorActive = true
          root.focusSection = "portal"
        }
        onClicked: root.openCaptivePortal()
      }

      Text {
        visible: root.hasCaptivePortal && root.portalError !== ""
        width: parent.width
        textFormat: Text.PlainText
        text: root.portalError
        color: root.bar.urgent
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.WordWrap
      }

      // Connection details: transfer metrics first, then IP/Gateway.
      Column {
        visible: !!root.info.iface
        width: parent.width
        spacing: Style.spacing.labelGap

        GridLayout {
          width: parent.width
          columns: 4
          columnSpacing: Style.space(20)
          rowSpacing: Style.spacing.labelGap

          // Always mounted: these two used to appear a beat after the panel
          // opened, once the first probe returned, shoving everything below
          // them down. They now hold their place and read "--" until there is
          // a sample, and while the internet is out of reach.
          InfoLabel { text: Commons.I18n.t("network.ping") }
          DetailValue {
            text: root.formatPingLatency(root.internetPingLatency)
            color: root.lossUrgent ? root.bar.urgent : root.bar.foreground
          }
          InfoLabel { text: Commons.I18n.t("network.packetLoss") }
          DetailValue {
            text: root.formatPacketLoss(root.internetPingPacketLoss)
            color: root.lossUrgent ? root.bar.urgent : root.bar.foreground
          }

          InfoLabel { text: Commons.I18n.t("network.receiving") }
          DetailValue { text: root.hasTransferStats ? root.formatRate(root.downloadRate) : "--" }
          InfoLabel { text: Commons.I18n.t("network.sending") }
          DetailValue { text: root.hasTransferStats ? root.formatRate(root.uploadRate) : "--" }

          InfoLabel { text: Commons.I18n.t("network.downloaded") }
          DetailValue { text: root.hasTransferStats ? root.formatBytes(parseFloat(root.info.rx_bytes || "0")) : "--" }
          InfoLabel { text: Commons.I18n.t("network.uploaded") }
          DetailValue { text: root.hasTransferStats ? root.formatBytes(parseFloat(root.info.tx_bytes || "0")) : "--" }

          InfoLabel { text: Commons.I18n.t("network.ipAddress") }
          DetailValue {
            text: root.info.ip || "--"
            copyable: !!root.info.ip
            tooltipText: Commons.I18n.t("network.copyIp")
          }
          InfoLabel { text: Commons.I18n.t("network.gateway") }
          DetailValue {
            text: root.info.gateway || "--"
            copyable: !!root.info.gateway
            tooltipText: Commons.I18n.t("network.copyGateway")
          }
        }
      }

      // Wi-Fi band selection. Only on Wi-Fi, and only when the network answers
      // on more than one band -- a single-band AP has nothing to toggle.
      PanelSeparator {
        visible: root.canSelectBand
        foreground: root.bar.foreground
      }

      Column {
        visible: root.canSelectBand
        width: parent.width
        spacing: Style.space(10)

        // MirrorOS (G14): one row of pills, Automatic first. The chosen band is
        // the only filled pill, the radio's current band carries a marker,
        // and the keyboard cursor is an outline.
        PanelSectionHeader {
          text: Commons.I18n.t("network.wifiBand")
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
        }

        Row {
          id: bandRow
          width: parent.width
          spacing: Style.space(6)

          readonly property int count: Math.max(1, root.bandOptions.length)
          readonly property real cellWidth: (width - spacing * (count - 1)) / count

          // Wrapper takes modelData/index from the Repeater's delegate
          // context, which doesn't bind into nested `component` declarations,
          // and passes them down explicitly -- same shape as the network
          // list delegate.
          Repeater {
            model: root.bandOptions

            delegate: Item {
              required property var modelData
              required property int index
              width: bandRow.cellWidth
              height: bandPill.implicitHeight

              BandPill {
                id: bandPill
                band: modelData
                slot: index
                width: parent.width
              }
            }
          }
        }
      }

      // DNS provider selection.
      PanelSeparator {
        foreground: root.bar.foreground
      }

      Column {
        width: parent.width
        spacing: Style.space(10)

        PanelSectionHeader {
          text: root.dnsBusy ? Commons.I18n.t("network.dnsProvider") + " · APPLYING…" : Commons.I18n.t("network.dnsProvider")
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
        }

        Row {
          id: dnsRow
          width: parent.width
          spacing: Style.space(6)

          readonly property int count: 4
          readonly property real cellWidth: (width - spacing * (count - 1)) / count

          DnsProviderPill {
            provider: "DHCP"
            index: 0
            tooltipText: Commons.I18n.t("network.dnsFromDhcp")
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }

          DnsProviderPill {
            provider: "Cloudflare"
            index: 1
            tooltipText: Commons.I18n.t("network.setDnsTo").arg("Cloudflare")
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }

          DnsProviderPill {
            provider: "Google"
            index: 2
            tooltipText: Commons.I18n.t("network.setDnsTo").arg("Google")
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }

          DnsProviderPill {
            provider: "Custom"
            index: 3
            tooltipText: Commons.I18n.t("network.setCustomDns")
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }
        }

        // MirrorOS (G12): explicit confirmation naming provider and profile.
        Column {
          visible: root.dnsConfirmationShown
          width: parent.width
          spacing: Style.space(6)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.dnsConfirmationShown
              ? "Set DNS to " + root.dnsConfirmation.provider + " for " + root.dnsConfirmation.name + "?"
              : ""
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Row {
            spacing: Style.space(6)

            Button {
              text: "Apply"
              bordered: true
              fontSize: Style.font.bodySmall
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "dnsConfirm" && root.dnsConfirmApplyFocused
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "dnsConfirm"
                root.dnsConfirmApplyFocused = true
              }
              onClicked: root.applyDnsConfirmation()
            }

            Button {
              text: "Cancel"
              bordered: true
              fontSize: Style.font.bodySmall
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              hasCursor: root.cursorActive && root.focusSection === "dnsConfirm" && !root.dnsConfirmApplyFocused
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "dnsConfirm"
                root.dnsConfirmApplyFocused = false
              }
              onClicked: root.dismissDnsConfirmation()
            }
          }
        }
      }


      // MirrorOS-owned VPN section (ADR 0025 G8, plan 02-30): OpenConnect
      // profiles only, drawn when at least one exists. Its own cap keeps the
      // card on screen next to the Wi-Fi list (RISK-001); the Wi-Fi list cap
      // yields the section's height while it is shown (T14s overflow).
      PanelSeparator {
        id: vpnSeparator
        visible: root.vpnShown
        foreground: root.bar.foreground
      }

      Column {
        id: vpnSection
        visible: root.vpnShown
        width: parent.width
        spacing: Style.space(10)

        PanelSectionHeader {
          text: "VPN"
          foreground: root.bar.foreground
          fontFamily: root.bar.fontFamily
        }

        ListView {
          id: vpnList
          width: parent.width
          height: Math.min(contentHeight, Style.space(96))
          spacing: Style.space(4)
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height

          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          model: root.vpnProfiles
          currentIndex: root.focusSection === "vpn" ? root.vpnIndex : -1
          onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

          delegate: Item {
            required property var modelData
            required property int index
            width: ListView.view.width
            height: vpnRow.implicitHeight

            VpnRow {
              id: vpnRow
              width: parent.width
              profile: modelData
              rowIndex: index
            }
          }
        }
      }

      // Wi-Fi networks (only if a Wi-Fi station is available).
      PanelSeparator {
        visible: root.wifiStationAvailable
        foreground: root.bar.foreground
      }

      PanelSectionHeader {
        visible: root.wifiStationAvailable && root.scanning
        text: Commons.I18n.t("network.scanningWifi")
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
      }

      // Scrollable network list — cap the height so a busy neighbourhood
      // doesn't push the popup off-screen. ListView (vs Repeater+Column)
      // gives us positionViewAtIndex for free, which is what keeps the
      // keyboard-selected row scrolled into view as j/k walk past the
      // visible window.
      ListView {
        id: networkList
        visible: root.wifiStationAvailable
        width: parent.width
        height: Math.min(contentHeight, Style.space(240) - (root.vpnShown ? vpnSeparator.height + vpnSection.height + 2 * column.spacing : 0))
        spacing: Style.space(4)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        model: root.wifiStationAvailable ? root.wifiNetworks : []
        currentIndex: root.selectedIndex
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

        // Wrapper takes the required props from ListView's delegate context
        // (which doesn't bind into nested `component` declarations like
        // NetworkRow) and passes them down explicitly.
        delegate: Item {
          required property var modelData
          required property int index
          readonly property string sectionTitle: root.wifiSectionTitle(index)
          width: ListView.view.width
          height: delegateColumn.implicitHeight

          Column {
            id: delegateColumn
            width: parent.width
            spacing: Style.space(4)

            PanelSectionHeader {
              visible: sectionTitle !== ""
              text: sectionTitle
              foreground: root.bar.foreground
              fontFamily: root.bar.fontFamily
              height: visible ? implicitHeight : 0
            }

            NetworkRow {
              id: row
              width: parent.width
              net: modelData
              index: parent.parent.index
            }
          }
        }
      }

      Button {
        visible: root.wifiStationAvailable
        text: root.otherNetworksOpen ? "Hide other networks" : "Other networks"
        bordered: true
        hasCursor: root.cursorActive && root.focusSection === "otherNetworks"
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onHovered: function(isHovered) {
          if (!isHovered) return
          root.cursorActive = true
          root.focusSection = "otherNetworks"
        }
        onClicked: root.toggleOtherNetworks()
      }

      // MirrorOS: nmtui for enterprise networks and anything beyond the panel.
      PanelSeparator {
        foreground: root.bar.foreground
      }

      Button {
        text: "Advanced…"
        bordered: true
        hasCursor: root.cursorActive && root.focusSection === "advanced"
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onHovered: function(isHovered) {
          if (!isHovered) return
          root.cursorActive = true
          root.focusSection = "advanced"
        }
        onClicked: root.openAdvanced()
      }
    }
    }
  }

  // One Wi-Fi band pill. MirrorOS (G14): `active` (fill) is the chosen band or
  // Automatic, the current radio band carries a " •" marker and never a fill,
  // and the keyboard cursor is an outline drawn over the pill so it never
  // reads as a choice. While a switch runs the target reads "Switching…" and
  // every pill is dimmed and inert.
  component BandPill: Button {
    id: pill
    required property string band
    required property int slot
    readonly property var pillState: Model.bandPillState(band, root.bandSelected, root.bandCurrent, root.pendingBand)

    text: pillState.switching ? "Switching…" : root.bandLabel(band) + (pillState.current ? " •" : "")
    tooltipText: root.bandTooltip(band) + (pillState.current ? " (current band)" : "")
    fontSize: Style.font.bodySmall
    foreground: root.bar.foreground
    fontFamily: root.bar.fontFamily
    horizontalPadding: Style.spacing.controlPaddingX
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
    bordered: true

    active: pillState.filled
    enabled: pillState.enabled
    opacity: pillState.dimmed ? 0.5 : 1

    onClicked: root.setBand(band)

    BorderSurface {
      anchors.fill: parent
      visible: root.cursorActive && root.focusSection === "band" && root.bandIndex === pill.slot
      color: "transparent"
      borderSpec: Border.controlSpec("hover-cursor", root.bar.foreground, Commons.Color.accent)
      radius: Style.cornerRadius
    }

    onHovered: function(isHovered) {
      if (!isHovered) return
      root.cursorActive = true
      root.focusSection = "band"
      root.bandIndex = pill.slot
    }
  }

  // One DNS provider pill. The cursor + current visuals come entirely from
  // CursorSurface; this component just binds them to the panel's cursor
  // state and renders the label/tooltip/click target.
  component DnsProviderPill: Button {
    id: pill
    required property string provider
    required property int index

    text: provider === "Custom" ? Commons.I18n.t("network.dnsCustom") : provider
    fontSize: Style.font.bodySmall
    foreground: root.bar.foreground
    fontFamily: root.bar.fontFamily
    horizontalPadding: Style.spacing.controlPaddingX
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
    bordered: true

    // Map the panel's domain semantics onto Button's structural props:
    // `current DNS` is the pill's `active` fill; the keyboard cursor lights
    // up `hasCursor`.
    active: root.dnsEffective === provider
    hasCursor: root.cursorActive && root.focusSection === "dns" && root.dnsIndex === index
    // MirrorOS: inert and dimmed while a change runs or without a target profile.
    enabled: root.dnsAvailable && !root.dnsBusy
    opacity: enabled ? 1 : 0.5

    onHovered: function(isHovered) {
      if (!isHovered) return
      root.cursorActive = true
      root.focusSection = "dns"
      root.dnsIndex = pill.index
    }
  }

  // A single Wi-Fi network entry. Collapses to a one-line pill normally;
  // expands inline to a passphrase prompt when the user picks a network that
  // requires credentials we do not have. Clicking a connected row
  // disconnects.
  component NetworkRow: CursorSurface {
    id: row
    required property var net
    required property int index

    readonly property bool isConnected: net && net.connected
    readonly property bool isKnown: !!(net && net.known)
    readonly property bool requiresCredentials: net ? root.requiresCredentials(net.security) : false
    readonly property bool isEnterprise: net
      ? (net.security === WifiSecurityType.Wpa2Eap || net.security === WifiSecurityType.WpaEap)
      : false
    readonly property bool canForget: root.canForgetNetwork(net)
    readonly property bool isSelected: root.focusSection === "wifi" && root.selectedIndex === index
    readonly property bool forgetFocused: isSelected && root.wifiActionFocused && canForget
    readonly property bool forgetVisible: canForget && (!requiresCredentials || forgetFocused || rightMouse.containsMouse)

    hasCursor: root.cursorActive && isSelected && !root.wifiActionFocused
    current: isConnected
    foreground: root.bar.foreground
    fill: root.hoverFill
    currentFill: root.selectedFill
    // Gate on the matching *Kind/*Reason being non-empty so a hidden-SSID
    // row (ssid == "") doesn't match the "" defaults of actionSsid etc.
    readonly property bool isBusy: root.actionKind !== "" && root.actionSsid === (net ? net.ssid : "")
    readonly property bool isFailed: root.failureReason !== "" && root.failureSsid === (net ? net.ssid : "")
    readonly property bool isPasswordOpen: root.passwordSsid !== "" && root.passwordSsid === (net ? net.ssid : "")

    // MirrorOS: PSK only, through the native API; never enterprise credentials.
    function submitCredentials() {
      if (!net || root.busy || isEnterprise || root.passwordText.length === 0) return
      root.connectWithPassphrase(net.ssid, root.passwordText)
    }

    Connections {
      target: row.net ? root.networkForSsid(row.net.ssid) : null
      function onConnectionFailed(reason) {
        // Background auto-connect retries fire this too; only reprompt for
        // the connect started from this panel. Checked before
        // failNetworkAction, which clears the action state.
        var ours = root.actionKind === "connect" && root.actionSsid === (row.net.ssid || "")
        root.failNetworkAction(root.networkForSsid(row.net.ssid), reason)
        if (ours && !row.isEnterprise && root.shouldRepromptPassphrase(reason, row.requiresCredentials)) root.openPasswordPrompt(row.net.ssid)
      }
      function onConnectedChanged() {
        if (row.net) root.checkActionCompletion(root.networkForSsid(row.net.ssid))
      }
      function onKnownChanged() {
        if (row.net) root.checkActionCompletion(root.networkForSsid(row.net.ssid))
      }
      function onStateChangingChanged() {
        if (row.net) root.checkActionCompletion(root.networkForSsid(row.net.ssid))
      }
    }

    readonly property string statusText: {
      if (!net) return ""
      if (isPasswordOpen) return ""
      if (isBusy && root.actionKind === "connect") return Commons.I18n.t("network.connecting")
      if (isBusy && root.actionKind === "disconnect") return Commons.I18n.t("network.disconnecting")
      if (isBusy && root.actionKind === "forget") return Commons.I18n.t("network.forgetting")
      if (isFailed) return root.failureReason || Commons.I18n.t("network.failed")
      if (isConnected && root.kind === "wifi" && root.hasCaptivePortal) return Commons.I18n.t("network.signInRequired")
      if (isConnected) return Commons.I18n.t("network.connected")
      if (isEnterprise && !isKnown) return root.enterpriseHint
      return ""
    }

    readonly property color statusColor: {
      if (isFailed) return root.bar.urgent
      if (isBusy) return root.bar.foreground
      if (isConnected && root.kind === "wifi" && root.hasCaptivePortal) return root.bar.urgent
      if (isConnected) return root.bar.foreground
      return Qt.darker(root.bar.foreground, 1.5)
    }

    implicitHeight: rowBody.implicitHeight + (isPasswordOpen ? passwordPanel.implicitHeight + Style.spacing.md : 0)

    MouseArea {
      id: rowMouse
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: rowBody.implicitHeight
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.PointingHandCursor
      enabled: !root.busy

      // Move the cursor here when the mouse enters; mouse leaving doesn't
      // clear it (so the cursor stays where the mouse last was and
      // subsequent j/k pick up from this row).
      onContainsMouseChanged: if (containsMouse) { root.cursorActive = true; root.focusSection = "wifi"; root.selectedIndex = row.index; root.wifiActionFocused = false }

      onClicked: {
        if (!row.net) return
        // Resync cursor in case keyboard nav moved it away while the mouse
        // stayed parked on this row — the click target is unambiguously here.
        root.cursorActive = true
        root.focusSection = "wifi"
        root.selectedIndex = row.index
        root.wifiActionFocused = false
        if (row.isConnected) {
          root.disconnectRow(row.net.ssid)
          return
        }
        if (row.requiresCredentials && !row.isKnown) {
          if (row.isEnterprise) root.openAdvanced()
          else root.openPasswordPrompt(row.net.ssid)
          return
        }
        root.connectDirectly(row.net.ssid)
      }
    }

    Item {
      id: rowBody
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(networkIcon.implicitHeight, networkInfo.implicitHeight, rightAction.implicitHeight) + Style.spacing.rowPaddingX

      Text {
        id: networkIcon
        textFormat: Text.PlainText
        text: row.net ? Model.connectionIcon("wifi", row.net.signal,
          row.isConnected && root.kind === "wifi" ? root.connectivity : "") : ""
        color: row.statusColor
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.title
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      // The right edge shows a lock for networks that require credentials and
      // reveals Forget on hover. Known passwordless networks show Forget
      // directly rather than reserving an invisible or misleading target.
      Item {
        id: rightAction
        visible: row.requiresCredentials || row.canForget
        width: Style.space(22)
        implicitHeight: lockIndicator.implicitHeight
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        Text {
          id: lockIndicator
          textFormat: Text.PlainText
          visible: row.requiresCredentials || row.forgetVisible
          width: parent.width
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: row.forgetVisible ? "󰅙" : "󰌾"
          color: row.forgetVisible ? root.bar.urgent : Qt.darker(root.bar.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.subtitle
        }

        BorderSurface {
          anchors.fill: parent
          visible: row.forgetFocused
          color: Style.hoverFillFor(root.bar.urgent, root.bar.urgent)
          borderSpec: Border.controlSpec("hover-cursor", root.bar.urgent, root.bar.urgent)
          radius: Style.cornerRadius
          z: -1
        }

        MouseArea {
          id: rightMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton
          enabled: row.canForget && !root.busy
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onContainsMouseChanged: if (containsMouse) { root.cursorActive = true; root.focusSection = "wifi"; root.selectedIndex = row.index; root.wifiActionFocused = true }
          onClicked: if (row.net) root.forget(row.net)
        }

        PanelToolTip {
          visible: rightMouse.containsMouse || row.forgetFocused
          text: Commons.I18n.t("network.forgetNetwork")
          fontFamily: root.bar.fontFamily
        }
      }

      Column {
        id: networkInfo
        spacing: Style.space(1)
        anchors.left: networkIcon.right
        anchors.leftMargin: Style.space(10)
        anchors.right: rightAction.visible ? rightAction.left : parent.right
        anchors.rightMargin: rightAction.visible ? Style.space(8) : 0
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          text: row.net ? (row.net.ssid || Commons.I18n.t("network.hidden")) : ""
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
          width: parent.width
        }
        Text {
          textFormat: Text.PlainText
          // Signal strength is conveyed by the wifi-bars icon and the
          // right-edge glyph/buttons carry protection or forget affordances,
          // so the second line only carries action status (Connecting…,
          // Connected, Failed, etc.). Collapses to zero height when empty
          // so rows without status keep a tight one-line look.
          text: row.statusText
          visible: row.statusText !== ""
          height: visible ? implicitHeight : 0
          color: row.statusColor
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
          width: parent.width
        }
      }
    }

    Timer {
      id: failureTimer
      interval: 2000
      running: row.isFailed && row.isPasswordOpen
      onTriggered: {
        root.failureSsid = ""
        root.failureReason = ""
        pwField.forceActiveFocus()
      }
    }

    // Inline passphrase prompt — shown when we hit a protected network we
    // don't have saved credentials for, or when a connect fails because the
    // saved passphrase is wrong. Submitting (Enter or the check button) fires
    // connect; Esc cancels back to the row.
    Item {
      id: passwordPanel
      visible: row.isPasswordOpen
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: rowMouse.bottom
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      anchors.topMargin: Style.space(4)
      implicitHeight: pwField.implicitHeight + Style.spacing.rowGap
      height: implicitHeight

      TextField {
        id: pwField
        visible: !row.isBusy && !row.isFailed
        anchors.left: parent.left
        anchors.right: connectPwBtn.left
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.spacing.rowGap / 2
        anchors.rightMargin: Style.space(6)
        password: true
        placeholderText: Commons.I18n.t("network.passphrase")
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: root.bar.foreground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !row.isBusy
        text: row.isPasswordOpen ? root.passwordText : ""

        onAccepted: row.submitCredentials()
        onTextChanged: if (row.isPasswordOpen && text !== root.passwordText) root.passwordText = text
        Keys.onEscapePressed: root.cancelPasswordPrompt()

        onVisibleChanged: if (visible) Qt.callLater(forceActiveFocus)
        Component.onCompleted: if (visible) Qt.callLater(forceActiveFocus)
      }

      BorderSurface {
        id: statusMsgWrapper
        visible: row.isBusy || row.isFailed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.spacing.controlHeight
        color: Style.normalFillFor(root.bar.foreground)
        borderSpec: Border.controlSpec("normal", root.bar.foreground, Commons.Color.accent)
        radius: Style.cornerRadius

        Text {
          textFormat: Text.PlainText
          anchors.fill: parent
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          text: row.isFailed ? Commons.I18n.t("network.wrongPassword") : Commons.I18n.t("network.connecting")
          color: row.isFailed ? root.bar.urgent : root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }

      // 22×22 right-anchored to line up with lockIndicator above. Esc closes
      // the prompt (handled by pwField.Keys.onEscapePressed)
      // so there's no separate cancel button.
      PanelActionButton {
        id: connectPwBtn
        visible: !row.isBusy && !row.isFailed
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        enabled: row.net && pwField.text.length > 0 && !row.isEnterprise
        iconText: "󰄬"
        tooltipText: Commons.I18n.t("network.connect")
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        onClicked: row.submitCredentials()
      }
    }
  }


  // One OpenConnect profile row (MirrorOS-owned, plan 02-30). The row body is
  // not clickable: only its single button acts, so a stray click never opens
  // a credential terminal. Activating and deactivating rows offer no button.
  component VpnRow: CursorSurface {
    id: vpnRow
    required property var profile
    required property int rowIndex

    readonly property string uuid: profile ? profile.uuid : ""
    readonly property string profileState: profile ? profile.state : ""
    readonly property string action: root.vpnActionFor(profile)
    readonly property bool pending: root.vpnPendingUuid !== "" && root.vpnPendingUuid === uuid
    readonly property bool blocked: root.vpnPendingUuid !== "" && !pending
    readonly property string failureText: root.vpnFailureFor(uuid)
    readonly property string buttonKind: profileState === "active" ? "disconnect" : (profileState === "inactive" ? "connect" : "")
    readonly property string statusText: {
      if (pending) return "Disconnecting\u2026"
      if (failureText !== "") return failureText
      return Model.vpnStateLabel(profileState)
    }
    readonly property color statusColor: {
      if (failureText !== "") return root.bar.urgent
      if (pending || profileState !== "inactive") return root.bar.foreground
      return Qt.darker(root.bar.foreground, 1.5)
    }

    hasCursor: root.cursorActive && root.focusSection === "vpn" && root.vpnIndex === rowIndex
    current: profileState === "active"
    opacity: blocked ? 0.5 : 1.0
    foreground: root.bar.foreground
    fill: root.hoverFill
    currentFill: root.selectedFill
    implicitHeight: vpnRowContent.implicitHeight + Style.spacing.rowPaddingX

    // Hover only moves the cursor here; there is no click handler.
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.NoButton
      onContainsMouseChanged: if (containsMouse) { root.cursorActive = true; root.focusSection = "vpn"; root.vpnIndex = vpnRow.rowIndex }
    }

    Item {
      id: vpnRowContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(vpnIcon.implicitHeight, vpnInfo.implicitHeight, vpnButton.implicitHeight)

      Text {
        id: vpnIcon
        textFormat: Text.PlainText
        text: "󰖂"
        color: vpnRow.statusColor
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.title
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        id: vpnInfo
        spacing: Style.space(1)
        anchors.left: vpnIcon.right
        anchors.leftMargin: Style.space(10)
        anchors.right: vpnButton.visible ? vpnButton.left : parent.right
        anchors.rightMargin: vpnButton.visible ? Style.space(8) : 0
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          text: vpnRow.profile ? vpnRow.profile.name : ""
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
          width: parent.width
        }
        Text {
          textFormat: Text.PlainText
          visible: vpnRow.statusText !== ""
          text: vpnRow.statusText
          color: vpnRow.statusColor
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          elide: vpnRow.failureText !== "" ? Text.ElideNone : Text.ElideRight
          wrapMode: vpnRow.failureText !== "" ? Text.WordWrap : Text.NoWrap
          width: parent.width
        }
      }

      // Dimmed and inert while gated (one VPN at a time, one Disconnect in
      // flight); the acting row shows Disconnecting… instead.
      Button {
        id: vpnButton
        visible: vpnRow.buttonKind !== "" && !vpnRow.pending
        text: vpnRow.buttonKind === "disconnect" ? "Disconnect" : "Connect"
        bordered: true
        fontSize: Style.font.bodySmall
        foreground: root.bar.foreground
        fontFamily: root.bar.fontFamily
        enabled: vpnRow.action === vpnRow.buttonKind
        opacity: enabled || vpnRow.blocked ? 1 : 0.5
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        onHovered: function(isHovered) {
          if (!isHovered) return
          root.cursorActive = true
          root.focusSection = "vpn"
          root.vpnIndex = vpnRow.rowIndex
        }
        onClicked: {
          if (vpnRow.action === "connect") root.connectVpn(vpnRow.uuid)
          else if (vpnRow.action === "disconnect") root.disconnectVpn(vpnRow.uuid)
        }
      }
    }
  }

  component DetailValue: InfoValue {
    property bool copyable: false
    property string tooltipText: Commons.I18n.t("network.copyToClipboard")

    Layout.fillWidth: true
    horizontalAlignment: Text.AlignRight

    MouseArea {
      id: valueMouse
      anchors.fill: parent
      enabled: copyable && parent.text !== ""
      hoverEnabled: enabled
      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: root.copyToClipboard(parent.text)
    }

    PanelToolTip {
      visible: valueMouse.enabled && valueMouse.containsMouse
      text: tooltipText
      fontFamily: root.bar.fontFamily
    }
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
