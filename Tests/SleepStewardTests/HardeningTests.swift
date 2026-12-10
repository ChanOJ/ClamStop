@testable import SleepStewardShared
import Foundation
import Security
import Testing

@Suite struct CallerTests {
    @Test func onlyRootTheConsoleUserAndTheAppUserControl() {
        #expect(CallerPolicy.mayControl(caller: 0, consoleUser: nil, appUser: nil))
        #expect(CallerPolicy.mayControl(caller: 501, consoleUser: 501, appUser: nil))
        #expect(CallerPolicy.mayControl(caller: 501, consoleUser: 502, appUser: 501))
        #expect(!CallerPolicy.mayControl(caller: 503, consoleUser: 502, appUser: 501))
        #expect(!CallerPolicy.mayControl(caller: 501, consoleUser: nil, appUser: nil))
    }

    @Test func requirementsCompile() {
        let texts = [ClientRequirement.developerID(appID: SleepStewardID.appBundleID, team: "ABCDE12345"),
                     ClientRequirement.exactBuild(appID: SleepStewardID.appBundleID,
                                                  cdhash: String(repeating: "0a", count: 20))]
        for text in texts {
            var requirement: SecRequirement?
            #expect(SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess)
        }
    }
}

@Suite struct AgentLimitTests {
    private func start(_ session: String, transcript: String? = nil) -> AgentHookMessage {
        AgentHookMessage(agent: .claude, event: "UserPromptSubmit", sessionID: session, transcriptPath: transcript)
    }

    @Test func oversizedOrOddValuesAreIgnored() {
        let tracker = AgentTracker()
        let now = Date()
        tracker.handle(start(""), now: now)
        tracker.handle(start(String(repeating: "a", count: 257)), now: now)
        tracker.handle(start("two\nlines"), now: now)
        tracker.handle(start("long path", transcript: "/" + String(repeating: "a", count: 1024)), now: now)
        #expect(tracker.leases.isEmpty)
    }

    @Test func sessionsAreLimited() {
        let tracker = AgentTracker()
        for i in 0..<(AgentTracker.maxLeases + 5) { tracker.handle(start("s\(i)"), now: Date(), owner: 501) }
        #expect(tracker.leases.count == AgentTracker.maxLeases)
        // A session already followed still reports.
        tracker.handle(start("s0", transcript: "/t.jsonl"), now: Date(), owner: 501)
        #expect(tracker.leases["claude-s0"]?.transcriptPath == "/t.jsonl")
        #expect(tracker.leases["claude-s0"]?.owner == 501)
    }

    @Test func onlyTheOwnersFilesCountAsActivity() throws {
        let folder = try temporaryFolder()
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("s"),
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let transcript = folder.appendingPathComponent("s.jsonl").path
        try Data("x".utf8).write(to: URL(fileURLWithPath: transcript))
        try Data("x".utf8).write(to: folder.appendingPathComponent("s/sub.jsonl"))
        #expect(ProcessTable.newestActivity(transcript: transcript, owner: getuid()) != nil)
        #expect(ProcessTable.newestActivity(transcript: transcript, owner: getuid() + 1) == nil)
        #expect(ProcessTable.newestActivity(transcript: transcript) != nil)
    }
}

/// Values out of range, set in code or read from a file, are brought back to their limits.
@Suite struct SettingsLimitTests {
    @Test func valuesAreClamped() throws {
        let rule = #"{"id":"00000000-0000-0000-0000-000000000000","enabled":true,"power":"battery","action":"sleep","hibernateDelayMinutes":9223372036854775807}"#
        let json = #"{"maxAwakeHours":9223372036854775807,"battery":{"enabled":true,"hibernateDelayMinutes":9223372036854775807},"rules":["# + rule + "]}"
        let decoded = try JSONDecoder().decode(SleepStewardSettings.self, from: Data(json.utf8))
        let tooManyRules = (0..<(SleepStewardSettings.maxRules + 1)).map { _ in Rule(power: .battery) }
        let rows: [(name: String, value: Int?, limit: Int)] = [
            ("negative delay", SleepStewardSettings(hibernateDelayMinutes: -5).hibernateDelayMinutes,
             SleepStewardSettings.never),
            ("long delay", SleepStewardSettings(hibernateDelayMinutes: 100_000).hibernateDelayMinutes,
             SleepStewardSettings.maxDelayMinutes),
            ("battery floor", SleepStewardSettings(batteryFloorPercent: 1).batteryFloorPercent, 5),
            ("decoded hours awake", decoded.maxAwakeHours, SleepStewardSettings.maxAwakeHoursLimit),
            ("decoded battery delay", decoded.battery.hibernateDelayMinutes, SleepStewardSettings.maxDelayMinutes),
            ("decoded rule delay", decoded.rules.first?.hibernateDelayMinutes, SleepStewardSettings.maxDelayMinutes),
            ("rules", SleepStewardSettings(rules: tooManyRules).rules.count, SleepStewardSettings.maxRules),
        ]
        for row in rows {
            #expect(row.value == row.limit, "\(row.name)")
        }
        #expect(decoded.rules.first?.power == .battery)
        #expect(SleepStewardSettings(hibernateDelayMinutes: SleepStewardSettings.never).hibernateDelay == nil)
        #expect(SleepStewardSettings(hibernateDelayMinutes: 0).hibernateDelay == 0)
    }
}

@Suite struct PersistFirstTests {
    private final class Spy: StateStore {
        var saved: [PersistedState] = []
        func load() -> PersistedState { PersistedState() }
        func save(_ state: PersistedState) { saved.append(state) }
    }

    @Test func disablesleepIsRecordedBeforeItIsSet() {
        let effects = FakeEffects()
        let store = Spy()
        let controller = PowerController(settings: SleepStewardSettings(), effects: effects, store: store)
        controller.start()
        var recordedWhenSet = false
        effects.onSetSleepDisabled = { recordedWhenSet = store.saved.last?.sleepDisabledBySleepSteward == true }
        controller.startSession(until: nil)
        #expect(effects.sleepDisabled)
        #expect(recordedWhenSet)
    }

    @Test func aRefusedDisablesleepIsNotRecorded() {
        let effects = FakeEffects()
        effects.setSleepDisabledFails = true
        let store = Spy()
        let controller = PowerController(settings: SleepStewardSettings(), effects: effects, store: store)
        controller.start()
        controller.startSession(until: nil)
        #expect(controller.state.sleepDisabledBySleepSteward == nil)
        #expect(store.saved.last?.sleepDisabledBySleepSteward == nil)
    }
}

@Suite struct DaemonTakeoverTests {
    private static let old = DaemonTakeover.Identity(cdhash: "aa", teamID: "ABCDE12345")
    private static let new = DaemonTakeover.Identity(cdhash: "bb", teamID: "ABCDE12345")

    @Test(arguments: [
        // A new build of the same team takes over.
        (old, new, true, true),
        // The same build keeps running.
        (old, old, true, false),
        // An invalid or foreign build does not take over.
        (old, new, false, false),
        (old, DaemonTakeover.Identity(cdhash: "bb", teamID: "ZZZZZ99999"), true, false),
        (old, nil, true, false),
        // Ad-hoc daemons keep running.
        (DaemonTakeover.Identity(cdhash: "aa", teamID: nil), DaemonTakeover.Identity(cdhash: "bb", teamID: nil), true, false),
        (nil, new, true, false),
    ] as [(DaemonTakeover.Identity?, DaemonTakeover.Identity?, Bool, Bool)])
    func shouldRestart(running: DaemonTakeover.Identity?, onDisk: DaemonTakeover.Identity?, onDiskValid: Bool,
                       restarts: Bool) {
        #expect(DaemonTakeover.shouldRestart(running: running, onDisk: onDisk, onDiskValid: onDiskValid) == restarts)
    }
}
