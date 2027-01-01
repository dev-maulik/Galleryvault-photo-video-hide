import Flutter
import LocalAuthentication
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var privacyProtectionEnabled = true
  private var privacyShieldView: UIVisualEffectView?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationWillResignActive(_ application: UIApplication) {
    super.applicationWillResignActive(application)
    if privacyProtectionEnabled {
      showPrivacyShield()
    }
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    hidePrivacyShield()
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HiddenBoxNativePlugin") {
      let channel = FlutterMethodChannel(
        name: "com.hiddenbox.galleryvault/native",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "setSecureFlag":
          let enabled = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? true
          self?.privacyProtectionEnabled = enabled
          result(true)
        case "isDeviceSecure":
          let context = LAContext()
          var err: NSError?
          let secure = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err)
          result(secure)
        case "setWallpaper":
          result(false)
        case "setAppIcon":
          let aliasName = (call.arguments as? [String: Any])?["aliasName"] as? String ?? "DefaultAlias"
          DispatchQueue.main.async {
            guard UIApplication.shared.supportsAlternateIcons else {
              result(false)
              return
            }
            let target: String? = (aliasName == "DefaultAlias") ? nil : aliasName
            UIApplication.shared.setAlternateIconName(target) { error in
              result(error == nil)
            }
          }
        case "getActiveAppIcon":
          DispatchQueue.main.async {
            result(UIApplication.shared.alternateIconName ?? "DefaultAlias")
          }
        case "requestNotificationPermission":
          UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .badge, .sound]
          ) { granted, _ in
            DispatchQueue.main.async {
              result(granted)
            }
          }
        case "scheduleDailyNotifications":
          self?.scheduleDailyNotifications()
          result(true)
        case "cancelDailyNotifications":
          UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["hiddenbox_daily_morning", "hiddenbox_daily_evening"]
          )
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private func scheduleDailyNotifications() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(
      withIdentifiers: ["hiddenbox_daily_morning", "hiddenbox_daily_evening"]
    )

    let morningContent = UNMutableNotificationContent()
    morningContent.title = "Protect Your Private Moments"
    morningContent.body = "Keep sensitive photos, videos, and documents locked safely in HiddenBox."
    morningContent.sound = .default
    var morningDate = DateComponents()
    morningDate.hour = 10
    morningDate.minute = 0
    center.add(UNNotificationRequest(
      identifier: "hiddenbox_daily_morning",
      content: morningContent,
      trigger: UNCalendarNotificationTrigger(dateMatching: morningDate, repeats: true)
    ))

    let eveningContent = UNMutableNotificationContent()
    eveningContent.title = "Daily Vault Check"
    eveningContent.body = "Organize your gallery and hide private media with AES-256 encryption."
    eveningContent.sound = .default
    var eveningDate = DateComponents()
    eveningDate.hour = 20
    eveningDate.minute = 0
    center.add(UNNotificationRequest(
      identifier: "hiddenbox_daily_evening",
      content: eveningContent,
      trigger: UNCalendarNotificationTrigger(dateMatching: eveningDate, repeats: true)
    ))
  }

  private func showPrivacyShield() {
    guard privacyShieldView == nil,
          let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first,
          let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first else {
      return
    }
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    blur.frame = window.bounds
    blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(blur)
    privacyShieldView = blur
  }

  private func hidePrivacyShield() {
    privacyShieldView?.removeFromSuperview()
    privacyShieldView = nil
  }
}
