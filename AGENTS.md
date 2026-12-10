# Sleep Steward (formerly ClamStop): project notes

Open source (MIT) macOS menu bar app: on lid close, force sleep even in clamshell mode, then
hibernate after a configurable delay (on a desktop Mac, after any sleep); stay awake while AI
agents or chosen apps work. GitHub: `ChanOJ/SleepSteward` (public). Minimum macOS 14 Sonoma.
Two editions: Sleep Steward (Developer ID, root daemon) and ClamStop Lite (Mac App Store,
sandboxed, keeps its name until Apple approves it). Renamed from ClamStop on 2026-12-08 as a
separate app: no migration from ClamStop 1.1.0 (other bundle id, daemon, preferences, hooks); a
Mac must not run both (two root daemons).

## Where to read first

| Topic | File |
|---|---|
| Targets, decisions, each feature's design (hooks, journal, desktop Mac), XPC and `CallerPolicy` | `docs/architecture.md` |
| What macOS was seen doing (lid, pmset, hibernation, heat, windows) | `docs/macos-behavior.md` |
| Tests, CI, CodeQL, GitHub settings, when each check runs | `docs/testing.md` |
| UI test plans and manual tests | `docs/test-plans/` |
| Signing, notarization, releases | `docs/signing.md` |
| Installing a build on a real Mac, development flags, screenshots | `docs/dev-workflow.md` |
| Sparkle updates, daemon takeover | `docs/updates.md` |
| Brand messaging: positioning, voice, taglines, descriptions, keywords | `docs/brand.md` |
| Mac App Store edition | `docs/app-store-edition.md`, `docs/app-store-metadata.md` |
| Translation format, tooling and glossary | `docs/localization.md` |
| Product spec (spec IDs such as C1) | `docs/functional-spec.md` |
| Prompts of scheduled agent tasks (monthly AI agent check) | `docs/routines/` |
| Website (its own repository, [ChanOJ/SleepSteward-site](https://github.com/ChanOJ/SleepSteward-site)) | its `README.md` |
| What users read: settings, command line, uninstall; building from source | `docs/user-guide.md`, `docs/building.md` |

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
- Website: repository `ChanOJ/SleepSteward-site` (clone it next to this one). `docs/`: design,
  tests, releases.
- `TODO.md`: open work, by version; update it when something is done or found.

## Texts that must stay in step

- Public text (README, code comments, UI strings) uses neutral, inclusive wording.
- `docs/brand.md` is the source of every public text about Sleep Steward (website, README, app,
  App Store, GitHub, Homebrew tap, mach73.eu, directories): read it before writing one, and change
  it first when the message changes. Surfaces not aligned yet are noted at its top.
- Never reuse the retired claim "Since macOS 26 Tahoe, there is no longer a setting": say that
  macOS keeps a MacBook awake on the power adapter with an external display, and that System
  Settings has no option to turn this off. Keep the power adapter condition in any such claim.
- Public text does not promote the audio pause option (seen as a fix for unwanted behavior).
- `README.md` opens with the lead and the summary of `docs/brand.md`; the ⓘ help popover
  (`LidHelpView` in `Sources/SleepSteward/SettingsView.swift`) opens with its lid explanation.
- `README.<lang>.md` (de, es, fr, ja, zh-Hans) translate `README.md`: a change to it goes into
  each of them in the same pull request (lead and summary from `docs/brand.md` in that language,
  setting names as the app shows them;
  website links, menu image and FAQ link point to the language's page). Linked docs stay English.
- The About tagline (`WelcomeView.swift`, full and Lite variants, every language) is also the lead
  of the website's home page and Lite help page. The website's build reads it from this
  repository at the latest final release tag: never copy it into the website's strings; the
  pages change at the next release (rebuild and commit them in ChanOJ/SleepSteward-site).

## Layout and identifiers (shared contract, do not rename without updating every user)

- SwiftPM package (`swift build`, no Xcode project), targets in `docs/architecture.md`. App-only
  code goes in `SleepStewardAppCore`, not `SleepStewardShared`: the daemon does not link it.
- Identifiers: `Sources/SleepStewardShared/Identifiers.swift`. App bundle id
  `io.github.chanoj.sleepsteward`; daemon label `io.github.chanoj.sleepsteward.daemon`; XPC Mach
  service `io.github.chanoj.sleepsteward.daemon.xpc`.
- App bundle layout (assembled by `scripts/build-app.sh`): `docs/architecture.md` "Targets".

## Build and test with the Command Line Tools

This Mac has only the Command Line Tools: run the tests with `scripts/test.sh`, not plain
`swift test`. The SwiftUI `@State` macro is unavailable: keep view state in `AppModel`. No String
Catalog either (see "Localization"). A plain `CLAMSTOP_EDITION=appstore swift build` rewrites
`Package.resolved` without Sparkle: build the Store edition with `scripts/build-app.sh` (which
puts it back), or restore the file before committing.

## Real Mac, uninstall and development runs

- Installing a build on this Mac, the daemon comparison and the checks: `docs/dev-workflow.md`.
  When a Developer ID release is installed, ask the owner before replacing it; a signed app cannot
  be overwritten from the agent's shell (never ask to grant App Management). End real-Mac tests
  with the noted `hibernatemode` and no stray Sleep Steward wake. Never run `sfltool dumpbtm`.
- Uninstall undoes only what Sleep Steward changed (`docs/architecture.md` "Defaults restored on
  uninstall").
- Development runs start without a menu bar item: add new development flags to
  `developmentRunFlags` (`Main.swift`). A UI or text change that alters what an edition shows
  updates its test plan in the same pull request; a new window gets a shot in
  `scripts/screenshots.sh`.

## Pull requests

`main` takes pull requests only, with the check "Build, test, package" required (ruleset without
bypass; details in `docs/testing.md`). That macOS build runs only for the files of the inclusion
list in `.github/workflows/ci.yml` (job "What changed"): a change that adds a file or folder the
build reads (a new script a build step calls, a new resource folder, a new package file) adds it
to that list in the same pull request. Squash merge only; auto-merge is allowed. Stacked pull
requests: auto-merge one at a time, in order, each after rebasing it on `main`. Start the next
branch from `origin/main`.

## Releases and updates

- Ask the owner before pushing a tag. A release run waits for the owner's approval: never approve
  it. Never print or commit the secrets (`docs/signing.md`). Process and checklist:
  `docs/signing.md` "Release rules".
- Sparkle (full edition only, `docs/updates.md`): never edit a published or generated feed.

## Mac App Store edition

Named "ClamStop Lite" until Apple approves it; do not change its name, build or listing before
then. Details: `docs/app-store-edition.md`.

- Code and translations write "Sleep Steward"; a name shown from a plain `String` or
  `Text(verbatim:)` uses `Edition.current.appName`.
- UI: gate with `Edition.current.hasBackgroundService`; private API, commands and links go behind
  `#if APPSTORE` (`verify-appstore.sh` greps the Store binary).
- `Sources/SleepSteward/Store/` has a second `DaemonClient`: change both clients together.

## Localization (details in `docs/localization.md`)

- Every string change carries its translations (de, es, fr, ja, zh-Hans) in the same pull request:
  `scripts/localization.py` reports missing, unused or broken ones and CI fails on any. UI text
  shown from a plain `String` needs `String(localized:)`; never build a sentence from translated
  pieces. No String Catalog (the Command Line Tools cannot compile one).
- Terms follow macOS and the glossary; German, Spanish and Chinese use the informal "you", French
  "vous". Docs other than the README translations, the diagnostics report and GitHub issues stay
  in English.

## Features (design in `docs/architecture.md`)

Everything is free (no Pro tier, no license). Keep in mind when changing them:

- Only settings with real behavior are shown; others arrive with their feature.
- Keep new XPC methods behind `XPCServer.control`.
- The agent hook always exits 0 and prints only what the agent expects (`hookReply`): nothing for
  Claude Code and Kiro, whose context gets its output.
- Process anchor of an agent: the nearest ancestor recognized as it (`ProcessTable.agentKind`),
  never the outermost.
- Reports name apps, never power assertions (they can hold titles or file names).
- Features are voted on in GitHub Discussions "Ideas" (announcement 41; index in `TODO.md`): look
  at the votes before picking the next one. When one ships, edit or close its discussion only
  after showing the text to the owner (public; no date promised, no competing app named, English).
- Real-Mac tests: give the owner only what needs their eyes, ears or the lid (snapshots,
  `--dump-accessibility`, simulated hook events and the daemon log are yours). Machines:
  `docs/testing.md` "Test machines".
- Sleep on heat from "very hot" only; a crossed-out menu bar icon means a service problem only
  (owner's choices).
