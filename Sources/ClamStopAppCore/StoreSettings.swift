import ClamStopShared

extension ClamStopSettings {
    /// The settings the Mac App Store edition can honour (spec section 6). Without root there is
    /// no hibernation and no staying awake with the lid closed on battery; AI agents and watched
    /// apps need to read other processes, which the sandbox does not allow.
    public var limitedToStoreEdition: ClamStopSettings {
        var settings = self
        settings.hibernateDelayMinutes = ClamStopSettings.never
        settings.battery.hibernateDelayMinutes = ClamStopSettings.never
        settings.lowBatteryHibernation = false
        settings.onlyWhileCharging = true
        settings.keepAwakeForAgents = false
        settings.watchedApps = []
        settings.rules = settings.rules.map { rule in
            var rule = rule
            rule.hibernateDelayMinutes = ClamStopSettings.never
            return rule
        }
        return settings
    }

    /// Nothing is forced before the user has chosen it, in the first-run window or the settings.
    public static var storeEditionFirstLaunch: ClamStopSettings {
        ClamStopSettings(enabled: false).limitedToStoreEdition
    }
}
