import AVFoundation
import Cocoa
import FlutterMacOS
import UserNotifications
import WebKit

class MainFlutterWindow: NSWindow {
  private var systemBarsChannel: FlutterMethodChannel?
  private var turnstileChannel: FlutterMethodChannel?
  private var turnstileController: AsbMacTurnstileController?
  private var pushChannel: FlutterMethodChannel?
  private var notificationBridge: AsbMacNotificationBridge?
  private var trayController: AsbMacTrayController?
  private var videoQuoteController: AsbMacVideoQuoteController?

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
    self.collectionBehavior.insert(.fullScreenPrimary)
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
      case "windowToggleFullscreen":
        self?.toggleFullScreen(nil)
        let isFs = self?.styleMask.contains(.fullScreen) ?? false
        result(!isFs)
      case "windowIsFullscreen":
        result(self?.styleMask.contains(.fullScreen) ?? false)
      case "windowHideToTray":
        self?.orderOut(nil)
        result(nil)
      case "windowQuit", "windowClose":
        NSApp.terminate(nil)
        result(nil)
      case "copyImageToClipboard":
        guard let args = call.arguments as? [String: Any],
              let pngTyped = args["png"] as? FlutterStandardTypedData else {
          result(false)
          return
        }
        let pngData = pngTyped.data
        let pb = NSPasteboard.general
        pb.clearContents()
        var ok = pb.setData(pngData, forType: .png)
        if let nsImage = NSImage(data: pngData),
           let tiffData = nsImage.tiffRepresentation {
          ok = pb.setData(tiffData, forType: .tiff) || ok
        }
        result(ok)
      default:
        // Mobile-only system bar / orientation calls succeed as clean no-ops.
        result(nil)
      }
    }
    self.systemBarsChannel = channel

    let tsChannel = FlutterMethodChannel(
      name: "ir.asbpub.app/turnstile",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    let tsController = AsbMacTurnstileController(window: self, channel: tsChannel)
    self.turnstileController = tsController
    tsChannel.setMethodCallHandler { [weak tsController] call, result in
      let args = call.arguments as? [String: Any]
      let isDark = args?["dark"] as? Bool ?? false
      let allowInteractive = args?["allowInteractive"] as? Bool ?? false
      let hardReload = args?["hardReload"] as? Bool ?? false
      switch call.method {
      case "prepare":
        tsController?.prepare(isDark: isDark, allowInteractive: allowInteractive)
        result(nil)
      case "reset":
        tsController?.reset(isDark: isDark, allowInteractive: allowInteractive, hardReload: hardReload)
        result(nil)
      case "clearTokenAndHide":
        tsController?.clearTokenAndHide()
        result(nil)
      case "hideInteractive":
        tsController?.hideInteractive()
        result(nil)
      default:
        result(nil)
      }
    }
    self.turnstileChannel = tsChannel

    let notifChannel = FlutterMethodChannel(
      name: "ir.asbpub.app/push",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    let notifBridge = AsbMacNotificationBridge(channel: notifChannel)
    self.notificationBridge = notifBridge
    let tray = AsbMacTrayController(window: self, channel: notifChannel)
    self.trayController = tray
    notifChannel.setMethodCallHandler { [weak notifBridge, weak tray] call, result in
      switch call.method {
      case "hasPermission":
        notifBridge?.hasPermission { allowed in
          DispatchQueue.main.async { result(allowed) }
        } ?? result(false)
      case "requestPermission":
        notifBridge?.requestPermission { allowed in
          DispatchQueue.main.async { result(allowed) }
        } ?? result(false)
      case "consumeInitialLink":
        result(nil)
      case "setNotificationsEnabled":
        let args = call.arguments as? [String: Any]
        let enabled = args?["enabled"] as? Bool ?? true
        DispatchQueue.main.async {
          tray?.setNotificationsEnabled(enabled)
        }
        result(nil)
      case "setBadgeCount":
        let args = call.arguments as? [String: Any]
        let count = args?["count"] as? Int ?? 0
        DispatchQueue.main.async {
          tray?.updateBadgeCount(count)
        }
        result(nil)
      case "showLocalNotification":
        let args = call.arguments as? [String: Any]
        let title = args?["title"] as? String ?? "نشر اسب"
        let body = args?["body"] as? String ?? ""
        let link = args?["link"] as? String ?? ""
        notifBridge?.showLocalNotification(title: title, body: body, link: link)
        result(true)
      default:
        result(nil)
      }
    }
    self.pushChannel = notifChannel

    let landingRegistrar = flutterViewController.registrar(forPlugin: "AsbLandingWebViewPlugin")
    landingRegistrar.register(
      AsbMacLandingWebViewFactory(messenger: flutterViewController.engine.binaryMessenger),
      withId: "ir.asbpub.app/landing_webview"
    )

    self.videoQuoteController = AsbMacVideoQuoteController(
      messenger: flutterViewController.engine.binaryMessenger
    )

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}

private final class AsbMacTurnstileController: NSObject, WKScriptMessageHandler {
  private weak var window: NSWindow?
  private weak var channel: FlutterMethodChannel?
  private var overlayView: NSView?
  private var cardView: NSView?
  private var titleLabel: NSTextField?
  private var subtitleLabel: NSTextField?
  private var cancelButton: NSButton?
  private var webView: WKWebView?
  private var loaded = false
  private var allowInteractive = false

  init(window: NSWindow, channel: FlutterMethodChannel) {
    self.window = window
    self.channel = channel
    super.init()
  }

  private func ensureViews(isDark: Bool) {
    guard let hostView = window?.contentView else { return }
    if overlayView == nil {
      let overlay = NSView(frame: hostView.bounds)
      overlay.autoresizingMask = [.width, .height]
      overlay.wantsLayer = true
      overlay.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.45).cgColor
      overlay.isHidden = true

      let card = NSView(frame: NSRect(x: 0, y: 0, width: 348, height: 158))
      card.wantsLayer = true
      card.layer?.cornerRadius = 14
      card.layer?.borderWidth = 1
      card.translatesAutoresizingMaskIntoConstraints = false

      let title = NSTextField(labelWithString: "تأیید امنیتی")
      title.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
      title.alignment = .right
      title.translatesAutoresizingMaskIntoConstraints = false

      let cancel = NSButton(title: "انصراف", target: self, action: #selector(handleCancel))
      cancel.isBordered = false
      cancel.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
      cancel.translatesAutoresizingMaskIntoConstraints = false

      let subtitle = NSTextField(labelWithString: "")
      subtitle.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
      subtitle.alignment = .right
      subtitle.isHidden = true
      subtitle.translatesAutoresizingMaskIntoConstraints = false

      let config = WKWebViewConfiguration()
      config.userContentController.add(self, name: "AsbTurnstile")
      let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 316, height: 80), configuration: config)
      wv.translatesAutoresizingMaskIntoConstraints = false
      wv.setValue(false, forKey: "drawsBackground")

      card.addSubview(title)
      card.addSubview(cancel)
      card.addSubview(subtitle)
      card.addSubview(wv)
      overlay.addSubview(card)
      hostView.addSubview(overlay)

      NSLayoutConstraint.activate([
        card.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
        card.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
        card.widthAnchor.constraint(equalToConstant: 348),
        card.heightAnchor.constraint(equalToConstant: 142),

        title.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
        title.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

        cancel.centerYAnchor.constraint(equalTo: title.centerYAnchor),
        cancel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

        wv.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
        wv.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
        wv.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
        wv.heightAnchor.constraint(equalToConstant: 78),
      ])

      self.overlayView = overlay
      self.cardView = card
      self.titleLabel = title
      self.subtitleLabel = subtitle
      self.cancelButton = cancel
      self.webView = wv
    }
    applyTheme(isDark: isDark)
  }

  private func applyTheme(isDark: Bool) {
    let bg = isDark
      ? NSColor(calibratedRed: 0.118, green: 0.118, blue: 0.118, alpha: 1.0)
      : NSColor(calibratedRed: 0.984, green: 0.973, blue: 0.941, alpha: 1.0)
    let border = isDark
      ? NSColor(calibratedRed: 0.20, green: 0.20, blue: 0.20, alpha: 1.0)
      : NSColor(calibratedRed: 0.863, green: 0.827, blue: 0.737, alpha: 1.0)
    let text = isDark ? NSColor.white : NSColor(calibratedRed: 0.102, green: 0.102, blue: 0.102, alpha: 1.0)
    let muted = isDark
      ? NSColor(calibratedRed: 0.69, green: 0.69, blue: 0.69, alpha: 1.0)
      : NSColor(calibratedRed: 0.33, green: 0.33, blue: 0.33, alpha: 1.0)

    cardView?.layer?.backgroundColor = bg.cgColor
    cardView?.layer?.borderColor = border.cgColor
    titleLabel?.textColor = text
    subtitleLabel?.textColor = muted
    cancelButton?.contentTintColor = muted
  }

  private func challengeURL(isDark: Bool) -> URL? {
    var comps = URLComponents()
    comps.scheme = "https"
    comps.host = "www.asbpub.org"
    comps.path = "/app-turnstile"
    comps.queryItems = [
      URLQueryItem(name: "theme", value: isDark ? "dark" : "light"),
      URLQueryItem(name: "interactive", value: "1"),
      URLQueryItem(name: "embedded", value: "1"),
    ]
    return comps.url
  }

  func prepare(isDark: Bool, allowInteractive: Bool) {
    self.allowInteractive = allowInteractive
    ensureViews(isDark: isDark)
    if !loaded {
      loaded = true
      if let url = challengeURL(isDark: isDark) {
        webView?.load(URLRequest(url: url))
      }
    } else {
      webView?.evaluateJavaScript(
        "window.asbSetTurnstileTheme && window.asbSetTurnstileTheme(\(isDark ? "true" : "false"));"
      )
      webView?.evaluateJavaScript(
        "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(\(allowInteractive ? "true" : "false"));"
      )
      webView?.evaluateJavaScript("window.asbEnsureTurnstile && window.asbEnsureTurnstile();")
    }
  }

  func reset(isDark: Bool, allowInteractive: Bool, hardReload: Bool) {
    self.allowInteractive = allowInteractive
    ensureViews(isDark: isDark)
    if hardReload || !loaded {
      loaded = true
      if let url = challengeURL(isDark: isDark) {
        webView?.load(URLRequest(url: url))
      }
      return
    }
    webView?.evaluateJavaScript(
      "window.asbSetTurnstileTheme && window.asbSetTurnstileTheme(\(isDark ? "true" : "false"));"
    )
    webView?.evaluateJavaScript("window.asbResetTurnstile && window.asbResetTurnstile();")
  }

  func hideInteractive() {
    overlayView?.isHidden = true
  }

  func clearTokenAndHide() {
    overlayView?.isHidden = true
    webView?.evaluateJavaScript("window.asbSetTurnstilePaused && window.asbSetTurnstilePaused(true);")
  }

  @objc private func handleCancel() {
    overlayView?.isHidden = true
    channel?.invokeMethod("onInteractiveCancelled", arguments: nil)
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    guard message.name == "AsbTurnstile",
          let body = message.body as? [String: Any],
          let fn = body["fn"] as? String else { return }
    let arg = body["arg"] as? String ?? ""

    switch fn {
    case "onToken":
      overlayView?.isHidden = true
      channel?.invokeMethod("onToken", arguments: ["token": arg])
    case "onBeforeInteractive":
      if allowInteractive {
        overlayView?.isHidden = false
      }
      channel?.invokeMethod("onBeforeInteractive", arguments: nil)
    case "onAfterInteractive":
      overlayView?.isHidden = true
      channel?.invokeMethod("onAfterInteractive", arguments: nil)
    case "onExpired":
      channel?.invokeMethod("onExpired", arguments: nil)
    case "onError":
      overlayView?.isHidden = true
      channel?.invokeMethod("onError", arguments: ["code": arg])
    case "onTimeout":
      overlayView?.isHidden = true
      channel?.invokeMethod("onTimeout", arguments: nil)
    default:
      break
    }
  }
}

private final class AsbMacNotificationBridge: NSObject, UNUserNotificationCenterDelegate {
  private weak var channel: FlutterMethodChannel?

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    if Bundle.main.bundleIdentifier != nil {
      UNUserNotificationCenter.current().delegate = self
    }
  }

  func hasPermission(completion: @escaping (Bool) -> Void) {
    guard Bundle.main.bundleIdentifier != nil else {
      completion(false)
      return
    }
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let ok = settings.authorizationStatus == .authorized ||
        settings.authorizationStatus == .provisional
      completion(ok)
    }
  }

  func requestPermission(completion: @escaping (Bool) -> Void) {
    guard Bundle.main.bundleIdentifier != nil else {
      completion(false)
      return
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
      completion(granted)
    }
  }

  func showLocalNotification(title: String, body: String, link: String) {
    guard Bundle.main.bundleIdentifier != nil else { return }
    let content = UNMutableNotificationContent()
    content.title = title.isEmpty ? "نشر اسب" : title
    content.body = body
    content.sound = .default
    if !link.isEmpty {
      content.userInfo = ["link": link]
    }
    let request = UNNotificationRequest(
      identifier: "asbpub-\(UUID().uuidString)",
      content: content,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if #available(macOS 11.0, *) {
      completionHandler([.banner, .sound])
    } else {
      completionHandler([.alert, .sound])
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let link = response.notification.request.content.userInfo["link"] as? String ?? ""
    DispatchQueue.main.async { [weak self] in
      NSApp.activate(ignoringOtherApps: true)
      if !link.isEmpty {
        self?.channel?.invokeMethod("onNotificationTap", arguments: link)
      }
      completionHandler()
    }
  }
}

private final class AsbMacTrayController: NSObject {
  private weak var window: NSWindow?
  private weak var channel: FlutterMethodChannel?
  private var statusItem: NSStatusItem?
  private var notifToggleItem: NSMenuItem?
  private var notificationsEnabled: Bool = true
  private var keyObserver: NSObjectProtocol?

  init(window: NSWindow, channel: FlutterMethodChannel) {
    self.window = window
    self.channel = channel
    super.init()

    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let button = item.button {
      if let appIcon = NSApp.applicationIconImage.copy() as? NSImage {
        appIcon.size = NSSize(width: 18, height: 18)
        appIcon.isTemplate = false
        button.image = appIcon
        button.imagePosition = .imageLeading
      } else {
        button.title = "اسب"
      }
      button.toolTip = "نشر اسب"
    }

    let menu = NSMenu()
    let openItem = NSMenuItem(
      title: "باز کردن نشر اسب",
      action: #selector(openApp),
      keyEquivalent: ""
    )
    openItem.target = self
    menu.addItem(openItem)

    let toggleItem = NSMenuItem(
      title: "غیرفعال کردن اعلان‌ها",
      action: #selector(toggleNotifications),
      keyEquivalent: ""
    )
    toggleItem.target = self
    menu.addItem(toggleItem)
    self.notifToggleItem = toggleItem

    menu.addItem(NSMenuItem.separator())
    let quitItem = NSMenuItem(
      title: "خروج از نشر اسب",
      action: #selector(quitApp),
      keyEquivalent: "q"
    )
    quitItem.target = self
    menu.addItem(quitItem)
    item.menu = menu
    self.statusItem = item

    self.keyObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification,
      object: window,
      queue: .main
    ) { [weak self] _ in
      self?.updateBadgeCount(0)
      self?.channel?.invokeMethod("onWindowFocused", arguments: nil)
    }
  }

  deinit {
    if let observer = keyObserver {
      NotificationCenter.default.removeObserver(observer)
    }
    if let item = statusItem {
      NSStatusBar.system.removeStatusItem(item)
    }
  }

  func updateBadgeCount(_ count: Int) {
    let clamped = max(0, min(count, 99))
    NSApp.dockTile.badgeLabel = clamped > 0 ? "\(clamped)" : nil
    NSApp.dockTile.display()
    if let button = statusItem?.button {
      button.title = clamped > 0 ? " \(clamped > 9 ? "9+" : "\(clamped)")" : ""
      button.toolTip = clamped > 0 ? "نشر اسب — \(clamped) اعلان تازه" : "نشر اسب"
    }
  }

  @objc private func openApp() {
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    updateBadgeCount(0)
    channel?.invokeMethod("onWindowFocused", arguments: nil)
  }

  func setNotificationsEnabled(_ enabled: Bool) {
    notificationsEnabled = enabled
    notifToggleItem?.title = enabled
        ? "غیرفعال کردن اعلان‌ها"
        : "فعال کردن اعلان‌ها"
  }

  @objc private func toggleNotifications() {
    setNotificationsEnabled(!notificationsEnabled)
    channel?.invokeMethod("onToggleNotifications", arguments: nil)
  }

  @objc private func quitApp() {
    NSApp.terminate(nil)
  }
}

private let kAsbTrustedLandingHosts: Set<String> = [
  "www.asbpub.org",
  "asbpub.org",
  "www.asbpub.ir",
  "asbpub.ir",
]

private func asbIsTrustedLandingURL(_ url: URL?) -> Bool {
  guard let url = url,
        let scheme = url.scheme?.lowercased(),
        let host = url.host?.lowercased() else {
    return false
  }
  return scheme == "https" && kAsbTrustedLandingHosts.contains(host)
}

private class AsbMacLandingScriptProxy: NSObject, WKScriptMessageHandler {
  weak var owner: AsbMacLandingWebView?

  init(owner: AsbMacLandingWebView? = nil) {
    self.owner = owner
    super.init()
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    owner?.handleScriptMessage(message)
  }
}

private class AsbMacLandingWebViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
    return AsbMacLandingWebView(viewId: viewId, arguments: args, messenger: messenger)
  }
}

private class AsbMacLandingWebView: NSView, WKNavigationDelegate {
  private let channel: FlutterMethodChannel
  private let webView: WKWebView
  private let scriptProxy: AsbMacLandingScriptProxy
  private var lastLoadedUrl: String?

  init(viewId: Int64, arguments args: Any?, messenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(
      name: "ir.asbpub.app/landing_webview_\(viewId)",
      binaryMessenger: messenger
    )
    let config = WKWebViewConfiguration()
    let ucc = WKUserContentController()
    config.userContentController = ucc
    self.webView = WKWebView(frame: .zero, configuration: config)
    self.scriptProxy = AsbMacLandingScriptProxy(owner: nil)

    super.init(frame: .zero)
    self.scriptProxy.owner = self
    ucc.add(self.scriptProxy, name: "AsbAppBridge")

    let params = args as? [String: Any]
    let isDark = params?["dark"] as? Bool ?? false
    let initialUrl = (params?["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    wantsLayer = true
    applySurfaceColor(isDark: isDark)

    webView.navigationDelegate = self
    webView.translatesAutoresizingMaskIntoConstraints = false
    webView.setValue(false, forKey: "drawsBackground")
    addSubview(webView)
    NSLayoutConstraint.activate([
      webView.topAnchor.constraint(equalTo: topAnchor),
      webView.bottomAnchor.constraint(equalTo: bottomAnchor),
      webView.leadingAnchor.constraint(equalTo: leadingAnchor),
      webView.trailingAnchor.constraint(equalTo: trailingAnchor),
    ])

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      let callArgs = call.arguments as? [String: Any]
      switch call.method {
      case "loadUrl":
        let raw = (callArgs?["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let url = URL(string: raw), asbIsTrustedLandingURL(url) {
          self.lastLoadedUrl = raw
          self.webView.load(URLRequest(url: url))
          result(true)
        } else {
          result(FlutterError(code: "UNTRUSTED_URL", message: "Untrusted landing URL", details: nil))
        }
      case "setTheme":
        let dark = callArgs?["dark"] as? Bool ?? false
        self.applySurfaceColor(isDark: dark)
        self.webView.evaluateJavaScript(
          "window.asbSetEmbedTheme && window.asbSetEmbedTheme(\(dark ? "true" : "false"));",
          completionHandler: nil
        )
        result(true)
      case "reload":
        if let raw = self.lastLoadedUrl, let url = URL(string: raw) {
          self.webView.load(URLRequest(url: url))
        } else {
          self.webView.reload()
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    if let url = URL(string: initialUrl), asbIsTrustedLandingURL(url) {
      lastLoadedUrl = initialUrl
      webView.load(URLRequest(url: url))
    } else {
      DispatchQueue.main.async { [weak self] in
        self?.channel.invokeMethod("onLoadError", arguments: "Untrusted landing URL")
      }
    }
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  deinit {
    channel.setMethodCallHandler(nil)
    webView.configuration.userContentController.removeScriptMessageHandler(forName: "AsbAppBridge")
    webView.navigationDelegate = nil
    webView.stopLoading()
  }

  private func applySurfaceColor(isDark: Bool) {
    let color = isDark
      ? NSColor(calibratedRed: 0.071, green: 0.071, blue: 0.071, alpha: 1.0)
      : NSColor(calibratedRed: 0.953, green: 0.937, blue: 0.890, alpha: 1.0)
    layer?.backgroundColor = color.cgColor
  }

  fileprivate func handleScriptMessage(_ message: WKScriptMessage) {
    guard message.name == "AsbAppBridge" else { return }
    let payload: String?
    if let s = message.body as? String {
      payload = s
    } else if let obj = message.body as? [String: Any],
              let data = try? JSONSerialization.data(withJSONObject: obj),
              let json = String(data: data, encoding: .utf8) {
      payload = json
    } else {
      payload = nil
    }
    guard let jsonString = payload, !jsonString.isEmpty else { return }
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onAction", arguments: jsonString)
    }
  }

  func webView(
    _ webView: WKWebView,
    decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard let url = navigationAction.request.url else {
      decisionHandler(.cancel)
      return
    }
    if asbIsTrustedLandingURL(url) {
      decisionHandler(.allow)
      return
    }
    let scheme = url.scheme?.lowercased() ?? ""
    if scheme == "https" || scheme == "http" {
      let dict: [String: String] = ["action": "open_url", "url": url.absoluteString]
      if let data = try? JSONSerialization.data(withJSONObject: dict),
         let json = String(data: data, encoding: .utf8) {
        DispatchQueue.main.async { [weak self] in
          self?.channel.invokeMethod("onAction", arguments: json)
        }
      }
    }
    decisionHandler(.cancel)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onLoaded", arguments: webView.url?.absoluteString)
    }
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod("onLoadError", arguments: error.localizedDescription)
    }
  }
}

private final class AsbMacVideoQuoteController: NSObject {
  private let channel: FlutterMethodChannel
  private let encoderQueue = DispatchQueue(label: "ir.asbpub.app.video_quote.encoder")
  private var audioPlayer: AVAudioPlayer?

  private var assetWriter: AVAssetWriter?
  private var videoInput: AVAssetWriterInput?
  private var audioInput: AVAssetWriterInput?
  private var pixelAdaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var outputPath: String?
  private var audioPath: String?
  private var frameWidth: Int = 720
  private var frameHeight: Int = 1280
  private var durationUs: Int64 = 0

  init(messenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(
      name: "ir.asbpub.app/video_quote",
      binaryMessenger: messenger
    )
    super.init()
    self.channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "audioPlay":
      let path = (args?["path"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let positionMs = max(0, args?["positionMs"] as? Int ?? 0)
      let loop = args?["loop"] as? Bool ?? true
      let volume = Float(max(0.0, min(1.0, args?["volume"] as? Double ?? 0.85)))
      guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
        result(FlutterError(code: "AUDIO_NOT_FOUND", message: "Audio file not found", details: nil))
        return
      }
      audioPlayer?.stop()
      do {
        let player = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
        player.numberOfLoops = loop ? -1 : 0
        player.volume = volume
        player.prepareToPlay()
        if positionMs > 0 && player.duration > 0 {
          player.currentTime = (Double(positionMs) / 1000.0).truncatingRemainder(dividingBy: player.duration)
        }
        player.play()
        audioPlayer = player
        result(nil)
      } catch {
        result(FlutterError(code: "AUDIO_PLAY_FAILED", message: error.localizedDescription, details: nil))
      }

    case "audioPause":
      audioPlayer?.pause()
      result(nil)

    case "audioStop":
      audioPlayer?.stop()
      audioPlayer = nil
      result(nil)

    case "encoderStart":
      let outPath = (args?["outputPath"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let w = args?["width"] as? Int ?? 720
      let h = args?["height"] as? Int ?? 1280
      let bitrate = max(500_000, args?["bitrate"] as? Int ?? 4_000_000)
      let durMs = max(500, Int64(args?["durationMs"] as? Int ?? 12_000))
      let aPath = (args?["audioPath"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !outPath.isEmpty else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing outputPath", details: nil))
        return
      }
      encoderQueue.async { [weak self] in
        guard let self = self else { return }
        self.cancelEncoderLocked()
        do {
          try self.startEncoderLocked(
            outputPath: outPath,
            width: w,
            height: h,
            bitrate: bitrate,
            durationUs: durMs * 1000,
            audioPath: (aPath?.isEmpty == false) ? aPath : nil
          )
          DispatchQueue.main.async { result(nil) }
        } catch {
          self.cancelEncoderLocked()
          DispatchQueue.main.async {
            result(FlutterError(code: "ENCODER_START_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }

    case "encoderAddFrame":
      guard let typed = args?["rgba"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "INVALID_FRAME", message: "Missing RGBA bytes", details: nil))
        return
      }
      let rgbaData = typed.data
      let ptsUs = Int64(args?["ptsUs"] as? Int ?? 0)
      encoderQueue.async { [weak self] in
        guard let self = self else { return }
        do {
          try self.addFrameLocked(rgbaData: rgbaData, ptsUs: ptsUs)
          DispatchQueue.main.async { result(nil) }
        } catch {
          self.cancelEncoderLocked()
          DispatchQueue.main.async {
            result(FlutterError(code: "ENCODER_FRAME_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }

    case "encoderFinish":
      encoderQueue.async { [weak self] in
        guard let self = self else { return }
        self.finishEncoderLocked { finishResult in
          DispatchQueue.main.async {
            switch finishResult {
            case .success(let path):
              result(path)
            case .failure(let err):
              result(FlutterError(code: "ENCODER_FINISH_FAILED", message: err.localizedDescription, details: nil))
            }
          }
        }
      }

    case "encoderCancel":
      encoderQueue.async { [weak self] in
        self?.cancelEncoderLocked()
        DispatchQueue.main.async { result(nil) }
      }

    case "saveVideoToGallery":
      result(false)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startEncoderLocked(
    outputPath: String,
    width: Int,
    height: Int,
    bitrate: Int,
    durationUs: Int64,
    audioPath: String?
  ) throws {
    let url = URL(fileURLWithPath: outputPath)
    try? FileManager.default.removeItem(at: url)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true

    let videoSettings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264MainAutoLevel,
      ],
    ]
    let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    vIn.expectsMediaDataInRealTime = false

    let pbAttrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: vIn,
      sourcePixelBufferAttributes: pbAttrs
    )
    if writer.canAdd(vIn) {
      writer.add(vIn)
    }

    var aIn: AVAssetWriterInput?
    if let aPath = audioPath, FileManager.default.fileExists(atPath: aPath) {
      let audioSettings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVNumberOfChannelsKey: 2,
        AVSampleRateKey: 44_100,
        AVEncoderBitRateKey: 96_000,
      ]
      let candidate = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
      candidate.expectsMediaDataInRealTime = false
      if writer.canAdd(candidate) {
        writer.add(candidate)
        aIn = candidate
      }
    }

    guard writer.startWriting() else {
      throw writer.error ?? NSError(domain: "AsbVideoQuote", code: -1)
    }
    writer.startSession(atSourceTime: .zero)

    self.assetWriter = writer
    self.videoInput = vIn
    self.audioInput = aIn
    self.pixelAdaptor = adaptor
    self.outputPath = outputPath
    self.audioPath = (aIn != nil) ? audioPath : nil
    self.frameWidth = width
    self.frameHeight = height
    self.durationUs = durationUs
  }

  private func addFrameLocked(rgbaData: Data, ptsUs: Int64) throws {
    guard let vIn = videoInput, let adaptor = pixelAdaptor, let pool = adaptor.pixelBufferPool else {
      throw NSError(domain: "AsbVideoQuote", code: -2, userInfo: [NSLocalizedDescriptionKey: "Encoder not ready"])
    }
    let expected = frameWidth * frameHeight * 4
    guard rgbaData.count >= expected else {
      throw NSError(domain: "AsbVideoQuote", code: -3, userInfo: [NSLocalizedDescriptionKey: "RGBA buffer too small"])
    }

    while !vIn.isReadyForMoreMediaData {
      Thread.sleep(forTimeInterval: 0.004)
    }

    var pixelBufferOut: CVPixelBuffer?
    let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBufferOut)
    guard status == kCVReturnSuccess, let pb = pixelBufferOut else {
      throw NSError(domain: "AsbVideoQuote", code: Int(status))
    }

    CVPixelBufferLockBaseAddress(pb, [])
    defer { CVPixelBufferUnlockBaseAddress(pb, []) }
    if let baseAddr = CVPixelBufferGetBaseAddress(pb) {
      let bytesPerRow = CVPixelBufferGetBytesPerRow(pb)
      let dst = baseAddr.assumingMemoryBound(to: UInt8.self)
      rgbaData.withUnsafeBytes { rawBuf in
        guard let src = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
        for y in 0..<frameHeight {
          let srcRow = src + (y * frameWidth * 4)
          let dstRow = dst + (y * bytesPerRow)
          for x in 0..<frameWidth {
            let o = x * 4
            dstRow[o + 0] = srcRow[o + 2]  // B
            dstRow[o + 1] = srcRow[o + 1]  // G
            dstRow[o + 2] = srcRow[o + 0]  // R
            dstRow[o + 3] = 255            // A
          }
        }
      }
    }

    let pts = CMTime(value: ptsUs, timescale: 1_000_000)
    if !adaptor.append(pb, withPresentationTime: pts) {
      throw assetWriter?.error ?? NSError(domain: "AsbVideoQuote", code: -4)
    }
  }

  private func appendLoopedAudioLocked(audioPath: String, audioInput: AVAssetWriterInput) {
    let sampleRate: Int64 = 44_100
    let channels = 2
    let bytesPerFrame = channels * 2
    let totalFrames = (durationUs * sampleRate) / 1_000_000
    let fadeInFrames = Int64(0.25 * Double(sampleRate))
    let fadeOutFrames = min(Int64(1.8 * Double(sampleRate)), totalFrames / 4)

    var asbd = AudioStreamBasicDescription(
      mSampleRate: Float64(sampleRate),
      mFormatID: kAudioFormatLinearPCM,
      mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
      mBytesPerPacket: UInt32(bytesPerFrame),
      mFramesPerPacket: 1,
      mBytesPerFrame: UInt32(bytesPerFrame),
      mChannelsPerFrame: UInt32(channels),
      mBitsPerChannel: 16,
      mReserved: 0
    )
    var formatDesc: CMAudioFormatDescription?
    CMAudioFormatDescriptionCreate(
      allocator: kCFAllocatorDefault,
      asbd: &asbd,
      layoutSize: 0,
      layout: nil,
      magicCookieSize: 0,
      magicCookie: nil,
      extensions: nil,
      formatDescriptionOut: &formatDesc
    )
    guard let fmtDesc = formatDesc else { return }

    let asset = AVURLAsset(url: URL(fileURLWithPath: audioPath))
    guard let track = asset.tracks(withMediaType: .audio).first else { return }

    let readerSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsNonInterleaved: false,
      AVSampleRateKey: sampleRate,
      AVNumberOfChannelsKey: channels,
    ]

    var writtenFrames: Int64 = 0
    var loops = 0
    while writtenFrames < totalFrames && loops < 30 {
      loops += 1
      guard let reader = try? AVAssetReader(asset: asset) else { break }
      let output = AVAssetReaderTrackOutput(track: track, outputSettings: readerSettings)
      guard reader.canAdd(output) else { break }
      reader.add(output)
      guard reader.startReading() else { break }

      while writtenFrames < totalFrames, let sbuf = output.copyNextSampleBuffer() {
        guard let block = CMSampleBufferGetDataBuffer(sbuf) else { continue }
        var totalLen = 0
        var dataPtr: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(
          block,
          atOffset: 0,
          lengthAtOffsetOut: nil,
          totalLengthOut: &totalLen,
          dataPointerOut: &dataPtr
        )
        guard status == kCMBlockBufferNoErr, let ptr = dataPtr, totalLen >= bytesPerFrame else {
          continue
        }

        let availFrames = Int64(totalLen / bytesPerFrame)
        let takeFrames = min(availFrames, totalFrames - writtenFrames)
        let outBytes = Int(takeFrames) * bytesPerFrame
        var pcmOut = Data(count: outBytes)
        pcmOut.withUnsafeMutableBytes { outRaw in
          let src16 = UnsafeRawPointer(ptr).bindMemory(to: Int16.self, capacity: Int(takeFrames) * channels)
          let dst16 = outRaw.bindMemory(to: Int16.self).baseAddress!
          for f in 0..<takeFrames {
            let gpos = writtenFrames + f
            var gain = 0.92
            if fadeInFrames > 0 && gpos < fadeInFrames {
              gain *= Double(gpos) / Double(fadeInFrames)
            }
            let rem = totalFrames - gpos
            if fadeOutFrames > 0 && rem < fadeOutFrames {
              gain *= max(0.0, Double(rem) / Double(fadeOutFrames))
            }
            for c in 0..<channels {
              let idx = Int(f) * channels + c
              let val = Int(round(Double(src16[idx]) * gain))
              dst16[idx] = Int16(max(-32768, min(32767, val)))
            }
          }
        }

        while !audioInput.isReadyForMoreMediaData {
          Thread.sleep(forTimeInterval: 0.004)
        }

        var outBlock: CMBlockBuffer?
        let blkStatus = CMBlockBufferCreateWithMemoryBlock(
          allocator: kCFAllocatorDefault,
          memoryBlock: nil,
          blockLength: outBytes,
          blockAllocator: kCFAllocatorDefault,
          customBlockSource: nil,
          offsetToData: 0,
          dataLength: outBytes,
          flags: 0,
          blockBufferOut: &outBlock
        )
        guard blkStatus == kCMBlockBufferNoErr, let finalBlock = outBlock else { continue }
        pcmOut.withUnsafeBytes { raw in
          if let base = raw.baseAddress {
            CMBlockBufferReplaceDataBytes(
              withSourceBytes: base,
              blockBuffer: finalBlock,
              offsetIntoDestination: 0,
              dataLength: outBytes
            )
          }
        }

        var timing = CMSampleTimingInfo(
          duration: CMTime(value: 1, timescale: CMTimeScale(sampleRate)),
          presentationTimeStamp: CMTime(value: writtenFrames, timescale: CMTimeScale(sampleRate)),
          decodeTimeStamp: .invalid
        )
        var outSample: CMSampleBuffer?
        let sbStatus = CMSampleBufferCreate(
          allocator: kCFAllocatorDefault,
          dataBuffer: finalBlock,
          dataReady: true,
          makeDataReadyCallback: nil,
          refcon: nil,
          formatDescription: fmtDesc,
          sampleCount: Int(takeFrames),
          sampleTimingEntryCount: 1,
          sampleTimingArray: &timing,
          sampleSizeEntryCount: 0,
          sampleSizeArray: nil,
          sampleBufferOut: &outSample
        )
        if sbStatus == noErr, let finalSample = outSample {
          audioInput.append(finalSample)
        }
        writtenFrames += takeFrames
      }
      reader.cancelReading()
    }
  }

  private func finishEncoderLocked(completion: @escaping (Result<String, Error>) -> Void) {
    guard let writer = assetWriter, let outPath = outputPath else {
      completion(.failure(NSError(domain: "AsbVideoQuote", code: -5, userInfo: [NSLocalizedDescriptionKey: "No active encoder"])))
      return
    }
    videoInput?.markAsFinished()
    if let aPath = audioPath, let aIn = audioInput {
      appendLoopedAudioLocked(audioPath: aPath, audioInput: aIn)
      aIn.markAsFinished()
    }
    writer.finishWriting { [weak self] in
      let err = writer.error
      let status = writer.status
      self?.assetWriter = nil
      self?.videoInput = nil
      self?.audioInput = nil
      self?.pixelAdaptor = nil
      self?.outputPath = nil
      self?.audioPath = nil
      if status == .completed {
        completion(.success(outPath))
      } else {
        try? FileManager.default.removeItem(atPath: outPath)
        completion(.failure(err ?? NSError(domain: "AsbVideoQuote", code: -6)))
      }
    }
  }

  private func cancelEncoderLocked() {
    assetWriter?.cancelWriting()
    if let outPath = outputPath {
      try? FileManager.default.removeItem(atPath: outPath)
    }
    assetWriter = nil
    videoInput = nil
    audioInput = nil
    pixelAdaptor = nil
    outputPath = nil
    audioPath = nil
  }
}
