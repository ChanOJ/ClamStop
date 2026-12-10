@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

/// "Stay awake" sessions (spec C1, C2).
@Suite struct StayAwakeSessionTests {
    @Test func sessionPreventsIdleSleepAndHoldsTheLid() {
        let (c, e) = controller()
        c.startSession(until: nil)
        #expect(e.idleSleepPrevented)
        #expect(e.sleepDisabled)  // before the lid closes
        closeLid(c, e)
        #expect(e.sleepRequests == 0)
        #expect(c.keepingAwake)
        c.stopSession()
        #expect(!e.idleSleepPrevented)
        #expect(!e.sleepDisabled)
        #expect(e.sleepRequests == 1)  // lid closed: sleep as usual
    }

    @Test func sessionEndsAtItsTime() {
        let (c, e) = controller()
        c.startSession(until: e.clock.addingTimeInterval(1800))
        e.advance(1799)
        #expect(c.session != nil)
        e.advance(2)
        #expect(c.session == nil)
        #expect(!e.idleSleepPrevented)
    }

    @Test func onBatteryTheLidClosedHoldNeedsTheAdapterWithTheGuard() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, onlyWhileCharging: true),
                                   context: PowerContext(onPowerAdapter: false, batteryPercent: 80))
        c.startSession(until: nil)
        #expect(e.idleSleepPrevented)  // lid open: idle sleep only
        #expect(!e.sleepDisabled)
        closeLid(c, e)
        #expect(e.sleepRequests == 1)
        c.systemWillSleep()
        #expect(c.session == nil)  // any sleep ends the session
    }

    @Test func batteryFloorLeavesALidOpenSessionAlone() {
        // A closed-lid guard: with the lid open the session runs on (user's call, 2026-11-29).
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, batteryFloorPercent: 20),
                                   context: PowerContext(onPowerAdapter: false, batteryPercent: 50))
        c.startSession(until: nil)
        e.context.batteryPercent = 19
        e.advance(PowerController.sessionCheckInterval)
        #expect(c.session != nil)
        #expect(e.idleSleepPrevented)
    }

    @Test func sleepNowEndsTheSession() {
        let (c, e) = controller()
        c.startSession(until: nil)
        c.sleepNow()
        #expect(c.session == nil)
        #expect(!e.sleepDisabled)
        #expect(e.sleepRequests == 1)
    }

    @Test func openingTheLidKeepsTheSession() {
        let (c, e) = controller()
        c.startSession(until: nil)
        closeLid(c, e)
        e.lidClosed = false
        c.lidChanged(closed: false)
        #expect(c.session != nil)
        #expect(e.idleSleepPrevented)
        #expect(e.sleepDisabled)
    }
}
