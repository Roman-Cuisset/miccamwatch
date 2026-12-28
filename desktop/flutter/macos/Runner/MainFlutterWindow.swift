import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var themeChannel: FlutterMethodChannel?
  private var currentTheme: String?

  private func applyTheme(_ theme: String) {
    guard currentTheme != theme else { return }
    currentTheme = theme
    switch theme {
    case "dark": appearance = NSAppearance(named: .darkAqua)
    case "light": appearance = NSAppearance(named: .aqua)
    default: appearance = nil
    }
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
    applyTheme(ProcessInfo.processInfo.environment["MCW_DESKTOP_THEME"] ?? "system")
    let channel = FlutterMethodChannel(name: "miccamwatch/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setTheme", let theme = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.applyTheme(theme)
      result(nil)
    }
    themeChannel = channel
    self.title = "MicCamWatch"
    let frameName = "MicCamWatchDesktopWindow"
    self.setContentSize(NSSize(width: 1040, height: 700))
    self.center()
    _ = self.setFrameUsingName(frameName)
    if let screen = self.screen ?? NSScreen.main {
      let visible = screen.visibleFrame
      let content = self.contentRect(forFrameRect: visible)
      self.contentMinSize = NSSize(width: min(640, content.width), height: min(440, content.height))
      var fitted = self.frame
      let minimum = self.frameRect(forContentRect: NSRect(origin: .zero, size: self.contentMinSize))
      fitted.size.width = min(max(fitted.width, minimum.width), visible.width)
      fitted.size.height = min(max(fitted.height, minimum.height), visible.height)
      fitted.origin.x = max(visible.minX, min(fitted.minX, visible.maxX - fitted.width))
      fitted.origin.y = max(visible.minY, min(fitted.minY, visible.maxY - fitted.height))
      self.setFrame(fitted, display: false)
    }
    _ = self.setFrameAutosaveName(frameName)
  }
}
