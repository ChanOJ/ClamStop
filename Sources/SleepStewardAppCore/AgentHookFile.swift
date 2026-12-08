import SleepStewardShared
import Foundation

/// An agent's settings file on disk (its content is `AgentHookSettings`, or `AgentHookBlock` for
/// TOML). Writes through
/// symbolic links (settings kept in a dotfiles folder), never overwrites a file it cannot read,
/// and keeps a backup next to it only while the hook is installed.
public enum AgentHookFile {
    public static let backupExtension = "sleepsteward-backup"

    /// nil when missing or not a JSON object.
    public static func read(_ file: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Whether the file holds the hook of this copy of the app (`executable`).
    public static func state(_ target: AgentHookTarget, at file: URL,
                             executable: String) -> AgentHookSettings.State {
        if target.layout == .toml {
            guard let text = readText(file) else { return .notInstalled }
            return AgentHookBlock.state(of: text, block: target.block(executable: executable))
        }
        guard let settings = read(file) else { return .notInstalled }
        return AgentHookSettings.state(of: settings, layout: target.layout, events: target.events) {
            target.command(executable: executable, event: $0)
        }
    }

    /// nil when missing or not UTF-8 text.
    static func readText(_ file: URL) -> String? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func install(_ target: AgentHookTarget, at file: URL, executable: String) throws {
        let real = resolved(file)
        let exists = FileManager.default.fileExists(atPath: real.path)
        if target.layout == .toml {
            let text = readText(real)
            if exists, text == nil { throw unreadable(file) }
            let merged: String
            do {
                merged = try AgentHookBlock.merging(into: text ?? "", block: target.block(executable: executable))
            } catch {
                throw unreadable(file)
            }
            if exists { try backUp(real, to: backup(of: file)) }
            try write(Data(merged.utf8), to: real)
            return
        }
        let settings = read(real)
        if exists, settings == nil { throw unreadable(file) }
        if exists { try backUp(real, to: backup(of: file)) }
        try write(AgentHookSettings.merging(into: settings ?? [:], layout: target.layout, events: target.events,
                                                  matches: target.matches) {
            target.command(executable: executable, event: $0)
        }, to: real)
    }

    /// An unreadable file is left as it is, with its backup.
    public static func uninstall(_ target: AgentHookTarget, at file: URL) throws {
        let real = resolved(file)
        if target.layout == .toml {
            // Markers that no longer pair up: left as it is, like an unreadable file.
            guard let text = readText(real), let cleaned = try? AgentHookBlock.removing(from: text) else { return }
            if text.contains(AgentHookBlock.start), cleaned != text {
                if cleaned.isEmpty {
                    try FileManager.default.removeItem(at: file)
                } else {
                    try write(Data(cleaned.utf8), to: real)
                }
            }
            try removeBackup(of: file)
            return
        }
        guard let settings = read(real) else { return }
        let cleaned = AgentHookSettings.removing(from: settings, layout: target.layout)
        if !NSDictionary(dictionary: cleaned).isEqual(to: settings) {
            if target.layout == .ownFile || target.layout == .list, AgentHookSettings.isEmpty(cleaned) {
                try FileManager.default.removeItem(at: file)
            } else {
                try write(cleaned, to: real)
            }
        }
        try removeBackup(of: file)
    }

    /// The copy of the settings (they can hold keys) does not outlive the hook.
    private static func removeBackup(of file: URL) throws {
        let copy = backup(of: file)
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
    }

    private static func unreadable(_ file: URL) -> CocoaError {
        CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: file.path])
    }

    static func backup(of file: URL) -> URL {
        file.appendingPathExtension(backupExtension)
    }

    /// The file a path leads to, following symbolic links (also one to a file not there yet).
    static func resolved(_ file: URL) -> URL {
        if let real = realpath(file.path, nil) {
            defer { free(real) }
            return URL(fileURLWithPath: String(cString: real))
        }
        guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: file.path) else {
            return file
        }
        return URL(fileURLWithPath: destination, relativeTo: file.deletingLastPathComponent()).absoluteURL
    }

    private static func backUp(_ file: URL, to copy: URL) throws {
        let fm = FileManager.default
        try? fm.removeItem(at: copy)
        try fm.copyItem(at: file, to: copy)
    }

    private static func write(_ settings: [String: Any], to file: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: settings,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try write(data + Data("\n".utf8), to: file)
    }

    private static func write(_ data: Data, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}
