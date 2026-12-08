// Which AI coding agents are working. Ideas and lease rules adapted from clamshut
// (https://github.com/IshaanChamoli/clamshut, MIT, Copyright (c) 2026 Ishaan Chamoli; see
// THIRD_PARTY_NOTICES.md): each agent session holds a lease, opened and closed by the agent's
// own lifecycle hooks, kept alive by independent evidence of work (live subagents, transcript
// writes, CPU used by the agent's process tree) and dropped on positive evidence that nothing
// runs (process gone, grace period over after a turn, no activity for a long time).

import Foundation

public enum AgentKind: String, Codable, Sendable, CaseIterable {
    case claude
    case codex
    case gemini
    case antigravity
    case cursor
    case copilot
    case vibe
    case kiro

    public var displayName: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .gemini: "Gemini CLI"
        case .antigravity: "Antigravity"
        case .cursor: "Cursor"
        case .copilot: "GitHub Copilot CLI"
        case .vibe: "Mistral Vibe"
        case .kiro: "Kiro CLI"
        }
    }
}

/// What a hook reports, sent by `SleepSteward --agent-hook <agent>` to the daemon over XPC.
public struct AgentHookMessage: Codable, Equatable, Sendable {
    public var agent: AgentKind
    /// `hook_event_name` from the agent (UserPromptSubmit, Stop, SubagentStart, ...).
    public var event: String
    public var sessionID: String
    public var transcriptPath: String?
    /// The agent process (found by walking up from the hook), for liveness and CPU checks.
    public var agentPID: Int32?
    /// Its start time (microseconds since 1970), to detect a reused PID.
    public var agentStartMicros: UInt64?

    public init(agent: AgentKind, event: String, sessionID: String, transcriptPath: String? = nil,
                agentPID: Int32? = nil, agentStartMicros: UInt64? = nil) {
        self.agent = agent
        self.event = event
        self.sessionID = sessionID
        self.transcriptPath = transcriptPath
        self.agentPID = agentPID
        self.agentStartMicros = agentStartMicros
    }

    /// Parse the JSON an agent writes on the hook's standard input. Each agent has its own event
    /// and field names: events are translated to Claude Code's (`UserPromptSubmit`, `Stop`,
    /// `SessionEnd`...), the ones `AgentTracker` understands.
    /// - Parameter event: the event name given on the command line, for the agents that do not
    ///   always write it in the JSON (Antigravity, GitHub Copilot CLI).
    public static func fromHookInput(_ data: Data, agent: AgentKind, event: String? = nil) -> AgentHookMessage? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = event ?? object["hook_event_name"] as? String else { return nil }
        func text(_ keys: String...) -> String? {
            keys.lazy.compactMap { object[$0] as? String }.first { !$0.isEmpty }
        }
        // Cursor's `conversation_id` is on every event, `session_id` only on some.
        guard let session = text("conversation_id", "session_id", "sessionId", "conversationId") else { return nil }
        // Vibe also notifies that it waits for an answer or finished: only a failure ends a turn here.
        if agent == .vibe, name == "notification", object["notification_type"] as? String != "turn_failed" {
            return nil
        }
        // Antigravity's loop ended while background work goes on: not the end of the task.
        if agent == .antigravity, name == "Stop", object["fullyIdle"] as? Bool == false { return nil }
        // Kiro reports no model call: a tool that finished shows that the turn goes on.
        var common = agent == .kiro && name == "PostToolUse" ? "UserPromptSubmit" : commonEventName(name)
        // Claude Code asks a question or for a plan's approval: the turn pauses until the answer.
        // Not permission prompts: nothing says that one was granted until the tool has finished.
        if agent == .claude, ["PreToolUse", "PostToolUse", "PostToolUseFailure"].contains(name),
           let tool = object["tool_name"] as? String, waitingTools.contains(tool) {
            common = name == "PreToolUse" ? "Stop" : "UserPromptSubmit"
        }
        // Vibe's `transcript_path` is a folder, written too rarely to show that work goes on.
        let transcript = agent == .vibe ? nil : text("transcript_path", "transcriptPath")
        return AgentHookMessage(agent: agent, event: common, sessionID: session,
                                transcriptPath: transcript)
    }

    /// Claude Code's tools that wait for the person's answer.
    public static let waitingTools = ["AskUserQuestion", "ExitPlanMode"]

    static func commonEventName(_ name: String) -> String {
        switch name {
        case "BeforeAgent", "beforeSubmitPrompt", "userPromptSubmitted", "PreInvocation",
             "pre_agent", "pre_llm": "UserPromptSubmit"
        // Codex reports a turn the person interrupted with `Interrupt` instead of `Stop`.
        case "AfterAgent", "stop", "agentStop", "Interrupt", "post_agent", "notification": "Stop"
        case "sessionEnd", "session_end": "SessionEnd"
        default: name
        }
    }

    /// Longest values the daemon accepts, in UTF-8 bytes: far above what agents send.
    public var isWithinLimits: Bool {
        !sessionID.isEmpty && sessionID.utf8.count <= 256
            && !sessionID.unicodeScalars.contains { $0.properties.generalCategory == .control }
            && event.utf8.count <= 64 && (transcriptPath?.utf8.count ?? 0) <= 1024
    }

    /// What the hook must print on standard output so that the agent carries on unchanged;
    /// nil = nothing (Claude Code would add it to the conversation).
    public static func hookReply(agent: AgentKind, event: String?) -> String? {
        switch agent {
        case .claude, .codex, .vibe, .kiro: nil  // Kiro adds a hook's output to the conversation
        case .gemini, .copilot: "{}"
        case .cursor: #"{"continue":true}"#  // `beforeSubmitPrompt` can block a prompt
        // `Stop` requires a decision; any value but "continue" lets the agent stop.
        case .antigravity: event == "Stop" ? #"{"decision":"stop"}"# : "{}"
        }
    }
}

/// Summary of one working session, shown in the app.
public struct AgentSessionInfo: Codable, Equatable, Sendable {
    public var agent: AgentKind
    public var since: Date
    /// Turn ended, kept a little longer in case another one starts.
    public var finishing: Bool
    public var subagents: Int

    public init(agent: AgentKind, since: Date, finishing: Bool, subagents: Int) {
        self.agent = agent
        self.since = since
        self.finishing = finishing
        self.subagents = subagents
    }
}

public struct AgentLease: Codable, Equatable, Sendable {
    public enum State: String, Codable, Sendable {
        /// A turn is running.
        case active
        /// The turn ended; released after the grace period unless work shows up.
        case grace
    }

    public var agent: AgentKind
    public var sessionID: String
    public var pid: Int32?
    public var pidStartMicros: UInt64?
    public var transcriptPath: String?
    public var state: State
    public var acquiredAt: Date
    /// Last evidence of work; an active lease without any for `idleTimeout` is dropped.
    public var lastActivity: Date
    public var graceStarted: Date?
    public var subagents: Int
    /// CPU seconds of the agent's process tree at the previous tick.
    public var lastCPUSeconds: Double?
    /// The user who opened the lease: only that user's files count as activity.
    public var owner: UInt32? = nil

    public var key: String { "\(agent.rawValue)-\(sessionID)" }
}

/// Evidence gathered by the daemon for one lease (nil = unknown, which is not evidence of death).
public struct AgentProbe: Equatable, Sendable {
    public var alive: Bool?
    /// Newest modification of the transcript or of the subagent transcripts.
    public var newestActivity: Date?
    /// Total CPU seconds of the agent's descendant processes (not the agent process itself).
    public var cpuSeconds: Double?

    public init(alive: Bool? = nil, newestActivity: Date? = nil, cpuSeconds: Double? = nil) {
        self.alive = alive
        self.newestActivity = newestActivity
        self.cpuSeconds = cpuSeconds
    }
}

/// Agent sessions and their leases. Pure logic, driven by hook messages and periodic probes.
/// Not thread-safe: call from one serial queue.
public final class AgentTracker {
    /// Kept after a turn ends, so protection does not flap between turns.
    public static let gracePeriod: TimeInterval = 90
    /// An active lease with no sign of work for this long is waiting for a person: dropped.
    public static let idleTimeout: TimeInterval = 30 * 60
    /// A transcript written this recently counts as work.
    public static let transcriptFreshness: TimeInterval = 120
    /// CPU used by the agent's child processes (tools, builds, tests) between two ticks that
    /// counts as work. The agent process itself is left out: an idle Claude Code process used
    /// 0.05 s per 15 s in one session but 0.5 to 0.7 s in another (measured 2026-11-26 and
    /// 2026-11-27), which kept the Mac awake after the agent had finished.
    public static let busyCPUSeconds: Double = 0.5
    /// In grace, transcript writes this soon after the turn ended do not count: Claude Code
    /// still appends its last lines a few milliseconds after the Stop hook (seen 2026-11-26).
    public static let graceWriteMargin: TimeInterval = 10
    /// Seconds between probes while at least one lease exists.
    public static let tickInterval: TimeInterval = 15
    /// Sessions followed at once; a new one beyond that is ignored.
    public static let maxLeases = 64

    public private(set) var leases: [String: AgentLease] = [:]
    private let log: (String) -> Void

    public init(log: @escaping (String) -> Void = { _ in }) {
        self.log = log
    }

    public var isWorking: Bool { !leases.isEmpty }

    public var sessions: [AgentSessionInfo] {
        leases.values.sorted { $0.acquiredAt < $1.acquiredAt }.map {
            AgentSessionInfo(agent: $0.agent, since: $0.acquiredAt, finishing: $0.state == .grace,
                             subagents: $0.subagents)
        }
    }

    public func removeAll() {
        leases.removeAll()
    }

    public func handle(_ message: AgentHookMessage, now: Date, owner: UInt32? = nil) {
        guard message.isWithinLimits else { return }
        let key = "\(message.agent.rawValue)-\(message.sessionID)"
        switch message.event {
        case "UserPromptSubmit":
            if leases[key] == nil, leases.count >= Self.maxLeases {
                log("agent \(message.agent.rawValue): \(Self.maxLeases) sessions already followed, ignoring one more")
                return
            }
            var lease = leases[key] ?? AgentLease(
                agent: message.agent, sessionID: message.sessionID, pid: nil, pidStartMicros: nil,
                transcriptPath: nil, state: .active, acquiredAt: now, lastActivity: now,
                graceStarted: nil, subagents: 0, lastCPUSeconds: nil)
            if leases[key] == nil { log("agent \(message.agent.rawValue) session \(message.sessionID): turn started") }
            lease.state = .active
            lease.graceStarted = nil
            lease.lastActivity = now
            lease.owner = owner
            // Refresh anchors: a resumed session may run in a new process.
            if let pid = message.agentPID {
                if pid != lease.pid { lease.lastCPUSeconds = nil }
                lease.pid = pid
                lease.pidStartMicros = message.agentStartMicros
            }
            lease.transcriptPath = message.transcriptPath ?? lease.transcriptPath
            leases[key] = lease
        case "SubagentStart":
            guard var lease = leases[key] else { return }
            lease.subagents += 1
            lease.state = .active  // a subagent starting proves the session is busy
            lease.graceStarted = nil
            lease.lastActivity = now
            leases[key] = lease
        case "SubagentStop":
            guard var lease = leases[key] else { return }
            lease.subagents = max(0, lease.subagents - 1)
            lease.lastActivity = now
            leases[key] = lease
        case "Stop", "StopFailure":
            guard var lease = leases[key], lease.state == .active else { return }
            lease.state = .grace
            lease.graceStarted = now
            leases[key] = lease
            log("agent \(message.agent.rawValue) session \(message.sessionID): turn ended, grace period")
        case "SessionEnd":
            if leases.removeValue(forKey: key) != nil {
                log("agent \(message.agent.rawValue) session \(message.sessionID): session ended")
            }
        default:
            break
        }
    }

    /// Apply probe results; drop leases that are positively done.
    public func tick(now: Date, probe: (AgentLease) -> AgentProbe) {
        for (key, lease) in leases {
            let p = probe(lease)
            var next = lease
            if p.alive == false {
                leases[key] = nil
                log("agent \(lease.agent.rawValue) session \(lease.sessionID): process gone")
                continue
            }
            let cpuDelta: Double
            if let cpu = p.cpuSeconds, let last = lease.lastCPUSeconds { cpuDelta = cpu - last } else { cpuDelta = 0 }
            if let cpu = p.cpuSeconds { next.lastCPUSeconds = cpu }

            // In grace, only activity newer than the end of the turn counts: the agent writes
            // its transcript when the turn ends.
            let floor = next.state == .grace
                ? (next.graceStarted ?? now).addingTimeInterval(Self.graceWriteMargin)
                : now.addingTimeInterval(-Self.transcriptFreshness)
            let wrote = p.newestActivity.map { $0 > floor } ?? false
            let busy = next.subagents > 0 || wrote || cpuDelta > Self.busyCPUSeconds

            switch next.state {
            case .active:
                if busy {
                    next.lastActivity = now
                } else if now.timeIntervalSince(next.lastActivity) > Self.idleTimeout {
                    leases[key] = nil
                    log("agent \(lease.agent.rawValue) session \(lease.sessionID): no activity for \(Int(Self.idleTimeout / 60)) min")
                    continue
                }
            case .grace:
                if busy {
                    // Background work outlived the turn (a build, tests).
                    let reason = next.subagents > 0 ? "subagents" : wrote ? "transcript written"
                        : String(format: "CPU %.1f s in %.0f s", cpuDelta, Self.tickInterval)
                    log("agent \(lease.agent.rawValue) session \(lease.sessionID): still working (\(reason))")
                    next.state = .active
                    next.graceStarted = nil
                    next.lastActivity = now
                } else if now.timeIntervalSince(next.graceStarted ?? now) > Self.gracePeriod {
                    leases[key] = nil
                    log("agent \(lease.agent.rawValue) session \(lease.sessionID): done")
                    continue
                }
            }
            leases[key] = next
        }
    }
}
