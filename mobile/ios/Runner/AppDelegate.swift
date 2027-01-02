import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GlassDock") {
      registrar.register(GlassDockFactory(messenger: registrar.messenger()), withId: "ortists/glass_dock")
    }
  }
}

// MARK: - Glass dock

/// Makes the app's bottom dock (Dart: `GlassDock` in lib/features/shell/app_shell.dart).
final class GlassDockFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    GlassDock(frame: frame, viewId: viewId, args: args as? [String: Any] ?? [:], messenger: messenger)
  }
}

/// The dock as Apple's own UITabBar, so iOS 26+ draws it in Liquid Glass
/// (older iOS gets the standard translucent bar). Flutter owns the tabs and
/// routing: it sends the icons as PNGs and the selected index, and this view
/// reports taps back.
final class GlassDock: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container: UIView
  private let tabBar = UITabBar()
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: [String: Any], messenger: FlutterBinaryMessenger) {
    container = UIView(frame: frame)
    channel = FlutterMethodChannel(name: "ortists/glass_dock_\(viewId)", binaryMessenger: messenger)
    super.init()

    container.backgroundColor = .clear
    container.clipsToBounds = false
    tabBar.delegate = self
    tabBar.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(tabBar)
    // Pinned to the bottom edge: UIKit lifts the items above the home indicator itself
    NSLayoutConstraint.activate([
      tabBar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      tabBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      tabBar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ])

    apply(args)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      if call.method == "update" {
        self.apply(call.arguments as? [String: Any] ?? [:])
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { container }

  private func apply(_ a: [String: Any]) {
    if let tabs = a["tabs"] as? [[String: Any]] {
      tabBar.setItems(
        tabs.enumerated().map { index, tab in
          let png = (tab["icon"] as? FlutterStandardTypedData)?.data
          let image = png.flatMap { UIImage(data: $0, scale: 3) }?.withRenderingMode(.alwaysTemplate)
          return UITabBarItem(title: tab["label"] as? String, image: image, tag: index)
        },
        animated: false
      )
    }
    if let tint = a["tint"] as? Int { tabBar.tintColor = UIColor(argb: tint) }
    if let unselected = a["unselected"] as? Int { tabBar.unselectedItemTintColor = UIColor(argb: unselected) }
    if let dark = a["dark"] as? Bool { container.overrideUserInterfaceStyle = dark ? .dark : .light }
    if let selected = a["selected"] as? Int, let items = tabBar.items, items.indices.contains(selected) {
      tabBar.selectedItem = items[selected]
    }
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    channel.invokeMethod("select", arguments: item.tag)
  }
}

private extension UIColor {
  convenience init(argb: Int) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255
    )
  }
}
