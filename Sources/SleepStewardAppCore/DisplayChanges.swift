import SleepStewardShared
import Foundation

/// External screens connected or disconnected between two lists of names, for the journal.
public enum DisplayChanges {
    public static func events(from old: [String], to new: [String]) -> [AppJournalEvent] {
        var remaining = old
        var connected: [String] = []
        for name in new {
            if let index = remaining.firstIndex(of: name) {
                remaining.remove(at: index)
            } else {
                connected.append(name)
            }
        }
        return remaining.map { AppJournalEvent(kind: .displayDisconnected, names: [$0]) }
            + connected.map { AppJournalEvent(kind: .displayConnected, names: [$0]) }
    }
}
