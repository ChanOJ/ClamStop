import SwiftUI
import SleepStewardAppCore
import SleepStewardShared

/// Diagnostics: the health check (spec H4), what keeps the Mac awake (H2), the sleep journal (H3)
/// and problem reports.
struct DiagnosticsTab: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                OptionRow(title: "Health check",
                          note: "What could stop Sleep Steward from working on this Mac.") {
                    Button("Check Again") { model.checkAgain() }
                        .disabled(model.revealedChecks != nil)
                }
                ForEach(Array(model.healthChecks.enumerated()), id: \.element.id) { index, check in
                    HealthRow(model: model, check: check,
                              pending: index >= model.revealedChecks ?? .max)
                }
            }
            JournalSection(model: model)
            ReportSection(model: model)
            Section {
                OptionRow(title: "Reset settings",
                          note: "Go back to the settings of a new installation.") {
                    Button("Reset…", role: .destructive) { model.confirmReset = true }
                }
            }
        }
        .confirmationDialog("Reset all settings?", isPresented: $model.confirmReset) {
            Button("Reset", role: .destructive) { model.resetSettings() }
        } message: {
            if Edition.current.hasBackgroundService {
                Text("Rules, watched apps, safety limits, menu bar options, Open at Login and every other setting go back to their defaults. Sleep Steward removes its AI agent hooks and ends any Stay Awake session. The sleep journal is kept. The welcome assistant then opens.")
            } else {
                Text("Rules, safety limits, menu bar options and every other setting go back to their defaults. Sleep Steward turns off Open at Login and ends any Stay Awake session. The sleep journal is kept. The welcome assistant then opens.")
            }
        }
        .readsHealthFacts(model)
        // Back from the Finder: forget the old copies deleted there.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.recheckOldCopiesInTrash()
        }
    }
}

/// What keeps the Mac awake (spec H2) and the sleep journal (H3), each in its own window.
private struct JournalSection: View {
    @ObservedObject var model: AppModel
    @AppStorage(DefaultsKey.sleepReport) private var sleepReport = false

    /// A desktop Mac has no lid and no battery to speak of.
    private static let portable = Mac.hasLid

    var body: some View {
        Section {
            OptionRow(title: "What keeps my Mac awake?",
                      note: "The apps and services that stop your Mac from sleeping on its own, and since when.") {
                Button("Show…") { model.onShowAwake() }
                    .accessibilityLabel("Show what keeps my Mac awake")
            }
            OptionRow(title: "Sleep journal",
                      note: Edition.current.hasBackgroundService
                          ? (Self.portable
                              ? "What your Mac did: lid, sleep, wake and hibernation, screens, power adapter, disks, startups and shutdowns, and the battery used. Kept for 30 days, on this Mac only."
                              : "What your Mac did: sleep, wake and hibernation, screens, disks, startups and shutdowns. Kept for 30 days, on this Mac only.")
                          : (Self.portable
                              ? "What your Mac did: lid, sleep and wake, screens, power adapter, and the battery used. Kept for 30 days, on this Mac only."
                              : "What your Mac did: sleep and wake, and screens. Kept for 30 days, on this Mac only.")) {
                Button("Show…") { model.onShowJournal() }
                    .accessibilityLabel("Show the sleep journal")
                    .disabled(!model.serviceRunning)
            }
            OptionRow(title: "Sleep report",
                      note: Self.portable ? "After a sleep of 4 hours or more, a notification says how long it lasted and the battery used."
                          : "After a sleep of 4 hours or more, a notification says when and how long your Mac slept, and whether it hibernated.") {
                // Without notifications the report shows nothing: it stays off, and an alert says
                // why (owner, 2026-12-09), instead of an orange sign next to it.
                Toggle("Sleep report", isOn: Binding(
                    get: { sleepReport },
                    set: { on in
                        if on, model.notificationAccess == .denied {
                            model.sleepReportNeedsNotifications = true
                        } else {
                            sleepReport = on
                        }
                    }))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .alert("Notifications are turned off", isPresented: $model.sleepReportNeedsNotifications) {
                        Button("Open Notification Settings…") {
                            model.sleepReportWaitsForNotifications = true
                            model.openNotificationSettings()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("The sleep report is a notification. Allow Sleep Steward's notifications in System Settings, then turn the report on.")
                    }
            }
        }
    }
}

private struct ReportSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Report a problem")
                    .accessibilityAddTraits(.isHeader)
                Footnote(Edition.current.hasBackgroundService
                         ? "The diagnostics hold your settings (with the names of watched apps and commands), the checks above, the apps keeping your Mac awake, the sleep journal and Sleep Steward's log of the last hour. Sleep Steward sends nothing by itself: you read the report and send it."
                         : "The diagnostics hold your settings, the checks above, the apps keeping your Mac awake, the sleep journal and Sleep Steward's log of the last hour. Sleep Steward sends nothing by itself: you read the report and send it.")
                if Edition.current == .full {
                    Footnote("GitHub needs an account, and its issues are public.")
                }
                HStack {
                    if Edition.current == .full {
                        Button("Report on GitHub…") { model.reportOnGitHub() }
                    }
                    Button("Report by Email…") { model.reportByEmail() }
                    Spacer()
                    if model.preparingReport {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Collecting the diagnostics")
                    }
                    Button("Copy Diagnostics") { model.copyDiagnostics() }
                }
                .disabled(model.preparingReport)
                if let message = model.reportMessage {
                    // Under "Copy Diagnostics", where the eye is.
                    Text(message)
                        .font(.footnote)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }
}

/// One check: what was found, and for a problem, what to do.
private struct HealthRow: View {
    @ObservedObject var model: AppModel
    let check: HealthCheck
    /// Unticked for a moment by "Check Again". What follows the title keeps its room, so that the
    /// window does not change size.
    let pending: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row
            if check.kind == .service, check.level != .ok, !pending {
                ServiceHelp(model: model)
                    .padding(.leading, 26)
            }
        }
    }

    /// The approval's steps replace its short detail and button.
    private var showsSteps: Bool { check.kind == .service && model.serviceState == .requiresApproval }

    private var row: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // One element for VoiceOver: the level, then what was found.
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: pending ? "circle" : symbol)
                    .foregroundStyle(pending ? Color.secondary : color)
                    .frame(width: 18)
                    .accessibilityLabel(pending ? Text("Checking") : spokenLevel)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if check.level != .ok, !showsSteps, let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .opacity(pending ? 0 : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            if check.level != .ok, !showsSteps {
                fix
                    .opacity(pending ? 0 : 1)
                    .disabled(pending)
            }
        }
    }

    private var symbol: String { check.level.symbol }
    private var color: Color { check.level.color }
    private var spokenLevel: Text { check.level.spoken }

    private var title: String {
        let ok = check.level == .ok
        switch check.kind {
        case .appLocation:
            return ok ? String(localized: "Sleep Steward is in the Applications folder")
                : String(localized: "Sleep Steward is not in the Applications folder")
        case .formerApp:
            return String(localized: "ClamStop is still installed")
        case .service:
            return ok ? String(localized: "Background service running") : model.statusLine
        case .serviceVersion:
            return String(localized: "The background service is from another version of Sleep Steward")
        case .appSeen:
            return ok ? String(localized: "The background service sees the app")
                : String(localized: "The background service does not see the app")
        case .sleepDisabled:
            return ok ? String(localized: "No leftover setting blocks sleep")
                : String(localized: "A setting stops your Mac from sleeping")
        case .hibernateMode:
            return ok ? String(localized: "Hibernation mode as expected")
                : String(localized: "Sleep Steward did not put the hibernation mode back")
        case .scheduledWake:
            return ok ? String(localized: "No leftover wake-up")
                : String(localized: "A wake-up planned by Sleep Steward is left over")
        case .notifications:
            switch check.level {
            case .ok: return String(localized: "Notifications allowed")
            case .info where model.notificationAccess == .notAsked: return String(localized: "Notifications not allowed yet")
            default: return String(localized: "Notifications are turned off")
            }
        case .agentHooks:
            return ok ? String(localized: "No AI agent is missing its hook")
                : String(localized: "AI agents without Sleep Steward's hook")
        case .openAtLogin:
            return ok ? String(localized: "Sleep Steward opens at login")
                : String(localized: "Sleep Steward does not open at login")
        case .menuBarIcon:
            return ok ? String(localized: "Menu bar icon shown")
                : String(localized: "Menu bar icon hidden")
        }
    }

    private var detail: String? {
        switch check.kind {
        case .appLocation:
            return String(localized: "Move it there, then open it again.")
        case .formerApp:
            return AppModel.formerAppAdvice
        case .service:
            switch model.serviceState {
            case .requiresApproval:
                return String(localized: "Turn Sleep Steward on in System Settings > General > Login Items & Extensions.")
            case .notRegistered, .notResponding:
                return String(localized: "Installing it again often helps.")
            default:
                return nil
            }
        case .serviceVersion:
            return String(localized: "Restart your Mac to finish the update.")
        case .appSeen:
            return String(localized: "Sleep Steward does nothing until it does. Quit Sleep Steward, then open it again.")
        case .sleepDisabled:
            // The Store edition asks nobody to run commands as administrator.
            guard Edition.current.hasBackgroundService else {
                return String(localized: "Another tool or setting turned sleep off on this Mac.")
            }
            return String(localized: "\"disablesleep\" is on: your Mac cannot sleep. If no other tool needs it, turn it off in Terminal: \(Self.enableSleepCommand)")
        case .hibernateMode:
            return String(localized: "Sleep Steward changed \"hibernatemode\" to hibernate and could not put it back. Restore it in Terminal: \(hibernateCommand)")
        case .scheduledWake:
            return String(localized: "The background service removes it when it starts.")
        case .notifications:
            return String(localized: "Without them, you are not told when a safety guard lets your Mac sleep.")
        case .agentHooks:
            let names = model.healthFacts.agentsMissingHooks.formatted(.list(type: .and))
            return String(localized: "Sleep Steward cannot know when these work: \(names).")
        case .openAtLogin:
            return String(localized: "Sleep Steward only works while it runs.")
        case .menuBarIcon:
            return String(localized: "To open the settings, open Sleep Steward from the Applications folder.")
        }
    }

    private static let enableSleepCommand = "sudo pmset -a disablesleep 0"
    private var hibernateCommand: String {
        let mode = model.healthFacts.status?.hibernateModeToRestore
            ?? model.healthFacts.system?.defaultHibernateMode ?? HibernateMode.default()
        return "sudo pmset -a hibernatemode \(mode)"
    }

    @ViewBuilder private var fix: some View {
        switch check.kind {
        case .service where model.serviceState == .requiresApproval:
            Button("Open System Settings…") { model.openLoginItemsSettings() }
        case .service where model.serviceState == .notRegistered || model.serviceState == .notResponding:
            Button("Reinstall Background Service") { model.reinstallService() }
        case .scheduledWake:
            Button("Reinstall Background Service") { model.reinstallService() }
        case .sleepDisabled where Edition.current.hasBackgroundService:
            copyButton(Self.enableSleepCommand)
        case .hibernateMode:
            copyButton(hibernateCommand)
        case .notifications:
            Button("Open Notification Settings…") { model.openNotificationSettings() }
        case .agentHooks:
            Button("Install Hooks") { model.setAgentHooks(installed: true) }
        case .openAtLogin:
            Button("Open at Login") { model.setLaunchAtLogin(true) }
        case .formerApp:
            Button("Open ClamStop") { model.openFormerApp() }
        default:
            EmptyView()
        }
    }

    private func copyButton(_ command: String) -> some View {
        Button("Copy Command") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            VoiceOver.say(String(localized: "Command copied"))
        }
    }
}

/// How a level looks, in the list and on the Diagnostics tab.
extension HealthCheck.Level {
    var symbol: String {
        switch self {
        case .ok: "checkmark.circle.fill"
        case .info: "info.circle"
        case .warning: "exclamationmark.triangle.fill"
        case .problem: "xmark.octagon.fill"
        }
    }

    /// The level's color, from `Contrast.swift`: at least 4.5:1 against the window's background in
    /// both appearances (WCAG AA), for the badge of the Diagnostics tab and these rows.
    var color: Color { Color(nsColor: nsColor) }

    var spoken: Text {
        switch self {
        case .ok: Text("OK")
        case .info: Text("Note")
        case .warning: Text("Warning")
        case .problem: Text("Problem")
        }
    }
}

/// Under the service's row while it does not run: the old copy in the Trash, then the approval
/// (owner's mockup, 2026-12-09; the welcome's approval step says the same).
private struct ServiceHelp: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let approval = model.serviceState == .requiresApproval
            let numbered = approval && model.oldCopyInTrash
            if numbered { Text("1. Remove the old copy").font(.headline) }
            OldCopyInTrashNote(model: model)
            if approval {
                if numbered { Text("2. Turn on Sleep Steward").font(.headline).padding(.top, 6) }
                Group {
                    ApprovalIllustration.usesOldSectionName
                        ? Text("Click Open System Settings, then under Allow in the Background, turn on Sleep Steward:")
                        : Text("Click Open System Settings, then under Background App Activity, turn on Sleep Steward:")
                }
                .fixedSize(horizontal: false, vertical: true)
                ApprovalIllustration()
                HStack {
                    Button("Open System Settings…") { model.openLoginItemsSettings() }
                    Button("Reinstall Background Service") { model.reinstallService() }
                }
                Footnote("Already turned on? After an update, use Reinstall Background Service, then turn Sleep Steward on again if asked.")
            }
        }
    }
}
