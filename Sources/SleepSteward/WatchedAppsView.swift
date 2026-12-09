import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SleepStewardShared

/// Stay Awake: the apps and commands that keep the Mac awake while they work (spec C5).
struct WatchedAppsSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Section {
            OptionRow(title: "Stay awake while these apps work",
                      note: Mac.hasLid
                          ? "While one of them is busy, your Mac stays awake, even with the lid closed. It sleeps as usual about \(Int(AppTracker.gracePeriod)) seconds after they are all done, in case one starts again."
                          : "While one of them is busy, your Mac stays awake. It sleeps as usual about \(Int(AppTracker.gracePeriod)) seconds after they are all done, in case one starts again.") {
                Menu("Add App…") {
                    // The AI apps come with "Stay awake while AI agents work".
                    ForEach(model.knownApps.filter { known in
                        !KnownApps.isAI(known) && !model.settings.watchedApps.contains { $0.watchesTheSame(as: known) }
                    }) { app in
                        Button(app.name) { model.watch(app) }
                    }
                    Divider()
                    Button("Other App…") { model.chooseAppToWatch() }
                    Button("Command…") { model.askForCommandToWatch() }
                }
                .fixedSize()
            }
            ForEach(model.settings.watchedApps.filter { !KnownApps.isAI($0) }) { app in
                WatchedAppRow(model: model, app: app)
            }
        } footer: {
            Footnote(Mac.hasLid
                     ? "An app works when it keeps your Mac awake on its own or uses the processor or the GPU. With the lid closed, the guards of the Safety tab apply."
                     : "An app works when it keeps your Mac awake on its own or uses the processor or the GPU.")
        }
        .disabled(!model.serviceRunning || !model.settings.enabled)
        .onAppear { model.findKnownApps() }
    }
}

struct WatchedAppRow: View {
    @ObservedObject var model: AppModel
    let app: WatchedApp
    /// AI apps follow the agents switch: no button of their own.
    var removable = true

    var body: some View {
        HStack(spacing: 10) {
            icon
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)
            Text(verbatim: app.name)
            Spacer(minLength: 8)
            if let state = model.status?.apps?.first(where: { $0.id == app.id })?.state {
                Text(title(state))
                    .foregroundStyle(state == .working || state == .finishing ? Color.accentColor : Color.secondary)
            }
            if removable {
                Button { model.stopWatching(app) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless)
                    .help("Remove from the list")
                    .accessibilityLabel(Text("Remove \(app.name) from the list"))
            }
        }
    }

    @ViewBuilder private var icon: some View {
        if let path = app.bundlePath, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
        } else {
            Image(systemName: "terminal")
                .foregroundStyle(.secondary)
        }
    }

    private func title(_ state: WatchedAppActivity.State) -> LocalizedStringKey {
        switch state {
        case .notRunning: "Not running"
        case .idle: "Idle"
        case .working: "Working now"
        case .finishing: "Finishing"
        }
    }
}

/// Apps and commands known for their long jobs, offered when they are on this Mac.
enum KnownApps {
    private struct Candidate {
        let name: String
        /// Beginning of the app bundle's name (Premiere Pro carries the year).
        var appName: String?
        /// A longer bundle name that belongs to another candidate (Lightroom Classic for Lightroom).
        var notAppName: String?
        var executables: [String] = []
        /// Files whose presence shows the commands are installed.
        var commandFiles: [String] = []
        /// An AI app with no hook for its tasks: watched while "Stay awake while AI agents work"
        /// is on, and listed with the agents rather than offered under "Add App…".
        var ai = false
    }

    /// - Parameter folder: the tool's own folder in the home folder (`.opencode/bin`), if any.
    private static func commands(_ name: String, folder: String? = nil) -> [String] {
        (["/opt/homebrew/bin/", "/usr/local/bin/", NSHomeDirectory() + "/.local/bin/"]
            + (folder.map { [NSHomeDirectory() + "/\($0)/"] } ?? [])).map { $0 + name }
    }

    /// An AI coding agent or model runner without a hook Sleep Steward can use (yet): watched like
    /// an app (research of 2026-12-08, `docs/research/ai-agents-2026-12.md`).
    private static func ai(_ name: String, app: String? = nil, command: String? = nil, folder: String? = nil) -> Candidate {
        Candidate(name: name, appName: app, executables: command.map { [$0] } ?? [],
                  commandFiles: command.map { commands($0, folder: folder) } ?? [], ai: true)
    }

    private static let candidates: [Candidate] = [
        Candidate(name: "HandBrake", appName: "HandBrake", executables: ["HandBrakeCLI"],
                  commandFiles: commands("HandBrakeCLI")),
        Candidate(name: "Final Cut Pro", appName: "Final Cut Pro"),
        Candidate(name: "Compressor", appName: "Compressor"),
        Candidate(name: "DaVinci Resolve", appName: "DaVinci Resolve"),
        Candidate(name: "Premiere Pro", appName: "Adobe Premiere Pro"),
        Candidate(name: "Blender", appName: "Blender"),
        Candidate(name: "Capture One", appName: "Capture One"),
        Candidate(name: "Lightroom Classic", appName: "Adobe Lightroom Classic"),
        Candidate(name: "Lightroom", appName: "Adobe Lightroom", notAppName: "Adobe Lightroom Classic"),
        // Long jobs of popular apps (research of 2026-12-09): Adobe apps carry the year in their
        // folder and bundle names, Capture One and MATLAB their version.
        Candidate(name: "Media Encoder", appName: "Adobe Media Encoder"),
        Candidate(name: "After Effects", appName: "Adobe After Effects", executables: ["aerender"]),
        Candidate(name: "Photoshop", appName: "Adobe Photoshop"),
        Candidate(name: "Cinema 4D", appName: "Cinema 4D"),
        Candidate(name: "Shutter Encoder", appName: "Shutter Encoder"),
        Candidate(name: "DxO PhotoLab", appName: "DxO PhotoLab"),
        Candidate(name: "Logic Pro", appName: "Logic Pro"),
        Candidate(name: "MakeMKV", appName: "MakeMKV", executables: ["makemkvcon"]),
        Candidate(name: "Carbon Copy Cloner", appName: "Carbon Copy Cloner"),
        Candidate(name: "SuperDuper!", appName: "SuperDuper!"),
        Candidate(name: "Arq", appName: "Arq", executables: ["arqc"]),
        Candidate(name: "Backblaze", appName: "Backblaze"),
        Candidate(name: "Dropbox", appName: "Dropbox"),
        Candidate(name: "Google Drive", appName: "Google Drive"),
        Candidate(name: "OneDrive", appName: "OneDrive"),
        Candidate(name: "Android Studio", appName: "Android Studio"),
        Candidate(name: "Docker", appName: "Docker"),
        // The editors live deeper, in /Applications/Unity/Hub/Editor/<version>.
        Candidate(name: "Unity", appName: "Unity Hub", executables: ["Unity"]),
        Candidate(name: "MATLAB", appName: "MATLAB"),
        Candidate(name: "Parallels Desktop", appName: "Parallels Desktop"),
        Candidate(name: "UTM", appName: "UTM"),
        Candidate(name: "VMware Fusion", appName: "VMware Fusion"),
        Candidate(name: "Steam", appName: "Steam"),
        Candidate(name: "Transmission", appName: "Transmission"),
        Candidate(name: "qBittorrent", appName: "qBittorrent"),
        // AI agents and model runners without a hook for the start of a task: followed like any
        // app. GPU runners barely use the processor (docs/research/watched-apps-gpu.md).
        Candidate(name: "Aider", executables: ["aider"], commandFiles: commands("aider"), ai: true),
        Candidate(name: "Ollama", appName: "Ollama", executables: ["ollama"], commandFiles: commands("ollama"), ai: true),
        Candidate(name: "LM Studio", appName: "LM Studio", ai: true),
        Candidate(name: "Jan", appName: "Jan", ai: true),
        Candidate(name: "llama.cpp", executables: ["llama-server", "llama-cli"], commandFiles: commands("llama-server"), ai: true),
        ai("OpenCode", app: "OpenCode", command: "opencode", folder: ".opencode/bin"),
        ai("Amp", app: "Amp", command: "amp", folder: ".amp/bin"),
        // The app only: a `goose` command can be the Go database migration tool.
        ai("goose", app: "Goose"),
        ai("Cline", command: "cline"),
        ai("Crush", command: "crush"),
        ai("Factory Droid", command: "droid"),
        ai("Qwen Code", command: "qwen"),
        ai("Auggie", command: "auggie"),
        ai("Devin", app: "Devin", command: "devin"),
        ai("MLX LM", command: "mlx_lm.server"),
        ai("Osaurus", app: "Osaurus", command: "osaurus"),
        ai("Msty Studio", app: "Msty"),
        ai("AnythingLLM", app: "AnythingLLM"),
        Candidate(name: "ffmpeg", executables: ["ffmpeg"], commandFiles: commands("ffmpeg")),
        Candidate(name: "yt-dlp", executables: ["yt-dlp"], commandFiles: commands("yt-dlp")),
        Candidate(name: "rsync", executables: ["rsync"], commandFiles: commands("rsync")),
        Candidate(name: "rclone", executables: ["rclone"], commandFiles: commands("rclone")),
        Candidate(name: "restic", executables: ["restic"], commandFiles: commands("restic")),
        Candidate(name: "BorgBackup", executables: ["borg"], commandFiles: commands("borg")),
        Candidate(name: String(localized: "Xcode Builds"), executables: ["xcodebuild", "SWBBuildService", "XCBBuildService", "swift-build"],
                  commandFiles: ["/Applications/Xcode.app", "/Library/Developer/CommandLineTools/usr/bin/swift-build"]),
    ]

    private static let aiNames = Set(candidates.filter(\.ai).map(\.name))

    /// One of the AI apps handled by "Stay awake while AI agents work".
    static func isAI(_ app: WatchedApp) -> Bool { aiNames.contains(app.name) }

    /// The candidates found in the Applications folders (and one folder below) or as commands.
    static func installed() -> [WatchedApp] {
        let fm = FileManager.default
        var bundles: [URL] = []
        for root in [URL(fileURLWithPath: "/Applications"), fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")] {
            for item in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
                if item.pathExtension == "app" {
                    bundles.append(item)
                } else {
                    bundles += ((try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil)) ?? [])
                        .filter { $0.pathExtension == "app" }
                }
            }
        }
        return candidates.compactMap { candidate in
            let bundle = candidate.appName.flatMap { name in
                bundles.first {
                    let bundleName = $0.deletingPathExtension().lastPathComponent
                    return bundleName.hasPrefix(name) && !(candidate.notAppName.map(bundleName.hasPrefix) ?? false)
                }
            }
            guard bundle != nil || candidate.commandFiles.contains(where: fm.fileExists) else { return nil }
            return WatchedApp(name: candidate.name, bundlePath: bundle?.path, executables: candidate.executables)
        }
    }
}

extension AppModel {
    func findKnownApps() {
        let found = KnownApps.installed()
        // Keep the identifiers: the menu compares what is watched, not them.
        if !found.elementsEqual(knownApps, by: { $0.watchesTheSame(as: $1) }) { knownApps = found }
    }

    func watch(_ app: WatchedApp) {
        changeSettings {
            guard !$0.watchedApps.contains(where: { $0.watchesTheSame(as: app) }) else { return }
            $0.watchedApps.append(app)
        }
    }

    func stopWatching(_ app: WatchedApp) {
        changeSettings { $0.watchedApps.removeAll { $0.id == app.id } }
    }

    func chooseAppToWatch() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Add")
        panel.message = String(localized: "Choose an app. Your Mac stays awake while it works.")
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url?.resolvingSymlinksInPath() else { return }
        watch(WatchedApp(name: url.deletingPathExtension().lastPathComponent, bundlePath: url.path))
    }

    /// A command is recognised by the name of its program.
    func askForCommandToWatch() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "rsync"
        field.setAccessibilityLabel(String(localized: "Name of the program"))
        let alert = NSAlert()
        alert.messageText = String(localized: "Add a command")
        alert.informativeText = String(localized: "Type the name of the program, as in Terminal. Your Mac stays awake while it works.")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Add"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = (field.stringValue.trimmingCharacters(in: .whitespaces) as NSString).lastPathComponent
        guard !name.isEmpty, name != "/" else { return }
        watch(WatchedApp(name: name, executables: [name]))
    }
}
