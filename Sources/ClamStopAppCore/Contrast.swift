// WCAG 2.1 contrast of sRGB colors, and the health-level colors chosen with it: the badge on the
// Diagnostics tab and the symbols of its list must be readable on the window's background in both
// appearances (WCAG AA: at least 4.5:1, the selected tab's fill included). A library of its own,
// so that the daemon stays byte-identical when it changes.

import AppKit
import Foundation

/// WCAG 2.1: relative luminance and contrast ratio of sRGB colors.
public enum WCAG {
    /// One sRGB component, 0...1, linearized as WCAG 2.1 defines it.
    public static func linear(_ component: Double) -> Double {
        component <= 0.03928 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
    }

    /// Relative luminance of an sRGB color: 0 (black) to 1 (white).
    public static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// Contrast ratio of two relative luminances: 1 (same color) to 21 (black on white).
    public static func contrastRatio(_ first: Double, _ second: Double) -> Double {
        (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// The sRGB components, each 0...1, of a "#RRGGBB" string.
    public static func components(ofHex hex: String) -> (red: Double, green: Double, blue: Double)? {
        var hex = hex
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    /// Contrast ratio between two "#RRGGBB" colors; nil for a malformed string.
    public static func contrastRatio(_ first: String, _ second: String) -> Double? {
        guard let a = components(ofHex: first), let b = components(ofHex: second) else { return nil }
        return contrastRatio(relativeLuminance(red: a.red, green: a.green, blue: a.blue),
                             relativeLuminance(red: b.red, green: b.green, blue: b.blue))
    }
}

public extension HealthCheck.Level {
    /// The level's color as a dynamic NSColor: dark enough on the light window, light enough on
    /// the dark one, for at least 4.5:1 against the background in both appearances (WCAG AA).
    /// The values are pinned by `LevelColorTests`.
    var nsColor: NSColor {
        NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let (red, green, blue) = WCAG.components(ofHex: hex(dark: dark)) ?? (0, 0, 0)
            return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }
    }

    /// "#RRGGBB" of the level's color, per appearance. Measured against the settings window's
    /// background (#ECECEC light, #1E1E1E dark) and the selected tab's fill over it (primary at
    /// 10%: #D4D4D4 light, #343434 dark), where the badge sits: every ratio is at least 4.5:1.
    func hex(dark: Bool) -> String {
        switch (self, dark) {
        case (.ok, false): "#1A6126"
        case (.info, false): "#565656"
        case (.warning, false): "#7A4E02"
        case (.problem, false): "#A81F1C"
        case (.ok, true): "#30D158"
        case (.info, true): "#A2A2A7"
        case (.warning, true): "#FF9F0A"
        case (.problem, true): "#FF7B72"
        }
    }
}
