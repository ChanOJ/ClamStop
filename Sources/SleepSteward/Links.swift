import Foundation

/// Web links shown in the app.
enum Links {
    #if APPSTORE
    // The Store binary holds no donation, download or source code link (App Review guideline
    // 3.1.1, spec section 6): these are never shown there.
    static let donation = help
    static let website = help
    static let sourceCode = help
    static let featureVote = help
    #else
    /// "Buy me a coffee" (full edition only: the Store edition has no donation link, App Store
    /// guideline 3.1.1). A Stripe Payment Link in the name of the developer's company, where the
    /// donor chooses the amount.
    static let donation = URL(string: "https://buy.stripe.com/9B600j1BrbSu2p9bCL6J200")!
    static let website = URL(string: "https://chanoj.github.io/SleepSteward/")!
    static let sourceCode = URL(string: "https://github.com/ChanOJ/SleepSteward")!
    /// "Vote for features" (full edition only): the feature ideas, most upvoted first.
    static let featureVote = URL(string: "https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop")!
    #endif
    /// "Report by Email…": an alias for Sleep Steward alone, so that it can be turned off if spammed.
    static let reportEmail = "clamstop.bmm1z@passmail.net"
    /// Neutral help page (Store edition, spec section 6).
    static let help = URL(string: "https://chanoj.github.io/SleepSteward/help/")!
    /// Privacy policy, which App Review wants inside the app too (guideline 5.1.1). Store edition.
    static let privacy = URL(string: "https://chanoj.github.io/SleepSteward/privacy/")!
}
