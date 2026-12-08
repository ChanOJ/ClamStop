import Foundation

/// ClamStop 1.x, Sleep Steward's former name. Sleep Steward is a separate app, not its update
/// (other bundle id, root daemon and preferences): with both installed, two daemons act on every
/// sleep and lid close. Sleep Steward tells the person to uninstall ClamStop (health check and an
/// alert at launch). Not the Mac App Store edition (`io.github.chanoj.clamstop.appstore`).
public enum FormerApp {
    public static let bundleID = "io.github.chanoj.clamstop"

    /// The installed copy among the apps LaunchServices knows with that bundle id: only one in an
    /// Applications folder counts, not one in the Trash, a download or a build folder.
    public static func installedCopy(among urls: [URL], home: String) -> URL? {
        urls.first { url in
            let path = url.standardizedFileURL.path
            return path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/")
        }
    }
}
