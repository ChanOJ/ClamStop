// Where the "a disk was not mounted again" notification opens Disk Utility: on the internal volume,
// not on a disk that stayed unmounted. A library of its own, so that the daemon stays
// byte-identical when it changes.

import Foundation

public enum DiskUtility {
    public static let applicationURL = URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app")

    /// The internal volume, mounted at "/" ("Macintosh HD" unless renamed): Disk Utility opens on
    /// the volume handed to it as a document, and reopens on the one selected last without one —
    /// often the disk that stayed unmounted.
    public static let internalVolumeURL = URL(fileURLWithPath: "/")
}
