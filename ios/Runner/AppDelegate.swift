import AppTrackingTransparency
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var attChannel: FlutterMethodChannel?
  private var attObserver: NSObjectProtocol?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.scannify/att",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "requestTrackingAuthorization":
        self?.handleRequestTrackingAuthorization(result: result)
      case "getTrackingAuthorizationStatus":
        self?.handleGetTrackingAuthorizationStatus(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    attChannel = channel
  }

  private func handleGetTrackingAuthorizationStatus(result: @escaping FlutterResult) {
    if #available(iOS 14, *) {
      result(Int(ATTrackingManager.trackingAuthorizationStatus.rawValue))
    } else {
      result(3)
    }
  }

  private func handleRequestTrackingAuthorization(result: @escaping FlutterResult) {
    guard #available(iOS 14, *) else {
      result(3)
      return
    }

    let currentStatus = ATTrackingManager.trackingAuthorizationStatus
    if currentStatus != .notDetermined {
      result(Int(currentStatus.rawValue))
      return
    }

    let triggerRequest: () -> Void = {
      let statusNow = ATTrackingManager.trackingAuthorizationStatus
      guard statusNow == .notDetermined else {
        result(Int(statusNow.rawValue))
        return
      }
      ATTrackingManager.requestTrackingAuthorization { status in
        DispatchQueue.main.async {
          result(Int(status.rawValue))
        }
      }
    }

    // On iOS 15+, ATTrackingManager.requestTrackingAuthorization is ignored unless
    // the app is in the foreground active state.
    DispatchQueue.main.async { [weak self] in
      if UIApplication.shared.applicationState == .active {
        triggerRequest()
        return
      }

      if let existingObserver = self?.attObserver {
        NotificationCenter.default.removeObserver(existingObserver)
        self?.attObserver = nil
      }

      self?.attObserver = NotificationCenter.default.addObserver(
        forName: UIApplication.didBecomeActiveNotification,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        if let observer = self?.attObserver {
          NotificationCenter.default.removeObserver(observer)
          self?.attObserver = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
          triggerRequest()
        }
      }
    }
  }
}
