import Foundation

/// Sleep Steward's hooks in a TOML file (Mistral Vibe's `hooks.toml`). Without a TOML parser, Sleep Steward
/// owns one block of `[[hooks]]` tables between two comments, appended to the file and removed as
/// a whole; every other line stays as it is. Pure functions, tested.
public enum AgentHookBlock {
    static let start = "# >>> Sleep Steward hooks (managed by Sleep Steward, do not edit) >>>"
    static let end = "# <<< Sleep Steward hooks <<<"
    private static let timeoutSeconds = 5

    /// The file cannot be changed safely: it is left as it is.
    public struct Unsafe: Error {}

    /// - Parameter matches: for an event, what its hook is limited to (Vibe's `match`).
    public static func block(events: [String], matches: [String: String] = [:],
                             command: (String) -> String) -> String {
        let tables = events.map { event in
            var lines = ["[[hooks]]", "name = \(quoted("sleepsteward-" + event))", "type = \(quoted(event))"]
            if let match = matches[event] { lines.append("match = \(quoted(match))") }
            lines += ["command = \(quoted(command(event)))", "timeout = \(timeoutSeconds)"]
            return lines.joined(separator: "\n")
        }
        return ([start, tables.joined(separator: "\n\n"), end]).joined(separator: "\n") + "\n"
    }

    /// `text` with `block` at its end, in place of any earlier one.
    public static func merging(into text: String, block: String) throws -> String {
        var rest = try removing(from: text)
        // `[[hooks]]` cannot follow `hooks = …` or a `[hooks]` table. Hooks of Sleep Steward's outside
        // the block (comments removed by hand) would be duplicated.
        let taken = rest.range(of: #"(?m)^[ \t]*(hooks[ \t]*=|\[[ \t]*hooks[ \t]*[\].])"#,
                               options: .regularExpression) != nil
        if taken || containsOurs(rest) { throw Unsafe() }
        if rest.isEmpty { return block }
        if !rest.hasSuffix("\n") { rest += "\n" }
        return rest + "\n" + block
    }

    /// `text` without Sleep Steward's block and the blank line added before it.
    public static func removing(from text: String) throws -> String {
        var lines = text.components(separatedBy: "\n")
        while let first = lines.firstIndex(where: { isMarker($0, start) }) {
            guard let last = lines[first...].firstIndex(where: { isMarker($0, end) }) else { throw Unsafe() }
            let blank = first > 0 && lines[first - 1].allSatisfy(\.isWhitespace)
            lines.removeSubrange((blank ? first - 1 : first)...last)
        }
        if lines.contains(where: { isMarker($0, end) }) { throw Unsafe() }
        let result = lines.joined(separator: "\n")
        return result.allSatisfy(\.isWhitespace) ? "" : result.hasSuffix("\n") ? result : result + "\n"
    }

    public static func state(of text: String, block: String) -> AgentHookSettings.State {
        if text.contains(block) { return .installed }
        return containsOurs(text) ? .outdated : .notInstalled
    }

    private static func containsOurs(_ text: String) -> Bool {
        text.components(separatedBy: "\n").contains { AgentHookSettings.isOurs($0) }
    }

    private static func isMarker(_ line: String, _ marker: String) -> Bool {
        line.trimmingCharacters(in: .whitespacesAndNewlines) == marker
    }

    /// A TOML basic string.
    static func quoted(_ value: String) -> String {
        let escaped = value.unicodeScalars.reduce(into: "") { result, scalar in
            switch scalar {
            case "\\", "\"": result += "\\" + String(scalar)
            case _ where scalar.value < 0x20 || scalar.value == 0x7F:
                result += String(format: "\\u%04X", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return "\"\(escaped)\""
    }
}
