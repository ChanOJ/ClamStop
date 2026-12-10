import Foundation
import Testing
@testable import SleepStewardShared

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

/// Friday 2027-01-15, 08:00 UTC (`FakeEffects` starts there).
private let friday = 6
private let saturday = 7

private let deskRule = Rule(power: .adapter, display: .connected, action: .stayAwake)
private let nightRule = Rule(time: TimeWindow(start: 23 * 60, end: 7 * 60), action: .sleep, hibernateDelayMinutes: 0)

private let desk = PowerContext(onPowerAdapter: true, externalDisplay: true)
private let onBattery = PowerContext(onPowerAdapter: false, batteryPercent: 80)

private func change(_ c: PowerController, _ e: FakeEffects, _ context: PowerContext) {
    e.context = context
    c.conditionsChanged(trigger: "test")
    e.advance(PowerController.settleDelay)
}

@Suite struct TimeWindowTests {
    @Test func sameDay() {
        let window = TimeWindow(start: 540, end: 600, days: [friday])
        #expect(window.contains(LocalTime(weekday: friday, minute: 540)))
        #expect(window.contains(LocalTime(weekday: friday, minute: 599)))
        #expect(!window.contains(LocalTime(weekday: friday, minute: 600)))
        #expect(!window.contains(LocalTime(weekday: saturday, minute: 550)))
    }

    @Test func pastMidnightBelongsToTheStartDay() {
        let window = TimeWindow(start: 1380, end: 420, days: [friday])
        #expect(window.contains(LocalTime(weekday: friday, minute: 1380)))
        #expect(window.contains(LocalTime(weekday: saturday, minute: 419)))
        #expect(!window.contains(LocalTime(weekday: saturday, minute: 420)))
        #expect(!window.contains(LocalTime(weekday: friday, minute: 100)))
        #expect(!window.contains(LocalTime(weekday: saturday, minute: 1380)))
    }

    @Test func sundayLooksBackToSaturday() {
        let window = TimeWindow(start: 1380, end: 420, days: [saturday])
        #expect(window.contains(LocalTime(weekday: 1, minute: 10)))
    }

    @Test func equalTimesCoverTheWholeDay() {
        let window = TimeWindow(start: 0, end: 0, days: [friday])
        #expect(window.contains(LocalTime(weekday: friday, minute: 1439)))
        #expect(!window.contains(LocalTime(weekday: saturday, minute: 0)))
    }
}

@Suite struct RulePolicyTests {
    private func decide(_ s: SleepStewardSettings, _ context: PowerContext) -> LidDecision {
        SleepPolicy.decide(settings: s, context: context, agentsWorking: false)
    }

    @Test func everyConditionMustHold() {
        #expect(deskRule.matches(desk))
        #expect(!deskRule.matches(PowerContext(onPowerAdapter: true)))
        #expect(!deskRule.matches(PowerContext(onPowerAdapter: false, externalDisplay: true)))
        #expect(Rule(display: .notConnected).matches(PowerContext()))
    }

    @Test func invalidOrDisabledRulesNeverMatch() {
        #expect(!Rule().matches(desk))
        #expect(!Rule(enabled: false, power: .adapter).matches(desk))
        #expect(!Rule(time: TimeWindow(start: 0, end: 0, days: [])).isValid)
        // Without a local time a time condition cannot be checked.
        #expect(!nightRule.matches(desk))
    }

    @Test func firstMatchingRuleWins() {
        let sleepAtDesk = Rule(display: .connected, action: .macOS)
        let s = SleepStewardSettings(rules: [deskRule, sleepAtDesk])
        #expect(decide(s, desk) == .keepAwake)
        #expect(decide(s, PowerContext(onPowerAdapter: false, externalDisplay: true))
            == .leaveAlone(reason: "rule: do what macOS does"))
        #expect(decide(s, PowerContext()) == .sleep(hibernateAfter: 3600, reason: "lid closed"))
    }

    @Test func ruleWinsOverTheBatterySettings() {
        let s = SleepStewardSettings(separateBatterySettings: true,
                                 battery: PowerSourceProfile(enabled: false),
                                 rules: [Rule(power: .battery, action: .sleep, hibernateDelayMinutes: 5)])
        #expect(decide(s, onBattery) == .sleep(hibernateAfter: 300, reason: "lid closed"))
    }

    @Test func masterSwitchOffIgnoresRules() {
        let s = SleepStewardSettings(enabled: false, rules: [deskRule])
        #expect(decide(s, desk) == .leaveAlone(reason: "Sleep Steward off"))
    }

    @Test func safetyGuardsWinOverStayAwake() {
        let stay = Rule(display: .connected, action: .stayAwake)
        let battery = PowerContext(onPowerAdapter: false, batteryPercent: 80, externalDisplay: true)
        #expect(decide(SleepStewardSettings(onlyWhileCharging: true, rules: [stay]), battery) == .sleep(hibernateAfter: 3600, reason: "on battery"))
        #expect(decide(SleepStewardSettings(onlyWhileCharging: false, rules: [stay]), battery) == .keepAwake)
        var hot = desk
        hot.thermalPressure = true
        #expect(decide(SleepStewardSettings(rules: [stay]), hot) == .sleep(hibernateAfter: 3600, reason: "Mac too hot"))
        let low = SleepStewardSettings(lowBatteryHibernation: true, lowBatteryPercent: 30, onlyWhileCharging: false,
                                   rules: [stay])
        var empty = battery
        empty.batteryPercent = 20
        #expect(decide(low, empty) == .sleep(hibernateAfter: 0, reason: "battery at 20 %"))
    }

    /// As the README and the spec say: a "do what macOS does" rule leaves the lid to macOS, before
    /// the low battery hibernation, menu sessions and agents.
    @Test func macOSRuleComesBeforeLowBatteryAndSessions() {
        let hands = Rule(power: .battery, action: .macOS)
        let s = SleepStewardSettings(lowBatteryHibernation: true, lowBatteryPercent: 30, onlyWhileCharging: false,
                                 rules: [hands])
        let empty = PowerContext(onPowerAdapter: false, batteryPercent: 10)
        #expect(SleepPolicy.decide(settings: s, context: empty, agentsWorking: true, sessionActive: true)
            == .leaveAlone(reason: "rule: do what macOS does"))
    }

    @Test func rulesSurviveEncoding() throws {
        let s = SleepStewardSettings(rules: [deskRule, nightRule])
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(SleepStewardSettings.self, from: data) == s)
        #expect(try JSONDecoder().decode(SleepStewardSettings.self, from: Data("{}".utf8)).rules.isEmpty)
    }
}

@Suite struct RuleKeepAwakeTests {
    @Test func theCurrentPlanSaysWhatTheGuardsLeave() {
        let stay = Rule(display: .connected, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 5, onlyWhileCharging: true, rules: [stay]), context: desk, calendar: utc)
        #expect(c.currentPlan?.action == .stayAwake)
        e.context = PowerContext(onPowerAdapter: false, batteryPercent: 80, externalDisplay: true)
        #expect(c.currentPlan?.action == .sleep)
        #expect(c.currentPlan?.hibernateDelayMinutes == 5)
        #expect(c.currentPlan?.rule?.id == stay.id)
        c.setAppRunning(false)
        #expect(c.currentPlan == nil)
    }

    @Test func screenAndPowerNeedNoSleepPrevention() {
        let (c, e) = controller(SleepStewardSettings(rules: [deskRule]), context: desk, calendar: utc)
        #expect(!e.sleepDisabled)  // macOS stays awake by itself
        closeLid(c, e)
        #expect(e.sleepRequests == 0)
        #expect(c.keepingAwake)
        #expect(!e.sleepDisabled)
    }

    @Test func withoutScreenSleepIsPreventedBeforeTheLidCloses() {
        let rule = Rule(power: .adapter, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), calendar: utc)
        c.setAppRunning(false)
        #expect(!e.sleepDisabled)
        c.setAppRunning(true)
        #expect(e.sleepDisabled)
        closeLid(c, e)
        #expect(e.sleepDisabled)
        #expect(e.sleepRequests == 0)
    }

    @Test func unpluggingTheScreenSleepsAfterItSettled() {
        let rule = Rule(display: .connected, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), context: desk, calendar: utc)
        closeLid(c, e)
        e.context = PowerContext()
        c.conditionsChanged(trigger: "test")
        #expect(e.sleepRequests == 0)
        e.advance(PowerController.settleDelay)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
        c.systemWillSleep()
        #expect(c.state.phase == .awaitingHibernation)
    }

    @Test func aScreenThatComesBackChangesNothing() {
        let rule = Rule(display: .connected, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), context: desk, calendar: utc)
        closeLid(c, e)
        e.context = PowerContext()
        c.conditionsChanged(trigger: "gone")
        e.advance(1)
        e.context = desk
        c.conditionsChanged(trigger: "back")
        e.advance(PowerController.settleDelay)
        #expect(e.sleepRequests == 0)
        #expect(c.keepingAwake)
    }

    @Test func leftToMacOSThenUnpluggedSleeps() {
        let rule = Rule(power: .adapter, action: .macOS)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), context: desk, calendar: utc)
        closeLid(c, e)
        #expect(e.sleepRequests == 0)
        change(c, e, PowerContext(onPowerAdapter: false, batteryPercent: 80, externalDisplay: true))
        #expect(e.sleepRequests == 1)
    }

    @Test func pluggingInWhileAwakeAndForcedToSleepOnceIsNotRepeated() {
        let (c, e) = controller(SleepStewardSettings(rules: [deskRule]), context: onBattery, calendar: utc)
        closeLid(c, e)
        #expect(e.sleepRequests == 1)
        c.systemWillSleep()
        c.systemDidWake()  // external keyboard, lid still closed: the user is using the Mac
        change(c, e, PowerContext(onPowerAdapter: false, batteryPercent: 70))
        #expect(e.sleepRequests == 1)
    }

    @Test func endOfTheTimeWindowSleeps() {
        let rule = Rule(time: TimeWindow(start: 8 * 60, end: 8 * 60 + 2), action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), calendar: utc)
        c.reevaluate(trigger: "app connected")
        #expect(e.sleepDisabled)
        closeLid(c, e)
        e.advance(60)
        #expect(e.sleepRequests == 0)
        e.advance(60)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
        #expect(c.notices.isEmpty)
    }

    @Test func startOfTheTimeWindowPreventsSleep() {
        let rule = Rule(time: TimeWindow(start: 8 * 60 + 1, end: 9 * 60), action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), calendar: utc)
        #expect(!e.sleepDisabled)
        e.advance(60)
        #expect(e.sleepDisabled)
        #expect(c.currentPlan?.rule?.id == rule.id)
        #expect(c.currentPlan?.action == .stayAwake)
    }

    @Test func heatEndsItAndNotifies() {
        let rule = Rule(power: .adapter, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), calendar: utc)
        closeLid(c, e)
        e.context.thermalPressure = true
        e.advance(60)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
        #expect(c.notices.map(\.reason) == [.heat])
        e.context.thermalPressure = false
        e.advance(60)
        #expect(!e.sleepDisabled)  // not again before the lid opens
    }

    @Test func noSleepPreventionDuringADarkWake() {
        let rule = Rule(power: .adapter, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), context: onBattery, calendar: utc)
        closeLid(c, e)
        c.systemWillSleep()
        e.context = PowerContext()  // plugged in while asleep
        c.systemDidWake(fullWake: false)
        e.advance(60)
        #expect(!e.sleepDisabled)
    }

    @Test func sleepNowThenWakeWithTheLidOpenAppliesTheRuleAgain() {
        let rule = Rule(power: .adapter, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), calendar: utc)
        c.sleepNow()
        #expect(!e.sleepDisabled)
        c.systemWillSleep()
        c.systemDidWake()
        #expect(e.sleepDisabled)
        #expect(c.state.phase == .idle)
    }

    @Test func appleMenuSleepWithTheLidClosedStillHibernates() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: 10, rules: [deskRule]), context: desk, calendar: utc)
        closeLid(c, e)
        c.systemWillSleep()
        #expect(e.scheduled == [e.clock.addingTimeInterval(600)])
    }

    @Test func restoringDefaultsDropsTheRules() {
        let rule = Rule(power: .adapter, action: .stayAwake)
        let (c, e) = controller(SleepStewardSettings(rules: [rule]), calendar: utc)
        c.restoreDefaults()
        e.advance(120)
        c.conditionsChanged(trigger: "test")
        e.advance(PowerController.settleDelay)
        #expect(!e.sleepDisabled)
    }

    @Test func changingSettingsWithTheLidClosedDoesNotForceSleepLater() {
        let (c, e) = controller(SleepStewardSettings(rules: [Rule(power: .adapter, action: .macOS)]), context: desk, calendar: utc)
        closeLid(c, e)
        c.apply(settings: SleepStewardSettings())
        change(c, e, desk)
        #expect(e.sleepRequests == 0)
    }
}

// MARK: Rules in the controller

@Suite struct RuleIdleSleepTests {
    /// "Stay awake when a screen is plugged in" on battery: disablesleep is held, so Sleep Steward
    /// applies macOS's idle delay itself.
    private func screenRuleOnBattery() -> (PowerController, FakeEffects) {
        var settings = SleepStewardSettings(hibernateDelayMinutes: 10)
        settings.rules = [Rule(display: .connected, action: .stayAwake)]
        settings.onlyWhileCharging = false
        let (c, e) = controller(settings, context: PowerContext(onPowerAdapter: false, batteryPercent: 80,
                                                                  externalDisplay: true))
        e.idleSleepDelay = 600
        closeLid(c, e)
        return (c, e)
    }

    @Test func sleepsAfterTheIdleDelayOfMacOS() {
        let (c, e) = screenRuleOnBattery()
        #expect(e.sleepDisabled)
        #expect(e.sleepRequests == 0)
        e.idleTime = 300
        e.advance(PowerController.idleCheckInterval)
        #expect(e.sleepRequests == 0)
        e.idleTime = 601
        e.advance(PowerController.idleCheckInterval)
        #expect(e.sleepRequests == 1)
        #expect(!e.sleepDisabled)
        c.systemWillSleep()
        #expect(c.state.phase == .awaitingHibernation)  // then hibernates as usual
    }

    @Test func anotherAppHoldingIdleSleepKeepsItAwake() {
        let (_, e) = screenRuleOnBattery()
        e.idleTime = 3600
        e.othersPreventIdle = true
        e.advance(PowerController.idleCheckInterval * 3)
        #expect(e.sleepRequests == 0)
        #expect(e.sleepDisabled)
    }

    @Test func agentsAtWorkAreNotSubjectToTheIdleDelay() {
        let (c, e) = screenRuleOnBattery()
        c.agentsChanged(working: true)
        e.idleTime = 3600
        e.advance(PowerController.idleCheckInterval * 3)
        #expect(e.sleepRequests == 0)
    }
}

@Suite struct RuleControllerTests {
    @Test func batteryProfileDelay() {
        let s = SleepStewardSettings(hibernateDelayMinutes: 120, separateBatterySettings: true,
                                 battery: PowerSourceProfile(enabled: true, hibernateDelayMinutes: 5))
        let (c, e) = controller(s, context: PowerContext(onPowerAdapter: false, batteryPercent: 80))
        closeLid(c, e)
        c.systemWillSleep()
        #expect(e.scheduled == [e.clock.addingTimeInterval(300)])
    }

    @Test func powerAdapterProfileDelay() {
        let s = SleepStewardSettings(hibernateDelayMinutes: 120, separateBatterySettings: true,
                                 battery: PowerSourceProfile(enabled: true, hibernateDelayMinutes: 5))
        let (c, e) = controller(s, context: PowerContext(onPowerAdapter: true))
        closeLid(c, e)
        c.systemWillSleep()
        #expect(e.scheduled == [e.clock.addingTimeInterval(7200)])
    }

    @Test func offOnPowerAdapter() {
        let s = SleepStewardSettings(separateBatterySettings: true, onPowerAdapterEnabled: false)
        let (c, e) = controller(s, context: PowerContext(onPowerAdapter: true))
        closeLid(c, e)
        #expect(e.sleepRequests == 0)
        c.systemWillSleep()  // macOS sleeps by itself (no display): no hibernation either
        #expect(e.scheduled.isEmpty)
    }

    @Test func lowBatteryHibernatesAtOnce() {
        let s = SleepStewardSettings(hibernateDelayMinutes: 60, lowBatteryHibernation: true, lowBatteryPercent: 15)
        let (c, e) = controller(s, context: PowerContext(onPowerAdapter: false, batteryPercent: 12))
        closeLid(c, e)
        #expect(e.hibernateMode == 25)
        #expect(c.state.phase == .hibernating)
    }

    @Test func lowBatteryIgnoresTestOverride() {
        let s = SleepStewardSettings(hibernateDelayMinutes: 60, lowBatteryHibernation: true, lowBatteryPercent: 15)
        let (c, e) = controller(s, context: PowerContext(onPowerAdapter: false, batteryPercent: 12))
        c.delayOverride = 120
        closeLid(c, e)
        #expect(c.state.phase == .hibernating)
    }

    @Test func hibernateNowWithTheLidOpen() {
        let (c, e) = controller(SleepStewardSettings(hibernateDelayMinutes: SleepStewardSettings.never))
        c.hibernateNow()
        #expect(e.hibernateMode == 25)
        #expect(c.state.phase == .hibernating)
        #expect(e.sleepRequests == 1)
        c.systemWillSleep()
        e.advance(600)
        c.systemDidWake()
        #expect(e.hibernateMode == 3)
        #expect(c.state.phase == .idle)
    }
}
