@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct AgentHookSuspensionTests {
    private let executable = "/Applications/SleepSteward.app/Contents/MacOS/SleepSteward"
    private let fm = FileManager.default

    /// A home folder and preferences of its own.
    private final class Sandbox {
        let home: URL
        let defaults: UserDefaults
        private let suite: String

        init() throws {
            home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            // A path as the suite: its file goes into the temporary folder, not into
            // ~/Library/Preferences, where a named suite left one empty file per run (cfprefsd
            // writes it after `removePersistentDomain`; 960 had piled up by 2026-12-08).
            suite = home.appendingPathComponent("defaults").path
            defaults = try #require(UserDefaults(suiteName: suite))
        }

        deinit {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: home)
        }
    }

    private func target(_ agent: AgentKind) -> AgentHookTarget {
        AgentHookTarget.all.first { $0.agent == agent }!
    }

    private func file(_ agent: AgentKind, in box: Sandbox) -> URL {
        box.home.appendingPathComponent(target(agent).file)
    }

    private func state(_ agent: AgentKind, in box: Sandbox) -> AgentHookSettings.State {
        AgentHookFile.state(target(agent), at: file(agent, in: box), executable: executable)
    }

    /// The agent's folder, then Sleep Steward's hook in it.
    private func install(_ agent: AgentKind, in box: Sandbox, executable path: String? = nil) throws {
        try fm.createDirectory(at: file(agent, in: box).deletingLastPathComponent(), withIntermediateDirectories: true)
        try AgentHookFile.install(target(agent), at: file(agent, in: box), executable: path ?? executable)
    }

    private func suspend(_ box: Sandbox) -> [String] {
        AgentHookSuspension.suspend(home: box.home, executable: executable, defaults: box.defaults)
    }

    private func restore(_ box: Sandbox) -> Set<AgentKind> {
        AgentHookSuspension.restore(home: box.home, executable: executable, defaults: box.defaults)
    }

    @Test func everyAgentsHookGoesAndComesBack() throws {
        let box = try Sandbox()
        let agents = Set(AgentHookTarget.all.map(\.agent))
        for agent in agents { try install(agent, in: box) }
        #expect(suspend(box).isEmpty)
        for agent in agents { #expect(state(agent, in: box) == .notInstalled, "\(agent)") }
        #expect(AgentHookSuspension.suspended(in: box.defaults) == agents)
        #expect(restore(box) == agents)
        for agent in agents { #expect(state(agent, in: box) == .installed, "\(agent)") }
        #expect(box.defaults.object(forKey: AgentHookSuspension.defaultsKey) == nil)
    }

    @Test func otherSettingsStayAndAgentsWithoutTheHookGetNone() throws {
        let box = try Sandbox()
        let claude = file(.claude, in: box)
        try fm.createDirectory(at: claude.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"model":"opus"}"#.utf8).write(to: claude)
        try fm.createDirectory(at: box.home.appendingPathComponent(".cursor"), withIntermediateDirectories: true)
        try install(.claude, in: box)
        #expect(suspend(box).isEmpty)
        #expect(AgentHookFile.read(claude)?["model"] as? String == "opus")
        #expect(!fm.fileExists(atPath: AgentHookFile.backup(of: claude).path))
        #expect(restore(box) == [.claude])
        #expect(!fm.fileExists(atPath: file(.cursor, in: box).path))
    }

    @Test func aHookOfAnotherCopyGoesTooAndComesBackForThisOne() throws {
        let box = try Sandbox()
        try install(.claude, in: box, executable: "/Users/someone/SleepSteward.app/Contents/MacOS/SleepSteward")
        #expect(suspend(box).isEmpty)
        #expect(state(.claude, in: box) == .notInstalled)
        _ = restore(box)
        #expect(state(.claude, in: box) == .installed)
    }

    /// An upgrade that fails and runs again must not forget the first list.
    @Test func suspendingTwiceKeepsTheList() throws {
        let box = try Sandbox()
        try install(.claude, in: box)
        _ = suspend(box)
        _ = suspend(box)
        #expect(AgentHookSuspension.suspended(in: box.defaults) == [.claude])
    }

    /// After "Uninstall Sleep Steward…", the cask finds nothing and writes no preference.
    @Test func nothingToSuspendWritesNothing() throws {
        let box = try Sandbox()
        #expect(suspend(box).isEmpty)
        #expect(box.defaults.object(forKey: AgentHookSuspension.defaultsKey) == nil)
        #expect(restore(box).isEmpty)
    }

    @Test func anAgentRemovedMeanwhileIsForgotten() throws {
        let box = try Sandbox()
        try install(.claude, in: box)
        _ = suspend(box)
        try fm.removeItem(at: box.home.appendingPathComponent(".claude"))
        #expect(restore(box).isEmpty)
        #expect(!fm.fileExists(atPath: file(.claude, in: box).path))
        #expect(AgentHookSuspension.suspended(in: box.defaults).isEmpty)
    }

    @Test func aFileThatCannotBeWrittenBackIsTriedAgain() throws {
        let box = try Sandbox()
        try install(.claude, in: box)
        try install(.codex, in: box)
        _ = suspend(box)
        try Data("{ not json".utf8).write(to: file(.claude, in: box))
        #expect(restore(box) == [.codex])
        #expect(AgentHookSuspension.suspended(in: box.defaults) == [.claude])
        try Data("{}".utf8).write(to: file(.claude, in: box))
        #expect(restore(box) == [.claude])
        #expect(AgentHookSuspension.suspended(in: box.defaults).isEmpty)
    }

    @Test func aFileThatCannotBeCleanedIsNamedAndTheOthersAreCleaned() throws {
        let box = try Sandbox()
        try install(.claude, in: box)
        try install(.codex, in: box)
        let folder = file(.claude, in: box).deletingLastPathComponent()
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        #expect(suspend(box) == [target(.claude).file])
        #expect(state(.codex, in: box) == .notInstalled)
    }

    @Test func choosingTheHooksAgainForgetsTheList() throws {
        let box = try Sandbox()
        try install(.claude, in: box)
        _ = suspend(box)
        AgentHookSuspension.forget(in: box.defaults)
        #expect(restore(box).isEmpty)
        #expect(state(.claude, in: box) == .notInstalled)
    }
}
