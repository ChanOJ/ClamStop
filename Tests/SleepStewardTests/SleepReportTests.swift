import SleepStewardAppCore
import SleepStewardShared
import Foundation
import Testing

private let night = Date(timeIntervalSince1970: 1_000_000)
private let hour: TimeInterval = 3600

private func event(_ after: TimeInterval, _ kind: SleepEvent.Kind, _ battery: Int? = nil, adapter: Bool = false,
                   _ detail: String? = nil) -> SleepEvent {
    SleepEvent(date: night + after, kind: kind, batteryPercent: battery, onPowerAdapter: adapter, detail: detail)
}

private func nightOfSleep(_ length: TimeInterval = 8 * hour + 19 * 60, before: Int? = 80, after: Int? = 78,
                          adapter: Bool = false, hibernated: Bool = true) -> [SleepEvent] {
    [event(-10, .lidClosed, before, adapter: adapter), event(0, .sleep, before, adapter: adapter)]
        + (hibernated ? [event(hour, .hibernate, before, adapter: adapter)] : [])
        + [event(length, .lidOpened, after, adapter: adapter),
           event(length + 1, .wake, after, adapter: adapter, SleepLog.wakeLidOpen)]
}

private func report(_ events: [SleepEvent], at: TimeInterval = 8 * hour + 19 * 60 + 10, last: Date? = nil,
                    minimum: TimeInterval = SleepReport.minimumSleep, portable: Bool = true) -> SleepReport? {
    SleepReport.latest(events: events, now: night + at, lastReported: last, minimumSleep: minimum,
                       portable: portable)
}

@Suite struct SleepReportTests {
    /// The report waits until the service read `pmset -g log` for the wake: before that, the
    /// sleep has the time it was asked for, 15 s before macOS slept (Mac mini, 2.0.1-rc.1: "3 min
    /// asleep" while the journal said "asleep 2m").
    @Test func waitsForThePowerLogTimes() throws {
        var events = [event(-15, .sleepRequested), event(-15, .sleep, 80),
                      event(3 * 60 - 7, .wake, 80, SleepLog.wakeLidOpen)]
        func found(wait: Bool) -> SleepReport? {
            SleepReport.latest(events: events, now: night + 200, lastReported: nil, minimumSleep: 60,
                               portable: false, waitForPowerLog: wait)
        }
        #expect(found(wait: true) == nil)
        #expect(found(wait: false)?.body.hasPrefix("3 min asleep") == true)  // the last look reports anyway
        // The service read the log: the sleep moved to macOS's time, the wake has its dark wakes.
        events[1].date = night
        events[2].darkWakes = 0
        let read = try #require(found(wait: true))
        #expect(read.start == night)
        #expect(read.body.hasPrefix("2 min asleep"))
        // A sleep ended by the lid with no wake journaled has nothing to wait for.
        #expect(report(nightOfSleep().filter { $0.kind != .wake }) != nil)
        #expect(SleepReport.latest(events: nightOfSleep().filter { $0.kind != .wake }, now: night + 8 * hour + 19 * 60 + 10,
                                   lastReported: nil, waitForPowerLog: true) != nil)
    }

    @Test func afterANight() throws {
        let found = try #require(report(nightOfSleep()))
        #expect(found.start == night)
        #expect(found.hibernated)
        #expect(found.body == "8 h 19 min asleep · \(found.timeRange) · battery 80 % → 78 % (-2 %) · hibernated")
    }

    @Test func onceForEachSleep() throws {
        let first = try #require(report(nightOfSleep()))
        #expect(report(nightOfSleep(), last: first.end) == nil)
        #expect(report(nightOfSleep(), last: first.end - 0.4) == nil)
        #expect(report(nightOfSleep(), last: night - hour) != nil)
    }

    @Test func onlyLongAndRecentSleeps() {
        #expect(report(nightOfSleep(4 * hour - 60), at: 4 * hour) == nil)
        #expect(report(nightOfSleep(4 * hour), at: 4 * hour + 10) != nil)
        #expect(report(nightOfSleep(), at: 10 * hour) == nil)
        #expect(report(nightOfSleep(300), at: 310, minimum: 120) != nil)
    }

    @Test func stillAsleepOrEmpty() {
        #expect(report([event(0, .sleep, 80)]) == nil)
        #expect(report([]) == nil)
    }

    @Test func aShortNapAfterTheNightDoesNotHideIt() {
        let nap = 8 * hour + 19 * 60 + 600
        let events = nightOfSleep() + [event(nap, .sleep, 78), event(nap + 60, .wake, 78, SleepLog.wakeLidOpen)]
        #expect(report(events, at: nap + 70)?.start == night)
    }

    @Test func words() throws {
        let plugged = try #require(report(nightOfSleep(5 * hour, before: 80, after: 80, adapter: true,
                                                       hibernated: false), at: 5 * hour + 10))
        #expect(plugged.body == "5 h asleep · \(plugged.timeRange) · on power adapter, battery 80 %")
        let charged = try #require(report(nightOfSleep(5 * hour, before: 40, after: 90, hibernated: false),
                                          at: 5 * hour + 10))
        #expect(charged.body == "5 h asleep · \(charged.timeRange) · battery 40 % → 90 %")
        let unknown = try #require(report(nightOfSleep(5 * hour, before: nil, after: nil, hibernated: false),
                                          at: 5 * hour + 10))
        #expect(unknown.body == "5 h asleep · \(unknown.timeRange)")
    }

    @Test func onADesktopNeitherTheAdapterNorTheBatteryIsMentioned() throws {
        // A desktop Mac: always on power, and no battery to read a percentage from.
        let events = [event(0, .sleep, nil, adapter: true), event(8 * hour, .wake, nil, adapter: true,
                                                                  SleepLog.wakeLidOpen)]
        let desktop = try #require(report(events, at: 8 * hour + 10, portable: false))
        #expect(desktop.body == "8 h asleep · \(desktop.timeRange)")
        let portable = try #require(report(events, at: 8 * hour + 10, portable: true))
        #expect(portable.body == "8 h asleep · \(portable.timeRange) · on power adapter")
    }
}
