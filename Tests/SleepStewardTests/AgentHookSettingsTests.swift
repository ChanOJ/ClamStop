@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct AgentHookSettingsTests {
    let command = #""/Applications/SleepSteward.app/Contents/MacOS/SleepSteward" --agent-hook claude"#
    let events = ["UserPromptSubmit", "Stop"]

    private var userSettings: [String: Any] {
        [
            "model": "opus",
            "hooks": [
                "Stop": [["matcher": "", "hooks": [["type": "command", "command": "say done"]]]],
                "PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "check.sh"]]]],
            ],
        ]
    }

    private func commands(_ s: [String: Any], _ event: String) -> [String] {
        ((s["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? [])
            .flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
            .compactMap { $0["command"] as? String }
    }

    @Test func mergeKeepsOtherHooksAndIsIdempotent() {
        let once = AgentHookSettings.merging(into: userSettings, events: events) { _ in command }
        let twice = AgentHookSettings.merging(into: once, events: events) { _ in command }
        #expect(commands(twice, "Stop") == ["say done", command])
        #expect(commands(twice, "UserPromptSubmit") == [command])
        #expect(commands(twice, "PreToolUse") == ["check.sh"])
        #expect(twice["model"] as? String == "opus")
        #expect(AgentHookSettings.state(of: twice, events: events) { _ in command } == .installed)
    }

    @Test func removeRestoresTheUserHooks() {
        let merged = AgentHookSettings.merging(into: userSettings, events: events) { _ in command }
        let removed = AgentHookSettings.removing(from: merged)
        #expect(NSDictionary(dictionary: removed).isEqual(to: userSettings))
        #expect(AgentHookSettings.state(of: removed, events: events) { _ in command } == .notInstalled)
        let empty = AgentHookSettings.removing(from: AgentHookSettings.merging(into: [:], events: events) { _ in command })
        #expect(empty.isEmpty)
    }

    @Test func otherCopyIsOutdatedAndReplaced() {
        let old = AgentHookSettings.merging(into: userSettings,
                                            events: events) { _ in #""/Users/x/Downloads/SleepSteward.app/Contents/MacOS/SleepSteward" --agent-hook claude"# }
        #expect(AgentHookSettings.state(of: old, events: events) { _ in command } == .outdated)
        let fixed = AgentHookSettings.merging(into: old, events: events) { _ in command }
        #expect(commands(fixed, "Stop") == ["say done", command])
    }
}
