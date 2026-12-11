// Sleep Steward privileged daemon: sleep on lid close, delayed hibernation, XPC service for the app.
//
// Normally started by launchd (registered by the app with SMAppService.daemon).
// For manual testing, run it as root in a terminal:
//   sudo SleepStewardDaemon --foreground [--delay-seconds N] [--simulate-agent SECONDS]
// (--simulate-agent: pretend an AI agent works for that long, to test keep-awake without hooks.)
// Other commands: --restore-defaults (undo hibernatemode, cancel Sleep Steward wakes, delete its files),
// --status.

import Foundation
import IOKit.ps
import notify
import SystemConfiguration
import SleepStewardShared

/// Glue between the IOKit monitor, the state machine, persistence and XPC. Main queue only.
final class DaemonService {
    let store: FileStore
    let power = SystemPower()
    let controller: PowerController
    let agents = AgentMonitor()
    let apps = AppMonitor()
    private(set) var settings: SleepStewardSettings
    private(set) var sleepLog: [SleepEvent]
    /// Boot, stop and app starts, kept between runs (`BootHistory`).
    private var journalState: JournalState
    private var hibernateModes = HibernateModeWatch()
    private var lastOnPowerAdapter: Bool?
    /// The app process that said it was quitting (`appEvent`), so that its end is not journaled as
    /// unexpected.
    private var appQuitting: pid_t = 0
    /// A `sleepPrevented` event was written for the current idle stretch.
    private var sleepPreventedNoted = false
    /// A `pmset -g log` read is planned (`readPowerLog`).
    private var powerLogReadPending = false
    /// The code this process was started from (`DaemonTakeover`).
    private let launchIdentity = SelfUpdate.identity(of: SelfUpdate.executablePath)
    private var restarting = false

    init(store: FileStore, delayOverride: TimeInterval?) {
        self.store = store
        settings = store.loadSettings()
        sleepLog = store.loadSleepLog()
        journalState = store.loadJournalState()
        controller = PowerController(settings: settings, effects: power, store: store, log: Log.info)
        controller.delayOverride = delayOverride
        controller.record = { [unowned self] kind, detail in self.record(kind, detail) }
        power.onSetHibernateMode = { [unowned self] mode in self.hibernateModes.setBySleepSteward(mode) }
        controller.onAppUnresponsive = { [unowned self] in self.updateApps() }
        agents.onChange = { [unowned self] working in
            self.controller.agentsChanged(working: working)
            self.controller.reevaluate(trigger: "agent check")
        }
        apps.onChange = { [unowned self] working in
            self.controller.appsChanged(working: working)
            self.controller.reevaluate(trigger: "app check")
        }
    }

    /// Watch the chosen apps only while Sleep Steward is on and the app runs.
    func updateApps() {
        apps.update(watched: settings.watchedApps, active: settings.enabled && controller.appRunning)
    }

    private var appWatcher: DispatchSourceProcess?
    private var appPID: pid_t = 0
    /// The user the watched app runs as.
    private var appUser: UInt32?

    /// See `CallerPolicy`.
    func mayControl(_ caller: UInt32) -> Bool {
        CallerPolicy.mayControl(caller: caller, consoleUser: Self.consoleUser(), appUser: appUser)
    }

    /// The user at the screen, nil at the login window.
    private static func consoleUser() -> UInt32? {
        var uid: uid_t = 0
        guard let name = SCDynamicStoreCopyConsoleUser(nil, &uid, nil) as String?,
              name != "loginwindow" else { return nil }
        return uid
    }

    /// The app polls its status: watch its process, and stay inactive once it ends.
    func appConnected(pid: pid_t, user: UInt32) {
        if pid == appPID, appWatcher != nil {
            return
        }
        appWatcher?.cancel()
        appPID = pid
        appUser = user
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in
            guard let self, self.appPID == pid else { return }
            Log.info("app process \(pid) ended")
            self.record(.appQuit, self.appQuitting == pid ? nil : SleepLog.unexpected)
            self.appQuitting = 0
            self.appWatcher?.cancel()
            self.appWatcher = nil
            self.appPID = 0
            self.appUser = nil
            self.controller.setAppRunning(false)
            self.updateApps()
        }
        source.resume()
        appWatcher = source
        // The process may have ended before the watch started.
        if kill(pid, 0) != 0, errno == ESRCH {
            source.cancel()
            appWatcher = nil
            appPID = 0
            appUser = nil
            controller.setAppRunning(false)
            updateApps()
            return
        }
        Log.info("app process \(pid) connected")
        appStarted(pid: pid)
        controller.setAppRunning(true)
        updateApps()
        restartIfUpdated()
    }

    /// A new app process may come from an update: when a newer daemon of the same team is on
    /// disk, restore normal sleep and exit so that launchd starts it (`DaemonTakeover`).
    private func restartIfUpdated() {
        guard !restarting, let team = launchIdentity?.teamID else { return }
        let path = SelfUpdate.executablePath
        // Nil while an update is being copied: the next app launch looks again.
        guard let onDisk = SelfUpdate.identity(of: path), onDisk != launchIdentity else { return }
        let valid = SelfUpdate.isValidDaemon(at: path, team: team)
        guard DaemonTakeover.shouldRestart(running: launchIdentity, onDisk: onDisk, onDiskValid: valid) else {
            Log.error("daemon on disk changed but is not a valid build of team \(team): keeping this one")
            return
        }
        restarting = true
        stopping()
        Log.info("a new daemon build is installed (\(onDisk.cdhash)): restoring state and exiting for launchd to start it")
        // Let the pending reply reach the app first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.controller.stop()
            exit(0)
        }
    }

    /// Only the watched app counts. A stuck app that reports again makes Sleep Steward active.
    func appHeartbeat(pid: pid_t) {
        guard pid > 0, pid == appPID else { return }
        let wasRunning = controller.appRunning
        controller.appHeartbeat()
        if controller.appRunning != wasRunning { updateApps() }
    }

    func externalDisplayChanged(_ connected: Bool) {
        guard connected != power.externalDisplay else { return }
        power.externalDisplay = connected
        Log.info("external display \(connected ? "connected" : "disconnected")")
        controller.conditionsChanged(trigger: "display changed")
    }

    func record(_ kind: SleepEvent.Kind, _ detail: String?, names: [String]? = nil, at date: Date = Date()) {
        if kind == .wake, let index = KernelSleep.unslept(in: sleepLog, lastSleep: KernelSleep.last()) {
            // "Will sleep" then "did wake" without a sleep: neither goes in the journal.
            Log.info("journal: no sleep since \(sleepLog[index].date), sleep and wake left out")
            sleepLog.remove(at: index)
            store.saveSleepLog(sleepLog)
            return
        }
        let battery = SystemPower.battery()
        // A Mac without a lid: nothing to say about it.
        let portable = kind != .wake || HibernateMode.isPortable
        let reason = kind == .wake ? power.wakeReason : nil
        let event = SleepEvent(date: date, kind: kind, batteryPercent: battery.percent,
                               onPowerAdapter: battery.onPowerAdapter, detail: portable ? detail : nil,
                               wakeReason: portable || reason != .lid ? reason?.rawValue : nil,
                               thermal: ThermalLevel.current.rawValue, names: names)
        sleepLog = SleepLog.appending(event, to: sleepLog)
        store.saveSleepLog(sleepLog)
        if kind == .wake || kind == .displaysOn { readPowerLog() }
    }

    /// An event that happened earlier (startup, shutdown): no battery or heat of now.
    private func recordPast(_ event: BootHistory.Event) {
        sleepLog = SleepLog.appending(SleepEvent(date: event.date, kind: event.kind, detail: event.detail), to: sleepLog)
        store.saveSleepLog(sleepLog)
    }

    // MARK: Journal sources added in 1.1.0

    /// At start: the startup and shutdown since the previous run, or a crash of the daemon.
    func journalBoot() {
        guard let boot = SystemPower.bootTime() else { return }
        for event in BootHistory.events(boot: boot, previousBoot: journalState.boot,
                                        stoppedAt: journalState.stoppedAt, now: Date()) {
            Log.info("journal: \(event.kind.rawValue) \(event.detail ?? "")")
            recordPast(event)
        }
        if journalState.boot.map({ abs($0.timeIntervalSince(boot)) >= 5 }) ?? true { journalState.appPID = nil }
        journalState.boot = boot
        journalState.stoppedAt = nil
        store.saveJournalState(journalState)
        lastOnPowerAdapter = SystemPower.battery().onPowerAdapter
        hibernateModes = HibernateModeWatch(known: Self.powerSetting("Hibernate Mode"))
    }

    /// Told to stop (SIGTERM at shutdown or uninstall, update): the next start knows it.
    func stopping() {
        journalState.stoppedAt = Date()
        store.saveJournalState(journalState)
    }

    /// A new app process: journal its start, and an update when its version changed.
    private func appStarted(pid: pid_t) {
        guard journalState.appPID != pid else { return }
        let version = Self.appVersion()
        let updated = version != nil && journalState.appVersion != nil && version != journalState.appVersion
        record(.appLaunched, updated ? SleepLog.updated : nil, names: version.map { [$0] })
        journalState.appPID = pid
        if let version { journalState.appVersion = version }
        store.saveJournalState(journalState)
    }

    /// The version of the app this daemon belongs to, read from disk (it changes on update).
    private static func appVersion() -> String? {
        guard let app = XPCServer.containingAppURL(),
              let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }

    /// What the app saw (screens, lock), or that it quits.
    func appEvent(_ event: AppJournalEvent, pid: pid_t) {
        if event.kind == .appQuit {
            appQuitting = pid
            return
        }
        guard SleepEvent.appJournalKinds.contains(event.kind) else {
            Log.error("app event \(event.kind.rawValue) refused")
            return
        }
        let names = event.names.map { $0.prefix(8).map { String($0.prefix(200)) } }
        // When the app saw it, if plausible: its message may come late.
        let now = Date()
        let date = event.date.flatMap { $0 > now.addingTimeInterval(-600) && $0 <= now ? $0 : nil } ?? now
        record(event.kind, nil, names: names, at: date)
    }

    func powerSourceChanged() {
        let onAdapter = SystemPower.battery().onPowerAdapter
        defer { lastOnPowerAdapter = onAdapter }
        guard let last = lastOnPowerAdapter, last != onAdapter else { return }
        record(onAdapter ? .adapterConnected : .adapterDisconnected, nil)
    }

    /// macOS published other power settings (`pmset`).
    func powerSettingsChanged() {
        guard let mode = Self.powerSetting("Hibernate Mode"),
              let (old, new) = hibernateModes.observed(mode) else { return }
        Log.info("hibernatemode changed from \(old) to \(new) by something else")
        record(.hibernateModeChanged, nil, names: [String(old), String(new)])
    }

    static let powerSettingsKey = "State:/IOKit/PowerManagement/CurrentSettings"

    /// A value of the power settings in use, as macOS publishes them (no `pmset` process).
    static func powerSetting(_ key: String) -> Int? {
        guard let settings = SCDynamicStoreCopyValue(nil, powerSettingsKey as CFString) as? [String: Any] else { return nil }
        return (settings[key] as? NSNumber)?.intValue
    }

    /// Every minute: apps that keep the Mac from its idle sleep, once per idle stretch.
    func checkSleepPrevented() {
        guard let idle = power.userIdleTime(), let minutes = Self.powerSetting("System Sleep Timer"), minutes > 0
        else { return }
        let delay = TimeInterval(minutes * 60)
        guard idle >= delay else {
            sleepPreventedNoted = false
            return
        }
        // Sleep Steward itself keeps the Mac awake, or the lid is closed (Sleep Steward's own decision).
        guard !sleepPreventedNoted, idle >= delay + 60, controller.appRunning, !power.isLidClosed(),
              !controller.idleSleepPrevented, !controller.keepingAwake,
              controller.state.sleepDisabledBySleepSteward != true else { return }
        let apps = SystemPower.appsPreventingIdleSleep(except: [getpid(), appPID])
        guard !apps.isEmpty else { return }
        sleepPreventedNoted = true
        record(.sleepPrevented, nil, names: apps)
    }

    /// Shortly after a full wake or the screens turning on: from `pmset -g log`, the real dates
    /// of sleeps and screens, the sleep causes, resumed from disk or memory, the dark wakes and
    /// the wake cause (read away from the main queue: about a second of CPU).
    private func readPowerLog(attempt: Int = 1) {
        guard attempt > 1 || !powerLogReadPending else { return }
        powerLogReadPending = true
        let since = PowerLogAnnotation.since(sleepLog, now: Date())
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 15) {
            let (status, output) = SystemPower.pmset(["-g", "log"])
            let lines = status == 0 ? PowerLog.lines(output, from: since.addingTimeInterval(-600)) : []
            DispatchQueue.main.async {
                let pids = Set(self.power.sleepNowPIDs + [getpid()])
                let complete = PowerLogAnnotation.apply(to: &self.sleepLog, lines: lines, since: since,
                                                        hasLid: HibernateMode.isPortable) {
                    SleepCause.from($0, sleepStewardPIDs: pids, processPath: SystemPower.processPath)
                }
                self.store.saveSleepLog(self.sleepLog)
                if !complete, attempt < 3 {
                    self.readPowerLog(attempt: attempt + 1)
                } else {
                    self.powerLogReadPending = false
                }
            }
        }
    }

    func apply(_ newSettings: SleepStewardSettings) {
        guard newSettings != settings else { return }
        settings = newSettings
        store.saveSettings(newSettings)
        controller.apply(settings: newSettings)
        updateApps()
        Log.info("settings: \(newSettings.logDescription)")
    }

    /// Uninstall: macOS defaults back, then delete the daemon's files.

    func restoreDefaults() {
        agents.reset()
        controller.agentsChanged(working: false)
        apps.update(watched: [], active: false)
        controller.restoreDefaults()
        settings = controller.settings
        store.removeAll()
        Log.info("removed \(store.directory.path)")
    }

    func status() -> DaemonStatus {
        let context = power.powerContext()
        return DaemonStatus(
            version: SleepStewardVersion.current, settings: settings, phase: controller.state.phase,
            pendingWake: controller.state.pendingWake, lidClosed: power.isLidClosed(),
            sleepDisabled: power.sleepDisabled,
            // The power settings store, read without a process; `pmset -g` only if it is missing.
            hibernateMode: Self.powerSetting("Hibernate Mode") ?? power.currentHibernateMode(),
            sleepDisabledBySleepSteward: controller.state.sleepDisabledBySleepSteward == true,
            agents: agents.tracker.sessions, keepingAwake: controller.keepingAwake,
            onPowerAdapter: context.onPowerAdapter, batteryPercent: context.batteryPercent,
            lastLidDecision: controller.lastLidDecision, appRunning: controller.appRunning, session: controller.session,
            notices: controller.notices, lidPlan: controller.currentPlan, apps: apps.tracker.activity,
            idleSleepPrevented: controller.idleSleepPrevented,
            hibernateModeToRestore: controller.state.savedHibernateMode)
    }
}

let arguments = CommandLine.arguments
func argumentValue(_ name: String) -> String? {
    guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

let foreground = arguments.contains("--foreground")
Log.mirrorToStdout = foreground || arguments.contains("--restore-defaults") || arguments.contains("--status")

guard getuid() == 0 else {
    FileHandle.standardError.write(Data("SleepStewardDaemon must run as root (sudo).\n".utf8))
    exit(1)
}

let delayOverride = argumentValue("--delay-seconds").flatMap(TimeInterval.init)
let service = DaemonService(store: FileStore(), delayOverride: delayOverride)

if arguments.contains("--restore-defaults") {
    service.restoreDefaults()
    exit(0)
}
if arguments.contains("--status") {
    let status = service.status()
    print(String(decoding: status.encoded(), as: UTF8.self))
    print("own scheduled events: \(SystemPower.ownScheduledEvents())")
    exit(0)
}

// The build of the enclosing app, to tell which one launchd runs after an update.
let build = XPCServer.containingAppURL().flatMap { Bundle(url: $0)?.infoDictionary?["CFBundleVersion"] as? String }
Log.info("SleepStewardDaemon \(SleepStewardVersion.current) (build \(build ?? "?")) starting (pid \(getpid()), foreground=\(foreground))")
Log.info("settings: enabled=\(service.settings.enabled) delay=\(service.settings.hibernateDelayMinutes) min"
         + " agents=\(service.controller.settings.keepAwakeForAgents)"
         + (delayOverride.map { ", delay override \(Int($0)) s" } ?? ""))
if service.power.sleepDisabled {
    Log.error("SleepDisabled is set (pmset disablesleep 1): lid close cannot put the Mac to sleep")
}

service.journalBoot()
service.controller.start()
// Inactive until the app connects (in the foreground test mode there is no app).
if foreground {
    service.updateApps()
} else {
    service.controller.setAppRunning(false)
}

let monitor = PowerEventMonitor()
monitor.onLidChange = { closed in
    Log.info("lid \(closed ? "closed" : "open") (\(service.power.wakeDescription))")
    service.controller.lidChanged(closed: closed)
}
monitor.onWillSleep = {
    Log.info("power: will sleep")
    service.controller.systemWillSleep()
}
monitor.onDidWake = {
    Log.info("power: has powered on, lid closed=\(service.power.isLidClosed()) \(service.power.wakeDescription)")
    service.controller.systemDidWake(fullWake: service.power.isFullWake)
}
guard monitor.start() else {
    Log.error("cannot register for power notifications")
    exit(1)
}

// Power adapter plugged in or unplugged (rules, battery profile, safety guards).
var powerSourceToken: Int32 = 0
notify_register_dispatch(kIOPSNotifyPowerSource, &powerSourceToken, .main) { _ in
    Log.info("power source changed, on adapter=\(SystemPower.battery().onPowerAdapter)")
    service.powerSourceChanged()
    service.controller.conditionsChanged(trigger: "power source changed")
}

// Thermal level (heat guard, journal). The first reading also turns on `ProcessInfo`'s
// notification.
service.controller.thermalChanged(ThermalLevel.current)
var thermalToken: Int32 = 0
notify_register_dispatch(ThermalLevel.pressureNotification, &thermalToken, .main) { _ in
    service.controller.thermalChanged(ThermalLevel.current)
}
let thermalObserver = NotificationCenter.default.addObserver(
    forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
    service.controller.thermalChanged(ThermalLevel.current)
}

// `pmset` settings (hibernatemode changed by someone else).
let powerSettingsStore = SCDynamicStoreCreate(nil, "SleepStewardDaemon" as CFString, { _, _, _ in
    DispatchQueue.main.async { service.powerSettingsChanged() }
}, nil)
if let powerSettingsStore {
    SCDynamicStoreSetNotificationKeys(powerSettingsStore, [DaemonService.powerSettingsKey] as CFArray, nil)
    SCDynamicStoreSetDispatchQueue(powerSettingsStore, .main)
}

// External disks, for the journal.
let diskMonitor = DiskMonitor()
diskMonitor.onEvent = { event in
    service.record(event.kind, event.detail, names: [event.name])
}
diskMonitor.start()

// Apps that keep the Mac from its idle sleep.
let sleepPreventedTimer = DispatchSource.makeTimerSource(queue: .main)
sleepPreventedTimer.schedule(deadline: .now() + 60, repeating: 60, leeway: .seconds(10))
sleepPreventedTimer.setEventHandler { service.checkSleepPrevented() }
sleepPreventedTimer.resume()

// Leave the system as it was on SIGTERM (unregister, shutdown) and Ctrl-C.
var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler {
        Log.info("signal \(sig): restoring state and exiting")
        service.stopping()
        service.controller.stop()
        exit(0)
    }
    source.resume()
    signalSources.append(source)
}

if let seconds = argumentValue("--simulate-agent").flatMap(TimeInterval.init) {
    // Test aid: a fake agent session, ended after `seconds` (then the grace period applies).
    let session = "simulated-\(getpid())"
    service.agents.handle(AgentHookMessage(agent: .claude, event: "UserPromptSubmit", sessionID: session))
    Log.info("simulated agent working for \(Int(seconds)) s")
    DispatchQueue.main.asyncAfter(wallDeadline: .now() + seconds) {
        Log.info("simulated agent: turn ended")
        service.agents.handle(AgentHookMessage(agent: .claude, event: "Stop", sessionID: session))
    }
}

var xpcServer: XPCServer?
if !foreground {
    xpcServer = XPCServer(service: service)
    xpcServer?.start()
}

dispatchMain()
