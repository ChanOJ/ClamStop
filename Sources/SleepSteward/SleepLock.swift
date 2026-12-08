#if !APPSTORE
import Foundation
import IOKit
import IOKit.pwr_mgt
import os
import SleepStewardShared

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "lock")

// IOKit message macros are not imported into Swift; values from IOMessage.h.
private let kMsgCanSystemSleep: UInt32 = 0xE000_0270
private let kMsgSystemWillSleep: UInt32 = 0xE000_0280

/// "Lock the screen when your Mac sleeps": macOS does not lock on sleep by default (seen
/// 2026-11-30), so the app locks the screen just before any sleep, Sleep Steward's or macOS's, and
/// holds the sleep for a moment so that the lock is in place on wake. From the app: the root
/// daemon is not in the user's session.
final class SleepLock {
    /// Time given to the lock screen before the sleep goes on (macOS waits up to 30 s).
    static let lockDelay: TimeInterval = 0.5

    var isEnabled: () -> Bool = { false }
    private var rootPort: io_connect_t = 0
    private var powerPort: IONotificationPortRef?
    private var notifier: io_object_t = 0

    func start() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        rootPort = IORegisterForSystemPower(context, &powerPort, { context, _, message, argument in
            guard let context else { return }
            let lock = Unmanaged<SleepLock>.fromOpaque(context).takeUnretainedValue()
            let token = Int(bitPattern: argument)
            switch message {
            case kMsgCanSystemSleep:
                IOAllowPowerChange(lock.rootPort, token)
            case kMsgSystemWillSleep:
                guard lock.isEnabled() else {
                    IOAllowPowerChange(lock.rootPort, token)
                    return
                }
                ScreenLocker.lock(reason: "sleep")
                DispatchQueue.main.asyncAfter(deadline: .now() + SleepLock.lockDelay) {
                    IOAllowPowerChange(lock.rootPort, token)
                }
            default:
                break
            }
        }, &notifier)
        if let powerPort, rootPort != 0 {
            IONotificationPortSetDispatchQueue(powerPort, .main)
        } else {
            logger.error("IORegisterForSystemPower failed")
        }
    }
}
#endif
