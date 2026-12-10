import AppKit
import Foundation
import IOKit.pwr_mgt
import SleepStewardAppCore
import SleepStewardShared

/// macOS's power assertions and the processes behind them (spec H2). No root needed.
enum AssertionReader {
    static func read() -> (assertions: [PowerAssertion], processes: [Int32: ProcessIdentity]) {
        var copy: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&copy) == kIOReturnSuccess,
              let byProcess = copy?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return ([], [:]) }
        var assertions: [PowerAssertion] = []
        var processes: [Int32: ProcessIdentity] = [:]

        /// Records `pid` in `processes`; false when the process is gone or unreadable and macOS gave
        /// no name for it.
        func identify(_ pid: Int32, name: String?) -> Bool {
            if processes[pid] != nil { return true }
            let path = ProcessTable.entry(pid)?.path
            if let path, !path.isEmpty {
                var identity = ProcessIdentity(name: (path as NSString).lastPathComponent, path: path)
                if identity.isSystem, let app = responsibleApp(pid), let appPath = ProcessTable.entry(app)?.path {
                    // A macOS helper working for an app (WebKit playing a web app's video): the app's.
                    identity = ProcessIdentity(name: (appPath as NSString).lastPathComponent, path: appPath)
                    identity.appName = dockAppName(app)
                } else {
                    identity.appName = dockAppName(pid)
                }
                processes[pid] = identity
            } else if let name {
                processes[pid] = ProcessIdentity(name: name, path: nil)
            }
            return processes[pid] != nil
        }

        for (holder, list) in byProcess {
            for entry in list {
                // Level 0: the assertion exists but is off.
                guard (entry["AssertLevel"] as? Int ?? 255) != 0,
                      let type = (entry["AssertionTrueType"] ?? entry[kIOPMAssertionTypeKey]) as? String,
                      let since = entry["AssertStartWhen"] as? Date else { continue }
                // For another process (sound played for an app): count it as that one's.
                var pid = (entry["AssertionOnBehalfOfPID"] as? NSNumber)?.int32Value ?? 0
                if pid <= 0 || !identify(pid, name: nil) {
                    pid = holder.int32Value
                    guard identify(pid, name: entry["Process Name"] as? String ?? "pid \(pid)") else { continue }
                }
                assertions.append(PowerAssertion(pid: pid, type: type,
                                                 name: entry[kIOPMAssertionNameKey] as? String ?? "", since: since))
            }
        }
        return (assertions, processes)
    }

    /// The name of an app shown in the Dock, nil for any other process.
    private static func dockAppName(_ pid: Int32) -> String? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { return nil }
        return app.localizedName
    }

    /// The app macOS holds responsible for `pid` when it is another process and an app (a WebKit
    /// helper's web app or browser). Private `responsibility_get_pid_responsible_for_pid`: nil
    /// when it is missing. Only for macOS's own helpers: a command keeps its own name.
    private static func responsibleApp(_ pid: Int32) -> Int32? {
        #if APPSTORE
        return nil  // private API: not in the Store edition
        #else
        typealias Responsible = @convention(c) (pid_t) -> pid_t
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        else { return nil }
        let app = unsafeBitCast(symbol, to: Responsible.self)(pid)
        guard app > 0, app != pid, dockAppName(app) != nil else { return nil }
        return app
        #endif
    }

    static func awakeList(status: DaemonStatus?, sleepDisabled: Bool?) -> AwakeList {
        let (assertions, processes) = read()
        return AwakeList(assertions: assertions, status: status, sleepDisabled: sleepDisabled) {
            processes[$0] ?? ProcessIdentity(name: "pid \($0)", path: nil)
        }
    }
}
