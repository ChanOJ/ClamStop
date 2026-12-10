// "What keeps my Mac awake?" (spec H2): macOS's power assertions, one line per app, and
// Sleep Steward's own reasons in words. Pure logic: the app reads the assertions and the processes.

import SleepStewardShared
import Foundation

/// One power assertion, as `IOPMCopyAssertionsByProcess` gives it.
public struct PowerAssertion: Equatable, Sendable {
    /// The process it is for: the one on whose behalf it was taken, if any (sound played by
    /// `coreaudiod` for an app), otherwise the one that holds it.
    public var pid: Int32
    /// macOS's "true type", such as `PreventUserIdleSystemSleep`.
    public var type: String
    /// The technical name its owner gave it. It can hold a video title or a file name.
    public var name: String
    public var since: Date

    public init(pid: Int32, type: String, name: String, since: Date) {
        self.pid = pid
        self.type = type
        self.name = name
        self.since = since
    }
}

/// A process: its name as macOS reports it, and the path of its executable when readable.
public struct ProcessIdentity: Equatable, Sendable {
    public var name: String
    public var path: String?
    /// The app's name as macOS shows it (`NSRunningApplication.localizedName`): a Safari web app
    /// runs as "Web App" but is called after its site ("YT Music").
    public var appName: String?

    public init(name: String, path: String?, appName: String? = nil) {
        self.name = name
        self.path = path
        self.appName = appName
    }

    /// The outermost app bundle around the executable: helpers belong to their app.
    public var appBundlePath: String? {
        guard let path, let end = path.range(of: ".app/") else { return nil }
        return String(path[..<end.lowerBound]) + ".app"
    }

    /// Part of macOS rather than something the user runs.
    public var isSystem: Bool {
        guard let path, !path.isEmpty else { return true }
        // Command-line tools such as `caffeinate` (/usr/bin) are run by the user or their apps.
        return path.contains("/System/Library/") || path.hasPrefix("/usr/libexec/") || path.hasPrefix("/usr/sbin/")
            || path.hasPrefix("/sbin/") || path.hasPrefix("/Library/Apple/System/")
    }
}

public struct AwakeList: Equatable, Sendable {
    /// An app, a command or a macOS service that holds sleep off.
    public struct Holder: Equatable, Sendable, Identifiable {
        public var name: String
        public var appBundlePath: String?
        public var keepsMac: Bool
        public var keepsScreen: Bool
        /// The oldest of its requests.
        public var since: Date
        /// The assertions' technical names, without repeats.
        public var details: [String]

        public var id: String { appBundlePath ?? name }

        public init(name: String, appBundlePath: String?, keepsMac: Bool, keepsScreen: Bool, since: Date,
                    details: [String]) {
            self.name = name
            self.appBundlePath = appBundlePath
            self.keepsMac = keepsMac
            self.keepsScreen = keepsScreen
            self.since = since
            self.details = details
        }
    }

    /// Why Sleep Steward itself holds sleep off.
    public enum SleepStewardReason: Equatable, Sendable {
        case session(since: Date, until: Date?)
        case agents(names: [String], since: Date)
        case apps(names: [String])
        case rule
    }

    public var sleepSteward: [SleepStewardReason]
    public var apps: [Holder]
    public var system: [Holder]
    /// Apps, and the macOS services of `countedServices`, that keep the Mac itself awake (not only
    /// the screen), oldest first: the menu bar icon and the menu header name them.
    public var blockers: [Holder]
    /// `pmset disablesleep 1` that the service does not report as Sleep Steward's own (unknown while it
    /// does not answer).
    public var sleepDisabledElsewhere: Bool
    /// `pmset disablesleep 1` held by Sleep Steward itself: while it lasts, macOS greys out the Sleep
    /// item of the Apple menu.
    public var sleepDisabledBySleepSteward: Bool

    public var isEmpty: Bool { sleepSteward.isEmpty && apps.isEmpty && system.isEmpty && !sleepDisabledElsewhere }

    public init(sleepSteward: [SleepStewardReason] = [], apps: [Holder] = [], system: [Holder] = [],
                blockers: [Holder] = [], sleepDisabledElsewhere: Bool = false,
                sleepDisabledBySleepSteward: Bool = false) {
        self.sleepSteward = sleepSteward
        self.apps = apps
        self.system = system
        self.blockers = blockers
        self.sleepDisabledElsewhere = sleepDisabledElsewhere
        self.sleepDisabledBySleepSteward = sleepDisabledBySleepSteward
    }

    /// Assertion types that keep the Mac, or the screen, from sleeping on its own. The others
    /// (key presses, background tasks, mounted disks) are left out.
    static let macTypes: Set<String> = ["PreventUserIdleSystemSleep", "PreventSystemSleep", "NoIdleSleepAssertion"]
    static let screenTypes: Set<String> = ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"]

    /// The only macOS services counted in `blockers`: a Time Machine backup. The others hold
    /// sleep off for a moment as part of their work (Handoff, Contacts sync, background
    /// downloads, powerd while a screen is on) and stay listed in the window only (owner's
    /// choice, 2026-12-08). A macOS helper working for an app counts as that app.
    static let countedServices: Set<String> = ["backupd", "backupd-helper"]

    /// Sleep Steward's processes: their assertions show as Sleep Steward's reasons instead.
    static let ownProcesses: Set<String> = ["Sleep Steward", "SleepStewardDaemon"]

    /// Readable names for the macOS services met most often.
    static let systemNames: [String: String] = [
        "backupd": "Time Machine backup", "backupd-helper": "Time Machine backup",
        "sharingd": "Handoff and sharing", "powerd": "Power management",
        "coreaudiod": "Sound", "AddressBookSourceSync": "Contacts sync",
        "runningboardd": "Widgets and app extensions", "mds": "Spotlight", "mds_stores": "Spotlight",
        "mdworker": "Spotlight", "softwareupdated": "Software update", "cloudd": "iCloud",
        "bird": "iCloud Drive",
    ]

    /// `status`: the service's answer, nil when it does not answer.
    public init(assertions: [PowerAssertion], status: DaemonStatus?, sleepDisabled: Bool?,
                identity: (Int32) -> ProcessIdentity) {
        var apps: [String: Holder] = [:]
        var system: [String: Holder] = [:]
        var blockingApps: Set<String> = []
        var blockingSystem: Set<String> = []
        for assertion in assertions {
            let mac = Self.macTypes.contains(assertion.type)
            let screen = Self.screenTypes.contains(assertion.type)
            guard mac || screen else { continue }
            let process = identity(assertion.pid)
            guard !Self.ownProcesses.contains(process.name) else { continue }
            let bundle = process.appBundlePath
            // An app in the Dock counts as an app even when macOS ships it (a Safari web app).
            let isSystem = process.isSystem && process.appName == nil
            let name = Self.displayName(process, isSystem: isSystem)
            // Web apps share one bundle: tell them apart by name.
            let key = isSystem ? name : process.appName.map { (bundle ?? "") + "/" + $0 } ?? bundle ?? name
            var holder = (isSystem ? system : apps)[key]
                ?? Holder(name: name, appBundlePath: isSystem ? nil : bundle, keepsMac: false, keepsScreen: false,
                          since: assertion.since, details: [])
            holder.keepsMac = holder.keepsMac || mac
            holder.keepsScreen = holder.keepsScreen || screen
            holder.since = min(holder.since, assertion.since)
            if !assertion.name.isEmpty, !holder.details.contains(assertion.name) {
                holder.details.append(assertion.name)
            }
            if isSystem { system[key] = holder } else { apps[key] = holder }
            if mac, !isSystem || Self.countedServices.contains(process.name) {
                if isSystem { blockingSystem.insert(key) } else { blockingApps.insert(key) }
            }
        }
        let blockers = apps.filter { blockingApps.contains($0.key) }.map(\.value)
            + system.filter { blockingSystem.contains($0.key) }.map(\.value)
        self.init(sleepSteward: status.map(Self.reasons) ?? [], apps: Self.sorted(apps.values),
                  system: Self.sorted(system.values), blockers: Self.sorted(blockers),
                  sleepDisabledElsewhere: (status?.sleepDisabled ?? sleepDisabled) == true
                      && status?.sleepDisabledBySleepSteward != true,
                  sleepDisabledBySleepSteward: status?.sleepDisabledBySleepSteward == true)
    }

    /// The name shown for a process: a readable service name, the app's Dock name, its bundle's
    /// name, else the process name.
    private static func displayName(_ process: ProcessIdentity, isSystem: Bool) -> String {
        if isSystem { return systemNames[process.name] ?? process.name }
        if let appName = process.appName { return appName }
        if let bundle = process.appBundlePath {
            return ((bundle as NSString).lastPathComponent as NSString).deletingPathExtension
        }
        return process.name
    }

    /// Oldest first.
    private static func sorted(_ holders: some Sequence<Holder>) -> [Holder] {
        holders.sorted { ($0.since, $0.name) < ($1.since, $1.name) }
    }

    static func reasons(_ status: DaemonStatus) -> [SleepStewardReason] {
        var reasons: [SleepStewardReason] = []
        if let session = status.session {
            reasons.append(.session(since: session.started, until: session.until))
        }
        guard status.sleepDisabledBySleepSteward == true || status.keepingAwake == true else { return reasons }
        let agents = status.settings.keepAwakeForAgents ? status.agents ?? [] : []
        if let since = agents.map(\.since).min() {
            var names: [String] = []
            for agent in agents where !names.contains(agent.agent.displayName) {
                names.append(agent.agent.displayName)
            }
            reasons.append(.agents(names: names, since: since))
        }
        let working = (status.apps ?? []).filter(\.holdsTheMac).map(\.name)
        if !working.isEmpty { reasons.append(.apps(names: working)) }
        if reasons.isEmpty { reasons.append(.rule) }
        return reasons
    }
}
