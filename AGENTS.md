# Sleep Steward (formerly ClamStop): project notes

Open source (MIT) macOS menu bar app: on lid close, force sleep even in clamshell mode, then
hibernate after a configurable delay. GitHub: `ChanOJ/ClamStop` (public). Minimum macOS 14 Sonoma.
Two editions: Sleep Steward (Developer ID, root daemon) and ClamStop Lite (Mac App Store,
sandboxed, keeps its name until Apple approves it). Renamed from ClamStop on 2026-12-08 as a
separate app: no migration from ClamStop 1.1.0 (other bundle id, daemon, preferences, hooks); a
Mac must not run both (two root daemons).

## Where to read first

| Topic | File |
|---|---|
| Targets, decisions, each feature's design, XPC security | `docs/architecture.md` |
| What macOS was seen doing (lid, pmset, hibernation, heat, windows) | `docs/macos-behavior.md` |
| Tests, CI, CodeQL, GitHub settings, when each check runs | `docs/testing.md` |
| UI test plans and manual tests | `docs/test-plans/` |
| Signing, notarization, releases | `docs/signing.md` |
| Sparkle updates, daemon takeover | `docs/updates.md` |
| Brand messaging: positioning, voice, taglines, descriptions, keywords | `docs/brand.md` |
| Mac App Store edition | `docs/app-store-edition.md`, `docs/app-store-metadata.md` |
| Translations glossary | `docs/localization.md` |
| Product spec (spec IDs such as C1) | `docs/functional-spec.md` |
| Prompts of scheduled agent tasks (monthly AI agent check) | `docs/routines/` |
| Website | `site/src/README.md` |

Read the section of a feature in `docs/architecture.md` before changing it, and update it (and any
verified fact in `docs/macos-behavior.md`) in the same pull request.

## Map (what to change where)

- `Sources/SleepSteward`: menu bar app, entry `Main.swift` / `SleepStewardApp.swift`; UI, `AppModel*` (all
  view state), `DaemonClient`, `Store/` (Lite edition), `Localization/<lang>.lproj`.
- `Sources/SleepStewardAppCore`: app-only logic (hooks, health check, reports, journal); tested.
- `Sources/SleepStewardShared`: what the daemon links (XPC protocol, identifiers, settings, power
  logic, `SleepPolicy`); any change here changes the daemon.
- `Sources/SleepStewardDaemon`: root LaunchDaemon (`XPCServer`, `PowerController`, `SelfUpdate`).
- `Tests/SleepStewardTests`: run with `scripts/test.sh`. `scripts/`: build, package, CI helpers.
- `site/`: website, sources in `site/src` (`build.py`). `docs/`: design, tests, releases.
- `TODO.md`: open work, by version; update it when something is done or found.

Before changing, read:

- XPC, `CallerPolicy`, daemon files: `docs/architecture.md` "XPC and who may call".
- Sleep, hibernation, heat decisions: `docs/architecture.md` "Decisions" and
  `docs/macos-behavior.md`.
- Agent hooks (any agent): `docs/architecture.md` "AI agents" (hook formats were read from each
  agent's documentation and real payloads).
- Sleep journal and report: `docs/architecture.md` "Sleep journal and report".
- Updates, daemon takeover: `docs/updates.md`. Signing, releases: `docs/signing.md`.
- Lite edition (`#if APPSTORE`): `docs/app-store-edition.md`.
- Strings, translations: `docs/localization.md`. Public texts: `docs/brand.md`.

## Texts that must stay in step

- Public text (README, code comments, UI strings) uses neutral, inclusive wording.
- `docs/brand.md` is the source of every public text about Sleep Steward (website, README, app,
  App Store, GitHub, Homebrew tap, mach73.eu, directories): read it before writing one, and change
  it first when the message changes. Surfaces not aligned yet are noted at its top.
- Never reuse the retired claim "Since macOS 26 Tahoe, there is no longer a setting": say that
  macOS keeps a MacBook awake on the power adapter with an external display, and that System
  Settings has no option to turn this off. Keep the power adapter condition in any such claim.
- Public text does not promote the audio pause option (seen as a fix for unwanted behavior).
- Website style: that of mach73.eu with Sleep Steward's colors; straight apostrophe `'` everywhere,
  never the curly one; no pause button on the rotating titles. Check the mobile width first.
- `README.md` opens with the lead and the summary of `docs/brand.md`; the ⓘ help popover
  (`LidHelpView` in `Sources/SleepSteward/SettingsView.swift`) opens with its lid explanation.
- The About tagline (`WelcomeView.swift`, full and Lite variants, every language) is also the lead
  of the website's home page and Lite help page. `site/src/build.py` reads it from the app: never
  copy it into `site/src/strings/`; after changing it, run `python3 site/src/build.py` and commit
  the pages.

## Layout and identifiers (shared contract, do not rename without updating every user)

- SwiftPM package (`swift build`, no Xcode project), targets in `docs/architecture.md`. App-only
  code goes in `SleepStewardAppCore`, not `SleepStewardShared`: the daemon does not link it.
- Identifiers: `Sources/SleepStewardShared/Identifiers.swift`. App bundle id
  `io.github.chanoj.clamstop`; daemon label `io.github.chanoj.clamstop.daemon`; XPC Mach service
  `io.github.chanoj.clamstop.daemon.xpc`.
- App bundle (assembled by `scripts/build-app.sh`, templates in `Resources/`):
  `SleepSteward.app/Contents/MacOS/SleepSteward`, `Contents/MacOS/SleepStewardDaemon`,
  `Contents/Library/LaunchDaemons/io.github.chanoj.clamstop.daemon.plist`
  (`BundleProgram` = `Contents/MacOS/SleepStewardDaemon`, `MachServices` = the XPC name),
  `Contents/Info.plist` with `LSUIElement` = true, `LSMinimumSystemVersion` = 14.0.

## Build and test with the Command Line Tools

This Mac has only the Command Line Tools: run the tests with `scripts/test.sh`, not plain
`swift test`. The SwiftUI `@State` macro is unavailable: keep view state in `AppModel`. No String
Catalog either (see "Localization").

## Defaults to restore on uninstall

Undo only what Sleep Steward changed: the saved `hibernatemode`
(`PersistedState.savedHibernateMode`; a desktop Mac or the person may use another than 3), cancel any wake the daemon scheduled, `disablesleep 0` only if Sleep Steward set it
(`PersistedState.sleepDisabledBySleepSteward`), and remove the agent hooks from every file of
`AgentHookTarget.all` (done by the app). Do not write `standbydelay*` (no effect on Apple silicon);
on Intel Macs restore `standbydelayhigh 86400`, `standbydelaylow 10800`.

## Installing a new build on this Mac (ad-hoc signed)

First `codesign -dv --verbose=2 /Applications/SleepSteward.app`: when a Developer ID release is there
(the case since 2026-11-28), ask the user before replacing it, whatever the daemon comparison says.
An ad-hoc build is signed differently, so expect the "Different" case below the first time (not
tried). Signing local builds with `SIGN_IDENTITY` (`docs/signing.md`) has not been tried either.

After `scripts/build-app.sh`, compare the daemons first:
`cmp dist/SleepSteward.app/Contents/MacOS/SleepStewardDaemon /Applications/SleepSteward.app/Contents/MacOS/SleepStewardDaemon`.
Any change in `SleepStewardShared` changes the daemon.

- Identical: quit the app, `ditto dist/SleepSteward.app /Applications/SleepSteward.app`,
  `open /Applications/SleepSteward.app`. No approval needed.
- Same code, other bytes: a build from another folder changes the debug paths in the daemon.
  When `otool -arch <arch> -tv` and the `uuid` load command match for both architectures, copy the
  installed daemon into `dist/SleepSteward.app/Contents/MacOS/`, sign the bundle again
  (`codesign --force --sign - --identifier io.github.chanoj.sleepsteward dist/SleepSteward.app`) and
  install as for an identical daemon.
- Different: same, with `open /Applications/SleepSteward.app --args --reinstall-service` (always quit
  first: `open --args` passes nothing to a running app), then the user turns the switch on once
  (README "Updating an unsigned build"). The app registers a silent service again by itself
  (`ServiceWait`). Every such install needs the user's approval again, so batch daemon changes.

A signed (Developer ID) app cannot be overwritten from the agent's shell: macOS App Management
refuses `ditto` ("Operation not permitted", the app stays intact; never ask to grant it). Quit
Sleep Steward, `open` the DMG, ask the user to drag Sleep Steward to Applications > Replace, then
`open /Applications/SleepSteward.app --args --reinstall-service` (v0.1.0 to rc.1 needed no switch).

Check with `launchctl print system/io.github.chanoj.sleepsteward.daemon` and the log
(`/usr/bin/log show --predicate 'subsystem == "io.github.chanoj.sleepsteward"'`; the app's `service`
lines are `notice`, kept; `info` lines disappear within minutes). Do not run `sfltool dumpbtm`
(administrator prompt at every call). End real-Mac tests with `hibernatemode 3` and no stray
Sleep Steward wake (`pmset -g`, `pmset -g sched`). Quitting the app to install ends a running
"Stay Awake" session and releases `disablesleep`.

## Pull requests

`main` takes pull requests only, with the check "Build, test, package" required (ruleset without
bypass); changes that cannot affect the app skip it (reported as skipped, which passes). Which
check runs when, and the GitHub settings: `docs/testing.md`. Squash merge only; auto-merge is
allowed (since 2026-12-01). Agent sessions never poll or watch CI (a stuck macOS runner is
handled by the global `ci-unstick.sh` rule):

- "Pousse": push, open the pull request, give its link; no auto-merge.
- "Pousse et merge": also `gh pr merge <n> --auto --squash`, read its status once, and once it is
  merged sync `~/Code/ClamStop` (`git pull --ff-only`).
- Stacked pull requests: auto-merge one at a time, in order, each after rebasing it on `main`.
- Ask "Pousse" or "Pousse et merge" as a clickable question with answer buttons whenever the
  harness offers one (Vibe Desktop: `ask_user_question`; other harnesses: their equivalent), not
  as plain text the person has to retype.

Start the next branch from `origin/main`.

- Vibe Desktop only (not the other harnesses): a long wait blocks the session, and messages posted
  during it are read only when it ends, so the person cannot talk to the agent meanwhile. Never
  wait on CI, a merge or a child session: end the turn and let the person bring the session back.
- Read the chat messages between the steps of a long turn, not only at its end (Vibe Desktop only:
  a reasoning loop that runs for minutes does not see the messages posted meanwhile, and reads them
  out of context when it ends). A message from the person can change the plan: check for new ones
  before each new phase of work.

## Releases

- Developer ID signing and notarization since 2026-11-28 (Apple Developer Program, company
  account). `release.yml` signs, notarizes and writes the Sparkle appcast on `v*` tags; "Run workflow" is a
  dry run (version 0.0.0) that publishes nothing. Ask the user before pushing a tag. A tag whose
  commit is not on `main` is refused; tags cannot be moved or deleted, releases are immutable.
- Six secrets in the GitHub environment `release` (none at repository level), copies in Proton
  Pass (`docs/signing.md`, `docs/updates.md`): never print or commit them; the user enters them.
  A release run waits for the user's approval: never approve it for them. The certificate expires
  on 2027-12-28.
- `ci.yml` and local builds without `SIGN_IDENTITY` are ad-hoc signed.
- Releases: `v0.1.0` (2026-11-28), candidates `v1.0.0-rc.1` to `rc.5`, then `v1.0.0` (2026-11-30;
  CodeQL full: no alert); `v1.0.1-rc.1` (2026-12-01) and `rc.2` (2026-12-02), its changes ship in
  1.1.0; `v1.1.0-rc.1` to `rc.5` (2026-12-03 to 2026-12-06), then `v1.1.0` (2026-12-06). The
  tags list the later ones (`git tag -l`).
  Verified 2026-11-30: a Sparkle update v0.1.0 -> v1.0.0 from the menu (v0.1.0's daemon has no
  takeover: restart after it). Candidates are tested with `docs/test-plans/` before the final tag.
- Before the tag: check the site's texts against the app, `scripts/build-app.sh`,
  `scripts/screenshots.sh` (site screenshots and Open Graph images in every language, README
  illustration), `python3 site/src/build.py`, then merge: the release publishes the site.
- Website online since 2026-11-28 (<https://chanoj.github.io/ClamStop/>, variable `PUBLISH_SITE`):
  deployed after each final release, or by hand (Pages > Run workflow on `main`); merging `site/`
  changes alone publishes nothing.

## Updates (details in `docs/updates.md`)

- Sparkle 2, exact pin in `Package.swift`, full edition only. Feed: the `sleepsteward-appcast.xml` asset of the
  latest GitHub Release, written and signed by `scripts/make-appcast.sh` for Developer ID builds
  only. Never edit a published or generated feed.
- Daemon takeover (`DaemonTakeover`, `Sources/SleepStewardDaemon/SelfUpdate.swift`): a Developer ID
  daemon exits when a valid build of its team with another cdhash is on disk; launchd starts the
  new one. Ad-hoc daemons never do.

## Localization

- Keys are the English strings of the code, one table per language in
  `Sources/SleepSteward/Localization/<lang>.lproj` (`.strings`; `.stringsdict` for counts that can be
  1; `InfoPlist.strings`). No String Catalog: the Command Line Tools cannot compile one.
- `scripts/localization.py` builds, reads the keys the compiler writes and reports missing,
  unused or broken translations. CI fails on any of them: every string change carries its
  translations in the same pull request. A plain `String` shown in the UI is invisible to it: use
  `String(localized:)`. Never build a sentence from translated pieces (lowercasing, appending).
  Strings compiled only for the Store edition (`#if APPSTORE`) are not seen either.
- Terms follow macOS in each language (System Settings names from its `.loctable` files). German,
  Spanish and Chinese use the informal "you", French "vous". Inclusive wording everywhere.
- `docs/localization.md` is the glossary (app and site): follow it for new strings and update it
  in the same pull request when a term changes.
- UI and website: English, German, Spanish, French, Japanese, Simplified Chinese. README, the
  diagnostics report and GitHub issues stay in English.
- Check the fit with `scripts/screenshots.sh --all <folder>` (every window and language).

## Development runs, screenshots and UI checks

- Development runs (`--preview-*`, `--snapshot`, exports) start without a menu bar item
  (`Main.swift`): they share the installed app's preferences, and a hidden item there made the
  installed app's icon disappear. Add new development flags to `developmentRunFlags`.
- Settings: `--preview-settings --tab general|sessions|rules|safety|diagnostics|app|about`
  (+ `--snapshot <png>`, `--show-help agent|history`, `--welcome 1|2|3 [agents]`, `--until`,
  `--awake`, `--journal`). Both appearances: `--preview-approval --appearance light|dark
  --snapshot <png>` (no registration, no Screen Recording permission). Add `--dump-accessibility`
  to a `--snapshot` run to print what VoiceOver gets.
- Menu: `--export-menu-header <png>`; `--preview-settings [--preview-session] --dump-menu <txt>`
  writes the whole menu as text.
- README images in `docs/images/`: `dist/SleepSteward.app/Contents/MacOS/SleepSteward --appearance
  light|dark --export-illustration <png>`.
- UI test plans: `scripts/ui-test.sh full|lite <folder>`, reviewed by another session
  on a cheaper model (`docs/test-plans/README.md`). A UI or text change that alters what an edition
  shows updates the plan in the same pull request; a new window gets a shot in
  `scripts/screenshots.sh`.
- The menu bar itself is checked by eye (`screencapture` from a coding agent's shell is black).
- DMG window: `scripts/make-dmg.sh` runs pinned `dmgbuild` (`scripts/dmg-settings.py`, background
  from `swift scripts/make-dmg-background.swift`, committed in `Resources/DMG/`). Window 560 x 380
  with the title bar: Finder may show the person's path and status bars over the bottom 56 pt.

## Mac App Store edition (1.0.0 build 81 submitted for review 2026-11-30)

- Named "ClamStop Lite", bundle id `io.github.chanoj.clamstop.appstore`. Code and translations
  write "Sleep Steward": `scripts/store-strings.py` renames the Store bundle's string tables. A
  name shown from a plain `String` or `Text(verbatim:)` must use `Edition.current.appName`.
- `scripts/build-appstore.sh` writes `dist/appstore/`. Upload: `appstore.yml` or Transporter
  (`altool` is not in the Command Line Tools). Product page: `appstore-metadata.yml`. One App Manager team key in the `appstore` environment
  does both. The person
  submits in App Store Connect. Release manually once approved, then set `APP_STORE_URL` in
  `site/src/build.py` and publish the site.
- `Sources/SleepSteward/Store/`: `PowerController` runs in the app behind a `DaemonClient` with the
  same interface as the XPC one; changing a call there means changing both clients.
  `SleepStewardSettings.limitedToStoreEdition` (AppCore) removes hibernation, battery lid hold,
  agents and watched apps.
- UI: gate with `Edition.current.hasBackgroundService`; use `#if APPSTORE` for private API,
  commands and links, which must not be in the Store binary (`verify-appstore.sh` greps it).
- Sandbox: no CPU time of other processes (so no watched apps); no private API (`AudioPauser`,
  `ScreenLocker`, `BuiltInScreen`).

## Features (design in `docs/architecture.md`)

Everything is free (no Pro tier, no license). Keep in mind when changing them:

- Only settings with real behavior are shown; others arrive with their feature.
- Keep new XPC methods behind `XPCServer.control`.
- The agent hook always exits 0 and prints only what the agent expects (`hookReply`): nothing for
  Claude Code and Kiro, whose context gets its output.
- Process anchor of an agent: the nearest ancestor recognized as it (`ProcessTable.agentKind`),
  never the outermost.
- Reports name apps, never power assertions (they can hold titles or file names).
- Features are put to a vote in GitHub Discussions "Ideas" (announcement 41; index in
  `TODO.md`). Before picking the next feature, look at the votes. When one ships, edit its
  discussion rather than close it, or propose closing it with a short comment; publishing or
  closing is public: show the text and wait for the user's OK. Texts: no date promised, no
  competing app named, English.
- Real-Mac tests: run every check yourself (unit tests, snapshots, `--dump-accessibility`,
  simulated hook events, daemon log) and give the user only what needs their eyes, ears or the
  lid. Machines and quirks: `docs/testing.md` "Test machines".
- Sleep on heat from "very hot" only (user's choice, 2026-11-28).
- A crossed-out menu bar icon means a service problem only (user's choice, 2026-11-29).
