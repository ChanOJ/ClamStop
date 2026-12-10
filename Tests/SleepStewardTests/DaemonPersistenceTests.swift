import Foundation
import Testing
@testable import SleepStewardDaemon
@testable import SleepStewardShared

/// The daemon's files (`FileStore`): a damaged file never stops the daemon, and only root reads them.
@Suite struct DaemonPersistenceTests {
    private let fm = FileManager.default

    private func store() throws -> (FileStore, URL) {
        let folder = try temporaryFolder().appendingPathComponent("SleepSteward", isDirectory: true)
        return (FileStore(directory: folder), folder)
    }

    private func mode(_ url: URL) throws -> Int {
        try #require(fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
    }

    @Test func corruptFilesReadAsDefaults() throws {
        let (store, folder) = try store()
        defer { try? fm.removeItem(at: folder.deletingLastPathComponent()) }
        for name in ["state.json", "settings.json", "sleep-log.json", "journal-state.json"] {
            try Data("{ not json".utf8).write(to: folder.appendingPathComponent(name))
        }
        #expect(store.load() == PersistedState())
        #expect(store.loadSettings() == SleepStewardSettings())
        #expect(store.loadSleepLog().isEmpty)
        #expect(store.loadJournalState() == JournalState())
    }

    @Test func aFileOfAnotherShapeReadsAsDefaults() throws {
        let (store, folder) = try store()
        defer { try? fm.removeItem(at: folder.deletingLastPathComponent()) }
        try Data(#"["a", 1]"#.utf8).write(to: folder.appendingPathComponent("settings.json"))
        try Data(#"{"events": 3}"#.utf8).write(to: folder.appendingPathComponent("sleep-log.json"))
        #expect(store.loadSettings() == SleepStewardSettings())
        #expect(store.loadSleepLog().isEmpty)
    }

    @Test func aSaveReplacesACorruptFile() throws {
        let (store, folder) = try store()
        defer { try? fm.removeItem(at: folder.deletingLastPathComponent()) }
        try Data("{ not json".utf8).write(to: folder.appendingPathComponent("settings.json"))
        var settings = SleepStewardSettings()
        settings.hibernateDelayMinutes = SleepStewardSettings.clampDelay(settings.hibernateDelayMinutes + 30)
        store.saveSettings(settings)
        #expect(store.loadSettings() == settings)
        #expect(FileStore(directory: folder).loadSettings() == settings)
    }

    @Test func onlyRootReadsTheFiles() throws {
        let (store, folder) = try store()
        defer { try? fm.removeItem(at: folder.deletingLastPathComponent()) }
        store.saveSettings(SleepStewardSettings())
        #expect(try mode(folder) & 0o777 == 0o700)
        #expect(try mode(folder.appendingPathComponent("settings.json")) & 0o777 == 0o600)
        // Versions up to 1.0.0 left them readable by every account: tightened at start.
        chmod(folder.path, 0o755)
        chmod(folder.appendingPathComponent("settings.json").path, 0o644)
        _ = FileStore(directory: folder)
        #expect(try mode(folder) & 0o777 == 0o700)
        #expect(try mode(folder.appendingPathComponent("settings.json")) & 0o777 == 0o600)
    }

    @Test func nothingIsWrittenAfterRemoveAll() throws {
        let (store, folder) = try store()
        defer { try? fm.removeItem(at: folder.deletingLastPathComponent()) }
        store.saveSettings(SleepStewardSettings())
        store.removeAll()
        #expect(!fm.fileExists(atPath: folder.path))
        store.saveSettings(SleepStewardSettings())
        store.saveSleepLog([])
        store.save(PersistedState())
        #expect(!fm.fileExists(atPath: folder.path))
    }
}
