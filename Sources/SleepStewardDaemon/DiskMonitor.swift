import DiskArbitration
import Foundation
import SleepStewardShared

/// External volumes mounted, unmounted or gone, for the journal (`VolumeJournal`). Main queue.
/// Not verified on a real Mac: that a disk pulled out (or cut off by hibernation) is reported
/// gone while still mounted.
final class DiskMonitor {
    var onEvent: (VolumeJournal.Event) -> Void = { _ in }
    private var session: DASession?
    private var journal = VolumeJournal()
    /// DiskArbitration first reports the volumes already there: known, not journaled.
    private var ready = false

    func start() {
        guard let session = DASessionCreate(kCFAllocatorDefault) else {
            Log.error("DiskArbitration: no session")
            return
        }
        self.session = session
        let context = Unmanaged.passUnretained(self).toOpaque()
        let match = [kDADiskDescriptionVolumeMountableKey as String: true] as CFDictionary
        DARegisterDiskAppearedCallback(session, match, { disk, context in
            guard let context else { return }
            Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue().update(disk)
        }, context)
        DARegisterDiskDescriptionChangedCallback(session, match, [kDADiskDescriptionVolumePathKey] as CFArray, { disk, _, context in
            guard let context else { return }
            Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue().update(disk)
        }, context)
        DARegisterDiskDisappearedCallback(session, match, { disk, context in
            guard let context else { return }
            Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue().gone(disk)
        }, context)
        DASessionSetDispatchQueue(session, .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.ready = true }
    }

    private func update(_ disk: DADisk) {
        guard let description = DADiskCopyDescription(disk) as? [String: Any], ExternalVolume.isExternal(description),
              let bsd = DADiskGetBSDName(disk) else { return }
        let id = String(cString: bsd)
        let path = description[kDADiskDescriptionVolumePathKey as String] as? URL
        let name = description[kDADiskDescriptionVolumeNameKey as String] as? String
            ?? path?.lastPathComponent ?? id
        let volume = VolumeJournal.Volume(
            name: name, mounted: path != nil,
            encrypted: description[kDADiskDescriptionMediaEncryptedKey as String] as? Bool ?? false)
        guard ready else {
            journal.known(id, volume)
            return
        }
        if let event = journal.seen(id, volume) { onEvent(event) }
    }

    private func gone(_ disk: DADisk) {
        guard let bsd = DADiskGetBSDName(disk) else { return }
        if let event = journal.gone(String(cString: bsd)) { onEvent(event) }
    }
}
