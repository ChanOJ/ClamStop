#if APPSTORE
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import notify
import os
import SleepStewardShared

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "power")

// IOKit message macros are not imported into Swift; values from IOMessage.h.
private let kMsgCanSystemSleep: UInt32 = 0xE000_0270
private let kMsgSystemWillSleep: UInt32 = 0xE000_0280
private let kMsgSystemHasPoweredOn: UInt32 = 0xE000_0300

/// Lid, sleep and wake, power source and thermal level, delivered on the main queue without
/// polling (same events as the full edition's daemon).
final class StoreEventMonitor {
    var onLidChange: (Bool) -> Void = { _ in }
    var onWillSleep: () -> Void = {}
    var onDidWake: () -> Void = {}
    var onPowerSourceChange: () -> Void = {}
    var onThermalChange: () -> Void = {}

    private let lid = LidMonitor()
    private var rootPort: io_connect_t = 0
    private var powerPort: IONotificationPortRef?
    private var powerNotifier: io_object_t = 0
    private var powerSourceToken: Int32 = 0
    private var thermalToken: Int32 = 0
    private var thermalObserver: NSObjectProtocol?

    func start() {
        lid.onChange = { [weak self] closed in self?.onLidChange(closed) }
        lid.start()

        let context = Unmanaged.passUnretained(self).toOpaque()
        rootPort = IORegisterForSystemPower(context, &powerPort, { context, _, message, argument in
            guard let context else { return }
            let monitor = Unmanaged<StoreEventMonitor>.fromOpaque(context).takeUnretainedValue()
            switch message {
            case kMsgCanSystemSleep:
                IOAllowPowerChange(monitor.rootPort, Int(bitPattern: argument))
            case kMsgSystemWillSleep:
                monitor.onWillSleep()
                IOAllowPowerChange(monitor.rootPort, Int(bitPattern: argument))
            case kMsgSystemHasPoweredOn:
                monitor.onDidWake()
            default:
                break
            }
        }, &powerNotifier)
        if let powerPort, rootPort != 0 {
            IONotificationPortSetDispatchQueue(powerPort, .main)
        } else {
            logger.error("IORegisterForSystemPower failed")
        }

        notify_register_dispatch(kIOPSNotifyPowerSource, &powerSourceToken, .main) { [weak self] _ in
            self?.onPowerSourceChange()
        }
        notify_register_dispatch(ThermalLevel.pressureNotification, &thermalToken, .main) { [weak self] _ in
            self?.onThermalChange()
        }
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.onThermalChange()
        }
    }
}
#endif
