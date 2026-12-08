import SleepStewardAppCore
import SleepStewardShared
import Foundation
import Testing

private let start = Date(timeIntervalSince1970: 1_000_000)

private let processes: [Int32: ProcessIdentity] = [
    1: ProcessIdentity(name: "Claude", path: "/Applications/Claude.app/Contents/MacOS/Claude"),
    2: ProcessIdentity(name: "Claude Helper", path: "/Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper"),
    3: ProcessIdentity(name: "backupd", path: "/System/Library/CoreServices/TimeMachine/backupd"),
    4: ProcessIdentity(name: "backupd-helper", path: "/System/Library/CoreServices/TimeMachine/backupd-helper"),
    5: ProcessIdentity(name: "caffeinate", path: "/usr/bin/caffeinate"),
    6: ProcessIdentity(name: "SleepStewardDaemon", path: "/Applications/SleepSteward.app/Contents/MacOS/SleepStewardDaemon"),
    7: ProcessIdentity(name: "Safari", path: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari"),
    8: ProcessIdentity(name: "unknown", path: nil),
    9: ProcessIdentity(name: "powerd", path: "/System/Library/CoreServices/powerd.bundle/powerd"),
    10: ProcessIdentity(name: "bluetoothd", path: "/usr/sbin/bluetoothd"),
    11: ProcessIdentity(name: "sharingd", path: "/usr/libexec/sharingd"),
    // Safari web apps: one macOS bundle, the site's name from the Dock; their WebKit helpers are
    // already attributed to them by the reader.
    12: ProcessIdentity(name: "Web App", path: "/System/Volumes/Preboot/Cryptexes/App/System/Library/CoreServices/Web App.app/Contents/MacOS/Web App", appName: "YT Music"),
    13: ProcessIdentity(name: "Web App", path: "/System/Volumes/Preboot/Cryptexes/App/System/Library/CoreServices/Web App.app/Contents/MacOS/Web App", appName: "Mail Web"),
]

private func assertion(_ pid: Int32, _ type: String = "PreventUserIdleSystemSleep", _ name: String = "",
                       after: TimeInterval = 0) -> PowerAssertion {
    PowerAssertion(pid: pid, type: type, name: name, since: start + after)
}

private func list(_ assertions: [PowerAssertion], status: DaemonStatus? = nil, sleepDisabled: Bool? = false) -> AwakeList {
    AwakeList(assertions: assertions, status: status, sleepDisabled: sleepDisabled) { processes[$0]! }
}

private func status(session: StayAwakeSession? = nil, sleepDisabled: Bool = false, bySleepSteward: Bool = false,
                    agents: [AgentSessionInfo] = [], apps: [WatchedAppActivity] = [],
                    settings: SleepStewardSettings = SleepStewardSettings()) -> DaemonStatus {
    DaemonStatus(version: "0.1.0", settings: settings, phase: .idle, pendingWake: nil, lidClosed: false,
                 sleepDisabled: sleepDisabled, hibernateMode: 3, sleepDisabledBySleepSteward: bySleepSteward,
                 agents: agents, session: session, apps: apps)
}

@Suite struct AwakeListTests {
    @Test func oneLinePerAppWithItsHelpers() {
        let result = list([assertion(2, "PreventUserIdleDisplaySleep", "Video", after: 60),
                           assertion(1, "NoIdleSleepAssertion", "Electron", after: 10),
                           assertion(1, "NoIdleSleepAssertion", "Electron", after: 20)])
        #expect(result.apps.count == 1)
        let app = result.apps[0]
        #expect(app.name == "Claude")
        #expect(app.appBundlePath == "/Applications/Claude.app")
        #expect(app.keepsMac && app.keepsScreen)
        #expect(app.since == start + 10)
        #expect(app.details == ["Video", "Electron"])
    }

    @Test func macOSServicesAreSetApartUnderReadableNames() {
        let result = list([assertion(3, after: 5), assertion(4), assertion(8)])
        #expect(result.apps.isEmpty)
        #expect(result.system.map(\.name) == ["Time Machine backup", "unknown"])
        #expect(result.system[0].since == start)
    }

    @Test func commandsAndAppleAppsCountAsApps() {
        let result = list([assertion(5, after: 1), assertion(7, after: 2)])
        #expect(result.apps.map(\.name) == ["caffeinate", "Safari"])
    }

    @Test func blockersKeepTheMacAwakeOldestFirst() {
        // The screen only (a video) is not a blocker; macOS services other than Time Machine
        // (powerd, bluetoothd, sharingd) are left out, but still listed in the window.
        let result = list([assertion(7, "PreventUserIdleDisplaySleep"), assertion(5, after: 20),
                           assertion(3, after: 10), assertion(9), assertion(10), assertion(11), assertion(6)])
        #expect(result.blockers.map(\.name) == ["Time Machine backup", "caffeinate"])
        #expect(result.system.map(\.name).contains("Power management"))
        #expect(list([assertion(1, "NoIdleSleepAssertion")]).blockers.map(\.name) == ["Claude"])
    }

    @Test func webAppsGoByTheirDockName() {
        let result = list([assertion(12), assertion(12, after: 5), assertion(13, after: 10)])
        #expect(result.system.isEmpty)
        #expect(result.apps.map(\.name) == ["YT Music", "Mail Web"])
        #expect(result.blockers.map(\.name) == ["YT Music", "Mail Web"])
    }

    @Test func otherAssertionsAndOurOwnAreLeftOut() {
        let result = list([assertion(1, "UserIsActive"), assertion(1, "BackgroundTask"),
                           assertion(1, "ExternalMedia"), assertion(6)])
        #expect(result.isEmpty)
    }

    @Test func sleepStewardReasons() {
        let since = start
        let agent = AgentSessionInfo(agent: .claude, since: since, finishing: false, subagents: 0)
        let busy = WatchedAppActivity(id: UUID(), name: "HandBrake", state: .working)
        let idle = WatchedAppActivity(id: UUID(), name: "ffmpeg", state: .idle)
        let holding = status(session: StayAwakeSession(started: since, until: nil), sleepDisabled: true,
                             bySleepSteward: true, agents: [agent, agent], apps: [busy, idle])
        #expect(list([], status: holding).sleepSteward == [
            .session(since: since, until: nil), .agents(names: ["Claude Code"], since: since),
            .apps(names: ["HandBrake"]),
        ])
        #expect(!list([], status: holding).sleepDisabledElsewhere)
        #expect(list([], status: status(sleepDisabled: true, bySleepSteward: true)).sleepSteward == [.rule])
        // Agents work, but nothing is held (a safety guard, or agents are not kept awake for).
        #expect(list([], status: status(agents: [agent])).sleepSteward.isEmpty)
    }

    @Test func sleepDisabledByAnotherTool() {
        #expect(list([], status: status(sleepDisabled: true)).sleepDisabledElsewhere)
        #expect(list([], sleepDisabled: true).sleepDisabledElsewhere)
        #expect(!list([], sleepDisabled: nil).sleepDisabledElsewhere)
    }

    @Test func sleepDisabledBySleepStewardItselfIsToldApart() {
        // While Sleep Steward holds `disablesleep`, the Apple menu's Sleep item is greyed out: the
        // "What keeps my Mac awake?" window says so.
        let held = list([], status: status(sleepDisabled: true, bySleepSteward: true))
        #expect(held.sleepDisabledBySleepSteward)
        #expect(!held.sleepDisabledElsewhere)
        #expect(!list([], status: status(sleepDisabled: true)).sleepDisabledBySleepSteward)
        // Without the service's answer, nobody knows who set it.
        #expect(!list([], sleepDisabled: true).sleepDisabledBySleepSteward)
    }

    @Test func theReportNamesAppsButNotTheirRequests() {
        let awake = list([assertion(1, "PreventUserIdleDisplaySleep", "My secret film.mp4"), assertion(3)])
        let facts = HealthFacts(service: .running, status: nil, system: nil, inApplicationsFolder: true,
                                notifications: .allowed, openAtLogin: true, menuBarIconShown: true,
                                agentsMissingHooks: [])
        var report = DiagnosticsReport(date: start + 3600, appVersion: "1", macOSVersion: "27", model: "Mac",
                                       facts: facts, events: [], log: .success(""))
        report.awake = awake
        let text = report.text(home: "/Users/someone")
        #expect(text.contains("## Holding sleep off\nscreen Claude for 60 min\nmacOS mac Time Machine backup for 60 min"))
        #expect(!text.contains("secret"))
    }
}
