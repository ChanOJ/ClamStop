import Foundation

// Pure logic behind the journal events added in 1.1.0, kept apart from the daemon's IOKit,
// DiskArbitration and process code so that it can be tested.

/// What `pmset -g log` says about one sleep: lines such as
/// `2026-12-04 15:42:57 +0100 Wake   \tWake from Hibernate [CDNVA] : due to lid ...` and
/// `2026-12-04 12:32:28 +0100 DarkWake\tDarkWake from Deep Idle [CDNP] : due to ... rtc/...`.
/// `pmset -g log` needs no administrator (unlike `log show`).
public enum PowerLog {
    public struct Wake: Equatable, Sendable {
        /// Resumed from the hibernation image ("Wake from Hibernate"); nil for "Wake from Standby",
        /// which an Intel Mac mini logs for a wake from memory and from disk alike.
        public var fromDisk: Bool?
        /// Dark wakes between the sleep and this wake.
        public var darkWakes: Int
    }

    /// The sleep is logged a few seconds after ClamStop is told about it.
    static let sleepSlack: TimeInterval = 10

    /// The first full wake after `sleep`, and the dark wakes before it. nil when the log does not
    /// hold that wake yet.
    public static func wake(after sleep: Date, in log: String) -> Wake? {
        let start = sleep.addingTimeInterval(-sleepSlack)
        var darkWakes = 0
        for line in log.split(separator: "\n") {
            guard let (date, domain, message) = parse(line), date >= start else { continue }
            switch domain {
            case "DarkWake":
                darkWakes += 1
            case "Wake":
                guard message.hasPrefix("Wake from") else { continue }
                let fromDisk: Bool? = message.contains("Wake from Hibernate") ? true
                    : message.contains("Wake from Standby") ? nil : false
                return Wake(fromDisk: fromDisk, darkWakes: darkWakes)
            default:
                continue
            }
        }
        return nil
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

/// `hibernatemode` changes made by others than ClamStop.
public struct HibernateModeWatch: Sendable {
    public private(set) var known: Int?
    /// Values ClamStop set and macOS has not reported yet.
    private var expected: [Int] = []

    public init(known: Int? = nil) {
        self.known = known
    }

    public mutating func setByClamStop(_ mode: Int) {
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
