import SleepStewardAppCore
import SleepStewardShared
import Foundation
import os
import Security

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "disks")

/// Mounts again a volume unmounted before "Hibernate Now" (full edition only: the Store edition
/// does not hibernate).
///
/// An unmounted FileVault volume locks at once, and `diskutil mount` or DiskArbitration cannot
/// unlock it (seen 2026-12-03 on macOS 15.8.3). Its passphrase, when macOS saved it, is a generic
/// password of the login keychain whose service and account are the volume's UUID: Sleep Steward reads
/// it (macOS asks once for the login password; "Always Allow" adds Sleep Steward to the item's access
/// list) and hands it to `diskutil apfs unlockVolume` through a pipe, without keeping or logging it.
enum DiskMount {
    nonisolated static func mount(_ volume: ExternalDisks.Volume) -> ExternalDisks.MountOutcome {
        #if APPSTORE
        return .giveUp
        #else
        let id = volume.uuid ?? volume.bsdName
        // Not back yet after a power cut, or unplugged.
        guard let info = info(id) else { return .retry }
        if mounted(info) { return .mounted }
        _ = diskutil(["mount", id])
        if let info = Self.info(id), mounted(info) { return .mounted }
        guard volume.encrypted, let uuid = volume.uuid else { return .retry }
        // The keychain dialog comes with this read: say once, before the first one, what to answer.
        KeychainWarning.warnIfNeeded()
        // Retrying cannot help a locked volume: the keychain answer will not change.
        guard unlock(uuid), let info = Self.info(id), mounted(info) else { return .giveUp }
        return .mounted
        #endif
    }

    #if !APPSTORE
    /// `diskutil info -plist`; nil when the volume is not there.
    private static func info(_ id: String) -> [String: Any]? {
        let (status, output) = diskutil(["info", "-plist", id])
        guard status == 0 else { return nil }
        return (try? PropertyListSerialization.propertyList(from: output, format: nil)) as? [String: Any]
    }

    private static func mounted(_ info: [String: Any]) -> Bool {
        !(info["MountPoint"] as? String ?? "").isEmpty
    }

    private static func unlock(_ uuid: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: uuid,
                                    kSecAttrAccount as String: uuid,
                                    kSecMatchLimit as String: kSecMatchLimitOne,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, var passphrase = item as? Data else {
            // errSecItemNotFound: not saved in the keychain; errSecUserCanceled: Deny.
            logger.notice("encrypted volume: no passphrase from the keychain (\(status, privacy: .public))")
            return false
        }
        defer { passphrase.resetBytes(in: 0..<passphrase.count) }
        let (exit, _) = diskutil(["apfs", "unlockVolume", uuid, "-stdinpassphrase"], input: passphrase)
        logger.notice("encrypted volume: unlockVolume exit \(exit, privacy: .public)")
        return exit == 0
    }

    private static func diskutil(_ arguments: [String], input: Data? = nil) -> (Int32, Data) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let stdin = input.map { _ in Pipe() }
        process.standardInput = stdin ?? FileHandle.nullDevice
        guard (try? process.run()) != nil else { return (-1, Data()) }
        if let stdin, let input {
            stdin.fileHandleForWriting.write(input)
            try? stdin.fileHandleForWriting.close()
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }
    #endif
}
