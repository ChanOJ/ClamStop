import AppKit
import SleepStewardAppCore
import Combine
import SwiftUI

/// State of the "Hibernate now?" window (view state lives here: no `@State` with the Command
/// Line Tools).
@MainActor
final class HibernateConfirmModel: ObservableObject {
    struct Row: Identifiable {
        let id: String  // BSD name
        let name: String
        let icon: NSImage
        var encrypted = false
        var state: VolumeState?
    }

    /// Seconds before it hibernates by itself, once no disk is left: 5 s was too short to read.
    static let countdown = 10

    @Published var rows: [Row]
    @Published var secondsLeft = countdown
    /// A click in the window, outside its buttons, stops the countdown to read; another goes on.
    @Published var paused = false
    @Published var showHelp = false
    /// True to hibernate.
    var decide: (Bool) -> Void = { _ in }

    init(rows: [Row]) {
        self.rows = rows
    }

    /// A disk is still mounted: no countdown, and "Hibernate" stays off.
    var waiting: Bool { rows.contains { $0.state != .unmounted } }
    var blocked: Bool { rows.contains { if case .busy = $0.state { true } else { false } } }
}

/// Hibernation blacks out the screen and the Mac does not answer for a while, so say it first.
struct HibernateConfirmView: View {
    @ObservedObject var model: HibernateConfirmModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                Text("Hibernate now?")
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                // With disks, the explanation makes room for them behind ⓘ.
                if !model.rows.isEmpty {
                    HelpButton("About hibernation", isPresented: $model.showHelp) {
                        explanation
                            .frame(width: 240, alignment: .leading)
                            .padding(14)
                    }
                }
            }
            .padding(.top, 14)
            if model.rows.isEmpty {
                explanation
                    .font(.callout)
                    .padding(.top, 8)
            } else {
                disks
            }
            HStack(spacing: 8) {
                Button { model.decide(false) } label: { Text("Cancel").frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction)
                Button { model.decide(true) } label: {
                    // Smaller rather than cut: the countdown must show (ja).
                    countdownLabel
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.waiting)
            }
            .controlSize(.large)
            .padding(.top, 18)
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            if !model.waiting { model.paused.toggle() }
        }
    }

    private var countdownLabel: Text {
        if model.waiting { return Text("Hibernate") }
        // ⏸ (U+23F8): the number stays, so the person sees where it stopped.
        return model.paused ? Text("Hibernate (\(model.secondsLeft) ⏸)") : Text("Hibernate (\(model.secondsLeft))")
    }

    private var explanation: some View {
        Text("Your Mac saves its memory to disk, then turns off. The screen goes black and the Mac does not respond until it is done, which can take a moment.")
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var disks: some View {
        Text("Hibernation can cut the power to external disks, so Sleep Steward unmounts them first, and mounts them again when your Mac wakes.")
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
        VStack(spacing: 0) {
            ForEach(model.rows) { row in
                if row.id != model.rows.first?.id { Divider().padding(.leading, 40) }
                HibernateDiskRow(row: row)
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
        .padding(.top, 12)
        if model.blocked {
            Text("Quit the apps using them or eject the disks yourself: Sleep Steward keeps trying.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
    }
}

/// As in the Finder: the volume's own icon and name, with where it stands.
private struct HibernateDiskRow: View {
    let row: HibernateConfirmModel.Row

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: row.icon)
                .resizable()
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: row.name)
                status
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                if row.encrypted {
                    // The sign flows with the text: the person has a step to take at wake.
                    (Text(Image(systemName: "exclamationmark.triangle.fill")).foregroundColor(.orange)
                        + Text(verbatim: " ")
                        + Text("Encrypted: Sleep Steward unlocks it after the wake with the password saved in your keychain. If macOS asks, enter your login password and click **Always Allow**."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                switch row.state {
                case .busy: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                case .unmounted: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .unmounting, nil: ProgressView().controlSize(.small)
                }
            }
            .accessibilityHidden(true)  // the status says it
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var status: Text {
        switch row.state {
        case .unmounted: Text("Unmounted").foregroundStyle(.secondary)
        case .busy(let apps) where !apps.isEmpty:
            Text("In use by \(apps.formatted(.list(type: .and)))").foregroundStyle(.orange)
        case .busy: Text("In use").foregroundStyle(.orange)
        case .unmounting, nil: Text("Unmounting…").foregroundStyle(.secondary)
        }
    }
}

/// Runs the window, modally. With external disks (full edition) they are unmounted meanwhile,
/// and the countdown waits until none is left.
@MainActor
enum HibernateConfirm {
    /// Seconds between two attempts on a busy disk.
    private static let retryInterval = 2

    /// A window like an alert's: no title bar to see, nor room left for one.
    static func panel(model: HibernateConfirmModel) -> NSPanel {
        let controller = NSHostingController(rootView: HibernateConfirmView(model: model))
        // Sized by `fit`, never from inside a layout pass: with `.preferredContentSize`, a disk
        // row changing while the window opened made AppKit loop on its constraints and abort
        // (seen twice on 2026-12-04, 1.1.0-rc.2).
        controller.sizingOptions = []
        controller.safeAreaRegions = []
        let panel = NSPanel(contentViewController: controller)
        panel.styleMask = [.titled, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.title = String(localized: "Hibernate now?")  // for VoiceOver
        panel.isReleasedWhenClosed = false
        fit(panel)
        return panel
    }

    /// The window's size to its content, top edge kept in place.
    static func fit(_ panel: NSPanel) {
        guard let controller = panel.contentViewController as? NSHostingController<HibernateConfirmView> else { return }
        let size = controller.sizeThatFits(in: NSSize(width: 10_000, height: 10_000))
        guard size.width > 0, size.height > 0, panel.contentRect(forFrameRect: panel.frame).size != size else { return }
        var frame = panel.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: panel.frame.minX, y: panel.frame.maxY - frame.height)
        panel.setFrame(frame, display: true)
    }

    /// True to go on and hibernate.
    static func run(disks: ExternalDisks?) -> Bool {
        // Icons are read now: an unmounted volume has none left.
        let model = HibernateConfirmModel(rows: (disks?.volumes ?? []).map {
            .init(id: $0.bsdName, name: $0.name, icon: NSWorkspace.shared.icon(forFile: $0.path),
                  encrypted: $0.encrypted)
        })
        model.decide = { NSApp.stopModal(withCode: $0 ? .OK : .cancel) }
        let panel = panel(model: model)
        // After the change, outside SwiftUI's update: a row's text changes the height.
        let resize = model.objectWillChange.sink { _ in
            DispatchQueue.main.async { fit(panel) }
        }

        disks?.onChange = { [weak disks] in
            for index in model.rows.indices { model.rows[index].state = disks?.states[model.rows[index].id] }
        }
        disks?.unmount()
        var ticks = 0
        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated {
                ticks += 1
                if model.waiting {
                    model.secondsLeft = HibernateConfirmModel.countdown
                    model.paused = false
                    if ticks % retryInterval == 0 { disks?.unmount() }
                } else if model.paused {
                    return
                } else if model.secondsLeft > 1 {
                    model.secondsLeft -= 1
                } else {
                    model.decide(true)
                }
            }
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        NSApp.activate()
        panel.center()
        let confirmed = NSApp.runModal(for: panel) == .OK
        timer.invalidate()
        panel.orderOut(nil)
        disks?.onChange = {}
        resize.cancel()
        return confirmed
    }
}
