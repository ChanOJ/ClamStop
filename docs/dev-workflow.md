# Development workflow

How an agent builds, installs and checks Sleep Steward on a real Mac, and the development
flags of the app. Rules for agents: `AGENTS.md`.

## Installing a new build on this Mac (ad-hoc signed)

First `codesign -dv --verbose=2 /Applications/SleepSteward.app`: when a Developer ID release is there,
ask the user before replacing it, whatever the daemon comparison says. An ad-hoc build is signed
differently, so expect the "Different" case below the first time.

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
  ([docs/building.md](building.md) "Updating an unsigned build"). The app registers a silent service again by itself
  (`ServiceWait`). Every such install needs the user's approval again, so batch daemon changes.

A signed (Developer ID) app cannot be overwritten from the agent's shell: macOS App Management
refuses `ditto` ("Operation not permitted", the app stays intact; never ask to grant it). Quit
Sleep Steward, `open` the DMG, ask the user to drag Sleep Steward to Applications > Replace, then
`open /Applications/SleepSteward.app --args --reinstall-service`.

Check with `launchctl print system/io.github.chanoj.sleepsteward.daemon` and the log
(`/usr/bin/log show --predicate 'subsystem == "io.github.chanoj.sleepsteward"'`; the app's `service`
lines are `notice`, kept; `info` lines disappear within minutes). Do not run `sfltool dumpbtm`
(administrator prompt at every call). End real-Mac tests with `hibernatemode 3` and no stray
Sleep Steward wake (`pmset -g`, `pmset -g sched`). Quitting the app to install ends a running
"Stay Awake" session and releases `disablesleep`.

## Development runs, screenshots and UI checks

- Development runs (`--preview-*`, `--snapshot`, exports) start without a menu bar item
  (`Main.swift`): they share the installed app's preferences, and a hidden item there made the
  installed app's icon disappear. Add new development flags to `developmentRunFlags`.
- Settings: `--preview-settings --tab general|sessions|rules|safety|diagnostics|app|about`
  (+ `--snapshot <png>`, `--show-help agent|history`, `--welcome 1|2|3 [agents]`, `--until`,
  `--awake`, `--journal`; `--desktop` shows the desktop Mac variant). Both appearances: `--preview-approval [--old-copy-in-trash] --appearance light|dark
  --snapshot <png>` (no registration, no Screen Recording permission). Add `--dump-accessibility`
  to a `--snapshot` run to print what VoiceOver gets.
- Menu: `--export-menu-header <png>`; `--preview-settings [--preview-session | --preview-blockers] --dump-menu <txt>`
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

