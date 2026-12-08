import AppKit
import Foundation
import UserNotifications
import SleepStewardAppCore
import SleepStewardShared
import os

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "notifications")

/// Notifications (spec H5): a "Stay awake" session ended, a safety guard let the Mac sleep,
/// the background service needs approval. The daemon runs as root and cannot post them: it keeps
/// recent `Notice`s in its status, and the app posts the ones it has not shown yet.
/// Users turn them off in System Settings > Notifications, like any app.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    /// Called when a notification is clicked.
    var onOpen: () -> Void = {}
    /// Called when the sleep report is clicked.
    var onOpenJournal: () -> Void = {}
    /// Called when any notification or one of its buttons is clicked, before the rest.
    var onClick: () -> Void = {}
    /// Called by "+30 min" on the reminder that a session ends.
    var onExtendSession: () -> Void = {}
    var onWaiveBatteryFloor: () -> Void = {}
    private nonisolated static let sleepReportID = "sleep-report"
    private nonisolated static let disksID = "disks-unmounted"
    private nonisolated static let sessionEndingID = "session-ending"
    private nonisolated static let extendActionID = "extend"
    private nonisolated static let batteryWarningID = "battery-warning"
    private nonisolated static let dontSleepActionID = "dont-sleep"
    /// The end of the session already reminded of.
    private var remindedEnd: Date?

    /// Only from a SleepSteward.app bundle: `current()` raises an exception outside one (`swift run`).
    private var center: UNUserNotificationCenter { .current() }
    private var available: Bool { Bundle.main.bundleIdentifier != nil }
    /// Date of the newest notice already handled; older ones are never shown again.
    private var lastNoticeDate: Date {
        get { UserDefaults.standard.object(forKey: DefaultsKey.lastNoticeDate) as? Date ?? .distantPast }
        set { UserDefaults.standard.set(newValue, forKey: DefaultsKey.lastNoticeDate) }
    }
    private var approvalNotified = false
    /// Notices older than this when the app first sees them are dropped (the app was not running).
    static let maxAge: TimeInterval = 12 * 3600

    func start() {
        guard available else { return }
        center.delegate = self
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: Self.sessionEndingID,
                actions: [UNNotificationAction(identifier: Self.extendActionID, title: String(localized: "+30 min"))],
                intentIdentifiers: []),
            UNNotificationCategory(
                identifier: Self.batteryWarningID,
                actions: [UNNotificationAction(identifier: Self.dontSleepActionID, title: String(localized: "Don't Sleep"))],
                intentIdentifiers: []),
        ])
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error { logger.error("notifications: \(error.localizedDescription, privacy: .public)") }
            logger.info("notifications allowed: \(granted)")
        }
    }

    /// New status from the daemon: post the notices not shown yet.
    func process(_ status: DaemonStatus) {
        remindOfSessionEnd(status.session)
        let last = lastNoticeDate
        let now = Date()
        let fresh = (status.notices ?? []).filter { $0.date > last && now.timeIntervalSince($0.date) < Self.maxAge }
        guard let newest = status.notices?.map(\.date).max(), newest > last else { return }
        lastNoticeDate = newest
        for notice in fresh {
            if notice.kind == .batteryWarning {
                // One at a time, under a fixed identifier the click handler recognizes.
                post(id: Self.batteryWarningID, title: Self.title(notice), body: Self.body(notice),
                     category: Self.batteryWarningID)
            } else {
                post(id: notice.id.uuidString, title: Self.title(notice), body: Self.body(notice))
            }
        }
    }

    /// A few minutes before a "Stay awake" session ends (spec C4), with a "+30 min" button. The
    /// reminder goes once the session is over or its end has moved.
    private func remindOfSessionEnd(_ session: StayAwakeSession?) {
        if let reminded = remindedEnd, session?.until.map({ abs($0.timeIntervalSince(reminded)) >= 1 }) ?? true {
            remindedEnd = nil
            if available { center.removeDeliveredNotifications(withIdentifiers: [Self.sessionEndingID]) }
        }
        guard let session, let until = session.until,
              SessionEnd.reminderIsDue(session, now: Date(), reminded: remindedEnd) else { return }
        remindedEnd = until
        let time = until.formatted(date: .omitted, time: .shortened)
        post(id: Self.sessionEndingID, title: String(localized: "Stay Awake ends at \(time)"),
             body: String(localized: "After that, your Mac can sleep again."), category: Self.sessionEndingID)
    }

    /// The service is waiting for approval: say so once per launch.
    func serviceNeedsApproval() {
        guard !approvalNotified else { return }
        approvalNotified = true
        postApproval(id: Self.approvalID)
    }

    /// The switch is still off a while later: the same notification again, as a new one so that
    /// macOS shows it.
    func serviceStillNeedsApproval() {
        guard available else { return }
        center.removeDeliveredNotifications(withIdentifiers: [Self.approvalID])
        postApproval(id: Self.reminderID)
    }

    private static let approvalID = "approval"
    private static let reminderID = "approval-reminder"

    private func postApproval(id: String) {
        post(id: id,
             title: String(localized: "Sleep Steward needs your approval"),
             body: String(localized: "Turn Sleep Steward on in System Settings > General > Login Items & Extensions, so that it can work."))
    }

    func serviceApproved() {
        approvalNotified = false
        guard available else { return }
        center.removeDeliveredNotifications(withIdentifiers: [Self.approvalID, Self.reminderID])
    }

    /// "Sleep report" (spec B5): the newest one replaces the one before.
    func sleepEnded(_ report: SleepReport) {
        post(id: Self.sleepReportID, title: SleepReport.title, body: report.body)
    }

    /// Disks unmounted before "Hibernate Now" that did not come back at wake.
    func disksLeftUnmounted(_ names: [String]) {
        post(id: Self.disksID, title: String(localized: "A disk was not mounted again"),
             body: String(localized: "Click to open Disk Utility and mount \(names.formatted(.list(type: .and))). For an encrypted disk, macOS may ask your login password."))
    }

    private func post(id: String, title: String, body: String, category: String? = nil) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let category {
            content.categoryIdentifier = category
            // A category has a button: these wait for an answer, the others only inform.
            content.sound = .default
        }
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { error in
            if let error { logger.error("notification not posted: \(error.localizedDescription, privacy: .public)") }
        }
        logger.info("notification: \(title, privacy: .public)")
    }

    static func title(_ notice: Notice) -> String {
        switch notice.kind {
        case .sessionEnded: String(localized: "Stay Awake ended")
        case .safetyStop: String(localized: "Your Mac went to sleep")
        case .batteryWarning: String(localized: "Your Mac will sleep soon (at \(notice.value ?? 0) % battery)")
        }
    }

    static func body(_ notice: Notice) -> String {
        let value = notice.value ?? 0
        if notice.kind == .batteryWarning {
            return String(localized: "The battery is close to \(value) %: Sleep Steward then lets your Mac sleep. Choose Don't Sleep to keep it awake until you plug in the power adapter.")
        }
        switch notice.reason {
        case .timeUp:
            return String(localized: "Your Mac can sleep again.")
        case .maxDuration:
            return String(localized: "It stayed awake with the lid closed for the longest time set in Safety (\(value) h).")
        case .heat:
            return String(localized: "It was getting too hot with the lid closed.")
        case .unplugged:
            return String(localized: "The power adapter was disconnected while the lid was closed.")
        case .batteryFloor:
            return String(localized: "The battery fell below \(value) %.")
        case .lowBattery:
            return String(localized: "The battery fell to \(value) %, so your Mac hibernated.")
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.identifier
        let action = response.actionIdentifier
        Task { @MainActor in
            logger.notice("notification clicked: \(id, privacy: .public), \(action, privacy: .public)")
            self.onClick()
            switch id {
            case Self.disksID:
                #if !APPSTORE
                // On the internal volume ("Macintosh HD"): given a volume as a document, Disk
                // Utility opens on it; without one it reopens on the disk selected last, often
                // the one that stayed unmounted.
                NSWorkspace.shared.open([DiskUtility.internalVolumeURL],
                                        withApplicationAt: DiskUtility.applicationURL,
                                        configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
                #endif
            case Self.sleepReportID:
                self.onOpenJournal()
            case Self.sessionEndingID:
                if action == Self.extendActionID { self.onExtendSession() }
            case Self.batteryWarningID:
                if action == Self.dontSleepActionID { self.onWaiveBatteryFloor() } else { self.onOpen() }
            default:
                self.onOpen()
            }
            completionHandler()
        }
    }
}
