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
    ///     on Apple silicon, where `hw.model` is generic ("Mac17,8"); Intel Macs put their model
    ///     identifier there ("Macmini8,1", seen on the Mac mini 2018).
    ///   - modelIdentifier: `hw.model`.
    public static func familyName(productName: String?, modelIdentifier: String) -> String {
        if let productName {
            let family = productName.prefix { $0 != "(" }.trimmingCharacters(in: .whitespaces)
            // Intel Macs give their model identifier there too ("Macmini8,1"): not a name.
            if (family.hasPrefix("Mac") || family.hasPrefix("iMac")) && !family.contains(",") { return family }
        }
        for (prefix, name) in intelFamilies where modelIdentifier.hasPrefix(prefix) {
            // "MacBook" must not take "MacBookPro": the list is checked longest first.
            let rest = modelIdentifier.dropFirst(prefix.count)
            if rest.first?.isNumber == true { return name }
        }
        return "Mac"
    }
}
