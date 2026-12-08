import Foundation
import IOKit

/// GPU time per process, for the watched apps (spec C5): a model runner such as Ollama works on
/// the GPU and barely uses the processor (field data in `docs/research/watched-apps-gpu.md`).
public enum GPUUsage {
    /// GPU seconds used so far by each process with a GPU client, from the `AppUsage` of the user
    /// clients of each `IOAccelerator` (`accumulatedGPUTime`, nanoseconds; seen 2026-12-08 on Apple
    /// silicon, macOS 27). Empty where the driver does not publish it (Intel GPUs: not seen). No root
    /// needed.
    public static func secondsByProcess() -> [Int32: Double] {
        var result: [Int32: Double] = [:]
        var accelerators: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"),
                                           &accelerators) == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(accelerators) }
        while case let accelerator = IOIteratorNext(accelerators), accelerator != IO_OBJECT_NULL {
            defer { IOObjectRelease(accelerator) }
            var clients: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(accelerator, kIOServicePlane, &clients) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(clients) }
            while case let client = IOIteratorNext(clients), client != IO_OBJECT_NULL {
                defer { IOObjectRelease(client) }
                guard let creator = property(client, "IOUserClientCreator") as? String,
                      let pid = pid(creator: creator),
                      let usage = property(client, "AppUsage") as? [[String: Any]] else { continue }
                let nanoseconds = usage.reduce(0.0) { $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.doubleValue ?? 0) }
                result[pid, default: 0] += nanoseconds / 1_000_000_000
            }
        }
        return result
    }

    /// "pid 418, WindowServer" -> 418.
    static func pid(creator: String) -> Int32? {
        guard creator.hasPrefix("pid "), let number = creator.dropFirst(4).split(separator: ",").first else { return nil }
        return Int32(number)
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
