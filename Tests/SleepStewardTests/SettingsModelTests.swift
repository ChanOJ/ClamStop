@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct SettingsModelTests {
    @Test func oldSettingsFileMigrates() throws {
        let old = Data(#"{"enabled":false,"hibernateDelayMinutes":10,"agentMaxHours":8,"displayExceptions":["A"]}"#.utf8)
        let s = try JSONDecoder().decode(SleepStewardSettings.self, from: old)
        #expect(!s.enabled)
        #expect(s.hibernateDelayMinutes == 10)
        #expect(s.keepAwakeForAgents)
        #expect(s.maxAwakeHours == 0)
        #expect(!s.separateBatterySettings)
        #expect(s.batteryFloorPercent == 20)
        #expect(s.heatGuard)
        #expect(!s.onlyWhileCharging)  // off by default since 2026-11-29
    }

    @Test func roundTrip() throws {
        let s = SleepStewardSettings(hibernateDelayMinutes: 5, separateBatterySettings: true,
                                 battery: PowerSourceProfile(enabled: false, hibernateDelayMinutes: 0),
                                 lowBatteryHibernation: true, lowBatteryPercent: 20, batteryFloorPercent: 30,
                                 heatGuard: false, onlyWhileCharging: false, maxAwakeHours: 4)
        #expect(try JSONDecoder().decode(SleepStewardSettings.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test func batteryFloorCanBeTurnedOff() throws {
        let off = SleepStewardSettings(batteryFloorPercent: SleepStewardSettings.noBatteryFloor, onlyWhileCharging: false)
        #expect(off.batteryFloorPercent == 0)
        let saved = try JSONDecoder().decode(SleepStewardSettings.self, from: JSONEncoder().encode(off))
        #expect(saved.batteryFloorPercent == 0)
        let empty = PowerContext(onPowerAdapter: false, batteryPercent: 1)
        #expect(SleepPolicy.decide(settings: off, context: empty, agentsWorking: true) == .keepAwake)
    }

    @Test func batteryFloorHasAMinimum() {
        #expect(SleepStewardSettings(batteryFloorPercent: 1).batteryFloorPercent == 5)
    }

    @Test func olderStatusDecodes() throws {
        let old = Data(#"{"version":"0.1.0","settings":{"enabled":true,"hibernateDelayMinutes":10},"phase":"idle","lidClosed":false,"sleepDisabled":false}"#.utf8)
        let status = try #require(DaemonStatus.decode(old))
        #expect(status.agents == nil)
        #expect(status.settings.hibernateDelayMinutes == 10)
    }
}
