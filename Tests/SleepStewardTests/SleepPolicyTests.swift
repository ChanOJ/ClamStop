@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct SleepPolicyTests {
    private func decide(_ s: SleepStewardSettings, _ context: PowerContext = PowerContext(), agents: Bool = false) -> LidDecision {
        SleepPolicy.decide(settings: s, context: context, agentsWorking: agents)
    }

    @Test func basics() {
        #expect(decide(SleepStewardSettings(enabled: false)) == .leaveAlone(reason: "Sleep Steward off"))
        #expect(decide(SleepStewardSettings(hibernateDelayMinutes: 5)) == .sleep(hibernateAfter: 300, reason: "lid closed"))
        #expect(decide(SleepStewardSettings(hibernateDelayMinutes: -1)) == .sleep(hibernateAfter: nil, reason: "lid closed"))
        #expect(decide(SleepStewardSettings(), agents: true) == .keepAwake)
    }

    @Test func batteryGuardsOnlyOnBattery() {
        // With the guard on, staying awake with the lid closed needs the power adapter.
        #expect(decide(SleepStewardSettings(onlyWhileCharging: true), PowerContext(onPowerAdapter: false, batteryPercent: 90), agents: true)
            == .sleep(hibernateAfter: 3600, reason: "on battery"))
        let onBattery = SleepStewardSettings(onlyWhileCharging: false)
        #expect(decide(onBattery, PowerContext(onPowerAdapter: false, batteryPercent: 19), agents: true)
            == .sleep(hibernateAfter: 3600, reason: "battery below 20 %"))
        #expect(decide(onBattery, PowerContext(onPowerAdapter: false, batteryPercent: 20), agents: true)
            == .keepAwake)
        #expect(decide(SleepStewardSettings(), PowerContext(onPowerAdapter: true, batteryPercent: 5), agents: true)
            == .keepAwake)
    }

    @Test func lowBatteryWinsOverAgents() {
        let s = SleepStewardSettings(lowBatteryHibernation: true, lowBatteryPercent: 30, onlyWhileCharging: false)
        #expect(decide(s, PowerContext(onPowerAdapter: false, batteryPercent: 30), agents: true)
            == .sleep(hibernateAfter: 0, reason: "battery at 30 %"))
        // On power adapter the level does not matter.
        #expect(decide(s, PowerContext(onPowerAdapter: true, batteryPercent: 10)) == .sleep(hibernateAfter: 3600, reason: "lid closed"))
    }
}
