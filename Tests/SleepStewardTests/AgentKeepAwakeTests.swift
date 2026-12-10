@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct AgentKeepAwakeTests {
    @Test func lidOpenOnBatteryAgentsPreventIdleSleepOnly() {
        // The Safety guards are for a closed lid: with the lid open, agents keep the Mac awake.
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, onlyWhileCharging: true),
                                   context: PowerContext(onPowerAdapter: false, batteryPercent: 80))
        c.agentsChanged(working: true)
        #expect(e.idleSleepPrevented)
        #expect(c.idleSleepPrevented)
        #expect(!e.sleepDisabled)  // "Sleep when the power adapter is unplugged"
        closeLid(c, e)
        #expect(e.sleepRequests == 1)
        #expect(!e.idleSleepPrevented)
        c.lidChanged(closed: false)
        e.lidClosed = false
        c.reevaluate(trigger: "test")
        #expect(e.idleSleepPrevented)
        c.agentsChanged(working: false)
        #expect(!e.idleSleepPrevented)
    }

    @Test func idleSleepAssertionIsNamedAfterItsReason() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        #expect(e.idleSleepReason == .agents)
        c.startSession(until: nil)
        #expect(e.idleSleepReason == .session)
        c.stopSession()
        #expect(e.idleSleepReason == .agents)
        c.agentsChanged(working: false)
        c.appsChanged(working: true)
        #expect(e.idleSleepReason == .apps)
    }

    @Test func agentKeepAwakeOffHoldsNothing() {
        var settings = SleepStewardSettings(hibernateDelayMinutes: 10)
        settings.keepAwakeForAgents = false
        let (c, e) = controller(settings)
        c.agentsChanged(working: true)
        #expect(!e.idleSleepPrevented)
        #expect(!e.sleepDisabled)
    }

    @Test func agentsWorkingPreventsSleepBeforeTheLidCloses() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        // Must be set before the lid closes: a Mac without display sleeps at once otherwise.
        #expect(e.sleepDisabled)
        #expect(c.state.sleepDisabledBySleepSteward == true)
        closeLid(c, e)
        #expect(e.sleepRequests == 0)
        #expect(c.keepingAwake)
    }

    @Test func agentsDoneSleepsThenHibernationPathAsUsual() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        closeLid(c, e)
        c.agentsChanged(working: false)
        #expect(!e.sleepDisabled)
        #expect(c.state.sleepDisabledBySleepSteward == nil)
        #expect(e.sleepRequests == 1)
        #expect(!c.keepingAwake)
        c.systemWillSleep()
        #expect(c.state.phase == .awaitingHibernation)
        #expect(e.scheduled == [e.clock.addingTimeInterval(600)])
    }

    @Test func agentsDoneWithImmediateHibernation() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 0))
        c.agentsChanged(working: true)
        closeLid(c, e)
        c.agentsChanged(working: false)
        #expect(e.hibernateMode == 25)
        #expect(c.state.phase == .hibernating)
        #expect(!e.sleepDisabled)
    }

    @Test func timeLimitSleepsEvenIfAgentsStillWork() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, maxAwakeHours: 2))
        c.agentsChanged(working: true)
        closeLid(c, e)
        e.advance(2 * 3600)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
        #expect(!c.keepingAwake)
        // Still working: the next check must not take disablesleep again.
        c.reevaluate(trigger: "agent check")
        #expect(!e.sleepDisabled)
        // Lid opened: back to normal.
        e.lidClosed = false
        c.lidChanged(closed: false)
        #expect(e.sleepDisabled)
    }

    @Test func noLimitKeepsAwake() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, maxAwakeHours: 0))
        c.agentsChanged(working: true)
        closeLid(c, e)
        e.advance(48 * 3600)
        c.reevaluate(trigger: "agent check")
        #expect(c.keepingAwake)
        #expect(e.sleepRequests == 0)
    }

    @Test func lowBatteryEndsKeepAwake() {
        var context = PowerContext(onPowerAdapter: false, batteryPercent: 50)
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, onlyWhileCharging: false), context: context)
        c.agentsChanged(working: true)
        closeLid(c, e)
        #expect(c.keepingAwake)
        context.batteryPercent = 19
        e.context = context
        c.reevaluate(trigger: "agent check")
        #expect(!c.keepingAwake)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
    }

    @Test func thermalPressureEndsKeepAwake() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        closeLid(c, e)
        e.context.thermalPressure = true
        c.reevaluate(trigger: "agent check")
        #expect(e.sleepRequests == 1)
    }

    @Test func lidOpenStopsKeepingAwake() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        closeLid(c, e)
        e.lidClosed = false
        c.lidChanged(closed: false)
        #expect(!c.keepingAwake)
        #expect(e.sleepDisabled)  // agents still work: ready for the next close
        c.agentsChanged(working: false)
        #expect(!e.sleepDisabled)
        #expect(e.sleepRequests == 0)
    }

    @Test func featureOffMeansNormalSleep() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, keepAwakeForAgents: false))
        c.agentsChanged(working: true)
        #expect(!e.sleepDisabled)
        closeLid(c, e)
        #expect(e.sleepRequests == 1)
    }

    @Test func unpluggingEndsKeepAwake() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, onlyWhileCharging: true))
        c.agentsChanged(working: true)
        closeLid(c, e)
        #expect(c.keepingAwake)
        e.context.onPowerAdapter = false
        e.context.batteryPercent = 90
        c.reevaluate(trigger: "agent check")
        #expect(!c.keepingAwake)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
    }

    @Test func heatGuardCanBeTurnedOff() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, heatGuard: false))
        c.agentsChanged(working: true)
        closeLid(c, e)
        e.context.thermalPressure = true
        c.reevaluate(trigger: "agent check")
        #expect(c.keepingAwake)
    }

    @Test func sleepNowWhileKeepingAwake() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        closeLid(c, e)
        c.sleepNow()
        #expect(!e.sleepDisabled)
        #expect(e.sleepRequests == 1)
        #expect(!c.keepingAwake)
        c.reevaluate(trigger: "agent check")  // agents still work: no new hold until the lid opens
        #expect(!e.sleepDisabled)
    }

    @Test func sleepNowWithTheLidOpenWhileAgentsWork() {
        // Seen 2026-12-04: an agent event right after Sleep Now set disablesleep again, and
        // `pmset sleepnow` failed.
        let (c, e) = controller()
        c.agentsChanged(working: true)
        #expect(e.sleepDisabled)  // held before the lid closes
        c.sleepNow()
        #expect(!e.sleepDisabled)
        #expect(e.sleepRequests == 1)
        c.agentsChanged(working: true)
        c.reevaluate(trigger: "agent check")
        #expect(!e.sleepDisabled)  // the sleep is on its way
        e.advance(31)  // no sleep came: hold again
        #expect(e.sleepDisabled)
    }

    @Test func sleepNowHoldOffSurvivesTheWillSleepMessage() {
        // Seen 2026-12-05 on a Mac mini (rc.3): macOS sends "will sleep" as the display turns
        // off, then an agent event set disablesleep again before the sleep, which did not happen.
        let (c, e) = controller()
        c.agentsChanged(working: true)
        c.sleepNow()
        c.systemWillSleep()
        c.agentsChanged(working: true)
        c.reevaluate(trigger: "agent check")
        #expect(!e.sleepDisabled)
        c.systemDidWake()  // back: hold again while the agent works
        c.reevaluate(trigger: "agent check")
        #expect(e.sleepDisabled)
    }

    @Test func hibernateNowWhileAgentsWork() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        c.hibernateNow()
        c.reevaluate(trigger: "agent check")
        #expect(!e.sleepDisabled)
        #expect(e.sleepRequests == 1)
    }

    @Test func foreignDisableSleepIsLeftAlone() {
        let (c, e) = controller()
        e.sleepDisabled = true  // set by the user or another tool
        c.agentsChanged(working: true)
        c.agentsChanged(working: false)
        #expect(e.sleepDisabled)
        #expect(c.state.sleepDisabledBySleepSteward == nil)
    }

    @Test func restartReleasesOwnDisableSleep() {
        let store = MemoryStore()
        store.state.sleepDisabledBySleepSteward = true
        let e = FakeEffects()
        e.sleepDisabled = true
        let c = PowerController(settings: SleepStewardSettings(), effects: e, store: store)
        c.start()
        #expect(!e.sleepDisabled)
        #expect(store.state.sleepDisabledBySleepSteward == nil)
    }

    @Test func stopAndUninstallRelease() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        c.stop()
        #expect(!e.sleepDisabled)
        c.agentsChanged(working: false)
        c.agentsChanged(working: true)
        c.restoreDefaults()
        #expect(!e.sleepDisabled)
        #expect(e.hibernateMode == 3)
        #expect(e.scheduled.isEmpty)
    }

    @Test func turningSleepStewardOffReleases() {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        #expect(e.sleepDisabled)
        c.apply(settings: SleepStewardSettings(enabled: false))
        #expect(!e.sleepDisabled)
    }

    @Test func recordsSleepLogEvents() {
        let (c, e) = controller()
        var kinds: [SleepEvent.Kind] = []
        c.record = { kind, _ in kinds.append(kind) }
        c.agentsChanged(working: true)
        closeLid(c, e)
        c.agentsChanged(working: false)
        c.systemWillSleep()
        e.lidClosed = false
        c.systemDidWake()
        #expect(kinds == [.lidClosed, .keptAwake, .keepAwakeEnded, .sleep, .lidOpened, .wake])
    }
}
