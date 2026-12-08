import Foundation
import Testing
@testable import SleepStewardAppCore

@Suite struct FormerAppTests {
    private let home = "/Users/someone"

    @Test func onlyACopyInAnApplicationsFolderCounts() {
        let trash = URL(fileURLWithPath: "/Users/someone/.Trash/ClamStop.app")
        let build = URL(fileURLWithPath: "/Users/someone/Code/ClamStop/dist/ClamStop.app")
        let installed = URL(fileURLWithPath: "/Applications/ClamStop.app")
        let personal = URL(fileURLWithPath: "/Users/someone/Applications/ClamStop.app")
        #expect(FormerApp.installedCopy(among: [trash, build], home: home) == nil)
        #expect(FormerApp.installedCopy(among: [trash, build, installed], home: home) == installed)
        #expect(FormerApp.installedCopy(among: [personal], home: home) == personal)
        #expect(FormerApp.installedCopy(among: [], home: home) == nil)
    }

    @Test func notTheStoreEdition() {
        #expect(FormerApp.bundleID == "io.github.chanoj.clamstop")
    }

    @Test func theHealthCheckFlagsItOnlyWhenInstalled() {
        func checks(_ installed: Bool) -> [HealthCheck] {
            HealthCheck.evaluate(HealthFacts(
                service: .running, status: nil, system: nil, inApplicationsFolder: true,
                notifications: .allowed, openAtLogin: true, menuBarIconShown: true,
                agentsMissingHooks: [], formerAppInstalled: installed))
        }
        #expect(!checks(false).contains { $0.kind == .formerApp })
        #expect(checks(true).contains(HealthCheck(.formerApp, .problem)))
        #expect(HealthCheck.worstLevel(of: checks(true)) == .problem)
    }
}
