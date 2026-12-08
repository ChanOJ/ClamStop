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

    @Test func levelsPassAAOnTheLightWindow() {
        for level in [HealthCheck.Level.ok, .info, .warning, .problem] {
            let hex = level.hex(dark: false)
            let onWindow = WCAG.contrastRatio(hex, lightWindow)!
            let onSelected = WCAG.contrastRatio(hex, lightSelected)!
            #expect(onWindow >= 4.5, "\(level) \(hex) on the light window: \(onWindow)")
            #expect(onSelected >= 4.5, "\(level) \(hex) on the selected light tab: \(onSelected)")
        }
    }

    @Test func levelsPassAAOnTheDarkWindow() {
        for level in [HealthCheck.Level.ok, .info, .warning, .problem] {
            let hex = level.hex(dark: true)
            let onWindow = WCAG.contrastRatio(hex, darkWindow)!
            let onSelected = WCAG.contrastRatio(hex, darkSelected)!
            #expect(onWindow >= 4.5, "\(level) \(hex) on the dark window: \(onWindow)")
            #expect(onSelected >= 4.5, "\(level) \(hex) on the selected dark tab: \(onSelected)")
        }
    }

    /// What the badge showed before (the system colors): the reason for the change.
    @Test func theSystemColorsDidNotPass() {
        #expect(WCAG.contrastRatio("#FF3B30", lightWindow)! < 4.5)  // .red, light: about 3:1
        #expect(WCAG.contrastRatio("#FF9500", lightWindow)! < 4.5)  // .orange, light
        #expect(WCAG.contrastRatio("#FF453A", darkSelected)! < 4.5)  // .red, dark, selected tab
        #expect(WCAG.contrastRatio("#98989D", darkSelected)! < 4.5)  // .secondary, dark, selected tab
    }

    @Test func theColorFollowsTheAppearance() {
        for level in [HealthCheck.Level.ok, .info, .warning, .problem] {
            #expect(level.hex(dark: true) != level.hex(dark: false))
            #expect(level.nsColor.usingColorSpace(.sRGB) != nil)
        }
    }
}

/// The "a disk was not mounted again" notification opens Disk Utility on the internal volume, not
/// on a disk that stayed unmounted.
@Suite struct DiskUtilityTargetTests {
    @Test func opensDiskUtilityOnTheInternalVolume() {
        #expect(DiskUtility.applicationURL.path == "/System/Applications/Utilities/Disk Utility.app")
        // The internal volume, "Macintosh HD" unless renamed: mounted at "/".
        #expect(DiskUtility.internalVolumeURL == URL(fileURLWithPath: "/"))
        #expect(DiskUtility.internalVolumeURL.isFileURL)
    }
}
