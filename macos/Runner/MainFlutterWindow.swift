import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var systemBarsChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    var windowFrame = self.frame
    windowFrame.size = NSSize(width: 1160, height: 780)
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.minSize = NSSize(width: 420, height: 640)
    self.title = "نشر اسب"
    self.center()

    let channel = FlutterMethodChannel(
      name: "ir.asbpub.app/system_bars",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "setSecureScreen" {
        let args = call.arguments as? [String: Any]
        let secure = args?["secure"] as? Bool ?? false
        self?.sharingType = secure ? .none : .readOnly
        result(nil)
        return
      }
      // Mobile-only system bar / orientation calls succeed as clean no-ops.
      result(nil)
    }
    self.systemBarsChannel = channel

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
