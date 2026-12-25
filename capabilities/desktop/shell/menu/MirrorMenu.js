// MirrorOS-owned menu model. Same item schema, ids, labels, aliases, icons and
// order as the matching rows of Omarchy default/omarchy/omarchy-menu.jsonc at
// 7075b61c6aaa5d8589f6e816867508fc96dc49d9, restricted to Apps, Learn >
// Keybindings, Setup > Security > Fingerprint and System, plus Trigger > Capture (520c3ed96)
// and the approved background rows from the installed
// reference recorded in UPSTREAM.md. Not a user-editable file: there is no extension file
// and no new configuration format.
//
// Differences from upstream rows:
// - `apps` has no action: upstream's root Apps row runs the dock app grid
//   (`omarchy-shell omarchy.dock apps`); here it is the Apps submenu.
// - Actions are ids from a closed table interpreted by Menu.qml
//   (`session:<name>`, `help:keybindings`), never command text. Session rows
//   carry no `when:` guard; SessionActions supplies availability instead.
// - `when:` holds a guard id from a closed table (GUARDS) that Menu.qml runs
//   as a fixed argv, never Bash text: `setup.security.fingerprint` uses
//   `fingerprint-reader` (upstream `omarchy-hw-fingerprint`) and runs
//   `fingerprint:setup` (upstream `omarchy-setup-security-fingerprint` in a
//   floating terminal; here MirrorOS fingerprint-setup in foot, ADR 0030).
// - Setup > Config > Git adapts the `quattro` Config and Git rows; other Setup rows are excluded.
// - `system.resources` and `system.btop` are MirrorOS rows (ADR 0054).
// - `system.screensaver` and the other Learn rows are excluded.

var ITEMS = [
  ["apps", { icon: "\u{F003B}", label: "Apps", aliases: ["app", "applications"], provider: "apps" }],
  ["learn", { icon: "\u{F09D1}", label: "Learn" }],
  ["style", { icon: "\uEBCF", label: "Style" }],
  ["trigger", { icon: "\u{F14DE}", label: "Trigger" }],
  ["setup", { icon: "\uE615", label: "Setup", aliases: ["settings"] }],
  ["install", { icon: "\u{F0249}", label: "Install" }],
  ["system", { icon: "\uF011", label: "System", aliases: ["power-menu"] }],

  ["system.lock", { icon: "\uF023", label: "Lock", action: "session:lock" }],
  ["system.suspend", { icon: "\u{F04B2}", label: "Suspend", action: "session:suspend" }],
  ["system.hibernate", { icon: "\u{F0901}", label: "Hibernate", action: "session:hibernate" }],
  ["system.logout", { icon: "\u{F0343}", label: "Logout", action: "session:logout" }],
  ["system.reboot", { icon: "\u{F0709}", label: "Reboot", action: "session:reboot" }],
  ["system.shutdown", { icon: "\u{F0425}", label: "Shutdown", action: "session:shutdown" }],
  ["system.resources", { icon: "\u{F04C5}", label: "Resources", action: "resources:open" }],
  ["system.btop", { icon: "\u{F018D}", label: "btop", action: "btop:open" }],
  ["system.about", { icon: "\uF129", label: "About", action: "about:open" }],

  ["trigger.capture", { icon: "\uF030", label: "Capture", aliases: ["capture", "screenshot", "record", "recording", "screenrecord"] }],
  ["trigger.capture.screenshot", { icon: "\uF030", label: "Screenshot", action: "screenshot:capture" }],
  ["trigger.capture.annotation", { icon: "\uF030", label: "Screenshot with annotation", action: "screenshot:edit" }],
  ["trigger.capture.recording", { icon: "\u{F044A}", label: "Screen recording", action: "recording:toggle" }],
  ["trigger.capture.recordings", { icon: "\u{F025F}", label: "Recordings", action: "recording:history" }],
  ["trigger.capture.text", { icon: "\u{F0D11}", label: "Text", action: "screenshot:ocr" }],
  ["trigger.capture.qr", { icon: "\u{F0432}", label: "QR Code", action: "screenshot:qr" }],
  ["trigger.capture.color", { icon: "\u{F00C9}", label: "Color", action: "screenshot:color" }],

  ["setup.security", { icon: "\uEB11", label: "Security" }],
  ["setup.security.fingerprint", { icon: "\u{F0237}", label: "Fingerprint", when: "fingerprint-reader", action: "fingerprint:setup" }],
  ["setup.config", { icon: "\uE615", label: "Config" }],
  ["setup.config.git", { icon: "\uF09B", label: "Git", action: "git:setup" }],

  ["learn.keybindings", { icon: "\uF11C", label: "Keybindings", action: "help:keybindings" }],
  ["style.background", { icon: "\uF03E", label: "Background", aliases: ["background", "wallpaper"], action: "wallpaper:open" }],
  ["style.theme", { icon: "\u{F03D8}", label: "Theme", action: "theme:open" }],
  ["install.style", { icon: "\uEBCF", label: "Style" }],
  ["install.style.background", { icon: "\uF03E", label: "Background", action: "wallpaper:install" }]
]

// Closed action table: the only values an item's `action` may hold.
var ACTIONS = ["session:lock", "session:suspend", "session:hibernate", "session:logout",
  "session:reboot", "session:shutdown", "about:open", "resources:open", "btop:open", "help:keybindings", "wallpaper:open", "wallpaper:install", "theme:open",
  "fingerprint:setup", "git:setup", "screenshot:capture", "screenshot:edit", "screenshot:ocr", "screenshot:qr", "screenshot:color",
  "recording:toggle", "recording:history"]

// Closed guard table: the only values an item's `when` may hold.
var GUARDS = ["fingerprint-reader"]

function rawItems() {
  return ITEMS.map(function(pair) { return [pair[0], pair[1]] })
}

function isKnownAction(action) {
  return ACTIONS.indexOf(String(action || "")) >= 0
}

function isKnownGuard(guard) {
  return GUARDS.indexOf(String(guard || "")) >= 0
}

if (typeof module !== "undefined") {
  module.exports = { rawItems: rawItems, isKnownAction: isKnownAction, actions: ACTIONS,
    isKnownGuard: isKnownGuard, guards: GUARDS }
}
