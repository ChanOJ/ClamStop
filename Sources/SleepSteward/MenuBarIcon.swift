import AppKit
import SwiftUI
import os
import SleepStewardShared

private let badgeLogger = Logger(subsystem: SleepStewardID.appBundleID, category: "badge")

/// What the menu bar icon shows (spec H1).
enum MenuBarIconState: Equatable {
    /// Sleep Steward works: the lid puts the Mac to sleep.
    case active
    /// The Mac stays awake, with a badge saying why (highest priority first): a Stay Awake
    /// session, AI agents work, a watched app works (video export, encoding; spec C5), or an app
    /// outside Sleep Steward holds sleep off (a backup, a video, `caffeinate`).
    case awake(AwakeReason)
    /// The background service is not working (not running, not allowed, or sleep disabled by
    /// something else): the icon is crossed out. "Do what macOS does" keeps the plain icon.
    case inactive
}

/// Why the Mac stays awake, in order of priority for the menu bar badge.
enum AwakeReason: CaseIterable {
    case session
    case agents
    case app
    /// Another app holds sleep off; Sleep Steward does not (owner's choice of symbol, 2026-12-08).
    case others

    var badgeSymbol: String {
        switch self {
        case .agents: "sparkles"
        case .session: "cup.and.saucer.fill"
        case .app: "hourglass"
        case .others: "hand.raised.fill"
        }
    }

    /// The thin sparkles and the narrow hourglass look smaller than the cup at the same size (the
    /// hourglass was hard to make out at 7 points, reported 2026-11-28).
    var badgePointSize: CGFloat {
        switch self {
        case .session: 7
        case .others: 8.5
        case .agents, .app: 9.5
        }
    }
}

/// Icon shown in the menu bar, chosen in the settings.
enum MenuBarIconStyle: String, CaseIterable, Identifiable {
    /// The app icon's drawing: pause bars over a closed lid. The default (2026-11-30).
    case appIcon
    case laptop
    case clam

    static let standard = MenuBarIconStyle.appIcon

    /// The style saved in the preferences, or the default.
    static var current: MenuBarIconStyle {
        MenuBarIconStyle(rawValue: UserDefaults.standard.string(forKey: DefaultsKey.menuBarIconStyle) ?? "") ?? standard
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .laptop: String(localized: "Laptop")
        case .clam: String(localized: "Clam")
        case .appIcon: Edition.current.appName
        }
    }

    /// Template image: AppKit tints it for the menu bar (light, dark, tinted or opaque).
    /// `badgeOpacity`: below 1 while `BadgeAnimator` pulses the badge on top of it.
    @MainActor func image(_ state: MenuBarIconState, badgeOpacity: CGFloat = 1) -> NSImage {
        switch state {
        case .active: return image(active: true)
        case .inactive: return image(active: false)
        case .awake(let reason):
            let key = "\(rawValue)-\(reason)-\(badgeOpacity)"
            if let cached = Self.badgeCache[key] { return cached }
            let image = Self.withBadge(reason.badgeSymbol, pointSize: reason.badgePointSize, opacity: badgeOpacity,
                                       on: image(active: true))
            Self.badgeCache[key] = image
            return image
        }
    }

    @MainActor private static var badgeCache: [String: NSImage] = [:]

    /// The badge symbol, and where `withBadge` puts it in the icon (non-flipped coordinates).
    func badgeLayout(_ reason: AwakeReason) -> (symbol: NSImage, iconSize: NSSize, badge: NSRect)? {
        let config = NSImage.SymbolConfiguration(pointSize: reason.badgePointSize, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: reason.badgeSymbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return nil }
        let base = image(active: true)
        let size = Self.badgedSize(base: base.size, badge: symbol.size)
        return (symbol, size, NSRect(x: size.width - symbol.size.width, y: 0,
                                     width: symbol.size.width, height: symbol.size.height))
    }

    /// `active` = Sleep Steward is on and working; otherwise the icon is crossed out.
    func image(active: Bool) -> NSImage {
        let image: NSImage
        switch self {
        case .laptop:
            image = NSImage(systemSymbolName: active ? "laptopcomputer" : "laptopcomputer.slash",
                            accessibilityDescription: nil) ?? NSImage()
        case .clam:
            image = active ? ClamGlyph.image : ClamGlyph.slashedImage
        case .appIcon:
            image = active ? AppIconGlyph.image : AppIconGlyph.slashedImage
        }
        image.isTemplate = true
        return image
    }

    /// The icon's size widened by 55 % of the badge's width: the badge, put at the right end,
    /// overlaps the icon by the rest.
    private static func badgedSize(base: NSSize, badge: NSSize) -> NSSize {
        NSSize(width: base.width + (badge.width * 0.55).rounded(), height: base.height)
    }

    /// The icon with a small symbol in its lower right corner, with a thin gap around its strokes
    /// so both stay readable at menu bar size.
    static func withBadge(_ symbol: String, pointSize: CGFloat, opacity: CGFloat = 1,
                          on base: NSImage) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        guard let cup = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return base }
        let size = badgedSize(base: base.size, badge: cup.size)
        let image = NSImage(size: size, flipped: false) { _ in
            base.draw(in: NSRect(origin: .zero, size: base.size))
            let badge = NSRect(x: size.width - cup.size.width, y: 0, width: cup.size.width, height: cup.size.height)
            // Cut a margin that follows the symbol's strokes (the symbol drawn around a small
            // circle), so the icon stays visible between them.
            let margin: CGFloat = 1.2
            for step in 0..<16 {
                let angle = CGFloat(step) * .pi / 8
                cup.draw(in: badge.offsetBy(dx: cos(angle) * margin, dy: sin(angle) * margin),
                         from: .zero, operation: .destinationOut, fraction: opacity)
            }
            cup.draw(in: badge, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// The app icon's drawing as a template image: two pause bars over the two lines of a closed
/// MacBook seen from the side (the lower one longer), filled like the icon.
enum AppIconGlyph {
    static let size = NSSize(width: 18, height: 16)

    static let image = makeImage(slashed: false)
    static let slashedImage = makeImage(slashed: true)

    private static func makeImage(slashed: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            let shapes = NSBezierPath()
            // Lid and base: the base a little longer, as in the app icon.
            shapes.append(NSBezierPath(roundedRect: NSRect(x: 1.5, y: 5.6, width: 15, height: 1.8),
                                       xRadius: 0.9, yRadius: 0.9))
            shapes.append(NSBezierPath(roundedRect: NSRect(x: 0.5, y: 2.6, width: 17, height: 1.8),
                                       xRadius: 0.9, yRadius: 0.9))
            // Pause bars.
            for x in [5.9, 10.1] {
                shapes.append(NSBezierPath(roundedRect: NSRect(x: x, y: 9, width: 2, height: 5.6),
                                           xRadius: 1, yRadius: 1))
            }
            shapes.fill()
            if slashed {
                // Same convention as the ".slash" SF Symbols: a diagonal bar with a clear gap.
                let slash = NSBezierPath()
                slash.move(to: NSPoint(x: 3, y: 15.2))
                slash.line(to: NSPoint(x: 15.5, y: 0.8))
                slash.lineCapStyle = .round
                slash.lineWidth = 3.4
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                slash.stroke()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                slash.lineWidth = 1.2
                slash.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = Edition.current.appName
        return image
    }
}

/// Closed clam in isometric view, drawn as a vector template image in the line style of the
/// menu bar's SF Symbols. Original artwork: the domed top valve, the wavy seam where the two
/// valves meet, the thin lower valve, and folds running from the hinge to the seam.
enum ClamGlyph {
    /// Canvas in points; the menu bar centers it vertically.
    static let size = NSSize(width: 20, height: 16)

    static let image = makeImage(slashed: false)
    static let slashedImage = makeImage(slashed: true)

    private static let lineWidth: CGFloat = 1.2

    private static func makeImage(slashed: Bool) -> NSImage {
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.set()
            let path = shape()
            path.lineWidth = lineWidth
            path.lineJoinStyle = .round
            path.lineCapStyle = .round
            path.stroke()
            if slashed {
                // Same convention as the ".slash" SF Symbols: a diagonal bar with a clear gap.
                let slash = NSBezierPath()
                slash.move(to: NSPoint(x: 4, y: 15.2))
                slash.line(to: NSPoint(x: 16.5, y: 0.8))
                slash.lineCapStyle = .round
                slash.lineWidth = lineWidth + 2.2
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                slash.stroke()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                slash.lineWidth = lineWidth
                slash.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = Edition.current.appName
        return image
    }

    /// Shape in points: the valves meet at both ends; the hinge is at the back, on top.
    private static let left = NSPoint(x: 1, y: 7.4)
    private static let right = NSPoint(x: 19, y: 8.4)
    private static let hinge = NSPoint(x: 11.4, y: 13.6)
    private static let scallops = 4

    private static func cubic(_ t: CGFloat, _ p0: NSPoint, _ p1: NSPoint, _ p2: NSPoint, _ p3: NSPoint) -> NSPoint {
        let m = 1 - t
        let a = m * m * m, b = 3 * m * m * t, c = 3 * m * t * t, d = t * t * t
        return NSPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
    }

    private static func shape() -> NSBezierPath {
        let path = NSBezierPath()
        // Top valve, seen from above: a dome from one end, over the hinge, to the other.
        path.move(to: left)
        path.curve(to: hinge, controlPoint1: NSPoint(x: 2.2, y: 11.6), controlPoint2: NSPoint(x: 6.8, y: 13.9))
        path.curve(to: right, controlPoint1: NSPoint(x: 15.6, y: 13.3), controlPoint2: NSPoint(x: 18.4, y: 11.2))
        // Lower valve: a thin band under the seam.
        path.move(to: left)
        path.curve(to: right, controlPoint1: NSPoint(x: 4, y: -0.6), controlPoint2: NSPoint(x: 15.5, y: -0.4))
        // Seam: the front of the margin, sagging toward the viewer, as scallops.
        let c1 = NSPoint(x: 5, y: 3.6), c2 = NSPoint(x: 14.5, y: 3.9)
        let joints = (0...scallops).map { cubic(CGFloat($0) / CGFloat(scallops), left, c1, c2, right) }
        path.move(to: left)
        for (start, end) in zip(joints, joints.dropFirst()) {
            let bulge = NSPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2 - 1.5)
            path.curve(to: end, controlPoint1: bulge, controlPoint2: bulge)
        }
        // Folds fanning out from the hinge to the joints between the scallops.
        for joint in joints.dropFirst().dropLast() {
            let start = NSPoint(x: hinge.x + (joint.x - hinge.x) * 0.28, y: hinge.y + (joint.y - hinge.y) * 0.28)
            let control = NSPoint(x: (start.x + joint.x) / 2 + (joint.x - hinge.x) * 0.15,
                                  y: (start.y + joint.y) / 2 + 0.8)
            path.move(to: start)
            path.curve(to: joint, controlPoint1: control, controlPoint2: control)
        }
        return path
    }
}

/// Slow pulse of the menu bar badge while the Mac stays awake, done by Core Animation on an
/// image view added to the status item button, so the window server animates it and the app does
/// nothing per frame. Swapping the icon image instead cost about 4.5 % of a core (measured
/// 2026-11-27): each swap makes macOS redraw the status item for every menu bar. Same approach
/// as RunCat Neo (runcat-dev/RunCatNeo, `RunnerLayer`), but with a template image view: a layer of
/// a fixed color stayed white on the menu bar of an unfocused display, which macOS greys
/// (compared 2026-12-02). The icon image keeps a dimmed badge for the other displays.
@MainActor
final class BadgeAnimator {
    /// Opacity of the badge in the icon image while the view pulses on top of it.
    static let dimmedOpacity: CGFloat = 0.35
    /// One step every 0.25 s: lights up quickly (0.5 s), fades slowly (1.25 s).
    static let opacitySteps: [Double] = [0, 0.5, 1, 0.8, 0.6, 0.4, 0.2]
    static let period: CFTimeInterval = 0.25 * Double(opacitySteps.count)

    private let badgeView = PassthroughImageView()
    private weak var button: NSStatusBarButton?
    private var shown: (MenuBarIconStyle, AwakeReason)?

    /// Whether the badge pulses (and the icon image should carry a dimmed badge).
    /// Off by default (setting in General), and never with "Reduce motion".
    static var enabled: Bool {
        UserDefaults.standard.bool(forKey: DefaultsKey.animateBadge)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    init() {
        badgeView.imageScaling = .scaleProportionallyUpOrDown
        badgeView.wantsLayer = true
        badgeView.setAccessibilityElement(false)  // the button says why the Mac stays awake
    }

    func update(_ state: MenuBarIconState, style: MenuBarIconStyle) {
        guard case .awake(let reason) = state, Self.enabled,
              let button = NSApp.statusItemButton, let layout = style.badgeLayout(reason) else {
            if case .awake = state {
                let windows = NSApp.windows.map { String(describing: type(of: $0)) }.joined(separator: ",")
                badgeLogger.info("badge: no status item button (windows: \(windows, privacy: .public))")
            }
            hide()
            return
        }
        // Where the button draws the icon: not centered when the time left is shown as a title.
        let bounds = button.bounds
        let imageRect = button.cell?.imageRect(forBounds: bounds)
            ?? NSRect(x: (bounds.width - layout.iconSize.width) / 2, y: (bounds.height - layout.iconSize.height) / 2,
                      width: layout.iconSize.width, height: layout.iconSize.height)
        var frame = layout.badge.offsetBy(dx: imageRect.minX, dy: imageRect.minY)
        if button.isFlipped { frame.origin.y = imageRect.minY + layout.iconSize.height - layout.badge.maxY }
        if let shown, shown == (style, reason), self.button === button, badgeView.superview === button {
            badgeView.frame = frame
            pulse()  // AppKit may drop a layer's animations when it redraws the view
            return
        }
        self.button = button
        let symbol = layout.symbol
        symbol.isTemplate = true
        badgeView.image = symbol
        badgeView.frame = frame
        if badgeView.superview !== button { button.addSubview(badgeView) }
        pulse()
        shown = (style, reason)
        badgeLogger.info("badge view \(NSStringFromRect(frame), privacy: .public) in \(NSStringFromRect(bounds), privacy: .public), flipped \(button.isFlipped)")
    }

    private func pulse() {
        guard let layer = badgeView.layer, layer.animation(forKey: "pulse") == nil else { return }
        // Discrete steps, not a smooth animation: a continuous one made the window server
        // recomposite the menu bar at the display refresh rate (+25 % of a core, measured
        // 2026-11-27); 4 steps per second look like a fade.
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = Self.opacitySteps
        pulse.calculationMode = .discrete
        pulse.duration = Self.period
        pulse.repeatCount = .infinity
        pulse.isRemovedOnCompletion = false
        layer.add(pulse, forKey: "pulse")
    }

    private func hide() {
        guard badgeView.superview != nil else { return }
        badgeView.layer?.removeAllAnimations()
        badgeView.removeFromSuperview()
        shown = nil
    }
}

/// Clicks go through to the status item button.
private final class PassthroughImageView: NSImageView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension NSApplication {
    /// The button of the `MenuBarExtra`'s status item (SwiftUI does not expose it).
    var statusItemButton: NSStatusBarButton? {
        for window in windows where String(describing: type(of: window)).contains("NSStatusBarWindow") {
            if let button = window.contentView?.firstSubview(of: NSStatusBarButton.self) { return button }
        }
        return nil
    }
}

private extension NSView {
    func firstSubview<T: NSView>(of type: T.Type) -> T? {
        if let match = self as? T { return match }
        for view in subviews {
            if let match = view.firstSubview(of: type) { return match }
        }
        return nil
    }
}

extension NSImage {
    /// The same image with a transparent margin on its right, kept as a template.
    func withTrailingMargin(_ margin: CGFloat) -> NSImage {
        let result = NSImage(size: NSSize(width: size.width + margin, height: size.height), flipped: false) { _ in
            self.draw(in: NSRect(origin: .zero, size: self.size))
            return true
        }
        result.isTemplate = isTemplate
        return result
    }
}
