@testable import SleepStewardShared
import Foundation
import Testing

@Suite struct SettingsLogTests {
    @Test func logKeepsValuesButNotWatchedApps() {
        let settings = SleepStewardSettings(hibernateDelayMinutes: 30, watchedApps: [
            WatchedApp(name: "SecretApp", bundlePath: "/Applications/SecretApp.app", executables: ["secret-tool"]),
            WatchedApp(name: "ffmpeg", executables: ["ffmpeg"]),
        ])
        let line = settings.logDescription
        #expect(line.contains("\"hibernateDelayMinutes\":30"))
        #expect(line.hasSuffix("watchedApps: 2"))
        for hidden in ["SecretApp", "secret-tool", "ffmpeg", "/Applications"] {
            #expect(!line.contains(hidden))
        }
    }
}
