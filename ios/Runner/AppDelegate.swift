import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    OdotBackup.excludeAppData()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

/// Odot's replica and its key record are device-local. Keep them out of iCloud
/// and Finder/iTunes backups as well as out of Android backup: restoring them
/// onto a device that never unlocked the account is unsafe, and stale local
/// state must not survive a reinstall.
private enum OdotBackup {
  static func excludeAppData() {
    let manager = FileManager.default
    let directories = [
      manager.urls(for: .documentDirectory, in: .userDomainMask).first,
      manager.urls(for: .libraryDirectory, in: .userDomainMask).first,
      manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
    ].compactMap { $0 }

    for var directory in directories {
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? directory.setResourceValues(values)
    }
  }
}
