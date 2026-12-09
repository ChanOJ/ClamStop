import CoreGraphics
import Foundation
import IOKit
import SleepStewardAppCore
import SleepStewardShared

/// This Mac: a portable (lid, internal battery) or a desktop, and its family name. Previews and
/// snapshots take `--desktop` (a "Mac mini") or else show a portable "MacBook", whatever the real
/// Mac, so that screenshots do not depend on the machine. `--export-diagnostics` reports the real one.
enum Mac {
    private static let preview = Main.isDevelopmentRun && !CommandLine.arguments.contains("--export-diagnostics")

    static let hasLid: Bool = {
        if CommandLine.arguments.contains("--desktop") { return false }
        if preview { return true }
        return HibernateMode.isPortable
    }()

    static let name: String = {
        if CommandLine.arguments.contains("--desktop") { return "Mac mini" }
        if preview { return "MacBook" }
        return MacModel.familyName(productName: productName, modelIdentifier: SystemProbe.hardwareModel)
    }()

    /// The displays macOS knows, including ones that sleep (at most 16).
    static var onlineDisplays: [CGDirectDisplayID] {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else { return [] }
        return Array(displays.prefix(Int(count)))
    }

    /// A screen other than the built-in one is connected (including one that sleeps).
    static var externalDisplayConnected: Bool {
        onlineDisplays.contains { CGDisplayIsBuiltin($0) == 0 }
    }

    /// `product-name` of the device tree's `product` node ("MacBook Pro (16-inch, M5 Pro)"), on Apple
    /// silicon only; the platform device has none there, and Intel Macs give their model
    /// identifier as theirs (handled by `MacModel`).
    private static var productName: String? {
        let product = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        let entry = product != IO_OBJECT_NULL
            ? product : IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard entry != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(entry) }
        guard let data = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Data else { return nil }
        return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
    }
}
