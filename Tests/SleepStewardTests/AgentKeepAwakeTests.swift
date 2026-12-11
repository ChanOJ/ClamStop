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

    @Test(arguments: [(10, 600.0), (0, 60.0)])
    func lidClosedAfterSleepNowPlansTheHibernation(minutes: Int, delay: TimeInterval) {
        // MacBook 2026-12-11: Sleep Now with the lid open, an agent at work, then the lid closed
        // while the Mac goes to sleep. It kept "awake" for the agent through dark wakes, and the
        // return to sleep sent no "will sleep": no hibernation was ever scheduled.
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: minutes))
        c.agentsChanged(working: true)
        c.sleepNow()
        c.systemWillSleep()
        #expect(c.state.phase == .idle)
        closeLid(c, e)
        #expect(!c.keepingAwake)
        #expect(!e.sleepDisabled)
        #expect(c.state.phase == .awaitingHibernation)
        #expect(e.scheduled == [e.clock.addingTimeInterval(delay)])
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

    /// A safety guard that ends keeping awake with the lid closed (decision table: `SleepPolicyTests`).
    enum Guard: CaseIterable {
        case lowBattery, heat, unplugged
        /// The heat guard turned off: the Mac stays awake when hot.
        case heatGuardOff

        var settings: SleepStewardSettings {
            switch self {
            case .lowBattery: SleepStewardSettings(hibernateDelayMinutes: 10, onlyWhileCharging: false)
            case .heat: SleepStewardSettings(hibernateDelayMinutes: 10)
            case .unplugged: SleepStewardSettings(hibernateDelayMinutes: 10, onlyWhileCharging: true)
            case .heatGuardOff: SleepStewardSettings(hibernateDelayMinutes: 10, heatGuard: false)
            }
        }
        var context: PowerContext {
            self == .lowBattery ? PowerContext(onPowerAdapter: false, batteryPercent: 50) : PowerContext()
        }
        func trip(_ context: inout PowerContext) {
            switch self {
            case .lowBattery: context.batteryPercent = 19
            case .heat, .heatGuardOff: context.thermalPressure = true
            case .unplugged:
                context.onPowerAdapter = false
                context.batteryPercent = 90
            }
        }
    }

    @Test(arguments: Guard.allCases) func aGuardEndsKeepAwake(_ guard: Guard) {
        let (c, e) = controller(`guard`.settings, context: `guard`.context)
        c.agentsChanged(working: true)
        closeLid(c, e)
        #expect(c.keepingAwake)
        `guard`.trip(&e.context)
        c.reevaluate(trigger: "agent check")
        if `guard` == .heatGuardOff {
            #expect(c.keepingAwake)
            #expect(e.sleepRequests == 0)
        } else {
            #expect(!c.keepingAwake)
            #expect(e.sleepRequests == 1)
            #expect(!e.sleepDisabled)
        }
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
        #expect(!e.idleSleepPrevented)
        #expect(!e.sleepDisabled)
        closeLid(c, e)
        #expect(e.sleepRequests == 1)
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

    /// The ways Sleep Steward lets go: daemon exit, turned off, uninstall.
    enum Exit: CaseIterable { case stop, turnOff, restoreDefaults }

    @Test(arguments: Exit.allCases) func everyExitReleases(_ exit: Exit) {
        let (c, e) = controller()
        c.agentsChanged(working: true)
        #expect(e.sleepDisabled)
        switch exit {
        case .stop: c.stop()
        case .turnOff: c.apply(settings: SleepStewardSettings(enabled: false))
        case .restoreDefaults: c.restoreDefaults()
        }
        #expect(!e.sleepDisabled)
        #expect(e.hibernateMode == 3)
        #expect(e.scheduled.isEmpty)
    }

    /// After an uninstall, nothing may hold the Mac awake again: no rule, app, agent or session.
    @Test func restoringDefaultsForgetsRulesAndApps() {
        let ffmpeg = WatchedApp(name: "ffmpeg", executables: ["ffmpeg"])
        let (c, e) = controller(SleepStewardSettings(rules: [Rule(power: .adapter, action: .stayAwake)],
                                                     watchedApps: [ffmpeg]))
        c.appsChanged(working: true)
        c.restoreDefaults()
        #expect(!e.sleepDisabled)
        #expect(c.settings.rules.isEmpty)
        #expect(c.settings.watchedApps.isEmpty)
        #expect(!c.appsWorking)
        e.advance(120)
        c.conditionsChanged(trigger: "test")
        e.advance(PowerController.settleDelay)
        c.agentsChanged(working: true)
        c.startSession(until: nil)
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
