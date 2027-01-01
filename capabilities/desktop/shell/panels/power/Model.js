// Adapted from Omarchy shell/plugins/panels/power/Model.js at v4.5.0
// (ac2690cd7be4f47e4a255f5e2e78d904d436b068) (MIT, Copyright (c) David
// Heinemeier Hansson). Added: formatDuration and withUnits turn the owned,
// unit-free battery-status output (time in minutes) into the readings the
// upstream panel showed; upstream functions are unchanged. The charge limit,
// history, sleep and keyboard-section functions are MirrorOS-owned.
function clampIndex(index, length) {
  if (length <= 0) return 0
  return Math.max(0, Math.min(length - 1, index))
}

function selectProfileIndex(index, delta, profiles) {
  var values = Array.isArray(profiles) ? profiles : []
  if (values.length === 0) return 0
  return clampIndex(index + delta, values.length)
}

function parseKeyValue(raw) {
  var next = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var idx = lines[i].indexOf("\t")
    if (idx <= 0) continue
    next[lines[i].substring(0, idx)] = lines[i].substring(idx + 1).trim()
  }
  return next
}

function parseProfiles(raw, previousIndex) {
  var lines = String(raw || "").split("\n")
  var list = []
  var active = ""
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].trim()
    if (!line) continue
    var parts = line.split("\t")
    list.push(parts[0])
    if (parts[1] === "1") active = parts[0]
  }
  return {
    profiles: list,
    activeProfile: active,
    profileIndex: clampIndex(previousIndex || 0, list.length)
  }
}

function profileIcon(name) {
  if (name === "power-saver") return "󰌪"
  if (name === "balanced") return "󰊚"
  if (name === "performance") return "󰓅"
  return "󰂄"
}

function batteryFraction(device) {
  return device && device.isPresent ? Math.max(0, Math.min(1, device.percentage)) : 0
}

// UPower can keep reporting AC after the charger is unplugged; the battery's own state then decides.
function discharging(device, onBattery, states) {
  var d = device || {}
  var s = states || {}
  return !!d.isPresent && (!!onBattery || d.state === s.Discharging)
}

function chargeThresholdActive(device, onBattery, states) {
  var d = device || {}
  var s = states || {}
  if (!(d && d.isPresent && !onBattery)) return false

  var fraction = batteryFraction(d)
  if (d.state === s.Discharging) return false
  if (d.state === s.PendingCharge) return true
  if (d.state === s.FullyCharged && fraction < 0.99) return true
  if (d.state !== s.Charging || fraction >= 0.99) return false

  return Number(d.changeRate || 0) <= 0.2 || Number(d.timeToFull || 0) >= 8 * 60 * 60
}

function batteryIcon(device, onBattery, states) {
  var d = device || {}
  if (!d.isPresent) return ""

  var chargingIcons = ["󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]
  var defaultIcons = ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
  var index = Math.max(0, Math.min(9, Math.floor(d.percentage * 10)))
  var threshold = chargeThresholdActive(d, onBattery, states)

  if (threshold) return defaultIcons[index]
  if (d.state === states.FullyCharged) return "󰂅"
  if (!onBattery) return chargingIcons[index]
  return defaultIcons[index]
}

function modeLabel(device, onBattery, states, tr) {
  var t = typeof tr === "function" ? tr : function(key, english) { return english }
  var d = device || {}
  if (!d.isPresent) return ""

  var percentage = d.isPresent ? d.percentage : 0
  if (chargeThresholdActive(d, onBattery, states)) return t("power.threshold", "Threshold")
  if (onBattery) return t("power.onBattery", "On battery")
  if (!onBattery && percentage >= 1) return t("power.fullyCharged", "Fully charged")
  return t("power.charging", "Charging")
}

// omarchy-battery-status --shell answers in plain digits with the unit
// attached ("13.1W", "75-80%"); the panel writes each number in the
// language's digits and decimal separator, keeping its decimals and unit.
function localizeReading(raw, fmt) {
  var f = typeof fmt === "function" ? fmt : function(v, d) { return d === undefined ? String(v) : Number(v).toFixed(d) }
  return String(raw === undefined || raw === null ? "" : raw).replace(/\d+(?:\.\d+)?/g, function(number) {
    var dot = number.indexOf(".")
    return f(Number(number), dot < 0 ? undefined : number.length - dot - 1)
  })
}

function profileLabel(name, tr) {
  var t = typeof tr === "function" ? tr : function(key, english) { return english }
  var value = String(name || "")
  if (value === "power-saver") return t("power.profilePowerSaver", "Power-saver")
  if (value === "balanced") return t("power.profileBalanced", "Balanced")
  if (value === "performance") return t("power.profilePerformance", "Performance")
  return value.charAt(0).toUpperCase() + value.slice(1)
}

// Minutes as Omarchy v4.5.0 battery.duration* (cli.json) wrote them, in
// English; nothing for an empty or non-positive reading.
function formatDuration(minutes) {
  var m = Math.round(Number(minutes))
  if (String(minutes === undefined || minutes === null ? "" : minutes).trim() === "" || !isFinite(m) || m <= 0) return ""
  if (m < 60) return m + "m"
  if (m % 60 === 0) return (m / 60) + "h"
  return Math.floor(m / 60) + "h " + (m % 60) + "m"
}

// battery-status prints plain numbers; attach the units the upstream --shell
// output carried so localizeReading keeps working unchanged.
function withUnits(info) {
  var source = info || {}
  var next = {}
  var units = { percentage: "%", rate: "W", size: "Wh", threshold: "%", health: "%" }
  for (var key in source) {
    if (!Object.prototype.hasOwnProperty.call(source, key)) continue
    var value = String(source[key])
    if (key === "time") next.time = formatDuration(value)
    else if (units[key] && value !== "") next[key] = value + units[key]
    else next[key] = value
  }
  return next
}

function limitOn(info) {
  return !!info && info.limit_state === "on" && Number(info.limit_end) > 0
}

// "draining", "reached" or "". The battery also rests anywhere between the two
// thresholds, so the limit counts as reached only within 2 points of it.
function limitStatus(info, discharging, onBattery) {
  if (!limitOn(info)) return ""
  if (info.state === "draining" && discharging && !onBattery) return "draining"
  if (info.state === "holding" && !discharging && parseFloat(info.percentage) >= Number(info.limit_end) - 2) return "reached"
  return ""
}

// Same rule as power-watch: charging for 5 minutes at 3 points or more above an
// active limit. UPower's history dates the start, so nothing is sampled here.
function overLimit(info, charging, points, now) {
  if (!limitOn(info) || !charging) return false
  var floor = Number(info.limit_end) + 3
  if (!(parseFloat(info.percentage) >= floor)) return false
  var since = 0
  for (var i = (points || []).length - 1; i >= 0; i--) {
    if (points[i].state !== 1 || points[i].value < floor) break
    since = points[i].time
  }
  return since > 0 && now - since >= 300
}

// UPower's object path for a kernel battery name; empty for a name UPower would rewrite.
function historyPath(nativePath) {
  var name = String(nativePath || "")
  return /^[A-Za-z0-9_]+$/.test(name) ? "/org/freedesktop/UPower/devices/battery_" + name : ""
}

// busctl --json output of GetHistory as readings, oldest first. Readings with
// state 0 (unknown) carry a false 0% and are discarded. Null if unreadable.
function parseHistory(raw) {
  var rows
  try { rows = JSON.parse(raw).data[0] } catch (e) { return null }
  if (!Array.isArray(rows)) return null
  var points = []
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    if (!Array.isArray(row) || !(row[0] > 0) || !(row[1] >= 0 && row[1] <= 100) || !(row[2] > 0)) continue
    points.push({ time: row[0], value: row[1], state: row[2] })
  }
  return points.sort(function(a, b) { return a.time - b.time })
}

// The last 24 clock hours, oldest first, each with its last reading or null.
function hourlyHistory(points, now) {
  var first = (Math.floor(now / 3600) - 23) * 3600
  var hours = []
  for (var i = 0; i < 24; i++) hours.push({ time: first + i * 3600, value: null })
  for (var j = 0; j < (points || []).length; j++) {
    var index = Math.floor((points[j].time - first) / 3600)
    if (index >= 0 && index < 24) hours[index].value = points[j].value
  }
  return hours
}

// "0.019W · 9h 20m" for the last "suspend" or "hibernate"; empty without a record.
function sleepReading(info, kind) {
  var raw = info ? info[kind + "_w"] : undefined
  var duration = formatDuration(Number(info ? info[kind + "_duration"] : NaN) / 60)
  var watts = Number(raw)
  if (raw === undefined || raw === "" || !isFinite(watts) || watts < 0 || duration === "") return ""
  // A drain too small for the record is not shown as zero.
  var text = watts < 0.001 ? "<0.001" : watts.toFixed(watts < 0.1 ? 3 : 1)
  return text + "W · " + duration
}

function cursorSections(info) {
  if (!info || info.limit_supported !== "1") return ["profiles"]
  return info.limit_state === "on" || info.limit_state === "once" ? ["limit", "once", "profiles"] : ["limit", "profiles"]
}

// The section the cursor is really on: a control that was hidden passes it on.
function cursorSection(section, sections) {
  return sections.indexOf(section) >= 0 ? section : sections[0]
}

function moveSection(section, delta, sections) {
  return sections[clampIndex(sections.indexOf(cursorSection(section, sections)) + delta, sections.length)]
}

if (typeof module !== "undefined") {
  module.exports = {
    limitStatus: limitStatus,
    overLimit: overLimit,
    historyPath: historyPath,
    parseHistory: parseHistory,
    hourlyHistory: hourlyHistory,
    sleepReading: sleepReading,
    cursorSections: cursorSections,
    cursorSection: cursorSection,
    moveSection: moveSection,
    formatDuration: formatDuration,
    withUnits: withUnits,
    clampIndex: clampIndex,
    selectProfileIndex: selectProfileIndex,
    parseKeyValue: parseKeyValue,
    parseProfiles: parseProfiles,
    profileIcon: profileIcon,
    batteryFraction: batteryFraction,
    discharging: discharging,
    chargeThresholdActive: chargeThresholdActive,
    batteryIcon: batteryIcon,
    modeLabel: modeLabel,
    profileLabel: profileLabel,
    localizeReading: localizeReading
  }
}
