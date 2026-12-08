import AppKit
import SwiftUI
import SleepStewardAppCore
import SleepStewardShared

/// The sleep journal (spec H3): what the Mac did, by day, newest first.
struct JournalView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            let days = SleepLog.journal(from: model.sleepLog)
            if days.isEmpty {
                Text("Nothing recorded yet.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                header
                Divider()
                // Not a `List`: VoiceOver stopped at the first day's name (reported 2026-11-28).
                ScrollView {
                    // Not `Section` headers: VoiceOver would read them after all the rows.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(days) { day in
                            dayHeader(day.date)
                            ForEach(day.entries) { entry in
                                JournalRow(entry: entry)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 4)
                                Divider()
                                    .padding(.horizontal, 16)
                            }
                        }
                    }
                }
            }
            Divider()
            HStack {
                Text("Kept for 30 days, on this Mac only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Copy") { copy(days) }
                    .disabled(days.isEmpty)
            }
                .padding(8)
        }
        .frame(minWidth: 420, minHeight: 300)
        // The window stays open while the Mac sleeps: read again when coming back to it.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            model.loadSleepLog()
        }
    }

    /// Names the columns of `JournalRow`, and stays in place while the list scrolls.
    private var header: some View {
        HStack(spacing: JournalRow.columnSpacing) {
            Text("Time")
                .frame(width: JournalRow.timeWidth, alignment: .leading)
            Text("Activity")
            Spacer(minLength: 8)
            // A desktop Mac has no battery: its rows never show a level.
            if Mac.hasLid { Text("Battery") }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 16)  // as the rows
        .padding(.vertical, 8)
        .accessibilityHidden(true)  // each row reads on its own
    }

    private func dayHeader(_ day: Date) -> some View {
        Text(title(day))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    /// The journal as shown, as text (to paste in a message rather than send screenshots).
    private func copy(_ days: [JournalDay]) {
        let text = days.map { day in
            ([title(day.date)] + day.entries.map { JournalRow(entry: $0).plainText }).joined(separator: "\n")
        }.joined(separator: "\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        VoiceOver.say(String(localized: "Journal copied"))
    }

    private func title(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

private struct JournalRow: View {
    static let columnSpacing: CGFloat = 12
    static let timeWidth: CGFloat = 84

    let entry: JournalEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Self.columnSpacing) {
            // Seconds: several events often share a minute.
            Text(entry.event.date.formatted(date: .omitted, time: .standard))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: Self.timeWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    switch entry.event.severity {
                    case .warning:
                        Text(verbatim: "⚠️").accessibilityLabel(Text("Warning"))
                    case .critical:
                        Text(verbatim: "🛑").accessibilityLabel(Text("Problem"))
                    case .info:
                        EmptyView()
                    }
                    Text(title)
                }
                if let summary {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let percent = entry.event.batteryPercent {
                Text(verbatim: percent.formatted(.percent))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Battery \(percent) %"))
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "07:42:10  Woke up · Keyboard, mouse or trackpad  85 %".
    var plainText: String {
        var line = entry.event.date.formatted(date: .omitted, time: .standard) + "  " + title
        if let summary { line += " · " + summary }
        if let percent = entry.event.batteryPercent { line += "  " + percent.formatted(.percent) }
        return line
    }

    private var title: String {
        switch entry.event.kind {
        case .lidClosed: String(localized: "Lid closed")
        case .lidOpened: String(localized: "Lid opened")
        case .sleep: String(localized: "Went to sleep")
        case .hibernate: String(localized: "Hibernated")
        case .hibernateCancelled: String(localized: "Hibernation cancelled")
        case .sleepRequested: String(localized: "Sleep Now requested in Sleep Steward")
        case .hibernateRequested: String(localized: "Hibernate Now requested in Sleep Steward")
        case .wake:
            entry.event.detail == SleepLog.wakeLidClosed ? String(localized: "Woke up with the lid closed")
                : String(localized: "Woke up")
        case .keptAwake:
            entry.event.detail == JournalDetail.cannotStayAwake
                ? String(localized: "Could not stay awake with the lid closed")
                : String(localized: "Staying awake with the lid closed")
        case .keepAwakeEnded: String(localized: "Stopped staying awake")
        case .thermalChanged:
            switch thermalLevel {
            case .nominal: String(localized: "Temperature back to normal")
            case .moderate: String(localized: "Mac warm")
            case .heavy: String(localized: "Mac hot")
            case .trapping, .sleeping: String(localized: "Mac very hot")
            case nil: String(localized: "Temperature changed")
            }
        case .startup: String(localized: "Mac started up")
        case .shutdown: String(localized: "Mac shut down or restarted")
        case .serviceRestarted: String(localized: "Background service restarted")
        case .appLaunched:
            entry.event.detail == SleepLog.updated ? String(localized: "Sleep Steward updated") : String(localized: "Sleep Steward opened")
        case .appQuit:
            entry.event.detail == SleepLog.unexpected ? String(localized: "Sleep Steward stopped unexpectedly")
                : String(localized: "Sleep Steward quit")
        case .adapterConnected: String(localized: "Power adapter plugged in")
        case .adapterDisconnected: String(localized: "Power adapter unplugged")
        case .hibernateModeChanged: String(localized: "Hibernation mode changed")
        case .diskMounted: String(localized: "Disk mounted")
        case .diskUnmounted:
            entry.event.detail == SleepLog.locked ? String(localized: "Disk unmounted and locked")
                : String(localized: "Disk unmounted")
        case .diskRemoved: String(localized: "Disk removed without being ejected")
        case .displaysOff: String(localized: "Screens turned off")
        case .displaysOn: String(localized: "Screens turned on")
        case .displayConnected: String(localized: "External screen connected")
        case .displayDisconnected: String(localized: "External screen disconnected")
        case .screenLocked: String(localized: "Session locked")
        case .screenUnlocked: String(localized: "Session unlocked")
        case .sleepPrevented: String(localized: "Sleep prevented")
        }
    }

    private var thermalLevel: ThermalLevel? {
        entry.event.thermal.flatMap(ThermalLevel.init(rawValue:))
    }

    /// Lines that say how warm the Mac was: those of sleeping and staying awake, where heat counts.
    private static let heatKinds: Set<SleepEvent.Kind> = [.sleep, .wake, .hibernate, .keptAwake, .keepAwakeEnded]

    /// How warm the Mac was, only when warmer than normal and not already said by the line.
    private var heat: String? {
        guard Self.heatKinds.contains(entry.event.kind),
              !(entry.event.kind == .keepAwakeEnded && entry.event.detail == KeepAwakeEnd.heat.rawValue) else { return nil }
        switch thermalLevel {
        case .moderate: return String(localized: "Mac warm")
        case .heavy: return String(localized: "Mac hot")
        case .trapping, .sleeping: return String(localized: "Mac very hot")
        case .nominal, nil: return nil
        }
    }

    /// The reason, then how the sleep that just ended went.
    private var summary: String? {
        var parts: [String] = []
        let detail = entry.event.detail ?? ""
        let names = entry.event.names ?? []
        switch entry.event.kind {
        case .sleep:
            if let cause = entry.event.sleepCause.flatMap(SleepCause.init), let text = text(cause, app: names.first) {
                parts.append(text)
            }
        case .wake:
            if let reason = entry.event.wakeReason.flatMap(WakeReason.init) { parts.append(text(reason)) }
            if let fromDisk = entry.event.fromDisk {
                parts.append(fromDisk ? String(localized: "resumed from disk") : String(localized: "resumed from memory"))
            }
            if let count = entry.event.darkWakes, count > 0 {
                parts.append(String(localized: "woke briefly \(count) times"))
            }
        case .startup where detail == SleepLog.unexpected:
            parts.append(String(localized: "after an unexpected shutdown (power cut, crash or forced shutdown)"))
        case .serviceRestarted:
            parts.append(String(localized: "after it stopped unexpectedly"))
        case .appLaunched:
            if let version = names.first { parts.append(String(localized: "version \(version)")) }
        case .appQuit where detail == SleepLog.unexpected:
            parts.append(String(localized: "crash or forced quit"))
        case .hibernateModeChanged where names.count == 2:
            parts.append(String(localized: "from \(names[0]) to \(names[1]), by another app or command"))
        case .sleepPrevented:
            parts.append(String(localized: "kept awake by \(names.formatted(.list(type: .and)))"))
        case .diskMounted, .diskUnmounted, .diskRemoved, .displayConnected, .displayDisconnected:
            if let name = names.first { parts.append(name) }
        case .keptAwake:
            if detail == JournalDetail.cannotStayAwake {
                parts.append(String(localized: "Needs an external screen and the power adapter"))
            } else if let reason = KeepAwakeReason(rawValue: detail) { parts.append(text(reason)) }
        case .keepAwakeEnded:
            if let reason = KeepAwakeEnd(rawValue: detail) { parts.append(text(reason)) }
        default:
            break
        }
        if let heat { parts.append(heat) }
        if let session = entry.asleep, let end = session.end {
            parts.append(String(localized: "asleep \(duration(from: session.start, to: end))"))
            if let used = session.batteryUsed, used > 0 { parts.append(String(localized: "battery −\(used)%")) }
            // "Resumed from disk" already says it.
            if session.hibernated, entry.event.fromDisk == nil { parts.append(String(localized: "hibernated")) }
        }
        guard let first = parts.first else { return nil }
        // Names (disks, screens) keep their own case.
        if !names.contains(first) { parts[0] = first.prefix(1).uppercased() + first.dropFirst() }
        return parts.joined(separator: " · ")
    }

    private func text(_ reason: WakeReason) -> String {
        switch reason {
        case .lid: String(localized: "lid opened")
        case .keyboard: String(localized: "keyboard")
        case .trackpad: String(localized: "trackpad")
        case .powerAdapter: String(localized: "power adapter")
        case .network: String(localized: "network")
        case .scheduled: String(localized: "scheduled wake")
        case .user: String(localized: "keyboard, mouse or trackpad")
        case .powerButton: String(localized: "power button")
        case .maintenance: String(localized: "maintenance")
        case .other: String(localized: "other reason")
        }
    }

    private func text(_ cause: SleepCause, app: String?) -> String? {
        switch cause {
        case .appleMenu: String(localized: "Apple menu")
        case .sleepSteward: String(localized: "asked by Sleep Steward")
        case .app: app.map { String(localized: "asked by \($0)") }
        case .idle: String(localized: "inactivity")
        case .lid: String(localized: "lid closed")
        case .powerButton: String(localized: "power button")
        case .backToSleep: String(localized: "back to sleep after a maintenance wake")
        case .other: nil
        }
    }

    private func text(_ reason: KeepAwakeReason) -> String {
        switch reason {
        case .session: String(localized: "Stay Awake from the menu")
        case .agents: String(localized: "AI agents working")
        case .apps: String(localized: "apps working")
        case .rule: String(localized: "rule")
        }
    }

    private func text(_ reason: KeepAwakeEnd) -> String {
        switch reason {
        case .finished: String(localized: "work finished")
        case .sessionEnded: String(localized: "Stay Awake ended")
        case .changed: String(localized: "settings or conditions changed")
        case .maxDuration: String(localized: "longest time reached")
        case .heat: String(localized: "Mac too hot")
        case .unplugged: String(localized: "power adapter unplugged")
        case .batteryFloor, .lowBattery: String(localized: "battery too low")
        case .appQuit: String(localized: "Sleep Steward quit")
        case .appUnresponsive: String(localized: "Sleep Steward stopped responding")
        }
    }

    private func duration(from start: Date, to end: Date) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        return formatter.string(from: max(60, end.timeIntervalSince(start))) ?? "–"
    }
}

/// Journal details written by the app alone (the Mac App Store edition), next to the daemon's.
enum JournalDetail {
    /// The edition cannot keep a Mac awake with the lid closed without a screen and the adapter.
    static let cannotStayAwake = SleepLog.cannotStayAwake
}
