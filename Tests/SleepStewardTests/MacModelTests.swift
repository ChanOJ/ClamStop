import Testing
@testable import SleepStewardAppCore

@Suite struct MacModelTests {
    @Test(arguments: [
        // Apple silicon: the product name.
        ("MacBook Pro (16-inch, M5 Pro)", "Mac17,8", "MacBook Pro"),
        ("Mac Studio (2025)", "Mac16,9", "Mac Studio"),
        ("iMac (24-inch, 2024)", "Mac16,2", "iMac"),
        ("Mac mini (2024)", "Mac16,10", "Mac mini"),
        // Intel: the model identifier.
        (nil, "Macmini8,1", "Mac mini"),
        (nil, "MacBookPro16,1", "MacBook Pro"),
        (nil, "MacBookAir9,1", "MacBook Air"),
        (nil, "MacBook10,1", "MacBook"),
        (nil, "iMacPro1,1", "iMac Pro"),
        (nil, "iMac20,1", "iMac"),
        (nil, "MacPro7,1", "Mac Pro"),
        // The Mac mini 2018 (Intel) gives its model identifier as `product-name`.
        ("Macmini8,1", "Macmini8,1", "Mac mini"),
        ("MacBookPro16,1", "MacBookPro16,1", "MacBook Pro"),
        // Unknown: "Mac".
        (nil, "Mac17,8", "Mac"),
        ("", "unknown", "Mac"),
        ("Virtual Machine", "VirtualMac2,1", "Mac"),
    ] as [(String?, String, String)])
    func familyName(productName: String?, modelIdentifier: String, family: String) {
        #expect(MacModel.familyName(productName: productName, modelIdentifier: modelIdentifier) == family)
    }
}
