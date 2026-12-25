// MirrorOS resource readings, histories and alert rules (ADR 0054). Pure functions shared by
// ResourceState.qml, the bar indicator, the panel and the Node tests; no file or process access.
// An unreadable value is null, never zero, so its consumer can hide it.

var WIDGET_ID = "mirroros.resources"
var HISTORY = 30
var SUSTAIN_MS = 10000

// Percentages and degrees clear 5 points below their threshold; swap, in MiB, 5% below it.
var ALERTS = {
  cpu: { key: "cpuAlert", standard: 90, min: 50, max: 95, step: 5, sustained: true },
  temperature: { key: "temperatureAlert", standard: 90, min: 50, max: 105, step: 5, sustained: true },
  memory: { key: "memoryAlert", standard: 90, min: 50, max: 95, step: 5, sustained: true },
  swap: { key: "swapAlert", standard: 256, min: 128, max: 2048, values: [128, 256, 512, 1024, 2048], sustained: false },
  disk: { key: "diskAlert", standard: 90, min: 50, max: 95, step: 5, sustained: false }
}
var OFF = "off"

// Prints the CPU topology and the sensor paths below $1 (normally /sys), tab-separated. Sensors are found by
// name because hwmon numbers can change between boots. Only AMD GPUs publish gpu_busy_percent.
var DISCOVER = [
  'sys="${1%/}"',
  'for dir in "$sys"/devices/system/cpu/cpu[0-9]*/topology; do',
  '  { read -r package < "$dir/physical_package_id" && read -r core < "$dir/core_id"; } 2> /dev/null || continue',
  '  cpu="${dir%/topology}"',
  '  printf "cpu\\t%s\\t%s:%s\\n" "${cpu##*/cpu}" "$package" "$core"',
  'done',
  'for dir in "$sys"/class/hwmon/hwmon*; do',
  '  read -r name 2> /dev/null < "$dir/name" || continue',
  '  case "$name" in k10temp | coretemp) ;; *) continue ;; esac',
  '  [[ -r "$dir/temp1_input" ]] || continue',
  '  printf "temperature\\t%s\\n" "$dir/temp1_input"',
  '  break',
  'done',
  'for file in "$sys"/class/drm/card*/device/gpu_busy_percent; do',
  '  [[ -r "$file" ]] || continue',
  '  device="${file%/*}"',
  '  printf "gpuUsage\\t%s\\ngpuVram\\t%s\\ngpuShared\\t%s\\n" "$file" "$device/mem_info_vram_used" "$device/mem_info_gtt_used"',
  '  for dir in "$device"/hwmon/hwmon*; do',
  '    [[ -r "$dir/temp1_input" ]] && printf "gpuTemperature\\t%s\\n" "$dir/temp1_input"',
  '    for power in "$dir/power1_input" "$dir/power1_average"; do',
  '      [[ -r "$power" ]] && { printf "gpuPower\\t%s\\n" "$power"; break; }',
  '    done',
  '    break',
  '  done',
  '  break',
  'done',
  'exit 0'
].join("\n")

function discovery(text) {
  var out = { topology: {}, paths: {} }
  String(text || "").split("\n").forEach(function(line) {
    var parts = line.split("\t")
    if (parts[0] === "cpu" && parts.length === 3) out.topology[parts[1]] = parts[2]
    else if (parts.length === 2 && parts[1].charAt(0) === "/") out.paths[parts[0]] = parts[1]
  })
  return out
}

// ------------------------------------------------------------- readings

function number(text) {
  var value = String(text === null || text === undefined ? "" : text).trim()
  return /^-?\d+$/.test(value) ? Number(value) : null
}

function scaled(text, divisor) {
  var value = number(text)
  return value === null ? null : value / divisor
}

function percent(used, total) {
  if (used === null || total === null || !(total > 0)) return null
  return Math.max(0, Math.min(100, 100 * used / total))
}

// Counters of /proc/stat: { total: { all, idle }, cpus: { "0": { all, idle }, ... } }, or null.
function parseStat(text) {
  var out = { total: null, cpus: {} }
  String(text || "").split("\n").forEach(function(line) {
    var match = /^cpu(\d*)\s+(.+)$/.exec(line)
    if (!match) return
    // user nice system idle iowait irq softirq steal; guest time is already part of user and nice.
    var fields = match[2].trim().split(/\s+/).slice(0, 8).map(Number)
    if (fields.length < 4 || fields.some(function(field) { return !isFinite(field) })) return
    var counter = { all: fields.reduce(function(sum, field) { return sum + field }, 0), idle: fields[3] + (fields[4] || 0) }
    if (match[1] === "") out.total = counter
    else out.cpus[match[1]] = counter
  })
  return out.total ? out : null
}

function busy(before, after) {
  if (!before || !after || after.all <= before.all) return null
  return percent(after.all - before.all - Math.max(0, after.idle - before.idle), after.all - before.all)
}

// Usage between two parseStat results. A thread that just came online has no value yet.
function cpuUsage(before, after) {
  if (!before || !after) return null
  var total = busy(before.total, after.total)
  if (total === null) return null
  return {
    total: total,
    threads: Object.keys(after.cpus).map(Number).sort(function(a, b) { return a - b }).map(function(id) {
      return { id: id, value: busy(before.cpus[id], after.cpus[id]) }
    })
  }
}

// One entry per physical core, valued by its busiest thread. A thread of unknown topology counts as a core.
function physicalCores(threads, topology) {
  var cores = [], index = {}
  ;(threads || []).forEach(function(thread) {
    var key = topology && topology[thread.id] !== undefined ? topology[thread.id] : "cpu" + thread.id
    if (index[key] === undefined) {
      index[key] = cores.length
      cores.push({ id: key, value: thread.value })
    } else if (thread.value !== null) {
      var core = cores[index[key]]
      core.value = core.value === null ? thread.value : Math.max(core.value, thread.value)
    }
  })
  return cores
}

// Bar geometry of the indicator in logical pixels: { bar, step, width }. The group stays within 36 px whatever the
// number of cores, because the whole indicator has 150 px.
function coreBars(count) {
  if (!(count > 0)) return { bar: 0, step: 0, width: 0 }
  var step = count > 36 ? 36 / count : Math.min(5, Math.floor(36 / count))
  var gap = step > 1 ? 1 : 0
  return { bar: step - gap, step: step, width: step * count - gap }
}

function topologyCovers(stat, topology) {
  return !stat || Object.keys(stat.cpus).every(function(id) { return topology[id] !== undefined })
}

// Bytes from /proc/meminfo. swap covers every device and is null without swap.
function parseMemory(text) {
  var values = {}
  String(text || "").split("\n").forEach(function(line) {
    var match = /^(\w+):\s+(\d+) kB$/.exec(line)
    if (match) values[match[1]] = Number(match[2]) * 1024
  })
  function usage(total, free) {
    return total > 0 && free !== undefined
      ? { used: Math.max(0, total - free), total: total, percent: percent(total - free, total) } : null
  }
  return { memory: usage(values.MemTotal, values.MemAvailable), swap: usage(values.SwapTotal, values.SwapFree) }
}

// MiB used in disk-backed swap, from /proc/swaps; zram is compressed memory and does not count.
function diskSwap(text) {
  var lines = String(text || "").split("\n").filter(function(line) { return line.trim() !== "" })
  if (!lines.length || !/^Filename\s/.test(lines[0])) return null
  return lines.slice(1).reduce(function(sum, line) {
    var fields = line.trim().split(/\s+/)
    var used = Number(fields[3])
    return /^\/dev\/zram\d+$/.test(fields[0]) || !isFinite(used) ? sum : sum + used / 1024
  }, 0)
}

// Output of df -B1 --output=used,avail; like df, the percentage excludes blocks reserved for root.
function parseDisk(text) {
  var match = /^\s*(\d+)\s+(\d+)\s*$/.exec(String(text || "").trim().split("\n").pop())
  if (!match) return null
  var used = Number(match[1]), total = used + Number(match[2])
  return total > 0 ? { used: used, total: total, percent: percent(used, total) } : null
}

// Mean frequency in GHz of the online threads, from /proc/cpuinfo.
function frequency(text) {
  var values = (String(text || "").match(/^cpu MHz\s*:\s*[\d.]+/gm) || []).map(function(line) {
    return Number(line.split(":")[1])
  }).filter(function(value) { return value > 0 })
  if (!values.length) return null
  return values.reduce(function(sum, value) { return sum + value }, 0) / values.length / 1000
}

// Memory is dedicated plus shared: dedicated memory alone reads as almost full on integrated graphics.
function gpu(texts) {
  var usage = number(texts.usage)
  if (usage === null) return null
  var vram = number(texts.vram), shared = number(texts.shared)
  return {
    usage: Math.max(0, Math.min(100, usage)),
    memory: vram === null || shared === null ? null : vram + shared,
    temperature: scaled(texts.temperature, 1000),
    power: scaled(texts.power, 1000000)
  }
}

// Output of the processes helper: "total <ticks>", then "pid start ticks rss name", tab-separated.
function parseProcesses(text) {
  var lines = String(text || "").split("\n")
  var head = /^total\t(\d+)$/.exec(lines[0])
  if (!head) return null
  var out = { total: Number(head[1]), rows: [] }
  lines.slice(1).forEach(function(line) {
    var match = /^(\d+)\t(\d+)\t(\d+)\t(\d+)\t(.*)$/.exec(line)
    if (match) out.rows.push({ pid: Number(match[1]), key: match[1] + ":" + match[2], ticks: Number(match[3]),
      memory: Number(match[4]), name: match[5] })
  })
  return out
}

// The first processes by "cpu" (share of the whole machine) or "memory" (resident bytes). CPU needs two passes;
// the start time in the key keeps a reused PID from inheriting the time of the process that had it before.
function topProcesses(before, after, order, count) {
  if (!after) return []
  var ticks = {}
  if (before) before.rows.forEach(function(row) { ticks[row.key] = row.ticks })
  var rows = after.rows.map(function(row) {
    return { pid: row.pid, name: row.name, memory: row.memory,
      cpu: before && ticks[row.key] !== undefined ? percent(row.ticks - ticks[row.key], after.total - before.total) : null }
  }).filter(function(row) { return row[order] !== null })
  return rows.sort(function(a, b) { return b[order] - a[order] || a.pid - b.pid }).slice(0, count)
}

function push(history, value) {
  return history.concat([value]).slice(-HISTORY)
}

// ----------------------------------------------------- alerts and thresholds

function validThreshold(name, value) {
  var alert = ALERTS[name]
  return value === OFF || (typeof value === "number" && isFinite(value) && value >= alert.min && value <= alert.max)
}

// Effective thresholds from the widget settings. An invalid value falls back to its own default only.
function thresholds(settings) {
  var out = {}
  Object.keys(ALERTS).forEach(function(name) {
    var value = settings ? settings[ALERTS[name].key] : undefined
    out[name] = validThreshold(name, value) ? value : ALERTS[name].standard
  })
  return out
}

// The next setting in a direction; past the maximum the alert is off.
function stepThreshold(name, value, direction) {
  var alert = ALERTS[name], values = alert.values
  if (value === OFF) return direction < 0 ? alert.max : OFF
  if (!values) {
    values = []
    for (var step = alert.min; step <= alert.max; step += alert.step) values.push(step)
  }
  if (direction > 0) {
    var above = values.filter(function(candidate) { return candidate > value })
    return above.length ? above[0] : OFF
  }
  var below = values.filter(function(candidate) { return candidate < value })
  return below.length ? below[below.length - 1] : alert.min
}

// New widget settings with one threshold changed; undefined removes the override and restores the default.
function withThreshold(settings, name, value) {
  var out = Object.assign({}, settings)
  if (value === undefined) delete out[ALERTS[name].key]
  else if (validThreshold(name, value)) out[ALERTS[name].key] = value
  return out
}

// Next state of one alert, { active, since, threshold }. now is a monotonic time in ms.
function nextAlert(name, state, value, threshold, now) {
  var alert = ALERTS[name]
  var idle = { active: false, since: null, threshold: threshold }
  if (threshold === OFF || value === null || value === undefined) return idle
  var over = name === "swap" ? value > threshold : value >= threshold
  var changed = !!state && state.threshold !== threshold
  if (state && state.active && !changed) {
    var margin = name === "swap" ? threshold * 0.05 : 5
    return value > threshold - margin ? state : idle
  }
  if (!over) return idle
  // A changed threshold applies at once to an alert that is already showing.
  if (!alert.sustained || (state && state.active)) return { active: true, since: now, threshold: threshold }
  var since = state && state.since !== null ? state.since : now
  return { active: now - since >= SUSTAIN_MS, since: since, threshold: threshold }
}

function nextAlerts(states, values, limits, now) {
  var out = {}
  Object.keys(ALERTS).forEach(function(name) {
    out[name] = nextAlert(name, states ? states[name] : null, values[name], limits[name], now)
  })
  return out
}

// ------------------------------------------------------------- formatting

// fmt(value, decimals) localizes the number; every formatter returns "" for an unreadable value.
function text(value, decimals, unit, fmt) {
  if (value === null || value === undefined || !isFinite(value)) return ""
  return (typeof fmt === "function" ? fmt(value, decimals) : Number(value).toFixed(decimals)) + unit
}

function formatPercent(value, fmt) { return text(value, 0, "%", fmt) }
function formatTemperature(value, fmt) { return text(value, 0, "°", fmt) }
function formatFrequency(value, fmt) { return text(value, 1, " GHz", fmt) }
function formatPower(value, fmt) { return text(value, 1, " W", fmt) }

function formatBytes(value, fmt) {
  if (value === null || value === undefined) return ""
  var mib = value / 1048576
  return Math.round(mib) >= 1024 ? text(mib / 1024, 1, " GiB", fmt) : text(mib, 0, " MiB", fmt)
}

// "used / total"; the unit appears once when both share it.
function formatUsage(usage, fmt) {
  var used = formatBytes(usage.used, fmt), total = formatBytes(usage.total, fmt)
  var unit = total.slice(-4)
  return (used.slice(-4) === unit ? used.slice(0, -4) : used) + " / " + total
}
