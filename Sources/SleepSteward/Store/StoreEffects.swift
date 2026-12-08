#if APPSTORE
import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import os
import SleepStewardShared

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "power")

/// `PowerEffects` of the Mac App Store edition: public IOKit calls that work in the App Sandbox
/// without root (tested with `spike/store-sandbox/`). No scheduled wake and no `hibernatemode`
/// (both need root), hence no hibernation. Main queue only.
final class StoreEffects: PowerEffects {
    private var keepAwakeAssertion: IOPMAssertionID?
    private var idleAssertion: IOPMAssertionID?
    private var displayAssertion: IOPMAssertionID?

    func now() -> Date { Date() }

    func isLidClosed() -> Bool { LidMonitor.isLidClosed }

    func requestSleep(after delay: TimeInterval) {
        let sleep = {
            let port = IOPMFindPowerManagement(kIOMainPortDefault)
            guard port != 0 else {
                logger.error("IOPMFindPowerManagement failed: no sleep")
                return
            }
            defer { IOServiceClose(port) }
            // Sleeps in clamshell mode too, despite other apps' "prevent sleep" assertions.
            let result = IOPMSleepSystem(port)
            logger.notice("sleep requested: \(String(format: "0x%08x", result), privacy: .public)")
        }
        // Without the delay, not through a timer, which App Nap may postpone.
        if delay <= 0 {
            DispatchQueue.main.async(execute: sleep)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: sleep)
        }
    }

    func scheduleWake(at date: Date) -> Bool { false }
    func cancelWake(at date: Date) {}
    func cancelAllOwnWakes() {}
    func currentHibernateMode() -> Int? { nil }
    @discardableResult func setHibernateMode(_ mode: Int) -> Bool { false }

    func run(at date: Date, _ block: @escaping () -> Void) {
        let seconds = max(0, date.timeIntervalSinceNow)
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + seconds, execute: block)
    }

    func powerContext() -> PowerContext {
        let battery = Self.battery()
        return PowerContext(onPowerAdapter: battery.onPowerAdapter, batteryPercent: battery.percent,
                            thermalPressure: ThermalLevel.current.isTooHot,
                            externalDisplay: DaemonClient.externalDisplayConnected)
    }

    /// `PowerController` asks before taking sleep prevention, to leave alone a setting made by
    /// something else. An assertion of this app never conflicts with one.
    func isSleepDisabled() -> Bool { false }

    /// `pmset disablesleep` (full edition) needs root. Here: a "prevent idle sleep" assertion,
    /// which does not hold a closed lid. macOS itself stays awake with the lid closed when the
    /// power adapter and an external screen are plugged in.
    @discardableResult func setSleepDisabled(_ disabled: Bool) -> Bool {
        Self.hold(&keepAwakeAssertion, disabled, type: kIOPMAssertPreventUserIdleSystemSleep,
                  name: "ClamStop Lite: Stay awake")
    }

    /// Lite has sessions only (no agents or watched apps), so the name never changes while held.
    func setIdleSleepPrevented(_ reason: IdleSleepReason?) {
        Self.hold(&idleAssertion, reason != nil, type: kIOPMAssertPreventUserIdleSystemSleep,
                  name: "ClamStop Lite: \(reason?.rawValue ?? "")")
    }

    func setDisplaySleepPrevented(_ prevented: Bool) {
        Self.hold(&displayAssertion, prevented, type: kIOPMAssertPreventUserIdleDisplaySleep,
                  name: "ClamStop Lite: Stay awake session")
    }

    @discardableResult
    private static func hold(_ assertion: inout IOPMAssertionID?, _ held: Bool, type: String, name: String) -> Bool {
        if held, assertion == nil {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                     name as CFString, &id)
            guard result == kIOReturnSuccess else {
                logger.error("cannot create \(type, privacy: .public): \(result)")
                return false
            }
            assertion = id
            logger.notice("\(type, privacy: .public) held")
        } else if !held, let id = assertion {
            IOPMAssertionRelease(id)
            assertion = nil
            logger.notice("\(type, privacy: .public) released")
        }
        return true
    }

    /// Power source and battery level (IOKit power sources).
    static func battery() -> (onPowerAdapter: Bool, percent: Int?) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return (true, nil) }
        let source = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        let onAdapter = source != kIOPMBatteryPowerKey
        guard let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else {
            return (onAdapter, nil)
        }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (onAdapter, current * 100 / max)
        }
        return (onAdapter, nil)
    }

    static func rootDomainProperty(_ key: String) -> Any? {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
#endif
