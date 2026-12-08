/// Website build (Developer ID, background service) or Mac App Store build (sandbox,
/// docs/app-store-edition.md).
enum Edition {
    case full
    case store

    /// This build: `.store` when built with `-D APPSTORE` (scripts/build-appstore.sh).
    #if APPSTORE
    static let current = Edition.store
    #else
    static let current = Edition.full
    #endif

    /// Name shown to people. The Store build renames the app in its string tables
    /// (scripts/store-strings.py), so strings of the code carry the full edition's name.
    var appName: String { self == .store ? "ClamStop Lite" : "Sleep Steward" }

    /// The root daemon, and with it hibernation, staying awake with the lid closed on battery,
    /// AI agents and watched apps (spec section 6).
    var hasBackgroundService: Bool { self == .full }
}
