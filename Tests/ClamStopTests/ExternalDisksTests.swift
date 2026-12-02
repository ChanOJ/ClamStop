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
}
