import SwiftUI
import SleepStewardShared

/// First-run assistant (spec section 5): what the lid does (on a desktop Mac: whether AI agents
/// keep it awake), the background service approval, then hibernation. Only choices that already
/// work are offered.
struct WelcomeView: View {
    @ObservedObject var model: AppModel
    let close: () -> Void

    /// A desktop Mac has no lid (no internal battery): its first screen asks about AI agents.
    private static let portable = Mac.hasLid

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if Edition.current.hasBackgroundService {
                Text("Step \(stepNumber) of \(stepCount)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                switch model.firstRunStep {
                case 3: hibernationStep
                case 2: approvalStep
                default:
                    if Self.portable { lidStep } else { agentsStep }
                }
            } else {
                storeStep
            }
        }
        .padding(28)
        .frame(width: 560, alignment: .leading)
    }

    /// Without the approval screen (service already allowed) the hibernation screen is step 2 of 2.
    private var skipsApproval: Bool {
        model.firstRunStep == 1 ? model.serviceRunning : model.firstRunSkipsApproval
    }
    private var stepCount: Int { skipsApproval ? 2 : 3 }
    private var stepNumber: Int {
        skipsApproval && model.firstRunStep == 3 ? 2 : model.firstRunStep
    }

    // MARK: Screen 1

    private var lidStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("What should happen when you close the lid?",
                    detail: "You can change and fine-tune this at any time in Settings.")
            VStack(spacing: 10) {
                ChoiceCard(
                    symbol: "moon.zzz",
                    title: "Sleep, even when a screen is plugged in",
                    detail: "Like a MacBook with nothing connected: close the lid and it sleeps.",
                    isSelected: model.firstRunChoice == .sleep
                ) { model.firstRunChoice = .sleep }
                ChoiceCard(
                    symbol: "display",
                    title: "Stay awake when a screen is plugged in",
                    detail: "With a screen plugged in, your Mac keeps working with the lid closed, even on battery. It still goes to sleep after the idle time set in macOS, unless an app or Sleep Steward keeps it awake.",
                    isSelected: model.firstRunChoice == .screen
                ) { model.firstRunChoice = .screen }
                ChoiceCard(
                    symbol: "sparkles",
                    title: "Stay awake while AI agents work, then sleep",
                    detail: "For Claude Code, Codex, Cursor and others: your Mac keeps working, even with the lid closed, and sleeps when they are done.",
                    info: "Sleep Steward adds a small hook to the agents’ settings so they can tell it when they work.",
                    warning: "With the lid closed, your Mac can get hot, especially in a bag. If it gets too hot, Sleep Steward puts it to sleep.",
                    isSelected: model.firstRunChoice == .agents
                ) { model.firstRunChoice = .agents }
            }
            HStack {
                Spacer()
                Button("Continue") {
                    model.firstRunSkipsApproval = model.serviceRunning
                    model.firstRunStep = model.firstRunSkipsApproval ? 3 : 2
                }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: Screen 1 on a desktop Mac

    private var agentsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Should your \(Mac.name) stay awake while AI agents work?",
                    detail: "You can change and fine-tune this at any time in Settings.")
            VStack(spacing: 10) {
                ChoiceCard(
                    symbol: "sparkles",
                    title: "Stay awake while AI agents work, then sleep",
                    detail: "For Claude Code, Codex, Cursor and others: your \(Mac.name) keeps working until they are done, then sleeps as usual.",
                    info: "Sleep Steward adds a small hook to the agents’ settings so they can tell it when they work.",
                    isSelected: model.firstRunChoice == .agents
                ) { model.firstRunChoice = .agents }
                ChoiceCard(
                    symbol: "moon.zzz",
                    title: "Sleep as usual",
                    detail: "Your \(Mac.name) sleeps when its screen turns off, unless an app prevents it.",
                    isSelected: model.firstRunChoice == .sleep
                ) { model.firstRunChoice = .sleep }
            }
            HStack {
                Spacer()
                Button("Continue") {
                    model.firstRunSkipsApproval = model.serviceRunning
                    model.firstRunStep = model.firstRunSkipsApproval ? 3 : 2
                }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: Store edition: one screen

    private var storeStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("What should happen when you close the lid?",
                    detail: "You can change and fine-tune this at any time in Settings.")
            VStack(spacing: 10) {
                ChoiceCard(
                    symbol: "moon.zzz",
                    title: "Sleep, even when a screen is plugged in",
                    detail: "Like a MacBook with nothing connected: close the lid and it sleeps.",
                    isSelected: model.firstRunChoice == .sleep
                ) { model.firstRunChoice = .sleep }
                ChoiceCard(
                    symbol: "laptopcomputer",
                    title: "Do what macOS does",
                    detail: "Sleep Steward does nothing when you close the lid.",
                    isSelected: model.firstRunChoice == .macOS
                ) { model.firstRunChoice = .macOS }
            }
            Text("Sleep Steward works while it runs: look for its icon in the menu bar.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Done") { finish() }
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func finish() {
        model.pendingFirstRun = FirstRunResult(choice: model.firstRunChoice,
                                               hibernateDelayMinutes: model.firstRunDelay)
        model.applyPendingFirstRun()
        close()
    }

    // MARK: Screen 2

    private func stepTitle(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.headline).padding(.top, 6)
    }

    private var approvalStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            if Self.portable {
                heading("Allow Sleep Steward in System Settings",
                        detail: "To put your Mac to sleep and stop it using the battery, Sleep Steward uses a small background service. macOS asks you to allow it once.")
            } else {
                heading("Allow Sleep Steward in System Settings",
                        detail: "To put your \(Mac.name) to sleep and hibernate it, Sleep Steward uses a small background service. macOS asks you to allow it once.")
            }
            if model.oldCopyInTrash, !model.serviceRunning {
                // Two steps: the old copy first, then the approval (owner's mockup, 2026-12-09).
                stepTitle("1. Remove the old copy")
                OldCopyInTrashNote(model: model)
                stepTitle("2. Turn on Sleep Steward")
                ApprovalIllustration.usesOldSectionName
                    ? Text("Click Open System Settings, then under Allow in the Background, turn on Sleep Steward:")
                    : Text("Click Open System Settings, then under Background App Activity, turn on Sleep Steward:")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("1. Click Open System Settings.")
                    ApprovalIllustration.usesOldSectionName
                        ? Text("2. Under Allow in the Background, turn on Sleep Steward:")
                        : Text("2. Under Background App Activity, turn on Sleep Steward:")
                }
            }
            ApprovalIllustration()
            HStack(spacing: 12) {
                Button("Open System Settings") { model.openLoginItemsSettings() }
                    .disabled(model.serviceRunning)
                if model.serviceRunning {
                    Label("Done: Sleep Steward is allowed.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                    Text("Waiting for you to turn it on…")
                        .foregroundStyle(.secondary)
                }
            }
            Text("If Sleep Steward quits when you turn it on, open it again from the Applications folder.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                Button("Back") { model.firstRunStep = 1 }
                Spacer()
                Button("Continue") { model.firstRunStep = 3 }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.serviceRunning)
            }
        }
        // VoiceOver hears the wait end, as the screen shows it.
        .onChange(of: model.serviceRunning) { _, running in
            guard running else { return }
            AccessibilityNotification.Announcement(String(localized: "Done: Sleep Steward is allowed.")).post()
        }
    }

    // MARK: Screen 3

    @ViewBuilder private var hibernationStep: some View {
        if Self.portable { portableHibernationStep } else { desktopHibernationStep }
    }

    private var portableHibernationStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("When your Mac has been asleep for a while, should it stop using the battery completely?",
                    detail: "To do this, it saves its memory to disk and turns itself off (this is called hibernation), so the battery is still charged days later. Waking up then takes a few seconds longer.")
            VStack(spacing: 10) {
                ChoiceCard(
                    symbol: "battery.100",
                    title: "After 1 hour",
                    detail: "Quick wake-ups during the day, a full battery the next morning.",
                    isSelected: model.firstRunDelay == SleepStewardSettings.defaultDelayMinutes
                ) { model.firstRunDelay = SleepStewardSettings.defaultDelayMinutes }
                ChoiceCard(
                    symbol: "moon",
                    title: "Never",
                    detail: "Your Mac only sleeps. It wakes up at once, but the battery slowly runs down.",
                    isSelected: model.firstRunDelay == SleepStewardSettings.never
                ) { model.firstRunDelay = SleepStewardSettings.never }
            }
            Text("You can choose another delay in Settings, from immediately to 4 hours.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            hibernationButtons
        }
    }

    /// No battery: hibernation saves power and survives a power cut.
    private var desktopHibernationStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("When your \(Mac.name) has been asleep for a while, should it turn itself off?",
                    detail: "To do this, it saves its memory to disk and turns itself off (this is called hibernation): it then uses no power, and your work survives a power cut. Waking up then takes a few seconds longer.")
            VStack(spacing: 10) {
                ChoiceCard(
                    symbol: "powerplug",
                    title: "After 1 hour",
                    detail: "Quick wake-ups during the day, no power used overnight.",
                    isSelected: model.firstRunDelay == SleepStewardSettings.defaultDelayMinutes
                ) { model.firstRunDelay = SleepStewardSettings.defaultDelayMinutes }
                ChoiceCard(
                    symbol: "moon",
                    title: "Never",
                    detail: "Your \(Mac.name) only sleeps. It wakes up at once, but keeps drawing a little power.",
                    isSelected: model.firstRunDelay == SleepStewardSettings.never
                ) { model.firstRunDelay = SleepStewardSettings.never }
            }
            Text("You can choose another delay in Settings, from 5 minutes to 4 hours.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            hibernationButtons
        }
    }

    private var hibernationButtons: some View {
        HStack {
            Button("Back") { model.firstRunStep = model.firstRunSkipsApproval ? 1 : 2 }
            Spacer()
            Button("Done") { finish() }
                .keyboardShortcut(.defaultAction)
        }
    }

    private func heading(_ title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.title2.bold())
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// About tab of the settings window (spec J6). Full edition: website, source code and a
/// discreet "Buy me a coffee" link; Store edition: only a neutral Help link.
struct AboutTab: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? SleepStewardVersion.current
        guard let build = info?["CFBundleVersion"] as? String, build != short else { return short }
        return "\(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text(verbatim: Edition.current.appName)
                .font(.title.bold())
            Text("Version \(version)")
                .foregroundStyle(.secondary)
            // The Store edition has no AI agents or watched apps: no long tasks.
            // Also on the website: site/src/build.py reads this expression and its translations.
            Group {
                if Mac.hasLid || !Edition.current.hasBackgroundService {
                    Text(Edition.current.hasBackgroundService
                         ? "Fine-tune how your MacBook sleeps when you close the lid, plug in an external screen, or leave long tasks running."
                         : "Fine-tune how your MacBook sleeps when you close the lid or plug in an external screen.")
                } else {
                    Text("Fine-tune how your \(Mac.name) sleeps, hibernates, and stays awake while long tasks run.")
                }
            }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            HStack(spacing: 16) {
                if Edition.current == .full {
                    Link("Website", destination: Links.website)
                    Link("Source code", destination: Links.sourceCode)
                    Link("Vote for features", destination: Links.featureVote)
                } else {
                    Link("Help", destination: Links.help)
                    Link("Privacy Policy", destination: Links.privacy)
                }
            }
            .padding(.top, 4)
            if Edition.current == .full {
                DonationLink(text: "Sleep Steward is free and open source. You can help pay for the Apple developer and AI accounts, and thank me for the time spent building it.")
                    .padding(.top, 4)
                Text("AI agent support is based on ideas from [clamshut](https://github.com/IshaanChamoli/clamshut) by Ishaan Chamoli (MIT license).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: "© 2026 ChanOJ · MIT License")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 6)
        }
        .frame(width: 360)
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}
