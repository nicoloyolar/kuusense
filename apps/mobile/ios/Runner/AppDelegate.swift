import Flutter
import UIKit
import UserNotifications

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PauseReminders") {
      PauseReminders.register(messenger: registrar.messenger())
    }
  }
}

/// Local notifications that ask the tutor to come back to the app while a
/// recording is paused in the background (Dart side:
/// lib/features/recording/pause_reminders.dart). Scheduled on the phone,
/// nothing goes over the network.
enum PauseReminders {
  static let channelName = "kuusense/pause_reminders"
  static let idPrefix = "kuusense.pause."
  static let maxNotices = 10

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let center = UNUserNotificationCenter.current()
      switch call.method {
      case "requestPermission":
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
      case "schedule":
        cancel(center)
        let notices = call.arguments as? [[String: Any]] ?? []
        for (i, notice) in notices.prefix(maxNotices).enumerated() {
          let content = UNMutableNotificationContent()
          content.title = notice["title"] as? String ?? ""
          content.body = notice["body"] as? String ?? ""
          content.sound = .default
          let seconds = (notice["afterSeconds"] as? NSNumber)?.doubleValue ?? 0
          // A time trigger needs at least one second.
          let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, seconds), repeats: false)
          center.add(
            UNNotificationRequest(
              identifier: "\(idPrefix)\(i)", content: content, trigger: trigger))
        }
        result(nil)
      case "cancel":
        cancel(center)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func cancel(_ center: UNUserNotificationCenter) {
    let ids = (0..<maxNotices).map { "\(idPrefix)\($0)" }
    center.removePendingNotificationRequests(withIdentifiers: ids)
    center.removeDeliveredNotifications(withIdentifiers: ids)
  }
}
