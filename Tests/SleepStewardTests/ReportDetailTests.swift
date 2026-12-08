import SleepStewardAppCore
import SleepStewardShared
import Foundation
import Testing

// Report lines and helpers the other suites leave out.

@Suite struct ReportDetailTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func report(missingHooks: [String] = [], awake: AwakeList? = nil) -> String {
        let facts = HealthFacts(service: .running, status: nil, system: nil, inApplicationsFolder: true,
                                notifications: .allowed, openAtLogin: true, menuBarIconShown: true,
                                agentsMissingHooks: missingHooks)
        var report = DiagnosticsReport(date: now, appVersion: "1.0.0 (1)", macOSVersion: "27.2", model: "Mac17,1",
                                       facts: facts, events: [], log: .success(""))
        report.awake = awake
        return report.text(home: "/Users/someone")
    }

    @Test func agentsWithoutHookAreNamed() {
        #expect(report(missingHooks: ["Codex", "Cursor"]).contains("Agents without hook: Codex, Cursor"))
        #expect(!report().contains("Agents without hook"))
    }

    @Test func everySleepStewardReasonHasALine() {
        let tenMinutesAgo = now.addingTimeInterval(-600)
        let awake = AwakeList(sleepSteward: [.session(since: tenMinutesAgo, until: nil),
                                         .agents(names: ["Claude Code"], since: tenMinutesAgo),
                                         .apps(names: ["HandBrake"]),
                                         .rule],
                              sleepDisabledElsewhere: true)
        let text = report(awake: awake)
        for line in ["Sleep Steward session for 10 min", "Sleep Steward agents Claude Code for 10 min",
                     "Sleep Steward watched apps HandBrake", "Sleep Steward rule", "disablesleep on"] {
            #expect(text.contains(line), "missing \(line)")
        }
    }
}

@Suite struct WatchedAppIdentityTests {
    @Test func sameAppWhateverTheNameAndIdentifier() {
        let app = WatchedApp(name: "HandBrake", bundlePath: "/Applications/HandBrake.app", executables: ["a", "b"])
        #expect(app.watchesTheSame(as: WatchedApp(name: "Other", bundlePath: app.bundlePath, executables: ["b", "a"])))
        #expect(!app.watchesTheSame(as: WatchedApp(name: "HandBrake", bundlePath: app.bundlePath, executables: ["a"])))
        #expect(!app.watchesTheSame(as: WatchedApp(name: "HandBrake", executables: ["a", "b"])))
    }

    @Test func resetForgetsWhatWasSeen() {
        let app = WatchedApp(name: "ffmpeg", executables: ["ffmpeg"])
        let tracker = AppTracker()
        tracker.watch([app])
        let process = ProcessTable.Entry(pid: 42, parent: 1, startMicros: 1, path: "/opt/homebrew/bin/ffmpeg")
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        tracker.tick(now: start, processes: [process], asserting: [42], cpuSeconds: { _ in 0 })
        #expect(tracker.isWorking)
        tracker.reset()
        #expect(!tracker.isWorking)
        #expect(tracker.apps == [app])
    }
}
