@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

/// Lines as `pmset -g log` writes them (MacBook Pro M5 Pro, macOS 27.2, 2026-12-04).
private let powerLog = """
    Time stamp                Domain              \tMessage                                                                    \tDuration  \tDelay
    2026-12-04 12:20:00 +0100 Sleep               \tEntering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:80%) 600 secs
    2026-12-04 12:30:01 +0100 Wake                \tWake from Deep Idle [CDNVA] : due to RTP.keyboard/UserActivity Assertion Using BATT (Charge:80%) 60 secs
    2026-12-04 12:31:00 +0100 Sleep               \tEntering Sleep state due to 'Clamshell Sleep':TCPKeepAlive=active Using Batt (Charge:80%) 21 secs
    2026-12-04 12:32:28 +0100 DarkWake            \tDarkWake from Deep Idle [CDNP] : due to NUB.SPMI0Sw3IRQ nub-spmi0.0x02 rtc/SleepService Using BATT (Charge:80%) 2 secs
    2026-12-04 12:32:30 +0100 Assertions          \tPID 361(powerd) Created UserIsActive "Wake from somewhere" 00:00:00
    2026-12-04 12:37:48 +0100 DarkWake            \tDarkWake from Deep Idle [CDNP] : due to NUB.SPMI0Sw3IRQ nub-spmi0.0x02 rtc/Maintenance Using BATT (Charge:80%) 10 secs
    2026-12-04 15:42:57 +0100 Wake                \tWake from Hibernate [CDNVA] : due to lid IOPortFeatureLDCM.measurement/UserActivity Assertion Using BATT (Charge:76%)
    2026-12-04 15:42:57 +0100 WakeDetails         \tDriverReason:lid - DriverDetails:
    """

private func date(_ text: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
    return formatter.date(from: text)!
}

private func lines(_ log: String) -> [PowerLog.Line] { PowerLog.lines(log, from: .distantPast) }

/// Lines of the Intel Mac mini 2018, macOS 15.8.3 (2026-12-05, rc.4 test), shortened.
private let macMiniLog = """
    2026-12-05 21:22:40 +0100 Notification        \tDisplay is turned off
    2026-12-05 21:23:07 +0100 Sleep               \tEntering Sleep state due to 'Idle Sleep':TCPKeepAlive=active Using AC 28 secs
    2026-12-05 21:25:35 +0100 DarkWake            \tDarkWake from Standby [CDN] : due to EC.Bluetooth/Maintenance Using AC 7 secs
    2026-12-05 21:25:42 +0100 Wake                \tDarkWake to FullWake from Standby [CDNVA] : due to HID Activity Using AC
    2026-12-05 21:25:43 +0100 Notification        \tDisplay is turned on
    """

@Suite struct PowerLogTests {
    @Test func wakeFromMemory() {
        // Sleep Steward hears of the sleep a few seconds before macOS logs it.
        let wake = PowerLog.wake(after: date("2026-12-04 12:19:55 +0100"), in: lines(powerLog))
        #expect(wake == PowerLog.Wake(fromDisk: false, darkWakes: 0, cause: "RTP.keyboard/UserActivity Assertion"))
    }

    @Test func wakeFromDiskAfterDarkWakes() {
        let wake = PowerLog.wake(after: date("2026-12-04 12:30:58 +0100"), in: lines(powerLog))
        #expect(wake?.fromDisk == true)
        #expect(wake?.darkWakes == 2)
    }

    @Test func intelStandbyIsUnknown() {
        // The Mac mini 2018 logs "Standby" for a wake from memory and from disk alike.
        let log = "2026-12-04 08:00:00 +0100 Wake                \tWake from Standby [CDNVA] : due to EC.LidOpen/Lid Open"
        let wake = PowerLog.wake(after: date("2026-12-04 07:00:00 +0100"), in: lines(log))
        #expect(wake != nil)
        #expect(wake?.fromDisk == nil)
    }

    @Test func mouseClickDarkWakeThenFullWake() {
        let wake = PowerLog.wake(after: date("2026-12-05 21:22:51 +0100"), in: lines(macMiniLog))
        #expect(wake == PowerLog.Wake(fromDisk: nil, darkWakes: 1, cause: "HID Activity"))
        #expect(WakeReason(pmsetCause: "HID Activity") == .user)
    }

    @Test func wakeNotLoggedYet() {
        #expect(PowerLog.wake(after: date("2026-12-04 16:00:00 +0100"), in: lines(powerLog)) == nil)
        #expect(PowerLog.wake(after: Date(), in: []) == nil)
    }

    @Test func sleepDateAndCause() {
        // "Will sleep" when the screens turned off, the sleep 16 s later.
        let sleep = PowerLog.sleep(after: date("2026-12-05 21:22:51 +0100"), in: lines(macMiniLog))
        #expect(sleep == PowerLog.Sleep(date: date("2026-12-05 21:23:07 +0100"), cause: "Idle Sleep"))
    }

    @Test func sleepStewardSleepEntersDarkWakeFirst() {
        let log = """
            2026-12-05 21:06:40 +0100 Sleep               \tEntering DarkWake state due to 'Software Sleep pid=3312': Using AC
            2026-12-05 21:06:46 +0100 Sleep               \tEntering Sleep state due to 'Software Sleep pid=3312': Using AC
            """
        let sleep = PowerLog.sleep(after: date("2026-12-05 21:06:31 +0100"), in: lines(log))
        #expect(sleep == PowerLog.Sleep(date: date("2026-12-05 21:06:46 +0100"), cause: "Software Sleep pid=3312"))
    }

    @Test func screenLines() {
        let all = lines(macMiniLog)
        #expect(PowerLog.display(on: false, near: date("2026-12-05 21:22:51 +0100"), in: all) == date("2026-12-05 21:22:40 +0100"))
        #expect(PowerLog.display(on: true, near: date("2026-12-05 21:30:00 +0100"), in: all) == nil)
    }
}

@Suite struct CauseTests {
    /// Wake causes as `pmset -g log` writes them.
    @Test(arguments: [
        // Mac mini.
        ("EC.PowerButton/User", WakeReason.powerButton),
        ("smc.sysState.Wake(0x70070000) pwrbtn SMC.OutboxNotEmpty/UserActivity Assertion", .powerButton),
        ("EC.Bluetooth/UserActivity Assertion", .user),
        ("EC.Bluetooth/HID Activity", .user),
        ("EC.WoL/Network", .network),
        ("EC.RTC/Maintenance", .scheduled),
        ("EC.Bluetooth/Maintenance", .maintenance),
        ("EC.LidOpen/Lid Open", .lid),
        ("Notification", .other),
        // MacBook.
        ("lid IOPortFeatureLDCM.measurement/UserActivity Assertion", .lid),
        ("RTP.keyboard/UserActivity Assertion", .keyboard),
        ("NUB.SPMI0Sw3IRQ nub-spmi0.0x02 rtc/Maintenance", .scheduled),
    ])
    func wakeCauses(cause: String, expected: WakeReason) {
        #expect(WakeReason(pmsetCause: cause) == expected)
    }

    @Test func sleepCauses() {
        let paths: [Int32: String] = [176: "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow",
                                      500: "/Applications/Amphetamine.app/Contents/MacOS/Amphetamine"]
        func cause(_ text: String) -> (SleepCause, String?) {
            SleepCause.from(text, sleepStewardPIDs: [3312]) { paths[$0] }
        }
        #expect(cause("Software Sleep pid=176") == (.appleMenu, nil))
        #expect(cause("Software Sleep pid=3312") == (.sleepSteward, nil))
        #expect(cause("Software Sleep pid=500") == (.app, "Amphetamine"))
        #expect(cause("Software Sleep pid=9999") == (.other, nil))
        #expect(cause("Idle Sleep") == (.idle, nil))
        #expect(cause("Clamshell Sleep") == (.lid, nil))
        #expect(cause("Maintenance Sleep") == (.backToSleep, nil))
        #expect(cause("Sleep Service Back to Sleep") == (.backToSleep, nil))
    }
}

@Suite struct PowerLogAnnotationTests {
    @Test func datesSleepsAndScreensAndSorts() {
        var events = [
            SleepEvent(date: date("2026-12-05 21:22:39 +0100"), kind: .wake, detail: nil),
            SleepEvent(date: date("2026-12-05 21:22:51 +0100"), kind: .displaysOff),
            SleepEvent(date: date("2026-12-05 21:22:51 +0100").addingTimeInterval(0.2), kind: .sleep),
            SleepEvent(date: date("2026-12-05 21:22:55 +0100"), kind: .screenLocked),
            SleepEvent(date: date("2026-12-05 21:25:42 +0100"), kind: .wake, wakeReason: WakeReason.maintenance.rawValue),
            SleepEvent(date: date("2026-12-05 21:25:42 +0100").addingTimeInterval(0.5), kind: .displaysOn),
        ]
        events[0].darkWakes = 0  // already read
        let complete = PowerLogAnnotation.apply(to: &events, lines: lines(macMiniLog), since: .distantPast) {
            SleepCause.from($0, sleepStewardPIDs: []) { _ in nil }
        }
        #expect(complete)
        #expect(events.map(\.kind) == [.wake, .displaysOff, .screenLocked, .sleep, .wake, .displaysOn])
        #expect(events[1].date == date("2026-12-05 21:22:40 +0100"))
        #expect(events[3].date == date("2026-12-05 21:23:07 +0100"))
        #expect(events[3].sleepCause == SleepCause.idle.rawValue)
        #expect(events[4].wakeReason == WakeReason.user.rawValue)
        #expect(events[4].darkWakes == 1)
        // Seen half a second before the log's second: the log's time, as `pmset -g log` shows it.
        #expect(events[5].date == date("2026-12-05 21:25:43 +0100"))
    }

    @Test func aDateWithinTheLogsSecondStays() {
        let log = date("2026-12-05 21:25:43 +0100")
        #expect(PowerLogAnnotation.date(log.addingTimeInterval(0.7), log: log) == log.addingTimeInterval(0.7))
        #expect(PowerLogAnnotation.date(log.addingTimeInterval(-0.3), log: log) == log)
        #expect(PowerLogAnnotation.date(log.addingTimeInterval(1.2), log: log) == log)
    }

    @Test func powerButtonWakeGoesBeforeTheScreensAndTheUnlock() {
        // MacBook, power button: the screens turn on and the session unlocks before macOS tells
        // of the wake. A later "screens on" without a sleep stays after its wake.
        let base = date("2026-12-06 08:00:00 +0100")
        var events = [
            SleepEvent(date: base, kind: .sleep),
            SleepEvent(date: base + 3600, kind: .displaysOn),
            SleepEvent(date: base + 3602, kind: .screenUnlocked),
            SleepEvent(date: base + 3605, kind: .wake),
            SleepEvent(date: base + 3700, kind: .displaysOff),
            SleepEvent(date: base + 3710, kind: .displaysOn),
        ]
        events[3].darkWakes = 0
        events[0].sleepCause = SleepCause.idle.rawValue
        #expect(PowerLogAnnotation.apply(to: &events, lines: [], since: .distantPast) { _ in (.other, nil) })
        #expect(events.map(\.kind) == [.sleep, .wake, .displaysOn, .screenUnlocked, .displaysOff, .displaysOn])
        #expect(events[1].date < base + 3600)
    }

    @Test func readsBackToASleepNotReadYet() {
        // Mac mini, 2026-12-11: an idle sleep 11 hours before the wake kept its screen-off time
        // and no cause, as the read looked only 3 hours back.
        let now = date("2026-12-11 08:56:00 +0100")
        let sleep = date("2026-12-10 21:30:47 +0100")
        var events = [SleepEvent(date: sleep, kind: .sleep), SleepEvent(date: now - 15, kind: .wake)]
        #expect(PowerLogAnnotation.since(events, now: now) == sleep)
        let log = """
            2026-12-10 21:31:02 +0100 Sleep               \tEntering Sleep state due to 'Idle Sleep':TCPKeepAlive=active Using AC 41207 secs
            2026-12-11 08:55:48 +0100 Wake                \tWake from Standby [CDNVA] : due to EC.PowerButton/User Using AC
            """
        let since = PowerLogAnnotation.since(events, now: now)
        #expect(PowerLogAnnotation.apply(to: &events, lines: lines(log), since: since) {
            SleepCause.from($0, sleepStewardPIDs: []) { _ in nil }
        })
        #expect(events[0].date == date("2026-12-10 21:31:02 +0100"))
        #expect(events[0].sleepCause == SleepCause.idle.rawValue)
        // Once read, or too old, the last 3 hours only.
        #expect(PowerLogAnnotation.since(events, now: now) == now - 3 * 3600)
        events[0].sleepCause = nil
        #expect(PowerLogAnnotation.since(events, now: sleep + 73 * 3600) == sleep + 70 * 3600)
    }

    @Test func wakeNotInTheLogYet() {
        var events = [SleepEvent(date: date("2026-12-05 22:00:00 +0100"), kind: .sleep),
                      SleepEvent(date: date("2026-12-05 23:00:00 +0100"), kind: .wake)]
        #expect(!PowerLogAnnotation.apply(to: &events, lines: lines(macMiniLog), since: .distantPast) { _ in (.other, nil) })
    }
}

@Suite struct BootHistoryTests {
    private static let boot = Date(timeIntervalSince1970: 1_800_000_000)
    private static let now = Date(timeIntervalSince1970: 1_800_000_100)

    @Test(arguments: [
        // First run: nothing to journal.
        (boot, nil, nil, []),
        // Clean shutdown.
        (boot, boot - 86_400, boot - 3600, [BootHistory.Event(date: boot - 3600, kind: .shutdown),
                                            BootHistory.Event(date: boot, kind: .startup)]),
        // Unexpected shutdown.
        (boot, boot - 86_400, nil, [BootHistory.Event(date: boot, kind: .startup, detail: SleepLog.unexpected)]),
        // A stop from an earlier boot does not count.
        (boot, boot - 86_400, boot - 90_000, [BootHistory.Event(date: boot, kind: .startup, detail: SleepLog.unexpected)]),
        // Same boot, told to stop (update, uninstall then install again): nothing to say.
        (boot + 1, boot, boot + 50, []),
        // Same boot, ended without being told: launchd started it again after a crash.
        (boot, boot, nil, [BootHistory.Event(date: now, kind: .serviceRestarted)]),
    ] as [(Date, Date?, Date?, [BootHistory.Event])])
    func events(boot: Date, previousBoot: Date?, stoppedAt: Date?, expected: [BootHistory.Event]) {
        #expect(BootHistory.events(boot: boot, previousBoot: previousBoot, stoppedAt: stoppedAt, now: Self.now) == expected)
    }
}

@Suite struct VolumeJournalTests {
    typealias Volume = VolumeJournal.Volume

    @Test func knownVolumesAreQuiet() {
        var journal = VolumeJournal()
        journal.known("disk4s1", Volume(name: "Backup", mounted: true, encrypted: false))
        #expect(journal.seen("disk4s1", Volume(name: "Backup", mounted: true, encrypted: false)) == nil)
    }

    @Test func plugInMountEjectUnplug() {
        var journal = VolumeJournal()
        #expect(journal.seen("disk4s1", Volume(name: "Backup", mounted: false, encrypted: false)) == nil)
        #expect(journal.seen("disk4s1", Volume(name: "Backup", mounted: true, encrypted: false))?.kind == .diskMounted)
        #expect(journal.seen("disk4s1", Volume(name: "Backup", mounted: false, encrypted: false))
            == VolumeJournal.Event(kind: .diskUnmounted, name: "Backup", detail: nil))
        #expect(journal.gone("disk4s1") == nil)
    }

    @Test func encryptedVolumeLocks() {
        var journal = VolumeJournal()
        journal.known("disk5s1", Volume(name: "Vault", mounted: true, encrypted: true))
        #expect(journal.seen("disk5s1", Volume(name: "Vault", mounted: false, encrypted: true))?.detail == SleepLog.locked)
    }

    @Test func removedWhileMounted() {
        var journal = VolumeJournal()
        journal.known("disk4s1", Volume(name: "Backup", mounted: true, encrypted: false))
        #expect(journal.gone("disk4s1") == VolumeJournal.Event(kind: .diskRemoved, name: "Backup", detail: nil))
        #expect(journal.gone("disk4s1") == nil)
        // Back after a wake, already mounted.
        #expect(journal.seen("disk4s1", Volume(name: "Backup", mounted: true, encrypted: false))?.kind == .diskMounted)
    }
}

@Suite struct HibernateModeWatchTests {
    @Test func sleepStewardsOwnChangesAreQuiet() {
        var watch = HibernateModeWatch(known: 3)
        watch.setBySleepSteward(25)
        #expect(watch.observed(25) == nil)
        watch.setBySleepSteward(3)
        #expect(watch.observed(3) == nil)
        #expect(watch.observed(3) == nil)
    }

    @Test func otherChanges() {
        var watch = HibernateModeWatch(known: 3)
        #expect(watch.observed(0).map { [$0.0, $0.1] } == [3, 0])
        // Unknown at start: nothing to compare with.
        var fresh = HibernateModeWatch()
        #expect(fresh.observed(3) == nil)
        #expect(fresh.observed(25).map { [$0.0, $0.1] } == [3, 25])
    }

    @Test func aMissedOwnChangeIsForgotten() {
        var watch = HibernateModeWatch(known: 3)
        watch.setBySleepSteward(25)
        watch.setBySleepSteward(3)
        // macOS reported only the last one: the change to 25 after it is someone else's.
        #expect(watch.observed(3) == nil)
        #expect(watch.observed(25).map { [$0.0, $0.1] } == [3, 25])
    }
}

@Suite struct JournalNamesTests {
    @Test(arguments: [
        ("/Applications/VLC.app/Contents/MacOS/VLC", "VLC"),
        ("/Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper", "Claude"),
        ("/Users/someone/Applications/Transmission.app/Contents/MacOS/Transmission", "Transmission"),
    ])
    func appName(path: String, name: String) {
        #expect(ProcessNames.appName(path: path) == name)
    }

    @Test func notAnApp() {
        #expect(ProcessNames.appName(path: "/usr/libexec/powerd") == nil)
        #expect(ProcessNames.appName(path: "/System/Applications/Music.app/Contents/MacOS/Music") == nil)
        #expect(ProcessNames.appName(path: "/opt/homebrew/bin/caffeinate") == nil)
    }

    @Test func displayChanges() {
        #expect(DisplayChanges.events(from: [], to: []).isEmpty)
        #expect(DisplayChanges.events(from: ["DELL S2719DM"], to: ["DELL S2719DM"]).isEmpty)
        #expect(DisplayChanges.events(from: ["DELL S2719DM"], to: ["LG UltraFine"])
            == [AppJournalEvent(kind: .displayDisconnected, names: ["DELL S2719DM"]),
                AppJournalEvent(kind: .displayConnected, names: ["LG UltraFine"])])
        // Two screens of the same model: one unplugged.
        #expect(DisplayChanges.events(from: ["DELL", "DELL"], to: ["DELL"])
            == [AppJournalEvent(kind: .displayDisconnected, names: ["DELL"])])
    }

    @Test func hibernateRequestedByTheAppIsNotJournaledTwice() {
        let now = Date()
        let asked = [SleepEvent(date: now - 30, kind: .wake), SleepEvent(date: now - 10, kind: .hibernateRequested)]
        #expect(SleepLog.requestPending(.hibernateRequested, in: asked, now: now))
        #expect(!SleepLog.requestPending(.hibernateRequested, in: asked + [SleepEvent(date: now - 5, kind: .hibernateCancelled)], now: now))
        #expect(!SleepLog.requestPending(.hibernateRequested, in: asked, now: now + 900))
        #expect(!SleepLog.requestPending(.hibernateRequested, in: [SleepEvent(date: now - 30, kind: .wake)], now: now))
    }

    /// Sleep Now with "Lock the screen when your Mac sleeps": the app journals the request at the
    /// press, so it comes before "Session locked" (Mac mini, 2.0.1-rc.1), and the daemon does not
    /// journal it again when the call arrives a second later.
    @Test func sleepRequestedByTheAppIsNotJournaledTwice() {
        let now = Date()
        let asked = [SleepEvent(date: now - 30, kind: .wake), SleepEvent(date: now - 1.5, kind: .sleepRequested),
                     SleepEvent(date: now - 1, kind: .screenLocked)]
        #expect(SleepEvent.appJournalKinds.contains(.sleepRequested))
        #expect(SleepLog.requestPending(.sleepRequested, in: asked, now: now))
        // Not the other request, nor after the sleep.
        #expect(!SleepLog.requestPending(.hibernateRequested, in: asked, now: now))
        #expect(!SleepLog.requestPending(.sleepRequested, in: asked + [SleepEvent(date: now - 0.5, kind: .sleep)], now: now))
        #expect(!SleepLog.requestPending(.hibernateRequested,
                                         in: [SleepEvent(date: now - 9, kind: .hibernateRequested)] + asked, now: now))
    }

    @Test func appMaySendOnlyWhatItSees() {
        for kind in [SleepEvent.Kind.startup, .sleepPrevented, .diskMounted, .hibernateModeChanged, .appLaunched, .wake] {
            #expect(!SleepEvent.appJournalKinds.contains(kind))
        }
    }
}

/// Each event's level, one row per case of the `switch`.
@Suite struct JournalSeverityTests {
    @Test func severityOfEachEvent() {
        typealias Row = (kind: SleepEvent.Kind, detail: String?, thermal: ThermalLevel?, expected: JournalSeverity)
        let plain: [SleepEvent.Kind] = [.lidClosed, .sleep, .wake, .hibernate, .displayConnected, .diskMounted,
                                        .diskUnmounted, .adapterDisconnected, .screenLocked, .appLaunched, .shutdown,
                                        .hibernateCancelled, .sleepRequested, .hibernateRequested, .startup, .appQuit]
        let rows: [Row] = plain.map { ($0, nil, nil, .info) } + [
            (.keptAwake, KeepAwakeReason.agents.rawValue, nil, .info),
            (.thermalChanged, nil, .moderate, .info),
            (.keepAwakeEnded, KeepAwakeEnd.finished.rawValue, nil, .info),
            (.keepAwakeEnded, KeepAwakeEnd.sessionEnded.rawValue, nil, .info),

            (.keepAwakeEnded, KeepAwakeEnd.heat.rawValue, nil, .warning),
            (.keepAwakeEnded, KeepAwakeEnd.batteryFloor.rawValue, nil, .warning),
            (.keepAwakeEnded, KeepAwakeEnd.unplugged.rawValue, nil, .warning),
            (.keptAwake, SleepLog.cannotStayAwake, nil, .warning),
            (.thermalChanged, nil, .heavy, .warning),
            (.sleepPrevented, nil, nil, .warning),
            (.hibernateModeChanged, nil, nil, .warning),

            (.diskRemoved, nil, nil, .critical),
            (.serviceRestarted, nil, nil, .critical),
            (.startup, SleepLog.unexpected, nil, .critical),
            (.appQuit, SleepLog.unexpected, nil, .critical),
            (.thermalChanged, nil, .trapping, .critical),
            (.keepAwakeEnded, KeepAwakeEnd.appUnresponsive.rawValue, nil, .critical),
        ]
        for row in rows {
            let event = SleepEvent(date: Date(), kind: row.kind, detail: row.detail, thermal: row.thermal?.rawValue)
            #expect(event.severity == row.expected, "\(row.kind) \(row.detail ?? "") \(row.thermal.map { "\($0)" } ?? "")")
        }
    }
}

@Suite struct KernelSleepTests {
    private let start = Date(timeIntervalSince1970: 1_796_400_000)
    private func at(_ seconds: TimeInterval, _ kind: SleepEvent.Kind) -> SleepEvent {
        SleepEvent(date: start.addingTimeInterval(seconds), kind: kind)
    }

    @Test func realSleepIsKept() {
        // The kernel sleeps a few seconds after Sleep Steward hears "will sleep".
        let events = [at(0, .wake), at(600, .sleep)]
        #expect(KernelSleep.unslept(in: events, lastSleep: start.addingTimeInterval(603)) == nil)
    }

    @Test func sleepWithoutKernelSleepIsDropped() {
        // disablesleep 1: "will sleep" when the screens turn off, then "did wake", no sleep.
        let events = [at(0, .wake), at(600, .sleep), at(601, .screenLocked)]
        #expect(KernelSleep.unslept(in: events, lastSleep: start.addingTimeInterval(-3_600)) == 1)
    }

    @Test func kernelSleepBeforeThePreviousWakeIsOld() {
        // The last kernel sleep ended at the previous wake, 30 s before this "will sleep".
        let events = [at(0, .wake), at(30, .sleep)]
        #expect(KernelSleep.unslept(in: events, lastSleep: start.addingTimeInterval(-5)) == 1)
    }

    @Test func nothingToCheck() {
        #expect(KernelSleep.unslept(in: [at(0, .sleep)], lastSleep: nil) == nil)
        #expect(KernelSleep.unslept(in: [at(0, .sleep), at(5, .wake)], lastSleep: start.addingTimeInterval(-99)) == nil)
        #expect(KernelSleep.unslept(in: [at(0, .wake)], lastSleep: start) == nil)
    }
}

@Suite struct DesktopWakeTests {
    @Test func wakeWithoutLidDetailEndsTheSession() {
        let start = Date(timeIntervalSince1970: 1_796_400_000)
        let events = [SleepEvent(date: start, kind: .sleep),
                      SleepEvent(date: start.addingTimeInterval(3_600), kind: .wake)]
        let sessions = SleepLog.sessions(from: events)
        #expect(sessions.count == 1)
        #expect(sessions.first?.end == start.addingTimeInterval(3_600))
        #expect(sessions.first?.wakes == 0)
    }

    @Test func wakeWithTheLidClosedKeepsItOpen() {
        let start = Date(timeIntervalSince1970: 1_796_400_000)
        let events = [SleepEvent(date: start, kind: .sleep),
                      SleepEvent(date: start.addingTimeInterval(60), kind: .wake, detail: SleepLog.wakeLidClosed)]
        #expect(SleepLog.sessions(from: events).first?.end == nil)
    }
}
