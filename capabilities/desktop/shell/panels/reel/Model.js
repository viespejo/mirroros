// Adapted from omacom/omareel qml/Model.js at 0d8ed4d (MIT).
// Copyright (c) 2026 Ryan Hughes and Taha Sadough. See shell/UPSTREAM.md.

function parse(text) {
  try {
    var value = JSON.parse(text)
    return value && typeof value === "object" && !Array.isArray(value) ? value : null
  } catch (e) {
    return null
  }
}

function rows(value, key, field) {
  return value && Array.isArray(value[key]) ? value[key].filter(function(row) {
    return row && typeof row[field] === "string" && row[field].length > 0
  }) : []
}

function phase(state) {
  if (!state) return "unavailable"
  if (["starting", "recording", "paused"].includes(state.status)) return state.status
  if (state.status === "finalizing" || (Array.isArray(state.saves) && state.saves.length)) return "saving"
  return state.replay && state.replay.armed === true ? "armed" : "idle"
}

function clock(value) {
  var seconds = Number.isFinite(value) ? Math.max(0, Math.floor(value)) : 0
  return Math.floor(seconds / 60) + ":" + ("0" + seconds % 60).slice(-2)
}

function command(action, value) {
  switch (action) {
  case "status": return ["reel", "status", "--json"]
  case "recent": return ["reel", "recent", "--json", "--limit", "20"]
  case "webcams": return ["reel", "webcams", "--json"]
  case "settings": return ["reel", "config", "show"]
  case "apply": return ["reel", "config", "apply", JSON.stringify(value)]
  case "select": return ["reel", "start"]
  case "monitor": return ["reel", "start", "--target", "focused"]
  case "stop":
  case "cancel": return ["reel", "stop"]
  case "pause": return ["reel", "toggle-pause"]
  case "arm": return ["reel", "replay", "start"]
  case "disarm": return ["reel", "replay", "stop"]
  case "save": return ["reel", "replay", "save"]
  case "output": return ["reel", "output"]
  case "edit": return typeof value === "string" && value.startsWith("/") ? ["reel", "edit", "--", value] : []
  default: return []
  }
}

// The runtime record is the only source of preview endpoints. Never accept a
// hostname, another loopback address, userinfo, or an arbitrary path or query.
function parseWebcamPreview(text) {
  var raw = parse(text)
  if (!raw || typeof raw.url !== "string") return null
  var endpoint = /^http:\/\/127\.0\.0\.1:([1-9][0-9]{0,4})\/preview\.mjpg\?token=([A-Za-z0-9_-]+)$/.exec(raw.url)
  if (!endpoint || endpoint[0] !== raw.url || Number(endpoint[1]) > 65535 || endpoint[2] !== raw.token) return null
  var target = raw.target
  if (!target || ![target.x, target.y, target.width, target.height].every(Number.isFinite)
      || target.width <= 0 || target.height <= 0 || typeof raw.monitor !== "string" || !raw.monitor) return null
  return {
    url: raw.url,
    monitor: raw.monitor,
    target: target,
    size: Number.isFinite(raw.size) && raw.size > 0 && raw.size <= 1 ? raw.size : 0.25,
    shape: ["round", "square", "rectangle"].includes(raw.shape) ? raw.shape : "round",
    radius: Number.isFinite(raw.radius) && raw.radius >= 0 ? raw.radius : 16,
    rotation: [90, 180, 270].includes(raw.rotation) ? raw.rotation : 0,
    flipHorizontal: raw.flipHorizontal === true,
    sourceWidth: Number.isFinite(raw.width) && raw.width > 0 ? raw.width : 1920,
    sourceHeight: Number.isFinite(raw.height) && raw.height > 0 ? raw.height : 1080,
    position: ["top-left", "top-right", "bottom-left", "bottom-right"].includes(raw.position) ? raw.position : "bottom-right"
  }
}

// Match the editor's size, corner placement and shrink-while-zoomed behavior.
function webcamGeometry(preview, zoom) {
  var p = preview || { target: { width: 1, height: 1 }, shape: "round", size: 0,
    radius: 0, rotation: 0, position: "bottom-right", flipHorizontal: false }
  var w = p.target.width
  var h = p.target.height
  var quarterTurn = p.rotation === 90 || p.rotation === 270
  var aspect = quarterTurn ? p.sourceHeight / p.sourceWidth : p.sourceWidth / p.sourceHeight
  var progress = Math.max(0, Math.min(1, (zoom - 1.05) / 0.1))
  var height = h * p.size * (1 - 0.3 * progress)
  var width = height * (p.shape === "rectangle" ? aspect : 1)
  var ref = h / 1080
  var border = 6 * ref
  var margin = Math.min(w, h) * 0.035 + border
  var radius = p.shape === "round" ? Math.min(width, height) / 2 : p.radius * ref
  return {
    bubbleX: p.position.endsWith("left") ? margin : w - margin - width,
    bubbleY: p.position.startsWith("top") ? margin : h - margin - height,
    bubbleWidth: width,
    bubbleHeight: height,
    borderWidth: border,
    outerRadius: radius > 0 ? radius + border : 0,
    shadowX: Math.SQRT1_2 * 20 * ref,
    shadowY: Math.SQRT1_2 * 20 * ref,
    rotation: p.rotation,
    flipHorizontal: p.flipHorizontal,
    quarterTurn: quarterTurn
  }
}

function quickAction(state) {
  switch (phase(state)) {
  case "recording": return state.canPause === false ? "" : "pause"
  case "paused": return "pause"
  case "armed": return "save"
  case "saving": return state.status === "finalizing" ? "" : "select"
  case "idle": return "select"
  default: return ""
  }
}
