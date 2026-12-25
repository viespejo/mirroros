import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "services"
import "menu"
import "bar"
import "notifications" as Notifications
import "osd"
import "reminders"
import "clipboard"
import "emoji"
import "polkit" as Polkit
import "panels/camera" as Camera
import "panels/reel" as Reel
import "panels/resources" as Resources

// MirrorOS desktop shell entry point. Composes the shell surfaces directly;
// there is no plugin host. Shared services are created here and injected
// into the surfaces that use them (the same injection pattern Omarchy's
// shell.qml uses, without its plugin registry).
ShellRoot {
  id: desktopShell

  // No hot reload (DEC-049): Quickshell's in-process reload keeps the inline
  // component names a file had when first loaded, so a published tree that adds
  // one fails ("X is not a type"). A new runtime takes effect when
  // mirroros-shell.service restarts or the session starts again.
  settings.watchFiles: false

  property AppLibrary appLibrary: AppLibrary { }
  property SessionActions sessionActions: SessionActions { }
  property KeybindingHelp keybindingHelp: KeybindingHelp { }
  property ShellConfig shellConfigStore: ShellConfig { }
  readonly property var shellConfig: shellConfigStore.shellConfig
  property Notifications.Service notificationService: Notifications.Service {
    shell: desktopShell
  }
  property Osd osdService: Osd { }
  property StayAwake stayAwakeService: StayAwake {
    window: desktopShell.bar ? desktopShell.bar.liveWindow : null
  }
  property Reminders remindersService: Reminders { }
  property Clipboard clipboardService: Clipboard { }
  property ClipboardPicker clipboardPicker: ClipboardPicker {
    service: desktopShell.clipboardService
  }
  property EmojiPicker emojiPicker: EmojiPicker { }
  property WallpaperLibrary wallpaperLibrary: WallpaperLibrary { }
  property WallpaperActions wallpaperActions: WallpaperActions {
    picker: desktopShell.wallpaperPicker
    library: desktopShell.wallpaperLibrary
    wallpaper: desktopShell.wallpaper
    notifications: desktopShell.notificationService
  }
  property Wallpaper wallpaper: Wallpaper {
    onSelectorRequested: function(output) { desktopShell.wallpaperActions.openPicker(output) }
  }
  property WallpaperPicker wallpaperPicker: WallpaperPicker {
    images: desktopShell.wallpaperLibrary.images
    onSelected: function(path) { desktopShell.wallpaperActions.selectPath(path) }
  }

  property ThemePicker themePicker: ThemePicker { }
  property Camera.CameraState cameraState: Camera.CameraState { }
  property Reel.ReelState reelState: Reel.ReelState { }
  property Resources.ResourceState resourceState: Resources.ResourceState {
    locked: desktopShell.notificationService.lockedNow
    settings: desktopShell.shellConfigStore.barConfig.widgets?.["mirroros.resources"] ?? ({})
  }
  Reel.Countdown { }
  Reel.WebcamPreview { }

  property Bar bar: Bar {
    shell: desktopShell
    barConfig: desktopShell.shellConfigStore.barConfig
  }

  IpcHandler {
    target: "reel"
    function open(): string { return desktopShell.bar.requestPanel("mirroros.reel", "open") }
    function close(): string { return desktopShell.bar.requestPanel("mirroros.reel", "close") }
    function toggle(): string { return desktopShell.bar.requestPanel("mirroros.reel", "toggle") }
    function history(): string {
      var widget = desktopShell.bar.findPanelWidget("mirroros.reel")
      if (!widget) return "unavailable"
      widget.openHistory()
      return "opened"
    }
  }

  function mutateShellConfig(mutator) {
    return shellConfigStore.mutateShellConfig(mutator)
  }

  function updateEntryInline(id, settings) {
    return shellConfigStore.updateEntryInline(id, settings)
  }

  function firstPartyServiceFor(id) {
    if (id === "mirroros.stay-awake") return stayAwakeService
    if (id === "mirroros.reminders") return remindersService
    if (id === "mirroros.clipboard") return clipboardService
    return id === "omarchy.notifications" ? notificationService : null
  }

  function openReminders() {
    reminderFlow.open()
  }

  function toggle(id) {
    if (id !== "menu") return false
    menu.opened ? menu.cancel() : menu.openRoute("root")
    return true
  }

  function summon(id, json) {
    if (id !== "omarchy.osd" || !osdService) return false
    osdService.open(json)
    return true
  }

  // Panel keys reach the shell through Hyprland's global dispatcher
  // (hl.dsp.global("mirroros:<name>")), so a keypress spawns no process. Modeled
  // on Omarchy v4.5.0 shell/shell.qml GlobalShortcut usage, without its
  // shortcuts file. The panel chords toggle with the bar's focused-monitor
  // routing; panel-at-N toggles the Nth panel of the right section.
  GlobalShortcut {
    appid: "mirroros"
    name: "clipboard"
    description: "Toggle clipboard history"
    onPressed: desktopShell.clipboardPicker.toggle()
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.bluetooth"
    description: "Toggle the Bluetooth panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.bluetooth", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.network"
    description: "Toggle the network panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.network", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.audio"
    description: "Toggle the audio panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.audio", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.display"
    description: "Toggle the display panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.monitor", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.power"
    description: "Toggle the power panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.power", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.clock"
    description: "Toggle the calendar panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.clock", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.weather"
    description: "Toggle the weather panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.weather", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.worldclock"
    description: "Toggle the world clock panel"
    onPressed: desktopShell.bar.requestPanel("omarchy.elsewhen", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.reel"
    description: "Toggle the Reel panel"
    onPressed: desktopShell.bar.requestPanel("mirroros.reel", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.camera"
    description: "Toggle the Camera panel"
    onPressed: desktopShell.bar.requestPanel("mirroros.camera", "toggle")
  }
  GlobalShortcut {
    appid: "mirroros"
    name: "panel.resources"
    description: "Toggle the resource panel"
    onPressed: desktopShell.bar.requestPanel("mirroros.resources", "toggle")
  }
  Variants {
    model: [1, 2, 3, 4, 5, 6, 7, 8, 9]
    GlobalShortcut {
      required property var modelData
      appid: "mirroros"
      name: "panel-at-" + modelData
      description: "Toggle bar panel " + modelData
      onPressed: desktopShell.bar.togglePanelAt("right", modelData)
    }
  }

  Menu {
    id: menu
    appLibrary: desktopShell.appLibrary
    sessionActions: desktopShell.sessionActions
    keybindingHelp: desktopShell.keybindingHelp
    wallpaperActions: desktopShell.wallpaperActions
    themePicker: desktopShell.themePicker
  }

  ReminderFlow {
    id: reminderFlow
  }

  // Polkit authentication agent (ADR 0030): an isolated sibling. It receives no
  // shell references and exposes none; no other component reaches it.
  Polkit.PolkitAgent { }

  IpcHandler {
    target: "clipboard"

    function open(): string {
      desktopShell.clipboardPicker.open()
      return "ok"
    }

    function toggle(): string {
      desktopShell.clipboardPicker.toggle()
      return "ok"
    }
  }

  // Native IPC for the emoji picker: SUPER+CTRL+E toggles it through qs ipc.
  IpcHandler {
    target: "emoji"

    function open(): string {
      desktopShell.emojiPicker.open()
      return "ok"
    }

    function toggle(): string {
      desktopShell.emojiPicker.toggle()
      return "ok"
    }
  }

  IpcHandler {
    target: "theme"

    function open(): string {
      return desktopShell.themePicker.open() ? "ok" : "error: theme picker unavailable"
    }

    function refresh(): string {
      if (desktopShell.wallpaperActions.busy || desktopShell.wallpaperLibrary.busy)
        return "error: wallpaper operation in progress"
      if (!Color.refreshTheme()) return "error: theme resolution in progress"
      desktopShell.wallpaperLibrary.refresh(desktopShell.wallpaperPicker.opened)
      return "accepted"
    }
  }

  // Native IPC for the reminder command: `reminder -i` opens the prompt, and
  // the command asks for a refresh after it sets, delivers or clears a
  // reminder, so the shared service runs `reminder show --json` again.
  IpcHandler {
    target: "reminders"

    function open(): string {
      desktopShell.openReminders()
      return "ok"
    }

    function refresh(): string {
      desktopShell.remindersService.refresh()
      return "ok"
    }
  }
}
