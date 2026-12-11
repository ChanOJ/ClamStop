import Foundation

/// One event in the sleep log, recorded by the daemon.
public struct SleepEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case lidClosed
        case lidOpened
        case sleep
        case wake
        case hibernate
        // Raw values are stored in the journal file: they keep their first names.
        /// The Mac started staying awake with the lid closed (detail: a `KeepAwakeReason`).
        case keptAwake = "keptAwakeForAgents"
        /// It stopped staying awake (detail: a `KeepAwakeEnd`).
        case keepAwakeEnded = "agentsDone"
        /// The thermal level changed while the Mac stayed awake with the lid closed.
        case thermalChanged
        // Since 1.1.0. Dated when they happened, which can be before the event recorded just
        // before (a shutdown is written at the next start).
        /// The Mac started (dated at boot). detail: `SleepLog.unexpected` after a shutdown that
        /// the daemon did not see (power loss, crash, forced shutdown).
        case startup
        /// The Mac shut down or restarted (dated when the daemon was told to stop).
        case shutdown
        /// launchd started the daemon again after it ended without being told to (a crash).
        case serviceRestarted
        /// The Sleep Steward app started (names: its version). detail: `SleepLog.updated` when the
        /// version changed since the previous start.
        case appLaunched
        /// The app ended. detail: `SleepLog.unexpected` when it did not say it was quitting.
        case appQuit
        case adapterConnected
        case adapterDisconnected
        /// `hibernatemode` changed by something else than Sleep Steward (names: old, new).
        case hibernateModeChanged
        /// An external volume (names: its name). For an unmount, detail `SleepLog.locked`: an
        /// encrypted volume, which locks once unmounted.
        case diskMounted
        case diskUnmounted
        /// The volume went away while mounted: macOS says it was not ejected properly.
        case diskRemoved
        // Seen by the app, sent to the daemon (`appJournalKinds`).
        /// Every screen went to sleep, or woke.
        case displaysOff
        case displaysOn
        /// An external screen (names: its name).
        case displayConnected
        case displayDisconnected
        case screenLocked
        case screenUnlocked
        /// macOS's idle sleep delay passed but apps kept the Mac awake (names: the apps).
        case sleepPrevented
        /// "Hibernate Now" cancelled in its confirmation (seen by the app).
        case hibernateCancelled
        /// "Sleep Now" or "Hibernate Now" asked of Sleep Steward (menu or shortcut).
        case sleepRequested
        case hibernateRequested
    }

    /// What the app may add to the daemon's journal.
    public static let appJournalKinds: Set<Kind> = [.displaysOff, .displaysOn, .displayConnected,
                                                    .displayDisconnected, .screenLocked, .screenUnlocked,
                                                    .hibernateCancelled, .sleepRequested, .hibernateRequested]

    public var date: Date
    public var kind: Kind
    public var batteryPercent: Int?
    public var onPowerAdapter: Bool?
    /// For a wake: whether the lid was open. For staying awake: a `KeepAwakeReason`, then a
    /// `KeepAwakeEnd`. Entries recorded by earlier versions may hold nothing or other text.
    public var detail: String?
    /// Why the Mac woke (a `WakeReason`).
    public var wakeReason: String?
    /// How warm the Mac was (a `ThermalLevel`). nil in entries recorded by earlier versions.
    public var thermal: String?
    /// Apps, a screen, a volume or a version, as the kind says.
    public var names: [String]?
    /// For a full wake: whether the Mac resumed from the disk (hibernation) or from memory,
    /// read from `pmset -g log` shortly after the wake; nil when unknown.
    public var fromDisk: Bool?
    /// For a full wake: dark wakes since the Mac went to sleep (`pmset -g log`).
    public var darkWakes: Int?
    /// For a sleep: why macOS went to sleep (a `SleepCause`, from `pmset -g log` after the wake;
    /// for another app, `names` holds it).
    public var sleepCause: String?

    public init(date: Date, kind: Kind, batteryPercent: Int? = nil, onPowerAdapter: Bool? = nil, detail: String? = nil,
                wakeReason: String? = nil, thermal: String? = nil, names: [String]? = nil) {
        self.date = date
        self.kind = kind
        self.batteryPercent = batteryPercent
        self.onPowerAdapter = onPowerAdapter
        self.detail = detail
        self.wakeReason = wakeReason
        self.thermal = thermal
        self.names = names
    }
}

/// How much an event deserves attention: shown as a sign in the journal, written in the
/// diagnostics report. Derived from the kind and detail, so older entries get one too.
public enum JournalSeverity: Int, Comparable, Sendable {
    /// What the Mac normally does.
    case info = 0
    /// Worth a look: staying awake stopped by a guard (heat, battery…), heat, sleep prevented,
    /// a setting changed by others.
    case warning = 1
    /// Something went wrong: an unexpected shutdown or crash, a disk not ejected, very hot.
    case critical = 2

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension SleepEvent {
    public var severity: JournalSeverity {
        switch kind {
        case .diskRemoved, .serviceRestarted:
            return .critical
        case .startup, .appQuit:
            return detail == SleepLog.unexpected ? .critical : .info
        case .thermalChanged:
            switch thermal.flatMap(ThermalLevel.init(rawValue:)) {
            case .trapping, .sleeping: return .critical
            case .heavy: return .warning
            default: return .info
            }
        case .keepAwakeEnded:
            // A normal end says nothing; a guard that stopped it (heat, battery…) is worth a look.
            switch KeepAwakeEnd(rawValue: detail ?? "") {
            case .finished, .sessionEnded, .changed, nil: return .info
            case .appUnresponsive: return .critical
            default: return .warning
            }
        case .keptAwake:
            return detail == SleepLog.cannotStayAwake ? .warning : .info
        case .sleepPrevented, .hibernateModeChanged:
            return .warning
        default:
            return .info
        }
    }
}

/// An event the app sends for the daemon's journal (`SleepStewardDaemonXPC.appEvent`).
public struct AppJournalEvent: Codable, Equatable, Sendable {
    public var kind: SleepEvent.Kind
    public var names: [String]?
    /// When the app saw it: its message can reach the daemon later.
    public var date: Date?

    public init(kind: SleepEvent.Kind, names: [String]? = nil, date: Date? = nil) {
        self.kind = kind
        self.names = names
        self.date = date
    }
}

/// Why macOS went to sleep, from the first "Sleep" line of `pmset -g log` after "will sleep"
/// ("Entering Sleep state due to 'Idle Sleep'", "… 'Software Sleep pid=176'").
public enum SleepCause: String, Sendable, CaseIterable {
    /// The Apple menu (loginwindow asked).
    case appleMenu
    /// Sleep Steward asked (Sleep Now, the lid, hibernation).
    case sleepSteward
    /// Another app asked (names: the app).
    case app
    case idle
    case lid
    case powerButton
    /// Back to sleep after a maintenance or notification wake.
    case backToSleep
    case other

    /// - Parameters:
    ///   - reason: the text between the quotes.
    ///   - sleepStewardPIDs: the processes Sleep Steward started to sleep (`pmset sleepnow`) and its own.
    ///   - processPath: the path of a running process.
    /// - Returns: the cause, and the app's name for `.app`.
    public static func from(_ reason: String, sleepStewardPIDs: Set<Int32>,
                            processPath: (Int32) -> String?) -> (SleepCause, String?) {
        let lower = reason.lowercased()
        if lower.hasPrefix("software sleep") {
            guard let pid = reason.split(separator: "=").last.flatMap({ Int32($0.trimmingCharacters(in: .whitespaces)) })
            else { return (.other, nil) }
            if sleepStewardPIDs.contains(pid) { return (.sleepSteward, nil) }
            guard let path = processPath(pid) else { return (.other, nil) }
            if path.hasSuffix("/loginwindow") { return (.appleMenu, nil) }
            if let name = ProcessNames.appName(path: path) { return (.app, name) }
            return (.other, nil)
        }
        if lower.contains("idle") { return (.idle, nil) }
        if lower.contains("clamshell") { return (.lid, nil) }
        if lower.contains("power button") || lower.contains("powerbutton") { return (.powerButton, nil) }
        if lower.contains("back to sleep") || lower.contains("maintenance") { return (.backToSleep, nil) }
        return (.other, nil)
    }
}

/// Why the Mac woke, from macOS's "Wake Reason" and "Wake Type" (seen on Apple silicon, such as
/// `lid IOPortFeatureLDCM.measurement` or `MTP.DOCK.CHANNELS.AP0.IRQ RTP.keyboard`).
public enum WakeReason: String, Sendable, CaseIterable {
    case lid
    case keyboard
    case trackpad
    case powerAdapter
    case network
    case scheduled
    /// Keyboard, mouse or trackpad ("UserActivity", "HID Activity": macOS does not say which).
    case user
    case powerButton
    /// A maintenance wake that became a full one without a reason of its own.
    case maintenance
    case other

    /// Seen on an Intel Mac mini (`pmset -g log`, 2026-12-05): "EC.PowerButton/User",
    /// "EC.Bluetooth/UserActivity Assertion", "HID Activity", "EC.WoL/Network", "EC.RTC/Maintenance",
    /// "EC.Bluetooth/Maintenance", "EC.LidOpen/Lid Open". On a MacBook (2026-12-08), the power
    /// button: "smc.sysState.Wake(0x70070000) pwrbtn SMC.OutboxNotEmpty/UserActivity Assertion".
    public init(reason: String, type: String = "") {
        let words = Set(reason.split { $0 == " " || $0 == "/" }.map(String.init))
        let all = "\(reason) \(type)".lowercased()
        if words.contains("lid") || all.contains("lidopen") {
            self = .lid
        } else if all.contains("powerbutton") || words.contains("pwrbtn") {
            self = .powerButton
        } else if reason.contains("keyboard") {
            self = .keyboard
        } else if reason.contains("multi-touch") || reason.contains("trackpad") {
            self = .trackpad
        } else if words.contains("acattach") || words.contains("acdetach") {
            self = .powerAdapter
        } else if words.contains("wifibt") || reason.contains("ARPT") || all.contains("ec.wol") || type == "Network" {
            self = .network
        } else if words.contains("rtc") || all.contains("ec.rtc") {
            self = .scheduled
        } else if [reason, type].contains(where: { $0.contains("UserActivity") || $0.contains("HID") }) {
            self = .user
        } else if all.contains("maintenance") {
            self = .maintenance
        } else {
            self = .other
        }
    }

    /// From the "due to" text of a `pmset -g log` wake line ("EC.Bluetooth/HID Activity").
    public init(pmsetCause: String) {
        guard let slash = pmsetCause.lastIndex(of: "/") else {
            self.init(reason: pmsetCause)
            return
        }
        self.init(reason: String(pmsetCause[..<slash]), type: String(pmsetCause[pmsetCause.index(after: slash)...]))
    }
}

/// Why the Mac stays awake with the lid closed.
public enum KeepAwakeReason: String, Sendable, CaseIterable {
    case session
    case agents
    case apps
    case rule
}

/// Why it stopped. The guards carry the same names as in `Notice.Reason`.
public enum KeepAwakeEnd: String, Sendable, CaseIterable {
    /// The agents or apps finished.
    case finished
    case sessionEnded
    /// Settings, rules or conditions changed.
    case changed
    case maxDuration
    case heat
    case unplugged
    case batteryFloor
    case lowBattery
    case appQuit
    case appUnresponsive
}

public enum SleepLog {
    /// Events kept by the daemon: at most this many, and none older than `retention`.
    public static let capacity = 5000
    public static let retention: TimeInterval = 30 * 86_400
    /// `detail` of a wake event with the lid open: the end of a sleep session.
    public static let wakeLidOpen = "lid open"
    /// `detail` of a wake event with the lid closed. A Mac without a lid records no detail.
    public static let wakeLidClosed = "lid closed"
    /// `detail` of a startup after a shutdown the daemon did not see, or of an app that ended
    /// without quitting.
    public static let unexpected = "unexpected"
    /// `detail` of an app start with another version than the previous one.
    public static let updated = "updated"
    /// `detail` of staying awake that the Mac App Store edition cannot do (`JournalDetail`).
    public static let cannotStayAwake = "cannotStayAwake"
    /// `detail` of an encrypted volume's unmount.
    public static let locked = "locked"

    public static func appending(_ event: SleepEvent, to events: [SleepEvent]) -> [SleepEvent] {
        let oldest = event.date.addingTimeInterval(-retention)
        return Array(sorted(events.filter { $0.date >= oldest } + [event]).suffix(capacity))
    }

    /// By date, to the millisecond; events of the same time keep the order they were recorded in.
    /// The app journaled "Sleep Now requested" or "Hibernate Now requested" when it was asked
    /// (before the screen lock, the confirmation and its countdown), and no other request, cancel,
    /// sleep or wake came since: the daemon does not journal it again when the app then calls
    /// `sleepNow` or `hibernateNow`. Apps before 2.0 (Hibernate Now) and 2.0.1 (Sleep Now) send nothing.
    public static func requestPending(_ kind: SleepEvent.Kind, in events: [SleepEvent], now: Date) -> Bool {
        let ends: Set<SleepEvent.Kind> = [.sleepRequested, .hibernateRequested, .hibernateCancelled, .sleep, .wake,
                                          .hibernate]
        guard let last = events.last(where: { ends.contains($0.kind) }) else { return false }
        return last.kind == kind && now.timeIntervalSince(last.date) < 600
    }

    public static func sorted(_ events: [SleepEvent]) -> [SleepEvent] {
        events.enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element)
    }
}

/// Dates of the saved files: ISO 8601 in UTC with milliseconds, so that events of the same second
/// keep their order. Files written before 1.1.0 have whole seconds: both are read.
public enum SavedDates {
    private static func formatter(fractions: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = fractions ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return formatter
    }

    public static let encoding = JSONEncoder.DateEncodingStrategy.custom { date, encoder in
        var container = encoder.singleValueContainer()
        try container.encode(formatter(fractions: true).string(from: date))
    }

    public static let decoding = JSONDecoder.DateDecodingStrategy.custom { decoder in
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let date = formatter(fractions: true).date(from: text) ?? formatter(fractions: false).date(from: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not an ISO 8601 date: \(text)")
        }
        return date
    }
}
