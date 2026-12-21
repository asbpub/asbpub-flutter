import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var systemBarsChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    var windowFrame = self.frame
    windowFrame.size = NSSize(width: 1280, height: 800)
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 420, height: 640)
    self.title = "نشر اسب"
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.center()

    let channel = FlutterMethodChannel(
      name: "ir.asbpub.app/system_bars",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "setSecureScreen":
        let args = call.arguments as? [String: Any]
        let secure = args?["secure"] as? Bool ?? false
        self?.sharingType = secure ? .none : .readOnly
        result(nil)
      case "windowStartDrag":
        if let event = NSApp.currentEvent {
          self?.performDrag(with: event)
        }
        result(nil)
      case "windowMinimize":
        self?.miniaturize(nil)
        result(nil)
      case "windowToggleMaximize":
        self?.zoom(nil)
        result(self?.isZoomed ?? false)
      case "windowIsMaximized":
        result(self?.isZoomed ?? false)
      case "windowClose":
        self?.performClose(nil)
        result(nil)
      default:
        // Mobile-only system bar / orientation calls succeed as clean no-ops.
        result(nil)
      }
    }
    self.systemBarsChannel = channel

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
