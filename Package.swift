// swift-tools-version:5.10
import Foundation
import PackageDescription

// Two editions from one codebase (see docs/app-store-edition.md):
// - full (default): Developer ID, root daemon, Sparkle updates;
// - Mac App Store: `CLAMSTOP_EDITION=appstore swift build`, compiled with `-D APPSTORE`,
//   without Sparkle (App Review rejects self-updating apps).
let appStore = ProcessInfo.processInfo.environment["CLAMSTOP_EDITION"] == "appstore"

var appDependencies: [Target.Dependency] = ["SleepStewardShared", "SleepStewardAppCore"]
var packageDependencies: [Package.Dependency] = []
var appSettings: [SwiftSetting] = []
if appStore {
    appSettings.append(.define("APPSTORE"))
} else {
    // Pinned to an exact release: update deliberately, after reading its release notes
    // (scripts/make-appcast.sh signs updates with this version's `sign_update`).
    packageDependencies.append(.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"))
    appDependencies.append(.product(name: "Sparkle", package: "Sparkle"))
}

let package = Package(
    name: "SleepSteward",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    dependencies: packageDependencies,
    targets: [
        .target(name: "SleepStewardShared"),
        // App-only logic, testable without the UI (the daemon does not link it, so changes here
        // leave the daemon's code unchanged).
        .target(name: "SleepStewardAppCore", dependencies: ["SleepStewardShared"]),
        .executableTarget(
            name: "SleepSteward",
            dependencies: appDependencies,
            // Copied into SleepSteward.app/Contents/Resources by scripts/build-app.sh
            // (not a SwiftPM resource bundle: those break the app's code signature).
            exclude: ["Localization"],
            swiftSettings: appSettings
        ),
        .executableTarget(name: "SleepStewardDaemon", dependencies: ["SleepStewardShared"]),
        // The daemon is an executable target: the tests import it with `@testable` (its top-level
        // code does not run there), so that its own files (`FileStore`, `XPCServer`) are tested too.
        .testTarget(name: "SleepStewardTests",
                    dependencies: ["SleepStewardShared", "SleepStewardAppCore", "SleepStewardDaemon"]),
    ]
)
