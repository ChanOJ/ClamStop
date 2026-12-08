import Foundation
import Testing
@testable import SleepStewardShared

final class FakeEffects: PowerEffects {
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    var lidClosed = false
    var hibernateMode: Int? = 3
    var scheduled: [Date] = []
    /// Delay of each sleep request, in order.
    var sleepDelays: [TimeInterval] = []
    var sleepRequests: Int { sleepDelays.count }
    var hibernateModeReadFails = false
    var cancelAllCount = 0
    var setModeFails = false
    var timers: [(Date, () -> Void)] = []
    var idleTime: TimeInterval?
    var idleSleepDelay: TimeInterval?
    var othersPreventIdle = false
    var hasLid = true
    var publishedMode: Int?
    func publishedHibernateMode() -> Int? { publishedMode }

    func userIdleTime() -> TimeInterval? { idleTime }
    func systemIdleSleepDelay() -> TimeInterval? { idleSleepDelay }
    func othersPreventIdleSleep() -> Bool { othersPreventIdle }

    func now() -> Date { clock }
    func isLidClosed() -> Bool { lidClosed }
    func requestSleep(after delay: TimeInterval) { sleepDelays.append(delay) }
    func scheduleWake(at date: Date) -> Bool { scheduled.append(date); return true }
    func cancelWake(at date: Date) { scheduled.removeAll { $0 == date } }
    func cancelAllOwnWakes() { cancelAllCount += 1; scheduled.removeAll() }
    func currentHibernateMode() -> Int? { hibernateModeReadFails ? nil : hibernateMode }
    func setHibernateMode(_ mode: Int) -> Bool {
        guard !setModeFails else { return false }
        hibernateMode = mode
        return true
    }
    func run(at date: Date, _ block: @escaping () -> Void) { timers.append((date, block)) }
    var context = PowerContext()
    var sleepDisabled = false
    func powerContext() -> PowerContext { context }
    func isSleepDisabled() -> Bool { sleepDisabled }
    var setSleepDisabledFails = false
    var onSetSleepDisabled: () -> Void = {}
    func setSleepDisabled(_ disabled: Bool) -> Bool {
        onSetSleepDisabled()
        guard !setSleepDisabledFails else { return false }
        sleepDisabled = disabled
        return true
    }
    var idleSleepReason: IdleSleepReason?
    var idleSleepPrevented: Bool { idleSleepReason != nil }
    func setIdleSleepPrevented(_ reason: IdleSleepReason?) { idleSleepReason = reason }
    var displaySleepPrevented = false
    func setDisplaySleepPrevented(_ prevented: Bool) { displaySleepPrevented = prevented }

    func advance(_ seconds: TimeInterval) {
        clock = clock.addingTimeInterval(seconds)
        let due = timers.filter { $0.0 <= clock }
        timers.removeAll { $0.0 <= clock }
        due.forEach { $0.1() }
    }
}

final class MemoryStore: StateStore {
    var state = PersistedState()
    func load() -> PersistedState { state }
    func save(_ state: PersistedState) { self.state = state }
}

private func makeController(delayMinutes: Int = 10, enabled: Bool = true,
                            store: MemoryStore = MemoryStore()) -> (PowerController, FakeEffects, MemoryStore) {
    let effects = FakeEffects()
    let controller = PowerController(settings: SleepStewardSettings(enabled: enabled, hibernateDelayMinutes: delayMinutes),
                                     effects: effects, store: store)
    controller.start()
    return (controller, effects, store)
}

/// Lid closes, the controller asks for sleep and the system goes to sleep.
private func closeLidAndSleep(_ c: PowerController, _ e: FakeEffects) {
    e.lidClosed = true
    c.lidChanged(closed: true)
    c.systemWillSleep()
}

@Suite struct LidTests {
    @Test func sleepsOnlyOnOpenToClosedTransition() {
        let (c, e, _) = makeController()
        e.lidClosed = true
        c.lidChanged(closed: true)
        c.lidChanged(closed: true)
        #expect(e.sleepRequests == 1)
        c.lidChanged(closed: false)
        c.lidChanged(closed: false)  // two "open" messages on wake
        #expect(e.sleepRequests == 1)
        c.lidChanged(closed: true)
        #expect(e.sleepDelays == [0, 0])
    }

    @Test func disabledDoesNothing() {
        let (c, e, _) = makeController(enabled: false)
        closeLidAndSleep(c, e)
        #expect(e.sleepRequests == 0)
        #expect(e.scheduled.isEmpty)
        #expect(c.state.phase == .idle)
    }

    @Test func lidAlreadyClosedAtStartDoesNotSleep() {
        let effects = FakeEffects()
        effects.lidClosed = true
        let c = PowerController(settings: SleepStewardSettings(), effects: effects, store: MemoryStore())
        c.start()
        c.lidChanged(closed: true)
        #expect(effects.sleepRequests == 0)
    }
}

@Suite struct HibernationTests {
    @Test func schedulesWakeAfterDelayOnLidClosedSleep() {
        let (c, e, s) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        #expect(e.scheduled.count == 1)
        #expect(abs(e.scheduled[0].timeIntervalSince(e.clock) - 600) <= 1)
        #expect(c.state.phase == .awaitingHibernation)
        #expect(s.state.pendingWake == e.scheduled[0])
    }

    @Test func noWakeWhenHibernationIsNever() {
        let (c, e, _) = makeController(delayMinutes: SleepStewardSettings.never)
        closeLidAndSleep(c, e)
        #expect(e.sleepRequests == 1)
        #expect(e.scheduled.isEmpty)
        #expect(c.state.phase == .idle)
    }

    @Test func noWakeWhenSleepingWithLidOpen() {
        let (c, e, _) = makeController()
        c.systemWillSleep()
        #expect(e.scheduled.isEmpty)
    }

    @Test func scheduledWakeWithLidClosedHibernatesThenRestores() {
        let (c, e, s) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(600)
        c.systemDidWake()
        #expect(e.hibernateMode == 25)
        #expect(e.sleepDelays == [0, PowerController.resleepDelay])
        #expect(e.scheduled.isEmpty)
        #expect(c.state.phase == .hibernating)
        #expect(s.state.savedHibernateMode == 3)

        c.systemWillSleep()  // into hibernation: no new wake
        #expect(e.scheduled.isEmpty)

        e.advance(300)
        e.lidClosed = false
        c.lidChanged(closed: false)
        c.systemDidWake()  // wake from hibernation
        #expect(e.hibernateMode == 3)
        #expect(c.state == PersistedState())
    }

    @Test func slightlyEarlyScheduledWakeCountsAsScheduled() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(600 - 30)
        c.systemDidWake()
        #expect(c.state.phase == .hibernating)
    }

    @Test func userWakeWithLidOpenCancelsWake() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(120)
        e.lidClosed = false
        c.lidChanged(closed: false)
        c.systemDidWake()
        #expect(e.scheduled.isEmpty)
        #expect(e.hibernateMode == 3)
        #expect(c.state == PersistedState())
    }

    @Test func earlyDarkWakeKeepsPlanThenHibernatesAtDeadline() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        let wake = e.scheduled[0]
        e.advance(200)
        c.systemDidWake()  // maintenance wake, lid closed
        #expect(c.state.phase == .awaitingHibernation)
        #expect(e.scheduled == [wake])
        c.systemWillSleep()  // back to sleep: keep the same wake
        #expect(e.scheduled == [wake])
        e.advance(400)
        c.systemDidWake()
        #expect(c.state.phase == .hibernating)
        c.systemWillSleep()
        e.advance(PowerController.missedDeadlineGrace)  // stale timers: no effect
        #expect(c.state.phase == .hibernating)
    }

    @Test func clamshellUserSessionPastDeadlineCancelsPlan() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(200)
        c.systemDidWake()  // external keyboard wake, lid closed, then the Mac stays awake
        e.advance(400 + PowerController.missedDeadlineGrace)
        #expect(c.state == PersistedState())
        #expect(e.scheduled.isEmpty)
        #expect(e.hibernateMode == 3)
    }

    @Test func lidOpenedAfterEarlyWakeCancelsPlan() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(200)
        c.systemDidWake()
        e.lidClosed = false
        c.lidChanged(closed: false)
        #expect(c.state == PersistedState())
        #expect(e.scheduled.isEmpty)
    }

    @Test func hibernationThatNeverHappensIsRolledBack() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(600)
        c.systemDidWake()
        #expect(e.hibernateMode == 25)
        e.advance(PowerController.hibernationTimeout)  // no sleep happened
        #expect(e.hibernateMode == 3)
        #expect(c.state == PersistedState())
    }

    @Test func keepsUserHibernateMode() {
        let (c, e, _) = makeController(delayMinutes: 10)
        e.hibernateMode = 0
        closeLidAndSleep(c, e)
        e.advance(600)
        c.systemDidWake()
        #expect(e.hibernateMode == 25)
        c.systemWillSleep()
        e.advance(300)
        c.systemDidWake()
        #expect(e.hibernateMode == 0)
    }

    @Test func failingToSetModeFallsBackToNormalSleep() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.setModeFails = true
        e.advance(600)
        c.systemDidWake()
        #expect(e.hibernateMode == 3)
        #expect(e.sleepDelays == [0, PowerController.resleepDelay])
        #expect(c.state.phase == .idle)
    }

    @Test func unreadableModeSleepsNormallyWithoutTouchingIt() {
        let (c, e, s) = makeController(delayMinutes: 10)
        e.hibernateMode = 0  // the person's own mode, not the default
        closeLidAndSleep(c, e)
        e.hibernateModeReadFails = true
        e.advance(600)
        c.systemDidWake()
        e.hibernateModeReadFails = false
        #expect(e.hibernateMode == 0)
        #expect(s.state.savedHibernateMode == nil)
        #expect(e.sleepDelays == [0, PowerController.resleepDelay])
        #expect(c.state.phase == .idle)
    }

    @Test func darkScheduledWakeHibernatesFromTimer() {
        // Apple Silicon: the scheduled wake is dark, with no wake notification at all.
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(600)
        #expect(c.state.phase == .hibernating)
        #expect(e.hibernateMode == 25)
        #expect(e.sleepRequests == 2)
        e.advance(600)  // user wakes it from hibernation much later
        e.lidClosed = false
        c.systemDidWake()
        #expect(e.hibernateMode == 3)
        #expect(c.state == PersistedState())
    }

    @Test func lidMessageInDarkWakeAfterDeadlineHibernates() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.timers.removeAll()  // the timer did not fire (yet)
        e.advance(300)
        c.lidChanged(closed: true)  // dark wake before the deadline
        #expect(c.state.phase == .awaitingHibernation)
        e.advance(300)
        c.lidChanged(closed: true)
        #expect(c.state.phase == .hibernating)
    }

    @Test func notifiedDarkWakeBeforeDeadlineDoesNotBlockTimer() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(200)
        c.systemDidWake(fullWake: false)  // maintenance wake, then maintenance sleep (no notification)
        #expect(c.state.phase == .awaitingHibernation)
        e.advance(400)  // deadline timer
        #expect(c.state.phase == .hibernating)
    }

    @Test func notifiedDarkScheduledWakeHibernates() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.timers.removeAll()
        e.advance(600)
        c.systemDidWake(fullWake: false)
        #expect(c.state.phase == .hibernating)
    }

    @Test func deadlineTimerIgnoredWhenFullyAwake() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        e.advance(100)
        c.systemDidWake()  // keyboard wake, lid closed, user works
        e.advance(500)
        #expect(c.state.phase == .awaitingHibernation)
        #expect(e.hibernateMode == 3)
    }

    @Test func immediateHibernationAtLidClose() {
        let (c, e, s) = makeController(delayMinutes: 0)
        e.lidClosed = true
        c.lidChanged(closed: true)
        #expect(e.hibernateMode == 25)
        #expect(e.sleepDelays == [0])
        #expect(s.state.savedHibernateMode == 3)
        c.systemWillSleep()
        #expect(e.scheduled.isEmpty)
        e.advance(10)  // lid reopened quickly: still a wake from hibernation
        e.lidClosed = false
        c.lidChanged(closed: false)
        c.systemDidWake()
        #expect(e.hibernateMode == 3)
        #expect(c.state == PersistedState())
    }

    @Test func immediateHibernationRolledBackIfNoSleep() {
        let (c, e, _) = makeController(delayMinutes: 0)
        e.lidClosed = true
        c.lidChanged(closed: true)
        e.advance(PowerController.hibernationTimeout)
        #expect(e.hibernateMode == 3)
        #expect(c.state.phase == .idle)
    }

    @Test func delayOverrideInSeconds() {
        let (c, e, _) = makeController(delayMinutes: 10)
        c.delayOverride = 120
        closeLidAndSleep(c, e)
        #expect(abs(e.scheduled[0].timeIntervalSince(e.clock) - 120) <= 1)
    }
}

@Suite struct RecoveryTests {
    @Test func startCleansUpAfterCrashInHibernatingPhase() {
        let store = MemoryStore()
        store.state = PersistedState(phase: .hibernating, pendingWake: nil, savedHibernateMode: 3)
        let effects = FakeEffects()
        effects.hibernateMode = 25
        effects.scheduled = [Date(timeIntervalSince1970: 1_800_000_500)]
        let c = PowerController(settings: SleepStewardSettings(), effects: effects, store: store)
        c.start()
        #expect(effects.hibernateMode == 3)
        #expect(effects.scheduled.isEmpty)
        #expect(store.state == PersistedState())
    }

    @Test func startLeavesUserModeAlone() {
        let store = MemoryStore()
        let effects = FakeEffects()
        effects.hibernateMode = 25  // set by the user, not by Sleep Steward
        let c = PowerController(settings: SleepStewardSettings(), effects: effects, store: store)
        c.start()
        #expect(effects.hibernateMode == 25)
        #expect(effects.cancelAllCount == 1)
    }

    @Test func stopCancelsPendingWake() {
        let (c, e, s) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        c.stop()
        #expect(e.scheduled.isEmpty)
        #expect(s.state == PersistedState())
    }

    @Test func restoreDefaultsKeepsTheModeSleepStewardDidNotChange() {
        let (c, e, _) = makeController()
        e.hibernateMode = 25  // the person's choice (seen on a Mac mini)
        c.restoreDefaults()
        #expect(e.hibernateMode == 25)
        #expect(e.scheduled.isEmpty)
    }

    @Test func restoreDefaultsPutsBackTheModeSavedBeforeHibernating() {
        let (c, e, _) = makeController()
        e.hibernateMode = 0  // a desktop Mac's default
        c.hibernateNow()
        #expect(e.hibernateMode == 25)
        c.restoreDefaults()
        #expect(e.hibernateMode == 0)
    }

    @Test func disablingWhileAwaitingDropsPlan() {
        let (c, e, _) = makeController(delayMinutes: 10)
        closeLidAndSleep(c, e)
        c.apply(settings: SleepStewardSettings(enabled: false, hibernateDelayMinutes: 10))
        #expect(e.scheduled.isEmpty)
        #expect(c.state.phase == .idle)
    }
}

@Suite struct ModelTests {
    @Test func delayIsClamped() {
        #expect(SleepStewardSettings(hibernateDelayMinutes: -5).hibernateDelayMinutes == SleepStewardSettings.never)
        #expect(SleepStewardSettings(hibernateDelayMinutes: SleepStewardSettings.never).hibernateDelay == nil)
        #expect(SleepStewardSettings(hibernateDelayMinutes: 0).hibernateDelay == 0)
        #expect(SleepStewardSettings(hibernateDelayMinutes: 100_000).hibernateDelayMinutes == SleepStewardSettings.maxDelayMinutes)
    }

    @Test func defaults() {
        let s = SleepStewardSettings()
        #expect(s.enabled)
        #expect(s.hibernateDelayMinutes == 60)
        #expect(s.keepAwakeForAgents)
        #expect(!s.separateBatterySettings)
    }

    @Test func statusRoundTrip() {
        let status = DaemonStatus(version: "1", settings: SleepStewardSettings(), phase: .awaitingHibernation,
                                  pendingWake: Date(timeIntervalSince1970: 1_800_000_000), lidClosed: true,
                                  sleepDisabled: false, hibernateMode: 3)
        #expect(DaemonStatus.decode(status.encoded()) == status)
    }

    /// The daemon has no bundle of its own: its version is the app's, not a constant.
    @Test func versionComesFromTheAppBundle() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/SleepSteward.app")
        let macOS = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        let info: NSDictionary = ["CFBundleShortVersionString": "0.2.0"]
        try info.write(to: app.appendingPathComponent("Contents/Info.plist"))
        #expect(SleepStewardVersion.version(ofExecutable: macOS.appendingPathComponent("SleepStewardDaemon")) == "0.2.0")
        #expect(SleepStewardVersion.version(ofExecutable: URL(fileURLWithPath: "/usr/bin/true")) == nil)
    }

    /// Apps and daemons of other versions talk to each other, and the journal file outlives them:
    /// renamed Swift names keep their first JSON names.
    @Test func storedNamesDoNotChange() throws {
        var status = DaemonStatus(version: "1", settings: SleepStewardSettings(), phase: .idle, pendingWake: nil,
                                  lidClosed: true, sleepDisabled: true, hibernateMode: 3)
        status.keepingAwake = true
        let json = try #require(String(data: status.encoded(), encoding: .utf8))
        #expect(json.contains("\"keepingAwakeForAgents\":true"))
        #expect(SleepEvent.Kind.keptAwake.rawValue == "keptAwakeForAgents")
        #expect(SleepEvent.Kind.keepAwakeEnded.rawValue == "agentsDone")
    }
}
