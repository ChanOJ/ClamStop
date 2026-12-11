import Foundation

// Pure logic behind the journal events added in 1.1.0, kept apart from the daemon's IOKit,
// DiskArbitration and process code so that it can be tested.

/// What `pmset -g log` says about sleeps, wakes and screens: lines such as
/// `2026-12-04 15:42:57 +0100 Wake   \tWake from Hibernate [CDNVA] : due to lid ...`,
/// `2026-12-04 12:32:28 +0100 DarkWake\tDarkWake from Deep Idle [CDNP] : due to ... rtc/...`,
/// `2026-12-05 21:23:07 +0100 Sleep  \tEntering Sleep state due to 'Idle Sleep' Using AC ...` and
/// `2026-12-05 19:38:50 +0100 Notification\tDisplay is turned off`.
/// `pmset -g log` needs no administrator (unlike `log show`). Its dates are to the second.
public enum PowerLog {
    public struct Line: Equatable, Sendable {
        public var date: Date
        public var domain: String
        public var message: String
    }

    public struct Wake: Equatable, Sendable {
        /// Resumed from the hibernation image ("Wake from Hibernate"); nil for "Wake from Standby",
        /// which an Intel Mac mini logs for a wake from memory and from disk alike.
        public var fromDisk: Bool?
        /// Dark wakes between the sleep and this wake.
        public var darkWakes: Int
        /// The "due to" text of the full wake ("HID Activity", "EC.PowerButton/User").
        public var cause: String?
    }

    public struct Sleep: Equatable, Sendable {
        /// When macOS entered sleep ("Entering Sleep state"), which can be several seconds after
        /// "will sleep" (16 s seen on the Mac mini).
        public var date: Date?
        /// The text between the quotes of the first sleep line ("Idle Sleep").
        public var cause: String?
    }

    /// The sleep is logged a few seconds after Sleep Steward is told about it.
    static let sleepSlack: TimeInterval = 10
    /// The longest seen between "will sleep" and the sleep line, with room.
    static let sleepWindow: TimeInterval = 120
    /// A screen line this close to an event is the same change.
    static let displayWindow: TimeInterval = 30

    /// The lines from `start` on.
    public static func lines(_ log: String, from start: Date) -> [Line] {
        log.split(separator: "\n").compactMap { line in
            guard let (date, domain, message) = parse(line), date >= start else { return nil }
            return Line(date: date, domain: String(domain), message: String(message))
        }
    }

    /// The first full wake after `sleep`, and the dark wakes before it. nil when the log does not
    /// hold that wake yet. "DarkWake to FullWake" counts as the full wake: a mouse click on an
    /// Intel Mac mini first makes a dark wake ("EC.Bluetooth/Maintenance"), a second click the
    /// full wake ("HID Activity").
    public static func wake(after sleep: Date, in lines: [Line]) -> Wake? {
        let start = sleep.addingTimeInterval(-sleepSlack)
        var darkWakes = 0
        for line in lines where line.date >= start {
            if line.message.hasPrefix("DarkWake from") {
                darkWakes += 1
            } else if line.domain == "Wake", line.message.hasPrefix("Wake from") || line.message.hasPrefix("DarkWake to FullWake") {
                let fromDisk: Bool? = line.message.contains("from Hibernate") ? true
                    : line.message.contains("from Standby") ? nil : false
                return Wake(fromDisk: fromDisk, darkWakes: darkWakes, cause: cause(of: line.message))
            }
        }
        return nil
    }

    /// The sleep that followed "will sleep" at `willSleep`: its cause from the first sleep line
    /// ("Entering DarkWake state" may come first, as for Sleep Steward's `pmset sleepnow`), its date
    /// from "Entering Sleep state". nil when the log has neither before the next wake.
    public static func sleep(after willSleep: Date, in lines: [Line]) -> Sleep? {
        let start = willSleep.addingTimeInterval(-sleepSlack), end = willSleep.addingTimeInterval(sleepWindow)
        var result = Sleep()
        for line in lines where line.date >= start && line.date <= end {
            if line.domain == "Wake" || line.domain == "DarkWake" { break }
            guard line.domain == "Sleep", line.message.hasPrefix("Entering") else { continue }
            if result.cause == nil { result.cause = quoted(line.message) }
            if line.message.hasPrefix("Entering Sleep state") {
                result.date = line.date
                break
            }
        }
        return result == Sleep() ? nil : result
    }

    /// The date of the screen line ("Display is turned on/off") nearest `date`, within 30 s.
    public static func display(on: Bool, near date: Date, in lines: [Line]) -> Date? {
        let text = on ? "Display is turned on" : "Display is turned off"
        return lines.filter { $0.domain == "Notification" && $0.message.hasPrefix(text) }
            .map(\.date)
            .filter { abs($0.timeIntervalSince(date)) <= displayWindow }
            .min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
    }

    /// "… : due to EC.Bluetooth/HID Activity Using AC (Charge:80%) 2 secs" → "EC.Bluetooth/HID Activity".
    static func cause(of message: String) -> String? {
        guard let range = message.range(of: "due to ") else { return nil }
        var rest = message[range.upperBound...]
        if let using = rest.range(of: " Using ") { rest = rest[..<using.lowerBound] }
        let text = rest.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    /// "Entering Sleep state due to 'Software Sleep pid=176':TCPKeepAlive…" → "Software Sleep pid=176".
    static func quoted(_ message: String) -> String? {
        guard let open = message.firstIndex(of: "'") else { return nil }
        let rest = message[message.index(after: open)...]
        guard let close = rest.firstIndex(of: "'") else { return nil }
        return String(rest[..<close])
    }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return formatter
    }()

    /// Date, domain and message of a log line; nil for headers and other text.
    static func parse(_ line: Substring) -> (Date, Substring, Substring)? {
        // "yyyy-MM-dd HH:mm:ss +zzzz" is 25 characters, then the domain, a tab, the message.
        guard line.count > 26, line.first?.isNumber == true,
              let date = formatter.date(from: String(line.prefix(25))) else { return nil }
        let rest = line.dropFirst(26)
        guard let tab = rest.firstIndex(of: "\t") else { return nil }
        let domain = rest[..<tab].trimmingCharacters(in: .whitespaces)
        return (date, Substring(domain), rest[rest.index(after: tab)...])
    }
}

/// Puts what `pmset -g log` says into the journal after a wake or a screen change: real dates
/// of sleeps and screens, sleep causes, wake details.
public enum PowerLogAnnotation {
    /// The log's date, unless the recorded one falls within the same second (the log has whole
    /// seconds): the journal then shows the same time as `pmset -g log` (the app's screen
    /// notifications came up to a second before the log's line, 2026-12-07).
    static func date(_ recorded: Date, log: Date) -> Date {
        let offset = recorded.timeIntervalSince(log)
        return offset >= 0 && offset < 1 ? recorded : log
    }

    /// How far back a power log read looks by default.
    static let recent: TimeInterval = 3 * 3600
    /// The longest sleep whose date and cause are still read from the log.
    static let longestSleep: TimeInterval = 72 * 3600

    /// Where a power log read starts: the last 3 hours, or earlier for a sleep not read yet (an
    /// idle sleep before an 11-hour night kept its screen-off time and no cause, Mac mini
    /// 2026-12-11), up to 72 hours back.
    public static func since(_ events: [SleepEvent], now: Date) -> Date {
        let recent = now.addingTimeInterval(-Self.recent)
        guard let sleep = events.last(where: { $0.kind == .sleep }), sleep.sleepCause == nil,
              sleep.date >= now.addingTimeInterval(-longestSleep) else { return recent }
        return min(recent, sleep.date)
    }

    /// Annotates the events from `since` on, then sorts the journal by date (stable).
    /// - Returns: false when a wake is not in the log yet (read it again later).
    /// - Parameter hasLid: false on a desktop Mac, whose wakes name no lid.
    public static func apply(to events: inout [SleepEvent], lines: [PowerLog.Line], since: Date, hasLid: Bool = true,
                             sleepCause: (String) -> (SleepCause, String?)) -> Bool {
        var complete = true
        var lastSleep: Date?
        for index in events.indices where events[index].date >= since {
            let event = events[index]
            switch event.kind {
            case .sleep where event.sleepCause == nil:
                lastSleep = event.date
                guard let sleep = PowerLog.sleep(after: event.date, in: lines) else { continue }
                if let date = sleep.date { events[index].date = Self.date(event.date, log: date) }
                if let text = sleep.cause {
                    let (cause, name) = sleepCause(text)
                    events[index].sleepCause = cause.rawValue
                    if let name { events[index].names = [name] }
                }
            case .sleep:
                lastSleep = event.date
            case .wake where event.darkWakes == nil:
                guard let sleep = lastSleep ?? events[..<index].last(where: { $0.kind == .sleep })?.date else { continue }
                guard let wake = PowerLog.wake(after: sleep, in: lines.filter({ $0.date <= event.date.addingTimeInterval(PowerLog.displayWindow) })) else {
                    complete = false
                    continue
                }
                events[index].fromDisk = wake.fromDisk
                events[index].darkWakes = wake.darkWakes
                // The log's reason wins unless it says nothing (the IOKit reason can be the
                // dark wake's, "Maintenance", when a click turned it into a full wake).
                if let text = wake.cause {
                    let reason = WakeReason(pmsetCause: text)
                    if reason != .other, hasLid || reason != .lid { events[index].wakeReason = reason.rawValue }
                }
            case .displaysOff, .displaysOn:
                if let date = PowerLog.display(on: event.kind == .displaysOn, near: event.date, in: lines) {
                    events[index].date = Self.date(event.date, log: date)
                }
            default:
                continue
            }
        }
        events = SleepLog.sorted(wakesFirst(events, since: since))
        return complete
    }

    /// A wake goes before the screens turning on and the unlock that followed it: with the power
    /// button, macOS tells of the wake about 5 s after "Display is turned on" (MacBook,
    /// 2026-12-06), so "Woke up" came after "Session unlocked". Between a sleep and its wake the
    /// Mac was asleep: such an event there happened after the wake.
    static func wakesFirst(_ events: [SleepEvent], since: Date) -> [SleepEvent] {
        var events = SleepLog.sorted(events)
        var lastSleep: Date?
        for index in events.indices {
            switch events[index].kind {
            case .sleep: lastSleep = events[index].date
            case .wake:
                defer { lastSleep = nil }
                guard let sleep = lastSleep, events[index].date >= since,
                      let first = events[..<index].first(where: {
                          $0.date > sleep && ($0.kind == .displaysOn || $0.kind == .screenUnlocked)
                      }) else { continue }
                events[index].date = first.date.addingTimeInterval(-0.001)
            default: continue
            }
        }
        return events
    }
}

/// Sleeps macOS announced but did not go through. With sleep turned off (`disablesleep 1`, held
/// for an agent), macOS still sends "will sleep" when the screens turn off, then "did wake" with
/// no sleep in between (Intel Mac mini, macOS 15.8.3, 2026-12-05: `pmset -g log` has no Sleep
/// or Wake line). The kernel's last sleep time (`kern.sleeptime`) tells them apart.
public enum KernelSleep {
    /// How long before the "will sleep" message the kernel may date the sleep.
    static let tolerance: TimeInterval = 60

    /// When the kernel last went to sleep, nil if it cannot be read.
    public static func last() -> Date? {
        var time = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.sleeptime", &time, &size, nil, 0) == 0, time.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(time.tv_sec) + TimeInterval(time.tv_usec) / 1_000_000)
    }

    /// At a full wake: the index of the sleep event to drop when the kernel did not sleep since
    /// it was recorded (then the wake is not journaled either). nil when the sleep was real or
    /// cannot be checked.
    public static func unslept(in events: [SleepEvent], lastSleep: Date?) -> Int? {
        guard let lastSleep, let index = events.lastIndex(where: { $0.kind == .sleep }),
              !events[(index + 1)...].contains(where: { $0.kind == .wake }) else { return nil }
        let previousWake = events[..<index].last(where: { $0.kind == .wake })?.date ?? .distantPast
        let since = max(previousWake, events[index].date.addingTimeInterval(-tolerance))
        return lastSleep > since ? nil : index
    }
}

/// Startups and shutdowns, from the boot time and what the previous daemon left
/// (`JournalState`).
public enum BootHistory {
    /// Two boot times this close are the same boot (`kern.boottime` can move by a second).
    static let sameBootTolerance: TimeInterval = 5

    public struct Event: Equatable, Sendable {
        public var date: Date
        public var kind: SleepEvent.Kind
        public var detail: String?
    }

    /// The events to journal when the daemon starts.
    /// - Parameters:
    ///   - boot: this boot's time.
    ///   - previousBoot: the boot the previous daemon ran in; nil the first time.
    ///   - stoppedAt: when the previous daemon was told to stop (SIGTERM, update); nil if it
    ///     ended without that.
    public static func events(boot: Date, previousBoot: Date?, stoppedAt: Date?, now: Date) -> [Event] {
        guard let previousBoot else { return [] }
        if abs(boot.timeIntervalSince(previousBoot)) < sameBootTolerance {
            // Same boot: a daemon that ended without being told to crashed.
            return stoppedAt == nil ? [Event(date: now, kind: .serviceRestarted)] : []
        }
        // The stop must belong to the previous boot (and not to an earlier one).
        if let stoppedAt, stoppedAt >= previousBoot, stoppedAt <= boot {
            return [Event(date: stoppedAt, kind: .shutdown), Event(date: boot, kind: .startup)]
        }
        return [Event(date: boot, kind: .startup, detail: SleepLog.unexpected)]
    }
}

/// What the daemon remembers between runs, for `BootHistory` and the app's starts.
public struct JournalState: Codable, Equatable, Sendable {
    public var boot: Date?
    public var stoppedAt: Date?
    /// Version of the app at its last start.
    public var appVersion: String?
    /// Process of the app last seen: a daemon started again does not journal it a second time.
    public var appPID: Int32?

    public init(boot: Date? = nil, stoppedAt: Date? = nil, appVersion: String? = nil, appPID: Int32? = nil) {
        self.boot = boot
        self.stoppedAt = stoppedAt
        self.appVersion = appVersion
        self.appPID = appPID
    }
}

/// External volumes, from DiskArbitration's callbacks (keyed by BSD name).
public struct VolumeJournal: Sendable {
    public struct Volume: Equatable, Sendable {
        public var name: String
        public var mounted: Bool
        public var encrypted: Bool

        public init(name: String, mounted: Bool, encrypted: Bool) {
            self.name = name
            self.mounted = mounted
            self.encrypted = encrypted
        }
    }

    public struct Event: Equatable, Sendable {
        public var kind: SleepEvent.Kind
        public var name: String
        public var detail: String?
    }

    private var volumes: [String: Volume] = [:]

    public init() {}

    /// A volume DiskArbitration reports, at start (nothing to journal) or when plugged in.
    public mutating func seen(_ id: String, _ volume: Volume) -> Event? {
        let before = volumes[id]
        volumes[id] = volume
        guard let before else { return volume.mounted ? Event(kind: .diskMounted, name: volume.name) : nil }
        return change(from: before, to: volume)
    }

    /// The volume list DiskArbitration gives first: known, not journaled.
    public mutating func known(_ id: String, _ volume: Volume) {
        volumes[id] = volume
    }

    public mutating func gone(_ id: String) -> Event? {
        guard let before = volumes.removeValue(forKey: id), before.mounted else { return nil }
        return Event(kind: .diskRemoved, name: before.name)
    }

    private func change(from before: Volume, to after: Volume) -> Event? {
        switch (before.mounted, after.mounted) {
        case (false, true): return Event(kind: .diskMounted, name: after.name)
        case (true, false):
            return Event(kind: .diskUnmounted, name: before.name, detail: after.encrypted ? SleepLog.locked : nil)
        default: return nil
        }
    }
}

/// `hibernatemode` changes made by others than Sleep Steward.
public struct HibernateModeWatch: Sendable {
    public private(set) var known: Int?
    /// Values Sleep Steward set and macOS has not reported yet.
    private var expected: [Int] = []

    public init(known: Int? = nil) {
        self.known = known
    }

    public mutating func setBySleepSteward(_ mode: Int) {
        expected.append(mode)
    }

    /// The mode macOS reports now: (old, new) when someone else changed it.
    public mutating func observed(_ mode: Int) -> (Int, Int)? {
        // macOS may report only the last of several quick changes.
        if let index = expected.lastIndex(of: mode) {
            expected.removeSubrange(...index)
            known = mode
            return nil
        }
        guard mode != known else { return nil }
        let old = known
        known = mode
        guard let old else { return nil }
        return (old, mode)
    }
}

public enum ProcessNames {
    /// The app a process belongs to: the outermost `.app` of its path, without the extension
    /// (a helper inside an app counts as the app). nil for a process outside any app, and for
    /// macOS's own (under /System).
    public static func appName(path: String) -> String? {
        guard !path.hasPrefix("/System/") else { return nil }
        let components = path.split(separator: "/")
        guard let app = components.first(where: { $0.hasSuffix(".app") }) else { return nil }
        return String(app.dropLast(4))
    }
}
