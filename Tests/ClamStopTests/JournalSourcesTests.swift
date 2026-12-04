@testable import ClamStopAppCore
@testable import ClamStopShared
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

@Suite struct PowerLogTests {
    @Test func wakeFromMemory() {
        // ClamStop hears of the sleep a few seconds before macOS logs it.
        let wake = PowerLog.wake(after: date("2026-12-04 12:19:55 +0100"), in: powerLog)
        #expect(wake == PowerLog.Wake(fromDisk: false, darkWakes: 0))
    }

    @Test func wakeFromDiskAfterDarkWakes() {
        let wake = PowerLog.wake(after: date("2026-12-04 12:30:58 +0100"), in: powerLog)
        #expect(wake == PowerLog.Wake(fromDisk: true, darkWakes: 2))
    }

    @Test func intelStandbyIsUnknown() {
        // The Mac mini 2018 logs "Standby" for a wake from memory and from disk alike.
        let log = "2026-12-04 08:00:00 +0100 Wake                \tWake from Standby [CDNVA] : due to EC.LidOpen/Lid Open"
        let wake = PowerLog.wake(after: date("2026-12-04 07:00:00 +0100"), in: log)
        #expect(wake != nil)
        #expect(wake?.fromDisk == nil)
    }

    @Test func wakeNotLoggedYet() {
        #expect(PowerLog.wake(after: date("2026-12-04 16:00:00 +0100"), in: powerLog) == nil)
        #expect(PowerLog.wake(after: Date(), in: "") == nil)
    }
}

@Suite struct BootHistoryTests {
    let boot = Date(timeIntervalSince1970: 1_800_000_000)
    let now = Date(timeIntervalSince1970: 1_800_000_100)

    @Test func firstRunJournalsNothing() {
        #expect(BootHistory.events(boot: boot, previousBoot: nil, stoppedAt: nil, now: now).isEmpty)
    }

    @Test func cleanShutdown() {
        let stopped = boot - 3600
        let events = BootHistory.events(boot: boot, previousBoot: boot - 86_400, stoppedAt: stopped, now: now)
        #expect(events.map(\.kind) == [.shutdown, .startup])
        #expect(events.map(\.date) == [stopped, boot])
        #expect(events.allSatisfy { $0.detail == nil })
    }

    @Test func unexpectedShutdown() {
        let events = BootHistory.events(boot: boot, previousBoot: boot - 86_400, stoppedAt: nil, now: now)
        #expect(events == [BootHistory.Event(date: boot, kind: .startup, detail: SleepLog.unexpected)])
    }

    @Test func stopFromAnEarlierBootDoesNotCount() {
        let events = BootHistory.events(boot: boot, previousBoot: boot - 86_400, stoppedAt: boot - 90_000, now: now)
        #expect(events.map(\.detail) == [SleepLog.unexpected])
    }

    @Test func sameBoot() {
        // Told to stop (update, uninstall then install again): nothing to say.
        #expect(BootHistory.events(boot: boot + 1, previousBoot: boot, stoppedAt: boot + 50, now: now).isEmpty)
        // Ended without being told: launchd started it again after a crash.
        #expect(BootHistory.events(boot: boot, previousBoot: boot, stoppedAt: nil, now: now)
            == [BootHistory.Event(date: now, kind: .serviceRestarted)])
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
    @Test func clamStopsOwnChangesAreQuiet() {
        var watch = HibernateModeWatch(known: 3)
        watch.setByClamStop(25)
        #expect(watch.observed(25) == nil)
        watch.setByClamStop(3)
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
        watch.setByClamStop(25)
        watch.setByClamStop(3)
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

    @Test func appMaySendOnlyWhatItSees() {
        for kind in [SleepEvent.Kind.startup, .sleepPrevented, .diskMounted, .hibernateModeChanged, .appLaunched, .wake] {
            #expect(!SleepEvent.appJournalKinds.contains(kind))
        }
    }

    @Test func oldJournalFilesStillDecode() throws {
        let json = #"[{"date":"2026-11-30T10:00:00Z","kind":"agentsDone","batteryPercent":50,"detail":"finished"}]"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let events = try decoder.decode([SleepEvent].self, from: Data(json.utf8))
        #expect(events.first?.kind == .keepAwakeEnded)
        #expect(events.first?.names == nil)
    }
}

@Suite struct JournalSeverityTests {
    private func severity(_ kind: SleepEvent.Kind, _ detail: String? = nil, thermal: ThermalLevel? = nil) -> JournalSeverity {
        SleepEvent(date: Date(), kind: kind, detail: detail, thermal: thermal?.rawValue).severity
    }

    @Test func info() {
        for kind in [SleepEvent.Kind.lidClosed, .sleep, .wake, .hibernate, .displayConnected, .diskMounted,
                     .diskUnmounted, .adapterDisconnected, .screenLocked, .appLaunched, .shutdown,
                     .hibernateCancelled] {
            #expect(severity(kind) == .info, "\(kind)")
        }
        #expect(severity(.startup) == .info)
        #expect(severity(.appQuit) == .info)
        #expect(severity(.keptAwake, KeepAwakeReason.agents.rawValue) == .info)
        #expect(severity(.thermalChanged, thermal: .moderate) == .info)
        #expect(severity(.keepAwakeEnded, KeepAwakeEnd.finished.rawValue) == .info)
        #expect(severity(.keepAwakeEnded, KeepAwakeEnd.sessionEnded.rawValue) == .info)
    }

    @Test func warning() {
        #expect(severity(.keepAwakeEnded, KeepAwakeEnd.heat.rawValue) == .warning)
        #expect(severity(.keepAwakeEnded, KeepAwakeEnd.batteryFloor.rawValue) == .warning)
        #expect(severity(.keepAwakeEnded, KeepAwakeEnd.unplugged.rawValue) == .warning)
        #expect(severity(.keptAwake, SleepLog.cannotStayAwake) == .warning)
        #expect(severity(.thermalChanged, thermal: .heavy) == .warning)
        #expect(severity(.sleepPrevented) == .warning)
        #expect(severity(.hibernateModeChanged) == .warning)
    }

    @Test func critical() {
        #expect(severity(.diskRemoved) == .critical)
        #expect(severity(.serviceRestarted) == .critical)
        #expect(severity(.startup, SleepLog.unexpected) == .critical)
        #expect(severity(.appQuit, SleepLog.unexpected) == .critical)
        #expect(severity(.thermalChanged, thermal: .trapping) == .critical)
        #expect(severity(.keepAwakeEnded, KeepAwakeEnd.appUnresponsive.rawValue) == .critical)
    }
}

@Suite struct KernelSleepTests {
    private let start = Date(timeIntervalSince1970: 1_796_400_000)
    private func at(_ seconds: TimeInterval, _ kind: SleepEvent.Kind) -> SleepEvent {
        SleepEvent(date: start.addingTimeInterval(seconds), kind: kind)
    }

    @Test func realSleepIsKept() {
        // The kernel sleeps a few seconds after ClamStop hears "will sleep".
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
