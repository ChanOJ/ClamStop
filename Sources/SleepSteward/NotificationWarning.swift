import AppKit
import SleepStewardAppCore
import SwiftUI

/// Next to a setting that works through notifications, while macOS has them off for Sleep Steward: an
/// orange sign whose popover says what is lost.
struct NotificationWarning: View {
    @ObservedObject var model: AppModel
    /// Which setting's popover is open (`AppModel.notificationHelp`).
    let id: String
    let message: LocalizedStringKey

    var body: some View {
        // `SettingsRootView` reads the access: an empty view runs no task of its own.
        if model.notificationAccess == .denied {
            HelpButton("Notifications are turned off", isPresented: Binding(
                get: { model.notificationHelp == id },
                set: { model.notificationHelp = $0 ? id : nil }
            ), warning: true) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notifications are turned off").font(.headline)
                    Text(message).fixedSize(horizontal: false, vertical: true)
                    Button("Open Notification Settings…") { model.openNotificationSettings() }
                }
                .frame(width: 260, alignment: .leading)
                .padding(14)
            }
        }
    }
}
