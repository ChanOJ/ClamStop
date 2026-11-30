import AppKit
import ClamStopShared

/// Entry point. `ClamStop --agent-hook <agent> [event]` is the command written into the AI
/// agents' hook settings: it forwards the hook event to the daemon and exits, without starting
/// the app.
@main
enum Main {
    static func main() {
        let args = CommandLine.arguments
        #if !APPSTORE
        if let i = args.firstIndex(of: "--agent-hook") {
            let agent = i + 1 < args.count ? AgentKind(rawValue: args[i + 1]) : nil
            AgentHook.run(agent: agent ?? .claude, event: i + 2 < args.count ? args[i + 2] : nil)
            exit(0)  // never fail or block the agent
        }
        #endif
        guard isDevelopmentRun else {
            ClamStopApp.main()
            return
        }
        // Previews and exports share the installed app's preferences: no menu bar item at all.
        // One would be saved as hidden there, and the running app's icon would disappear
        // (seen 2026-11-27).
        MainActor.assumeIsolated {
            let delegate = AppDelegate()
            NSApplication.shared.setActivationPolicy(.accessory)
            NSApplication.shared.delegate = delegate
            withExtendedLifetime(delegate) { NSApplication.shared.run() }
        }
    }

    /// A run for previews or images: no menu bar item, and nothing ever shows on screen or
    /// takes the focus (the user works on this Mac meanwhile).
    static let isDevelopmentRun = CommandLine.arguments.contains(where: developmentRunFlags.contains)

    /// Development aids that render windows or write images (see `AppDelegate`).
    private static let developmentRunFlags: Set<String> = [
        "--preview-settings", "--preview-approval", "--snapshot", "--export-icons",
        "--export-illustration", "--export-diagnostics", "--export-menu-header", "--dump-menu",
    ]
}
