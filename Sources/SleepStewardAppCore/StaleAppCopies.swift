import Foundation

/// Copies of Sleep Steward that LaunchServices still knows but that are not installed: in the
/// Trash, on a disk image that was ejected, or deleted.
///
/// On the Mac mini (2026-12-09) launchd refused the daemon after each approval (Launch Constraint
/// Violation, then "Unable to get updated LWCR", exit 78): macOS's background item still belonged
/// to an older copy in the Trash, and was rebuilt only once the Trash was emptied. A copy in the
/// Trash is therefore shown to the person (empty the Trash); the others are forgotten
/// (`lsregister -u`) before the service is registered.
public enum StaleAppCopies {
    /// Paths of the bundles with `bundleID` in the output of `lsregister -dump`, other than
    /// `current`, that are in a Trash, under /Volumes, or gone.
    public static func paths(inDump dump: String, bundleID: String, current: String,
                             exists: (String) -> Bool) -> [String] {
        var found: [String] = []
        var path: String?
        for line in dump.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("----") {
                path = nil
            } else if line.hasPrefix("path:") {
                path = value(of: line)
            } else if line.hasPrefix("identifier:"), let bundlePath = path, value(of: line) == bundleID {
                path = nil
                if isStale(bundlePath, current: current, exists: exists), !found.contains(bundlePath) {
                    found.append(bundlePath)
                }
            }
        }
        return found
    }

    public static func isInTrash(_ path: String) -> Bool { path.contains("/.Trash/") }

    static func isStale(_ path: String, current: String, exists: (String) -> Bool) -> Bool {
        guard path.hasSuffix(".app"), standardized(path) != standardized(current) else { return false }
        return path.contains("/.Trash/") || path.hasPrefix("/Volumes/") || !exists(path)
    }

    /// "path:     /Applications/A.app (0x6c14)" → "/Applications/A.app".
    private static func value(of line: Substring) -> String {
        var text = line.drop { $0 != ":" }.dropFirst().trimmingCharacters(in: .whitespaces)
        if text.hasSuffix(")"), let open = text.range(of: " (0x", options: .backwards) {
            text = String(text[..<open.lowerBound])
        }
        return text
    }

    private static func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
    }
}
