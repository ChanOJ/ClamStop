import AppKit
import DiskArbitration
import Foundation

/// Where an external volume stands before a hibernation.
public enum VolumeState: Equatable, Sendable {
    case unmounting
    case unmounted
    /// macOS refused: the apps that keep files open on it (may be unknown).
    case busy([String])
}

/// The mounted volumes of external disks, unmounted before "Hibernate Now": hibernation cuts
/// the ports' power, and macOS then reports a disk "not ejected properly". Network shares and
/// disk images are left alone. They are mounted again at wake: macOS does not always do it (seen
/// on a Mac mini whose ports kept their power, with an encrypted disk).
@MainActor
public final class ExternalDisks {
    public struct Volume: Equatable, Sendable {
        public let name: String
        public let path: String
        public let bsdName: String
        /// The volume's UUID: a disk powered off and on again may get another BSD name.
        public let uuid: String?
        /// FileVault: the app cannot unlock it again (seen 2026-12-03), only macOS can.
        public let encrypted: Bool

        public init(name: String, path: String, bsdName: String, uuid: String? = nil, encrypted: Bool = false) {
            self.name = name
            self.path = path
            self.bsdName = bsdName
            self.uuid = uuid
            self.encrypted = encrypted
        }
    }

    public let volumes: [Volume]
    /// By BSD name; a volume not tried yet has none.
    public private(set) var states: [String: VolumeState] = [:]
    public var onChange: () -> Void = {}
    /// By BSD name: the volumes this object unmounted itself, not those ejected by hand.
    private var unmountedHere: Set<String> = []
    private let session: DASession

    public var allUnmounted: Bool { volumes.allSatisfy { states[$0.bsdName] == .unmounted } }

    /// Nil when there is nothing to unmount.
    public init?(include: ([String: Any]) -> Bool = ExternalDisks.isExternalDisk) {
        guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil,
                                                            options: [.skipHiddenVolumes]) ?? []
        volumes = mounted.compactMap { url in
            guard url.path.hasPrefix("/Volumes/"),
                  let disk = DADiskCreateFromVolumePath(kCFAllocatorDefault, session, url as CFURL),
                  let description = DADiskCopyDescription(disk) as? [String: Any], include(description),
                  let bsdName = DADiskGetBSDName(disk) else { return nil }
            let uuid = description[kDADiskDescriptionVolumeUUIDKey as String].flatMap {
                CFUUIDCreateString(kCFAllocatorDefault, ($0 as! CFUUID)) as String?
            }
            return Volume(name: url.lastPathComponent, path: url.path, bsdName: String(cString: bsdName), uuid: uuid,
                          encrypted: description[kDADiskDescriptionMediaEncryptedKey as String] as? Bool ?? false)
        }
        guard !volumes.isEmpty else { return nil }
        self.session = session
        DASessionScheduleWithRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    public nonisolated static func isExternalDisk(_ description: [String: Any]) -> Bool {
        let network = description[kDADiskDescriptionVolumeNetworkKey as String] as? Bool ?? false
        let transport = description[kDADiskDescriptionDeviceProtocolKey as String] as? String
        let internalDisk = description[kDADiskDescriptionDeviceInternalKey as String] as? Bool ?? true
        return !network && transport != "Virtual Interface" && !internalDisk
    }

    /// Tries every volume still mounted; safe to call again until `allUnmounted`.
    public func unmount() {
        for volume in volumes where states[volume.bsdName] != .unmounted && states[volume.bsdName] != .unmounting {
            // Ejected by hand in the meantime.
            guard FileManager.default.fileExists(atPath: volume.path),
                  let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, volume.bsdName) else {
                set(.unmounted, volume)
                continue
            }
            // A busy volume keeps saying so while the next attempt runs.
            if states[volume.bsdName] == nil { set(.unmounting, volume) }
            let context = Unmanaged.passRetained(Request(self, volume)).toOpaque()
            DADiskUnmount(disk, DADiskUnmountOptions(kDADiskUnmountOptionDefault), { _, dissenter, context in
                guard let context else { return }
                let request = Unmanaged<Request>.fromOpaque(context).takeRetainedValue()
                let refused = dissenter != nil
                MainActor.assumeIsolated { request.disks?.finished(request.volume, refused: refused) }
            }, context)
        }
    }

    /// After a cancelled hibernation: mounts again what this object unmounted.
    public func remount() {
        for volume in volumes where unmountedHere.contains(volume.bsdName) {
            guard let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, volume.bsdName) else { continue }
            DADiskMount(disk, nil, DADiskMountOptions(kDADiskMountOptionDefault), nil, nil)
        }
    }

    /// After the wake: mounts again what this object unmounted. Returns the names of the volumes
    /// that stayed unmounted (unplugged, or encrypted and locked).
    public func mountAgain(_ mount: @escaping @Sendable (String) -> Bool) async -> [String] {
        await Self.mountAgain(volumes.filter { unmountedHere.contains($0.bsdName) }, mount: mount)
    }

    /// Tries a few times: a disk powered off takes a moment to come back.
    public nonisolated static func mountAgain(_ volumes: [Volume], attempts: Int = 3, pause: Duration = .seconds(5),
                                              mount: @Sendable (String) -> Bool) async -> [String] {
        var left = volumes
        for _ in 0..<attempts where !left.isEmpty {
            try? await Task.sleep(for: pause)
            left.removeAll { mount($0.uuid ?? $0.bsdName) }
        }
        return left.map(\.name)
    }

    private func finished(_ volume: Volume, refused: Bool) {
        if !refused { unmountedHere.insert(volume.bsdName) }
        set(refused ? .busy(Self.holders(of: volume.path)) : .unmounted, volume)
    }

    private func set(_ state: VolumeState, _ volume: Volume) {
        states[volume.bsdName] = state
        onChange()
    }

    /// Apps with files open on the volume, as far as this user can see.
    private static func holders(of path: String) -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-w", "+c", "0", "-Fpc", "+f", "--", path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let names = processes(inLsofOutput: String(decoding: data, as: UTF8.self)).map {
            NSRunningApplication(processIdentifier: $0.pid)?.localizedName ?? $0.command
        }
        return Set(names).sorted()
    }

    /// Each process of `lsof -Fpc`: a "p" line (its id), then a "c" line (its command).
    public nonisolated static func processes(inLsofOutput output: String) -> [(pid: pid_t, command: String)] {
        var pid: pid_t?
        return output.split(separator: "\n").compactMap { line in
            if line.hasPrefix("p") { pid = pid_t(line.dropFirst()) }
            guard line.hasPrefix("c"), let pid else { return nil }
            return (pid, String(line.dropFirst()))
        }
    }

    private final class Request {
        weak var disks: ExternalDisks?
        let volume: Volume
        init(_ disks: ExternalDisks, _ volume: Volume) {
            self.disks = disks
            self.volume = volume
        }
    }
}
