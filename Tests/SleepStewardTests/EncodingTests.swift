import Foundation
import Testing
@testable import SleepStewardShared

// What is saved or sent as JSON (settings, the daemon's status, the journal): values come back
// as they were, and files or messages of older versions still decode.

@Suite struct EncodingTests {
    @Test func settingsAndStatusSurviveARoundTrip() throws {
        let deskRule = Rule(power: .adapter, display: .connected, action: .stayAwake)
        let nightRule = Rule(time: TimeWindow(start: 23 * 60, end: 7 * 60), action: .sleep, hibernateDelayMinutes: 0)
        let settings = [
            SleepStewardSettings(hibernateDelayMinutes: 5, separateBatterySettings: true,
                                 battery: PowerSourceProfile(enabled: false, hibernateDelayMinutes: 0),
                                 lowBatteryHibernation: true, lowBatteryPercent: 20, batteryFloorPercent: 30,
                                 heatGuard: false, onlyWhileCharging: false, maxAwakeHours: 4),
            SleepStewardSettings(separateBatterySettings: true, rules: [
                Rule(display: .connected, time: TimeWindow(start: 60, end: 120), action: .stayAwake)]),
            SleepStewardSettings(rules: [deskRule, nightRule]),
            SleepStewardSettings(keepScreensOn: true),
            SleepStewardSettings(watchedApps: [
                WatchedApp(name: "HandBrake", bundlePath: "/Applications/HandBrake.app", executables: ["HandBrakeCLI"]),
                WatchedApp(name: "ffmpeg", executables: ["ffmpeg"])]),
        ]
        for s in settings {
            #expect(try JSONDecoder().decode(SleepStewardSettings.self, from: JSONEncoder().encode(s)) == s)
        }

        let status = DaemonStatus(version: "1", settings: SleepStewardSettings(), phase: .awaitingHibernation,
                                  pendingWake: Date(timeIntervalSince1970: 1_800_000_000), lidClosed: true,
                                  sleepDisabled: false, hibernateMode: 3)
        #expect(DaemonStatus.decode(status.encoded()) == status)
    }

    /// Keys missing from a saved file take their defaults: an empty file, or one of the first versions.
    @Test func missingSettingsTakeTheirDefaults() throws {
        let empty = try JSONDecoder().decode(SleepStewardSettings.self, from: Data("{}".utf8))
        #expect(empty.rules.isEmpty)
        #expect(empty.keepScreensOn == false)
        #expect(empty.watchedApps.isEmpty)

        let old = Data(#"{"enabled":false,"hibernateDelayMinutes":10,"agentMaxHours":8,"displayExceptions":["A"]}"#.utf8)
        let s = try JSONDecoder().decode(SleepStewardSettings.self, from: old)
        #expect(!s.enabled)
        #expect(s.hibernateDelayMinutes == 10)
        #expect(s.keepAwakeForAgents)
        #expect(s.maxAwakeHours == 0)
        #expect(!s.separateBatterySettings)
        #expect(s.batteryFloorPercent == 20)
        #expect(s.heatGuard)
        #expect(!s.onlyWhileCharging)  // off by default since 2026-11-29
    }

    /// A status from an older daemon, and journal entries written before a field existed.
    @Test func olderStatusAndJournalEntriesDecode() throws {
        let oldStatus = Data(#"{"version":"0.1.0","settings":{"enabled":true,"hibernateDelayMinutes":10},"phase":"idle","lidClosed":false,"sleepDisabled":false}"#.utf8)
        let status = try #require(DaemonStatus.decode(oldStatus))
        #expect(status.agents == nil)
        #expect(status.settings.hibernateDelayMinutes == 10)

        // Before wake reasons.
        let wakes = try JSONDecoder().decode([SleepEvent].self, from: Data(#"[{"date":0,"kind":"wake","detail":"lid open"}]"#.utf8))
        #expect(wakes.first?.wakeReason == nil)
        // Before thermal levels.
        let sleep = try JSONDecoder().decode(SleepEvent.self, from: Data(#"{"date":0,"kind":"sleep"}"#.utf8))
        #expect(sleep.thermal == nil)
        // Before app names, with the first name of `keepAwakeEnded` and ISO 8601 dates.
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let json = #"[{"date":"2026-11-30T10:00:00Z","kind":"agentsDone","batteryPercent":50,"detail":"finished"}]"#
        let events = try decoder.decode([SleepEvent].self, from: Data(json.utf8))
        #expect(events.first?.kind == .keepAwakeEnded)
        #expect(events.first?.names == nil)
    }

    /// Apps and daemons of other versions talk to each other, and the journal file outlives them:
    /// renamed Swift names keep their first JSON names.
    @Test func storedNamesDoNotChange() throws {
        var status = DaemonStatus(version: "1", settings: SleepStewardSettings(), phase: .idle, pendingWake: nil,
                                  lidClosed: true, sleepDisabled: true, hibernateMode: 3)
        status.keepingAwake = true
        let json = try #require(String(data: status.encoded(), encoding: .utf8))
        #expect(json.contains("\"keepingAwakeForAgents\":true"))
        #expect(SleepEvent.Kind.keptAwake.rawValue == "keptAwakeForAgents")
        #expect(SleepEvent.Kind.keepAwakeEnded.rawValue == "agentsDone")
    }

    /// Saved dates keep their milliseconds, and files saved in whole seconds are still read.
    @Test func millisecondsAreSavedAndOldFilesRead() throws {
        let event = SleepEvent(date: Date(timeIntervalSince1970: 1_796_500_000.123), kind: .sleep)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = SavedDates.encoding
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = SavedDates.decoding
        let back = try decoder.decode(SleepEvent.self, from: encoder.encode(event))
        #expect(abs(back.date.timeIntervalSince(event.date)) < 0.001)
        let old = try decoder.decode(SleepEvent.self, from: Data(#"{"date":"2026-12-05T20:00:00Z","kind":"sleep"}"#.utf8))
        #expect(old.date == Date(timeIntervalSince1970: 1_796_500_800))  // 2026-12-05 21:00:00 +0100
    }
}
