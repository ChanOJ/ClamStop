import Foundation
import Testing
@testable import SleepStewardDaemon
@testable import SleepStewardShared

/// `XPCServer.control` and the other calls that check the caller (`CallerPolicy`): a caller that
/// may not control the daemon changes nothing and reads no journal, but still gets the status.
///
/// Called here without an XPC connection, so the caller is a user no account has. Only refused
/// calls are made: an accepted one would act on this Mac (the controller has the real effects).
@Suite(.serialized) struct DaemonXPCTests {
    private let fm = FileManager.default

    private func server(log: [SleepEvent] = []) throws -> (XPCServer, DaemonService, URL) {
        let folder = try temporaryFolder()
        let store = FileStore(directory: folder.appendingPathComponent("SleepSteward", isDirectory: true))
        store.saveSleepLog(log)
        let service = DaemonService(store: store, delayOverride: nil)
        return (XPCServer(service: service), service, folder)
    }

    /// Waits for the reply, sent from the main queue.
    private func reply(_ call: (@escaping (Data) -> Void) -> Void) async -> Data {
        await withCheckedContinuation { continuation in
            call { continuation.resume(returning: $0) }
        }
    }

    @Test func noCallerMayControl() throws {
        let (_, service, folder) = try server()
        defer { try? fm.removeItem(at: folder) }
        #expect(!service.mayControl(UInt32.max))
    }

    @Test func refusedChangesLeaveTheSettingsAsTheyAre() async throws {
        let (server, service, folder) = try server()
        defer { try? fm.removeItem(at: folder) }
        let before = service.settings
        var changed = before
        changed.enabled.toggle()
        changed.hibernateDelayMinutes = SleepStewardSettings.clampDelay(before.hibernateDelayMinutes + 30)
        let replies = [
            await reply { server.setEnabled(!before.enabled, reply: $0) },
            await reply { server.setHibernateDelay(minutes: changed.hibernateDelayMinutes, reply: $0) },
            await reply { server.setSettings(try! JSONEncoder().encode(changed), reply: $0) },
            await reply { server.startSession(seconds: 3600, reply: $0) },
            await reply { server.waiveBatteryFloor(reply: $0) },
        ]
        #expect(service.settings == before)
        #expect(service.store.loadSettings() == before)
        #expect(service.controller.state.phase == .idle)
        // Each one still answers with the status.
        for data in replies {
            #expect(DaemonStatus.decode(data)?.settings == before)
        }
    }

    @Test func aRefusedRestoreKeepsTheFiles() async throws {
        let (server, service, folder) = try server()
        defer { try? fm.removeItem(at: folder) }
        _ = await reply { server.restoreDefaults(reply: $0) }
        #expect(fm.fileExists(atPath: service.store.directory.path))
    }

    @Test func theJournalIsEmptyForARefusedCaller() async throws {
        let event = SleepEvent(date: Date(timeIntervalSince1970: 1_800_000_000), kind: .sleep, detail: nil)
        let (server, service, folder) = try server(log: [event])
        defer { try? fm.removeItem(at: folder) }
        #expect(service.sleepLog == [event])
        let data = await reply { server.getSleepLog(reply: $0) }
        #expect(try JSONDecoder().decode([SleepEvent].self, from: data).isEmpty)
    }

    @Test func refusedHookAndAppMessagesAreDropped() async throws {
        let (server, service, folder) = try server()
        defer { try? fm.removeItem(at: folder) }
        let message = AgentHookMessage(agent: .claude, event: "UserPromptSubmit", sessionID: "s")
        _ = await reply { server.agentEvent(try! JSONEncoder().encode(message), reply: $0) }
        #expect(!service.agents.tracker.isWorking)
        let status = await reply { server.appStatus(externalDisplay: true, reply: $0) }
        #expect(DaemonStatus.decode(status) != nil)
        // Not followed either: the screens it reports are not taken.
        #expect(!service.power.externalDisplay)
    }
}
