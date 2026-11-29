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

    /// The root daemon, and with it hibernation, staying awake with the lid closed on battery,
    /// AI agents and watched apps (spec section 6).
    var hasBackgroundService: Bool { self == .full }
}
