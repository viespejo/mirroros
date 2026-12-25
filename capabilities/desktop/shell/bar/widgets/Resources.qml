pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../../panels/resources" as Resources
import "../../panels/resources/Model.js" as Model

// Resource indicator and panel (ADR 0054). The hero, column history and label/value pairs are adapted from Omarchy
// shell/plugins/panels/power/Panel.qml at 2ddeb691a80461c233759516d9ae3ecc971b6d36 (MIT, Copyright (c) David
// Heinemeier Hansson); the key hints and footer from Reel qml/Panel.qml at 0d8ed4d (MIT, see sources.md).
// Readings and alerts come from the session's one ResourceState; this file samples nothing.
Panel {
  id: root

  moduleName: "mirroros.resources"

  readonly property var barContext: bar
  readonly property var shell: barContext ? barContext.shell : null
  readonly property Resources.ResourceState resourceState: shell ? shell.resourceState || null : null
  readonly property var typography: Style.font
  readonly property color ink: barForeground
  readonly property color dim: Qt.darker(barForeground, 1.4)
  readonly property color urgent: barContext ? barContext.urgent : Commons.Color.urgent
  readonly property var number: Commons.I18n.formatNumber

  readonly property string cpuText: resourceState && resourceState.cpu ? Model.formatPercent(resourceState.cpu.total, number) : ""
  readonly property string temperatureText: resourceState ? Model.formatTemperature(resourceState.temperature, number) : ""
  readonly property string memoryText: resourceState && resourceState.memory ? Model.formatPercent(resourceState.memory.percent, number) : ""

  property string order: "cpu"
  readonly property var processes: resourceState ? resourceState.topProcesses(order) : []

  // The settings view replaces the readings inside the same panel.
  property bool settingsOpen: false
  property int settingIndex: 0
  readonly property var settingNames: Object.keys(Model.ALERTS)
  readonly property bool saveable: !!shell && !!shell.shellConfigStore && shell.shellConfigStore.writable === true
  // The state this open panel registered with, kept so that it can leave even while the bar is being destroyed.
  property var viewedState: null

  function alerting(name) {
    var alert = resourceState ? resourceState.alerts[name] : null
    return !!alert && alert.active === true
  }
  function level(name) { return alerting(name) ? urgent : ink }

  function settingLabel(name) {
    switch (name) {
      case "cpu": return Commons.I18n.t("resources.cpu")
      case "temperature": return Commons.I18n.t("resources.temperature")
      case "memory": return Commons.I18n.t("resources.memory")
      case "swap": return Commons.I18n.t("resources.diskSwap")
      default: return Commons.I18n.t("resources.disk")
    }
  }
  function settingText(name, value) {
    if (value === Model.OFF) return Commons.I18n.t("resources.off")
    if (name === "temperature") return Model.formatTemperature(value, number)
    return name === "swap" ? Model.text(value, 0, " MiB", number) : Model.formatPercent(value, number)
  }
  // undefined restores the default by removing the override.
  function saveThreshold(name, value) {
    if (saveable) shell.updateEntryInline(moduleName, Model.withThreshold(resourceState.settings, name, value))
  }
  function adjustThreshold(name, direction) {
    if (resourceState) saveThreshold(name, Model.stepThreshold(name, resourceState.thresholds[name], direction))
  }

  function openBtop() {
    close()
    Quickshell.execDetached(["/usr/share/mirroros/compositor/monitor-open"])
  }

  function handleKey(text, modifiers) {
    if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
    var key = text.toLowerCase()
    if (settingsOpen) {
      if (key === "r") saveThreshold(settingNames[settingIndex], undefined)
    } else if (key === "c") order = "cpu"
    else if (key === "m") order = "memory"
    else if (key === "b") openBtop()
    else if (key === "s") settingsOpen = true
  }

  onOpenedChanged: {
    if (viewedState) viewedState.setViewing(root, false)
    viewedState = opened ? resourceState : null
    if (viewedState) viewedState.setViewing(root, true)
    if (opened) {
      settingsOpen = false
      settingIndex = 0
    }
  }
  Component.onDestruction: if (viewedState) viewedState.setViewing(root, false)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // ------------------------------------------------------------ indicator

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: Math.max(Style.space(12), indicator.width + Style.space(8))
    tooltipText: root.resourceState ? [
      [Commons.I18n.t("resources.cpu"), root.cpuText],
      [Commons.I18n.t("resources.temperature"), root.temperatureText],
      [Commons.I18n.t("resources.memory"), root.memoryText],
      [Commons.I18n.t("resources.swap"), root.resourceState.swap ? Model.formatUsage(root.resourceState.swap, root.number) : ""],
      [Commons.I18n.t("resources.disk"), root.resourceState.disk ? Model.formatPercent(root.resourceState.disk.percent, root.number) : ""]
    ].filter(function(row) { return row[1] !== "" }).map(function(row) { return row[0] + " " + row[1] }).join("\n") : ""
    // The bar copies the text when the pointer enters; keep the visible summary current.
    onTooltipTextChanged: if (root.barContext && root.barContext.tooltipTarget === button) root.barContext.tooltipText = tooltipText
    onPressed: function(b) { root.toggle() }

    Row {
      id: indicator
      anchors.centerIn: parent
      height: parent.height
      spacing: Style.space(4)

      Row {
        visible: root.alerting("swap") || root.alerting("disk")
        height: parent.height
        spacing: Style.space(4)
        BarGlyph { visible: root.alerting("swap"); text: "\u{F04E1}"; color: root.urgent }
        BarGlyph { visible: root.alerting("disk"); text: "\u{F02CA}"; color: root.urgent }
      }

      Item {
        id: coreBars
        readonly property var cores: root.resourceState ? root.resourceState.cores : []
        readonly property var geometry: Model.coreBars(cores.length)
        visible: cores.length > 0
        width: Style.spaceReal(geometry.width)
        // As tall as the RAM glyph and the figures, so that all of them share a base line.
        height: Style.space(9)
        anchors.verticalCenter: parent.verticalCenter

        Repeater {
          model: coreBars.cores.length
          Rectangle {
            id: core
            required property int index
            readonly property var reading: coreBars.cores[index]
            readonly property var value: reading ? reading.value : null
            visible: value !== null
            x: Style.spaceReal(index * coreBars.geometry.step)
            width: Style.spaceReal(coreBars.geometry.bar)
            height: coreBars.height
            color: Util.alpha(root.level("cpu"), 0.18)

            Rectangle {
              anchors.bottom: parent.bottom
              width: parent.width
              height: Math.max(1, Math.round(parent.height * (core.value || 0) / 100))
              color: root.level("cpu")
            }
          }
        }
      }

      BarText { visible: text !== ""; text: root.temperatureText; color: root.level("temperature") }

      Row {
        visible: root.memoryText !== ""
        height: parent.height
        spacing: Style.space(3)
        BarGlyph { text: "\uEFC5"; color: root.level("memory") }
        BarText { text: root.memoryText; color: root.level("memory") }
      }
    }
  }

  component BarText: Text {
    textFormat: Text.PlainText
    font.family: root.typography.family
    font.pixelSize: root.typography.body
    renderType: Text.NativeRendering
    anchors.verticalCenter: parent.verticalCenter
  }

  component BarGlyph: OpticalGlyph {
    width: Style.space(12)
    height: Style.space(12)
    fontFamily: root.typography.family
    fontSize: root.typography.body
    paintedSize: Style.space(12)
    anchors.verticalCenter: parent.verticalCenter
  }

  // ---------------------------------------------------------------- panel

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
      anchors.fill: parent
      implicitHeight: body.implicitHeight + footer.height
      onMoveRequested: function(dx, dy) {
        if (root.settingsOpen) {
          if (dy) root.settingIndex = Math.max(0, Math.min(root.settingNames.length - 1, root.settingIndex + dy))
          else root.adjustThreshold(root.settingNames[root.settingIndex], dx)
        } else if (dy && view.interactive) {
          view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + dy * Style.space(40)))
        }
      }
      onCloseRequested: {
        if (root.settingsOpen) root.settingsOpen = false
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text, modifiers) { root.handleKey(text, modifiers) }

      Flickable {
        id: view
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        contentWidth: width
        contentHeight: body.implicitHeight
        interactive: contentHeight > height
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        onInteractiveChanged: if (!interactive) contentY = 0

        Column {
          id: body
          width: view.width

          Readings { visible: !root.settingsOpen }
          Thresholds { visible: root.settingsOpen }
        }
      }

      Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Style.space(32)

        PanelSeparator {
          anchors.top: parent.top
          anchors.topMargin: Style.space(8)
          foreground: root.ink
        }

        Row {
          visible: !root.settingsOpen
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          spacing: Style.space(10)
          KeyHint { keyText: "Tab"; label: Commons.I18n.t("resources.next") }
          KeyHint { keyText: "Esc"; label: Commons.I18n.t("resources.close"); onActivated: root.close() }
          KeyHint { keyText: "S"; label: Commons.I18n.t("resources.settings"); onActivated: root.settingsOpen = true }
        }
        KeyHint {
          visible: !root.settingsOpen
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          keyText: "B"
          label: "btop"
          strong: true
          onActivated: root.openBtop()
        }

        Row {
          visible: root.settingsOpen
          anchors.left: parent.left
          anchors.bottom: parent.bottom
          spacing: Style.space(10)
          KeyHint { keyText: "↑↓"; label: Commons.I18n.t("resources.select") }
          KeyHint { keyText: "←→"; label: Commons.I18n.t("resources.adjust") }
          KeyHint {
            keyText: "R"
            label: Commons.I18n.t("resources.default")
            onActivated: root.saveThreshold(root.settingNames[root.settingIndex], undefined)
          }
          KeyHint { keyText: "Esc"; label: Commons.I18n.t("resources.back"); onActivated: root.settingsOpen = false }
        }
      }
    }
  }

  component Readings: Column {
    id: readings
    width: parent.width
    spacing: Style.space(10)

    // ---------- Hero: CPU icon · title, frequency and temperature · usage ----------
    Item {
      width: parent.width
      implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroPercent.implicitHeight)

      PanelText {
        id: heroIcon
        text: "\u{F0EE0}"
        font.pixelSize: root.typography.display
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      Column {
        id: heroLabels
        anchors.left: heroIcon.right
        anchors.leftMargin: Style.space(14)
        anchors.right: heroPercent.left
        anchors.rightMargin: Style.space(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        PanelText {
          width: parent.width
          text: Commons.I18n.t("resources.processor")
          font.pixelSize: root.typography.title
          font.bold: true
          elide: Text.ElideRight
        }

        Row {
          spacing: Style.space(10)
          HeroStatus {
            text: root.resourceState ? Model.formatFrequency(root.resourceState.frequency, root.number).toUpperCase() : ""
            color: root.dim
          }
          HeroStatus {
            text: root.temperatureText
            color: root.alerting("temperature") ? root.urgent : root.dim
          }
        }
      }

      PanelText {
        id: heroPercent
        text: root.cpuText
        color: root.level("cpu")
        font.pixelSize: root.typography.displayLarge
        font.bold: true
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    // ---------- One bar per thread ----------
    Row {
      id: threadBars
      readonly property var threads: root.resourceState && root.resourceState.cpu ? root.resourceState.cpu.threads : []
      visible: threads.length > 0
      width: parent.width
      height: Style.space(28)
      spacing: threads.length > 32 ? 1 : Style.space(3)

      Repeater {
        model: threadBars.threads.length
        Rectangle {
          id: thread
          required property int index
          readonly property var reading: threadBars.threads[index]
          readonly property var value: reading ? reading.value : null
          width: (threadBars.width - threadBars.spacing * (threadBars.threads.length - 1)) / threadBars.threads.length
          height: threadBars.height
          radius: 1
          color: Util.alpha(root.ink, 0.08)

          Rectangle {
            visible: thread.value !== null
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(1, parent.height * (thread.value || 0) / 100)
            radius: 1
            color: root.ink
            opacity: 0.9
            Behavior on height { NumberAnimation { duration: Style.duration(250) } }
          }
        }
      }
    }

    History {
      values: root.resourceState ? root.resourceState.cpuHistory : []
      height: Style.space(34)
    }

    PanelSeparator { foreground: root.ink }

    // ---------- Memory and swap ----------
    Row {
      width: parent.width
      spacing: Style.space(20)

      Usage {
        visible: !!usage
        width: (readings.width - parent.spacing) / 2
        label: Commons.I18n.t("resources.memory")
        usage: root.resourceState ? root.resourceState.memory : null
        tint: root.level("memory")
      }
      Usage {
        visible: !!usage
        width: (readings.width - parent.spacing) / 2
        label: Commons.I18n.t("resources.swap")
        usage: root.resourceState ? root.resourceState.swap : null
        tint: root.level("swap")
      }
    }

    History {
      values: root.resourceState ? root.resourceState.memoryHistory : []
      height: Style.space(24)
    }

    PanelSeparator { foreground: root.ink }

    // ---------- GPU and root filesystem ----------
    Row {
      id: gpuRow
      readonly property var gpu: root.resourceState ? root.resourceState.gpu : null
      visible: !!gpu
      width: parent.width
      spacing: Style.space(20)

      Column {
        width: (parent.width - parent.spacing) / 2
        spacing: Style.space(4)
        InfoPair { label: Commons.I18n.t("resources.gpu"); value: gpuRow.gpu ? Model.formatPercent(gpuRow.gpu.usage, root.number) : "" }
        InfoPair { label: Commons.I18n.t("resources.gpuMemory"); value: gpuRow.gpu ? Model.formatBytes(gpuRow.gpu.memory, root.number) : "" }
      }
      Column {
        width: (parent.width - parent.spacing) / 2
        spacing: Style.space(4)
        InfoPair { label: Commons.I18n.t("resources.gpuTemperature"); value: gpuRow.gpu ? Model.formatTemperature(gpuRow.gpu.temperature, root.number) : "" }
        InfoPair { label: Commons.I18n.t("resources.gpuPower"); value: gpuRow.gpu ? Model.formatPower(gpuRow.gpu.power, root.number) : "" }
      }
    }

    Usage {
      visible: !!usage
      width: parent.width
      label: Commons.I18n.t("resources.disk")
      usage: root.resourceState ? root.resourceState.disk : null
      tint: root.level("disk")
    }

    PanelSeparator { foreground: root.ink }

    // ---------- Top processes ----------
    Item {
      width: parent.width
      implicitHeight: Style.space(18)

      PanelSectionHeader {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: Commons.I18n.t("resources.processes")
        foreground: root.ink
        fontFamily: root.typography.family
      }
      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(10)
        KeyHint {
          keyText: "C"
          label: Commons.I18n.t("resources.cpu")
          strong: root.order === "cpu"
          onActivated: root.order = "cpu"
        }
        KeyHint {
          keyText: "M"
          label: Commons.I18n.t("resources.memory")
          strong: root.order === "memory"
          onActivated: root.order = "memory"
        }
      }
    }

    // Five fixed rows, so the panel keeps its height while the first CPU comparison is pending.
    Column {
      width: parent.width
      spacing: Style.space(3)

      Repeater {
        model: 5
        Item {
          id: processRow
          required property int index
          readonly property var process: root.processes[index] || null
          width: parent.width
          implicitHeight: Style.space(16)

          PanelText {
            anchors.left: parent.left
            anchors.right: processCpu.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            text: processRow.process ? processRow.process.name
              : processRow.index === 0 && !root.processes.length ? Commons.I18n.t("resources.measuring") : ""
            color: processRow.process ? root.ink : root.dim
            elide: Text.ElideRight
          }
          PanelText {
            id: processCpu
            anchors.right: parent.right
            anchors.rightMargin: Style.space(84)
            anchors.verticalCenter: parent.verticalCenter
            text: processRow.process ? Model.text(processRow.process.cpu, 1, "%", root.number) : ""
            color: root.order === "cpu" ? root.ink : root.dim
            font.bold: root.order === "cpu"
          }
          PanelText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: processRow.process ? Model.formatBytes(processRow.process.memory, root.number) : ""
            color: root.order === "memory" ? root.ink : root.dim
            font.bold: root.order === "memory"
          }
        }
      }
    }
  }

  component Thresholds: Column {
    id: thresholds
    width: parent.width
    spacing: Style.space(4)

    PanelSectionHeader {
      text: Commons.I18n.t("resources.alerts")
      foreground: root.ink
      fontFamily: root.typography.family
      bottomPadding: Style.space(6)
    }

    Repeater {
      model: root.settingNames
      CursorSurface {
        id: thresholdRow
        required property string modelData
        required property int index
        readonly property var value: root.resourceState ? root.resourceState.thresholds[modelData] : Model.OFF
        width: thresholds.width
        implicitHeight: Style.space(30)
        hasCursor: root.settingIndex === index
        foreground: root.ink

        HoverHandler { onHoveredChanged: if (hovered) root.settingIndex = thresholdRow.index }

        PanelText {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          text: root.settingLabel(thresholdRow.modelData)
        }
        Row {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          StepArrow { text: "‹"; onActivated: root.adjustThreshold(thresholdRow.modelData, -1) }
          PanelText {
            width: Style.space(70)
            horizontalAlignment: Text.AlignHCenter
            anchors.verticalCenter: parent.verticalCenter
            text: root.settingText(thresholdRow.modelData, thresholdRow.value)
            // A changed threshold is bold, so R has a visible effect.
            font.bold: thresholdRow.value !== Model.ALERTS[thresholdRow.modelData].standard
          }
          StepArrow { text: "›"; onActivated: root.adjustThreshold(thresholdRow.modelData, 1) }
        }
      }
    }

    PanelText {
      width: parent.width
      topPadding: Style.space(6)
      wrapMode: Text.WordWrap
      font.pixelSize: root.typography.bodySmall
      color: root.saveable ? root.dim : root.urgent
      text: root.saveable ? Commons.I18n.t("resources.alertsHelp") : Commons.I18n.t("resources.notSaveable")
    }
  }

  // --------------------------------------------------------------- pieces

  component PanelText: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: root.typography.family
    font.pixelSize: root.typography.body
  }

  component HeroStatus: PanelText {
    visible: text !== ""
    font.pixelSize: root.typography.caption
    font.bold: true
    font.letterSpacing: 1.2
  }

  component InfoPair: Item {
    id: pair
    property string label: ""
    property string value: ""
    property color tint: root.ink
    visible: value !== ""
    width: parent.width
    implicitHeight: Math.max(pairLabel.implicitHeight, pairValue.implicitHeight)

    PanelText {
      id: pairLabel
      anchors.left: parent.left
      anchors.right: pairValue.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: pair.label
      opacity: 0.6
      font.pixelSize: root.typography.bodySmall
      elide: Text.ElideRight
    }
    PanelText {
      id: pairValue
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: pair.value
      color: pair.tint
      font.pixelSize: root.typography.bodySmall
      font.bold: true
    }
  }

  // A label/value pair over a meter, from a { used, total, percent } reading.
  component Usage: Column {
    id: usageItem
    property string label: ""
    property var usage: null
    property color tint: root.ink
    spacing: Style.space(5)

    InfoPair {
      label: usageItem.label
      value: usageItem.usage ? Model.formatUsage(usageItem.usage, root.number) : ""
      tint: usageItem.tint
    }
    Rectangle {
      width: parent.width
      height: Style.space(6)
      radius: height / 2
      color: Util.alpha(root.ink, 0.12)

      Rectangle {
        visible: !!usageItem.usage && usageItem.usage.percent > 0
        width: usageItem.usage ? Math.max(height, parent.width * usageItem.usage.percent / 100) : 0
        height: parent.height
        radius: parent.radius
        color: usageItem.tint
        Behavior on width { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic } }
      }
    }
  }

  // The last minute, oldest first; the column under the pointer shows its time and value.
  component History: Item {
    id: history
    property var values: []
    readonly property real slot: width / Model.HISTORY
    readonly property int hoveredIndex: historyMouse.containsMouse
      ? Math.max(0, Math.min(Model.HISTORY - 1, Math.floor(historyMouse.mouseX / slot))) : -1
    readonly property var hovered: hoveredIndex >= 0 ? valueAt(hoveredIndex) : null

    function valueAt(column) {
      var value = values[column - Model.HISTORY + values.length]
      return value === undefined ? null : value
    }
    width: parent.width

    Repeater {
      model: Model.HISTORY
      Item {
        id: historyColumn
        required property int index
        readonly property var value: history.valueAt(index)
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
          color: Util.alpha(root.ink, 0.14)
        }
        // A column without a reading is only a faint baseline.
        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: historyColumn.value === null ? 1 : Math.max(1, Math.round(parent.height * historyColumn.value / 100))
          radius: 1
          color: root.ink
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
      visible: history.hovered !== null
      delay: 0
      fontFamily: root.typography.family
      x: Math.max(0, Math.min(history.width - width, (history.hoveredIndex + 0.5) * history.slot - width / 2))
      y: -height - Style.space(6)
      text: Commons.I18n.t("resources.historyPoint")
        .arg(root.number((Model.HISTORY - 1 - history.hoveredIndex) * 2))
        .arg(Model.formatPercent(history.hovered, root.number))
    }
  }

  component StepArrow: PanelText {
    id: arrow
    signal activated()
    width: Style.space(22)
    height: Style.space(24)
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: arrow.activated()
    }
  }

  component KeyHint: Row {
    id: hint
    property string keyText: ""
    property string label: ""
    property bool strong: false
    signal activated()
    spacing: Style.space(4)

    TapHandler { onTapped: hint.activated() }

    Rectangle {
      width: hintKey.implicitWidth + Style.space(8)
      height: Style.space(16)
      radius: Math.min(Style.cornerRadius, Style.space(3))
      color: Util.alpha(root.ink, hint.strong ? 0.22 : 0.06)
      border.width: 1
      border.color: Util.alpha(root.ink, hint.strong ? 0.4 : 0.14)
      anchors.verticalCenter: parent.verticalCenter

      PanelText {
        id: hintKey
        anchors.centerIn: parent
        text: hint.keyText
        color: Util.alpha(root.ink, 0.78)
        font.pixelSize: root.typography.caption
        font.bold: true
      }
    }
    PanelText {
      text: hint.label
      color: Util.alpha(root.ink, hint.strong ? 0.92 : 0.5)
      font.pixelSize: root.typography.caption
      font.bold: hint.strong
      anchors.verticalCenter: parent.verticalCenter
    }
  }
}
