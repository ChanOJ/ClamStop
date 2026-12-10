import AppKit
import Foundation
import SleepStewardAppCore
import SleepStewardShared

/// Settings sent to the daemon as a whole `SleepStewardSettings`, rules, menu actions, agent hooks,
/// journal and first run.
extension AppModel {
    var settings: SleepStewardSettings { status?.settings ?? SleepStewardSettings() }
    var serviceRunning: Bool { serviceState == .running }

    /// Change some settings and send them all to the daemon.
    func changeSettings(_ change: (inout SleepStewardSettings) -> Void) {
        guard let current = status?.settings else { return }
        var next = current
        change(&next)
        guard next != current else { return }
        if Self.previewSettings {
            var preview = status
            preview?.settings = next
            if let preview { setPreviewStatus(preview) }
            return
        }
        update { try await $0.setSettings(next) }
    }

    // MARK: Rules (spec D1)

    func saveRuleDraft() {
        guard var rule = ruleDraft, rule.isValid else { return }
        ruleDraft = nil
        // Mac App Store edition: a closed Mac stays awake only with the adapter and a screen.
        if rule.action == .stayAwake, !Edition.current.hasBackgroundService {
            rule.power = .adapter
            rule.display = .connected
        }
        changeSettings {
            if let index = $0.rules.firstIndex(where: { $0.id == rule.id }) {
                $0.rules[index] = rule
            } else {
                $0.rules.append(rule)
            }
        }
    }

    func setRule(_ rule: Rule, enabled: Bool) {
        changeSettings {
            guard let index = $0.rules.firstIndex(where: { $0.id == rule.id }) else { return }
            $0.rules[index].enabled = enabled
        }
    }

    func moveRule(_ rule: Rule, by offset: Int) {
        changeSettings {
            guard let index = $0.rules.firstIndex(where: { $0.id == rule.id }),
                  $0.rules.indices.contains(index + offset) else { return }
            $0.rules.swapAt(index, index + offset)
        }
    }

    func deleteRule(_ rule: Rule) {
        changeSettings { $0.rules.removeAll { $0.id == rule.id } }
    }

    // MARK: Menu actions

    func sleepNow() {
        // Dated when asked, before the screen locks (the daemon then does not journal it).
        if Edition.current == .full { client.journal(AppJournalEvent(kind: .sleepRequested, date: Date())) }
        lockFirstIfAsked(reason: "Sleep Now") { [self] in update { try await $0.sleepNow() } }
    }

    func hibernateNow() {
        lockFirstIfAsked(reason: "Hibernate Now") { [self] in update { try await $0.hibernateNow() } }
    }

    /// "Lock the screen when your Mac sleeps" (full edition): for Sleep Now and Hibernate Now the
    /// lock screen shows for a second first, so the Mac is seen locked before it sleeps (other
    /// sleeps lock in `SleepLock`, just before them).
    private func lockFirstIfAsked(reason: String, then sleep: @escaping @MainActor () -> Void) {
        guard Edition.current == .full, UserDefaults.standard.bool(forKey: DefaultsKey.lockBeforeSleep) else {
            sleep()
            return
        }
        ScreenLocker.lock(reason: reason)
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lockBeforeSleepDelay) {
            MainActor.assumeIsolated { sleep() }
        }
    }

    static let lockBeforeSleepDelay: TimeInterval = 1

    /// "Hibernate Now" from the menu or ⇧⌃⌘S, after `HibernateConfirm`.
    func confirmHibernateNow() {
        guard !hibernateConfirmationShown else { return }  // the shortcut pressed again
        hibernateConfirmationShown = true
        defer { hibernateConfirmationShown = false }
        // Dated when asked, not at the end of the countdown (the daemon then does not journal it).
        if Edition.current == .full { client.journal(AppJournalEvent(kind: .hibernateRequested, date: Date())) }
        // The Store edition does not hibernate.
        let disks = Edition.current == .full ? ExternalDisks() : nil
        // An encrypted disk asks for the keychain while it is unmounted: warn before the first dialog.
        if let disks, disks.hasEncrypted { KeychainWarning.warnIfNeeded() }
        guard HibernateConfirm.run(disks: disks) else {
            client.journal(AppJournalEvent(kind: .hibernateCancelled))
            mountDisksAgain(disks)
            return
        }
        disksToMountAtWake = disks
        hibernateNow()
    }

    /// At wake, or after a cancelled "Hibernate Now": the disks it unmounted.
    func mountDisksAgain(_ disks: ExternalDisks? = nil) {
        guard let disks = disks ?? disksToMountAtWake else { return }
        if disks === disksToMountAtWake { disksToMountAtWake = nil }
        Task {
            let left = await disks.mountAgain { DiskMount.mount($0) }
            if !left.isEmpty { onDisksLeftUnmounted(left) }
        }
    }

    /// "Stay awake" (spec C1): `minutes` nil = until turned off.
    func startSession(minutes: Int?) {
        update { try await $0.startSession(seconds: Double((minutes ?? 0) * 60)) }
    }

    func startSession(until date: Date) {
        let seconds = date.timeIntervalSinceNow
        guard seconds > 0 else { return }
        update { try await $0.startSession(seconds: seconds) }
    }

    /// "+30 min" (spec C4): from the session's end, or a new half hour when it is over. The
    /// service sees it as a new session.
    func extendSession() {
        guard let until = SessionEnd.extended(status?.session, now: Date()) else { return }
        startSession(until: until)
    }

    func stopSession() {
        update { try await $0.stopSession() }
    }

    /// "Don't Sleep" in the battery warning.
    func waiveBatteryFloor() {
        update { try await $0.waiveBatteryFloor() }
    }

    /// Durations offered in the "Stay Awake" menu, in minutes.
    static let sessionDurations = [5, 10, 15, 30, 60, 120, 300, 480]

    /// "For 5 Minutes", "For 1 Hour", "For 2 Hours" (menu titles).
    static func durationTitle(_ minutes: Int) -> String {
        switch minutes {
        case 60: String(localized: "For 1 Hour")
        case let m where m % 60 == 0: String(localized: "For \(m / 60) Hours")
        case let m: String(localized: "For \(m) Minutes")
        }
    }

    static func nextFullHour(after date: Date = Date()) -> Date {
        let calendar = Calendar.current
        let hour = calendar.dateInterval(of: .hour, for: date)?.start ?? date
        return calendar.date(byAdding: .hour, value: 1, to: hour) ?? date.addingTimeInterval(3600)
    }

    // MARK: Agent hooks

    static let agentHookCheckInterval: TimeInterval = 20

    /// - Parameter force: now, rather than at most every `agentHookCheckInterval` (an agent
    ///   installed meanwhile gets its hook within that time).
    func refreshAgentHooks(force: Bool = false) {
        // The sandbox does not reach the agents' settings.
        guard Edition.current.hasBackgroundService else { return }
        let now = Date()
        guard force || now.timeIntervalSince(lastAgentHookCheck) >= Self.agentHookCheckInterval else { return }
        lastAgentHookCheck = now
        var states: [AgentKind: AgentHookSettings.State] = [:]
        for target in AgentHookTarget.all {
            states[target.agent] = AgentHookInstaller.state(target)
        }
        if states != agentHookStates { agentHookStates = states }
        installMissingAgentHooks(states)
    }

    /// While "Stay awake while AI agents work" is on, an agent installed later gets its hook too:
    /// the switch stands for the hooks (owner's design, 2026-12-08).
    private func installMissingAgentHooks(_ states: [AgentKind: AgentHookSettings.State]) {
        addMissingAIApps()
        guard keepAwakeForAgentsNow, !uninstalling, !Self.previewSettings,
              !installingMissingHooks, mayChangeAgentHooksAlone, states.values.contains(.notInstalled) else { return }
        // Once per check: a file that cannot be written is not retried in a loop.
        installingMissingHooks = true
        defer { installingMissingHooks = false }
        setAgentHooks(installed: true)
    }

    /// Likewise for the AI apps without a hook: one installed later, or found on a Mac where the
    /// switch was on before 2.0 (only turning it on added them), is watched too.
    private func addMissingAIApps() {
        // Not while the switch's own change is on its way: these settings would be the old ones.
        guard let status, keepAwakeForAgentsNow, requestedKeepAwakeForAgents == nil, !uninstalling,
              !Self.previewSettings, mayChangeAgentHooksAlone else { return }
        let missing = KnownApps.installed().filter(KnownApps.isAI).filter { app in
            !status.settings.watchedApps.contains { $0.watchesTheSame(as: app) }
        }
        guard !missing.isEmpty else { return }
        changeSettings { settings in
            for app in missing where !settings.watchedApps.contains(where: { $0.watchesTheSame(as: app) }) {
                settings.watchedApps.append(app)
            }
        }
    }

    /// "Stay awake while AI agents work": also installs or removes every agent's hook, and watches
    /// or forgets the AI apps that have no hook (Ollama, LM Studio, Aider…), found on this Mac.
    func setKeepAwakeForAgents(_ on: Bool) {
        requestedKeepAwakeForAgents = on
        setAgentHooks(installed: on)
        let aiApps = on ? KnownApps.installed().filter(KnownApps.isAI) : []
        changeSettings { settings in
            settings.keepAwakeForAgents = on
            if on {
                for app in aiApps where !settings.watchedApps.contains(where: { $0.watchesTheSame(as: app) }) {
                    settings.watchedApps.append(app)
                }
            } else {
                settings.watchedApps.removeAll(where: KnownApps.isAI)
            }
        }
    }

    /// The switch as the owner last set it: the service's settings lag behind a change.
    private var keepAwakeForAgentsNow: Bool {
        guard let current = status?.settings.keepAwakeForAgents else { return false }
        if let requested = requestedKeepAwakeForAgents {
            if requested != current { return requested }
            requestedKeepAwakeForAgents = nil
        }
        return current
    }

    /// Only an installed copy changes the agents' hooks on its own, and not before the first-run
    /// choice: the service starts with the switch on, and the Mac mini got its hooks while the
    /// welcome still asked (2026-12-09).
    private var mayChangeAgentHooksAlone: Bool {
        let bundle = Bundle.main.bundleURL
        return pendingFirstRun == nil && !welcomeIsOpen()
            && bundle.pathExtension == "app"
            && AgentHookTarget.mayRepointHooks(toAppAt: bundle.path, home: NSHomeDirectory())
    }

    /// At launch: hooks taken out while the app's file was replaced (`--suspend-agent-hooks`).
    func restoreSuspendedAgentHooks() {
        guard mayChangeAgentHooksAlone else { return }
        if AgentHookInstaller.restoreSuspended().contains(.codex) { setHeardFromCodex(false) }
    }

    /// Hooks pointing to another copy of Sleep Steward (the app moved or was replaced): fix them,
    /// from an installed copy only. Elsewhere, the settings window still offers to install.
    func updateOutdatedAgentHooks() {
        guard mayChangeAgentHooksAlone else { return }
        for target in AgentHookTarget.all where AgentHookInstaller.state(target) == .outdated {
            try? AgentHookInstaller.install(target)
            if target.agent == .codex { setHeardFromCodex(false) }
        }
    }

    /// A Codex session in the service's status shows that Codex runs the hook.
    func noteCodexSessions(in status: DaemonStatus) {
        let reported = (status.agents ?? []).contains { $0.agent == .codex }
        if !heardFromCodex, reported { setHeardFromCodex(true) }
    }

    private func setHeardFromCodex(_ heard: Bool) {
        heardFromCodex = heard
        UserDefaults.standard.set(heard, forKey: DefaultsKey.heardFromCodex)
    }

    var agentHooksInstalled: Bool {
        agentHookStates.values.contains(.installed)
    }

    var agentsFound: [AgentKind] {
        AgentKind.allCases.filter { (agentHookStates[$0] ?? .notFound) != .notFound }
    }

    /// Agents on this Mac that do not have the hook yet.
    var agentsMissingHooks: [AgentKind] {
        agentsFound.filter { agentHookStates[$0] != .installed }
    }

    /// Add Sleep Steward's hook to every agent found on this Mac, or remove it from every agent.
    func setAgentHooks(installed: Bool) {
        guard !Self.previewSettings else { return }
        AgentHookSuspension.forget(in: .standard)
        var failure: Error?
        // One agent's unreadable settings do not stop the others.
        for target in AgentHookTarget.all {
            // A hook added, changed or removed: Codex has to be trusted (again).
            if target.agent == .codex, !installed || AgentHookInstaller.state(target) != .installed {
                setHeardFromCodex(false)
            }
            do {
                if !installed {
                    try AgentHookInstaller.uninstall(target)
                } else if AgentHookInstaller.state(target) != .notFound {
                    try AgentHookInstaller.install(target)
                }
            } catch {
                failure = error
            }
        }
        if let failure {
            errorMessage = String(localized: "The AI agent settings could not be changed: \(failure.localizedDescription)")
        }
        refreshAgentHooks(force: true)
    }

    // MARK: Journal

    func loadSleepLog() {
        guard !Self.previewSettings else { return }
        Task {
            if let events = try? await client.sleepLog() {
                sleepLog = events
            }
        }
    }

    // MARK: First run

    /// Send the first-run choices once the service answers (it may not run yet at the last step).
    func applyPendingFirstRun() {
        guard let result = pendingFirstRun, serviceRunning, status != nil else { return }
        pendingFirstRun = nil
        setKeepAwakeForAgents(result.choice == .agents)
        changeSettings {
            $0.enabled = result.choice != .macOS
            $0.hibernateDelayMinutes = result.hibernateDelayMinutes
            if result.choice == .screen {
                // Like most clamshell apps: awake with a screen, on battery too (within the battery
                // floor and heat guards); the idle delay of macOS still applies.
                $0.rules.append(Rule(display: .connected, action: .stayAwake))
            }
        }
    }
}

/// First-run screen 1 choice (spec section 5).
enum FirstRunChoice {
    /// Sleep with the lid closed, even with a screen plugged in; on a desktop Mac, sleep as usual.
    case sleep
    /// A rule: stay awake with an external screen, on battery too (within the Safety guards).
    case screen
    /// Stay awake while AI agents work (installs their hooks), then sleep.
    case agents
    /// Store edition only.
    case macOS
}

/// What the first-run assistant chose, applied once the background service answers
/// (`AppModel.pendingFirstRun`).
struct FirstRunResult {
    var choice: FirstRunChoice
    var hibernateDelayMinutes: Int
}
