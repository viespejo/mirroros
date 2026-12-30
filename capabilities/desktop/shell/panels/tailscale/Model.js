// Peer display adapted from Omarchy v4.5.0 (MIT, Copyright (c) David Heinemeier Hansson).
function cleanDnsName(name) {
  return String(name || "").replace(/\.$/, "")
}

function machine(peer) {
  var dns = cleanDnsName(peer.DNSName)
  if (/\.mullvad\.ts\.net$/i.test(dns) || /\.mullvad\.ts\.net\.?$/i.test(peer.HostName || "")) return null
  var host = String(peer.HostName || "")
  var ips = Array.isArray(peer.TailscaleIPs) ? peer.TailscaleIPs.filter(function(ip) {
    return typeof ip === "string" && ip !== ""
  }) : []
  return {
    key: peer.ID ? String(peer.ID) : JSON.stringify([host, dns, ips]),
    name: host && host.toLowerCase() !== "localhost" ? host : dns.split(".")[0] || host || "Unknown",
    dns: dns,
    ips: ips,
    os: String(peer.OS || ""),
    offline: peer.Online === false,
    exit: peer.ExitNodeOption === true && peer.Online === true && peer.KeyExpired !== true ? ips[0] || "" : "",
    selected: peer.ExitNode === true
  }
}

// Adapted from the upstream peer icon mapping; relay peers are out of scope.
function osIcon(os) {
  var value = String(os || "").toLowerCase()
  if (value === "linux") return "󰌽"
  if (value === "macos" || value === "ios") return "󰀵"
  if (value === "windows") return "󰍲"
  if (value === "android") return "󰀲"
  return "󰟀"
}

function parseJson(text) {
  try { return JSON.parse(text) } catch (_) { return null }
}

function snapshot(unit, rawStatus, rawPrefs, user) {
  var result = { state: unit === "active" ? "unavailable" : unit, operator: false, grantable: false, exitActive: false, selfName: "", machines: [], exits: [] }
  if (unit !== "active") return result
  var status = parseJson(rawStatus)
  var prefs = parseJson(rawPrefs)
  var hasPrefs = !!prefs && typeof prefs === "object" && !Array.isArray(prefs)
  result.operator = hasPrefs && !!user && prefs.OperatorUser === user
  result.grantable = hasPrefs && !!user && !prefs.OperatorUser
  if (!status) return result
  switch (status.BackendState) {
  case "Running": result.state = status.Self && status.Self.KeyExpired ? "login" : "connected"; break
  case "Stopped": result.state = "disconnected"; break
  case "NeedsLogin": result.state = "login"; break
  case "NeedsMachineAuth": result.state = "approval"; break
  case "Starting": result.state = "starting"; break
  default: return result
  }
  result.exitActive = result.state === "connected" && !!status.ExitNodeStatus
  if (result.state !== "connected" && result.state !== "disconnected") return result
  var peers = Object.keys(status.Peer || {}).map(function(key) { return status.Peer[key] }).filter(Boolean)
    .map(machine).filter(Boolean).sort(function(a, b) { return a.name.localeCompare(b.name) })
  var self = status.Self ? machine(status.Self) : null
  result.selfName = self ? self.name : ""
  result.machines = self ? [self].concat(peers) : peers
  result.exits = peers.filter(function(peer) { return !!peer.exit })
  return result
}

function unitState(value) {
  var state = String(value).trim()
  if (state === "active") return "active"
  if (state === "inactive" || state === "failed") return "stopped"
  if (state === "activating" || state === "deactivating" || state === "reloading") return "changing"
  return "unknown"
}

function queries(unit) {
  return unit === "active" ? [["timeout", "5", "tailscale", "status", "--json"],
    ["timeout", "5", "tailscale", "debug", "prefs"]] : []
}

function vpnState(code, output) {
  if (code !== 0) return "unknown"
  return String(output).split(/\r?\n/).some(function(type) {
    return type.trim() === "vpn" || type.trim() === "wireguard"
  }) ? "active" : "clear"
}

function actions(unit, state, vpn) {
  var enabled = { start: unit === "stopped", stop: unit === "active" }
  if (unit !== "active") return enabled
  enabled.allow = state.grantable
  enabled.login = state.operator && state.state === "login"
  enabled.connect = state.operator && state.state === "disconnected"
  enabled.disconnect = state.operator && state.state === "connected"
  enabled.exit = enabled.disconnect && vpn === "clear"
  return enabled
}

function command(action, user, value) {
  switch (action) {
  case "start": case "stop": return ["systemctl", action, "tailscaled.service"]
  case "allow": return /^[a-zA-Z0-9_][a-zA-Z0-9_-]*$/.test(user)
    ? ["systemctl", "start", "mirroros-tailscale-operator@" + user + ".service"] : []
  // Authenticate the current profile; `tailscale login` switches to an empty one.
  case "login": return ["timeout", "120", "tailscale", "up"]
  case "connect": return ["timeout", "15", "tailscale", "up"]
  case "disconnect": return ["timeout", "15", "tailscale", "down"]
  case "exit": return ["timeout", "10", "tailscale", "set", "--exit-node=" + value]
  case "copy": return ["wl-copy", "--", value]
  default: return []
  }
}

function browserCommand(line) {
  var match = String(line).match(/(?:^|\s)(https:\/\/[^\s<>"']+)(?:\s|$)/)
  // Wait for the opener to start, not for the browser process to exit.
  return match ? ["mirroros-launch", "-t", "service", "-p", "Type=exec", "--", "xdg-open", match[1]] : []
}

function discardCommand(runtime) {
  if (!runtime || runtime[0] !== "/" || runtime === "/") return []
  return ["flock", "-x", "-w", "10", runtime + "/mirroros-tailscale-exit-node.lock",
    "rm", "-f", "--", runtime + "/mirroros-tailscale-exit-node.paused"]
}

function label(unit, state) {
  if (unit === "stopped") return "Stopped"
  if (unit === "changing") return "Changing service state…"
  if (unit !== "active") return "Service state unavailable"
  switch (state.state) {
  case "connected": return state.exitActive ? "Exit node active" : "Connected"
  case "disconnected": return "Disconnected"
  case "login": return "Login required"
  case "approval": return "Device approval required"
  case "starting": return "Connecting…"
  default: return "Reading Tailscale status…"
  }
}

// Adapted from the upstream shared copy menu; keep every address the status returns.
function copyOptionsFor(peer) {
  var options = [{ kind: "Name", value: peer.name }]
  if (peer.dns) options.push({ kind: "DNS", value: peer.dns })
  peer.ips.forEach(function(ip) { options.push({ kind: "IP", value: ip }) })
  return options
}

function rows(unit, state, vpn) {
  var available = actions(unit, state, vpn)
  var result = []
  function button(action, text, value, selected) {
    result.push({ action: action, text: text, value: value || "", selected: selected === true })
  }
  function heading(text) { button("", text) }
  if (available.start) button("start", "Start service")
  if (available.stop) button("stop", "Stop service")
  if (available.allow) button("allow", "Allow control")
  if (available.login) button("login", "Log in")
  if (available.connect) button("connect", "Connect")
  if (available.disconnect) button("disconnect", "Disconnect")
  if (available.disconnect && (state.exits.length || state.exitActive)) {
    heading(vpn === "active" ? "Disconnect the VPN to change the exit node" :
      vpn === "unknown" ? "VPN state unavailable" : "Exit node")
    if (available.exit) {
      button("exit", "Direct internet", "", !state.exitActive)
      state.exits.forEach(function(peer) { button("exit", peer.name, peer.exit, peer.selected) })
    }
  }
  if (state.machines.length) {
    heading("Machines")
    state.machines.forEach(function(peer) { result.push({ action: "machine", peer: peer }) })
  }
  return result
}
