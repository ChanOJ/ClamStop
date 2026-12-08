import AppKit
import CoreGraphics
import SleepStewardAppCore
import SleepStewardShared

/// What only the app sees, for the sleep journal: screens asleep or awake, external screens
/// plugged in or out, the screen locked or unlocked. Sent to the daemon (`appEvent`).
@MainActor
final class JournalObserver {
    private let send: (AppJournalEvent) -> Void
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    private var externalScreens: [String]
    private var screenCheck: DispatchWorkItem?

    init(send: @escaping (AppJournalEvent) -> Void) {
        self.send = send
        externalScreens = Self.externalScreenNames()
    }

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.send(AppJournalEvent(kind: .displaysOff, date: Date())) }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.send(AppJournalEvent(kind: .displaysOn, date: Date())) }
        let distributed = DistributedNotificationCenter.default()
        observe(distributed, Notification.Name("com.apple.screenIsLocked")) { $0.send(AppJournalEvent(kind: .screenLocked, date: Date())) }
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked")) {
            $0.send(AppJournalEvent(kind: .screenUnlocked, date: Date()))
        }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handler: @escaping @MainActor (JournalObserver) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self)
            }
        }
        tokens.append((center, token))
    }

    /// A screen can drop for a moment: compare once things settle.
    private func screensChanged() {
        screenCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let names = Self.externalScreenNames()
                DisplayChanges.events(from: self.externalScreens, to: names).forEach(self.send)
                self.externalScreens = names
            }
        }
        screenCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + PowerController.settleDelay, execute: check)
    }

    /// Names of the screens other than the built-in one, as System Settings shows them.
    private static func externalScreenNames() -> [String] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  CGDisplayIsBuiltin(id.uint32Value) == 0 else { return nil }
            return screen.localizedName
        }
    }
}
