@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct AgentTrackerTests {
    private func message(_ event: String, session: String = "s1", agent: AgentKind = .claude) -> AgentHookMessage {
        AgentHookMessage(agent: agent, event: event, sessionID: session, transcriptPath: "/tmp/\(session).jsonl",
                         agentPID: 42, agentStartMicros: 7)
    }

    @Test func turnLifecycleWithGrace() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        #expect(t.isWorking)
        t.handle(message("Stop"), now: t0 + 60)
        #expect(t.sessions.first?.finishing == true)
        t.tick(now: t0 + 60 + 89) { _ in AgentProbe(alive: true) }
        #expect(t.isWorking)
        t.tick(now: t0 + 60 + 91) { _ in AgentProbe(alive: true) }
        #expect(!t.isWorking)
    }

    @Test func nextTurnDuringGraceKeepsTheLease() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.handle(message("Stop"), now: t0 + 10)
        t.handle(message("UserPromptSubmit"), now: t0 + 50)
        t.tick(now: t0 + 200) { _ in AgentProbe(alive: true, newestActivity: t0 + 190) }
        #expect(t.isWorking)
        #expect(t.sessions.first?.finishing == false)
    }

    @Test func transcriptWrittenAtTurnEndDoesNotCount() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.handle(message("Stop"), now: t0 + 10)
        // Written just after the Stop hook (seen with Claude Code): not new work.
        t.tick(now: t0 + 101) { _ in AgentProbe(alive: true, newestActivity: t0 + 10.004) }
        #expect(!t.isWorking)
    }

    @Test func transcriptWrittenWellAfterTheTurnCounts() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.handle(message("Stop"), now: t0 + 10)
        t.tick(now: t0 + 40) { _ in AgentProbe(alive: true, newestActivity: t0 + 30) }
        #expect(t.sessions.first?.finishing == false)
    }

    @Test func backgroundWorkReactivatesAfterTheTurn() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.handle(message("Stop"), now: t0 + 10)
        t.tick(now: t0 + 20) { _ in AgentProbe(alive: true, cpuSeconds: 100) }
        t.tick(now: t0 + 35) { _ in AgentProbe(alive: true, cpuSeconds: 104) }  // a build runs
        #expect(t.sessions.first?.finishing == false)
        t.tick(now: t0 + 300) { _ in AgentProbe(alive: true, cpuSeconds: 104.01) }
        #expect(t.isWorking)  // active, idle for less than 30 min
    }

    @Test func idleCPUDoesNotCount() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.handle(message("Stop"), now: t0 + 10)
        var cpu = 50.0
        for step in 1...8 {
            cpu += 0.05
            t.tick(now: t0 + 10 + Double(step) * 15) { _ in AgentProbe(alive: true, cpuSeconds: cpu) }
        }
        #expect(!t.isWorking)
    }

    @Test func processGoneDropsAtOnce() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.tick(now: t0 + 15) { _ in AgentProbe(alive: false) }
        #expect(!t.isWorking)
    }

    @Test func unknownLivenessIsNotDeath() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.tick(now: t0 + 15) { _ in AgentProbe(alive: nil) }
        #expect(t.isWorking)
    }

    @Test func silentActiveLeaseExpires() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.tick(now: t0 + 29 * 60) { _ in AgentProbe(alive: true) }
        #expect(t.isWorking)
        t.tick(now: t0 + 31 * 60) { _ in AgentProbe(alive: true) }
        #expect(!t.isWorking)
    }

    @Test func subagentsKeepTheLease() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit"), now: t0)
        t.handle(message("SubagentStart"), now: t0 + 1)
        t.handle(message("Stop"), now: t0 + 2)  // parent turn waits
        t.tick(now: t0 + 3 * 3600) { _ in AgentProbe(alive: true) }
        #expect(t.isWorking)
        t.handle(message("SubagentStop"), now: t0 + 3 * 3600)
        t.handle(message("Stop"), now: t0 + 3 * 3600 + 1)
        t.tick(now: t0 + 3 * 3600 + 100) { _ in AgentProbe(alive: true) }
        #expect(!t.isWorking)
    }

    @Test func severalSessionsAndAgents() {
        let t = AgentTracker()
        t.handle(message("UserPromptSubmit", session: "a"), now: t0)
        t.handle(message("UserPromptSubmit", session: "a", agent: .codex), now: t0)
        t.handle(message("SessionEnd", session: "a"), now: t0 + 5)
        #expect(t.isWorking)
        #expect(t.sessions.map(\.agent) == [.codex])
        t.handle(message("SessionEnd", session: "a", agent: .codex), now: t0 + 6)
        #expect(!t.isWorking)
    }

    @Test func eventsWithoutLeaseAreIgnored() {
        let t = AgentTracker()
        t.handle(message("Stop"), now: t0)
        t.handle(message("SubagentStart"), now: t0)
        #expect(!t.isWorking)
    }

    @Test func hookInputParsing() throws {
        let json = Data(#"{"session_id":"abc","transcript_path":"/u/.claude/projects/p/abc.jsonl","cwd":"/u","hook_event_name":"UserPromptSubmit","prompt":"hi"}"#.utf8)
        let m = try #require(AgentHookMessage.fromHookInput(json, agent: .claude))
        #expect(m.event == "UserPromptSubmit")
        #expect(m.sessionID == "abc")
        #expect(m.transcriptPath == "/u/.claude/projects/p/abc.jsonl")
        #expect(AgentHookMessage.fromHookInput(Data("nope".utf8), agent: .claude) == nil)
        #expect(AgentHookMessage.fromHookInput(Data(#"{"hook_event_name":"Stop"}"#.utf8), agent: .codex) == nil)
    }

    @Test func processTableFindsItself() throws {
        let me = try #require(ProcessTable.entry(getpid()))
        #expect(ProcessTable.isAlive(pid: me.pid, startMicros: me.startMicros))
        #expect(!ProcessTable.isAlive(pid: me.pid, startMicros: me.startMicros + 1))
        #expect((ProcessTable.cpuSeconds(getpid()) ?? 0) > 0)
        #expect(ProcessTable.agentKind(ofExecutable: "/x/claude.app/Contents/MacOS/claude") == .claude)
        #expect(ProcessTable.agentKind(ofExecutable: "/Applications/Claude.app/Contents/MacOS/Claude") == nil)
    }
}
