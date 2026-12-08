@testable import SleepStewardAppCore
import DiskArbitration
import Testing

@Suite struct ExternalDisksTests {
    private func disk(isInternal: Bool, transport: String = "USB", network: Bool = false) -> [String: Any] {
        [kDADiskDescriptionDeviceInternalKey as String: isInternal,
         kDADiskDescriptionDeviceProtocolKey as String: transport,
         kDADiskDescriptionVolumeNetworkKey as String: network]
    }

    @Test func onlyExternalDisksAreUnmounted() {
        #expect(ExternalDisks.isExternalDisk(disk(isInternal: false)))
        #expect(ExternalDisks.isExternalDisk(disk(isInternal: false, transport: "PCI-Express")))
        #expect(!ExternalDisks.isExternalDisk(disk(isInternal: true)))
        #expect(!ExternalDisks.isExternalDisk(disk(isInternal: false, transport: "Virtual Interface")))
        #expect(!ExternalDisks.isExternalDisk(disk(isInternal: false, network: true)))
        #expect(!ExternalDisks.isExternalDisk([:]))
    }

    @Test func anEncryptedVolumeAmongTheDisksAsksForTheKeychain() {
        let plain = ExternalDisks.Volume(name: "Backup", path: "/Volumes/Backup", bsdName: "disk5s1")
        let vault = ExternalDisks.Volume(name: "Photos", path: "/Volumes/Photos", bsdName: "disk4s1", encrypted: true)
        #expect(ExternalDisks.hasEncryptedVolume([plain, vault]))
        #expect(!ExternalDisks.hasEncryptedVolume([plain]))
        #expect(!ExternalDisks.hasEncryptedVolume([]))
    }

    @Test func readsTheProcessesHoldingAVolume() {
        let found = ExternalDisks.processes(inLsofOutput: "p12\ncPhotos\nf3\np40\ncCapture One\n")
        #expect(found.map(\.pid) == [12, 40])
        #expect(found.map(\.command) == ["Photos", "Capture One"])
        #expect(ExternalDisks.processes(inLsofOutput: "").isEmpty)
    }

    @Test func mountsAgainWithAFewTriesAndNamesWhatStaysOut() async {
        let volumes = [ExternalDisks.Volume(name: "Photos", path: "/Volumes/Photos", bsdName: "disk4s1", uuid: "A"),
                       ExternalDisks.Volume(name: "Vault", path: "/Volumes/Vault", bsdName: "disk5s1")]
        let tries = Tries()
        let left = await ExternalDisks.mountAgain(volumes, pause: .zero) {
            tries.mount($0.uuid ?? $0.bsdName, succeedingAt: ["A": 2]) ? .mounted : .retry
        }
        #expect(left == ["Vault"])
        #expect(tries.count == ["A": 2, "disk5s1": 3])
    }

    @Test func aLockedVolumeIsNotTriedAgain() async {
        let volumes = [ExternalDisks.Volume(name: "Photos", path: "/Volumes/Photos", bsdName: "disk4s1", encrypted: true),
                       ExternalDisks.Volume(name: "Backup", path: "/Volumes/Backup", bsdName: "disk5s1")]
        let tries = Tries()
        let left = await ExternalDisks.mountAgain(volumes, pause: .zero) {
            _ = tries.mount($0.bsdName, succeedingAt: [:])
            return $0.encrypted ? .giveUp : .mounted
        }
        #expect(left == ["Photos"])
        #expect(tries.count == ["disk4s1": 1, "disk5s1": 1])
    }

    private final class Tries: @unchecked Sendable {
        private(set) var count: [String: Int] = [:]
        func mount(_ identifier: String, succeedingAt: [String: Int]) -> Bool {
            count[identifier, default: 0] += 1
            return count[identifier] == succeedingAt[identifier]
        }
    }
}
