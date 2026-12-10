import SleepStewardAppCore
import SleepStewardShared
import Foundation
import Testing

private func status(phase: PowerPhase = .idle, pendingWake: Date? = nil, sleepDisabled: Bool = false,
                    bySleepSteward: Bool = false, hibernateMode: Int = 3, toRestore: Int? = nil,
                    appRunning: Bool = true, settings: SleepStewardSettings = SleepStewardSettings()) -> DaemonStatus {
    DaemonStatus(version: "0.1.0", settings: settings, phase: phase, pendingWake: pendingWake, lidClosed: false,
                 sleepDisabled: sleepDisabled, hibernateMode: hibernateMode, sleepDisabledBySleepSteward: bySleepSteward,
                 onPowerAdapter: true, batteryPercent: 80, appRunning: appRunning, hibernateModeToRestore: toRestore)
}

private func facts(service: ServiceHealth = .running, status answer: DaemonStatus? = status(),
                   system: SystemSleepState? = SystemSleepState(sleepDisabled: false, hibernateMode: 3),
                   inApplications: Bool = true, notifications: NotificationAccess = .allowed,
                   missingHooks: [String] = []) -> HealthFacts {
    HealthFacts(service: service, status: answer, system: system, inApplicationsFolder: inApplications,
                notifications: notifications, openAtLogin: true, menuBarIconShown: true,
                agentsMissingHooks: missingHooks)
}

private func level(_ kind: HealthCheck.Kind, _ facts: HealthFacts) -> HealthCheck.Level? {
    HealthCheck.evaluate(facts).first { $0.kind == kind }?.level
}

@Suite struct HealthCheckTests {
    @Test func everythingWorks() {
        let checks = HealthCheck.evaluate(facts())
        #expect(checks.allSatisfy { $0.level == .ok })
        #expect(checks.count == 10)
    }

    @Test func anOlderServiceAfterAnUpdateIsReported() {
        var updated = facts()
        updated.appVersion = "0.2.0"
        #expect(level(.serviceVersion, updated) == .warning)
        updated.appVersion = "0.1.0"
        #expect(level(.serviceVersion, updated) == nil)
        // Development builds and tests: no version to compare.
        #expect(level(.serviceVersion, facts()) == nil)
    }

    @Test(arguments: [ServiceHealth.requiresApproval, .notRegistered, .notFound, .notResponding])
    func silentService(_ service: ServiceHealth) {
        let silent = facts(service: service, status: nil)
        #expect(level(.service, silent) == .problem)
        #expect(level(.appSeen, silent) == nil)
        #expect(level(.agentHooks, silent) == nil)
        #expect(level(.sleepDisabled, silent) == .ok)
    }

    @Test func staleAnswerOfASilentServiceIsIgnored() {
        let stale = facts(service: .notResponding, status: status(sleepDisabled: true, bySleepSteward: true),
                          system: SystemSleepState(sleepDisabled: true, hibernateMode: 3))
        #expect(level(.sleepDisabled, stale) == .problem)
    }

    @Test func sleepDisabled() {
        #expect(level(.sleepDisabled, facts(status: status(sleepDisabled: true))) == .problem)
        #expect(level(.sleepDisabled, facts(status: status(sleepDisabled: true, bySleepSteward: true))) == .ok)
    }

    @Test func chosenHibernateModeIsNotAWarning() {
        // A mode the person chose, whatever the macOS default of this Mac.
        let desktop = { (mode: Int) in SystemSleepState(sleepDisabled: false, hibernateMode: mode, portable: false) }
        #expect(level(.hibernateMode, facts(status: status(hibernateMode: 0), system: desktop(0))) == .ok)
        #expect(level(.hibernateMode, facts(status: status(hibernateMode: 25), system: desktop(25))) == .ok)
        #expect(level(.hibernateMode, facts(status: status(hibernateMode: 3), system: desktop(3))) == .ok)
        // Sleep Steward's change already undone: nothing left to restore.
        #expect(level(.hibernateMode, facts(status: status(hibernateMode: 0, toRestore: 0), system: desktop(0))) == .ok)
        // Without the service's answer, nothing says Sleep Steward changed it.
        #expect(level(.hibernateMode, facts(status: nil, system: desktop(25))) == .ok)
        #expect(HibernateMode.default(portable: false) == 0)
        #expect(HibernateMode.default(portable: true) == 3)
    }

    @Test func theFixProposesTheHibernatemodeOfThisMacKind() {
        // The "Copy Command" fix of the hibernatemode check: a laptop mode on a portable, the
        // desktop mode (0) on a desktop, read from `pmset -g` with the Mac's kind.
        let laptop = SystemSleepState(pmsetOutput: "hibernatemode 25", portable: true)
        let desktop = SystemSleepState(pmsetOutput: "hibernatemode 25", portable: false)
        #expect(laptop.defaultHibernateMode == 3)
        #expect(desktop.defaultHibernateMode == 0)
    }

    @Test func leftoversOnlyAtRest() {
        let wake = SystemSleepState(sleepDisabled: false, hibernateMode: 25, scheduledWakes: [Date()])
        let idle = facts(status: status(hibernateMode: 25, toRestore: 3), system: wake)
        #expect(level(.hibernateMode, idle) == .warning)
        #expect(level(.scheduledWake, idle) == .warning)
        let busy = facts(status: status(phase: .hibernating, hibernateMode: 25, toRestore: 3), system: wake)
        #expect(level(.hibernateMode, busy) == .ok)
        #expect(level(.scheduledWake, busy) == .ok)
    }

    @Test func appLocationNotificationsHooksAndUnseenApp() {
        let state = facts(status: status(appRunning: false), inApplications: false, notifications: .denied,
                          missingHooks: ["Cursor"])
        #expect(level(.appLocation, state) == .warning)
        #expect(level(.appSeen, state) == .problem)
        #expect(level(.notifications, state) == .info)  // turned off: their choice
        #expect(level(.agentHooks, state) == .warning)
        let off = facts(status: status(settings: SleepStewardSettings(keepAwakeForAgents: false)), missingHooks: ["Cursor"])
        #expect(level(.agentHooks, off) == nil)
    }

    @Test func pmsetOutput() {
        let output = """
        System-wide power settings:
         SleepDisabled\t\t1
        Currently in use:
         hibernatemode        25
         sleep                1 (sleep prevented by caffeinate)
         displaysleep         10
        """
        let state = SystemSleepState(pmsetOutput: output)
        #expect(state.displaySleepMinutes == 10)
        #expect(state.sleepDisabled == true)
        #expect(state.hibernateMode == 25)
        #expect(SystemSleepState(pmsetOutput: "Currently in use:\n hibernatemode 3").sleepDisabled == false)
        #expect(SystemSleepState(pmsetOutput: "").sleepDisabled == nil)
    }
}

@Suite struct DiagnosticsReportTests {
    private func report(events: [SleepEvent]? = [], log: Result<String, DiagnosticsReport.LogUnavailable> = .success(""),
                        facts state: HealthFacts = facts()) -> DiagnosticsReport {
        DiagnosticsReport(date: Date(timeIntervalSince1970: 0), appVersion: "1.2.3 (45)", macOSVersion: "27.2",
                          model: "Mac17,1", facts: state, events: events, log: log)
    }

    /// The head, each section, and each kind of journal and "kept awake" line.
    @Test func sectionsAndLines() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var wake = SleepEvent(date: now, kind: .wake, batteryPercent: 50)
        wake.fromDisk = true
        wake.darkWakes = 3
        let events = [SleepEvent(date: now, kind: .sleep, batteryPercent: 50), wake,
                      SleepEvent(date: now + 60, kind: .diskRemoved, names: ["Backup"]),
                      SleepEvent(date: now + 120, kind: .sleep, thermal: "heavy")]
        var report = DiagnosticsReport(date: now, appVersion: "1.2.3 (45)", macOSVersion: "27.2", model: "Mac17,1",
                                       facts: facts(missingHooks: ["Codex", "Cursor"]), events: events,
                                       log: .success("first line\nsecond line"), thermalLevel: .trapping)
        let tenMinutesAgo = now.addingTimeInterval(-600)
        report.awake = AwakeList(sleepSteward: [.session(since: tenMinutesAgo, until: nil),
                                                .agents(names: ["Claude Code"], since: tenMinutesAgo),
                                                .apps(names: ["HandBrake"]),
                                                .rule],
                                 sleepDisabledElsewhere: true)
        let text = report.text(home: "/Users/someone")
        for part in ["Sleep Steward: 1.2.3 (45)", "## Health check", "OK service", "hibernatemode: 3",
                     "\"hibernateDelayMinutes\" : 60", "sleep battery=50", "second line",
                     "wake battery=50 from=disk darkWakes=3", "diskRemoved severity=2 names=\"Backup\"",
                     "Thermal level: trapping", "sleep thermal=heavy",
                     "Agents without hook: Codex, Cursor",
                     "Sleep Steward session for 10 min", "Sleep Steward agents Claude Code for 10 min",
                     "Sleep Steward watched apps HandBrake", "Sleep Steward rule", "disablesleep on"] {
            #expect(text.contains(part), "missing \(part)")
        }
    }

    /// A desktop: the Mac's name and kind in the head, no power adapter on journal lines.
    @Test func desktopMac() {
        var event = SleepEvent(date: Date(timeIntervalSince1970: 0), kind: .sleep)
        event.onPowerAdapter = true
        var desktop = report(events: [event])
        desktop.macName = "Mac mini"
        desktop.portable = false
        let text = desktop.text(home: "/Users/someone")
        #expect(text.contains("Mac: Mac17,1 (Mac mini, desktop)"))
        #expect(!text.contains("adapter=true"))
        #expect(report(events: [event]).text(home: "/Users/someone").contains("sleep adapter=true"))
    }

    @Test func unavailableParts() {
        let text = report(events: nil, log: .failure(.init("not an administrator")),
                          facts: facts(service: .notResponding, status: nil, system: nil))
            .text(home: "/Users/someone")
        #expect(text.contains("no answer from the service"))
        #expect(text.contains("## Sleep journal (last 50 events)\nnot available"))
        #expect(text.contains("not available: not an administrator"))
        #expect(!text.contains("Agents without hook"))
    }

    @Test func noUserName() {
        let app = WatchedApp(name: "Tool", bundlePath: "/Users/someone/Applications/Tool.app")
        let state = facts(status: status(settings: SleepStewardSettings(watchedApps: [app])))
        let text = report(log: .success("open /Users/someone/x\ncwd=/Users/other/y /Users/Shared/z"), facts: state)
            .text(home: "/Users/someone")
        #expect(!text.contains("someone"))
        #expect(!text.contains("other"))
        #expect(text.contains("~/Applications/Tool.app"))
        #expect(text.contains("cwd=~/y /Users/Shared/z"))
    }

    @Test func keepsTheNewestLogLinesWithinTheLimits() {
        let many = (1...1000).map { "line \($0) " + String(repeating: "x", count: 10) }.joined(separator: "\n")
        let short = report(log: .success(many)).text(home: "/Users/someone")
        #expect(!short.contains("line 700 "))
        #expect(short.contains("line 701 "))
        let long = (1...300).map { "line \($0) " + String(repeating: "x", count: 1000) }.joined(separator: "\n")
        let text = report(log: .success(long)).text(home: "/Users/someone")
        #expect(text.count <= DiagnosticsReport.characterLimit)
        #expect(text.contains("line 300 "))
        #expect(!text.contains("line 1 x"))
        let mail = report(log: .success(long)).text(home: "/Users/someone",
                                                    characterLimit: ProblemReport.mailBodyLimit)
        #expect(mail.count <= ProblemReport.mailBodyLimit)
        #expect(mail.contains("line 300 "))
    }
}

@Suite struct ProblemReportTests {
    private let report = ProblemReport(appVersion: "1.2.3", macOSVersion: "27.2", model: "Mac17,1",
                                       checks: [HealthCheck(.service, .problem), HealthCheck(.menuBarIcon, .info)])

    private func query(_ url: URL, _ name: String) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }

    @Test func gitHubIssue() throws {
        let url = try #require(report.gitHubIssue(repository: URL(string: "https://github.com/owner/name")!))
        #expect(url.absoluteString.hasPrefix("https://github.com/owner/name/issues/new?body="))
        let body = try #require(query(url, "body"))
        #expect(body.contains("Failed checks: service (problem)\n"))
        // Instructions only while writing: a comment is not shown in the published issue.
        #expect(body.contains("<!-- Paste them below this line (⌘V). Read them first: this issue is public. -->"))
        #expect(query(url, "labels") == nil)
        // GitHub turns away addresses of about 8 000 characters.
        #expect(url.absoluteString.count < 2000)
    }

    @Test func mail() throws {
        let url = try #require(report.mailtoURL(address: "bugs@example.org", diagnostics: .inBody("one\ntwo")))
        #expect(url.absoluteString.hasPrefix("mailto:bugs@example.org?subject="))
        #expect(query(url, "subject") == "Sleep Steward 1.2.3: problem report")
        #expect(query(url, "body")?.contains("--- Diagnostics ---\r\none\r\ntwo\r\n") == true)
        #expect(report.mailBody(.attached).contains("are attached"))
    }

    @Test func webmailGetsAShortAddress() throws {
        let url = try #require(report.mailtoURL(address: "bugs@example.org", diagnostics: .toPaste))
        #expect(query(url, "body")?.contains("Paste the diagnostics below this line (⌘V):") == true)
        #expect(query(url, "body")?.contains("Failed checks: service (problem)") == true)
        #expect(url.absoluteString.count < 2000)
    }

    @Test func reservedCharacters() throws {
        let odd = ProblemReport(appVersion: "1+2&3=4#5", macOSVersion: "27.2", model: "Mac", checks: [])
        let url = try #require(odd.mailtoURL(address: "bugs@example.org", diagnostics: .toPaste))
        #expect(!url.absoluteString.contains("1+2"))
        #expect(query(url, "subject") == "Sleep Steward 1+2&3=4#5: problem report")
    }

    @Test func theTabIsFlaggedWithTheWorstRow() {
        #expect(HealthCheck.worstLevel(of: [HealthCheck(.notifications, .ok)]) == nil)
        #expect(HealthCheck.worstLevel(of: [HealthCheck(.notifications, .info)]) == .info)
        #expect(HealthCheck.worstLevel(of: [HealthCheck(.notifications, .info), HealthCheck(.agentHooks, .warning)])
            == .warning)
        #expect(HealthCheck.worstLevel(of: [HealthCheck(.agentHooks, .warning), HealthCheck(.service, .problem)])
            == .problem)
    }
}
