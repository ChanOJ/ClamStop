@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct BatteryWarningTests {
    @Test func warnsOnceNearTheFloorThenDontSleepWaivesIt() {
        let (c, e) = controller(context: PowerContext(onPowerAdapter: false, batteryPercent: 30,
                                                         externalDisplay: true))
        c.startSession(until: nil)
        closeLid(c, e)
        #expect(c.notices.isEmpty)
        e.context.batteryPercent = 25
        c.reevaluate(trigger: "battery")
        #expect(c.notices.map(\.kind) == [.batteryWarning])
        c.reevaluate(trigger: "battery")
        #expect(c.notices.count == 1)  // once
        c.waiveBatteryFloor()
        e.context.batteryPercent = 15
        c.reevaluate(trigger: "battery")
        #expect(c.keepingAwake)  // the floor no longer ends it
        e.context.onPowerAdapter = true
        c.reevaluate(trigger: "plugged in")
        #expect(!c.batteryFloorWaived)
    }

    @Test func noWarningWithTheLidClosedAndNoScreen() {
        let (c, e) = controller(context: PowerContext(onPowerAdapter: false, batteryPercent: 24))
        c.agentsChanged(working: true)
        closeLid(c, e)
        c.reevaluate(trigger: "battery")
        #expect(!c.notices.contains { $0.kind == .batteryWarning })
    }
}
