import Foundation
@testable import SleepStewardShared

// Helpers shared by the test files: fakes of the controller's effects and store, a started
// controller, the lid closing and temporary folders.

/// A fixed date for tests that need one (also where `FakeEffects`'s clock starts).
let t0 = Date(timeIntervalSince1970: 1_800_000_000)

final class FakeEffects: PowerEffects {
    var clock = Date(timeIntervalSince1970: 1_800_000_000)
    var lidClosed = false
    var hibernateMode: Int? = 3
    var scheduled: [Date] = []
    /// Delay of each sleep request, in order.
    var sleepDelays: [TimeInterval] = []
    var sleepRequests: Int { sleepDelays.count }
    var hibernateModeReadFails = false
    var cancelAllCount = 0
    var setModeFails = false
    /// Every wake request is refused (and none is recorded).
    var scheduleWakeFails = false
    var timers: [(Date, () -> Void)] = []
    var idleTime: TimeInterval?
    var idleSleepDelay: TimeInterval?
    var othersPreventIdle = false
    var hasLid = true
    var publishedMode: Int?
    func publishedHibernateMode() -> Int? { publishedMode }

    func userIdleTime() -> TimeInterval? { idleTime }
    func systemIdleSleepDelay() -> TimeInterval? { idleSleepDelay }
    func othersPreventIdleSleep() -> Bool { othersPreventIdle }

    func now() -> Date { clock }
    func isLidClosed() -> Bool { lidClosed }
    func requestSleep(after delay: TimeInterval) { sleepDelays.append(delay) }
    func scheduleWake(at date: Date) -> Bool {
        guard !scheduleWakeFails else { return false }
        scheduled.append(date)
        return true
    }
    func cancelWake(at date: Date) { scheduled.removeAll { $0 == date } }
    func cancelAllOwnWakes() { cancelAllCount += 1; scheduled.removeAll() }
    func currentHibernateMode() -> Int? { hibernateModeReadFails ? nil : hibernateMode }
    func setHibernateMode(_ mode: Int) -> Bool {
        guard !setModeFails else { return false }
        hibernateMode = mode
        return true
    }
    func run(at date: Date, _ block: @escaping () -> Void) { timers.append((date, block)) }
    var context = PowerContext()
    var sleepDisabled = false
    func powerContext() -> PowerContext { context }
    func isSleepDisabled() -> Bool { sleepDisabled }
    var setSleepDisabledFails = false
    var onSetSleepDisabled: () -> Void = {}
    func setSleepDisabled(_ disabled: Bool) -> Bool {
        onSetSleepDisabled()
        guard !setSleepDisabledFails else { return false }
        sleepDisabled = disabled
        return true
    }
    var idleSleepReason: IdleSleepReason?
    var idleSleepPrevented: Bool { idleSleepReason != nil }
    func setIdleSleepPrevented(_ reason: IdleSleepReason?) { idleSleepReason = reason }
    var displaySleepPrevented = false
    func setDisplaySleepPrevented(_ prevented: Bool) { displaySleepPrevented = prevented }

    func advance(_ seconds: TimeInterval) {
        clock = clock.addingTimeInterval(seconds)
        let due = timers.filter { $0.0 <= clock }
        timers.removeAll { $0.0 <= clock }
        due.forEach { $0.1() }
    }
}

final class MemoryStore: StateStore {
    var state = PersistedState()
    func load() -> PersistedState { state }
    func save(_ state: PersistedState) { self.state = state }
}

/// A started controller with fake effects. `calendar` replaces the controller's own when given.
func controller(_ settings: SleepStewardSettings = SleepStewardSettings(hibernateDelayMinutes: 10),
                context: PowerContext = PowerContext(), calendar: Calendar? = nil,
                store: MemoryStore = MemoryStore()) -> (PowerController, FakeEffects) {
    let effects = FakeEffects()
    effects.context = context
    let c = PowerController(settings: settings, effects: effects, store: store)
    if let calendar { c.calendar = calendar }
    c.start()
    return (c, effects)
}

/// The lid closes: the fake reports it closed and the controller is told.
func closeLid(_ c: PowerController, _ e: FakeEffects) {
    e.lidClosed = true
    c.lidChanged(closed: true)
}

/// A new empty folder in the temporary directory; the caller removes it.
func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
