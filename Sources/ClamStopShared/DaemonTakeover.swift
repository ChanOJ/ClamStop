/// After an update (Sparkle replaces `SleepSteward.app`), launchd keeps the old daemon process
/// running until a reboot or a service reinstall, so the new daemon's fixes would not apply.
/// The daemon compares the code it was started from with the file now on disk and, when a new
/// build of the same team is there, restores normal sleep and exits: launchd (`KeepAlive`)
/// starts the new one.
public enum DaemonTakeover {
    public struct Identity: Equatable, Sendable {
        public var cdhash: String
        /// Nil for ad-hoc signatures.
        public var teamID: String?

        public init(cdhash: String, teamID: String?) {
            self.cdhash = cdhash
            self.teamID = teamID
        }
    }

    /// Whether the running daemon should make way for `onDisk`.
    /// - `onDiskValid`: the file on disk passes the Developer ID requirement of the running
    ///   daemon's team (checked by the caller).
    /// Developer ID builds only: an ad-hoc daemon that changed needs the user to turn the
    /// service on again (README "Updating an unsigned build"), and launchd may refuse to start
    /// it until then, so the old one keeps running.
    public static func shouldRestart(running: Identity?, onDisk: Identity?, onDiskValid: Bool) -> Bool {
        guard let running, let team = running.teamID, let onDisk, onDiskValid else { return false }
        return onDisk.teamID == team && onDisk.cdhash != running.cdhash
    }
}
