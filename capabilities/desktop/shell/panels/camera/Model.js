function candidates(nodes) {
  return nodes.filter(function(node) {
    var props = node.properties || {}
    return props["media.class"] === "Video/Source" && /^\/dev\/video[0-9]+$/.test(props["api.v4l2.path"] || "")
  }).map(function(node) {
    var props = node.properties
    var device = props["api.v4l2.path"]
    return {
      key: JSON.stringify([node.id, props["object.serial"] || "", device]),
      id: node.id,
      device: device,
      name: props["node.nick"] || props["node.description"] || node.description || "Camera"
    }
  }).sort(function(a, b) { return a.id - b.id })
}

function irIds(text) {
  try {
    var ids = JSON.parse(text)
    if (Array.isArray(ids) && ids.every(function(id) { return Number.isInteger(id) && id >= 0 })) return ids
  } catch (error) { }
  return null
}

function cameraRows(nodes, ids) {
  var seen = new Set()
  var cameras = nodes.filter(function(node) {
    if (ids.includes(node.id) || seen.has(node.device)) return false
    seen.add(node.device)
    return true
  })
  return cameras.map(function(camera) {
    var duplicate = cameras.some(function(other) { return other !== camera && other.name === camera.name })
    return Object.assign({}, camera, { label: duplicate ? camera.name + " · " + camera.device : camera.name })
  })
}

function appeared(previous, current) {
  return current.filter(function(camera) {
    return !previous.some(function(other) { return camera.key === other.key })
  })
}

function moveCursor(index, step, count) {
  if (!count) return -1
  if (index < 0) return step < 0 ? count - 1 : 0
  return Math.max(0, Math.min(count - 1, index + step))
}

function previewCommand(tool, camera) {
  return camera && /^\/dev\/video[0-9]+$/.test(camera.device) && camera.name
    ? [tool, "preview", camera.device, camera.name] : []
}
