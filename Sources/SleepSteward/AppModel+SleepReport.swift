import CoreGraphics
import Foundation
import SleepStewardAppCore
import SleepStewardShared
import os

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "report")

/// "Sleep report" (spec B5): a notification after a long sleep, when the user asked for it.
extension AppModel {
    /// The Mac woke, its lid opened or the session was unlocked. The service needs a moment to
    /// record the end of the sleep and to read its times in `pmset -g log` (15 s after the wake,
    /// then every 15 s up to three times), so look again until it did; the last look reports
    /// anyway. A sleep is reported once, whichever event sees it first. Not while the screen is locked: macOS hides the text there ("Notification") and the
    /// banner is gone before the person sees it (Mac mini, 2026-12-08); the unlock reports it.
    func checkSleepReport() {
        guard UserDefaults.standard.bool(forKey: DefaultsKey.sleepReport) else { return }
        Task {
            let delays = [5, 15, 15, 30]
            for (index, delay) in delays.enumerated() {
                try? await Task.sleep(for: .seconds(delay))
                if Self.screenIsLocked { return }
                if await reportSleep(waitForPowerLog: index < delays.count - 1) { return }
            }
        }
    }

    private static var screenIsLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    private func reportSleep(waitForPowerLog: Bool) async -> Bool {
        guard serviceRunning, let events = try? await client.sleepLog() else { return false }
        let defaults = UserDefaults.standard
        // Development aid, to try it without sleeping for hours:
        // `defaults write io.github.chanoj.sleepsteward sleepReportMinimumMinutes -int 2`.
        let minutes = defaults.double(forKey: DefaultsKey.sleepReportMinimumMinutes)
        // No suspension from here to the date saved below: two checks cannot both report.
        guard let report = SleepReport.latest(
            events: events, now: Date(), lastReported: defaults.object(forKey: DefaultsKey.lastSleepReport) as? Date,
            minimumSleep: minutes > 0 ? minutes * 60 : SleepReport.minimumSleep,
            // A desktop Mac has no battery: its report says neither adapter nor battery.
            portable: Mac.hasLid,
            // ClamStop Lite cannot read the power log: its sleeps keep the time they were asked for.
            waitForPowerLog: waitForPowerLog && Edition.current.hasBackgroundService) else { return false }
        defaults.set(report.end, forKey: DefaultsKey.lastSleepReport)
        logger.notice("sleep report: \(report.body, privacy: .public)")
        onSleepReport(report)
        return true
    }
}
