import Foundation
import Testing
@testable import SleepStewardShared

/// A desktop Mac (no lid): delayed hibernation follows any sleep.
@Suite struct DesktopHibernationTests {
    private func desktop(delayMinutes: Int = 10, enabled: Bool = true)
        -> (PowerController, FakeEffects, MemoryStore) {
        let effects = FakeEffects()
        effects.hasLid = false
        effects.hibernateMode = 0
        let store = MemoryStore()
        let controller = PowerController(
            settings: SleepStewardSettings(enabled: enabled, hibernateDelayMinutes: delayMinutes),
            effects: effects, store: store)
        controller.start()
        return (controller, effects, store)
    }

    @Test func anySleepSchedulesTheHibernationWake() {
        let (c, e, _) = desktop()
        c.systemWillSleep()  // idle sleep or Apple menu: no lid
        #expect(e.scheduled.count == 1)
        #expect(abs(e.scheduled[0].timeIntervalSince(e.clock) - 600) <= 1)
        #expect(c.state.phase == .awaitingHibernation)
    }

    @Test func neverAndImmediatelyScheduleNothing() {
        for minutes in [SleepStewardSettings.never, 0] {
            let (c, e, _) = desktop(delayMinutes: minutes)
            c.systemWillSleep()
            #expect(e.scheduled.isEmpty)
            #expect(c.state.phase == .idle)
        }
    }

    @Test func noWakeWhenEverySleepAlreadyHibernates() {
        let (c, e, _) = desktop()
        e.publishedMode = HibernateMode.hibernate
        c.systemWillSleep()
        #expect(e.scheduled.isEmpty)
    }

    /// The journal and the sleep report say "hibernated" (Mac mini, 2026-12-10).
    @Test func aSleepInHibernateMode25IsJournaledAsAHibernation() {
        let (c, e, _) = desktop()
        var kinds: [SleepEvent.Kind] = []
        c.record = { kind, _ in kinds.append(kind) }
        e.publishedMode = HibernateMode.hibernate
        c.systemWillSleep()
        #expect(kinds == [.hibernate, .sleep])
        e.publishedMode = 0
        c.systemDidWake()
        kinds = []
        c.systemWillSleep()
        #expect(kinds == [.sleep])
    }

    @Test func theScheduledWakeHibernatesThenRestoresTheMode() {
        let (c, e, s) = desktop()
        c.systemWillSleep()
        e.advance(600)
        c.systemDidWake()
        #expect(c.state.phase == .hibernating)
        #expect(e.hibernateMode == HibernateMode.hibernate)
        #expect(s.state.savedHibernateMode == 0)
        c.systemWillSleep()
        e.advance(3600)
        c.systemDidWake()  // wake from hibernation
        #expect(e.hibernateMode == 0)
        #expect(c.state == PersistedState())
    }

    @Test func aFullWakeBeforeTheDeadlineIsThePerson() {
        let (c, e, _) = desktop()
        c.systemWillSleep()
        e.advance(120)
        c.systemDidWake()
        #expect(e.scheduled.isEmpty)
        #expect(c.state.phase == .idle)
        #expect(e.hibernateMode == 0)
    }

    @Test func aDarkWakeBeforeTheDeadlineKeepsThePlan() {
        let (c, e, _) = desktop()
        c.systemWillSleep()
        e.advance(120)
        c.systemDidWake(fullWake: false)
        #expect(c.state.phase == .awaitingHibernation)
        #expect(e.scheduled.count == 1)
    }

    @Test func theDeadlineTimerHibernatesDuringADarkWake() {
        let (c, e, _) = desktop()
        c.systemWillSleep()
        c.systemDidWake(fullWake: false)
        e.advance(600)  // the timer armed by the schedule fires
        #expect(c.state.phase == .hibernating)
    }
}
