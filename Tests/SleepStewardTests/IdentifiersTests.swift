import Testing
@testable import SleepStewardShared

@Test func daemonPlistMatchesLabel() {
    #expect(SleepStewardID.daemonPlistName == SleepStewardID.daemonLabel + ".plist")
}
