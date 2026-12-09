import AppKit
import Combine
import SwiftUI
import SleepStewardShared

/// Menu bar item and menu (spec section 5 "Menu bar menu"), in AppKit: a SwiftUI `MenuBarExtra`
/// menu cannot style its items, and the header needs a bold title over grey, tight lines.
/// The menu is rebuilt each time it opens. Adapted from DigUp's status menu (MIT, notice in
/// `THIRD_PARTY_NOTICES.md`).
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    var openSettings: () -> Void = {}
    var openUntil: () -> Void = {}
    private var observers: [AnyCancellable] = []
    private var visibilityObservation: NSKeyValueObservation?

    init(model: AppModel) {
        self.model = model
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        // ⌘-drag out of the menu bar turns "Show in the menu bar" off, as MenuBarExtra did.
        statusItem.behavior = .removalAllowed
        statusItem.button?.setAccessibilityLabel("Sleep Steward")
        observers.append(model.objectWillChange.map { _ in () }
            .merge(with: NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).map { _ in () })
            .prepend(())
            .receive(on: RunLoop.main)  // after the change: objectWillChange fires before it
            .sink { [weak self] in self?.refreshButton() })
        visibilityObservation = statusItem.observe(\.isVisible, options: [.new]) { item, _ in
            let visible = item.isVisible
            Task { @MainActor in
                let defaults = UserDefaults.standard
                if (defaults.object(forKey: DefaultsKey.showMenuBarIcon) as? Bool ?? true) != visible {
                    defaults.set(visible, forKey: DefaultsKey.showMenuBarIcon)
                }
            }
        }
    }

    private func refreshButton() {
        let defaults = UserDefaults.standard
        let visible = defaults.object(forKey: DefaultsKey.showMenuBarIcon) as? Bool ?? true
        if statusItem.isVisible != visible { statusItem.isVisible = visible }
        guard let button = statusItem.button else { return }
        let style = MenuBarIconStyle.current
        let badgeOpacity = BadgeAnimator.enabled ? BadgeAnimator.dimmedOpacity : 1
        button.image = style.image(model.iconState, badgeOpacity: badgeOpacity)
        let timeLeft = defaults.bool(forKey: DefaultsKey.showTimeLeft) ? model.sessionTimeLeft : nil
        if button.title != (timeLeft ?? "") { button.title = timeLeft.map { " " + $0 } ?? "" }
        button.imagePosition = timeLeft == nil ? .imageOnly : .imageLeading
        button.setAccessibilityValue(model.sessionLine ?? model.statusLine)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        Self.fill(menu, model: model, openSettings: { [weak self] in self?.openSettings() },
                  openUntil: { [weak self] in self?.openUntil() })
    }

    /// `--dump-menu`: the menu as text, one item per line (title, shortcut, disabled, submenu
    /// indented), for the screenshot test plans. Builds it without a menu bar item.
    static func dump(model: AppModel) -> String {
        let menu = NSMenu()
        menu.autoenablesItems = false
        fill(menu, model: model, openSettings: {}, openUntil: {})
        return describe(menu, indent: "")
    }

    private static func describe(_ menu: NSMenu, indent: String) -> String {
        menu.items.map { item in
            if item.isSeparatorItem { return indent + "---" }
            if let header = item.view as? NSHostingView<MenuHeaderView> {
                let view = header.rootView
                let lines: [String] = view.lines.map { (line: MenuHeaderView.Line) -> String in
                    indent + "[header] " + (line.symbol.map { "(\($0)) " } ?? "") + line.text
                }
                return ([indent + "[header] " + view.title] + lines)
                    .joined(separator: "\n")
            }
            var line = indent + item.title
            if !item.keyEquivalent.isEmpty {
                let mask = item.keyEquivalentModifierMask
                let mods = (mask.contains(.control) ? "⌃" : "") + (mask.contains(.shift) ? "⇧" : "")
                    + (mask.contains(.option) ? "⌥" : "") + (mask.contains(.command) ? "⌘" : "")
                line += "  [" + mods + item.keyEquivalent.uppercased() + "]"
            }
            if !item.isEnabled { line += "  (disabled)" }
            if let submenu = item.submenu { line += "\n" + describe(submenu, indent: indent + "    ") }
            return line
        }.joined(separator: "\n")
    }

    private static func fill(_ menu: NSMenu, model: AppModel, openSettings: @escaping () -> Void,
                             openUntil: @escaping () -> Void) {
        menu.removeAllItems()
        // Header: while the Mac is kept awake (by Sleep Steward or another app), "Sleep prevented
        // for 12 min", then the session, the agents or apps, the other apps and the lid line (left
        // out when they override it); otherwise the lid line and hibernation.
        let header: MenuHeaderView
        if let title = model.sleepPreventedTitle {
            let lines: [MenuHeaderView.Line?] = [
                model.sessionLine.map { .init(symbol: AwakeReason.session.badgeSymbol, text: $0) },
                model.awakeLine.map { .init(symbol: model.awakeLineSymbol, text: $0) },
                model.blockersLine.map { .init(symbol: AwakeReason.others.badgeSymbol, text: $0) },
                model.lidLineOverridden ? nil : .init(symbol: model.statusLineSymbol, text: model.statusLine),
                model.sleepMenuLine.map { .init(symbol: "apple.logo", text: $0) },
                model.menuDetail.map { .init(symbol: model.menuDetailSymbol, text: $0) },
            ]
            header = MenuHeaderView(title: title, lines: lines.compactMap { $0 })
        } else {
            header = MenuHeaderView(title: model.statusLine,
                                    lines: [model.menuDetail.map { .init(symbol: model.menuDetailSymbol, text: $0) }].compactMap { $0 })
        }
        let headerItem = NSMenuItem()
        let view = NSHostingView(rootView: header)
        view.frame.size = view.fittingSize
        headerItem.view = view
        menu.addItem(headerItem)
        menu.addItem(.separator())
        // "Waiting for approval": the header cannot be clicked, so the way there comes first.
        if model.serviceState == .requiresApproval {
            menu.addItem(ActionMenuItem(String(localized: "Open System Settings…")) { [model] in
                model.openLoginItemsSettings()
            })
            menu.addItem(.separator())
        }

        // Always available, so a running session can be changed in two clicks.
        if model.serviceRunning {
            let stayAwake = NSMenuItem(title: String(localized: "Stay Awake"), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            submenu.addItem(ActionMenuItem(String(localized: "Until I Turn It Off")) { [model] in
                model.startSession(minutes: nil)
            })
            submenu.addItem(.separator())
            for minutes in AppModel.sessionDurations {
                submenu.addItem(ActionMenuItem(AppModel.durationTitle(minutes)) { [model] in
                    model.startSession(minutes: minutes)
                })
            }
            submenu.addItem(.separator())
            submenu.addItem(ActionMenuItem(String(localized: "Until…")) { openUntil() })
            stayAwake.submenu = submenu
            menu.addItem(stayAwake)
        }
        if model.sessionLine != nil {
            menu.addItem(ActionMenuItem(String(localized: "Turn Off Stay Awake")) { [model] in
                model.stopSession()
            })
            if model.status?.session?.until != nil {
                menu.addItem(ActionMenuItem(String(localized: "Add 30 Minutes")) { [model] in
                    model.extendSession()
                })
            }
        }
        let shortcuts = UserDefaults.standard.bool(forKey: DefaultsKey.keyboardShortcuts)
        let sleep = ActionMenuItem(String(localized: "Sleep Now")) { [model] in model.sleepNow() }
        sleep.isEnabled = model.serviceRunning
        if shortcuts {
            sleep.keyEquivalent = "s"
            sleep.keyEquivalentModifierMask = [.control, .command]
        }
        menu.addItem(sleep)
        if Edition.current.hasBackgroundService {
            let hibernate = ActionMenuItem(String(localized: "Hibernate Now")) { [model] in
                model.confirmHibernateNow()
            }
            hibernate.isEnabled = model.serviceRunning
            if shortcuts {
                hibernate.keyEquivalent = "s"
                hibernate.keyEquivalentModifierMask = [.shift, .control, .command]
            }
            menu.addItem(hibernate)
        }
        if Edition.current == .full {
            menu.addItem(.separator())
            menu.addItem(ActionMenuItem(String(localized: "Donate…")) {
                NSWorkspace.shared.open(Links.donation)
            })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(String(localized: "Settings…"), key: ",") {
            openSettings()
        })
        let updater = UpdaterModel.shared
        if updater.isAvailable {
            let title = updater.updateAvailable ? String(localized: "Update Available…") : String(localized: "Check for Updates…")
            let item = ActionMenuItem(title) { updater.checkForUpdates() }
            item.isEnabled = updater.canCheckForUpdates
            menu.addItem(item)
        }
        menu.addItem(ActionMenuItem(String(localized: "Quit Sleep Steward"), key: "q") { [model] in
            model.quit()
        })
    }

    /// No images in the menu, on any macOS: macOS 27 hides them by default, earlier versions
    /// would show them.
    private static func ActionMenuItem(_ title: String, key: String = "",
                                handler: @escaping () -> Void) -> NSMenuItem {
        let action = MenuAction(handler)
        let item = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: key)
        item.target = action
        item.representedObject = action  // `target` is weak; this keeps the action alive
        return item
    }
}

/// Runs a closure from a menu item.
private final class MenuAction: NSObject {
    let handler: () -> Void

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    @objc func run() { handler() }
}

/// Top of the menu: a bold title, like the headers of other menu bar apps, over the reasons in
/// smaller grey lines, each after a symbol in one grey like the menu bar's (no color). Not an
/// action.
struct MenuHeaderView: View {
    struct Line {
        let symbol: String?
        let text: String
    }

    let title: String
    let lines: [Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.system(size: NSFont.menuFont(ofSize: 0).pointSize, weight: .semibold))
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: line.symbol ?? "circle")
                            .symbolRenderingMode(.monochrome)
                            .opacity(line.symbol == nil ? 0 : 1)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text(verbatim: line.text)
                    }
                }
            }
            .font(.system(size: NSFont.smallSystemFontSize))
            .foregroundStyle(.secondary)
        }
        .fixedSize()
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
