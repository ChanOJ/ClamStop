import Foundation

/// XPC interface of the daemon (Mach service `SleepStewardID.machServiceName`).
/// Every reply carries a JSON-encoded `DaemonStatus` (empty `Data` on error).
@objc public protocol SleepStewardDaemonXPC {
    func getStatus(reply: @escaping (Data) -> Void)
    func setEnabled(_ enabled: Bool, reply: @escaping (Data) -> Void)
    /// Minutes before hibernating: 0 = immediately, -1 (`SleepStewardSettings.never`) = never.
    func setHibernateDelay(minutes: Int, reply: @escaping (Data) -> Void)
    /// For uninstall: undo a changed `hibernatemode`, cancel every wake the daemon scheduled.
    func restoreDefaults(reply: @escaping (Data) -> Void)
    /// Replace every setting at once: JSON-encoded `SleepStewardSettings`.
    func setSettings(_ settings: Data, reply: @escaping (Data) -> Void)
    /// From the running app, every few seconds: the watchdog's heartbeat (spec E4).
    func appHeartbeat()
    /// From `SleepSteward --agent-hook`: JSON-encoded `AgentHookMessage`. Replies with the status.
    func agentEvent(_ message: Data, reply: @escaping (Data) -> Void)
    /// JSON-encoded `[SleepEvent]` (empty `Data` on error).
    func getSleepLog(reply: @escaping (Data) -> Void)
    /// "Sleep Now" from the menu.
    func sleepNow(reply: @escaping (Data) -> Void)
    /// "Hibernate Now" from the menu: hibernate at once, whatever the lid does.
    func hibernateNow(reply: @escaping (Data) -> Void)
    /// "Stay awake" from the menu: `seconds` > 0 for a duration, 0 until turned off.
    func startSession(seconds: Double, reply: @escaping (Data) -> Void)
    func stopSession(reply: @escaping (Data) -> Void)
    /// "Don't Sleep" in the battery warning notification.
    func waiveBatteryFloor(reply: @escaping (Data) -> Void)
    /// The app's status poll: also says the app runs. The daemon watches the caller's process and
    /// stays inactive while no app process is alive (not called by `--agent-hook`).
    /// `externalDisplay`: a screen other than the built-in one is connected (rules, spec D1).
    func appStatus(externalDisplay: Bool, reply: @escaping (Data) -> Void)
    /// JSON-encoded `AppJournalEvent` seen by the app: one of `SleepEvent.appJournalKinds`, or
    /// `appQuit` when it quits normally. Replies with empty `Data` once recorded.
    func appEvent(_ event: Data, reply: @escaping (Data) -> Void)
}

public extension NSXPCInterface {
    static func sleepStewardDaemon() -> NSXPCInterface {
        NSXPCInterface(with: SleepStewardDaemonXPC.self)
    }
}
