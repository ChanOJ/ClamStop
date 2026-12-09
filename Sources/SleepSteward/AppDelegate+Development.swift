import AppKit
import SwiftUI
import SleepStewardAppCore
import SleepStewardShared

// Command-line development aids, for docs and reviews. Their flags are listed in
// `Main.developmentRunFlags`, so that such runs start without a menu bar item.
extension AppDelegate {
    /// Development aids, for docs and reviews (no Screen Recording permission needed):
    /// - `--appearance light|dark`: force the appearance;
    /// - `--export-icons dir`: write the menu bar icons in every state to PNG files and quit;
    /// - `--export-illustration file.png`: write `ApprovalIllustration` to a PNG and quit
    ///   (README images); returns true then;
    /// - `--export-diagnostics file.txt`: write what "Copy Diagnostics" copies and quit; returns
    ///   true then.
    func runDevelopmentCommands() -> Bool {
        switch Self.argument(after: "--appearance") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        if let directory = Self.argument(after: "--export-icons") {
            // Menu bar icons in every state, 4x, black on clear (review aid).
            for style in MenuBarIconStyle.allCases {
                for (name, state) in [("active", MenuBarIconState.active), ("agents", .awake(.agents)),
                                      ("session", .awake(.session)), ("app", .awake(.app)), ("others", .awake(.others)),
                                      ("inactive", .inactive)] {
                    let image = style.image(state)
                    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * 4),
                                               pixelsHigh: Int(image.size.height * 4), bitsPerSample: 8,
                                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    rep.size = image.size
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                    image.draw(in: NSRect(origin: .zero, size: image.size))
                    NSGraphicsContext.restoreGraphicsState()
                    let url = URL(fileURLWithPath: directory).appendingPathComponent("\(style.rawValue)-\(name).png")
                    Self.writePNG(rep, to: url)
                }
            }
            NSApp.terminate(nil)
            return true
        }
        if let path = Self.argument(after: "--export-menu-header") {
            // The menu header with sample lines, 2x, on the menu's background (review aid).
            let header = MenuHeaderView(title: String(localized: "Sleep prevented for \(12) min"),
                                        lines: [.init(symbol: AwakeReason.agents.badgeSymbol,
                                                      text: String(localized: "Staying awake while \("Claude Code") works")),
                                                .init(symbol: AwakeReason.others.badgeSymbol,
                                                      text: String(localized: "Kept awake by \("Claude")")),
                                                .init(symbol: "apple.logo",
                                                      text: String(localized: "> Sleep is greyed out: use Sleep Now",
                                                                   comment: "After the Apple logo, for the Apple menu")),
                                                .init(symbol: "battery.75percent",
                                                      text: String(localized: "Stops using the battery after 1 hour asleep"))])
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, NSApp.effectiveAppearance.name == .darkAqua ? .dark : .light)
            let renderer = ImageRenderer(content: header)
            renderer.scale = 2
            if let image = renderer.cgImage {
                let rep = NSBitmapImageRep(cgImage: image)
                Self.writePNG(rep, to: URL(fileURLWithPath: path))
            }
            NSApp.terminate(nil)
            return true
        }
        if let path = Self.argument(after: "--export-diagnostics") {
            Task {
                await model.readServiceOnce()
                let text = await model.diagnosticsText()
                do {
                    try text.write(toFile: path, atomically: true, encoding: .utf8)
                } catch {
                    FileHandle.standardError.write(Data("cannot write \(path): \(error)\n".utf8))
                }
                NSApp.terminate(nil)
            }
            return true
        }
        guard let path = Self.argument(after: "--export-illustration") else { return false }
        do {
            try ApprovalIllustration.export(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("cannot write \(path): \(error)\n".utf8))
        }
        NSApp.terminate(nil)
        return true
    }

    /// A PNG of `rep`; a failure is printed on standard error, like the other exports.
    private static func writePNG(_ rep: NSBitmapImageRep, to url: URL) {
        do {
            guard let data = rep.representation(using: .png, properties: [:]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            try data.write(to: url)
        } catch {
            FileHandle.standardError.write(Data("cannot write \(url.path): \(error)\n".utf8))
        }
    }

    private static func argument(after name: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// Development aid: `Sleep Steward --snapshot /path/to/file.png [--tab name]
    /// [--show-help [agent|codex]] [--welcome step] [--until] [--journal] [--awake] [--edit-rule]` renders
    /// a window to a PNG file and quits (no Screen Recording permission needed), for docs and
    /// reviews. Nothing shows on screen (`OffScreenWindow`). A development run
    /// without `--snapshot` has nothing to do and quits too.
    func snapshotIfRequested() {
        if let path = Self.argument(after: "--dump-menu") {
            // With `--preview-settings [--preview-session]`: the menu as text (test plans).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [model] in
                try? StatusMenuController.dump(model: model).appending("\n")
                    .write(toFile: path, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            return
        }
        guard let path = Self.argument(after: "--snapshot") else {
            if Main.isDevelopmentRun { NSApp.terminate(nil) }
            return
        }
        let args = CommandLine.arguments
        let url = URL(fileURLWithPath: path)
        // SwiftUI only builds its accessibility tree for an assistive technology.
        #if !APPSTORE
        if args.contains("--dump-accessibility") {
            NSApp.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"),
                          with: NSNumber(value: true), with: "AXEnhancedUserInterface")
        }
        #endif
        // A popover or a sheet would be placed on screen: its content gets a window of its own.
        var contentWindow: FittedWindow?
        if args.contains("--show-help") {
            let help = args.contains("codex") ? AnyView(CodexHookHelpView(heard: false))
                : args.contains("agent") ? AnyView(AgentHelpView()) : AnyView(LidHelpView())
            contentWindow = FittedWindow(title: Edition.current.appName, model: model, rootView: help)
        } else if args.contains("--hibernate-confirm") {
            // Sample external disks, never unmounted.
            let icon = NSWorkspace.shared.icon(forFile: "/")
            // `no-disk`: the window without any external disk.
            let sample = HibernateConfirmModel(rows: args.contains("no-disk") ? [] : [
                .init(id: "a", name: "Photos", icon: icon,
                      state: .busy(["Capture One", "Finder", "HandBrake", "Photos"])),
                .init(id: "b", name: "Backup", icon: icon, encrypted: true, state: .unmounted),
            ])
            // `paused`: every disk unmounted, the countdown stopped by a click.
            if args.contains("paused") {
                sample.rows.removeFirst()
                sample.secondsLeft = 6
                sample.paused = true
            }
            // The window itself, as shown for real.
            let panel = HibernateConfirm.panel(model: sample)
            panel.setFrameOrigin(NSPoint(x: -4000, y: -4000))
            panel.orderFront(nil)
        } else if args.contains("--edit-rule") {
            contentWindow = FittedWindow(title: Edition.current.appName, model: model,
                                         rootView: RuleEditor(model: model))
        }
        if let contentWindow {
            contentWindow.show()
        } else if let step = Self.argument(after: "--welcome").flatMap(Int.init) {
            model.firstRunStep = step
            if args.contains("agents") { model.firstRunChoice = .agents }
            showWelcome()
        } else if args.contains("--until") {
            showSessionUntil()
        } else if args.contains("--journal") {
            showJournal()
            // Tall enough for every sample entry: the UI test plans read them all.
            journalWindow?.setContentSize(NSSize(width: 520, height: 1200))
        } else if args.contains("--awake") {
            showAwake()
        } else {
            showSettings()
        }
        // Each window (normally one) to file.png, file.1.png, …
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [contentWindow] in
            defer {
                withExtendedLifetime(contentWindow) {}
                NSApp.terminate(nil)
            }
            let windows = NSApp.windows.filter { $0.isVisible && $0.contentView != nil && $0.frame.width > 50 }
            for (index, window) in windows.enumerated() {
                guard let view = window.contentView?.superview,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let target = index == 0 ? url : url.deletingPathExtension()
                    .appendingPathExtension("\(index)").appendingPathExtension("png")
                Self.writePNG(rep, to: target)
            }
            // Development aid (`--dump-accessibility`, with `--snapshot`): what VoiceOver is
            // given, printed as a tree.
            #if !APPSTORE
            if args.contains("--dump-accessibility") {
                windows.forEach { Self.dumpAccessibility($0, depth: 0) }
                fflush(stdout)
            }
            #endif
        }
    }

    #if !APPSTORE
    private static func dumpAccessibility(_ element: NSObject, depth: Int) {
        func read(_ name: String, of element: NSObject) -> Any? {
            let selector = NSSelectorFromString(name)
            guard element.responds(to: selector) else { return nil }
            return element.perform(selector)?.takeUnretainedValue()
        }
        let texts = ["accessibilityRole", "accessibilityLabel", "accessibilityTitle", "accessibilityValue"]
            .map { name in read(name, of: element).map { "\($0)" } ?? "" }
        // Controls can take their name from a neighbouring text.
        let titledBy = (read("accessibilityTitleUIElement", of: element) as? NSObject)
            .flatMap { read("accessibilityValue", of: $0) }
        print(String(repeating: "  ", count: depth)
              + "\(texts[0]) label=\(texts[1]) title=\(texts[2]) value=\(texts[3])"
              + (titledBy.map { " titled by=\($0)" } ?? ""))
        guard depth < 20 else { return }
        for child in read("accessibilityChildren", of: element) as? [NSObject] ?? [] {
            dumpAccessibility(child, depth: depth + 1)
        }
    }
    #endif
}
