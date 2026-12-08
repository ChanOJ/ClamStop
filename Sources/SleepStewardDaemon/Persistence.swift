import Foundation
import SleepStewardShared

/// JSON files in a root-owned folder: settings and the state needed to clean up after a restart.
/// Only root reads them: the journal tells when the Mac was used, the settings name the watched
/// apps, and other accounts on the Mac have no business there.
final class FileStore: StateStore {
    static let defaultDirectory = URL(fileURLWithPath: "/Library/Application Support/SleepSteward", isDirectory: true)

    let directory: URL
    /// Set after `removeAll()`: no more writes, so uninstall leaves nothing behind. Except a
    /// state with something left to restore, should the daemon not be removed after all.
    private var removed = false
    private var stateURL: URL { directory.appendingPathComponent("state.json") }
    private var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    private var sleepLogURL: URL { directory.appendingPathComponent("sleep-log.json") }
    private var journalStateURL: URL { directory.appendingPathComponent("journal-state.json") }

    init(directory: URL = FileStore.defaultDirectory) {
        self.directory = directory
        makeDirectory()
        // Versions up to 1.0.0 left the folder and its files readable by every account.
        chmod(directory.path, Self.directoryMode)
        for url in [stateURL, settingsURL, sleepLogURL] { chmod(url.path, Self.fileMode) }
    }

    private static let directoryMode: mode_t = 0o700
    private static let fileMode: mode_t = 0o600

    private func makeDirectory() {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: Self.directoryMode])
    }

    func load() -> PersistedState {
        read(PersistedState.self, from: stateURL) ?? PersistedState()
    }

    func save(_ state: PersistedState) {
        if state != PersistedState() { removed = false }
        write(state, to: stateURL)
    }

    func loadSettings() -> SleepStewardSettings {
        read(SleepStewardSettings.self, from: settingsURL) ?? SleepStewardSettings()
    }

    func saveSettings(_ settings: SleepStewardSettings) {
        write(settings, to: settingsURL)
    }

    func loadSleepLog() -> [SleepEvent] {
        read([SleepEvent].self, from: sleepLogURL) ?? []
    }

    func saveSleepLog(_ events: [SleepEvent]) {
        write(events, to: sleepLogURL)
    }

    func loadJournalState() -> JournalState {
        read(JournalState.self, from: journalStateURL) ?? JournalState()
    }

    func saveJournalState(_ state: JournalState) {
        write(state, to: journalStateURL)
    }

    /// Uninstall: forget everything.
    func removeAll() {
        removed = true
        try? FileManager.default.removeItem(at: directory)
    }

    private func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = SavedDates.decoding
            return try decoder.decode(type, from: data)
        } catch {
            Log.error("cannot decode \(url.path): \(error)")
            return nil
        }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        guard !removed else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = SavedDates.encoding
            makeDirectory()
            try encoder.encode(value).write(to: url, options: .atomic)
            chmod(url.path, Self.fileMode)
        } catch {
            Log.error("cannot write \(url.path): \(error)")
        }
    }
}
