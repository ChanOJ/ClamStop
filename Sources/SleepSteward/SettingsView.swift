import SwiftUI
import SleepStewardAppCore
import SleepStewardShared

/// Content of the settings window: a tab bar over seven tabs (spec section 5). Only settings with
/// real behavior behind them are shown.
struct SettingsRootView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            SettingsTabBar(selection: $model.settingsTab, diagnostics: model.healthFlag)
            Divider()
            // A tab taller than `tallestTab` or the screen scrolls.
            HeightCap(maximum: Self.maximumTabHeight) {
                Group {
                    switch model.settingsTab {
                    case .general: GeneralTab(model: model)
                    case .sessions: StayAwakeTab(model: model).onAppear { model.refreshAgentHooks(force: true) }
                    case .rules: RulesTab(model: model)
                    case .safety: SafetyTab(model: model)
                    case .diagnostics: DiagnosticsTab(model: model)
                    case .app: AppTab(model: model)
                    case .about: AboutTab()
                    }
                }
                .formStyle(.grouped)
            }
        }
        .frame(width: 640)
        .confirmationDialog("Uninstall Sleep Steward?", isPresented: $model.confirmUninstall) {
            Button("Uninstall", role: .destructive) { model.uninstall() }
        } message: {
            Text("Sleep Steward restores the default sleep settings, removes its background service and login item, then moves itself to the Trash and quits.")
        }
        .alert("Sleep Steward could not restore the sleep settings", isPresented: $model.confirmUninstallWithoutRestore) {
            Button("Copy Command") { model.copyRestoreDefaultsCommand() }
            Button("Uninstall Anyway", role: .destructive) { model.uninstall(anyway: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The background service is not responding: the hibernation mode and sleep may stay as Sleep Steward set them. Copy the command and run it in Terminal. If you uninstall anyway, Sleep Steward stays in place so that the command still works: move it to the Trash afterwards.\n\n\(model.restoreDefaultsCommand)")
        }
        .alert(Text(verbatim: Edition.current.appName), isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onAppear { model.refresh() }
        // For the badge of the Diagnostics tab and the warning signs next to the settings that
        // need notifications.
        .readsHealthFacts(model)
    }

    /// Tabs taller than this scroll (Diagnostics, mostly while the service waits for approval),
    /// so that the window keeps a steady height (owner, 2026-12-09). General just fits.
    private static let tallestTab: CGFloat = 680

    /// At most `tallestTab`, and what is left of the screen below the title bar and the tab bar.
    private static var maximumTabHeight: CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 800
        let chrome: CGFloat = 100
        // Development aid (`--max-tab-height <points>`): check scrolling on a large screen.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--max-tab-height"), i + 1 < args.count, let value = Double(args[i + 1]) {
            return value
        }
        return min(tallestTab, screen - chrome)
    }
}

/// Its content at its ideal height, up to `maximum`: beyond that, the content (a form) scrolls.
private struct HeightCap: Layout {
    let maximum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let ideal = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: ideal.width, height: min(ideal.height, maximum))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

/// Tabs of the settings window.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case sessions
    case rules
    case safety
    case diagnostics
    case app
    case about

    var id: String { rawValue }

    /// Shown in the tab bar and spoken by VoiceOver.
    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .sessions: String(localized: "Stay Awake")
        case .rules: String(localized: "Rules")
        case .safety: String(localized: "Safety")
        case .diagnostics: String(localized: "Diagnostics")
        case .app: String(localized: "App")
        case .about: String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .sessions: "cup.and.saucer"
        case .rules: "list.bullet.rectangle"
        case .safety: "checkmark.shield"
        case .diagnostics: "stethoscope"
        case .app: "slider.horizontal.3"
        case .about: "info.circle"
        }
    }

    /// `--tab <name>` (previews and snapshots), otherwise General.
    static var initial: SettingsTab {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--tab"), i + 1 < args.count,
              let tab = SettingsTab(rawValue: args[i + 1]), shown.contains(tab) else { return .general }
        return tab
    }

    /// The tabs of this Mac: on a desktop Mac (no lid), rules choose a lid action and every
    /// Safety guard applies with the lid closed, so neither tab is shown; its screen lock moves to
    /// General.
    static var shown: [SettingsTab] {
        Mac.hasLid ? allCases : allCases.filter { $0 != .rules && $0 != .safety }
    }
}

/// Tab bar at the top of the settings window, in the style of macOS settings toolbars.
private struct SettingsTabBar: View {
    @Binding var selection: SettingsTab
    /// Shown on the Diagnostics tab's icon, with the symbol and color of its row in the list.
    var diagnostics: HealthCheck.Level?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.shown) { tab in
                let selected = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol)
                            .font(.title2)
                            .frame(height: 24)
                            .overlay(alignment: .topTrailing) {
                                if tab == .diagnostics, let diagnostics {
                                    Image(systemName: diagnostics.symbol)
                                        .font(.system(size: 10))
                                        .foregroundStyle(diagnostics.color)
                                        .offset(x: 8, y: -2)
                                }
                            }
                        Text(tab.title)
                            .font(.caption)
                    }
                    // Wider for a long title in another language.
                    .fixedSize()
                    .padding(.horizontal, 4)
                    .frame(minWidth: 74, minHeight: 50, maxHeight: 50)
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .background(RoundedRectangle(cornerRadius: 6)
                        .fill(selected ? Color.primary.opacity(0.1) : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityValue((tab == .diagnostics ? diagnostics?.spoken : nil) ?? Text(verbatim: ""))
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings tabs")
    }
}

/// General: the live sentence, the simple settings, the background service, the donation link.
struct GeneralTab: View {
    @ObservedObject var model: AppModel
    @AppStorage(DefaultsKey.showMenuBarIcon) private var showMenuBarIcon = true
    @AppStorage(DefaultsKey.menuBarIconStyle) private var menuBarIconStyle = MenuBarIconStyle.standard
    @AppStorage(DefaultsKey.showTimeLeft) private var showTimeLeft = false
    @AppStorage(DefaultsKey.animateBadge) private var animateBadge = true
    @AppStorage(DefaultsKey.lockBeforeSleep) private var lockBeforeSleep = false

    private var settings: SleepStewardSettings { model.settings }

    /// macOS sleeps the Mac when its screen turns off; the delay is in Lock Screen settings,
    /// which the person did not find on the Mac mini (2026-12-08). Its value shows on the row.
    private var inactiveRow: some View {
        OptionRow(title: "Sleep when inactive",
                  note: Mac.hasLid
                      ? "With the lid open, your Mac sleeps when its screen turns off, as set in Lock Screen settings."
                      : "Your \(Mac.name) sleeps when its screen turns off, as set in Lock Screen settings: \"Turn display off when inactive\".") {
            HStack(spacing: 10) {
                if let minutes = model.healthFacts.system?.displaySleepMinutes {
                    Text(Self.inactiveDelay(minutes)).foregroundStyle(.secondary)
                }
                // Short, so that the value fits beside it; the note names Lock Screen settings.
                Button("Change…") { model.openLockScreenSettings() }
                    .help(String(localized: "Open Lock Screen Settings"))
            }
        }
    }

    /// "10 minutes", "1 hour", "Never".
    static func inactiveDelay(_ minutes: Int) -> String {
        guard minutes > 0 else { return String(localized: "Never") }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.hour, .minute]
        return formatter.string(from: TimeInterval(minutes * 60)) ?? "\(minutes)"
    }

    /// With separate battery settings, this delay applies on power adapter only.
    private var hibernateTitle: LocalizedStringKey {
        settings.separateBatterySettings && Mac.hasLid ? "Hibernate on power adapter" : "Hibernate"
    }

    var body: some View {
        Form {
            Section {
                TabHeader(symbol: "moon.zzz.fill", text: Text(model.summary))
            }

            Section {
                // First, on every Mac: when it sleeps (owner, Mac mini 2026-12-09).
                if Edition.current == .full { inactiveRow }
                if Mac.hasLid {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Picker("When I close the lid", selection: Binding(
                                get: { settings.enabled },
                                set: { model.setEnabled($0) }
                            )) {
                                lidActionOptions()
                            }
                            HelpButton("Why Sleep Steward?", isPresented: $model.showLidHelp) { LidHelpView() }
                        }
                        Footnote(settings.enabled
                                 ? "Like a MacBook with nothing connected: close the lid and it sleeps."
                                 : "Sleep Steward does nothing when you close the lid.")
                    }
                    .disabled(!model.serviceRunning)
                }
                if Edition.current.hasBackgroundService {
                    VStack(alignment: .leading, spacing: 4) {
                        Picker(hibernateTitle, selection: Binding(
                            get: { model.delayMinutes },
                            set: { model.setDelay(minutes: $0) }
                        )) {
                            delayOptions(current: model.delayMinutes)
                        }
                        if Mac.hasLid {
                            Footnote("After this time asleep, your Mac saves its memory to disk and stops using the battery completely (hibernation).")
                        } else {
                            Footnote("After this time asleep, your \(Mac.name) saves its memory to disk and turns itself off (hibernation). Waking it up then takes a little longer.")
                        }
                    }
                    // A desktop Mac has no lid switch: the delay alone decides.
                    .disabled(!model.serviceRunning || (Mac.hasLid && !settings.enabled))
                }
                if Edition.current == .full, !Mac.hasLid {
                    ToggleRow(title: "Lock the screen when your Mac sleeps",
                              note: "Your \(Mac.name) asks you to identify yourself when it wakes. The lock screen first shows for a second before it sleeps.",
                              isOn: warnsAboutKeychain($lockBeforeSleep))
                }
            }

            if Mac.hasLid { BatterySection(model: model) }

            Section {
                Toggle(isOn: $showMenuBarIcon) {
                    RecommendedTitle(title: "Show in the menu bar")
                }
                .toggleStyle(.switch)
                Picker("Menu bar icon", selection: $menuBarIconStyle) {
                    ForEach(MenuBarIconStyle.allCases) { style in
                        // The closed menu sets the icon against its name: a transparent margin keeps
                        // them apart (an image inside a Text did not show in the menu, 2026-12-09).
                        Label {
                            Text(style.title)
                        } icon: {
                            Image(nsImage: style.image(active: true).withTrailingMargin(4))
                        }
                        .tag(style)
                    }
                }
                .disabled(!showMenuBarIcon)
                Toggle("Show the time left of Stay Awake", isOn: $showTimeLeft)
                    .toggleStyle(.switch)
                    .disabled(!showMenuBarIcon)
                Toggle("Animate the icon while staying awake", isOn: $animateBadge)
                    .toggleStyle(.switch)
                    .disabled(!showMenuBarIcon)
            } header: {
                Text("Menu bar")
            } footer: {
                if !showMenuBarIcon {
                    Footnote("To change these settings later, open Sleep Steward again from the Applications folder.")
                }
            }
        }
    }
}

/// Top of a tab: an icon and a sentence in a larger font (General's live summary, Rules).
struct TabHeader: View {
    let symbol: String
    let text: Text

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            text
                .font(.title3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }
}

/// App: how Sleep Steward itself starts and runs (login, language, shortcuts), updates and the
/// background service, with the donation link.
struct AppTab: View {
    @ObservedObject var model: AppModel
    @AppStorage(DefaultsKey.keyboardShortcuts) private var keyboardShortcuts = true

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                )) {
                    RecommendedTitle(title: "Open at login")
                }
                .toggleStyle(.switch)
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Language", selection: Binding(
                        get: { model.appLanguage ?? "" },
                        set: { model.setAppLanguage($0.isEmpty ? nil : $0) }
                    )) {
                        Text("System Language").tag("")
                        Divider()
                        ForEach(AppLanguage.choices, id: \.code) { language in
                            Text(verbatim: language.name).tag(language.code)
                        }
                    }
                    if model.appLanguage != model.launchLanguage {
                        HStack {
                            Footnote("Sleep Steward uses this language after a restart.")
                            Spacer()
                            if Edition.current.hasBackgroundService {
                                Button("Restart Sleep Steward") { AppLanguage.restart() }
                            }
                        }
                    }
                }
                ToggleRow(title: "Keyboard shortcuts",
                          note: Edition.current.hasBackgroundService
                              ? "⌃⌘S: Sleep Now. ⇧⌃⌘S: Hibernate Now. In every app."
                              : "⌃⌘S: Sleep Now. In every app.",
                          isOn: $keyboardShortcuts)
            } header: {
                Text("App")
            }

            UpdatesSettingsView(updater: .shared)

            if Edition.current == .full { SuggestionSection() }

            if Edition.current.hasBackgroundService {
                ServiceSection(model: model)
            }
        }
    }
}

/// Separate settings on battery (spec B4); the ones above then apply on power adapter.
private struct BatterySection: View {
    @ObservedObject var model: AppModel

    private var settings: SleepStewardSettings { model.settings }

    var body: some View {
        Section {
            ToggleRow(title: "Different settings on battery",
                      note: Edition.current.hasBackgroundService
                          ? "Choose another lid action and hibernation delay when unplugged."
                          : "Choose another lid action when unplugged.",
                      isOn: setting(model, \.separateBatterySettings))
            if settings.separateBatterySettings {
                Picker("On battery, when I close the lid", selection: setting(model, \.battery.enabled)) {
                    lidActionOptions()
                }
                if Edition.current.hasBackgroundService {
                    Picker("Hibernate on battery", selection: setting(model, \.battery.hibernateDelayMinutes)) {
                        delayOptions(current: settings.battery.hibernateDelayMinutes)
                    }
                    .disabled(!settings.battery.enabled)
                }
            }
        } header: {
            Text("On battery")
        }
        .disabled(!model.serviceRunning || !settings.enabled)
    }
}

/// Ideas for new features (full edition), laid out like Diagnostics' "Report a problem": they are
/// voted on in GitHub Discussions (owner, 2026-12-09).
private struct SuggestionSection: View {
    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Suggest an improvement")
                    .accessibilityAddTraits(.isHeader)
                Footnote("Ideas are voted on in GitHub Discussions: vote for the ones you want, or propose your own. You can also send yours by email.")
                Footnote("GitHub needs an account, and its discussions are public.")
                HStack {
                    Button("Suggest on GitHub…") { NSWorkspace.shared.open(Links.featureVote) }
                    Button("Suggest by Email…") {
                        // The subject stays in English, like problem reports.
                        var mail = URLComponents()
                        mail.scheme = "mailto"
                        mail.path = Links.reportEmail
                        mail.queryItems = [URLQueryItem(name: "subject", value: "Sleep Steward: an idea")]
                        if let url = mail.url { NSWorkspace.shared.open(url) }
                    }
                }
            }
        }
    }
}

/// Uninstall and the donation link (full edition). The service's state and the help to allow it are
/// in Diagnostics, whose tab carries a badge (owner, 2026-12-09).
private struct ServiceSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Section {
            HStack(spacing: 16) {
                Text("Removes Sleep Steward and everything it added to your Mac, and restores the default sleep settings. Moving the app to the Trash alone leaves its background service behind.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Uninstall…", role: .destructive) { model.confirmUninstall = true }
            }
        } footer: {
            if Edition.current == .full {
                DonationLink(text: "Sleep Steward is free. You can help pay for the Apple developer and AI accounts, and thank me for the time spent building it.")
                    .padding(.top, 4)
            }
        }
    }
}

/// Discreet "Buy me a coffee" link (full edition only, spec J6): never a pop-up or a reminder.
struct DonationLink: View {
    let text: LocalizedStringKey

    var body: some View {
        #if !APPSTORE
        VStack(spacing: 4) {
            Text(text)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // The "a gift, with nothing in return" line was removed at the user's request
            // (2026-11-29); the terms stay in the README and on the website.
            Link("Buy me a coffee", destination: Links.donation)
        }
        .font(.footnote)
        .frame(maxWidth: .infinity)
        #endif
    }
}

/// The options of a lid action picker: sleep (`true`) or let macOS decide (`false`).
@ViewBuilder func lidActionOptions() -> some View {
    Text("Sleep, even with a screen plugged in").tag(true)
    Text("Do what macOS does").tag(false)
}

/// The options of a hibernation delay picker (`delayChoices`).
@MainActor @ViewBuilder func delayOptions(current: Int) -> some View {
    ForEach(delayChoices(current: current), id: \.self) { minutes in
        Text(AppModel.delayTitle(minutes)).tag(minutes)
    }
}

/// Hibernation delays offered, plus the current value if it was set some other way; "Never" last.
func delayChoices(current: Int) -> [Int] {
    // A desktop Mac hibernates at once with `hibernatemode 25`, its own setting: not offered.
    var choices = SleepStewardSettings.delayChoices.filter { Mac.hasLid || $0 != 0 }
    if !choices.contains(current) {
        choices.insert(current, at: choices.firstIndex { $0 > current } ?? choices.count - 1)
    }
    return choices
}

/// Secondary text under a setting, wrapping and leading-aligned (grouped form footers are
/// trailing-aligned by default).
struct Footnote: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Read the health facts (`AppModel.readHealthFacts`) when shown, when the service state
    /// changes, and when the app becomes active again (back from System Settings or Terminal).
    func readsHealthFacts(_ model: AppModel) -> some View {
        task { await model.readHealthFacts() }
            .onChange(of: model.serviceState) { Task { await model.readHealthFacts() } }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await model.readHealthFacts() }
            }
    }
}

/// Say something to VoiceOver about a change it does not describe by itself.
@MainActor
enum VoiceOver {
    static func say(_ text: String) {
        // A moment later, or what VoiceOver says about the key or the control cuts it off.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let window = NSApp.keyWindow else { return }
            NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
                .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
        }
    }
}

/// ⓘ button that opens a help popover; its title is the tooltip and the VoiceOver label.
struct HelpButton<Content: View>: View {
    let title: LocalizedStringKey
    @Binding var isPresented: Bool
    /// An orange warning sign instead of ⓘ: something may need doing.
    let warning: Bool
    @ViewBuilder let content: () -> Content

    init(_ title: LocalizedStringKey, isPresented: Binding<Bool>, warning: Bool = false,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.warning = warning
        _isPresented = isPresented
        self.content = content
    }

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: warning ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundStyle(warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
        }
        .buttonStyle(.borderless)
        .help(title)
        .accessibilityLabel(title)
        .popover(isPresented: $isPresented, arrowEdge: .bottom, content: content)
    }
}

/// Help popover next to "Sleep when the lid closes".
/// The first paragraph is the lid explanation of docs/brand.md (section 9).
struct LidHelpView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Why Sleep Steward?")
                .font(.headline)
            Text("When a MacBook is connected to power and to an external display, macOS keeps it awake after the lid closes (clamshell mode). System Settings has no option to turn this off.")
            Text("Sleep Steward can put the Mac to sleep as soon as the lid closes, as when nothing is connected. Open the lid or press a key to wake it.")
            if Edition.current.hasBackgroundService {
                Text("After the delay you choose, the Mac can hibernate: the content of its memory is saved to disk and it stops drawing power, which spares the battery. Waking up then takes a few seconds longer.")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 320, alignment: .leading)
        .padding(16)
    }
}
