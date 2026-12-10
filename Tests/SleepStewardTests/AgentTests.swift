@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

/// The agents beyond Claude Code. Hook inputs follow each agent's documentation (read
/// 2026-12-01) and, for Codex, Mistral Vibe and Kiro CLI, what a test hook received that day;
/// Sleep Steward itself has not been tried with any of them.
private func parse(_ json: String, _ agent: AgentKind, event: String? = nil) -> AgentHookMessage? {
    AgentHookMessage.fromHookInput(Data(json.utf8), agent: agent, event: event)
}

/// One hook input as an agent sends it, and what Sleep Steward reads from it.
struct HookInput: Sendable, CustomTestStringConvertible {
    let agent: AgentKind
    let json: String
    /// The event passed on the command line, for the agents that do not put it in the input.
    var commandLineEvent: String?
    /// The event read; nil: the input is ignored.
    let event: String?
    var sessionID: String?
    var transcriptPath: String?

    var testDescription: String { "\(agent) \(commandLineEvent ?? json)" }
}

@Suite struct AgentInputTests {
    private static func vibe(_ name: String, extra: String = "") -> String {
        #"{"hook_event_name":"\#(name)","session_id":"v","parent_session_id":null\#(extra)}"#
    }
    private static func kiro(_ name: String) -> String { #"{"hook_event_name":"\#(name)","session_id":"sess_k"}"# }
    private static let copilot = #"{"sessionId":"p","transcriptPath":"/p.jsonl"}"#

    @Test(arguments: [
        HookInput(agent: .gemini, json: #"{"hook_event_name":"BeforeAgent","session_id":"g","transcript_path":"/t.json"}"#,
                  event: "UserPromptSubmit", transcriptPath: "/t.json"),
        HookInput(agent: .gemini, json: #"{"hook_event_name":"AfterAgent","session_id":"g"}"#, event: "Stop"),
        // Cursor: the conversation identifier on every event, even when a session one is there.
        HookInput(agent: .cursor, json: #"{"hook_event_name":"beforeSubmitPrompt","conversation_id":"c","transcript_path":null}"#,
                  event: "UserPromptSubmit", sessionID: "c"),
        HookInput(agent: .cursor, json: #"{"hook_event_name":"sessionEnd","conversation_id":"c","session_id":"other"}"#,
                  event: "SessionEnd", sessionID: "c"),
        HookInput(agent: .cursor, json: #"{"hook_event_name":"stop","conversation_id":"c"}"#, event: "Stop"),
        // Copilot: the event comes from the command line.
        HookInput(agent: .copilot, json: copilot, commandLineEvent: "userPromptSubmitted", event: "UserPromptSubmit"),
        HookInput(agent: .copilot, json: copilot, commandLineEvent: "agentStop", event: "Stop", transcriptPath: "/p.jsonl"),
        HookInput(agent: .copilot, json: copilot, event: nil),
        // Codex: an interrupt ends the turn.
        HookInput(agent: .codex, json: #"{"hook_event_name":"Interrupt","session_id":"x"}"#, event: "Stop"),
        // Antigravity stops only when fully idle.
        HookInput(agent: .antigravity, json: #"{"conversationId":"a"}"#, commandLineEvent: "PreInvocation",
                  event: "UserPromptSubmit"),
        HookInput(agent: .antigravity, json: #"{"conversationId":"a","fullyIdle":false}"#, commandLineEvent: "Stop", event: nil),
        HookInput(agent: .antigravity, json: #"{"conversationId":"a","fullyIdle":true}"#, commandLineEvent: "Stop", event: "Stop"),
        HookInput(agent: .vibe, json: vibe("pre_agent"), event: "UserPromptSubmit"),
        HookInput(agent: .vibe, json: vibe("pre_llm"), event: "UserPromptSubmit"),
        HookInput(agent: .vibe, json: vibe("post_agent"), event: "Stop"),
        HookInput(agent: .vibe, json: vibe("session_end", extra: #","reason":"exit""#), event: "SessionEnd"),
        // Vibe: a failed turn ends it; other notifications are not turns.
        HookInput(agent: .vibe, json: vibe("notification", extra: #","notification_type":"turn_failed""#), event: "Stop"),
        HookInput(agent: .vibe, json: vibe("notification", extra: #","notification_type":"approval_requested""#), event: nil),
        HookInput(agent: .vibe, json: vibe("notification"), event: nil),
        HookInput(agent: .kiro, json: kiro("UserPromptSubmit"), event: "UserPromptSubmit"),
        // Kiro: a tool's end is the sign of work during long turns.
        HookInput(agent: .kiro, json: kiro("PostToolUse"), event: "UserPromptSubmit"),
        HookInput(agent: .kiro, json: kiro("Stop"), event: "Stop"),
        HookInput(agent: .kiro, json: kiro("SessionEnd"), event: "SessionEnd"),
        // Elsewhere, a tool's end is not a turn's start.
        HookInput(agent: .claude, json: kiro("PostToolUse"), event: "PostToolUse"),
    ])
    func eventsOfEachAgent(_ input: HookInput) {
        let message = parse(input.json, input.agent, event: input.commandLineEvent)
        guard let event = input.event else {
            #expect(message == nil)
            return
        }
        #expect(message?.event == event)
        if let sessionID = input.sessionID { #expect(message?.sessionID == sessionID) }
        if let transcriptPath = input.transcriptPath { #expect(message?.transcriptPath == transcriptPath) }
    }

    @Test func vibeSubagentsAreSessionsOfTheirOwn() {
        let child = parse(#"{"hook_event_name":"pre_agent","session_id":"child-1","parent_session_id":"v","transcript_path":"/s/child-1"}"#,
                          .vibe)
        #expect(child?.sessionID == "child-1")
        #expect(child?.transcriptPath == nil)
    }

    /// What each agent expects on standard output to carry on (nothing for those whose context
    /// gets the output).
    @Test(arguments: [
        (AgentKind.claude, nil, nil),
        (.codex, nil, nil),
        (.vibe, nil, nil),
        (.kiro, nil, nil),
        (.gemini, nil, "{}"),
        (.copilot, "agentStop", "{}"),
        (.cursor, nil, #"{"continue":true}"#),
        (.antigravity, "PreInvocation", "{}"),
        (.antigravity, "Stop", #"{"decision":"stop"}"#),
    ] as [(AgentKind, String?, String?)])
    func repliesLetEachAgentCarryOn(agent: AgentKind, event: String?, reply: String?) {
        #expect(AgentHookMessage.hookReply(agent: agent, event: event) == reply)
    }
}

@Suite struct AgentHookTargetTests {
    private let executable = "/Applications/SleepSteward.app/Contents/MacOS/SleepSteward"

    private func merged(_ target: AgentHookTarget, into settings: [String: Any], path: String? = nil) -> [String: Any] {
        AgentHookSettings.merging(into: settings, layout: target.layout, events: target.events) {
            target.command(executable: path ?? executable, event: $0)
        }
    }

    private func state(_ target: AgentHookTarget, _ settings: [String: Any]) -> AgentHookSettings.State {
        AgentHookSettings.state(of: settings, layout: target.layout, events: target.events) {
            target.command(executable: executable, event: $0)
        }
    }

    private func target(_ agent: AgentKind) -> AgentHookTarget {
        AgentHookTarget.all.first { $0.agent == agent }!
    }

    @Test func everyAgentHasOneTarget() {
        #expect(AgentHookTarget.all.map(\.agent).sorted { $0.rawValue < $1.rawValue }
            == AgentKind.allCases.sorted { $0.rawValue < $1.rawValue })
        // Codex sends "Interrupt" when a turn is cut short (`AgentInputTests`).
        #expect(target(.codex).events.contains("Interrupt"))
    }

    /// The agents with JSON settings (Vibe's TOML file: `AgentHookBlockTests`).
    static let jsonAgents = AgentKind.allCases.filter { $0 != .vibe }

    @Test(arguments: jsonAgents) func installIsIdempotentAndRemovable(agent: AgentKind) {
        let target = target(agent)
        let once = merged(target, into: [:])
        let twice = merged(target, into: once)
        #expect(NSDictionary(dictionary: once).isEqual(to: twice))
        #expect(state(target, twice) == .installed)
        let removed = AgentHookSettings.removing(from: twice, layout: target.layout)
        #expect(state(target, removed) == .notInstalled)
        #expect(AgentHookSettings.isEmpty(removed))
        if target.layout == .grouped {
            #expect(removed.isEmpty)  // not even an empty "hooks" left
        }
    }

    @Test(arguments: jsonAgents) func anotherCopyIsOutdated(agent: AgentKind) {
        let target = target(agent)
        let old = merged(target, into: [:], path: "/tmp/SleepSteward.app/Contents/MacOS/SleepSteward")
        #expect(state(target, old) == .outdated)
        #expect(state(target, merged(target, into: old)) == .installed)
    }

    /// A hook file the person already has, in each layout that can hold other hooks: Claude Code's
    /// grouped one, Cursor's flat one, Antigravity's named one and Kiro's list.
    private func userHooks(_ agent: AgentKind) -> [String: Any] {
        switch agent {
        case .cursor: ["version": 1, "hooks": ["stop": [["command": "./notify.sh"]]]]
        case .antigravity: ["lint": ["Stop": [["type": "command", "command": "lint.sh"]]]]
        case .kiro: ["version": "v1",
                     "hooks": [["name": "mine", "trigger": "Stop", "action": ["type": "command", "command": "x"]]]]
        default: [
            "model": "opus",
            "hooks": [
                "Stop": [["matcher": "", "hooks": [["type": "command", "command": "say done"]]]],
                "PreToolUse": [["matcher": "Bash", "hooks": [["type": "command", "command": "check.sh"]]]],
            ],
        ]
        }
    }

    @Test(arguments: [AgentKind.claude, .cursor, .antigravity, .kiro]) func theUsersHooksAreKept(agent: AgentKind) {
        let target = target(agent)
        let user = userHooks(agent)
        let once = merged(target, into: user)
        let twice = merged(target, into: once)
        #expect(NSDictionary(dictionary: once).isEqual(to: twice))
        #expect(state(target, twice) == .installed)
        if target.layout == .grouped {
            // Ours goes after the person's own hook of the same event.
            let stop = ((twice["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]] ?? [])
                .flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
                .compactMap { $0["command"] as? String }
            #expect(stop == ["say done", target.command(executable: executable, event: "Stop")])
        }
        let removed = AgentHookSettings.removing(from: twice, layout: target.layout)
        #expect(NSDictionary(dictionary: removed).isEqual(to: user))
        #expect(state(target, removed) == .notInstalled)

        // Another copy of the app was hooked: its hooks are replaced, the person's stay.
        let old = merged(target, into: user, path: "/Users/x/Downloads/SleepSteward.app/Contents/MacOS/SleepSteward")
        #expect(state(target, old) == .outdated)
        #expect(NSDictionary(dictionary: merged(target, into: old)).isEqual(to: twice))
    }

    @Test func commandCarriesTheEventOnlyWhenNeeded() {
        #expect(target(.cursor).command(executable: "/C", event: "stop") == #""/C" --agent-hook cursor"#)
        #expect(target(.copilot).command(executable: "/C", event: "agentStop") == #""/C" --agent-hook copilot agentStop"#)
        // Hooks installed by earlier versions stay as they are.
        #expect(target(.claude).command(executable: "/C", event: "Stop") == #""/C" --agent-hook claude"#)
    }

    @Test func kiroFileIsItsOwn() throws {
        let file = merged(target(.kiro), into: [:])
        #expect(file["version"] as? String == "v1")
        let hooks = try #require(file["hooks"] as? [[String: Any]])
        #expect(hooks.map { $0["trigger"] as? String } == target(.kiro).events)
        #expect(!target(.kiro).events.contains("PreToolUse"))
    }

    /// Kiro blocks a prompt whose hook fails: the command must succeed without the app.
    @Test func kiroCommandSucceedsWithoutTheApp() throws {
        let command = target(.kiro).command(executable: "/nowhere/SleepSteward.app/x", event: "Stop")
        #expect(command.hasSuffix(" --agent-hook kiro || true"))
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", command]
        let output = Pipe()
        shell.standardOutput = output
        shell.standardError = Pipe()
        try shell.run()
        shell.waitUntilExit()
        #expect(shell.terminationStatus == 0)
        #expect(output.fileHandleForReading.readDataToEndOfFile().isEmpty)
    }

    @Test func geminiAndAntigravityShareAFolder() {
        func found(_ paths: Set<String>) -> [AgentKind] {
            AgentHookTarget.all.filter { $0.isFound(exists: paths.contains) }.map(\.agent)
        }
        #expect(found([".gemini"]) == [.gemini])
        #expect(found([".gemini", ".gemini/antigravity-cli"]) == [.antigravity])
        #expect(found([".gemini", ".gemini/config", ".gemini/settings.json"]) == [.gemini, .antigravity])
        #expect(found([]) == [])
    }
}

@Suite struct AgentProcessTests {
    @Test func binariesAndScripts() {
        #expect(ProcessTable.agentKind(ofExecutable: "/usr/local/bin/agy") == .antigravity)
        #expect(ProcessTable.agentKind(ofExecutable: "/opt/homebrew/bin/node", script: "/opt/homebrew/bin/gemini") == .gemini)
        #expect(ProcessTable.agentKind(ofExecutable: "/x/node",
                                       script: "/x/lib/node_modules/@github/copilot/index.js") == .copilot)
        #expect(ProcessTable.agentKind(ofExecutable: "/x/node",
                                       script: "/Users/a/.local/share/cursor-agent/versions/1/index.js") == .cursor)
        #expect(ProcessTable.agentKind(ofExecutable: "/x/node", script: "/x/server.js") == nil)
        #expect(ProcessTable.agentKind(ofExecutable: "/x/bin/python3.14", script: "vibe-app-server") == .vibe)
        #expect(ProcessTable.agentKind(ofExecutable: "/x/bin/python3.14", script: "vibe-background") == nil)
        let kiro = "/Users/a/Library/Application Support/kiro-cli"
        #expect(ProcessTable.agentKind(ofExecutable: "\(kiro)/node",
                                       script: "\(kiro)/kas/3.8.0-a/node_modules/@kiro/agent/dist/server/acp-server.js") == .kiro)
        #expect(ProcessTable.agentKind(ofExecutable: "\(kiro)/bun", script: "\(kiro)/tui/index.js") == nil)
        #expect(ProcessTable.agentKind(ofExecutable: "/opt/homebrew/bin/kiro-cli") == nil)
        // The desktop apps are not anchors.
        #expect(ProcessTable.agentKind(ofExecutable: "/Applications/Cursor.app/Contents/MacOS/Cursor") == nil)
    }

    @Test func scriptInArguments() {
        #expect(ProcessTable.script(inArguments: ["node", "--max-old-space-size=8192", "/x/gemini"]) == "/x/gemini")
        #expect(ProcessTable.script(inArguments: ["node", "--require", "/hook.js", "/x/copilot"]) == "/x/copilot")
        #expect(ProcessTable.script(inArguments: ["python3", "-m", "aider"]) == "aider")
        #expect(ProcessTable.script(inArguments: ["python3", "-c", "print(1)"]) == nil)
        #expect(ProcessTable.script(inArguments: ["node"]) == nil)
        // Vibe's server rewrites its arguments with its own name.
        #expect(ProcessTable.script(inArguments: ["vibe-app-server", ""]) == "vibe-app-server")
    }

    @Test func argumentsOfARealProcess() throws {
        let arguments = try #require(ProcessTable.arguments(getpid()))
        #expect(arguments.first == CommandLine.arguments.first)
        #expect(arguments.count == CommandLine.arguments.count)
    }

    @Test func aScriptIsAWatchedCommand() {
        let aider = WatchedApp(name: "Aider", executables: ["aider"])
        func process(_ script: String?) -> ProcessTable.Entry {
            ProcessTable.Entry(pid: 1, parent: 0, startMicros: 0, path: "/x/Python", script: script)
        }
        #expect(aider.matches(process("/Users/a/.local/bin/aider")))
        #expect(aider.matches(process("aider")))
        #expect(!aider.matches(process("/x/other.py")))
        #expect(!aider.matches(process(nil)))
    }
}
