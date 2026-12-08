import Testing
@testable import SleepStewardAppCore

@Suite struct MacModelTests {
    @Test func appleSiliconUsesTheProductName() {
        #expect(MacModel.familyName(productName: "MacBook Pro (16-inch, M5 Pro)", modelIdentifier: "Mac17,8") == "MacBook Pro")
        #expect(MacModel.familyName(productName: "Mac Studio (2025)", modelIdentifier: "Mac16,9") == "Mac Studio")
        #expect(MacModel.familyName(productName: "iMac (24-inch, 2024)", modelIdentifier: "Mac16,2") == "iMac")
        #expect(MacModel.familyName(productName: "Mac mini (2024)", modelIdentifier: "Mac16,10") == "Mac mini")
    }

    @Test func intelUsesTheModelIdentifier() {
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "Macmini8,1") == "Mac mini")
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "MacBookPro16,1") == "MacBook Pro")
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "MacBookAir9,1") == "MacBook Air")
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "MacBook10,1") == "MacBook")
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "iMacPro1,1") == "iMac Pro")
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "iMac20,1") == "iMac")
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "MacPro7,1") == "Mac Pro")
    }

    /// The Mac mini 2018 (Intel) gives its model identifier as `product-name`.
    @Test func anIntelProductNameIsTheModelIdentifier() {
        #expect(MacModel.familyName(productName: "Macmini8,1", modelIdentifier: "Macmini8,1") == "Mac mini")
        #expect(MacModel.familyName(productName: "MacBookPro16,1", modelIdentifier: "MacBookPro16,1") == "MacBook Pro")
    }

    @Test func unknownIsMac() {
        #expect(MacModel.familyName(productName: nil, modelIdentifier: "Mac17,8") == "Mac")
        #expect(MacModel.familyName(productName: "", modelIdentifier: "unknown") == "Mac")
        #expect(MacModel.familyName(productName: "Virtual Machine", modelIdentifier: "VirtualMac2,1") == "Mac")
    }
}
