import Foundation
import SleepStewardAppCore
import SleepStewardShared

extension AppModel {
    /// Development aid (`--preview-settings [--tab name] [--on-battery | --single-profile]`, with
    /// `--snapshot`): the settings with sample values and a working agent, without the background
    /// service. `--single-profile`: the same settings on battery, no external display (the
    /// website's and README's screenshot).
    static let previewSettings = CommandLine.arguments.contains("--preview-settings")

    func startSettingsPreview() {
        let singleProfile = CommandLine.arguments.contains("--single-profile")
        let settings = SleepStewardSettings(hibernateDelayMinutes: 60, separateBatterySettings: !singleProfile,
                                        battery: PowerSourceProfile(enabled: true, hibernateDelayMinutes: 15),
                                        lowBatteryHibernation: true, lowBatteryPercent: 10, rules: [
                                            Rule(power: .adapter, display: .connected, action: .stayAwake),
                                            Rule(time: TimeWindow(start: 23 * 60, end: 7 * 60), action: .sleep,
                                                 hibernateDelayMinutes: 0),
                                        ], watchedApps: [
                                            WatchedApp(name: "HandBrake", bundlePath: "/Applications/HandBrake.app"),
                                            WatchedApp(name: "ffmpeg", executables: ["ffmpeg"]),
                                            // An AI app, shown with the agents.
                                            WatchedApp(name: "Ollama", bundlePath: "/Applications/Ollama.app",
                                                       executables: ["ollama"]),
                                        ])
        let onBattery = CommandLine.arguments.contains("--on-battery")
        // `--preview-session`: a Stay Awake session of 30 minutes running (menu, header).
        let session = CommandLine.arguments.contains("--preview-session")
            ? StayAwakeSession(started: Date() - 600, until: Date() + 1800) : nil
        var status = DaemonStatus(
            version: SleepStewardVersion.current, settings: settings, phase: .idle, pendingWake: nil, lidClosed: false,
            sleepDisabled: true, hibernateMode: 3, sleepDisabledBySleepSteward: true,
            agents: [AgentSessionInfo(agent: .claude, since: Date(), finishing: false, subagents: 0)],
            keepingAwake: false, onPowerAdapter: !onBattery, batteryPercent: 76, lastLidDecision: nil,
            lidPlan: settings.lidPlan(for: PowerContext(onPowerAdapter: !onBattery,
                                                        externalDisplay: !onBattery && !singleProfile)),
            apps: zip(settings.watchedApps, [WatchedAppActivity.State.working, .notRunning, .idle]).map {
                WatchedAppActivity(id: $0.id, name: $0.name, state: $1)
            })
        status.session = session
        // `--preview-blockers`: no agent or watched app, but other apps keep the Mac awake.
        if CommandLine.arguments.contains("--preview-blockers") {
            status.agents = []
            status.apps = []
            status.sleepDisabled = false
            status.sleepDisabledBySleepSteward = false
            sleepBlockers = [
                AwakeList.Holder(name: "Time Machine backup", appBundlePath: nil, keepsMac: true, keepsScreen: false,
                                 since: Date() - 840, details: []),
                AwakeList.Holder(name: "caffeinate", appBundlePath: nil, keepsMac: true, keepsScreen: false,
                                 since: Date() - 300, details: []),
            ]
        }
        #if APPSTORE
        var shown = status
        shown.settings = settings.limitedToStoreEdition
        shown.agents = []
        shown.apps = []
        shown.sleepDisabled = false
        shown.lidPlan = shown.settings.lidPlan(for: PowerContext(onPowerAdapter: !onBattery,
                                                                 externalDisplay: !onBattery))
        setPreviewStatus(shown)
        #else
        setPreviewStatus(status)
        #endif
        // Development aid: `--edit-rule` shows the rule editor.
        if CommandLine.arguments.contains("--edit-rule") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.ruleDraft = Rule(power: .battery, time: TimeWindow(start: 22 * 60, end: 7 * 60), action: .stayAwake)
            }
        }
        if Edition.current.hasBackgroundService {
            agentHookStates = [.claude: .installed, .codex: .installed, .cursor: .notInstalled]
            heardFromCodex = false  // not the installed app's: the Codex row shows its warning
        }
        let now = Date()
        func event(_ ago: TimeInterval, _ kind: SleepEvent.Kind, _ battery: Int, _ detail: String? = nil,
                   _ wake: WakeReason? = nil, _ thermal: ThermalLevel? = nil, names: [String]? = nil,
                   fromDisk: Bool? = nil, darkWakes: Int? = nil, cause: SleepCause? = nil) -> SleepEvent {
            var event = SleepEvent(date: now - ago, kind: kind, batteryPercent: battery, detail: detail,
                                   wakeReason: wake?.rawValue, thermal: thermal?.rawValue, names: names)
            event.fromDisk = fromDisk
            event.darkWakes = darkWakes
            event.sleepCause = cause?.rawValue
            return event
        }
        sleepLog = [
            event(140_000, .startup, 66),
            event(139_970, .appLaunched, 66, SleepLog.updated, names: [SleepStewardVersion.current]),
            event(136_000, .lidClosed, 64),
            event(135_990, .keptAwake, 64, KeepAwakeReason.agents.rawValue),
            event(133_000, .thermalChanged, 42, ThermalLevel.heavy.rawValue, nil, .heavy),
            event(130_000, .keepAwakeEnded, 19, KeepAwakeEnd.batteryFloor.rawValue, nil, .heavy),
            event(129_990, .sleep, 19, cause: .sleepSteward),
            event(100_000, .lidOpened, 18),
            event(99_999, .wake, 18, SleepLog.wakeLidOpen, .lid, fromDisk: false, darkWakes: 4),
            event(99_990, .screenUnlocked, 18),
            event(99_000, .adapterConnected, 18),
            event(98_030, .hibernateCancelled, 20),
            event(98_000, .diskMounted, 20, names: ["Backup"]),
            event(60_000, .sleepPrevented, 70, names: ["Transmission", "VLC"]),
            event(41_000, .lidClosed, 79),
            event(40_998, .screenLocked, 79),
            event(40_990, .sleep, 79, cause: .lid),
            event(37_410, .wake, 79, SleepLog.wakeLidClosed, .scheduled, fromDisk: false),
            event(37_400, .hibernate, 79),  // shown on the sleep 15 s later
            event(37_385, .sleep, 79, cause: .sleepSteward),
            event(6_660, .lidOpened, 76),
            event(6_659, .wake, 76, SleepLog.wakeLidOpen, .lid, fromDisk: true, darkWakes: 1),
            event(6_650, .diskRemoved, 76, names: ["Backup"]),
            event(6_640, .diskMounted, 76, names: ["Backup"]),
            event(6_600, .screenUnlocked, 76),
            event(3_000, .displayConnected, 76, names: ["DELL S2719DM"]),
            event(1_900, .displaysOff, 75),
            event(1_805, .sleepRequested, 75),
            event(1_800, .sleep, 75, cause: .sleepSteward),
            event(600, .wake, 75, SleepLog.wakeLidOpen, .user, fromDisk: false, darkWakes: 1),
            event(598, .displaysOn, 75),
            event(590, .screenUnlocked, 75),
        ]
        // The Store edition: no hibernation, AI agents or battery floor; it stays awake with the lid
        // closed only with a screen and the adapter, and says when it cannot.
        if !Edition.current.hasBackgroundService {
            sleepLog = [
                event(139_970, .appLaunched, 66, names: [SleepStewardVersion.current]),
                event(136_000, .lidClosed, 64),
                event(135_990, .keptAwake, 64, KeepAwakeReason.session.rawValue),
                event(130_000, .keepAwakeEnded, 64, KeepAwakeEnd.sessionEnded.rawValue),
                event(129_990, .sleep, 64),
                event(100_000, .lidOpened, 63),
                event(99_999, .wake, 63, SleepLog.wakeLidOpen, .lid),
                event(99_000, .adapterConnected, 63),
                event(41_000, .lidClosed, 79),
                event(40_998, .screenLocked, 79),
                event(40_995, .keptAwake, 79, JournalDetail.cannotStayAwake),
                event(40_990, .sleep, 79),
                event(6_660, .lidOpened, 76),
                event(6_659, .wake, 76, SleepLog.wakeLidOpen, .lid),
                event(6_600, .screenUnlocked, 76),
                event(1_900, .displaysOff, 75),
                event(1_805, .sleepRequested, 75),
                event(1_800, .sleep, 75),
                event(600, .wake, 75, SleepLog.wakeLidOpen, .keyboard),
                event(598, .displaysOn, 75),
            ]
        }
    }

    /// Sample values for `--preview-settings --awake`.
    static func previewAwakeList() -> AwakeList {
        let now = Date()
        func holder(_ name: String, _ app: String?, _ ago: TimeInterval, screen: Bool = false,
                    _ detail: String) -> AwakeList.Holder {
            AwakeList.Holder(name: name, appBundlePath: app, keepsMac: !screen, keepsScreen: screen,
                             since: now - ago, details: [detail])
        }
        return AwakeList(
            // No AI agents in the Mac App Store edition.
            sleepSteward: Edition.current.hasBackgroundService
                ? [.session(since: now - 720, until: nil), .agents(names: ["Claude Code"], since: now - 240)]
                : [.session(since: now - 720, until: nil)],
            apps: [holder("Music", "/System/Applications/Music.app", 9360, "Playing audio"),
                   holder("Safari", "/Applications/Safari.app", 600, screen: true, "Video playing"),
                   holder("caffeinate", nil, 20, "caffeinate command-line tool")],
            system: [holder("Time Machine backup", nil, 1800, "Backup Job"),
                     holder("Handoff and sharing", nil, 300, "Handoff")],
            // The sample status holds `disablesleep` itself: the greyed Apple menu is explained.
            sleepDisabledBySleepSteward: Edition.current.hasBackgroundService)
    }
}
