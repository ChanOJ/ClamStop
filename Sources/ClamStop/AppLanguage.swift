import AppKit

/// The app's own language, like the per-app choice in System Settings > General >
/// Language & Region > Applications: `AppleLanguages` in the app's own defaults domain.
/// macOS reads it at launch, so a change takes effect after a restart.
enum AppLanguage {
    static let key = "AppleLanguages"

    /// The app's languages, each named in its own language (as macOS lists them).
    static let choices: [(code: String, name: String)] = [
        ("en", "English"), ("de", "Deutsch"), ("es", "Español"),
        ("fr", "Français"), ("ja", "日本語"), ("zh-Hans", "简体中文"),
    ]

    /// The language chosen in Sleep Steward, nil for the system language. Read from the app's own
    /// domain only: `UserDefaults.standard` would also return the global list.
    static var chosen: String? {
        guard let domain = Bundle.main.bundleIdentifier,
              let list = UserDefaults.standard.persistentDomain(forName: domain)?[key] as? [String]
        else { return nil }
        return list.first.flatMap { code in choices.first { $0.code == code }?.code }
    }

    static func choose(_ code: String?) {
        if let code {
            UserDefaults.standard.set([code], forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// Quit and open the app again, on the Settings window. A helper shell waits for this
    /// process to end, so the new one never runs beside it (hot keys, daemon connection).
    static func restart() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done; "
                             + "/usr/bin/open \"$0\" --args --open-settings", Bundle.main.bundlePath]
        guard (try? process.run()) != nil else { return }
        NSApp.terminate(nil)
    }
}
