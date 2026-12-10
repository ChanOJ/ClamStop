#if !APPSTORE
// Full edition only (see `Store/` for the Mac App Store edition).
import Foundation
import SleepStewardShared

enum DaemonClientError: Error {
    case unreachable(String)
    case timeout
    case badReply
}

/// XPC client of the privileged daemon. Main actor: `connection` is read and written from the
/// main thread only (XPC replies touch the continuation, never `connection`).
@MainActor
final class DaemonClient {
    nonisolated static let timeout: TimeInterval = 8
    /// For the status of a service that is starting or not answering.
    nonisolated static let startingTimeout: TimeInterval = 2
    private var connection: NSXPCConnection?

    private func proxy(onError: @escaping (Error) -> Void) -> SleepStewardDaemonXPC? {
        if connection == nil {
            let c = NSXPCConnection(machServiceName: SleepStewardID.machServiceName, options: .privileged)
            c.remoteObjectInterface = .sleepStewardDaemon()
            c.invalidationHandler = { [weak self] in
                Task { @MainActor in self?.connection = nil }
            }
            c.resume()
            connection = c
        }
        return connection?.remoteObjectProxyWithErrorHandler(onError) as? SleepStewardDaemonXPC
    }

    /// One XPC request whose reply is the daemon's status.
    private func call(timeout: TimeInterval = DaemonClient.timeout,
                      _ body: @escaping (SleepStewardDaemonXPC, @escaping (Data) -> Void) -> Void) async throws -> DaemonStatus {
        try await call(timeout: timeout, decode: DaemonStatus.decode, body)
    }

    /// One XPC request: its reply is decoded with `decode`; an error, no answer within `timeout`
    /// (nil: no limit) or an undecodable reply throws.
    private func call<Reply>(timeout: TimeInterval?, decode: @escaping (Data) -> Reply?,
                             _ body: @escaping (SleepStewardDaemonXPC, @escaping (Data) -> Void) -> Void) async throws -> Reply {
        try await withCheckedThrowingContinuation { continuation in
            let once = Once()
            let fail: (Error) -> Void = { error in
                once.run { continuation.resume(throwing: DaemonClientError.unreachable(error.localizedDescription)) }
            }
            guard let proxy = proxy(onError: fail) else {
                fail(DaemonClientError.badReply)
                return
            }
            // A daemon launchd cannot start ("spawn scheduled", EX_CONFIG after an ad-hoc update)
            // never answers and no error comes back (seen on macOS 27.2): give up after a while.
            if let timeout {
                DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                    once.run { continuation.resume(throwing: DaemonClientError.timeout) }
                }
            }
            body(proxy) { data in
                once.run {
                    if let reply = decode(data) {
                        continuation.resume(returning: reply)
                    } else {
                        continuation.resume(throwing: DaemonClientError.badReply)
                    }
                }
            }
        }
    }

    /// The app's poll: also tells the daemon that the app runs (see `appStatus`).
    func status(timeout: TimeInterval = DaemonClient.timeout) async throws -> DaemonStatus {
        let externalDisplay = Mac.externalDisplayConnected
        return try await call(timeout: timeout) { $0.appStatus(externalDisplay: externalDisplay, reply: $1) }
    }

    /// The watchdog's heartbeat, sent at once from the main thread: no answer expected.
    func heartbeat() {
        proxy { _ in }?.appHeartbeat()
    }

    /// The status without saying that the app runs (development aids).
    func peekStatus() async throws -> DaemonStatus {
        try await call(timeout: Self.startingTimeout) { $0.getStatus(reply: $1) }
    }

    func setEnabled(_ enabled: Bool) async throws -> DaemonStatus {
        try await call { $0.setEnabled(enabled, reply: $1) }
    }

    func setHibernateDelay(minutes: Int) async throws -> DaemonStatus {
        try await call { $0.setHibernateDelay(minutes: minutes, reply: $1) }
    }

    func setSettings(_ settings: SleepStewardSettings) async throws -> DaemonStatus {
        let data = try JSONEncoder().encode(settings)
        return try await call { $0.setSettings(data, reply: $1) }
    }

    func sleepNow() async throws -> DaemonStatus {
        try await call { $0.sleepNow(reply: $1) }
    }

    func hibernateNow() async throws -> DaemonStatus {
        try await call { $0.hibernateNow(reply: $1) }
    }

    func startSession(seconds: Double) async throws -> DaemonStatus {
        try await call { $0.startSession(seconds: seconds, reply: $1) }
    }

    func stopSession() async throws -> DaemonStatus {
        try await call { $0.stopSession(reply: $1) }
    }

    func waiveBatteryFloor() async throws -> DaemonStatus {
        try await call { $0.waiveBatteryFloor(reply: $1) }
    }

    func sleepLog() async throws -> [SleepEvent] {
        try await call(timeout: nil, decode: { try? JSONDecoder().decode([SleepEvent].self, from: $0) }) {
            $0.getSleepLog(reply: $1)
        }
    }

    /// For the journal: no answer awaited.
    func journal(_ event: AppJournalEvent) {
        guard let data = try? JSONEncoder().encode(event) else { return }
        proxy { _ in }?.appEvent(data) { _ in }
    }

    /// Tells the daemon that the app quits normally (not a crash). Waits a second at most.
    func journalQuit() {
        guard let data = try? JSONEncoder().encode(AppJournalEvent(kind: .appQuit)) else { return }
        let done = DispatchSemaphore(value: 0)
        guard let proxy = proxy(onError: { _ in done.signal() }) else { return }
        proxy.appEvent(data) { _ in done.signal() }
        _ = done.wait(timeout: .now() + 1)
    }

    func restoreDefaults() async throws -> DaemonStatus {
        try await call { $0.restoreDefaults(reply: $1) }
    }

    func invalidate() {
        connection?.invalidate()
        connection = nil
    }
}

/// Runs its block only once (XPC may call both the reply and the error handler).
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func run(_ block: () -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        done = true
        block()
    }
}
#endif
