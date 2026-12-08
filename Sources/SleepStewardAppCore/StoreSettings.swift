import SleepStewardShared

extension SleepStewardSettings {
    /// The settings the Mac App Store edition can honour (spec section 6). Without root there is
    /// no hibernation and no staying awake with the lid closed on battery; AI agents and watched
    /// apps need to read other processes, which the sandbox does not allow.
    public var limitedToStoreEdition: SleepStewardSettings {
        var settings = self
        settings.hibernateDelayMinutes = SleepStewardSettings.never
        settings.battery.hibernateDelayMinutes = SleepStewardSettings.never
        settings.lowBatteryHibernation = false
        settings.onlyWhileCharging = true
        settings.keepAwakeForAgents = false
        settings.watchedApps = []
        settings.rules = settings.rules.map { rule in
            var rule = rule
            rule.hibernateDelayMinutes = SleepStewardSettings.never
            return rule
        }
        return settings
    }

    /// Nothing is forced before the user has chosen it, in the first-run window or the settings.
    public static var storeEditionFirstLaunch: SleepStewardSettings {
        SleepStewardSettings(enabled: false).limitedToStoreEdition
    }
}
