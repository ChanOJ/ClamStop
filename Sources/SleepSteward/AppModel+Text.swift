import Foundation
import SleepStewardShared

/// The plain-words sentences of the menu, the menu bar icon and the settings window.
extension AppModel {
    /// One-line status for the menu and the settings window.
    var statusLine: String {
        switch serviceState {
        case .checking:
            return String(localized: "Checking…")
        case .requiresApproval:
            return String(localized: "Waiting for approval in System Settings")
        case .notRegistered:
            return String(localized: "Background service not installed")
        case .notFound:
            return String(localized: "Background service missing: run Sleep Steward from the Applications folder")
        case .notResponding:
            return String(localized: "Background service not responding")
        case .running:
            guard let status else { return String(localized: "Checking…") }
            if !status.settings.enabled, Mac.hasLid { return String(localized: "Off: macOS decides when you close the lid") }
            if status.sleepDisabled && status.sleepDisabledBySleepSteward != true {
                return String(localized: "Sleep is disabled on this Mac (pmset disablesleep)")
            }
            // No lid: macOS sleeps a desktop when its screen turns off (Lock Screen settings), unless
            // agents, apps or sessions hold it off.
            if !Mac.hasLid { return String(localized: "Sleeps when its screen turns off") }
            switch status.lidPlan?.action {
            case .stayAwake: return String(localized: "Rule: stays awake when you close the lid")
            case .macOS: return String(localized: "macOS decides when you close the lid, for now")
            case .sleep, nil: return String(localized: "Sleeps when you close the lid")
            }
        }
    }

    var statusIsOK: Bool {
        serviceState == .running && enabled
            && (status?.sleepDisabled == false || status?.sleepDisabledBySleepSteward == true)
    }

    /// Menu bar icon state (spec H1).
    var iconState: MenuBarIconState {
        // Crossed out for problems only: "Do what macOS does" is a choice and keeps the plain icon.
        guard serviceState == .running, let status,
              status.sleepDisabled == false || status.sleepDisabledBySleepSteward == true else { return .inactive }
        guard enabled else { return .active }
        // Sleep Steward holds sleep off because of the work: lid closed (keepingAwake, disablesleep) or
        // lid open (idle-sleep assertion, outside a session).
        let holding = status.keepingAwake == true || status.sleepDisabledBySleepSteward == true
            || (status.idleSleepPrevented == true && status.session == nil)
        // AI apps without a hook (Ollama, LM Studio…) come with "Stay awake while AI agents work":
        // sparkles too; the hourglass is for the apps added by hand (owner, 2026-12-09).
        let agentsHolding = (!(status.agents ?? []).isEmpty || !workingAIApps.isEmpty)
            && status.settings.keepAwakeForAgents && holding
        // Same precedence as the menu lines: a Stay Awake session first, then AI agents, then apps.
        if status.session != nil { return .awake(.session) }
        if agentsHolding { return .awake(.agents) }
        if !workingApps.isEmpty, holding {
            return .awake(.app)
        }
        if !sleepBlockers.isEmpty { return .awake(.others) }
        return .active
    }

    /// Closing the lid would keep the Mac awake now (a session or AI agents, within the Safety
    /// guards): the "Sleeps when you close the lid" line no longer applies.
    var lidLineOverridden: Bool {
        // A desktop Mac: the idle sleep line no longer applies while anything holds it off.
        if !Mac.hasLid {
            return status?.idleSleepPrevented == true || status?.sleepDisabledBySleepSteward == true
                || !sleepBlockers.isEmpty
        }
        return statusIsOK && status?.lidPlan?.action != .stayAwake
            && (status?.sleepDisabledBySleepSteward == true || status?.keepingAwake == true)
            // The Store edition only holds a closed lid with the adapter and a screen.
            && (Edition.current.hasBackgroundService
                || (status?.onPowerAdapter == true && Mac.externalDisplayConnected))
    }

    /// Keeps `awakeSince` while the icon says the Mac is kept awake: the session's or the first
    /// agent's start when known, else the first status that showed it.
    func updateAwakeSince() {
        guard case .awake = iconState else {
            if awakeSince != nil { awakeSince = nil }
            return
        }
        guard awakeSince == nil else { return }
        awakeSince = awakeStart
    }

    /// The session's, the first agent's or the oldest other app's start when known, else now.
    private var awakeStart: Date {
        var known = [status?.session?.started] + (status?.agents ?? []).map { Optional($0.since) }
        if case .awake(.others) = iconState { known += sleepBlockers.map { Optional($0.since) } }
        return known.compactMap { $0 }.min() ?? Date()
    }

    /// Menu header while Sleep Steward holds sleep off: "Sleep prevented for 1 h 5 min".
    var sleepPreventedTitle: String? {
        // Never the plain lid line while the icon says the Mac is kept awake, even before
        // `awakeSince` caught up (it follows `status` and `serviceState`).
        guard case .awake = iconState else { return nil }
        let since = awakeSince ?? awakeStart
        let minutes = max(1, Int(Date().timeIntervalSince(since) / 60))
        switch minutes {
        case ..<60: return String(localized: "Sleep prevented for \(minutes) min")
        case let m where m % 60 == 0: return String(localized: "Sleep prevented for \(m / 60) h")
        case let m: return String(localized: "Sleep prevented for \(m / 60) h \(m % 60) min")
        }
    }

    /// Watched apps that hold the Mac awake.
    private var workingApps: [WatchedAppActivity] {
        (status?.apps ?? []).filter { $0.holdsTheMac && !isAIApp($0) }
    }
    private var workingAIApps: [WatchedAppActivity] {
        (status?.apps ?? []).filter { $0.holdsTheMac && isAIApp($0) }
    }
    private func isAIApp(_ activity: WatchedAppActivity) -> Bool {
        status?.settings.watchedApps.contains { $0.id == activity.id && KnownApps.isAI($0) } ?? false
    }

    /// Grey menu line saying why the Mac stays awake when AI agents or watched apps hold it:
    /// "Staying awake while Claude Code works". nil otherwise (a session has its own line).
    var awakeLine: String? {
        let names: [String]
        let finishing: Bool
        switch iconState {
        case .awake(.agents):
            let sessions = status?.agents ?? []
            names = Set(sessions.map(\.agent.displayName) + workingAIApps.map(\.name)).sorted()
            finishing = sessions.allSatisfy(\.finishing) && workingAIApps.allSatisfy { $0.state == .finishing }
        case .awake(.app):
            names = workingApps.map(\.name)
            finishing = workingApps.allSatisfy { $0.state == .finishing }
        default:
            return nil
        }
        guard !names.isEmpty else { return nil }
        let list = names.formatted(.list(type: .and))
        switch (names.count > 1, finishing) {
        case (false, false): return String(localized: "Staying awake while \(list) works")
        case (false, true): return String(localized: "Staying awake while \(list) finishes")
        case (true, false): return String(localized: "Staying awake while \(list) work")
        case (true, true): return String(localized: "Staying awake while \(list) finish")
        }
    }

    /// Grey menu line naming the other apps that hold sleep off: "Kept awake by Time Machine
    /// backup and Safari". Shown whatever Sleep Steward does, so the header names every reason.
    var blockersLine: String? {
        guard !sleepBlockers.isEmpty else { return nil }
        let list = sleepBlockers.map { AwakeView.serviceName($0.name) }.formatted(.list(type: .and))
        return String(localized: "Kept awake by \(list)")
    }

    /// Short time left next to the icon: "25m", "1h 20m" (nil without an end time).
    var sessionTimeLeft: String? {
        guard serviceRunning, let until = status?.session?.until else { return nil }
        let minutes = max(1, Int((until.timeIntervalSinceNow / 60).rounded(.up)))
        if minutes < 60 { return String(localized: "\(minutes)m", comment: "Time left in the menu bar") }
        if minutes % 60 == 0 { return String(localized: "\(minutes / 60)h", comment: "Time left in the menu bar") }
        return String(localized: "\(minutes / 60)h \(minutes % 60)m", comment: "Time left in the menu bar")
    }

    /// "Staying awake until 15:30 (25 min left)" or "Staying awake until you turn it off".
    var sessionLine: String? {
        guard serviceRunning, let session = status?.session else { return nil }
        guard let until = session.until else { return String(localized: "Staying awake until you turn it off") }
        let time = until.formatted(date: .omitted, time: .shortened)
        let minutes = max(1, Int((until.timeIntervalSinceNow / 60).rounded(.up)))
        let left: String
        switch minutes {
        case ..<60: left = String(localized: "\(minutes) min left")
        case let m where m % 60 == 0: left = String(localized: "\(m / 60) h left")
        case let m: left = String(localized: "\(m / 60) h \(m % 60) min left")
        }
        return String(localized: "Staying awake until \(time) (\(left))")
    }

    /// "Immediately", "After 5 minutes", "After 1 hour", "Never".
    static func delayTitle(_ minutes: Int) -> String {
        switch minutes {
        case ..<0: String(localized: "Never")
        case 0: String(localized: "Immediately")
        case 60: String(localized: "After 1 hour")
        case let m where m % 60 == 0: String(localized: "After \(m / 60) hours")
        default: String(localized: "After \(minutes) minutes")
        }
    }

    /// The separate battery settings apply now, not those for the power adapter.
    var usesBatterySettings: Bool {
        status?.settings.separateBatterySettings == true && status?.onPowerAdapter == false
            && status?.lidPlan?.rule == nil
    }

    /// The live sentence at the top of the General tab (spec section 5).
    var summary: String {
        guard serviceRunning, let status else { return statusLine }
        if !Mac.hasLid { return desktopSummary(status.settings) }
        let s = status.settings
        guard s.enabled else {
            return String(localized: "When you close the lid, macOS decides, as if Sleep Steward were not installed.")
        }
        let plan = status.lidPlan
        let action = plan?.action ?? .sleep
        var parts: [String] = []
        if plan?.rule != nil { parts.append(String(localized: "A rule applies now.")) }
        switch action {
        case .sleep:
            parts.append(usesBatterySettings
                ? String(localized: "On battery, when you close the lid, your Mac goes to sleep, even with a screen plugged in.")
                : String(localized: "When you close the lid, your Mac goes to sleep, even with a screen plugged in."))
            switch plan?.hibernateDelayMinutes ?? s.hibernateDelayMinutes {
            case ..<0: break
            case 0: parts.append(String(localized: "Right away, it stops using the battery completely (hibernation)."))
            case 60: parts.append(String(localized: "After 1 hour asleep, it stops using the battery completely (hibernation)."))
            case let m where m % 60 == 0:
                parts.append(String(localized: "After \(m / 60) hours asleep, it stops using the battery completely (hibernation)."))
            case let m: parts.append(String(localized: "After \(m) minutes asleep, it stops using the battery completely (hibernation)."))
            }
        case .stayAwake:
            parts.append(String(localized: "When you close the lid, your Mac stays awake."))
        case .macOS:
            parts.append(usesBatterySettings
                ? String(localized: "On battery, when you close the lid, macOS decides, as if Sleep Steward were not installed.")
                : String(localized: "When you close the lid, macOS decides, as if Sleep Steward were not installed."))
        }
        if action == .sleep {
            // "Sleep when the power adapter is unplugged" (Safety) limits all of these to the adapter.
            if let sentence = workSentence(s, adapterOnly: s.onlyWhileCharging) { parts.append(sentence) }
        } else if action == .macOS {
            // The lid closed is left to macOS, but agents and apps still hold the lid open.
            switch (s.keepAwakeForAgents && agentHooksInstalled, !s.watchedApps.isEmpty) {
            case (true, true): parts.append(String(localized: "While AI agents or your chosen apps work, it stays awake with the lid open."))
            case (true, false): parts.append(String(localized: "While AI agents work, it stays awake with the lid open."))
            case (false, true): parts.append(String(localized: "While your chosen apps work, it stays awake with the lid open."))
            case (false, false): break
            }
        }
        if !Edition.current.hasBackgroundService, action != .macOS {
            // Without a root service, macOS sleeps a closed Mac on its own unless both are plugged in.
            parts.append(String(localized: "Stay Awake and rules keep it awake with the lid closed only with the power adapter and an external screen plugged in."))
        }
        return Self.joinedSentences(parts)
    }

    /// "While AI agents or your chosen apps work, it stays awake." for what is on in `s`, nil when
    /// neither is; `adapterOnly` adds that the lid closed holds only on the power adapter.
    private func workSentence(_ s: SleepStewardSettings, adapterOnly: Bool) -> String? {
        switch (s.keepAwakeForAgents && agentHooksInstalled, !s.watchedApps.isEmpty) {
        case (true, true): adapterOnly
            ? String(localized: "While AI agents or your chosen apps work, it stays awake; with the lid closed, only on the power adapter.")
            : String(localized: "While AI agents or your chosen apps work, it stays awake.")
        case (true, false): adapterOnly
            ? String(localized: "While AI agents work, it stays awake; with the lid closed, only on the power adapter.")
            : String(localized: "While AI agents work, it stays awake.")
        case (false, true): adapterOnly
            ? String(localized: "While your chosen apps work, it stays awake; with the lid closed, only on the power adapter.")
            : String(localized: "While your chosen apps work, it stays awake.")
        case (false, false): nil
        }
    }

    /// Whole translated sentences, one space apart; none after a Chinese or Japanese full stop.
    private static func joinedSentences(_ sentences: [String]) -> String {
        sentences.reduce(into: "") { text, sentence in
            if !text.isEmpty, !text.hasSuffix("。") { text += " " }
            text += sentence
        }
    }

    /// `summary` on a desktop Mac: no lid, no battery, no rules.
    private func desktopSummary(_ s: SleepStewardSettings) -> String {
        var parts = [String(localized: "Your \(Mac.name) sleeps when its screen turns off.")]
        switch s.hibernateDelayMinutes {
        case ...0: break
        case 60: parts.append(String(localized: "After 1 hour asleep, it saves its memory to disk and turns itself off (hibernation)."))
        case let m where m % 60 == 0:
            parts.append(String(localized: "After \(m / 60) hours asleep, it saves its memory to disk and turns itself off (hibernation)."))
        case let m:
            parts.append(String(localized: "After \(m) minutes asleep, it saves its memory to disk and turns itself off (hibernation)."))
        }
        if let sentence = workSentence(s, adapterOnly: false) { parts.append(sentence) }
        return Self.joinedSentences(parts)
    }

    /// Grey line in the menu header while Sleep Steward holds `disablesleep 1`: macOS then greys
    /// out the Sleep item of the Apple menu, so Sleep Now in this menu is the way to sleep. The
    /// header puts the Apple logo before it.
    var sleepMenuLine: String? {
        guard serviceRunning, status?.sleepDisabledBySleepSteward == true else { return nil }
        return String(localized: "> Sleep is greyed out: use Sleep Now", comment: "After the Apple logo, for the Apple menu")
    }

    /// Symbols before the grey lines of the menu header (owner, 2026-12-09): those of the menu bar
    /// badges for what keeps the Mac awake.
    var awakeLineSymbol: String? {
        switch iconState {
        case .awake(.agents): AwakeReason.agents.badgeSymbol
        case .awake(.app): AwakeReason.app.badgeSymbol
        default: nil
        }
    }

    var statusLineSymbol: String? {
        guard serviceState == .running, let status else { return nil }
        if !status.settings.enabled, Mac.hasLid { return "laptopcomputer" }
        if status.sleepDisabled && status.sleepDisabledBySleepSteward != true { return "exclamationmark.triangle.fill" }
        if !Mac.hasLid { return "display" }
        return status.lidPlan?.action == .stayAwake ? "list.bullet.rectangle" : "laptopcomputer"
    }

    /// Hibernation: a battery on a portable ("Stops using the battery…"), sleep on a desktop.
    var menuDetailSymbol: String { Mac.hasLid ? "battery.75percent" : "powersleep" }

    /// Second line of the menu status, nil when there is nothing to add.
    var menuDetail: String? {
        guard serviceRunning, let s = status?.settings, s.enabled else { return nil }
        if !Mac.hasLid {
            switch s.hibernateDelayMinutes {
            case ...0: return nil
            case 60: return String(localized: "Hibernates after 1 hour asleep")
            case let m where m % 60 == 0: return String(localized: "Hibernates after \(m / 60) hours asleep")
            case let m: return String(localized: "Hibernates after \(m) minutes asleep")
            }
        }
        let plan = status?.lidPlan
        guard plan == nil || plan?.action == .sleep else { return nil }
        let battery = usesBatterySettings
        switch plan?.hibernateDelayMinutes ?? s.hibernateDelayMinutes {
        case ..<0: return nil
        case 0:
            return battery ? String(localized: "On battery: stops using the battery right away")
                : String(localized: "Stops using the battery right away")
        case 60:
            return battery ? String(localized: "On battery: stops using the battery after 1 hour asleep")
                : String(localized: "Stops using the battery after 1 hour asleep")
        case let m where m % 60 == 0:
            return battery ? String(localized: "On battery: stops using the battery after \(m / 60) hours asleep")
                : String(localized: "Stops using the battery after \(m / 60) hours asleep")
        case let m:
            return battery ? String(localized: "On battery: stops using the battery after \(m) minutes asleep")
                : String(localized: "Stops using the battery after \(m) minutes asleep")
        }
    }
}
