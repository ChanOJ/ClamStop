import SleepStewardShared
import Foundation

/// Takes Sleep Steward's hooks out of the agents' settings before the app's file is removed, and puts
/// them back at the next launch (`Sleep Steward --suspend-agent-hooks`). The Homebrew cask runs it on
/// uninstall and also on every upgrade, which Homebrew cannot tell apart: hence "suspend". A hook
/// left behind would run a command that no longer exists.
public enum AgentHookSuspension {
    /// The agents whose hook is to be put back (their `AgentKind` raw values).
    public static let defaultsKey = "suspendedAgentHooks"

    /// Remove every hook of Sleep Steward, whichever copy it points to, and remember the agents.
    /// One agent's failure does not stop the others.
    /// - Returns: the settings files that could not be changed.
    public static func suspend(home: URL, executable: String, defaults: UserDefaults,
                               targets: [AgentHookTarget] = AgentHookTarget.all) -> [String] {
        var failed: [String] = []
        for target in targets {
            let file = home.appendingPathComponent(target.file)
            guard AgentHookFile.state(target, at: file, executable: executable) != .notInstalled else { continue }
            // Remembered first: a run cut short loses nothing.
            remember(suspended(in: defaults).union([target.agent]), in: defaults)
            do {
                try AgentHookFile.uninstall(target, at: file)
            } catch {
                failed.append(target.file)
            }
        }
        return failed
    }

    /// Put the suspended hooks back, for the agents still on this Mac. A file that cannot be
    /// changed is tried again at the next launch.
    /// - Returns: the agents whose hook was written.
    public static func restore(home: URL, executable: String, defaults: UserDefaults,
                               targets: [AgentHookTarget] = AgentHookTarget.all) -> Set<AgentKind> {
        var waiting = suspended(in: defaults)
        guard !waiting.isEmpty else { return [] }
        var restored: Set<AgentKind> = []
        for target in targets where waiting.contains(target.agent) {
            let found = target.isFound {
                FileManager.default.fileExists(atPath: home.appendingPathComponent($0).path)
            }
            if found {
                do {
                    try AgentHookFile.install(target, at: home.appendingPathComponent(target.file),
                                              executable: executable)
                    restored.insert(target.agent)
                } catch {
                    continue
                }
            }
            waiting.remove(target.agent)
        }
        remember(waiting, in: defaults)
        return restored
    }

    /// The user added or removed the hooks: nothing is left to put back.
    public static func forget(in defaults: UserDefaults) {
        defaults.removeObject(forKey: defaultsKey)
    }

    static func suspended(in defaults: UserDefaults) -> Set<AgentKind> {
        Set((defaults.stringArray(forKey: defaultsKey) ?? []).compactMap(AgentKind.init(rawValue:)))
    }

    private static func remember(_ agents: Set<AgentKind>, in defaults: UserDefaults) {
        if agents.isEmpty {
            forget(in: defaults)
        } else {
            defaults.set(agents.map(\.rawValue).sorted(), forKey: defaultsKey)
        }
    }
}
