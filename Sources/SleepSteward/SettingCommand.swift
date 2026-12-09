#if !APPSTORE
// Full edition only.
import Foundation
import SleepStewardShared

/// `SleepSteward --get <setting>`: prints a setting of the service, read from the daemon, and
/// exits. No root needed, read-only, for scripts (a benchmark checks the AI agents switch before
/// a night run, 2026-12-09). Prints `true` or `false` and exits 0; exits 1 with a message on
/// standard error when the service does not answer, 2 for an unknown setting.
enum SettingCommand {
    static let timeout: TimeInterval = 5
    static let settings = ["enabled", "keep-awake-for-agents"]

    static func run(_ name: String?) -> Int32 {
        guard let name, settings.contains(name) else {
            FileHandle.standardError.write(Data("usage: SleepSteward --get \(settings.joined(separator: "|"))\n".utf8))
            return 2
        }
        guard let status = readStatus() else {
            FileHandle.standardError.write(Data("Sleep Steward's background service is not responding\n".utf8))
            return 1
        }
        let value = name == "enabled" ? status.settings.enabled : status.settings.keepAwakeForAgents
        print(value ? "true" : "false")
        return 0
    }

    private static func readStatus() -> DaemonStatus? {
        let connection = NSXPCConnection(machServiceName: SleepStewardID.machServiceName, options: .privileged)
        connection.remoteObjectInterface = .sleepStewardDaemon()
        connection.resume()
        defer { connection.invalidate() }
        let done = DispatchSemaphore(value: 0)
        var result: DaemonStatus?
        let proxy = connection.remoteObjectProxyWithErrorHandler { _ in done.signal() } as? SleepStewardDaemonXPC
        proxy?.getStatus { data in
            result = DaemonStatus.decode(data)
            done.signal()
        }
        _ = done.wait(timeout: .now() + timeout)
        return result
    }
}
#endif
