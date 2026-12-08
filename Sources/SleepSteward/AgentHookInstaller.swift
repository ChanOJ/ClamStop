import Foundation
import SleepStewardAppCore
import SleepStewardShared

/// Adds Sleep Steward's hook to the AI agents' settings, and removes it. Approach adapted from
/// clamshut (https://github.com/IshaanChamoli/clamshut, MIT, see THIRD_PARTY_NOTICES.md): merge,
/// never replace; keep a backup; idempotent; absolute paths; other hooks are left untouched.
/// Which files and events: `AgentHookTarget.all`; the file handling: `AgentHookFile`.
enum AgentHookInstaller {
    typealias State = AgentHookSettings.State

    private static var executable: String { Bundle.main.executablePath ?? "" }

    private static func url(_ path: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(path)
    }

    // MARK: Files

    static func state(_ target: AgentHookTarget) -> State {
        guard target.isFound(exists: { FileManager.default.fileExists(atPath: url($0).path) }) else { return .notFound }
        return AgentHookFile.state(target, at: url(target.file), executable: executable)
    }

    static func install(_ target: AgentHookTarget) throws {
        try AgentHookFile.install(target, at: url(target.file), executable: executable)
    }

    static func uninstall(_ target: AgentHookTarget) throws {
        try AgentHookFile.uninstall(target, at: url(target.file))
    }

    // MARK: Around a removal of the app (`AgentHookSuspension`)

    /// False when a settings file could not be changed (named on standard error).
    static func suspend() -> Bool {
        let failed = AgentHookSuspension.suspend(home: FileManager.default.homeDirectoryForCurrentUser,
                                                 executable: executable, defaults: .standard)
        // The process ends at once: have the list written before that.
        UserDefaults.standard.synchronize()
        for file in failed {
            FileHandle.standardError.write(Data("Sleep Steward could not remove its hook from ~/\(file)\n".utf8))
        }
        return failed.isEmpty
    }

    static func restoreSuspended() -> Set<AgentKind> {
        AgentHookSuspension.restore(home: FileManager.default.homeDirectoryForCurrentUser,
                                    executable: executable, defaults: .standard)
    }
}
