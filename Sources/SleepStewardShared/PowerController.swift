import Foundation

/// Side effects of the power state machine (IOKit, pmset, timers), injected so the logic
/// can be tested without touching the real machine.
public protocol PowerEffects: AnyObject {
    func now() -> Date
    func isLidClosed() -> Bool
    /// Ask the system to sleep now (after `delay` seconds), even with "prevent sleep" assertions.
    func requestSleep(after delay: TimeInterval)
    /// Schedule a wake at `date`. Returns false if it could not be scheduled.
    func scheduleWake(at date: Date) -> Bool
    func cancelWake(at date: Date)
    /// Cancel every wake scheduled by Sleep Steward, including ones lost after a crash.
    func cancelAllOwnWakes()
    func currentHibernateMode() -> Int?
    @discardableResult func setHibernateMode(_ mode: Int) -> Bool
    /// Run `block` on the controller's queue at `date` (wall clock: counts time asleep).
    func run(at date: Date, _ block: @escaping () -> Void)
    /// Power source, battery, displays, thermal state.
    func powerContext() -> PowerContext
    /// `pmset disablesleep` is set (by anyone).
    func isSleepDisabled() -> Bool
    /// `pmset -a disablesleep 0|1`: the only switch that also stops the lid-close (clamshell)
    /// sleep of a Mac without external display.
    @discardableResult func setSleepDisabled(_ disabled: Bool) -> Bool
    /// Hold a "prevent idle sleep" power assertion named after the reason (lid open, or during a
    /// session), or release it (nil).
    func setIdleSleepPrevented(_ reason: IdleSleepReason?)
    /// Hold or release a "prevent display sleep" assertion (session with the screens kept on).
    func setDisplaySleepPrevented(_ prevented: Bool)
    /// Seconds since the last keyboard, mouse or trackpad event; nil when unknown.
    func userIdleTime() -> TimeInterval?
    /// The idle sleep delay macOS uses on the current power source, in seconds; nil for never
    /// or unknown.
    func systemIdleSleepDelay() -> TimeInterval?
    /// Another process holds an assertion that stops macOS's idle sleep.
    func othersPreventIdleSleep() -> Bool
    /// A portable Mac (lid, internal battery). A desktop Mac has no lid: every sleep is left
    /// alone, so delayed hibernation follows any sleep there.
    var hasLid: Bool { get }
    /// `hibernatemode` as macOS publishes it, read without running `pmset` (safe while the Mac
    /// goes to sleep); nil when unknown.
    func publishedHibernateMode() -> Int?
}

public extension PowerEffects {
    func userIdleTime() -> TimeInterval? { nil }
    func systemIdleSleepDelay() -> TimeInterval? { nil }
    func othersPreventIdleSleep() -> Bool { false }
    var hasLid: Bool { true }
    func publishedHibernateMode() -> Int? { nil }
}

/// Why an idle-sleep assertion is held; the raw value ends its name in `pmset -g assertions`.
public enum IdleSleepReason: String, Sendable {
    case session = "Stay awake session"
    case agents = "AI agents at work"
    case apps = "Watched apps at work"
}

public protocol StateStore: AnyObject {
    func load() -> PersistedState
    func save(_ state: PersistedState)
}

/// Lid close -> sleep, then delayed hibernation:
/// on sleep with the lid closed, schedule a wake after the delay; on that wake with the lid still
/// closed, set `hibernatemode 25` and sleep again; on any user wake, restore `hibernatemode` and
/// cancel the pending wake. Not thread-safe: call everything from one serial queue.
///
/// Verified on Apple Silicon (2026-11-26): the scheduled wake is a *dark* wake (display off) and
/// dark wakes send no sleep/wake notification to `IORegisterForSystemPower` clients. So the
/// deadline is also checked by a wall-clock timer and on the clamshell messages that dark wakes
/// emit (`deadlineCheck`), and `awake` only tracks full (user) wakes.
public final class PowerController {
    /// A wake this close to the scheduled date counts as the scheduled one (wakes can be coalesced).
    public static let wakeTolerance: TimeInterval = 60
    /// If the Mac is still awake this long after asking to hibernate, give up and restore.
    public static let hibernationTimeout: TimeInterval = 120
    /// Grace period after the deadline before deciding an early wake was a real user session.
    public static let missedDeadlineGrace: TimeInterval = 120
    /// Pause between a wake and the re-sleep into hibernation, to let the wake settle.
    public static let resleepDelay: TimeInterval = 1
    /// The hibernation wake of a lid closed while the Mac is already going to sleep: not sooner
    /// (an immediate hibernation then waits this long).
    static let asleepHibernationMinimum: TimeInterval = 60
    /// A full-wake notification this soon after starting hibernation is the same wake, not a
    /// wake from hibernation (the deadline timer can fire before the notification arrives).
    public static let sameWakeWindow: TimeInterval = 30

    public private(set) var settings: SleepStewardSettings
    public private(set) var state: PersistedState
    /// The daemon's `--delay-seconds` flag, for development runs and manual tests: delay in seconds
    /// instead of the hibernation delay (except "immediately").
    public var delayOverride: TimeInterval?
    /// Sleep log: called on each lid, sleep, wake and agent event.
    public var record: (SleepEvent.Kind, String?) -> Void = { _, _ in }
    /// An AI agent session holds a lease (see `AgentTracker`).
    public private(set) var agentsWorking = false
    /// A watched app works (see `AppTracker`).
    public private(set) var appsWorking = false
    /// The lid is closed and the Mac stays awake (agents, apps, session or rule).
    public private(set) var keepingAwake = false
    /// An idle-sleep assertion is held: a Stay Awake session, or, with the lid open, agents or
    /// watched apps at work (the Safety guards apply to a closed lid only).
    public private(set) var idleSleepPrevented = false
    /// `disablesleep` also stops macOS's idle sleep: while it is held for a stay-awake rule alone,
    /// Sleep Steward applies macOS's idle delay itself (`idleCheck`).
    private var idleCheckGeneration = 0
    /// Sleep was asked after the idle delay: do not take `disablesleep` again before it happens.
    /// A sleep Sleep Steward asked for is on its way: holding `disablesleep` again for agents or apps
    /// would make `pmset sleepnow` fail (Sleep Now with an agent working, seen 2026-12-04).
    private var sleepPending = false
    private var sleepPendingGeneration = 0
    private var idleCheckScheduled = false
    public static let idleCheckInterval: TimeInterval = 60
    /// Warn this many points above the battery floor.
    public static let batteryWarningMargin = 5
    /// "Don't Sleep" in the battery warning: the floor is ignored until the power adapter is
    /// connected or Sleep Steward stops keeping the Mac awake.
    public private(set) var batteryFloorWaived = false
    private var batteryWarned = false
    public private(set) var lastLidDecision: String?
    /// "Stay awake" session from the menu (spec C1, C2), nil when none runs.
    public private(set) var session: StayAwakeSession?
    /// The Sleep Steward app runs. While it does not, Sleep Steward does nothing: macOS decides as if
    /// it were not installed (set by the daemon, which watches the app's process).
    public private(set) var appRunning = true
    /// Recent notices for the app's notifications (spec H5), oldest first.
    public private(set) var notices: [Notice] = []
    /// How often a session checks the battery floor while the lid is open.
    public static let sessionCheckInterval: TimeInterval = 60
    /// Wait after a power or display change before acting: a screen can drop for a moment.
    public static let settleDelay: TimeInterval = 5
    /// Watchdog (spec E4): while Sleep Steward holds sleep off, the app must report this often...
    public static let heartbeatCheckInterval: TimeInterval = 5
    /// ... and counts as stuck after this many checks without a report (30 s awake). Checks are
    /// counted, not the time elapsed: time asleep or in dark wakes never counts.
    public static let missedHeartbeatLimit = 6
    /// Called when the watchdog gives up on the app.
    public var onAppUnresponsive: () -> Void = {}
    /// The app runs but stopped reporting; its next report makes Sleep Steward active again.
    public private(set) var appUnresponsive = false
    /// Local time of the rules' time windows.
    public var calendar = Calendar.autoupdatingCurrent
    /// The last thermal level reported, nil before the first one.
    public private(set) var thermalLevel: ThermalLevel?

    private let effects: PowerEffects
    private let store: StateStore
    private let log: (String) -> Void
    private var lastLidClosed = false
    /// Fully awake (user wake). Dark wakes leave it false.
    private var awake = true
    private var hibernationStartedAt: Date?
    private var hibernationGeneration = 0
    /// Incremented on each sleep; lets timers know whether a sleep happened since they were armed.
    private var sleepGeneration = 0
    /// Hibernation delay chosen when the lid closed, used when the sleep comes (nil = decide then).
    private var plannedDelay: TimeInterval??
    /// Delay of the last scheduled hibernation wake, to reschedule it.
    private var lastDelay: TimeInterval = 0
    private var keepAwakeSince: Date?
    private var keepAwakeGeneration = 0
    /// Staying awake for agents ended early (time limit, heat, battery): no more until the lid opens.
    private var keepAwakeReleased = false
    private var sessionGeneration = 0
    private var conditionsGeneration = 0
    /// The running app has reported at least once (never in the daemon's foreground test mode).
    private var appReports = false
    private var heartbeatSinceCheck = false
    private var missedHeartbeats = 0
    private var watchdogArmed = false
    private var ruleClockGeneration = 0
    /// What was decided for the lid closed now; nil when the lid is open, after a sleep, or when
    /// the user changed something since. A change of conditions only puts the Mac to sleep (or
    /// holds it awake) when this says Sleep Steward had let it run.
    private var lidClosedDecision: LidDecision?

    public init(settings: SleepStewardSettings, effects: PowerEffects, store: StateStore,
                log: @escaping (String) -> Void = { _ in }) {
        self.settings = settings
        self.effects = effects
        self.store = store
        self.log = log
        self.state = store.load()
    }

    private var agentTimeUp: Bool {
        if keepAwakeReleased { return true }
        guard let since = keepAwakeSince, settings.maxAwakeHours > 0 else { return false }
        return effects.now().timeIntervalSince(since) >= TimeInterval(settings.maxAwakeHours * 3600)
    }

    /// Power, battery, screen and local time, now.
    private func context() -> PowerContext {
        var context = effects.powerContext()
        context.time = LocalTime(date: effects.now(), calendar: calendar)
        return context
    }

    /// What closing the lid does now, sessions and agents aside: the settings or the rule that
    /// applies, after the Safety guards. nil while Sleep Steward is off or inactive.
    public var currentPlan: LidPlan? {
        guard appRunning, settings.enabled else { return nil }
        let context = context()
        var plan = settings.lidPlan(for: context)
        switch SleepPolicy.decide(settings: settings, context: context, agentsWorking: false) {
        case .keepAwake:
            plan.action = .stayAwake
        case .leaveAlone:
            plan.action = .macOS
        case .sleep(let after, _):
            plan.action = .sleep
            plan.hibernateDelayMinutes = after.map { Int($0 / 60) } ?? SleepStewardSettings.never
        }
        return plan
    }

    /// What to do with the lid closed, now.
    /// The settings the guards use: without the battery floor while the user waived it.
    private var guardSettings: SleepStewardSettings {
        guard batteryFloorWaived else { return settings }
        var waived = settings
        waived.batteryFloorPercent = SleepStewardSettings.noBatteryFloor
        return waived
    }

    public func decide(agentsWorking working: Bool? = nil, mayStayAwake: Bool = true) -> LidDecision {
        guard appRunning else { return .leaveAlone(reason: "app not running") }
        return SleepPolicy.decide(settings: guardSettings, context: context(),
                           agentsWorking: working ?? agentsWorking, sessionActive: session != nil,
                           agentTimeUp: agentTimeUp, mayStayAwake: mayStayAwake, appsWorking: appsWorking)
    }

    // MARK: Lifecycle

    /// Daemon start. The Mac is awake, so any leftover from a previous run is stale: clean it up.
    public func start() {
        lastLidClosed = effects.isLidClosed()
        awake = true
        if state != PersistedState() {
            log("start: cleaning up previous state \(state)")
        }
        effects.cancelAllOwnWakes()
        restoreHibernateMode()
        releaseSleepPrevention()
        idleSleepPrevented = false
        effects.setIdleSleepPrevented(nil)
        effects.setDisplaySleepPrevented(false)
        update(phase: .idle, pendingWake: nil)
        scheduleRuleClock()
    }

    /// Daemon exit (SIGTERM, unregister): leave the system as it was.
    public func stop() {
        ruleClockGeneration += 1
        conditionsGeneration += 1
        cancelPendingWake()
        effects.cancelAllOwnWakes()
        restoreHibernateMode()
        stopKeepingAwake()
        endSession(reason: "daemon stopping")
        releaseSleepPrevention()
        update(phase: .idle, pendingWake: nil)
    }

    /// Uninstall: undo what Sleep Steward changed (its `hibernatemode`, wakes and `disablesleep`). A
    /// `hibernatemode` chosen by the person, or the Mac's own default, stays.
    public func restoreDefaults() {
        // Nothing may change the Mac again before the daemon is removed.
        settings.enabled = false
        settings.rules = []
        settings.watchedApps = []
        appsWorking = false
        ruleClockGeneration += 1
        conditionsGeneration += 1
        cancelPendingWake()
        effects.cancelAllOwnWakes()
        restoreHibernateMode()
        stopKeepingAwake()
        endSession(reason: "defaults restored")
        releaseSleepPrevention()
        update(phase: .idle, pendingWake: nil)
        log("defaults restored: changes undone, wakes cancelled")
    }

    public func apply(settings newSettings: SleepStewardSettings) {
        settings = newSettings
        // Settings only change while awake (XPC); drop any hibernation plan made with old values.
        if state.phase != .idle {
            cancelPendingWake()
            restoreHibernateMode()
            update(phase: .idle, pendingWake: nil)
        }
        // The user is changing settings: do not put the Mac to sleep under their hands.
        lidClosedDecision = nil
        scheduleRuleClock()
        reevaluate(trigger: "settings changed")
    }

    // MARK: Conditions (rules and power source)

    /// The power source or the external screen changed: look again once it has settled.
    public func conditionsChanged(trigger: String) {
        conditionsGeneration += 1
        let generation = conditionsGeneration
        effects.run(at: effects.now().addingTimeInterval(Self.settleDelay)) { [weak self] in
            guard let self, self.conditionsGeneration == generation else { return }
            self.evaluateConditions(trigger: trigger)
        }
    }

    /// The thermal level, at the start and then at each change: logged, noted in the journal while
    /// the Mac stays awake with the lid closed, and the heat guard looks again (spec E2).
    public func thermalChanged(_ level: ThermalLevel) {
        guard level != thermalLevel else { return }
        let first = thermalLevel == nil
        thermalLevel = level
        log("thermal level \(level.rawValue)")
        guard !first else { return }
        if awake, keepingAwake, effects.isLidClosed() { record(.thermalChanged, level.rawValue) }
        conditionsChanged(trigger: "thermal level changed")
    }

    /// Apply the current conditions: sessions and keep-awake first (`reevaluate`), then a Mac that
    /// Sleep Steward had left running with the lid closed.
    private func evaluateConditions(trigger: String) {
        reevaluate(trigger: trigger)
        guard effects.isLidClosed(), awake, state.phase == .idle, !keepingAwake,
              case .leaveAlone = lidClosedDecision else { return }
        let decision = decide()
        if case .leaveAlone = decision { return }
        lastLidDecision = decision.summary
        log("\(trigger), lid closed: \(decision.summary)")
        act(on: decision)
    }

    /// While there are rules, look at the time windows and the guards at the start of each minute.
    private func scheduleRuleClock() {
        ruleClockGeneration += 1
        guard settings.rules.contains(where: \.enabled) else { return }
        let generation = ruleClockGeneration
        let nextMinute = (effects.now().timeIntervalSince1970 / 60).rounded(.down) * 60 + 60
        effects.run(at: Date(timeIntervalSince1970: nextMinute)) { [weak self] in
            guard let self, self.ruleClockGeneration == generation else { return }
            self.evaluateConditions(trigger: "rule clock")
            self.scheduleRuleClock()
        }
    }

    // MARK: Events

    public func lidChanged(closed: Bool) {
        defer { lastLidClosed = closed }
        if closed && lastLidClosed {
            // Repeated "closed" messages come with dark wakes, including the scheduled one.
            deadlineCheck(trigger: "lid message")
            return
        }
        if !closed {
            if lastLidClosed { record(.lidOpened, nil) }
            keepAwakeReleased = false
            if keepingAwake {
                log("lid opened: no longer keeping awake")
                stopKeepingAwake()
            }
            plannedDelay = nil
            lidClosedDecision = nil
            // Lid opened while awake (after an early lid-closed wake): the user is here.
            if lastLidClosed, awake, state.phase == .awaitingHibernation {
                log("lid opened while awake: cancelling hibernation")
                endHibernationPlan()
            }
            updateSleepPrevention()
            return
        }
        guard !lastLidClosed else { return }  // react only to open -> closed
        record(.lidClosed, nil)
        if !awake {
            // Closed after "will sleep" (Sleep Now, then the lid; MacBook 2026-12-11): the sleep is
            // under way and its return from a dark wake sends no "will sleep", so nothing is kept
            // awake and the hibernation is planned now.
            log("lid closed while going to sleep")
            lidClosedDecision = nil
            guard settings.enabled, appRunning, state.phase == .idle else { return }
            planHibernation(planned: nil, minimum: Self.asleepHibernationMinimum)
            return
        }
        let decision = decide()
        lastLidDecision = decision.summary
        log("lid closed: \(decision.summary)")
        act(on: decision)
    }

    /// AI agents started or stopped working (`AgentTracker.isWorking`).
    public func agentsChanged(working: Bool) {
        guard working != agentsWorking else { return }
        agentsWorking = working
        reevaluate(trigger: working ? "agents working" : "agents done")
    }

    /// Watched apps started or stopped working (`AppTracker.isWorking`).
    public func appsChanged(working: Bool) {
        guard working != appsWorking else { return }
        appsWorking = working
        reevaluate(trigger: working ? "apps working" : "apps done")
    }

    /// Check the decision again: agents, battery, heat or settings changed, or the time limit
    /// passed. Called on agent events and on each agent probe tick.
    public func reevaluate(trigger: String) {
        checkBatteryWarning()
        // The battery floor (spec E1) is a closed-lid guard, like the others (user's call,
        // 2026-11-29): with the lid open, a session runs until its end or a sleep.
        updateSleepPrevention()
        guard keepingAwake else { return }
        guard effects.isLidClosed() else {
            stopKeepingAwake()
            return
        }
        let decision = decide()
        guard decision != .keepAwake else { return }
        lastLidDecision = decision.summary
        log("\(trigger), lid closed: \(decision.summary)")
        // Do not stay awake again before the lid opens: agents or apps keep working, or a guard
        // stopped it.
        if case .sleep(_, let reason) = decision,
           agentsWorking || appsWorking || Notice.Reason(decisionReason: reason) != nil {
            keepAwakeReleased = true
        }
        if case .sleep(_, let reason) = decision {
            endSession(reason: reason)
            if let guardReason = Notice.Reason(decisionReason: reason) {
                notify(.safetyStop, guardReason, value: noticeValue(for: guardReason))
            }
        }
        stopKeepingAwake()
        record(.keepAwakeEnded, keepAwakeEnd(decision, trigger: trigger).rawValue)
        act(on: decision)
    }

    /// "Sleep Now" from the menu: also works while staying awake for agents (`disablesleep`
    /// would block the Apple menu's Sleep). With the lid closed, hibernation follows as usual.
    public func sleepNow() {
        log("sleep now requested")
        endSession(reason: "sleep now")
        if keepingAwake {
            keepAwakeReleased = true
            stopKeepingAwake()
        }
        holdOffUntilSleep()
        releaseSleepPrevention()
        effects.requestSleep(after: 0)
    }

    /// No `disablesleep` until the sleep Sleep Steward asks for happens; if it does not within 30 s,
    /// hold again as before.
    private func holdOffUntilSleep() {
        sleepPending = true
        sleepPendingGeneration += 1
        let generation = sleepPendingGeneration
        effects.run(at: effects.now().addingTimeInterval(30)) { [weak self] in
            guard let self, self.sleepPendingGeneration == generation, self.sleepPending else { return }
            self.sleepPending = false
            self.updateSleepPrevention()
        }
    }

    /// "Hibernate Now" from the menu (full edition): save memory to disk and power off now.
    public func hibernateNow() {
        log("hibernate now requested")
        endSession(reason: "hibernate now")
        if keepingAwake {
            keepAwakeReleased = true
            stopKeepingAwake()
        }
        cancelPendingWake()
        update(phase: .idle, pendingWake: nil)
        holdOffUntilSleep()
        act(on: .sleep(hibernateAfter: 0, reason: "hibernate now"))
    }

    private func keepAwakeEnd(_ decision: LidDecision, trigger: String) -> KeepAwakeEnd {
        if !appRunning { return appUnresponsive ? .appUnresponsive : .appQuit }
        guard case .sleep(_, let reason) = decision else { return .changed }
        if let guardReason = Notice.Reason(decisionReason: reason),
           let end = KeepAwakeEnd(rawValue: guardReason.rawValue) {
            return end
        }
        if trigger == "agents done" || trigger == "apps done" { return .finished }
        return trigger.hasPrefix("session") ? .sessionEnded : .changed
    }

    private var keepAwakeReason: KeepAwakeReason {
        if session != nil { return .session }
        if settings.keepAwakeForAgents && agentsWorking { return .agents }
        return appsWorking ? .apps : .rule
    }

    private func act(on decision: LidDecision) {
        lidClosedDecision = appRunning && settings.enabled && effects.isLidClosed() ? decision : nil
        switch decision {
        case .leaveAlone:
            plannedDelay = nil
            updateSleepPrevention()
        case .keepAwake:
            startKeepingAwake()
        case .sleep(let after, _):
            // The override (`--delay-seconds`) never delays an immediate hibernation.
            let delay: TimeInterval? = after == 0 ? 0 : (delayOverride ?? after)
            plannedDelay = .some(delay)
            releaseSleepPrevention()  // pmset sleepnow does nothing while disablesleep is set
            updateIdleSleepPrevention()
            if delay == 0, state.phase == .idle {
                // Switch to hibernatemode 25 before the lid-close sleep. Not in systemWillSleep:
                // pmset there would wait on powerd, which waits on our reply.
                hibernate(after: 0)
            } else {
                effects.requestSleep(after: 0)
            }
        }
    }

    private func startKeepingAwake() {
        guard !keepingAwake else { return }
        keepingAwake = true
        keepAwakeSince = effects.now()
        keepAwakeGeneration += 1
        updateSleepPrevention()
        armWatchdog()
        record(.keptAwake, keepAwakeReason.rawValue)
        let hours = settings.maxAwakeHours
        guard hours > 0 else { return }
        let generation = keepAwakeGeneration
        effects.run(at: effects.now().addingTimeInterval(TimeInterval(hours * 3600))) { [weak self] in
            guard let self, self.keepAwakeGeneration == generation else { return }
            self.reevaluate(trigger: "time limit")
        }
    }

    private func stopKeepingAwake() {
        keepingAwake = false
        keepAwakeSince = nil
        keepAwakeGeneration += 1
    }

    /// Hold `disablesleep` while agents or watched apps work, a session runs or a rule says to stay awake, and
    /// closing the lid would keep the Mac awake: it must already be set when the lid closes, or a
    /// Mac without external display sleeps at once (clamshell sleep happens before Sleep Steward hears
    /// about the lid). A rule alone needs nothing with a screen and the power adapter: macOS then
    /// stays awake by itself. Never taken during a dark wake with the lid closed.
    private func updateSleepPrevention() {
        var want = false
        if state.phase == .idle, awake || !effects.isLidClosed(), decide() == .keepAwake {
            let context = context()
            want = (settings.keepAwakeForAgents && agentsWorking) || appsWorking || session != nil
                || !(context.externalDisplay && context.onPowerAdapter)
        }
        if sleepPending { want = false }
        if want { preventSleep() } else { releaseSleepPrevention() }
        updateIdleCheck()
        updateIdleSleepPrevention()
        effects.setDisplaySleepPrevented(session != nil && settings.keepScreensOn)
    }

    /// Held for a stay-awake rule alone (no session, agents or apps): nothing asked to stay
    /// awake beyond what macOS would do with a screen and the power adapter.
    private var holdingForRuleAlone: Bool {
        state.sleepDisabledBySleepSteward == true && session == nil && !appsWorking
            && !(settings.keepAwakeForAgents && agentsWorking)
    }

    /// Starts the checks once; later calls leave a scheduled check alone (frequent re-evaluations
    /// must not keep pushing it back).
    private func updateIdleCheck() {
        guard holdingForRuleAlone, awake else {
            if idleCheckScheduled { idleCheckGeneration += 1 }
            idleCheckScheduled = false
            return
        }
        if !idleCheckScheduled { scheduleIdleCheck() }
    }

    private func scheduleIdleCheck() {
        idleCheckGeneration += 1
        idleCheckScheduled = true
        let generation = idleCheckGeneration
        effects.run(at: effects.now().addingTimeInterval(Self.idleCheckInterval)) { [weak self] in
            guard let self, self.idleCheckGeneration == generation else { return }
            self.idleCheckScheduled = false
            self.idleCheck()
        }
    }

    /// Sleep like macOS would after its idle delay, unless another app holds idle sleep off.
    private func idleCheck() {
        guard holdingForRuleAlone, awake, state.phase == .idle else { return }
        if let delay = effects.systemIdleSleepDelay(), let idle = effects.userIdleTime(), idle >= delay,
           !effects.othersPreventIdleSleep() {
            log("idle for \(Int(idle / 60)) min (macOS sleeps after \(Int(delay / 60)) min): sleeping")
            holdOffUntilSleep()
            releaseSleepPrevention()
            effects.requestSleep(after: 0)
            return
        }
        scheduleIdleCheck()
    }

    private func updateIdleSleepPrevention() {
        let agents = settings.keepAwakeForAgents && agentsWorking
        let work = appRunning && settings.enabled && (agents || appsWorking)
        let reason: IdleSleepReason? = session != nil ? .session
            : work && awake && !effects.isLidClosed() ? (agents ? .agents : .apps) : nil
        let prevent = reason != nil
        if prevent != idleSleepPrevented {
            log(prevent ? "idle sleep prevented (\(session != nil ? "session" : "work with the lid open"))"
                : "idle sleep allowed")
        }
        idleSleepPrevented = prevent
        effects.setIdleSleepPrevented(reason)
    }

    /// Set `disablesleep 1`, unless something else did; recorded before it is set, so that a
    /// restart releases it.
    private func preventSleep() {
        guard state.sleepDisabledBySleepSteward != true else { return }
        if effects.isSleepDisabled() {
            log("disablesleep already set by something else: leaving it alone")
            return
        }
        // Recorded first: a daemon that dies in between still releases it at its next start.
        state.sleepDisabledBySleepSteward = true
        store.save(state)
        // A failed check can still leave it set: then it stays recorded, to be released.
        guard effects.setSleepDisabled(true) || effects.isSleepDisabled() else {
            state.sleepDisabledBySleepSteward = nil
            store.save(state)
            log("could not set disablesleep 1")
            return
        }
        armWatchdog()
        let why = session != nil ? "stay awake session" : agentsWorking ? "agents working"
            : appsWorking ? "apps working" : "rule"
        log("disablesleep 1 (\(why))")
    }

    private func releaseSleepPrevention() {
        guard state.sleepDisabledBySleepSteward == true else { return }
        guard effects.setSleepDisabled(false) else {
            log("could not set disablesleep 0")
            return
        }
        state.sleepDisabledBySleepSteward = nil
        store.save(state)
        log("disablesleep 0")
    }

    public func systemWillSleep() {
        awake = false
        // `sleepPending` stays until the wake: macOS can say "will sleep" and still not sleep
        // (seen on a Mac mini when the display turns off), and disablesleep set again in
        // between would stop the sleep that Sleep Now asked for.
        idleCheckGeneration += 1
        idleCheckScheduled = false
        sleepGeneration += 1
        // In `hibernatemode 25` (the person's choice), macOS writes memory to disk and cuts the
        // power at every sleep: journaled as a hibernation, like the ones Sleep Steward asks for
        // (journal, sleep report). Its own are journaled when they start.
        if state.phase != .hibernating, effects.publishedHibernateMode() == HibernateMode.hibernate {
            record(.hibernate, nil)
        }
        record(.sleep, nil)
        let planned = plannedDelay
        plannedDelay = nil
        lidClosedDecision = nil
        endSession(reason: "Mac going to sleep")
        if keepingAwake {
            log("will sleep while keeping awake")
            stopKeepingAwake()
        }
        guard settings.enabled, appRunning else { return }
        switch state.phase {
        case .hibernating:
            log("will sleep: going into hibernation")
        case .awaitingHibernation:
            if let wake = state.pendingWake, wake > effects.now() {
                log("will sleep: hibernation wake still pending at \(wake)")
                return
            }
            log("will sleep: pending wake missing or past, rescheduling")
            cancelPendingWake()
            schedule(after: lastDelay)
        case .idle:
            guard effects.isLidClosed() || !effects.hasLid else {
                log("will sleep: lid open, no hibernation scheduled")
                return
            }
            planHibernation(planned: planned)
        }
    }

    /// Schedules the hibernation wake of a sleep with the lid closed (or of a desktop Mac).
    /// - Parameter minimum: the shortest delay; 0 leaves an immediate hibernation to `act`.
    private func planHibernation(planned: TimeInterval??, minimum: TimeInterval = 0) {
        let delay: TimeInterval?
        if !effects.hasLid {
            delay = desktopHibernationDelay(planned: planned)
        } else if let planned {
            delay = planned
        } else if case .sleep(let after, _) = decide(mayStayAwake: false) {
            // Sleep Sleep Steward did not ask for (a Mac without display, the Apple menu).
            delay = after == 0 ? 0 : (delayOverride ?? after)
        } else {
            delay = nil  // Sleep Steward off or an exception applies
        }
        guard let delay, delay > 0 || minimum > 0 else { return }
        schedule(after: max(delay, minimum))
    }

    /// - Parameter fullWake: display/graphics available (user wake). False for a dark wake, which
    ///   on AC power can also be notified (verified: capabilities 9 = CPU + network).
    public func systemDidWake(fullWake: Bool = true) {
        defer { if fullWake { resumeAfterWake() } }
        if fullWake { sleepPending = false }
        if fullWake { awake = true }
        let lidClosed = effects.isLidClosed()
        // The wake can be reported before the lid message, which then finds the lid known open.
        if lastLidClosed && !lidClosed { record(.lidOpened, nil) }
        if fullWake {
            record(.wake, lidClosed ? SleepLog.wakeLidClosed : SleepLog.wakeLidOpen)
        }
        if !lidClosed { keepAwakeReleased = false }
        lastLidClosed = lidClosed
        switch state.phase {
        case .idle:
            restoreHibernateMode()  // safety net, normally a no-op
        case .hibernating:
            // Same wake only if no sleep was seen since (a quick lid reopen after an immediate
            // hibernation is a real wake from hibernation).
            if let started = hibernationStartedAt, sleepGeneration == hibernationGeneration,
               effects.now().timeIntervalSince(started) < Self.sameWakeWindow {
                log("full wake notification for the scheduled wake: hibernation already requested")
                return
            }
            log("woke from hibernation (lid closed: \(lidClosed)): restoring hibernatemode")
            restoreHibernateMode()
            update(phase: .idle, pendingWake: nil)
        case .awaitingHibernation:
            guard let wake = state.pendingWake else {
                update(phase: .idle, pendingWake: nil)
                return
            }
            let now = effects.now()
            if !lidClosed && effects.hasLid {
                log("user wake (lid open): cancelling hibernation wake")
                endHibernationPlan()
            } else if now >= wake.addingTimeInterval(-Self.wakeTolerance) {
                log(effects.hasLid ? "scheduled wake with lid closed: hibernating" : "scheduled wake: hibernating")
                hibernate()
            } else if !fullWake {
                log("dark wake\(effects.hasLid ? " with lid closed" : ""), \(Int(wake.timeIntervalSince(now))) s before deadline: keeping plan")
            } else if !effects.hasLid {
                // A desktop Mac has no lid to tell a user from a maintenance wake: a full wake
                // before the deadline is the person.
                log("user wake, \(Int(wake.timeIntervalSince(now))) s before deadline: cancelling hibernation wake")
                endHibernationPlan()
            } else {
                // Maintenance (dark) wake or a wake from an external keyboard with the lid closed.
                // Keep the plan; if the Mac is still awake after the deadline, the user is using it.
                log("early wake with lid closed, \(Int(wake.timeIntervalSince(now))) s before deadline: keeping plan")
                let generation = sleepGeneration
                effects.run(at: wake.addingTimeInterval(Self.missedDeadlineGrace)) { [weak self] in
                    self?.checkMissedDeadline(generation: generation)
                }
            }
        }
    }

    /// After a full wake: take back the sleep prevention a rule or an agent asks for. With the
    /// lid still closed (external keyboard), a "stay awake" decision applies again.
    private func resumeAfterWake() {
        guard awake, state.phase == .idle else { return }
        if effects.isLidClosed(), !keepingAwake, decide() == .keepAwake {
            lidClosedDecision = .keepAwake
            startKeepingAwake()
        }
        updateSleepPrevention()
    }

    /// Hibernate if the deadline has passed while the Mac is in a dark wake with the lid closed.
    /// Called by the deadline timer and on clamshell messages; full wakes go through `systemDidWake`.
    public func deadlineCheck(trigger: String) {
        guard state.phase == .awaitingHibernation, let wake = state.pendingWake else { return }
        guard !awake else { return }  // fully awake: the user is here, systemDidWake decides
        guard effects.now() >= wake.addingTimeInterval(-Self.wakeTolerance) else { return }
        guard effects.isLidClosed() || !effects.hasLid else { return }
        log("deadline reached (\(trigger)) in a dark wake\(effects.hasLid ? " with the lid closed" : ""): hibernating")
        hibernate()
    }

    // MARK: App running

    /// The app started (true) or its process ended (false): quit, crash, logout.
    public func setAppRunning(_ running: Bool) {
        setAppRunning(running, unresponsive: false)
    }

    private func setAppRunning(_ running: Bool, unresponsive: Bool) {
        appUnresponsive = unresponsive
        if !running { appReports = false }
        guard running != appRunning else { return }
        appRunning = running
        log(running ? "app running: Sleep Steward active" : "app not running: Sleep Steward inactive")
        // Letting go with the lid closed: macOS may not notice the lid again, so ask for the
        // sleep it would have chosen alone (it stays awake with a screen and the power adapter).
        var mustSleep = false
        if !running {
            let context = effects.powerContext()
            mustSleep = awake && effects.isLidClosed()
                && (state.sleepDisabledBySleepSteward == true || keepingAwake)
                && !(context.externalDisplay && context.onPowerAdapter)
            endSession(reason: unresponsive ? "app not responding" : "app quit")
            if state.phase == .awaitingHibernation { endHibernationPlan() }
        }
        lidClosedDecision = nil
        reevaluate(trigger: running ? "app started" : unresponsive ? "app not responding" : "app quit")
        if mustSleep {
            log("lid closed without the app: sleeping")
            effects.requestSleep(after: 0)
        }
    }

    // MARK: Watchdog (spec E4)

    /// The app reports that it works (every few seconds).
    public func appHeartbeat() {
        appReports = true
        heartbeatSinceCheck = true
        missedHeartbeats = 0
        if appUnresponsive {
            log("app responding again")
            setAppRunning(true)
            appReports = true
        }
        armWatchdog()
    }

    /// Something an app that stopped responding could not turn off.
    private var holdsSleepOff: Bool {
        state.sleepDisabledBySleepSteward == true || keepingAwake || session != nil || idleSleepPrevented
    }

    private func armWatchdog() {
        guard !watchdogArmed, appRunning, appReports, holdsSleepOff else { return }
        watchdogArmed = true
        missedHeartbeats = 0
        scheduleWatchdogCheck()
    }

    private func scheduleWatchdogCheck() {
        effects.run(at: effects.now().addingTimeInterval(Self.heartbeatCheckInterval)) { [weak self] in
            self?.checkHeartbeat()
        }
    }

    private func checkHeartbeat() {
        guard appRunning, appReports, holdsSleepOff else {
            watchdogArmed = false
            return
        }
        missedHeartbeats = heartbeatSinceCheck || !awake ? 0 : missedHeartbeats + 1
        heartbeatSinceCheck = false
        guard missedHeartbeats >= Self.missedHeartbeatLimit else {
            scheduleWatchdogCheck()
            return
        }
        watchdogArmed = false
        log("app not responding for \(Int(Self.heartbeatCheckInterval) * Self.missedHeartbeatLimit) s")
        setAppRunning(false, unresponsive: true)
        onAppUnresponsive()
    }

    // MARK: Stay awake sessions (spec C1, C2)

    /// Start (or replace) a session: the Mac does not idle-sleep, and closing the lid keeps it
    /// awake within the safety guards. `until` nil = until turned off. Any sleep ends it.
    public func startSession(until: Date?) {
        sessionGeneration += 1
        session = StayAwakeSession(started: effects.now(), until: until)
        log("stay awake session started, " + (until.map { "until \($0)" } ?? "until turned off"))
        let generation = sessionGeneration
        if let until {
            effects.run(at: until) { [weak self] in
                guard let self, self.sessionGeneration == generation else { return }
                self.endSession(reason: "time is up")
                self.notify(.sessionEnded, .timeUp)
                self.reevaluate(trigger: "session ended")
            }
        }
        scheduleSessionCheck(generation: generation)
        armWatchdog()
        // Awake with the lid closed (external display and keyboard): hold it from now on.
        if effects.isLidClosed(), !keepingAwake, decide() == .keepAwake {
            keepAwakeReleased = false
            startKeepingAwake()
        }
        reevaluate(trigger: "session started")
    }

    /// Notify once when the battery comes within `batteryWarningMargin` points of the floor while
    /// Sleep Steward keeps the Mac awake with the lid closed and an external screen shows it.
    /// The warning and the waiver end with the power adapter or with staying awake.
    private func checkBatteryWarning() {
        let context = effects.powerContext()
        let holding = session != nil || keepingAwake || state.sleepDisabledBySleepSteward == true
        guard holding, !context.onPowerAdapter else {
            if batteryFloorWaived { log("battery floor applies again") }
            batteryFloorWaived = false
            batteryWarned = false
            return
        }
        let floor = settings.batteryFloorPercent
        guard !batteryWarned, !batteryFloorWaived, floor > SleepStewardSettings.noBatteryFloor,
              let percent = context.batteryPercent, percent <= floor + Self.batteryWarningMargin, percent >= floor,
              effects.isLidClosed(), context.externalDisplay else { return }
        batteryWarned = true
        notify(.batteryWarning, .batteryFloor, value: floor)
    }

    /// "Don't Sleep" in the battery warning.
    public func waiveBatteryFloor() {
        guard !batteryFloorWaived else { return }
        batteryFloorWaived = true
        log("battery floor waived until the power adapter is connected")
        reevaluate(trigger: "battery floor waived")
    }

    /// "Turn Off" from the menu.
    public func stopSession() {
        guard session != nil else { return }
        endSession(reason: "turned off")
        reevaluate(trigger: "session turned off")
    }

    private func scheduleSessionCheck(generation: Int) {
        effects.run(at: effects.now().addingTimeInterval(Self.sessionCheckInterval)) { [weak self] in
            guard let self, self.sessionGeneration == generation, self.session != nil else { return }
            self.reevaluate(trigger: "session check")
            self.scheduleSessionCheck(generation: generation)
        }
    }

    private func notify(_ kind: Notice.Kind, _ reason: Notice.Reason, value: Int? = nil) {
        notices.append(Notice(date: effects.now(), kind: kind, reason: reason, value: value))
        if notices.count > Notice.limit { notices.removeFirst(notices.count - Notice.limit) }
        log("notice: \(kind.rawValue) (\(reason.rawValue))")
    }

    private func noticeValue(for reason: Notice.Reason) -> Int? {
        switch reason {
        case .maxDuration: settings.maxAwakeHours
        case .batteryFloor: settings.batteryFloorPercent
        case .lowBattery: settings.lowBatteryPercent
        default: nil
        }
    }

    private func endSession(reason: String) {
        guard session != nil else { return }
        session = nil
        sessionGeneration += 1
        log("stay awake session ended: \(reason)")
        updateIdleSleepPrevention()
        effects.setDisplaySleepPrevented(false)
    }

    // MARK: Internals

    /// Delayed hibernation after any sleep of a desktop Mac (no lid, no battery profile, no rule).
    /// None in `hibernatemode 25`: every sleep already hibernates, and a scheduled wake would
    /// restore the Mac from disk only to hibernate it again. Immediately is not offered there.
    private func desktopHibernationDelay(planned: TimeInterval??) -> TimeInterval? {
        if effects.publishedHibernateMode() == HibernateMode.hibernate {
            log("will sleep: hibernatemode \(HibernateMode.hibernate) already, no hibernation wake")
            return nil
        }
        if let planned { return planned }
        guard let after = settings.hibernateDelay, after > 0 else { return nil }
        return delayOverride ?? after
    }

    private func schedule(after delay: TimeInterval) {
        lastDelay = delay
        // Whole seconds: the date is persisted and must match exactly to cancel the event.
        let date = Date(timeIntervalSince1970: effects.now().addingTimeInterval(delay)
            .timeIntervalSince1970.rounded(.up))
        if effects.scheduleWake(at: date) {
            log("will sleep: hibernation wake scheduled at \(date)")
            update(phase: .awaitingHibernation, pendingWake: date)
            effects.run(at: date) { [weak self] in self?.deadlineCheck(trigger: "timer") }
        } else {
            log("will sleep: could not schedule the hibernation wake")
            update(phase: .idle, pendingWake: nil)
        }
    }

    private func hibernate(after sleepDelay: TimeInterval = PowerController.resleepDelay) {
        cancelPendingWake()  // already fired; cancel in case it was coalesced
        if state.savedHibernateMode == nil {
            // Never guess the mode to put back: a wrong guess would overwrite the person's own.
            // Read twice on purpose: one failed read must not cancel hibernation.
            guard let current = effects.currentHibernateMode() ?? effects.currentHibernateMode() else {
                log("could not read hibernatemode; sleeping normally, hibernatemode unchanged")
                update(phase: .idle, pendingWake: nil)
                effects.requestSleep(after: sleepDelay)
                return
            }
            state.savedHibernateMode = current
        }
        hibernationStartedAt = effects.now()
        hibernationGeneration = sleepGeneration
        record(.hibernate, nil)
        update(phase: .hibernating, pendingWake: nil)  // persist before changing the system
        guard effects.setHibernateMode(HibernateMode.hibernate) else {
            log("could not set hibernatemode \(HibernateMode.hibernate); sleeping normally")
            restoreHibernateMode()
            update(phase: .idle, pendingWake: nil)
            effects.requestSleep(after: sleepDelay)
            return
        }
        effects.requestSleep(after: sleepDelay)
        let generation = sleepGeneration
        effects.run(at: effects.now().addingTimeInterval(Self.hibernationTimeout)) { [weak self] in
            guard let self, self.sleepGeneration == generation, self.state.phase == .hibernating else { return }
            self.log("still awake \(Int(Self.hibernationTimeout)) s after requesting hibernation: restoring")
            self.restoreHibernateMode()
            self.update(phase: .idle, pendingWake: nil)
        }
    }

    private func checkMissedDeadline(generation: Int) {
        guard generation == sleepGeneration, awake, state.phase == .awaitingHibernation else { return }
        log("awake past the hibernation deadline with no sleep: user session, cancelling")
        endHibernationPlan()
    }

    private func endHibernationPlan() {
        cancelPendingWake()
        restoreHibernateMode()
        update(phase: .idle, pendingWake: nil)
    }

    private func cancelPendingWake() {
        if let wake = state.pendingWake {
            effects.cancelWake(at: wake)
            state.pendingWake = nil
        }
    }

    /// Put back the `hibernatemode` saved before Sleep Steward changed it.
    private func restoreHibernateMode() {
        guard let saved = state.savedHibernateMode else { return }
        if effects.currentHibernateMode() != saved {
            if effects.setHibernateMode(saved) {
                log("hibernatemode restored to \(saved)")
            } else {
                log("could not restore hibernatemode \(saved)")
                return  // keep the saved value to retry later
            }
        }
        state.savedHibernateMode = nil
        store.save(state)
    }

    private func update(phase: PowerPhase, pendingWake: Date?) {
        state.phase = phase
        state.pendingWake = pendingWake
        store.save(state)
    }
}
