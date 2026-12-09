import Testing
@testable import SleepStewardAppCore

struct StaleAppCopiesTests {
    let dump = """
    --------------------------------------------------------------------------------
    bundle id:                  1234
    path:                       /Applications/SleepSteward.app (0x6c14)
    name:                       Sleep Steward
    identifier:                 io.github.chanoj.sleepsteward
    --------------------------------------------------------------------------------
    path:                       /Users/me/.Trash/SleepSteward 09.03.14.app (0x6bb8)
    identifier:                 io.github.chanoj.sleepsteward
    --------------------------------------------------------------------------------
    path:                       /Volumes/SleepSteward 2.0.0-adhoc.6/SleepSteward.app (0x5000)
    identifier:                 io.github.chanoj.sleepsteward
    --------------------------------------------------------------------------------
    path:                       /Applications/SleepSteward.app/Contents/Frameworks/Sparkle.framework/Versions/B/Updater.app (0x68dc)
    identifier:                 org.sparkle-project.Sparkle.Updater
    --------------------------------------------------------------------------------
    path:                       /Users/me/.Trash/ClamStop.app (0x521c)
    identifier:                 io.github.chanoj.clamstop
    --------------------------------------------------------------------------------
    path:                       /Users/me/Code/dist/SleepSteward.app (0x4000)
    identifier:                 io.github.chanoj.sleepsteward
    --------------------------------------------------------------------------------
    path:                       /Users/me/Old/SleepSteward.app (0x4100)
    identifier:                 io.github.chanoj.sleepsteward
    """

    @Test func trashVolumesAndDeletedCopies() {
        let paths = StaleAppCopies.paths(inDump: dump, bundleID: "io.github.chanoj.sleepsteward",
                                         current: "/Applications/SleepSteward.app",
                                         exists: { $0 != "/Users/me/Old/SleepSteward.app" })
        #expect(paths == ["/Users/me/.Trash/SleepSteward 09.03.14.app",
                          "/Volumes/SleepSteward 2.0.0-adhoc.6/SleepSteward.app",
                          "/Users/me/Old/SleepSteward.app"])
    }

    @Test func theRunningCopyIsKeptEvenOnADiskImage() {
        let paths = StaleAppCopies.paths(inDump: dump, bundleID: "io.github.chanoj.sleepsteward",
                                         current: "/Volumes/SleepSteward 2.0.0-adhoc.6/SleepSteward.app",
                                         exists: { _ in true })
        #expect(paths == ["/Users/me/.Trash/SleepSteward 09.03.14.app"])
        #expect(StaleAppCopies.isInTrash(paths[0]))
        #expect(!StaleAppCopies.isInTrash("/Volumes/SleepSteward/SleepSteward.app"))
    }
}
