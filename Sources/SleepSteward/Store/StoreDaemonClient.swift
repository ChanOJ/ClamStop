#if APPSTORE
import CoreGraphics
import Foundation
import ServiceManagement
import os
import SleepStewardAppCore
import SleepStewardShared

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "power")

/// The Mac App Store edition has no background service: the daemon's state machine
/// (`PowerController`) runs in the app, with `StoreEffects`. Same interface as the full
/// edition's XPC client, so that the app model is shared. ClamStop only acts while it runs.
@MainActor
final class DaemonClient {
    nonisolated static let timeout: TimeInterval = 8
    nonisolated static let startingTimeout: TimeInterval = 2

    private let files = StoreFiles()
    private let effects = StoreEffects()
    private let monitor = StoreEventMonitor()
    private var controller: PowerController?
    private var settings: SleepStewardSettings
    private var sleepEvents: [SleepEvent]
    private var externalDisplay = false
    private var lastOnPowerAdapter: Bool?

    /// Loads the settings and the sleep log, and journals the app's launch (or update): there is
    /// no service to see the app start.
    init() {
        settings = files.loadSettings()
        sleepEvents = files.loadSleepLog()
        guard !Main.isDevelopmentRun else { return }
        let version = SleepStewardVersion.current
        let previous = UserDefaults.standard.string(forKey: Self.lastVersionKey)
        record(.appLaunched, previous != nil && previous != version ? SleepLog.updated : nil, names: [version])
        UserDefaults.standard.set(version, forKey: Self.lastVersionKey)
    }

    private static let lastVersionKey = "journalAppVersion"

    func journal(_ event: AppJournalEvent) {
        guard SleepEvent.appJournalKinds.contains(event.kind) else { return }
        record(event.kind, nil, names: event.names)
    }

    func journalQuit() {
        guard !Main.isDevelopmentRun else { return }
        record(.appQuit, nil)
    }

    /// A screen other than the built-in one is connected (including one that sleeps).
    nonisolated static var externalDisplayConnected: Bool {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    /// The app's poll. The first one starts watching the lid.
    func status(timeout: TimeInterval = DaemonClient.timeout) async throws -> DaemonStatus {
        let controller = start()
        let connected = Self.externalDisplayConnected
        if connected != externalDisplay {
            externalDisplay = connected
            logger.notice("external display \(connected ? "connected" : "disconnected", privacy: .public)")
            controller.conditionsChanged(trigger: "display changed")
        }
        return snapshot()
    }

    /// The status without acting on the Mac (development aids).
    func peekStatus() async throws -> DaemonStatus { snapshot() }

    /// No watchdog: the app is the process that holds sleep off, and macOS releases its
    /// assertions when it ends.
    func heartbeat() {}

    func setEnabled(_ enabled: Bool) async throws -> DaemonStatus {
        var next = settings
        next.enabled = enabled
        return try await setSettings(next)
    }

    /// No hibernation in this edition.
    func setHibernateDelay(minutes: Int) async throws -> DaemonStatus { snapshot() }
    func hibernateNow() async throws -> DaemonStatus { snapshot() }

    func setSettings(_ newSettings: SleepStewardSettings) async throws -> DaemonStatus {
        let next = newSettings.limitedToStoreEdition
        let controller = start()
        if next != settings {
            settings = next
            files.saveSettings(next)
            controller.apply(settings: next)
        }
        return snapshot()
    }

    func sleepNow() async throws -> DaemonStatus {
        record(.sleepRequested, nil)
        start().sleepNow()
        return snapshot()
    }

    func startSession(seconds: Double) async throws -> DaemonStatus {
        let until = seconds > 0 ? Date().addingTimeInterval(min(seconds, 7 * 86_400)) : nil
        start().startSession(until: until)
        return snapshot()
    }

    func stopSession() async throws -> DaemonStatus {
        start().stopSession()
        return snapshot()
    }

    func waiveBatteryFloor() async throws -> DaemonStatus {
        start().waiveBatteryFloor()
        return snapshot()
    }

    func sleepLog() async throws -> [SleepEvent] { sleepEvents }

    func restoreDefaults() async throws -> DaemonStatus {
        start().restoreDefaults()
        return snapshot()
    }

    func invalidate() {}

    @discardableResult
    private func start() -> PowerController {
        if let controller { return controller }
        let controller = PowerController(settings: settings, effects: effects, store: files) {
            logger.notice("\($0, privacy: .public)")
        }
        self.controller = controller
        externalDisplay = Self.externalDisplayConnected
        controller.record = { [weak self] kind, detail in
            MainActor.assumeIsolated { self?.record(kind, detail) }
        }
        controller.start()
        controller.thermalChanged(ThermalLevel.current)
        // Every callback comes on the main queue.
        monitor.onLidChange = { closed in
            logger.notice("lid \(closed ? "closed" : "open", privacy: .public)")
            controller.lidChanged(closed: closed)
        }
        monitor.onWillSleep = {
            logger.notice("will sleep")
            controller.systemWillSleep()
        }
        monitor.onDidWake = {
            // Bit 1 of "System Capabilities" (graphics): set on a full wake, clear on a dark wake.
            let capabilities = StoreEffects.rootDomainProperty("System Capabilities") as? Int
            controller.systemDidWake(fullWake: capabilities.map { $0 & 0x2 != 0 } ?? true)
        }
        lastOnPowerAdapter = StoreEffects.battery().onPowerAdapter
        monitor.onPowerSourceChange = { [weak self] in
            MainActor.assumeIsolated { self?.powerSourceChanged() }
            controller.conditionsChanged(trigger: "power source changed")
        }
        monitor.onThermalChange = { controller.thermalChanged(ThermalLevel.current) }
        monitor.start()
        let context = effects.powerContext()
        logger.notice("watching the lid: adapter \(context.onPowerAdapter), battery \(context.batteryPercent ?? -1), external screen \(context.externalDisplay), thermal \(ThermalLevel.current.rawValue, privacy: .public)")
        return controller
    }

    private func powerSourceChanged() {
        let onAdapter = StoreEffects.battery().onPowerAdapter
        defer { lastOnPowerAdapter = onAdapter }
        guard let last = lastOnPowerAdapter, last != onAdapter else { return }
        record(onAdapter ? .adapterConnected : .adapterDisconnected, nil)
    }

    private func record(_ kind: SleepEvent.Kind, _ detail: String?, names: [String]? = nil) {
        if kind == .wake, let index = KernelSleep.unslept(in: sleepEvents, lastSleep: KernelSleep.last()) {
            // "Will sleep" then "did wake" without a sleep: neither goes in the journal.
            logger.notice("journal: no sleep, sleep and wake left out")
            sleepEvents.remove(at: index)
            files.saveSleepLog(sleepEvents)
            return
        }
        var detail = detail
        // A Mac without a lid: nothing to say about it.
        let portable = kind != .wake || HibernateMode.isPortable
        if !portable { detail = nil }
        // The controller decided to stay awake, but without a screen and the power adapter macOS
        // sleeps anyway: the journal says so instead of "Staying awake".
        if kind == .keptAwake {
            let context = effects.powerContext()
            if !(context.externalDisplay && context.onPowerAdapter) { detail = JournalDetail.cannotStayAwake }
        }
        let battery = StoreEffects.battery()
        var wake = kind != .wake ? nil : WakeReason(
            reason: StoreEffects.rootDomainProperty("Wake Reason") as? String ?? "",
            type: StoreEffects.rootDomainProperty("Wake Type") as? String ?? "")
        if !portable, wake == .lid { wake = nil }
        sleepEvents = SleepLog.appending(SleepEvent(date: Date(), kind: kind, batteryPercent: battery.percent,
                                                    onPowerAdapter: battery.onPowerAdapter, detail: detail,
                                                    wakeReason: wake?.rawValue, thermal: ThermalLevel.current.rawValue,
                                                    names: names),
                                         to: sleepEvents)
        files.saveSleepLog(sleepEvents)
    }

    private func snapshot() -> DaemonStatus {
        let context = effects.powerContext()
        var plan = controller?.currentPlan
        // Staying awake with the lid closed only works with the power adapter and a screen:
        // otherwise macOS sleeps by itself.
        if plan?.action == .stayAwake, !(context.externalDisplay && context.onPowerAdapter) {
            plan?.action = .macOS
        }
        return DaemonStatus(
            version: SleepStewardVersion.current, settings: settings, phase: controller?.state.phase ?? .idle,
            pendingWake: nil, lidClosed: effects.isLidClosed(),
            sleepDisabled: StoreEffects.rootDomainProperty("SleepDisabled") as? Bool ?? false, hibernateMode: nil,
            sleepDisabledBySleepSteward: controller?.state.sleepDisabledBySleepSteward == true,
            agents: [], keepingAwake: controller?.keepingAwake ?? false,
            onPowerAdapter: context.onPowerAdapter, batteryPercent: context.batteryPercent,
            lastLidDecision: controller?.lastLidDecision, appRunning: true, session: controller?.session,
            notices: controller?.notices ?? [], lidPlan: plan, apps: [],
            idleSleepPrevented: controller?.idleSleepPrevented ?? false)
    }
}

/// Stands in for the `SMAppService.daemon` registration of the full edition: there is nothing to
/// register or approve.
struct BuiltInService {
    let status = SMAppService.Status.enabled
    func register() throws {}
    func unregister() async throws {}
}

/// Settings, state and journal as JSON files in the app's container.
private final class StoreFiles: StateStore {
    private let directory = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ClamStop", isDirectory: true)

    func load() -> PersistedState { read(PersistedState.self, "state.json") ?? PersistedState() }
    func save(_ state: PersistedState) { write(state, "state.json") }

    func loadSettings() -> SleepStewardSettings {
        read(SleepStewardSettings.self, "settings.json")?.limitedToStoreEdition ?? .storeEditionFirstLaunch
    }

    func saveSettings(_ settings: SleepStewardSettings) { write(settings, "settings.json") }
    func loadSleepLog() -> [SleepEvent] { read([SleepEvent].self, "sleep-log.json") ?? [] }
    func saveSleepLog(_ events: [SleepEvent]) { write(events, "sleep-log.json") }

    private func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = SavedDates.decoding
        do {
            return try decoder.decode(type, from: data)
        } catch {
            logger.error("cannot decode \(name, privacy: .public): \(error)")
            return nil
        }
    }

    private func write<T: Encodable>(_ value: T, _ name: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = SavedDates.encoding
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoder.encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
        } catch {
            logger.error("cannot write \(name, privacy: .public): \(error)")
        }
    }
}
#endif
