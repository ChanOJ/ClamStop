import Foundation
import Testing
@testable import SleepStewardAppCore
import SleepStewardShared

@Suite struct StoreEditionTests {
    private let everything = SleepStewardSettings(
        hibernateDelayMinutes: 0, keepAwakeForAgents: true, separateBatterySettings: true,
        battery: PowerSourceProfile(enabled: true, hibernateDelayMinutes: 15),
        lowBatteryHibernation: true, lowBatteryPercent: 30, onlyWhileCharging: false,
        rules: [Rule(power: .battery, action: .sleep, hibernateDelayMinutes: 0)],
        watchedApps: [WatchedApp(name: "ffmpeg", executables: ["ffmpeg"])])

    @Test func neverHibernates() {
        let settings = everything.limitedToStoreEdition
        for onAdapter in [true, false] {
            for percent in [100, 6] {
                for session in [true, false] {
                    let context = PowerContext(onPowerAdapter: onAdapter, batteryPercent: percent)
                    let decision = SleepPolicy.decide(settings: settings, context: context,
                                                      agentsWorking: false, sessionActive: session)
                    if case .sleep(let after, _) = decision { #expect(after == nil) }
                }
            }
        }
    }

    @Test func neverStaysAwakeWithTheLidClosedOnBattery() {
        let settings = everything.limitedToStoreEdition
        let decision = SleepPolicy.decide(settings: settings, context: PowerContext(onPowerAdapter: false),
                                          agentsWorking: true, sessionActive: true, appsWorking: true)
        #expect(decision != .keepAwake)
    }

    @Test func leavesOutAgentsAndWatchedApps() {
        let settings = everything.limitedToStoreEdition
        #expect(!settings.keepAwakeForAgents)
        #expect(settings.watchedApps.isEmpty)
        #expect(settings.rules.count == 1)
    }

    @Test func forcesNothingBeforeTheUserChooses() {
        let settings = SleepStewardSettings.storeEditionFirstLaunch
        #expect(!settings.enabled)
        #expect(settings.hibernateDelayMinutes == SleepStewardSettings.never)
    }
}

/// What a `PowerEffects` gets when it implements only what is required, as the Mac App Store
/// edition's `StoreEffects` does: a Mac with a lid, no idle readings, no published hibernation mode.
@Suite struct PowerEffectsDefaultsTests {
    private final class RequiredOnly: PowerEffects {
        func now() -> Date { Date() }
        func isLidClosed() -> Bool { false }
        func requestSleep(after delay: TimeInterval) {}
        func scheduleWake(at date: Date) -> Bool { false }
        func cancelWake(at date: Date) {}
        func cancelAllOwnWakes() {}
        func currentHibernateMode() -> Int? { nil }
        func setHibernateMode(_ mode: Int) -> Bool { false }
        func run(at date: Date, _ block: @escaping () -> Void) {}
        func powerContext() -> PowerContext { PowerContext() }
        func isSleepDisabled() -> Bool { false }
        func setSleepDisabled(_ disabled: Bool) -> Bool { false }
        func setIdleSleepPrevented(_ reason: IdleSleepReason?) {}
        func setDisplaySleepPrevented(_ prevented: Bool) {}
    }

    @Test func defaults() {
        let effects = RequiredOnly()
        #expect(effects.hasLid)
        #expect(effects.publishedHibernateMode() == nil)
        #expect(effects.userIdleTime() == nil)
        #expect(effects.systemIdleSleepDelay() == nil)
        #expect(!effects.othersPreventIdleSleep())
    }
}
