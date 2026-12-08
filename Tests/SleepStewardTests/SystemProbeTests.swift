import Foundation
import Testing
@testable import SleepStewardShared

// The libproc and notify calls behind agent and watched-app probes, on real processes.

@Suite struct ProcessProbeTests {
    private let me = ProcessInfo.processInfo.processIdentifier
    private let noSuchProcess = Int32.max

    @Test func listsTheRunningProcesses() {
        let pids = ProcessTable.allPIDs()
        #expect(pids.contains(me))
        #expect(pids.allSatisfy { $0 > 0 })
    }

    @Test func treeCPUTimeCountsTheChildren() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["5"]
        try child.run()
        defer { child.terminate() }

        let own = try #require(ProcessTable.cpuSeconds(me))
        let tree = try #require(ProcessTable.treeCPUSeconds(root: me))
        let children = try #require(ProcessTable.treeCPUSeconds(root: me, includeRoot: false))
        #expect(tree >= own)
        #expect(children >= 0)
        #expect(children <= tree)
    }

    @Test func aMissingProcessHasNoTreeAndNoAncestor() {
        #expect(ProcessTable.treeCPUSeconds(root: noSuchProcess) == nil)
        for kind in AgentKind.allCases {
            #expect(ProcessTable.agentAncestor(of: noSuchProcess, kind: kind) == nil)
        }
    }

    /// The test may run under an agent (a developer's Claude Code): whatever is found must be one.
    @Test func anAncestorFoundIsOfTheKindAsked() {
        for kind in AgentKind.allCases {
            guard let found = ProcessTable.agentAncestor(of: me, kind: kind) else { continue }
            #expect(ProcessTable.agentKind(ofExecutable: found.path, script: found.script) == kind)
        }
    }
}

@Suite struct ThermalReadingTests {
    /// Reads macOS's level (the value itself depends on the Mac's load).
    @Test func currentLevelCanBeRead() {
        #expect(ThermalLevel.allCases.contains(ThermalLevel.current))
    }
}
