import SwiftUI
import ClamStopShared

/// Menu bar menu (spec section 5 "Menu bar menu").
struct MenuContent: View {
    @ObservedObject var model: AppModel
    let openSettings: () -> Void
    let openUntil: () -> Void
    @AppStorage(DefaultsKey.keyboardShortcuts) private var keyboardShortcuts = true

    var body: some View {
        // Header: a normal item with the reasons as its smaller, grey subtitle. While ClamStop holds
        // sleep off: "Sleep prevented for 12 min", then the session, the agents or apps and the
        // lid line (left out when they override it); otherwise the lid line and hibernation.
        if let title = model.sleepPreventedTitle {
            Button { model.onShowAwake() } label: {
                Text(title)
                Text(reasons([model.sessionLine, model.awakeLine,
                              model.lidLineOverridden ? nil : model.statusLine, model.menuDetail]))
            }
        } else {
            Button { openSettings() } label: {
                Text(model.statusLine)
                if let detail = model.menuDetail { Text(detail) }
            }
        }
        Divider()
        // Always available, so a running session can be changed in two clicks.
        // A disabled Menu still opens in a MenuBarExtra (seen on macOS 27.2): hide it instead.
        if model.serviceRunning {
            Menu {
                Button("Until I Turn It Off") { model.startSession(minutes: nil) }
                Divider()
                ForEach(AppModel.sessionDurations, id: \.self) { minutes in
                    Button(AppModel.durationTitle(minutes)) { model.startSession(minutes: minutes) }
                }
                Divider()
                Button("Until…") { openUntil() }
            } label: {
                Label("Stay Awake", systemImage: "cup.and.saucer")
            }
        }
        if model.sessionLine != nil {
            Button { model.stopSession() } label: { Label("Turn Off Stay Awake", systemImage: "cup.and.saucer.fill") }
        }
        if model.sessionLine != nil, model.status?.session?.until != nil {
            Button { model.extendSession() } label: { Label("Add 30 Minutes", systemImage: "plus.circle") }
        }
        Button { model.sleepNow() } label: { Label("Sleep Now", systemImage: "moon") }
            .disabled(!model.serviceRunning)
            .keyboardShortcut(keyboardShortcuts ? KeyboardShortcut("s", modifiers: [.control, .command]) : nil)
        if Edition.current.hasBackgroundService {
            Button { model.hibernateNow() } label: { Label("Hibernate Now", systemImage: "snowflake") }
                .disabled(!model.serviceRunning)
                .keyboardShortcut(keyboardShortcuts ? KeyboardShortcut("s", modifiers: [.shift, .control, .command]) : nil)
        }
        if Edition.current == .full {
            Divider()
            Button { NSWorkspace.shared.open(Links.donation) } label: { Label("Donate…", systemImage: "heart") }
        }
        Divider()
        Button { openSettings() } label: { Label("Settings…", systemImage: "gearshape") }
            .keyboardShortcut(",")
        CheckForUpdatesMenuItem(updater: .shared)
        Button { model.quit() } label: { Label("Quit ClamStop", systemImage: "door.left.hand.open") }
            .keyboardShortcut("q")
    }

    private func reasons(_ lines: [String?]) -> String {
        lines.compactMap { $0 }.joined(separator: "\n")
    }
}
