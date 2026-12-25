pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// Session-wide resource readings (ADR 0054), shared by the indicator and panel of every monitor. CPU, temperature,
// memory and swap are read in the shell every two seconds and disk usage every minute; GPU, frequency and
// processes only while a panel is open. Nothing is sampled while the session is locked.
Scope {
  id: root

  property bool locked: false
  property var settings: ({})
  readonly property var thresholds: Model.thresholds(settings)

  // { total, threads: [{ id, value }] }, and one { id, value } per physical core.
  property var cpu: null
  readonly property var cores: cpu ? Model.physicalCores(cpu.threads, topology) : []
  property var temperature: null
  property var memory: null
  property var swap: null
  property var diskSwap: null
  property var disk: null
  property var cpuHistory: []
  property var memoryHistory: []
  property var alerts: ({})

  // Read only while a panel is open.
  property var frequency: null
  property var gpu: null
  property var processesBefore: null
  property var processesNow: null

  property var viewers: []
  readonly property bool viewed: viewers.length > 0

  property var topology: ({})
  property var paths: ({})
  property bool discovered: false
  property real discoveredAt: 0
  property real diskAt: -1
  property var statBefore: null

  // Monotonic, so a clock change neither triggers nor delays an alert.
  ElapsedTimer { id: clock }

  // A panel registers itself while it is open and leaves when it closes or is destroyed.
  function setViewing(viewer, viewing) {
    var others = viewers.filter(function(other) { return other !== viewer })
    viewers = viewing ? others.concat([viewer]) : others
  }

  function topProcesses(order) {
    return Model.topProcesses(processesBefore, processesNow, order, 5)
  }

  component Source: FileView {
    blockLoading: true
    blockAllReads: true
    printErrors: false

    function read(): string {
      if (path === "") return ""
      reload()
      waitForJob()
      return loaded ? text() : ""
    }
  }

  Source { id: statFile; path: "/proc/stat" }
  Source { id: memoryFile; path: "/proc/meminfo" }
  Source { id: swapsFile; path: "/proc/swaps" }
  Source { id: temperatureFile; path: root.paths.temperature || "" }
  Source { id: cpuinfoFile; path: "/proc/cpuinfo" }
  Source { id: gpuUsageFile; path: root.paths.gpuUsage || "" }
  Source { id: gpuVramFile; path: root.paths.gpuVram || "" }
  Source { id: gpuSharedFile; path: root.paths.gpuShared || "" }
  Source { id: gpuTemperatureFile; path: root.paths.gpuTemperature || "" }
  Source { id: gpuPowerFile; path: root.paths.gpuPower || "" }

  // Sensor paths can move when a driver reloads and CPUs can come online; look again at most once a minute.
  function discover() {
    if (discoverProc.running || (discovered && clock.elapsedMs() - discoveredAt < 60000)) return
    discoveredAt = clock.elapsedMs()
    discoverProc.running = true
  }

  function sample() {
    if (locked) return
    var stat = Model.parseStat(statFile.read())
    var usage = Model.cpuUsage(statBefore, stat)
    // The first pass has nothing to compare with; the previous reading stays until the second one.
    if (usage || !stat) cpu = usage
    if (usage) cpuHistory = Model.push(cpuHistory, usage.total)
    statBefore = stat

    temperature = Model.scaled(temperatureFile.read(), 1000)
    var memoryReading = Model.parseMemory(memoryFile.read())
    memory = memoryReading.memory
    swap = memoryReading.swap
    memoryHistory = Model.push(memoryHistory, memory ? memory.percent : null)
    diskSwap = Model.diskSwap(swapsFile.read())
    evaluate(usage ? usage.total : null)

    if ((paths.temperature && temperature === null) || !Model.topologyCovers(stat, topology)) discover()
    if (!diskProc.running && (diskAt < 0 || clock.elapsedMs() - diskAt >= 60000)) {
      diskAt = clock.elapsedMs()
      diskProc.running = true
    }
  }

  function evaluate(cpuTotal) {
    alerts = Model.nextAlerts(alerts, {
      cpu: cpuTotal,
      temperature: temperature,
      memory: memory ? memory.percent : null,
      swap: diskSwap,
      disk: disk ? disk.percent : null
    }, thresholds, clock.elapsedMs())
  }

  function sampleDetails() {
    frequency = Model.frequency(cpuinfoFile.read())
    gpu = Model.gpu({ usage: gpuUsageFile.read(), vram: gpuVramFile.read(), shared: gpuSharedFile.read(),
      temperature: gpuTemperatureFile.read(), power: gpuPowerFile.read() })
    if (!processesProc.running) processesProc.running = true
  }

  function forgetDetails() {
    processesProc.running = false
    processesBefore = null
    processesNow = null
  }

  onThresholdsChanged: if (discovered && !locked) evaluate(cpu ? cpu.total : null)
  onViewedChanged: if (!viewed) forgetDetails()
  // Values measured across the lock would show a false peak or join two separate minutes.
  onLockedChanged: {
    if (locked) {
      diskProc.running = false
      forgetDetails()
      return
    }
    statBefore = null
    cpuHistory = []
    memoryHistory = []
    alerts = {}
    diskAt = -1
    sample()
  }
  Component.onCompleted: discover()

  Timer {
    interval: 2000
    repeat: true
    running: !root.locked
    onTriggered: root.sample()
  }
  Timer {
    interval: 2000
    repeat: true
    triggeredOnStart: true
    running: root.viewed && !root.locked
    onTriggered: root.sampleDetails()
  }

  Process {
    id: discoverProc
    command: ["/usr/bin/bash", "-c", Model.DISCOVER, "mirroros-resources-discover", "/sys"]
    stdout: StdioCollector { id: discoverOutput }
    onExited: function(code) {
      if (code === 0) {
        const found = Model.discovery(discoverOutput.text)
        root.topology = found.topology
        root.paths = found.paths
      }
      if (root.discovered) return
      root.discovered = true
      root.sample()
    }
  }
  Process {
    id: diskProc
    command: ["/usr/bin/df", "-B1", "--output=used,avail", "/"]
    stdout: StdioCollector { id: diskOutput }
    onExited: function(code) {
      if (root.locked) return
      root.disk = code === 0 ? Model.parseDisk(diskOutput.text) : null
    }
  }
  Process {
    id: processesProc
    command: ["/usr/bin/bash", Quickshell.shellPath("panels/resources/processes")]
    stdout: StdioCollector { id: processesOutput }
    onExited: function(code) {
      if (code !== 0 || !root.viewed || root.locked) return
      root.processesBefore = root.processesNow
      root.processesNow = Model.parseProcesses(processesOutput.text)
    }
  }
}
