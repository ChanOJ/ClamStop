@testable import ClamStopAppCore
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
        let left = await ExternalDisks.mountAgain(volumes, pause: .zero) { tries.mount($0, succeedingAt: ["A": 2]) }
        #expect(left == ["Vault"])
        #expect(tries.count == ["A": 2, "disk5s1": 3])
    }

    private final class Tries: @unchecked Sendable {
        private(set) var count: [String: Int] = [:]
        func mount(_ identifier: String, succeedingAt: [String: Int]) -> Bool {
            count[identifier, default: 0] += 1
            return count[identifier] == succeedingAt[identifier]
        }
    }
}
