import Foundation
import IOKit.ps

/// Sleep behavior for one power source (separate settings on battery and on power adapter).
public struct PowerSourceProfile: Codable, Equatable, Sendable {
    /// Sleep when the lid closes on this power source.
    public var enabled: Bool
    /// Minutes of sleep before hibernating: 0 = immediately, `SleepStewardSettings.never` = never.
    public var hibernateDelayMinutes: Int

    public init(enabled: Bool = true, hibernateDelayMinutes: Int = SleepStewardSettings.defaultDelayMinutes) {
        self.enabled = enabled
        self.hibernateDelayMinutes = SleepStewardSettings.clampDelay(hibernateDelayMinutes)
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, hibernateDelayMinutes
    }

    /// Decoded values go through the same limits.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(enabled: try c.decode(Bool.self, forKey: .enabled),
                  hibernateDelayMinutes: try c.decode(Int.self, forKey: .hibernateDelayMinutes))
    }
}

/// User settings, owned and persisted by the daemon. Fields added after 0.1 decode with their
/// default when missing, so older settings files keep working.
public struct SleepStewardSettings: Codable, Equatable, Sendable {
    /// Sleep when the lid closes, even in clamshell mode (master switch).
    public var enabled: Bool
    /// Minutes of sleep before hibernating: 0 = immediately, `never` (-1) = never hibernate.
    /// With separate battery settings, this is the power adapter delay.
    public var hibernateDelayMinutes: Int

    /// Stay awake with the lid closed while an AI coding agent works.
    public var keepAwakeForAgents: Bool
    /// Use `onPowerAdapterEnabled` / `battery` instead of the same behavior on both sources.
    public var separateBatterySettings: Bool
    /// With separate settings: sleep when the lid closes on power adapter.
    public var onPowerAdapterEnabled: Bool
    /// With separate settings: behavior on battery.
    public var battery: PowerSourceProfile
    /// Hibernate at once when the lid closes (or while awake for agents) below `lowBatteryPercent`.
    public var lowBatteryHibernation: Bool
    public var lowBatteryPercent: Int

    // Safety guards (spec E1, E2, E3, E5): they end staying awake with the lid closed.
    /// On battery, sleep below this level (spec E1, default 20 %, minimum 5 %,
    /// `noBatteryFloor` = off).
    public var batteryFloorPercent: Int
    /// Sleep when the Mac gets hot (spec E2).
    public var heatGuard: Bool
    /// Stay awake with the lid closed only on power adapter (spec E3).
    public var onlyWhileCharging: Bool
    /// Longest time to stay awake with the lid closed, in hours (0 = no limit, spec E5).
    public var maxAwakeHours: Int
    /// "When conditions are true, do this" (spec D1), in order of priority.
    public var rules: [Rule]
    /// Stay awake while these apps or commands work (spec C5).
    public var watchedApps: [WatchedApp]
    /// During a "Stay awake" session from the menu, keep the screens on instead of letting them
    /// sleep (spec C3).
    public var keepScreensOn: Bool

    public static let defaultDelayMinutes = 60
    public static let delayChoices = [0, 5, 15, 30, 60, 120, 240, never]
    public static let maxDelayMinutes = 24 * 60
    public static let never = -1
    /// Upper limits of what is accepted, far above what the settings window offers.
    public static let maxAwakeHoursLimit = 7 * 24
    public static let maxRules = 100
    public static let maxWatchedApps = 100
    public static let maxAwakeHourChoices = [0, 1, 2, 4, 8, 12]
    public static let batteryFloorChoices = [5, 10, 20, 30, 50]
    /// `batteryFloorPercent` when this guard is off: no level is below it.
    public static let noBatteryFloor = 0

    /// Seconds before hibernating, nil when hibernation is off.
    public var hibernateDelay: TimeInterval? {
        hibernateDelayMinutes < 0 ? nil : TimeInterval(hibernateDelayMinutes * 60)
    }

    public init(enabled: Bool = true, hibernateDelayMinutes: Int = SleepStewardSettings.defaultDelayMinutes,
                keepAwakeForAgents: Bool = true,
                separateBatterySettings: Bool = false, onPowerAdapterEnabled: Bool = true,
                battery: PowerSourceProfile = PowerSourceProfile(),
                lowBatteryHibernation: Bool = false, lowBatteryPercent: Int = 10,
                batteryFloorPercent: Int = 20, heatGuard: Bool = true, onlyWhileCharging: Bool = false,
                maxAwakeHours: Int = 0, rules: [Rule] = [],
                watchedApps: [WatchedApp] = [], keepScreensOn: Bool = false) {
        self.enabled = enabled
        self.hibernateDelayMinutes = SleepStewardSettings.clampDelay(hibernateDelayMinutes)
        self.keepAwakeForAgents = keepAwakeForAgents
        self.separateBatterySettings = separateBatterySettings
        self.onPowerAdapterEnabled = onPowerAdapterEnabled
        self.battery = battery
        self.lowBatteryHibernation = lowBatteryHibernation
        self.lowBatteryPercent = SleepStewardSettings.clampPercent(lowBatteryPercent)
        self.batteryFloorPercent = batteryFloorPercent <= SleepStewardSettings.noBatteryFloor
            ? SleepStewardSettings.noBatteryFloor : SleepStewardSettings.clampPercent(batteryFloorPercent)
        self.heatGuard = heatGuard
        self.onlyWhileCharging = onlyWhileCharging
        self.maxAwakeHours = min(max(0, maxAwakeHours), SleepStewardSettings.maxAwakeHoursLimit)
        self.rules = Array(rules.prefix(SleepStewardSettings.maxRules))
        self.watchedApps = Array(watchedApps.prefix(SleepStewardSettings.maxWatchedApps))
        self.keepScreensOn = keepScreensOn
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, hibernateDelayMinutes, keepAwakeForAgents, separateBatterySettings,
             onPowerAdapterEnabled, battery, lowBatteryHibernation, lowBatteryPercent,
             batteryFloorPercent, heatGuard, onlyWhileCharging, maxAwakeHours, rules, watchedApps,
             keepScreensOn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SleepStewardSettings()
        self.init(
            enabled: try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled,
            hibernateDelayMinutes: try c.decodeIfPresent(Int.self, forKey: .hibernateDelayMinutes) ?? d.hibernateDelayMinutes,
            keepAwakeForAgents: try c.decodeIfPresent(Bool.self, forKey: .keepAwakeForAgents) ?? d.keepAwakeForAgents,
            separateBatterySettings: try c.decodeIfPresent(Bool.self, forKey: .separateBatterySettings) ?? d.separateBatterySettings,
            onPowerAdapterEnabled: try c.decodeIfPresent(Bool.self, forKey: .onPowerAdapterEnabled) ?? d.onPowerAdapterEnabled,
            battery: try c.decodeIfPresent(PowerSourceProfile.self, forKey: .battery) ?? d.battery,
            lowBatteryHibernation: try c.decodeIfPresent(Bool.self, forKey: .lowBatteryHibernation) ?? d.lowBatteryHibernation,
            lowBatteryPercent: try c.decodeIfPresent(Int.self, forKey: .lowBatteryPercent) ?? d.lowBatteryPercent,
            batteryFloorPercent: try c.decodeIfPresent(Int.self, forKey: .batteryFloorPercent) ?? d.batteryFloorPercent,
            heatGuard: try c.decodeIfPresent(Bool.self, forKey: .heatGuard) ?? d.heatGuard,
            onlyWhileCharging: try c.decodeIfPresent(Bool.self, forKey: .onlyWhileCharging) ?? d.onlyWhileCharging,
            maxAwakeHours: try c.decodeIfPresent(Int.self, forKey: .maxAwakeHours) ?? d.maxAwakeHours,
            rules: try c.decodeIfPresent([Rule].self, forKey: .rules) ?? d.rules,
            watchedApps: try c.decodeIfPresent([WatchedApp].self, forKey: .watchedApps) ?? d.watchedApps,
            keepScreensOn: try c.decodeIfPresent(Bool.self, forKey: .keepScreensOn) ?? d.keepScreensOn)
    }

    /// A hibernation delay between `never` and `maxDelayMinutes`.
    public static func clampDelay(_ minutes: Int) -> Int {
        min(max(minutes, never), maxDelayMinutes)
    }

    /// A battery percentage between 5 and 50.
    public static func clampPercent(_ percent: Int) -> Int {
        min(max(percent, 5), 50)
    }

    /// Behavior on the given power source.
    public func profile(onPowerAdapter: Bool) -> PowerSourceProfile {
        guard separateBatterySettings else {
            return PowerSourceProfile(enabled: true, hibernateDelayMinutes: hibernateDelayMinutes)
        }
        return onPowerAdapter
            ? PowerSourceProfile(enabled: onPowerAdapterEnabled, hibernateDelayMinutes: hibernateDelayMinutes)
            : battery
    }
}

/// Where the daemon stands in the sleep / delayed hibernation cycle.
public enum PowerPhase: String, Codable, Sendable {
    /// Awake, or asleep without a pending hibernation.
    case idle
    /// Asleep with the lid closed; a wake is scheduled to hibernate.
    case awaitingHibernation
    /// `hibernatemode 25` is set and the Mac is going (or went) into hibernation.
    case hibernating
}

/// State persisted by the daemon so that a restart can clean up after itself.
public struct PersistedState: Codable, Equatable, Sendable {
    public var phase: PowerPhase
    /// Wake scheduled by the daemon with `IOPMSchedulePowerEvent`, if any.
    public var pendingWake: Date?
    /// `hibernatemode` value before the daemon changed it; nil when unchanged.
    public var savedHibernateMode: Int?
    /// Sleep Steward set `pmset disablesleep 1` to stay awake for agents (nil in files from 0.1).
    public var sleepDisabledBySleepSteward: Bool?

    public init(phase: PowerPhase = .idle, pendingWake: Date? = nil, savedHibernateMode: Int? = nil,
                sleepDisabledBySleepSteward: Bool? = nil) {
        self.phase = phase
        self.pendingWake = pendingWake
        self.savedHibernateMode = savedHibernateMode
        self.sleepDisabledBySleepSteward = sleepDisabledBySleepSteward
    }
}

/// A "Stay awake" session started from the menu (spec C1).
public struct StayAwakeSession: Codable, Equatable, Sendable {
    public var started: Date
    /// nil = until turned off.
    public var until: Date?

    public init(started: Date, until: Date?) {
        self.started = started
        self.until = until
    }
}

/// Snapshot sent to the app over XPC.
public struct DaemonStatus: Codable, Equatable, Sendable {
    public var version: String
    public var settings: SleepStewardSettings
    public var phase: PowerPhase
    public var pendingWake: Date?
    public var lidClosed: Bool
    /// `pmset disablesleep 1` (or similar) prevents any sleep.
    public var sleepDisabled: Bool
    public var hibernateMode: Int?
    // Added after 0.1; optional so that an older daemon's reply still decodes.
    /// `sleepDisabled` was set by Sleep Steward itself, to stay awake for agents.
    public var sleepDisabledBySleepSteward: Bool?
    /// AI agent sessions currently counted as working.
    public var agents: [AgentSessionInfo]?
    /// The lid is closed and the Mac stays awake (agents, apps, session or rule).
    public var keepingAwake: Bool?
    public var onPowerAdapter: Bool?
    public var batteryPercent: Int?
    /// Why Sleep Steward did or did not force sleep the last time the lid closed.
    public var lastLidDecision: String?
    /// The "Stay awake" session, if one runs.
    public var session: StayAwakeSession?
    /// Recent notices, oldest first (spec H5).
    public var notices: [Notice]?
    /// The daemon sees the app running (it is inactive otherwise).
    public var appRunning: Bool?
    /// What closing the lid does now, sessions and agents aside, with the rule that applies
    /// (spec D1). nil while Sleep Steward is off or inactive.
    public var lidPlan: LidPlan?
    /// The watched apps and whether they work (spec C5).
    public var apps: [WatchedAppActivity]?
    /// An idle-sleep assertion is held (session, or agents and apps with the lid open).
    public var idleSleepPrevented: Bool?
    /// The `hibernatemode` Sleep Steward saved before changing it and must put back; nil when
    /// Sleep Steward has not changed it (a mode the person chose is theirs).
    public var hibernateModeToRestore: Int?

    public init(version: String, settings: SleepStewardSettings, phase: PowerPhase, pendingWake: Date?,
                lidClosed: Bool, sleepDisabled: Bool, hibernateMode: Int?,
                sleepDisabledBySleepSteward: Bool? = nil, agents: [AgentSessionInfo]? = nil,
                keepingAwake: Bool? = nil, onPowerAdapter: Bool? = nil, batteryPercent: Int? = nil,
                lastLidDecision: String? = nil, appRunning: Bool? = nil, session: StayAwakeSession? = nil,
                notices: [Notice]? = nil, lidPlan: LidPlan? = nil,
                apps: [WatchedAppActivity]? = nil, idleSleepPrevented: Bool? = nil,
                hibernateModeToRestore: Int? = nil) {
        self.version = version
        self.settings = settings
        self.phase = phase
        self.pendingWake = pendingWake
        self.lidClosed = lidClosed
        self.sleepDisabled = sleepDisabled
        self.hibernateMode = hibernateMode
        self.sleepDisabledBySleepSteward = sleepDisabledBySleepSteward
        self.agents = agents
        self.keepingAwake = keepingAwake
        self.onPowerAdapter = onPowerAdapter
        self.batteryPercent = batteryPercent
        self.lastLidDecision = lastLidDecision
        self.session = session
        self.notices = notices
        self.appRunning = appRunning
        self.lidPlan = lidPlan
        self.apps = apps
        self.idleSleepPrevented = idleSleepPrevented
        self.hibernateModeToRestore = hibernateModeToRestore
    }

    // JSON keys are part of the XPC contract with older apps and daemons: `keepingAwake` keeps
    // its first name.
    private enum CodingKeys: String, CodingKey {
        case version, settings, phase, pendingWake, lidClosed, sleepDisabled, hibernateMode,
             sleepDisabledBySleepSteward, agents, onPowerAdapter, batteryPercent, lastLidDecision,
             session, notices, appRunning, lidPlan, apps, idleSleepPrevented, hibernateModeToRestore
        case keepingAwake = "keepingAwakeForAgents"
    }

    /// The status as JSON for XPC; empty when encoding fails (the app then reads no status).
    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    public static func decode(_ data: Data) -> DaemonStatus? {
        try? JSONDecoder().decode(DaemonStatus.self, from: data)
    }
}

public enum SleepStewardVersion {
    /// Marketing version of the running build (`VERSION` in scripts/build-app.sh), read from
    /// the app bundle that holds this executable: the app and the daemon both run from
    /// `SleepSteward.app/Contents/MacOS`. "0.0.0" outside a bundle (development runs, tests).
    public static let current = version(ofExecutable: Bundle.main.executableURL) ?? "0.0.0"

    static func version(ofExecutable executable: URL?) -> String? {
        guard let executable else { return nil }
        let contents = executable.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent()
        let info = NSDictionary(contentsOf: contents.appendingPathComponent("Info.plist"))
        return info?["CFBundleShortVersionString"] as? String
    }
}

/// macOS `hibernatemode` values used by Sleep Steward.
public enum HibernateMode {
    /// macOS default: 3 on portables (sleep to RAM, write a hibernation image as a backup), 0 on
    /// desktops (no image), per `man pmset`.
    public static func `default`(portable: Bool = isPortable) -> Int { portable ? 3 : 0 }
    /// A Mac with an internal battery: the way macOS tells portables from desktops.
    public static var isPortable: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return true }
        return list.contains {
            (IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any])?[kIOPSTypeKey] as? String
                == kIOPSInternalBatteryType
        }
    }
    /// Write the image and power off memory: real hibernation.
    public static let hibernate = 25
}

extension SleepStewardSettings {
    /// The settings for the unified log, which other accounts may read: every value but the
    /// watched apps, whose names and paths are replaced by their count.
    public var logDescription: String {
        var shown = self
        shown.watchedApps = []
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = (try? encoder.encode(shown)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return "\(json) watchedApps: \(watchedApps.count)"
    }
}
