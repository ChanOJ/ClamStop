import Testing
@testable import ClamStopShared

@Test func daemonPlistMatchesLabel() {
    #expect(SleepStewardID.daemonPlistName == SleepStewardID.daemonLabel + ".plist")
}
