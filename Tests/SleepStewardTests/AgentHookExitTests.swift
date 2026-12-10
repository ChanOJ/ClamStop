import Foundation
import Testing
@testable import SleepStewardShared

/// The agent hook as the agents run it: the built `SleepSteward --agent-hook <agent> [event]`, for
/// every agent, with an empty, a damaged and a well-formed input. It always exits 0, soon, and
/// prints only what the agent expects (`hookReply`), whether or not a daemon answers: this test
/// binary is not signed like the release, so an installed daemon refuses it.
///
/// The well-formed input ends a session that does not exist: harmless if a daemon took it.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["CLAMSTOP_EDITION"] != "appstore",
                "the Store edition has no agent hook"))
struct AgentHookExitTests {
    private final class Marker {}

    /// `SleepSteward` next to the test bundle, in SwiftPM's products folder.
    private static var executable: URL? {
        let url = Bundle(for: Marker.self).bundleURL.deletingLastPathComponent().appendingPathComponent("SleepSteward")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    private struct Run {
        let agent: AgentKind
        let event: String?
        let input: String
        let process = Process()
        let output = Pipe()
    }

    @Test func everyAgentExitsZeroAndPrintsOnlyItsReply() throws {
        let executable = try #require(Self.executable, "build the SleepSteward product first")
        let session = "sleepsteward-test-\(UUID().uuidString)"
        let inputs = ["", "{ not json", #"{"hook_event_name":"SessionEnd","session_id":"\#(session)"}"#]
        // The events written as arguments by `AgentHookTarget.command` (only some agents need one).
        let events: [AgentKind: String] = [.copilot: "agentStop", .antigravity: "Stop"]
        var runs: [Run] = []
        for agent in AgentKind.allCases {
            for event in Set([nil, events[agent]]) {
                for input in inputs { runs.append(Run(agent: agent, event: event, input: input)) }
            }
        }

        // All at once: each may wait up to `AgentHook.timeout` for a daemon.
        let started = Date()
        for run in runs {
            run.process.executableURL = executable
            run.process.arguments = ["--agent-hook", run.agent.rawValue] + (run.event.map { [$0] } ?? [])
            let input = Pipe()
            run.process.standardInput = input
            run.process.standardOutput = run.output
            run.process.standardError = Pipe()
            try run.process.run()
            input.fileHandleForWriting.write(Data(run.input.utf8))
            try input.fileHandleForWriting.close()
        }
        // Never left running, even if the hook were to start the app instead.
        let deadline = Date().addingTimeInterval(15)
        for run in runs {
            while run.process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
            if run.process.isRunning { run.process.terminate() }
        }
        for run in runs {
            run.process.waitUntilExit()
            let label = "\(run.agent.rawValue) \(run.event ?? "-") input \(run.input.prefix(12).debugDescription)"
            #expect(run.process.terminationReason == .exit, "\(label): did not end on its own")
            #expect(run.process.terminationStatus == 0, "\(label)")
            let printed = String(decoding: run.output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            #expect(printed == (AgentHookMessage.hookReply(agent: run.agent, event: run.event) ?? ""), "\(label)")
        }
        // About 2 s at most each, all in parallel; a generous margin for a busy machine.
        #expect(Date().timeIntervalSince(started) < 12)
    }
}
