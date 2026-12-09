import SwiftUI

/// While the service does not run and an older copy of Sleep Steward is in the Trash: macOS keeps
/// the background item of that copy and refuses the new service until the copy leaves the Trash
/// (Mac mini, 2026-12-09). It then starts by itself within a minute.
struct OldCopyInTrashNote: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.oldCopyInTrash, !model.serviceRunning {
            VStack(alignment: .leading, spacing: 10) {
                Label("An older copy of Sleep Steward is in the Trash and can stop macOS from starting the background service. In the Trash, Control-click or right-click SleepSteward.app, then choose \"Delete Immediately\".",
                      systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Show in Trash") { model.showOldCopiesInTrash() }
            }
        }
    }
}
