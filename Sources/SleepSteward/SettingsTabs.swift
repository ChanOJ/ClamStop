import SwiftUI
import SleepStewardShared

// The settings tabs after General (spec section 5). Each tab only shows settings that already
// work; the others arrive with their features.

/// Binding to one setting, sent to the daemon on change.
@MainActor
func setting<Value>(_ model: AppModel, _ keyPath: WritableKeyPath<SleepStewardSettings, Value>) -> Binding<Value> {
    Binding(get: { model.settings[keyPath: keyPath] },
            set: { value in model.changeSettings { $0[keyPath: keyPath] = value } })
}

/// Stay Awake: the screens (spec C3), AI agents and their hooks (C7, I5), the watched apps (C5).
struct StayAwakeTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                OptionRow(title: "Screens while staying awake",
                          note: Mac.hasLid ? "For Stay Awake from the menu. With the lid closed, the built-in screen always turns off."
                              : "For Stay Awake from the menu.") {
                    Picker("Screens while staying awake", selection: setting(model, \.keepScreensOn)) {
                        Text("Let them sleep").tag(false)
                        Text("Keep them on").tag(true)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .disabled(!model.serviceRunning)
            } footer: {
                if !Edition.current.hasBackgroundService {
                    Footnote("With the lid closed, your Mac can stay awake only with the power adapter and an external screen plugged in.")
                }
            }
            if Edition.current.hasBackgroundService {
                Section {
                    OptionRow(title: "Stay awake while AI agents work",
                              note: "Claude Code, Codex, Cursor and others. Your Mac sleeps about \(Int(AgentTracker.gracePeriod)) seconds after they are all done, in case one starts again.") {
                        HStack(spacing: 6) {
                            HelpButton("About AI agents", isPresented: $model.showAgentHelp) { AgentHelpView() }
                            // Also installs or removes the hooks and the AI apps (spec I5).
                            Toggle("Stay awake while AI agents work", isOn: Binding(
                                get: { model.settings.keepAwakeForAgents },
                                set: { model.setKeepAwakeForAgents($0) }))
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                    }
                    // Like the watched apps: agents keep nothing awake while Sleep Steward is off.
                    .disabled(!model.serviceRunning || !model.settings.enabled)
                    // Same rows as the watched apps: name, then what the agent does now.
                    // Only agents with the hook: the others cannot report anything.
                    ForEach(model.agentsFound.filter { model.agentHookStates[$0] == .installed }, id: \.self) { agent in
                        HStack(spacing: 10) {
                            AgentIcon(agent: agent)
                                .frame(width: 22, height: 22)
                                .accessibilityHidden(true)
                            Text(verbatim: agent.displayName)
                            if agent == .codex {
                                HelpButton(model.heardFromCodex ? "About the Codex hook" : "Sleep Steward has not heard from Codex yet.",
                                           isPresented: $model.showCodexHelp, warning: !model.heardFromCodex) {
                                    CodexHookHelpView(heard: model.heardFromCodex)
                                }
                            }
                            Spacer(minLength: 8)
                            agentState(agent)
                        }
                    }
                    // AI apps without a hook, watched while the switch is on.
                    if model.settings.keepAwakeForAgents {
                        ForEach(model.settings.watchedApps.filter(KnownApps.isAI)) { app in
                            WatchedAppRow(model: model, app: app, removable: false)
                        }
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if let agentsNote { Footnote(agentsNote) }
                        if Mac.hasLid {
                            Footnote("With the lid closed, your Mac can get hot: the Safety tab puts it to sleep if it gets too hot.")
                        }
                    }
                }
                WatchedAppsSection(model: model)
            }
        }
    }

    /// Only when nothing was found: the ⓘ popover tells about the hooks (owner's request, 2026-12-08).
    private var agentsNote: LocalizedStringKey? {
        guard model.agentsFound.isEmpty && model.knownApps.allSatisfy({ !KnownApps.isAI($0) }) else { return nil }
        return "No supported AI agent was found on this Mac."
    }

    /// "Idle", "Working now" or "Finishing", as for the watched apps.
    @ViewBuilder private func agentState(_ agent: AgentKind) -> some View {
        let sessions = (model.status?.agents ?? []).filter { $0.agent == agent }
        if sessions.isEmpty || !model.settings.keepAwakeForAgents {
            Text("Idle").foregroundStyle(.secondary)
        } else if sessions.allSatisfy(\.finishing) {
            Text("Finishing").foregroundStyle(Color.accentColor)
        } else {
            Text("Working now").foregroundStyle(Color.accentColor)
        }
    }
}

/// Safety: guards that end staying awake with the lid closed (spec E1, E2, E3, E5), then
/// hibernation on a low battery.
struct SafetyTab: View {
    @ObservedObject var model: AppModel
    @AppStorage(DefaultsKey.lockOnLidClose) private var lockOnLidClose = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    ToggleRow(title: "Sleep when the Mac gets hot",
                              note: "With the lid closed, a very hot Mac goes to sleep to cool down.",
                              recommended: true,
                              isOn: setting(model, \.heatGuard))
                    if !model.settings.heatGuard {
                        HeatGuardWarning()
                    }
                }
                // Always so in the Store edition: a closed lid cannot be held on battery.
                if Edition.current.hasBackgroundService {
                    ToggleRow(title: "Sleep when the power adapter is unplugged",
                              note: "Only while staying awake with the lid closed.",
                              isOn: setting(model, \.onlyWhileCharging))
                }
                OptionRow(title: "Longest time to stay awake",
                          note: "Ends staying awake with the lid closed after this time.") {
                    Picker("Longest time to stay awake", selection: setting(model, \.maxAwakeHours)) {
                        ForEach(SleepStewardSettings.maxAwakeHourChoices, id: \.self) { hours in
                            Text(hoursTitle(hours)).tag(hours)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            } header: {
                Text("These settings apply when the lid is closed")
            }
            .disabled(!model.serviceRunning)
            // Mac App Store edition: with the lid closed it stays awake only on the power adapter.
            if Edition.current.hasBackgroundService { BatteryLevelSection(model: model) }
            if Edition.current == .full {
                Section {
                    LockBeforeSleepRow()
                    ToggleRow(title: "Lock the screen when the lid closes",
                              note: "While Sleep Steward keeps your Mac awake with the lid closed. Not with an external screen: you may be working on it.",
                              isOn: warnsAboutKeychain($lockOnLidClose))
                } header: {
                    Text("Screen lock")
                }
            }
        }
    }

    private func hoursTitle(_ hours: Int) -> String {
        switch hours {
        case 0: String(localized: "No limit")
        case 1: String(localized: "1 hour")
        default: String(localized: "\(hours) hours")
        }
    }
}

/// Shown while the heat guard is off.
private struct HeatGuardWarning: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityLabel("Warning")
            Text("With this off, your Mac stays awake with the lid closed even when it gets too hot.")
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Same as the warnings of the first-run choices.
        .font(.callout)
        .foregroundStyle(.orange)
        .accessibilityElement(children: .combine)
        .onAppear { VoiceOver.say(String(localized: "Warning: the heat guard is off")) }
    }
}

/// Battery levels: end staying awake (spec E1), hibernate when low (spec B3).
private struct BatteryLevelSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Section {
            OptionRow(title: "Sleep when the battery falls below",
                      note: "Ends staying awake with the lid closed, to keep enough battery.",
                      recommended: true) {
                HStack(spacing: 6) {
                    if model.settings.batteryFloorPercent != SleepStewardSettings.noBatteryFloor {
                        NotificationWarning(model: model, id: "batteryFloor",
                                            message: "You are not warned before your Mac sleeps for its battery, and cannot choose Don't Sleep, until macOS allows Sleep Steward's notifications.")
                    }
                    Picker("Sleep when the battery falls below", selection: setting(model, \.batteryFloorPercent)) {
                        Text("Disabled").tag(SleepStewardSettings.noBatteryFloor)
                        ForEach(SleepStewardSettings.batteryFloorChoices, id: \.self) { Text(verbatim: $0.formatted(.percent)).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .disabled(!model.serviceRunning)
            if Edition.current.hasBackgroundService {
                OptionRow(title: "Hibernate when the battery is low",
                          note: "On battery, at this level or below, your Mac stops using the battery completely once the lid is closed, even if it was staying awake.") {
                    HStack {
                        Picker("Battery level for hibernation", selection: setting(model, \.lowBatteryPercent)) {
                            ForEach([5, 10, 15, 20, 25, 30], id: \.self) { Text(verbatim: $0.formatted(.percent)).tag($0) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .disabled(!model.settings.lowBatteryHibernation)
                        Toggle("Hibernate when the battery is low", isOn: setting(model, \.lowBatteryHibernation))
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
                .disabled(!model.serviceRunning || !model.settings.enabled)
            }
        }
    }
}

/// Help popover next to "Stay awake while AI agents work".
struct AgentHelpView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About AI agents")
                .font(.headline)
            if Mac.hasLid {
                Text("Close the lid while an AI agent is working: your Mac stays awake until the task ends, then goes to sleep as usual.")
            } else {
                Text("While an AI agent is working, your \(Mac.name) stays awake until the task ends, then goes to sleep as usual.")
            }
            Text("Supported: \(AgentKind.allCases.map(\.displayName).formatted(.list(type: .and))).")
            Text("With your agreement, Sleep Steward adds a small hook to each agent's settings: the agent tells Sleep Steward when a task starts and ends. Sleep Steward also checks that the agent is still busy, so a crashed agent does not keep your Mac awake.")
            Text("Aider, Ollama, LM Studio and other AI apps without a hook are watched like the apps below.")
            Text("Only technical details reach Sleep Steward: the event (task started, ended…), a session identifier, the agent's process number and the location of its transcript file, to see when it was last written.")
            Text("Your messages and the agent's answers are never sent or read, and nothing leaves your Mac.")
            if Mac.hasLid {
                Text("With the lid closed, the guards of the Safety tab apply: low battery, heat, power adapter unplugged, longest time.")
            }
            Text("Based on ideas from clamshut by Ishaan Chamoli (MIT license).")
                .foregroundStyle(.secondary)
            #if !APPSTORE
            Link(destination: URL(string: "https://github.com/IshaanChamoli/clamshut")!) {
                Text(verbatim: "github.com/IshaanChamoli/clamshut")
            }
            #endif
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 320, alignment: .leading)
        .padding(16)
    }
}

/// Help popover on the Codex row: Codex skips a hook until the person trusts it.
struct CodexHookHelpView: View {
    let heard: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("About the Codex hook")
                .font(.headline)
            if !heard {
                Text("Sleep Steward has not heard from Codex yet. This warning goes away at the first Codex task.")
            }
            Text("Codex runs a new hook only once you trust it: in the ChatGPT app, open Settings > Hooks and trust the Sleep Steward hooks; on the command line, type /hooks.")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 320, alignment: .leading)
        .padding(16)
    }
}

/// "Stay Awake > Until…" (spec C1): stay awake until a time of day.
struct SessionUntilView: View {
    @ObservedObject var model: AppModel
    let close: () -> Void

    /// The chosen time today, or tomorrow when it has already passed.
    private var endDate: Date {
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.hour, .minute], from: model.sessionUntil)
        let now = Date()
        let today = calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: now) ?? now
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Keep your Mac awake until:")
            HStack(spacing: 12) {
                DatePicker("Time", selection: $model.sessionUntil, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.stepperField)
                    .labelsHidden()
                // Back to the current time, to step up from there. The next minute, so that
                // the end stays today.
                Button("Now") {
                    let now = Date()
                    model.sessionUntil = Calendar.current.date(byAdding: .minute, value: 1, to: now) ?? now
                }
                .buttonStyle(.link)
            }
            Text(Calendar.current.isDateInToday(endDate) ? "Today" : "Tomorrow")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { close() }
                    .keyboardShortcut(.cancelAction)
                Button("Stay Awake") {
                    model.startSession(until: endDate)
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 300)
    }
}

/// The icon of the agent's app when it is installed (Claude, Cursor, Codex, Antigravity, Mistral
/// Vibe), read from the app itself; a terminal for command-line agents. Codex is part of the
/// ChatGPT app, which ships a Codex icon next to its own (seen in 26.1120, 2026-12-01).
struct AgentIcon: View {
    let agent: AgentKind

    private static let appNames: [AgentKind: String] = [
        .claude: "Claude", .cursor: "Cursor", .antigravity: "Antigravity",
    ]
    /// Found by identifier: the app that holds Codex is not named after it, and "Vibe.app" is
    /// too common a name (Mistral's desktop app, 1.8.0 seen 2026-12-04).
    private static let bundleIDs: [AgentKind: String] = [
        .codex: "com.openai.codex", .vibe: "ai.mistral.lechat.desktop",
    ]

    var body: some View {
        if let image = Self.image(agent) {
            Image(nsImage: image)
                .resizable()
        } else {
            Image(systemName: "terminal")
                .foregroundStyle(.secondary)
        }
    }

    private static func image(_ agent: AgentKind) -> NSImage? {
        guard let path = appPath(agent) else { return nil }
        if agent == .codex, let icon = NSImage(contentsOfFile: path + "/Contents/Resources/icon-codex-light.png") {
            return icon
        }
        return NSWorkspace.shared.icon(forFile: path)
    }

    private static func appPath(_ agent: AgentKind) -> String? {
        if let id = bundleIDs[agent] {
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path
        }
        guard let name = appNames[agent] else { return nil }
        let roots = ["/Applications", NSHomeDirectory() + "/Applications"]
        return roots.map { "\($0)/\(name).app" }.first { FileManager.default.fileExists(atPath: $0) }
    }
}

/// "Lock the screen when your Mac sleeps", shown in General on a desktop Mac and in Safety on a
/// laptop: one view, so both tabs keep the same text and the same stored value.
struct LockBeforeSleepRow: View {
    @AppStorage(DefaultsKey.lockBeforeSleep) private var lockBeforeSleep = false

    var body: some View {
        ToggleRow(title: "Lock the screen when your Mac sleeps",
                  note: "Your \(Mac.name) asks you to identify yourself when it wakes. The lock screen first shows for a second before it sleeps.",
                  isOn: warnsAboutKeychain($lockBeforeSleep))
    }
}

/// A screen lock switch that, when turned on, says once that macOS may ask for the keychain
/// (`KeychainWarning`). Not at the lock itself: the screen locks and sleeps at once, so nobody
/// saw that notification there (Mac mini test, 2026-12-08).
func warnsAboutKeychain(_ isOn: Binding<Bool>) -> Binding<Bool> {
    Binding(get: { isOn.wrappedValue }, set: { on in
        isOn.wrappedValue = on
        if on { KeychainWarning.warnIfNeeded() }
    })
}
