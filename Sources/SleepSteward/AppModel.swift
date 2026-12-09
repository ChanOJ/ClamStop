import AppKit
import Foundation
import ServiceManagement
import SleepStewardAppCore
import SleepStewardShared
import os

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "service")

/// State of the background service as seen by the app.
enum ServiceState: Equatable {
    case checking
    /// Registered and answering over XPC.
    case running
    /// Registered, waiting for approval in System Settings > General > Login Items.
    case requiresApproval
    case notRegistered
    /// The daemon plist is missing: the app does not run from a complete SleepSteward.app bundle.
    case notFound
    /// Registered and approved but not answering.
    case notResponding
}

/// The app's UserDefaults keys: `all` is what uninstall removes, `preferences` what Reset Settings
/// removes.
enum DefaultsKey {
    static let showMenuBarIcon = "showMenuBarIcon"
    static let hasLaunchedBefore = "hasLaunchedBefore"
    /// No longer a setting (audio pause is automatic, spec F1); listed so uninstall removes it.
    static let pauseAudio = "pauseAudioWhileAsleep"
    static let menuBarIconStyle = "menuBarIconStyle"
    /// Date of the newest daemon notice already turned into a notification.
    static let lastNoticeDate = "lastNoticeDate"
    static let skipQuitConfirmation = "skipQuitConfirmation"
    static let showTimeLeft = "showTimeLeftInMenuBar"
    static let animateBadge = "animateMenuBarBadge"
    /// Brightness of the built-in screen to put back, while Sleep Steward has it off.
    static let savedScreenBrightness = "savedScreenBrightness"
    /// "Sleep report" is on (off by default).
    static let sleepReport = "sleepReport"
    /// End of the sleep reported last, so that it is reported once.
    static let lastSleepReport = "lastSleepReport"
    /// Development aid: report sleeps from this many minutes instead of 4 hours.
    static let sleepReportMinimumMinutes = "sleepReportMinimumMinutes"
    /// "Lock the screen when the lid closes" is on (off by default).
    static let lockOnLidClose = "lockOnLidClose"
    /// "Lock the screen when your Mac sleeps" (every sleep; off by default).
    static let lockBeforeSleep = "lockBeforeSleep"
    /// A Codex session was reported since its hook was installed: Codex trusts it.
    static let heardFromCodex = "heardFromCodex"
    /// Hooks to put back at the next launch (`--suspend-agent-hooks`).
    static let suspendedAgentHooks = AgentHookSuspension.defaultsKey
    /// ⌃⌘S and ⇧⌃⌘S from any app (on by default).
    static let keyboardShortcuts = "sleepKeyboardShortcuts"
    /// The warning before the first keychain dialog ("Always Allow") was shown.
    static let keychainWarningShown = "keychainWarningShown"

    /// Every key, removed on uninstall.
    static let all = [showMenuBarIcon, hasLaunchedBefore, pauseAudio, menuBarIconStyle, lastNoticeDate,
                      skipQuitConfirmation, showTimeLeft, animateBadge, savedScreenBrightness, sleepReport,
                      lastSleepReport, sleepReportMinimumMinutes, lockOnLidClose, lockBeforeSleep, keyboardShortcuts,
                      heardFromCodex, suspendedAgentHooks, keychainWarningShown, AppLanguage.key]
    /// The user's choices, removed by "Reset Settings" (the other keys are state, not settings).
    static let preferences = [showMenuBarIcon, menuBarIconStyle, skipQuitConfirmation, showTimeLeft,
                              animateBadge, sleepReport, sleepReportMinimumMinutes, lockOnLidClose, lockBeforeSleep,
                              keyboardShortcuts, AppLanguage.key]
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var serviceState: ServiceState = .checking {
        didSet {
            if serviceState == .running { oldCopiesInTrash = [] }
            // Kept in the log (`notice`), to trace approvals and repairs after the fact.
            guard serviceState != oldValue else { return }
            // The first status arrives just before the state turns to running: the icon state
            // changes here too.
            updateAwakeSince()
            logger.notice("service \(String(describing: self.serviceState), privacy: .public) (registration \(self.daemonService.status.rawValue), refused \(self.registrationDenied))")
        }
    }
    @Published private(set) var status: DaemonStatus? {
        didSet {
            updateAwakeSince()
            turnOnWithoutLid()
        }
    }

    /// A desktop Mac has no lid switch to show (`SleepStewardSettings.enabled`, also the master
    /// switch of agents, watched apps and hibernation): keep it on, in case it was turned off
    /// (settings from a portable, a reset).
    private func turnOnWithoutLid() {
        guard !Mac.hasLid, !Self.previewSettings, let status, !status.settings.enabled,
              !turningOnWithoutLid else { return }
        turningOnWithoutLid = true
        setEnabled(true)
    }
    /// Asked once per launch; also set by the uninstall.
    private var turningOnWithoutLid = false
    /// Removing everything: no hook is put back meanwhile.
    private(set) var uninstalling = false
    /// Since when the Mac is kept awake (menu header), nil while it is not.
    @Published var awakeSince: Date?
    /// Apps and services outside Sleep Steward that keep the Mac awake (menu bar icon, menu header).
    @Published var sleepBlockers: [AwakeList.Holder] = [] {
        didSet { if sleepBlockers != oldValue { updateAwakeSince() } }
    }
    private var sleepBlockersReadAt = Date.distantPast
    @Published var launchAtLogin = false
    /// The "Hibernate now?" alert is on screen.
    var hibernateConfirmationShown = false
    /// The language chosen in General (nil: the system language), and the one this process uses.
    @Published private(set) var appLanguage = AppLanguage.chosen
    let launchLanguage = AppLanguage.chosen
    @Published var errorMessage: String?
    // Kept here rather than in a view's @State: with the Command Line Tools alone, the SwiftUI
    // macro plugin behind @State is missing on recent SDKs, and plain `swift build` must work.
    @Published var confirmUninstall = false
    @Published var confirmReset = false
    /// Uninstall stopped: the background service did not restore the sleep settings.
    @Published var confirmUninstallWithoutRestore = false
    @Published var showLidHelp = false
    // Settings tabs, agents, journal (see AppModel+Settings.swift)
    @Published var settingsTab = SettingsTab.initial
    @Published var showAgentHelp = false
    @Published var showCodexHelp = false
    /// Until then, the Codex row warns that Codex runs a hook only once trusted.
    @Published var heardFromCodex = UserDefaults.standard.bool(forKey: DefaultsKey.heardFromCodex)
    @Published var notificationHelp: String?
    @Published var agentHookStates: [AgentKind: AgentHookSettings.State] = [:]
    @Published var sleepLog: [SleepEvent] = []
    /// End time chosen in the "Stay awake until…" window.
    @Published var sessionUntil = AppModel.nextFullHour()
    /// Rule being added or changed in the Rules tab (see RulesTab.swift).
    @Published var ruleDraft: Rule?
    /// Apps and commands offered by "Add App…" (see WatchedAppsView.swift).
    @Published var knownApps: [WatchedApp] = []
    // Diagnostics tab (see AppModel+Diagnostics.swift)
    @Published var systemState: SystemSleepState?
    @Published var notificationAccess = NotificationAccess.unknown
    /// "What keeps my Mac awake?" (see AwakeView.swift): nil until read, and whether macOS's own
    /// services are unfolded.
    @Published var awakeList: AwakeList?
    @Published var showSystemHolders = false
    /// The natural heights in "What Keeps My Mac Awake?", for the window's size.
    var awakeHeaderHeight: CGFloat = 0
    @Published var awakeListHeight: CGFloat = 0
    /// While "Check Again" runs: how many checks show their result again. nil otherwise.
    @Published var revealedChecks: Int?
    @Published var preparingReport = false
    @Published var reportMessage: String?
    // First run (see WelcomeView.swift)
    @Published var firstRunStep = 1
    /// A desktop Mac's first screen is about AI agents, its main use: on by default.
    @Published var firstRunChoice = Mac.hasLid ? FirstRunChoice.sleep : .agents
    @Published var firstRunDelay = SleepStewardSettings.defaultDelayMinutes
    /// The service was already allowed when screen 1 was left: no approval screen.
    @Published var firstRunSkipsApproval = false
    /// Choices made in the first-run assistant, sent once the background service answers.
    var pendingFirstRun: FirstRunResult?
    /// An older copy of the app is in the Trash: macOS may refuse the service until it is emptied
    /// (`forgetStaleCopies`). Cleared once the service runs.
    @Published private(set) var oldCopiesInTrash: [URL] = []
    var oldCopyInTrash: Bool { !oldCopiesInTrash.isEmpty }
    /// macOS refused "Remove from Trash": the note asks the person to delete the copy in the Finder.
    @Published var trashRemovalRefused = false
    /// While "Remove from Trash" works (about 2 s with the `lsregister` dump): a spinner shows.
    @Published private(set) var removingFromTrash = false

    /// Back from the Finder: forget the copies the person deleted (no new `lsregister` dump).
    func recheckOldCopiesInTrash() {
        oldCopiesInTrash = oldCopiesInTrash.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    let client = DaemonClient()
    private var journalObserver: JournalObserver?
    /// Switches the built-in screen off while the Mac stays awake with the lid closed (spec G2).
    let screenDimmer = ScreenDimmer(screen: BuiltInScreen(), store: DefaultsLevelStore()) { message in
        logger.info("\(message, privacy: .public)")
    }
    #if APPSTORE
    private let daemonService = BuiltInService()
    #else
    private let daemonService = SMAppService.daemon(plistName: SleepStewardID.daemonPlistName)
    #endif
    private var timer: Timer?
    private var heartbeatTimer: Timer?
    private var awakeActivity: NSObjectProtocol?
    /// register() was refused because the item is turned off in System Settings.
    private var registrationDenied = false
    private var lastRegistrationRetry = Date.distantPast
    /// The approval was awaited and the service has not answered since.
    private var awaitingFirstAnswer = false
    private var lastRefresh = Date.distantPast
    /// Agents' settings files are read every `agentHookCheckInterval`, and when the Stay Awake tab
    /// opens (`refreshAgentHooks`).
    var lastAgentHookCheck = Date.distantPast
    var installingMissingHooks = false
    /// The AI agents switch as last set, until the service's settings say the same: the periodic
    /// check must not put back the hooks just removed from the settings it still has.
    var requestedKeepAwakeForAgents: Bool?
    private var lastRegistration: SMAppService.Status?
    private var statusRequestRunning = false
    private var serviceWait = ServiceWait()
    /// The switch has been off for a while (see `ServiceWait`): post the approval notification again.
    var onApprovalReminder: () -> Void = {}
    /// Opens the sleep journal window (set by the app delegate).
    var onShowJournal: () -> Void = {}
    /// Opens the "What Keeps My Mac Awake?" window (set by the app delegate).
    var onShowAwake: () -> Void = {}
    /// Opens the first-run assistant again, after "Reset Settings".
    var onShowWelcome: () -> Void = {}
    /// The first-run assistant is on screen: its choice is not made yet.
    var welcomeIsOpen: () -> Bool = { false }
    /// Posts the sleep report notification (set by the app delegate).
    var onSleepReport: (SleepReport) -> Void = { _ in }
    /// Disks unmounted before "Hibernate Now" that did not come back: notify (set by the app delegate).
    var onDisksLeftUnmounted: ([String]) -> Void = { _ in }
    var disksToMountAtWake: ExternalDisks?

    var enabled: Bool { status?.settings.enabled ?? false }
    var delayMinutes: Int { status?.settings.hibernateDelayMinutes ?? SleepStewardSettings.defaultDelayMinutes }

    /// Development aid (`--preview-approval`, with `--snapshot`): show the approval state
    /// without touching the real registration.
    static let previewApproval = CommandLine.arguments.contains("--preview-approval")

    func start() {
        if Self.previewSettings { startSettingsPreview() }
        if Self.previewApproval {
            // With `--preview-settings` too: Diagnostics' approval steps.
            serviceState = .requiresApproval
            if CommandLine.arguments.contains("--old-copy-in-trash") {
                oldCopiesInTrash = [URL(fileURLWithPath: NSHomeDirectory() + "/.Trash/SleepSteward.app")]
            }
            trashRemovalRefused = CommandLine.arguments.contains("--trash-removal-refused")
        }
        if Self.previewSettings || Self.previewApproval { return }
        if CommandLine.arguments.contains("--reinstall-service") {
            // Development aid after replacing an ad-hoc signed build: fresh registration.
            reinstallService()
        } else {
            registerDaemonIfNeeded()
        }
        #if !APPSTORE
        restoreSuspendedAgentHooks()
        #endif
        updateOutdatedAgentHooks()
        refresh()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.checkSleepReport()
                self?.mountDisksAgain()
            }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"),
                                                            object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.checkSleepReport() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: ServiceWait.eagerInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        timer?.tolerance = 0.2
        startHeartbeat()
        journalObserver = JournalObserver { [client] in client.journal($0) }
        journalObserver?.start()
        // A screen plugged in or unplugged: tell the daemon at once (rules, spec D1).
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    /// Tell the service that the app still works (spec E4). Straight from the main thread, in
    /// the common run loop modes, so that an open menu or alert does not silence it; a stuck
    /// main thread does.
    private func startHeartbeat() {
        let timer = Timer(timeInterval: PowerController.heartbeatCheckInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.beat() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        heartbeatTimer = timer
    }

    private func beat() {
        guard serviceState == .running else { return }
        client.heartbeat()
        // While Sleep Steward holds sleep off, macOS must not slow the app down (App Nap).
        let holding = status.map {
            $0.sleepDisabledBySleepSteward == true || $0.keepingAwake == true || $0.session != nil
        } ?? false
        if holding, awakeActivity == nil {
            awakeActivity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Reporting while staying awake")
        } else if !holding, let activity = awakeActivity {
            ProcessInfo.processInfo.endActivity(activity)
            awakeActivity = nil
        }
    }

    /// Look at the service as often as `serviceWait` says: every second just after it stopped
    /// answering, so that the switch turned on in System Settings shows at once.
    private func tick() {
        let now = Date()
        if serviceWait.reminderIsDue(switchOff: serviceState == .requiresApproval, now: now) {
            logger.notice("switch still off after \(Int(ServiceWait.reminderDelay)) s: reminding")
            onApprovalReminder()
        }
        // Half a second of slack, for the timer's tolerance.
        guard now.timeIntervalSince(lastRefresh) >= serviceWait.interval(now: now) - 0.5 else { return }
        refresh()
    }

    /// Only an answer ends a wait: passing states (checking, not registered during a repair)
    /// keep what is known.
    private func updateServiceWait() {
        if serviceState == .running {
            serviceWait.update(waiting: false, now: Date())
        } else if serviceState == .requiresApproval || serviceState == .notResponding || awaitingFirstAnswer {
            serviceWait.update(waiting: true, now: Date())
        }
    }

    /// Read the other apps' power assertions, at most every 5 s (a few milliseconds each).
    private func refreshSleepBlockers() {
        guard Date().timeIntervalSince(sleepBlockersReadAt) >= 5 else { return }
        sleepBlockersReadAt = Date()
        sleepBlockers = AssertionReader.awakeList(status: nil, sleepDisabled: nil).blockers
    }

    func refresh() {
        guard !Self.previewApproval, !Self.previewSettings else { return }
        lastRefresh = Date()
        refreshAgentHooks()
        refreshSleepBlockers()
        launchAtLogin = SMAppService.mainApp.status == .enabled
        // Turned on in System Settings while the app kept running (macOS does not always quit
        // it): nothing registers the daemon again, so retry while waiting (seen 2026-11-26).
        if registrationDenied, Date().timeIntervalSince(lastRegistrationRetry) >= 1 {
            lastRegistrationRetry = Date()
            retryRegistration()
        }
        let registration = daemonService.status
        if registration != lastRegistration {
            lastRegistration = registration
            logger.notice("registration \(registration.rawValue), refused \(self.registrationDenied)")
        }
        switch registration {
        case .notRegistered:
            serviceState = registrationDenied ? .requiresApproval : .notRegistered
            status = nil
        case .requiresApproval:
            serviceState = .requiresApproval
            status = nil
        case .notFound:
            // Also what macOS reports for a daemon that was never registered (verified on 27.2).
            serviceState = Self.daemonPlistInBundle ? (registrationDenied ? .requiresApproval : .notRegistered) : .notFound
            status = nil
        case .enabled:
            askStatus()
        @unknown default:
            serviceState = .notResponding
        }
        // What macOS says now, not `serviceState`: that one waits for the service's answer.
        if registration == .enabled {
            serviceWait.switchIsOn(now: Date())
        } else if serviceState == .requiresApproval {
            awaitingFirstAnswer = true
            serviceWait.switchIsOff(now: Date())
        }
        updateServiceWait()
    }

    /// One request at a time. A service that was not answering gets less time, to notice sooner
    /// that it does (or that it needs `repairIfStuck`).
    private func askStatus() {
        guard !statusRequestRunning else { return }
        statusRequestRunning = true
        let timeout = serviceState == .running ? DaemonClient.timeout : DaemonClient.startingTimeout
        Task {
            defer { statusRequestRunning = false }
            do {
                let answer = try await client.status(timeout: timeout)
                // Switched off or unregistered meanwhile: this reply says nothing any more.
                guard daemonService.status == .enabled else { return }
                self.status = answer
                self.noteCodexSessions(in: answer)
                self.serviceState = .running
                self.awaitingFirstAnswer = false
                self.updateServiceWait()
                self.applyPendingFirstRun()
            } catch {
                guard daemonService.status == .enabled else { return }
                self.status = nil
                self.serviceState = .notResponding
                self.updateServiceWait()
                self.repairIfStuck()
            }
        }
    }

    /// Previews only (`--preview-settings`): show this status as if the service answered.
    func setPreviewStatus(_ status: DaemonStatus) {
        self.status = status
        serviceState = .running
    }

    /// `--export-diagnostics`: ask the service once, without telling it that the app runs, and
    /// register nothing.
    func readServiceOnce() async {
        refreshAgentHooks(force: true)
        launchAtLogin = SMAppService.mainApp.status == .enabled
        if let answer = try? await client.peekStatus() {
            status = answer
            serviceState = .running
            return
        }
        switch daemonService.status {
        case .enabled: serviceState = .notResponding
        case .requiresApproval: serviceState = .requiresApproval
        default: serviceState = Self.daemonPlistInBundle ? .notRegistered : .notFound
        }
    }

    // MARK: Daemon settings

    func setEnabled(_ enabled: Bool) {
        update { try await $0.setEnabled(enabled) }
    }

    func setDelay(minutes: Int) {
        update { try await $0.setHibernateDelay(minutes: minutes) }
    }

    func update(_ body: @escaping (DaemonClient) async throws -> DaemonStatus) {
        Task {
            do {
                status = try await body(client)
                serviceState = .running
            } catch {
                errorMessage = String(localized: "Sleep Steward’s background service is not responding.")
                refresh()
            }
        }
    }

    // MARK: Registration

    private func registerDaemonIfNeeded() {
        switch daemonService.status {
        case .notRegistered:
            installService()
        case .notFound where Self.daemonPlistInBundle:
            installService()
        default:
            break
        }
    }

    /// The LaunchDaemon plist ships inside the app bundle (false when run outside SleepSteward.app).
    static var daemonPlistInBundle: Bool {
        #if APPSTORE
        false  // no daemon in the Store bundle
        #else
        let url = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchDaemons")
            .appendingPathComponent(SleepStewardID.daemonPlistName)
        return FileManager.default.fileExists(atPath: url.path)
        #endif
    }

    func installService() {
        Task {
            await forgetStaleCopies()
            registerService()
        }
    }

    private func registerService() {
        do {
            try daemonService.register()
            registrationDenied = false
        } catch let error as NSError where error.code == Int(EPERM) || error.code == kSMErrorLaunchDeniedByUser {
            // Verified on macOS 27.2: after a reinstall the item stays turned off in System
            // Settings and register() fails with EPERM until it is turned on again.
            registrationDenied = true
        } catch {
            // requiresApproval is reported as an error on first registration; the status tells the rest.
            if daemonService.status != .requiresApproval {
                errorMessage = String(localized: "The background service could not be installed: \(error.localizedDescription)")
            }
        }
        refresh()
    }

    /// Quiet retry: no error shown, no refresh (called from `refresh`).
    private func retryRegistration() {
        guard (try? daemonService.register()) != nil else { return }
        registrationDenied = false
    }

    /// Unregister then register again. Needed after replacing an ad-hoc signed SleepSteward.app:
    /// launchd pins the daemon's code signature at registration and refuses the new binary
    /// (exit reason OS_REASON_CODESIGNING, verified on macOS 27.2).
    func reinstallService() {
        Task {
            try? await daemonService.unregister()
            client.invalidate()  // a connection to the old registration would hang
            await forgetStaleCopies()
            registerService()
        }
    }

    /// Switched on but silent: do what the "Reinstall Background Service" button does when
    /// `serviceWait` says so. That needs no new approval.
    private func repairIfStuck() {
        guard serviceWait.repairIsDue(now: Date()) else { return }
        logger.notice("service switched on but not answering: registering it again")
        reinstallService()
    }

    /// Unregister from LaunchServices the copies of the app on ejected disk images or deleted, and
    /// note one in the Trash (`StaleAppCopies`): macOS may refuse the service until the Trash is
    /// emptied. Full edition only (a private tool, no sandbox).
    func forgetStaleCopies() async {
        #if !APPSTORE
        guard Edition.current.hasBackgroundService, let id = Bundle.main.bundleIdentifier else { return }
        let lsregister = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        guard case .success(let dump) = await SystemProbe.run(lsregister, ["-dump"], timeout: 20) else { return }
        let current = Bundle.main.bundleURL.path
        let exists = FileManager.default.fileExists(atPath:)  // works in the Trash, unlike listing it
        let found = StaleAppCopies.paths(inDump: dump, bundleID: id, current: current, exists: exists)
        // The Trash's usual name too: LaunchServices may not know a copy moved there (MacBook,
        // 2026-12-09, after an uninstall).
        let usual = NSHomeDirectory() + "/.Trash/" + Bundle.main.bundleURL.lastPathComponent
        let inTrash = (found + (found.contains(usual) ? [] : [usual]))
            .filter { StaleAppCopies.isInTrash($0) && exists($0) }
        oldCopiesInTrash = inTrash.map { URL(fileURLWithPath: $0) }
        let stale = found.filter { !inTrash.contains($0) }
        for path in stale {
            _ = await SystemProbe.run(lsregister, ["-u", path], timeout: 10)
        }
        if !stale.isEmpty { logger.notice("forgot \(stale.count) stale copies of the app") }
        if oldCopyInTrash { logger.notice("an older copy of the app is in the Trash") }
        #endif
    }

    /// Delete every copy of the app found in the Trash (there can be several: one per uninstall),
    /// and nothing else: macOS then rebuilds the service's background item and starts it. Listing
    /// the Trash is refused; deleting a known item in it worked from a shell, but the signed app was
    /// refused (MacBook, v2.0.0-rc.1, 2026-12-09): the note then tells the person how to delete it in
    /// the Finder. The Trash is then looked at again; what is left is shown in the Finder.
    func removeOldCopiesFromTrash() {
        removingFromTrash = true
        Task {
            defer { removingFromTrash = false }
            for copy in oldCopiesInTrash {
                do {
                    try FileManager.default.removeItem(at: copy)
                } catch {
                    logger.notice("could not remove an old copy from the Trash: \(error.localizedDescription, privacy: .public)")
                    trashRemovalRefused = true
                }
            }
            oldCopiesInTrash = oldCopiesInTrash.filter { FileManager.default.fileExists(atPath: $0.path) }
            // What is left shows at once: the next dump takes about 2 s.
            if oldCopyInTrash { showOldCopiesInTrash() }
            await forgetStaleCopies()
            refresh()
        }
    }

    func showOldCopiesInTrash() {
        NSWorkspace.shared.activateFileViewerSelecting(oldCopiesInTrash)
    }

    // MARK: Quit

    /// "Quit Sleep Steward" from the menu. Once the app has quit the daemon does nothing (it watches the
    /// app's process), so a running session ends too. While Stay Awake is on, ask first (spec section 5, "Menu bar
    /// menu"), unless "Do not ask again" was checked.
    func quit() {
        guard status?.session != nil, !UserDefaults.standard.bool(forKey: DefaultsKey.skipQuitConfirmation) else {
            NSApp.terminate(nil)
            return
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "Quit Sleep Steward and turn off Stay Awake?")
        alert.informativeText = Edition.current.hasBackgroundService && !Mac.hasLid
            ? String(localized: "Until you open Sleep Steward again, your \(Mac.name) sleeps as macOS decides: no hibernation, no staying awake for AI agents or apps.")
            : Edition.current.hasBackgroundService
            ? String(localized: "Until you open Sleep Steward again, your Mac sleeps as macOS decides: no sleep with the lid closed when a screen is plugged in, no hibernation, no staying awake for AI agents or apps.")
            : String(localized: "Until you open Sleep Steward again, your Mac sleeps as macOS decides, also when you close the lid with a screen plugged in.")
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = String(localized: "Do not ask again")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if alert.suppressionButton?.state == .on {
            UserDefaults.standard.set(true, forKey: DefaultsKey.skipQuitConfirmation)
        }
        NSApp.terminate(nil)
    }

    func openLoginItemsSettings() {
        serviceWait.userIsActing(now: Date())
        SMAppService.openSystemSettingsLoginItems()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = String(localized: "Open at login could not be changed: \(error.localizedDescription)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Reset

    /// Back to a new installation's settings: the service's settings (rules, watched apps,
    /// guards…), the app's own preferences, agent hooks and open at login; any Stay Awake session
    /// ends. The sleep journal stays. The first-run assistant then asks the main choice again.
    func resetSettings() {
        guard !Self.previewSettings else { return }
        DefaultsKey.preferences.forEach(UserDefaults.standard.removeObject(forKey:))
        appLanguage = nil
        if Edition.current.hasBackgroundService { setAgentHooks(installed: false) }
        // Defaults of a new installation: open at login (full edition only) and update checks.
        let loginDefault = Edition.current.hasBackgroundService
        if launchAtLogin != loginDefault { setLaunchAtLogin(loginDefault) }
        UpdaterModel.shared.automaticallyChecksForUpdates = true
        let fresh = Edition.current.hasBackgroundService ? SleepStewardSettings() : .storeEditionFirstLaunch
        let hadSession = status?.session != nil
        firstRunStep = 1
        firstRunChoice = Mac.hasLid ? .sleep : .agents
        firstRunDelay = SleepStewardSettings.defaultDelayMinutes
        update { client in
            if hadSession { _ = try await client.stopSession() }
            return try await client.setSettings(fresh)
        }
        onShowWelcome()
    }

    func setAppLanguage(_ code: String?) {
        AppLanguage.choose(code)
        appLanguage = code
    }

    // MARK: Uninstall

    /// The command that restores the sleep settings when the service did not (README, Uninstall).
    var restoreDefaultsCommand: String {
        "sudo \(Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/SleepStewardDaemon").path) --restore-defaults"
    }

    /// Only on the "Copy Command" button: never as a side effect of another button, the clipboard
    /// may hold something of the user's (Mac mini test, 2026-12-09).
    func copyRestoreDefaultsCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(restoreDefaultsCommand, forType: .string)
        VoiceOver.say(String(localized: "Command copied"))
    }

    /// The daemon's folder (`FileStore.defaultDirectory`), made at its first start and removed by
    /// the restore: without it the daemon never changed a setting, so there is nothing to restore.
    private static let daemonStateFolder = "/Library/Application Support/SleepSteward"

    /// Restore the default power settings, remove the daemon and the login item, move the app to the
    /// Trash (or reveal it), quit.
    /// - Parameter anyway: go on even though the sleep settings could not be restored; the app
    ///   then stays in place, since the command that restores them is in it.
    func uninstall(anyway: Bool = false) {
        turningOnWithoutLid = true  // the restore turns Sleep Steward off: leave it off
        uninstalling = true
        Task {
            var restored = false
            if serviceState == .running {
                restored = (try? await client.restoreDefaults()) != nil
            }
            // A daemon that never started changed nothing (Mac mini, 2026-12-09: launchd refused it).
            if !restored, !FileManager.default.fileExists(atPath: Self.daemonStateFolder) { restored = true }
            // Never leave hibernatemode 25 or disablesleep 1 behind without saying so.
            if !restored, Edition.current.hasBackgroundService {
                guard anyway else {
                    confirmUninstallWithoutRestore = true
                    return
                }
            }
            screenDimmer.restore()  // before its saved level is removed below
            client.invalidate()
            setAgentHooks(installed: false)
            try? await daemonService.unregister()
            try? await SMAppService.mainApp.unregister()
            DefaultsKey.all.forEach(UserDefaults.standard.removeObject(forKey:))
            // Sparkle's keys too (SULastCheckTime...): the whole domain, last, so that nothing
            // written meanwhile stays (Mac mini test, 2026-12-08).
            if let domain = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: domain)
                UserDefaults.standard.synchronize()
            }
            removeLibraryLeftovers()
            // The restore command is in the app: when it is still to run, the app stays in place.
            await moveToTrash(revealOnly: !restored)
            NSApp.terminate(nil)
        }
    }

    /// What macOS and Sparkle keep under the app's bundle id in ~/Library (update checks, release
    /// notes, window state); the preferences are removed above.
    private func removeLibraryLeftovers() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        for path in ["Caches/\(id)", "HTTPStorages/\(id)", "HTTPStorages/\(id).binarycookies", "WebKit/\(id)",
                     "Saved Application State/\(id).savedState"] {
            try? FileManager.default.removeItem(at: library.appendingPathComponent(path))
        }
    }

    /// The installed copy moves itself to the Trash (macOS may ask for Touch ID or the
    /// password); a copy elsewhere, or a failure, is shown in the Finder instead.
    private func moveToTrash(revealOnly: Bool) async {
        let app = Bundle.main.bundleURL
        if !revealOnly, Edition.current.hasBackgroundService,
           AgentHookTarget.mayRepointHooks(toAppAt: app.path, home: NSHomeDirectory()) {
            let moved = await withCheckedContinuation { continuation in
                NSWorkspace.shared.recycle([app]) { _, error in
                    continuation.resume(returning: error == nil)
                }
            }
            if moved { return }
        }
        NSWorkspace.shared.activateFileViewerSelecting([app])
    }
}
