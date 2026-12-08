import Foundation
import Testing
@testable import SleepStewardShared

// What the daemon does when macOS refuses a change: nothing may be left that the next start or
// an uninstall cannot put back.

/// FakeEffects, except that every wake request is refused.
private final class NoWakeEffects: PowerEffects {
    let base = FakeEffects()
    func now() -> Date { base.now() }
    func isLidClosed() -> Bool { base.isLidClosed() }
    func requestSleep(after delay: TimeInterval) { base.requestSleep(after: delay) }
    func scheduleWake(at date: Date) -> Bool { false }
    func cancelWake(at date: Date) { base.cancelWake(at: date) }
    func cancelAllOwnWakes() { base.cancelAllOwnWakes() }
    func currentHibernateMode() -> Int? { base.currentHibernateMode() }
    func setHibernateMode(_ mode: Int) -> Bool { base.setHibernateMode(mode) }
    func run(at date: Date, _ block: @escaping () -> Void) { base.run(at: date, block) }
    func powerContext() -> PowerContext { base.powerContext() }
    func isSleepDisabled() -> Bool { base.isSleepDisabled() }
    func setSleepDisabled(_ disabled: Bool) -> Bool { base.setSleepDisabled(disabled) }
    func setIdleSleepPrevented(_ reason: IdleSleepReason?) { base.setIdleSleepPrevented(reason) }
    func setDisplaySleepPrevented(_ prevented: Bool) { base.setDisplaySleepPrevented(prevented) }
    func userIdleTime() -> TimeInterval? { base.userIdleTime() }
    func systemIdleSleepDelay() -> TimeInterval? { base.systemIdleSleepDelay() }
    func othersPreventIdleSleep() -> Bool { base.othersPreventIdleSleep() }
}

private func started(_ effects: PowerEffects, store: MemoryStore = MemoryStore(),
                     delayMinutes: Int = 10) -> PowerController {
    let controller = PowerController(settings: SleepStewardSettings(hibernateDelayMinutes: delayMinutes),
                                     effects: effects, store: store)
    controller.start()
    return controller
}

@Suite struct FailurePathTests {
    @Test func aWakeThatCannotBeScheduledLeavesNoPlan() {
        let effects = NoWakeEffects()
        let c = started(effects)
        effects.base.lidClosed = true
        c.lidChanged(closed: true)
        c.systemWillSleep()
        #expect(effects.base.sleepRequests == 1)
        #expect(c.state == PersistedState())
        #expect(effects.base.hibernateMode == 3)
    }

    @Test func aMissedWakeIsScheduledAgainOnTheNextSleep() {
        let e = FakeEffects()
        let c = started(e)
        e.lidClosed = true
        c.lidChanged(closed: true)
        c.systemWillSleep()
        let first = e.scheduled
        #expect(first.count == 1)
        // The wake never came (macOS dropped it) and the Mac goes to sleep again later.
        e.clock = e.clock.addingTimeInterval(900)
        c.systemWillSleep()
        #expect(c.state.phase == .awaitingHibernation)
        #expect(e.scheduled.count == 1)
        #expect(e.scheduled != first)
        #expect(abs(e.scheduled[0].timeIntervalSince(e.clock) - 600) <= 1)
    }

    @Test func aRefusedHibernatemodeRestoreIsRetriedAtTheNextStart() {
        let e = FakeEffects()
        let store = MemoryStore()
        let c = started(e, store: store)
        e.lidClosed = true
        c.lidChanged(closed: true)
        c.systemWillSleep()
        e.advance(600)
        c.systemDidWake()
        #expect(e.hibernateMode == 25)

        e.setModeFails = true
        c.systemWillSleep()
        e.advance(300)
        e.lidClosed = false
        c.lidChanged(closed: false)
        c.systemDidWake()  // wake from hibernation: the restore fails
        #expect(e.hibernateMode == 25)
        #expect(store.state.savedHibernateMode == 3)

        e.setModeFails = false
        _ = started(e, store: store)  // daemon restart
        #expect(e.hibernateMode == 3)
        #expect(store.state.savedHibernateMode == nil)
    }

    @Test func aRefusedDisablesleepReleaseStaysRecorded() {
        let e = FakeEffects()
        let store = MemoryStore()
        let c = started(e, store: store)
        c.startSession(until: nil)
        #expect(e.sleepDisabled)

        e.setSleepDisabledFails = true
        c.stopSession()
        #expect(e.sleepDisabled)
        // Still Sleep Steward's: the next start or the uninstall sets it back.
        #expect(store.state.sleepDisabledBySleepSteward == true)

        e.setSleepDisabledFails = false
        c.restoreDefaults()
        #expect(!e.sleepDisabled)
        #expect(store.state.sleepDisabledBySleepSteward == nil)
    }
}
