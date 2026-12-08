import Foundation

/// The kind of Mac, by the name people know it under: "MacBook Pro", "Mac mini", "Mac Studio".
/// Apple product names are not translated, so a translated sentence can hold one.
public enum MacModel {
    /// Intel model identifier prefixes (`hw.model`, "Macmini8,1"), longest first.
    private static let intelFamilies: [(String, String)] = [
        ("MacBookPro", "MacBook Pro"), ("MacBookAir", "MacBook Air"), ("MacBook", "MacBook"),
        ("Macmini", "Mac mini"), ("iMacPro", "iMac Pro"), ("iMac", "iMac"), ("MacPro", "Mac Pro"),
    ]

    /// - Parameters:
    ///   - productName: `product-name` of the platform device ("MacBook Pro (16-inch, M5 Pro)"),
    ///     present on Apple silicon only, where `hw.model` is generic ("Mac17,8").
    ///   - modelIdentifier: `hw.model`.
    public static func familyName(productName: String?, modelIdentifier: String) -> String {
        if let productName {
            let family = productName.prefix { $0 != "(" }.trimmingCharacters(in: .whitespaces)
            if family.hasPrefix("Mac") || family.hasPrefix("iMac") { return family }
        }
        for (prefix, name) in intelFamilies where modelIdentifier.hasPrefix(prefix) {
            // "MacBook" must not take "MacBookPro": the list is checked longest first.
            let rest = modelIdentifier.dropFirst(prefix.count)
            if rest.first?.isNumber == true { return name }
        }
        return "Mac"
    }
}
