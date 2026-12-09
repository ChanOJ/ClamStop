import AppKit
import SleepStewardShared

/// Entry point. `SleepSteward --agent-hook <agent> [event]` is the command written into the AI
/// agents' hook settings: it forwards the hook event to the daemon and exits, without starting
/// the app. `--suspend-agent-hooks` takes those hooks out (`AgentHookSuspension`) and exits too,
/// and `--get <setting>` prints a setting of the service (`SettingCommand`).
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
        // Run by the Homebrew cask before it removes or replaces the app: no window, no menu bar.
        if args.contains("--suspend-agent-hooks") {
            exit(AgentHookInstaller.suspend() ? 0 : 1)
        }
        // For scripts: a setting of the service, read-only (`SettingCommand`).
        if let i = args.firstIndex(of: "--get") {
            exit(SettingCommand.run(i + 1 < args.count ? args[i + 1] : nil))
        }
        #endif
        guard isDevelopmentRun else {
            SleepStewardApp.main()
            return
        }
        // Previews and exports share the installed app's preferences: no menu bar item at all.
        // One would be saved as hidden there, and the running app's icon would disappear
        // (seen 2026-11-27).
        MainActor.assumeIsolated {
            let delegate = AppDelegate()
            NSApplication.shared.setActivationPolicy(.accessory)
            NSApplication.shared.delegate = delegate
            // `NSApplication.delegate` is weak: keep the delegate alive while the app runs.
            withExtendedLifetime(delegate) { NSApplication.shared.run() }
        }
    }

    /// A run for previews or images: no menu bar item, and nothing ever shows on screen or
    /// takes the focus (the user works on this Mac meanwhile).
    static let isDevelopmentRun = CommandLine.arguments.contains(where: developmentRunFlags.contains)

    /// Development aids that render windows or write images (see `AppDelegate`).
    private static let developmentRunFlags: Set<String> = [
        "--preview-settings", "--preview-approval", "--trash-removal-refused", "--snapshot", "--export-icons",
        "--export-illustration", "--export-diagnostics", "--export-menu-header", "--dump-menu",
    ]
}
