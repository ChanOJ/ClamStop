@testable import SleepStewardAppCore
@testable import SleepStewardShared
import Foundation
import Testing

/// Sleep Steward's block in Mistral Vibe's `hooks.toml`.
@Suite struct AgentHookBlockTests {
    private let executable = "/Applications/SleepSteward.app/Contents/MacOS/SleepSteward"
    private let vibe = AgentHookTarget.all.first { $0.agent == .vibe }!
    private let fm = FileManager.default
    private let user = """
        # Mine
        [[hooks]]
        name = "lint"
        type = "post_agent"
        command = "lint.sh"

        """

    private var block: String { vibe.block(executable: executable) }

    @Test func oneTablePerEvent() {
        #expect(block.components(separatedBy: "[[hooks]]").count - 1 == vibe.events.count)
        #expect(block.contains(#"command = "\"/Applications/SleepSteward.app/Contents/MacOS/SleepSteward\" --agent-hook vibe""#))
        #expect(block.contains("type = \"notification\"\nmatch = \"turn_failed\""))
        #expect(!block.contains("strict"))
    }

    @Test func quotesAndControlCharactersAreEscaped() {
        #expect(AgentHookBlock.quoted("a\"b\\c\nd") == #""a\"b\\c\u000Ad""#)
    }

    @Test(arguments: ["", "# only a comment\n", "[[hooks]]\nname = \"x\"\n"])
    func installIsIdempotentAndRemovable(text: String) throws {
        let once = try AgentHookBlock.merging(into: text, block: block)
        #expect(try AgentHookBlock.merging(into: once, block: block) == once)
        #expect(AgentHookBlock.state(of: once, block: block) == .installed)
        #expect(try AgentHookBlock.removing(from: once) == text)
    }

    @Test func otherHooksStay() throws {
        let merged = try AgentHookBlock.merging(into: user, block: block)
        #expect(merged.hasPrefix(user))
        #expect(try AgentHookBlock.removing(from: merged) == user)
    }

    @Test func anotherCopyIsOutdated() throws {
        let old = try AgentHookBlock.merging(into: user, block: vibe.block(executable: "/tmp/SleepSteward.app/x"))
        #expect(AgentHookBlock.state(of: old, block: block) == .outdated)
        #expect(AgentHookBlock.state(of: user, block: block) == .notInstalled)
        let new = try AgentHookBlock.merging(into: old, block: block)
        #expect(AgentHookBlock.state(of: new, block: block) == .installed)
        #expect(!new.contains("/tmp/"))
    }

    @Test(arguments: ["hooks = []\n", "[hooks]\n", "[hooks.extra]\n", "# >>> Sleep Steward hooks (managed by Sleep Steward, do not edit) >>>\n",
                      "# <<< Sleep Steward hooks <<<\n", "command = \"/x/SleepSteward --agent-hook vibe\"\n"])
    func filesThatCannotBeChangedSafely(text: String) {
        #expect(throws: AgentHookBlock.Unsafe.self) { try AgentHookBlock.merging(into: text, block: block) }
    }

    private func folder() throws -> URL {
        let url = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func onDiskWithABackupRemovedWithTheHook() throws {
        let home = try folder()
        defer { try? fm.removeItem(at: home) }
        let file = home.appendingPathComponent("hooks.toml")
        let backup = AgentHookFile.backup(of: file)
        try Data(user.utf8).write(to: file)
        try AgentHookFile.install(vibe, at: file, executable: executable)
        #expect(AgentHookFile.state(vibe, at: file, executable: executable) == .installed)
        #expect(try String(contentsOf: backup, encoding: .utf8) == user)
        try AgentHookFile.uninstall(vibe, at: file)
        #expect(try String(contentsOf: file, encoding: .utf8) == user)
        #expect(!fm.fileExists(atPath: backup.path))
    }

    @Test func aFileOfItsOwnIsDeletedAndAnUnsafeOneLeftAlone() throws {
        let home = try folder()
        defer { try? fm.removeItem(at: home) }
        let file = home.appendingPathComponent("hooks.toml")
        #expect(AgentHookFile.state(vibe, at: file, executable: executable) == .notInstalled)
        try AgentHookFile.install(vibe, at: file, executable: executable)
        try AgentHookFile.uninstall(vibe, at: file)
        #expect(!fm.fileExists(atPath: file.path))
        try Data("hooks = []\n".utf8).write(to: file)
        #expect(throws: (any Error).self) { try AgentHookFile.install(vibe, at: file, executable: executable) }
        #expect(!fm.fileExists(atPath: AgentHookFile.backup(of: file).path))
        try AgentHookFile.uninstall(vibe, at: file)
        #expect(try String(contentsOf: file, encoding: .utf8) == "hooks = []\n")
    }
}
