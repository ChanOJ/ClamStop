# Updates (Sparkle)

The full edition updates itself with [Sparkle 2](https://sparkle-project.org) (pinned in
`Package.swift`). The Mac App Store edition is built without it (`CLAMSTOP_EDITION=appstore`).

## How it works

- `scripts/build-app.sh` embeds `Sparkle.framework` in `Contents/Frameworks` (and adds the rpath)
  and signs its helpers from the inside out.

- Each `v*` tag runs `release.yml`. After notarization, `scripts/make-appcast.sh` signs the DMG
  with the EdDSA private key (secret `SPARKLE_ED_PRIVATE_KEY`), writes `sleepsteward-appcast.xml` and signs
  that file too; it is uploaded with the DMG to the GitHub Release. Do not edit it afterwards.
- The update window shows `docs/release-notes/<version>.md`, turned into HTML by
  `scripts/release-notes-html.py` (headings, lists, bold, code, links; system font, light and dark
  appearance), then a link to the GitHub Release. Without that file, only the link (as in 2.0.0
  and earlier, whose feeds stay as published).
- The app reads
  `https://github.com/ChanOJ/SleepSteward/releases/latest/download/sleepsteward-appcast.xml`
  (`SUFeedURL` in `Resources/Info.plist`): GitHub redirects it to the newest release that is not
  a pre-release. No website needed.
- Sleep Steward is a separate app from ClamStop 1.x, not its update (decided 2026-12-08): other
  bundle id, daemon and preferences. ClamStop 1.x reads `appcast.xml` from the same repository
  (renamed from ChanOJ/ClamStop, GitHub redirects the old URL), so Sleep Steward's feed has its own
  asset name and ClamStop never offers it. Sparkle would refuse it anyway: the new app does not
  satisfy the installed app's designated requirement (other identifier). The URL resolves once
  the repository is renamed; ad-hoc builds never check it.
- The app accepts an update only if its EdDSA signature matches `SUPublicEDKey` (from
  `Resources/sparkle-public-ed-key.txt`) **and** its code signature satisfies the installed app's
  designated requirement. It also requires a signed feed (`SURequireSignedFeed`) and checks a
  download before opening it (`SUVerifyUpdateBeforeExtraction`). If the feed signature kept
  failing for 20 days, Sparkle would fall back to a restricted mode (no release notes or links),
  so that a key rotation stays possible. v0.1.0 ignores the feed signature.
- The root daemon runs from the app bundle, but launchd keeps the old process after the bundle
  is replaced. When the updated app connects, a daemon that has `DaemonTakeover` (after v0.1.0)
  compares its code with the file on disk: a valid Developer ID build of the same team that
  differs makes it restore normal sleep and exit, and launchd (`KeepAlive`) starts the new one.
  Ad-hoc builds keep the old daemon (see the README, "Updating an unsigned build"). The v0.1.0
  daemon has no takeover: after that update the health check shows "The background service is
  from another version of Sleep Steward" until the Mac restarts. The takeover was
  verified between two signed builds on 2026-11-29 (rc.2 -> rc.3).
- Settings: "Automatically check for updates" (Sparkle asks once, at the second launch) and
  "Check for Updates…", also in the menu. Background checks never pop up a window: the menu shows
  "Update Available…" instead (Sparkle's gentle reminders). Sparkle sends no system profile.

## Homebrew

The cask `sleep-steward` of [ChanOJ/homebrew-tap](https://github.com/ChanOJ/homebrew-tap) installs the
release DMG. After each final release, run `scripts/bump.sh` in the tap and merge its pull request
(the tap's README). Until then, a new Homebrew install gets the previous version, which updates
itself with Sparkle. `brew upgrade` upgrades an installed copy older than the cask; the cask then
stops the daemon and, after 1.0.0, suspends the agent hooks ([architecture.md](architecture.md),
AI agents).

Since Homebrew 7, a cask of another tap loads only once trusted: `brew trust --cask
chanoj/tap/sleep-steward` (kept in `~/.homebrew/trust.json`, per cask; the official taps need
none). Without it, `brew info` and `brew install` refuse "from untrusted tap" (seen 2026-12-09,
Homebrew 7.0.20). The README, the website and the tap's README give the command.

Seen on 2026-12-01 (Homebrew 7.0.18, macOS 27.2, Sleep Steward 1.0.0 from the public tap):

- `brew install --cask chanoj/tap/sleep-steward`, the app removed beforehand, installs it.
- `brew reinstall --cask sleep-steward` asks for the administrator password and stops the daemon, which
  restores sleep. macOS says that the terminal "was prevented from modifying apps": Homebrew
  tries to write into the app, then removes and copies the whole app instead. No permission to
  grant.
- The app is not reopened. Opened by hand, it finds the service silent, registers it again after
  20 s (`ServiceWait`) and gets a new daemon about 2 s later, with no approval asked and the
  settings kept.
- Not seen: `brew uninstall`.

Seen on 2026-12-06 (macOS 27.2.1, tap bumped from 1.0.0 to 1.1.0, Sleep Steward 1.1.0 already installed by
hand while Homebrew still recorded 1.0.0):

- `brew upgrade --cask sleep-steward` does nothing ("no newer app version was detected"): the cask has
  `auto_updates`, so Homebrew leaves an app that is already at the cask's version (Sparkle updates
  it). Expected.
- `brew reinstall --cask sleep-steward` (1.1.0) asks for the administrator password, removes the
  service, quits the app and suspends the agent hooks; the reinstalled app is not reopened.
  Opened by hand, it puts the hooks back and registers the service again on its own (new daemon,
  no approval asked); health check all OK. The "prevented from modifying apps" notice appears
  again (here for the Claude app, whose terminal ran Homebrew); the app is intact.

## Requirements

- **Developer ID signing.** An ad-hoc signature's requirement is the exact hash of that build, so
  ad-hoc builds can never update each other (verified 2026-11-26: Sparkle refuses with "Code
  signature of the new version doesn't match the old version"). `make-appcast.sh` therefore writes
  no appcast for an app that is not Developer ID signed. The first Developer ID release must be
  installed by hand; later ones update automatically.
- **The EdDSA key pair** below. Without the public key file, builds have updates turned off (the
  Updates section and menu item are hidden). Without the secret, releases publish no appcast.

## Create the signing key (once)

Done on 2026-11-28: the steps below are only for a new key. The private key never goes into the
repository. It lives in Proton Pass and in a secret of
the GitHub environment `release` ([signing.md](signing.md), section 4).

1. Build once so that SwiftPM downloads Sparkle and its tools:

   ```bash
   swift build
   ```

2. Generate the key pair. macOS asks to allow saving it in the login keychain: click
   **Always Allow** or **Allow**. The command prints the public key:

   ```bash
   .build/artifacts/sparkle/Sparkle/bin/generate_keys --account sleep-steward
   ```

3. Export the private key to a file in `Downloads`:

   ```bash
   .build/artifacts/sparkle/Sparkle/bin/generate_keys --account sleep-steward -x ~/Downloads/sleep-steward-sparkle-private-key.txt
   ```

4. In Proton Pass, create a **Note** item named `Sleep Steward Sparkle EdDSA key pair` and paste the
   content of that file (one line of base64), plus the public key from step 2.
5. Add the GitHub secret from the file:

   ```bash
   gh secret set SPARKLE_ED_PRIVATE_KEY --repo ChanOJ/SleepSteward --env release < ~/Downloads/sleep-steward-sparkle-private-key.txt
   ```

6. Check that the secret is listed:

   ```bash
   gh secret list --repo ChanOJ/SleepSteward --env release
   ```

7. Delete the exported file:

   ```bash
   rm ~/Downloads/sleep-steward-sparkle-private-key.txt
   ```

8. Give the public key (step 2) to the coding agent, or write it alone in
   `Resources/sparkle-public-ed-key.txt` and commit it (it is public).

The key also stays in the login keychain ("Private key for signing Sparkle updates", account
`sleep-steward`): you can delete it there once Proton Pass holds it. If the private key leaks or is
lost, generate a new pair and ship the new public key in a release signed with the old key
(Sparkle's key rotation); installed apps cannot be moved to a new key otherwise.

## Test an update locally

`scripts/make-appcast.sh` accepts `DOWNLOAD_URL` and `APPCAST_ANY_SIGNATURE=1` for local tests.
The end-to-end test of 2026-11-26 built 0.9.0 and 0.9.1 with a test bundle id
(`io.github.chanoj.sleepsteward.updatetest`, no daemon plist, so the installed Sleep Steward is never
touched), a throwaway key (`swift scripts/sparkle-key.swift generate`), a temporary self-signed
code signing certificate (stable requirement, like Developer ID), and a local feed served on
`http://127.0.0.1:<port>` (`SPARKLE_FEED_URL`). 0.9.0 found 0.9.1, checked the EdDSA signature
and replaced itself.
