// "Sleep report" (spec B5): after a long sleep, how long it lasted and what it cost the battery,
// from the sleep journal. Pure logic and words: the app posts the notification.

import SleepStewardShared
import Foundation

public struct SleepReport: Equatable, Sendable {
    public var start: Date
    public var end: Date
    public var batteryBefore: Int?
    public var batteryAfter: Int?
    /// On power adapter when the Mac went to sleep and when it woke.
    public var onPowerAdapter: Bool
    public var hibernated: Bool
    /// A portable Mac has a battery and a lid; a desktop's report says neither.
    public var portable: Bool

    /// Shorter sleeps are not reported.
    public static let minimumSleep: TimeInterval = 4 * 3600
    /// A wake older than this is not news any more.
    public static let maximumAge: TimeInterval = 3600

    public init(start: Date, end: Date, batteryBefore: Int?, batteryAfter: Int?, onPowerAdapter: Bool,
                hibernated: Bool, portable: Bool = true) {
        self.start = start
        self.end = end
        self.batteryBefore = batteryBefore
        self.batteryAfter = batteryAfter
        self.onPowerAdapter = onPowerAdapter
        self.hibernated = hibernated
        self.portable = portable
    }

    /// The newest long sleep that ended recently and after `lastReported` (the end of the sleep
    /// reported last).
    /// - Parameter waitForPowerLog: nil while the service has not read `pmset -g log` for the wake
    ///   that ended it yet (`powerLogRead`): the sleep still has the time it was asked for, which
    ///   can be 15 s or more before macOS slept ("3 min asleep" against "asleep 2m" in the journal,
    ///   Mac mini, 2.0.1-rc.1).
    public static func latest(events: [SleepEvent], now: Date, lastReported: Date?,
                              minimumSleep: TimeInterval = Self.minimumSleep,
                              portable: Bool = true, waitForPowerLog: Bool = false) -> SleepReport? {
        for session in SleepLog.sessions(from: events) {
            guard let end = session.end, end.timeIntervalSince(session.start) >= minimumSleep,
                  now.timeIntervalSince(end) < maximumAge else { continue }
            // The journal keeps whole seconds.
            if let lastReported, end.timeIntervalSince(lastReported) < 1 { return nil }
            if waitForPowerLog, !powerLogRead(end: end, in: events) { return nil }
            let asleep = events.first { $0.date == session.start && $0.kind == .sleep }
            let awake = events.first { $0.date == end && ($0.kind == .wake || $0.kind == .lidOpened) }
            return SleepReport(start: session.start, end: end, batteryBefore: asleep?.batteryPercent,
                               batteryAfter: awake?.batteryPercent,
                               onPowerAdapter: asleep?.onPowerAdapter == true && awake?.onPowerAdapter == true,
                               hibernated: session.hibernated, portable: portable)
        }
        return nil
    }

    /// The service read the power log for the wake at `end` (`PowerLogAnnotation` gives it its
    /// dark wakes, about 15 s after the wake), so the sleep before it has the time macOS gave.
    /// A sleep ended by the lid with no wake journaled has nothing to wait for.
    static func powerLogRead(end: Date, in events: [SleepEvent]) -> Bool {
        guard let wake = events.first(where: {
            $0.kind == .wake && $0.date >= end.addingTimeInterval(-1) && $0.date.timeIntervalSince(end) < SleepLog.sameWakeDelay
        }) else { return true }
        return wake.darkWakes != nil
    }

    public static var title: String { String(localized: "While your Mac slept") }

    /// "23:12-07:31", in the person's time format.
    public var timeRange: String {
        start.formatted(date: .omitted, time: .shortened) + "-" + end.formatted(date: .omitted, time: .shortened)
    }

    /// "8 h 19 min asleep · 23:12-07:31 · battery 80 % → 78 % (-2 %) · hibernated". A desktop Mac has no battery:
    /// neither the adapter nor the battery is mentioned there.
    public var body: String {
        let minutes = Int(end.timeIntervalSince(start) / 60)
        let duration = minutes < 60 ? String(localized: "\(minutes) min")
            : minutes % 60 == 0 ? String(localized: "\(minutes / 60) h")
            : String(localized: "\(minutes / 60) h \(minutes % 60) min")
        var parts = [String(localized: "\(duration) asleep"), timeRange]
        if onPowerAdapter, portable {
            parts.append(batteryAfter.map { String(localized: "on power adapter, battery \($0) %") }
                ?? String(localized: "on power adapter"))
        } else if let before = batteryBefore, let after = batteryAfter {
            // No difference to name when the battery charged meanwhile.
            parts.append(after < before ? String(localized: "battery \(before) % → \(after) % (-\(before - after) %)")
                : String(localized: "battery \(before) % → \(after) %"))
        }
        if hibernated { parts.append(String(localized: "hibernated")) }
        return parts.joined(separator: " · ")
    }
}
