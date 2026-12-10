@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing


private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func event(_ seconds: TimeInterval, _ kind: SleepEvent.Kind, battery: Int = 80,
                   detail: String? = nil) -> SleepEvent {
    SleepEvent(date: t0 + seconds, kind: kind, batteryPercent: battery, detail: detail)
}

@Suite struct WakeReasonTests {
    /// Strings seen in `pmset -g log` on a MacBook Pro M5 Pro, macOS 27.2.
    @Test(arguments: [
        ("lid IOPortFeatureLDCM.measurement", WakeReason.lid),
        ("smc.sysState.Wake(0x70070000) lid SMC.OutboxNotEmpty RTP.multi-touch", .lid),
        ("MTP.DOCK.CHANNELS.AP0.IRQ nub-spmi-a1.0x0B RTP.keyboard", .keyboard),
        ("smc.sysState.Wake(0x70070000) SMC.OutboxNotEmpty RTP.multi-touch", .trackpad),
        ("smc.sysState.Wake(0x70070000) acdetach ATC0.PMGRCIOWakeup", .powerAdapter),
        ("smc.sysState.Wake(0x70070000) wifibt SMC.OutboxNotEmpty centauri-alpha E_RX_IP_PACKET ARPT", .network),
        ("NUB.SPMI0Sw3IRQ nub-spmi0.0x02 rtc", .scheduled),
        ("something.new", .other),
    ])
    func categories(reason: String, expected: WakeReason) {
        #expect(WakeReason(reason: reason) == expected)
    }

    @Test func userActivityFromTheType() {
        #expect(WakeReason(reason: "something.new", type: "UserActivity Assertion") == .user)
    }
}

@Suite struct JournalTests {
    @Test func newestFirstByDay() {
        let days = SleepLog.journal(from: [event(0, .lidClosed), event(86_400, .lidOpened)], calendar: utc)
        #expect(days.count == 2)
        #expect(days.first?.entries.map(\.event.kind) == [.lidOpened])
    }

    @Test func theWakeAfterTheLidOpeningSumsUpTheSleep() throws {
        let events = [event(0, .sleep, battery: 80), event(60, .hibernate), event(3600, .lidOpened, battery: 77),
                      event(3601, .wake, battery: 77, detail: SleepLog.wakeLidOpen)]
        let entries = SleepLog.journal(from: events, calendar: utc).flatMap(\.entries)
        #expect(entries.map { $0.asleep != nil } == [true, false, false, false])
        let sleep = try #require(entries.first?.asleep)
        #expect(sleep.batteryUsed == 3)
        #expect(sleep.hibernated)
    }

    @Test func aLidOpeningAloneSumsUpTheSleep() {
        let events = [event(0, .sleep), event(3600, .lidOpened), event(9000, .sleep)]
        let entries = SleepLog.journal(from: events, calendar: utc).flatMap(\.entries)
        #expect(entries.map { $0.asleep != nil } == [false, true, false])
    }

    /// Hibernate Now on the Mac mini, 2026-12-09: the hibernation was journaled 16 s before the sleep.
    @Test func aHibernationShowsOnTheSleepItLedTo() throws {
        let events = [event(0, .hibernateRequested), event(6, .hibernate), event(7, .displaysOff),
                      event(7, .screenLocked), event(22, .sleep), event(166, .wake)]
        let entries = SleepLog.journal(from: events, calendar: utc).flatMap(\.entries)
        #expect(entries.map(\.event.kind) == [.wake, .sleep, .screenLocked, .displaysOff, .hibernateRequested])
        #expect(entries.map(\.hibernation) == [false, true, false, false, false])
        let asleep = try #require(entries.first?.asleep)
        #expect(asleep.hibernated)
    }

    /// Lid closed: sleep, the hibernation wake, then the hibernation.
    @Test func theHibernationAfterTheWakeForIt() {
        let events = [event(0, .sleep), event(3600, .wake, detail: SleepLog.wakeLidClosed),
                      event(3610, .hibernate), event(3625, .sleep), event(9000, .lidOpened)]
        let entries = SleepLog.journal(from: events, calendar: utc).flatMap(\.entries)
        #expect(entries.map(\.event.kind) == [.lidOpened, .sleep, .wake, .sleep])
        #expect(entries.map(\.hibernation) == [false, true, false, false])
    }

    /// No sleep followed (the daemon gave up, or the Mac woke first): the line stays.
    @Test func aHibernationWithoutItsSleepStays() {
        for events in [[event(0, .hibernate), event(300, .sleep)],
                       [event(0, .hibernate), event(5, .wake), event(10, .sleep)]] {
            let entries = SleepLog.journal(from: events, calendar: utc).flatMap(\.entries)
            #expect(entries.contains { $0.event.kind == .hibernate })
            #expect(entries.allSatisfy { !$0.hibernation })
        }
    }

    /// macOS hibernated on its own (standby): the wake says it resumed from disk.
    @Test func aWakeFromDiskMakesTheSessionHibernated() {
        var wake = event(36_000, .wake)
        wake.fromDisk = true
        let sessions = SleepLog.sessions(from: [event(0, .sleep), wake])
        #expect(sessions.first?.hibernated == true)
        #expect(SleepLog.sessions(from: [event(0, .sleep), event(36_000, .wake)]).first?.hibernated == false)
    }

    @Test func oldEntriesStillDecode() throws {
        let json = Data(#"[{"date":0,"kind":"wake","detail":"lid open"}]"#.utf8)
        let events = try JSONDecoder().decode([SleepEvent].self, from: json)
        #expect(events.first?.wakeReason == nil)
    }
}

@Suite struct JournalRecordingTests {
    private final class Log {
        var entries: [(kind: SleepEvent.Kind, detail: String?)] = []
        func details(_ kind: SleepEvent.Kind) -> [String?] { entries.filter { $0.kind == kind }.map(\.detail) }
    }

    private func setUp() -> (PowerController, FakeEffects, Log) {
        let effects = FakeEffects()
        let controller = PowerController(settings: SleepStewardSettings(keepAwakeForAgents: true), effects: effects,
                                         store: MemoryStore())
        controller.start()
        let log = Log()
        controller.record = { log.entries.append(($0, $1)) }
        return (controller, effects, log)
    }

    @Test func whyItStaysAwakeAndWhyItStops() {
        let (controller, effects, log) = setUp()
        controller.agentsChanged(working: true)
        effects.lidClosed = true
        controller.lidChanged(closed: true)
        controller.agentsChanged(working: false)
        #expect(log.details(.keptAwake) == [KeepAwakeReason.agents.rawValue])
        #expect(log.details(.keepAwakeEnded) == [KeepAwakeEnd.finished.rawValue])
    }

    @Test func lidOpeningIsRecordedOnceWhenTheWakeComesFirst() {
        let (controller, effects, log) = setUp()
        effects.lidClosed = true
        controller.lidChanged(closed: true)
        controller.systemWillSleep()
        effects.lidClosed = false
        controller.systemDidWake()
        controller.lidChanged(closed: false)
        #expect(log.entries.map(\.kind) == [.lidClosed, .sleep, .lidOpened, .wake])
    }
}

// MARK: Sleep log

@Suite struct SleepLogTests {
    @Test func sessionsWithBatteryAndHibernation() {
        let events = [
            SleepEvent(date: t0, kind: .lidClosed, batteryPercent: 80),
            SleepEvent(date: t0 + 1, kind: .sleep, batteryPercent: 80),
            SleepEvent(date: t0 + 3600, kind: .hibernate, batteryPercent: 79),
            SleepEvent(date: t0 + 7200, kind: .wake, batteryPercent: 78, detail: SleepLog.wakeLidOpen),
            SleepEvent(date: t0 + 7201, kind: .lidOpened, batteryPercent: 78),
            SleepEvent(date: t0 + 9000, kind: .sleep, batteryPercent: 70),
            SleepEvent(date: t0 + 9500, kind: .wake, batteryPercent: 70, detail: "lid closed"),
            SleepEvent(date: t0 + 9600, kind: .sleep, batteryPercent: 70),
        ]
        let sessions = SleepLog.sessions(from: events)
        #expect(sessions.count == 2)
        #expect(sessions[0].end == nil)  // newest first, still asleep
        #expect(sessions[0].wakes == 1)
        #expect(sessions[1].hibernated)
        #expect(sessions[1].batteryUsed == 2)
        #expect(sessions[1].end == t0 + 7200)
        #expect(sessions[1].wakes == 0)
    }

    @Test func retention() {
        let old = SleepEvent(date: t0, kind: .sleep)
        let events = SleepLog.appending(SleepEvent(date: t0 + SleepLog.retention + 1, kind: .wake), to: [old])
        #expect(events.map(\.kind) == [.wake])
    }

    @Test func capacity() {
        var events: [SleepEvent] = []
        for i in 0..<(SleepLog.capacity + 10) {
            events = SleepLog.appending(SleepEvent(date: t0 + Double(i), kind: .sleep), to: events)
        }
        #expect(events.count == SleepLog.capacity)
        #expect(events.first?.date == t0 + 10)
    }
}
