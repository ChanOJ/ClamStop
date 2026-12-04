import DiskArbitration
import Foundation

/// Which DiskArbitration volumes count as external disks, for the app (`ExternalDisks`) and
/// the daemon's journal.
public enum ExternalVolume {
    /// A volume on a disk outside the Mac: not a network share, not a disk image.
    public static func isExternal(_ description: [String: Any]) -> Bool {
        let network = description[kDADiskDescriptionVolumeNetworkKey as String] as? Bool ?? false
        let transport = description[kDADiskDescriptionDeviceProtocolKey as String] as? String
        let internalDisk = description[kDADiskDescriptionDeviceInternalKey as String] as? Bool ?? true
        return !network && transport != "Virtual Interface" && !internalDisk
    }
}
