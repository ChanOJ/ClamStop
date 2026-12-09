import SleepStewardShared
import Foundation
import os
import UserNotifications

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "keychain")

/// Warns once, before the first dialog macOS shows asking Sleep Steward for the keychain (the passphrase
/// of an encrypted disk read at wake, DiskArbitration while unmounting one, the screen lock). Posted
/// when such a setting is turned on, not at the lock itself (the Mac sleeps at once). In that dialog, "Always Allow" is the answer that makes macOS never ask again (a plain "Allow" asks twice
/// at every wake).
enum KeychainWarning {
    private static let notificationID = "keychain-warning"

    /// Posts the warning unless it was shown before. No-op outside an app bundle (development runs).
    static func warnIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: DefaultsKey.keychainWarningShown), Bundle.main.bundleIdentifier != nil else { return }
        defaults.set(true, forKey: DefaultsKey.keychainWarningShown)
        let content = UNMutableNotificationContent()
        content.title = String(localized: "macOS will ask for your keychain")
        content.body = String(localized: "Sleep Steward needs to read a saved password from your keychain. In the dialog, click \"Always Allow\" so macOS never asks again.")
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)) { error in
            if let error { logger.error("keychain warning not posted: \(error.localizedDescription, privacy: .public)") }
        }
        logger.info("keychain warning posted")
    }
}
