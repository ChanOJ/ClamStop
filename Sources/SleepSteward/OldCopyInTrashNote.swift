import SwiftUI

/// While the service does not run and an older copy of Sleep Steward is in the Trash: macOS keeps
/// the background item of that copy and refuses the new service until the Trash is emptied
/// (Mac mini, 2026-12-09). It then starts by itself within a minute.
struct OldCopyInTrashNote: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.oldCopyInTrash, !model.serviceRunning {
            Label("An older copy of Sleep Steward is in the Trash and can stop macOS from starting the background service. Empty the Trash: the service then starts within a minute.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.callout)
                .symbolRenderingMode(.multicolor)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
