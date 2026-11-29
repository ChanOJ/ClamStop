import AppKit

/// The window of a development run (previews and images): ordered in so that its content renders,
/// but never seen and never in the way of the person using the Mac. Outside every screen,
/// transparent, behind the other windows, without activating the app.
final class OffScreenWindow: SettingsWindow {
    /// Far from every screen.
    private static let origin = NSPoint(x: -20_000, y: -20_000)

    func orderInOutOfSight() {
        alphaValue = 0
        ignoresMouseEvents = true
        collectionBehavior = [.transient, .ignoresCycle]
        setFrameOrigin(Self.origin)
        orderBack(nil)
    }

    /// AppKit would move a titled window back onto a screen.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Images are 2x, whatever screen the Mac has.
    override var backingScaleFactor: CGFloat { 2 }

    // Drawn as the window in use (colored controls), though it never has the focus.
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }

    #if !APPSTORE || SCREENSHOTS
    // What AppKit asks to draw the title bar buttons and the switches: the public properties
    // above are not enough. Private names, so left out of the Mac App Store edition, except in
    // a build made for its screenshots only (`-Xswiftc -DSCREENSHOTS`, never submitted).
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func hasKeyAppearance() -> Bool { true }
    #endif
}
