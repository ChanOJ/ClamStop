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

    /// `product-name` of the platform device (Apple silicon only).
    private static var productName: String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        guard let data = IORegistryEntryCreateCFProperty(service, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Data else { return nil }
        return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
    }
}
