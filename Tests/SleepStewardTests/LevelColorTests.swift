@testable import SleepStewardAppCore
import Foundation
import Testing

/// The health-level colors of the badge on the Diagnostics tab and of the rows of its list must
/// reach 4.5:1 (WCAG AA) against the settings window's background in both appearances, the
/// selected tab's fill included — the fill the badge sits on when the tab is open.
@Suite struct LevelColorTests {
    /// The settings window's background, and the selected tab's fill (primary at 10%) over it.
    private let lightWindow = "#ECECEC"
    private let lightSelected = "#D4D4D4"
    private let darkWindow = "#1E1E1E"
    private let darkSelected = "#343434"

    @Test func wcagFormula() {
        #expect(WCAG.contrastRatio(0, 1) == 21)  // black on white
        #expect(WCAG.contrastRatio(1, 1) == 1)
        #expect(abs(WCAG.contrastRatio("#000000", "#FFFFFF")! - 21) < 0.001)
        #expect(WCAG.components(ofHex: "#FF8000")! == (red: 1, green: 128 / 255, blue: 0))
        #expect(WCAG.components(ofHex: "FF8000") != nil)
        #expect(WCAG.components(ofHex: "#FFF") == nil)
        #expect(WCAG.contrastRatio("#12", "#FFFFFF") == nil)
    }

    /// Before, the badge showed the system colors, which did not pass: `.red` (#FF3B30) and
    /// `.orange` (#FF9500) on the light window (about 3:1), `.red` (#FF453A) and `.secondary`
    /// (#98989D) on the selected dark tab.
    @Test(arguments: [false, true]) func levelsPassAA(dark: Bool) {
        let appearance = dark ? "dark" : "light"
        let window = dark ? darkWindow : lightWindow
        let selected = dark ? darkSelected : lightSelected
        for level in [HealthCheck.Level.ok, .info, .warning, .problem] {
            let hex = level.hex(dark: dark)
            let onWindow = WCAG.contrastRatio(hex, window)!
            let onSelected = WCAG.contrastRatio(hex, selected)!
            #expect(onWindow >= 4.5, "\(level) \(hex) on the \(appearance) window: \(onWindow)")
            #expect(onSelected >= 4.5, "\(level) \(hex) on the selected \(appearance) tab: \(onSelected)")
            #expect(level.nsColor.usingColorSpace(.sRGB) != nil)
        }
    }
}
