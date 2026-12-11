# Testing and checks

Every test and automatic check of Sleep Steward, and when it runs. Each one runs only when what it
checks has changed, so that merges do not wait for nothing.

| Kind | What it covers | Where |
|---|---|---|
| Unit tests | sleep policy, rules, hibernation plan, agents, journal, hooks, reports, settings decoding | `Tests/`, `scripts/test.sh` |
| CI build | both editions build, tests, translations, bundles, DMG | `.github/workflows/ci.yml` |
| Code scanning | CodeQL: workflows, Python, Swift | `.github/workflows/codeql.yml` |
| Website | in its own repository, ChanOJ/SleepSteward-site (its README: build check, deployment, smoke tests) | `release.yml` job "Update the website" starts its deployment |
| UI test plans | every window, both editions, six languages, from screenshots | [test-plans/](test-plans/README.md) |
| Manual tests | lid, sleep, hibernation, service, notifications, installs, updates; desktop Macs (no lid) for 2.0.0 | [manual-full.md](test-plans/manual-full.md), [manual-lite.md](test-plans/manual-lite.md), [manual-desktop-mac-mini.md](test-plans/manual-desktop-mac-mini.md) |

## When each one runs

| Trigger | Unit tests and CI build | CodeQL Swift | UI plans | Manual |
|---|---|---|---|---|
| Pull request changing the app | yes | no (about 15 min) | when it changes the UI, texts or what an edition shows | — |
| Pull request changing nothing the app build uses | skipped (reported as passing) | no | — | — |
| Push to `main` | yes, when the app changed | no | — | — |
| Weekly (Monday) | — | yes | — | — |
| Release candidate tag (`v*-rc.*`) | yes (signed build) | — | both editions, before the tag | full edition, core run on the signed build |
| Final release tag | yes | yes (findings read before approving the release) | if anything changed since the last candidate | changed areas only |
| App Store upload | yes, plus Apple's validation | — | Lite | Lite, on a sandboxed build |
| Daemon or `SleepStewardShared` change | yes | next weekly run | — | lid, sleep, staying awake, updates |

The plans were checked on 2026-11-30 against every settings control, menu item, notification and
feature: each maps to a unit test, a UI check or a manual step. Check again when a feature is added.

## Unit tests

```bash
scripts/test.sh
```

Use it rather than `swift test`: with only the Command Line Tools, SwiftPM does not find the Swift
Testing macros, and the script passes their path. Tests use fakes for macOS (`FakeEffects` in
`TestSupport.swift`, with the helpers the test files share): no sleep, no root, nothing changed
on the Mac.

Coverage, measured on 2026-12-10 (357 tests, some parameterized): lines of `SleepStewardShared`
96 %, `SleepStewardAppCore` 91 %, `SleepStewardDaemon` 23 %. The SwiftUI app and the daemon's top-level code (`main.swift` after `DaemonService`) are not
covered: the UI plans and the manual tests cover them. Since 2026-12-10 the tests import the daemon
target with `@testable` (`FileStore` with damaged files, the calls `XPCServer` refuses), and
`AgentHookExitTests` runs the built `SleepSteward --agent-hook` for every agent (exit 0, only the
expected output). Those tests make refused calls only: an accepted one would act on the Mac
through the daemon's real effects (`pmset sleepnow`, scheduled wakes, `hibernatemode`).

Decided 2026-12-10 (owner): no test of an accepted `XPCServer` call. It would need a seam in the
daemon (a `DaemonService` built on fake effects) for little gain: who may call is tested apart
(`CallerPolicy` in `HardeningTests`), and an accepted call only runs its command, which the
`PowerController` tests cover with `FakeEffects`. Revisit if `XPCServer` gains logic of its own.

Measure the coverage again with:

```bash
scripts/test.sh --enable-code-coverage
```

```bash
xcrun llvm-cov report .build/debug/SleepStewardTests.xctest/Contents/MacOS/SleepStewardTests -instr-profile .build/debug/codecov/default.profdata -ignore-filename-regex='Tests/|\.build/'
```

## CI build (`ci.yml`)

The required check **Build, test, package** (do not rename it: the `main` ruleset names it) runs
on a macOS runner: pinned dependencies, build, unit tests, translations
(`scripts/localization.py`), the Mac App Store edition (`build-appstore.sh`, including
`verify-appstore.sh`), the full app (`build-app.sh`, `verify-app.sh`) and its DMG, kept 14 days as
an artifact.

The job "What changed" runs it only when a change touches a file of its inclusion list (in
`ci.yml`): `Package.swift`, `Package.resolved`, `Sources/`, `Tests/`, `Resources/`,
`THIRD_PARTY_NOTICES.md`, `ci.yml` itself and the scripts the build's steps run, with the files they
call. Anything else (docs, notes, `TODO.md`, other scripts and workflows) skips it; a
skipped required check counts as passing. A new file the build reads joins that list in the same
pull request (`AGENTS.md` "Pull requests").

GitHub's macOS arm64 runners are sometimes saturated: a job that gets no runner within 15 minutes
is cancelled ("not acquired by Runner of type hosted", seen 2026-11-30). Run it again later; it is
not a test failure.

## Code scanning (`codeql.yml`)

- Actions workflows and Python: on pull requests that change them, on pushes to `main` that
  change them, weekly. Under a minute.
- Swift needs a traced build of the whole package on macOS (about 15 minutes), so never on pull
  requests or merges: weekly, **Run workflow**, and final releases 1.0 and later, before the
  release asks for approval (`release.yml`; 0.x and candidates skip it). The findings are in the
  job summary. Until 2026-12-01 a smaller "core" scope also ran after merges: the first 38 Swift
  runs, mostly those, took about 9 h 40 of macOS runners without a single alert.

CodeQL is not a required check.

## Workflow security

- Actions from GitHub only, pinned by commit SHA (the repository requires it); Dependabot
  updates them weekly, a week after their release.
- `GITHUB_TOKEN` is read-only by default; each job asks for what it needs. Checkouts keep no
  credentials (`persist-credentials: false`).
- No `pull_request_target`, no cache. Values from the event reach scripts through `env`, never
  inside `run:` text.
- Secrets live only in the `release` and `appstore` environments, which accept `main` and `v*`
  tags and wait for the owner's approval. The release builds and signs in one job, which cannot
  write to the repository, and publishes from another job without secrets.

## GitHub settings (2026-12-01)

- Ruleset `main`: pull request required (squash merge only, also in the repository settings),
  check **Build, test, package** required, no force push or deletion, no bypass. Ruleset "release tags": `v*` tags cannot be moved or deleted. Releases
  are immutable.
- Secret scanning with push protection, Dependabot alerts and security updates, private
  vulnerability reporting ([SECURITY.md](../SECURITY.md)), CodeQL advanced setup.
- `website` environment (`main` only): secret `SITE_TOKEN`, which starts the website's deployment
  (fine-grained token for ChanOJ/SleepSteward-site only, **Actions** read and write).
- Auto-merge allowed (since 2026-12-01): a pull request set to merge itself waits for the
  required check.

## Test machines

- The author's MacBook Pro (Apple silicon, macOS 27) reaches its external display only through a
  Dell WD19S dock. macOS 27 has a known bug there: the external display flickers for about 2
  minutes when it turns on, so display observations through the dock are unreliable (is the
  display lit during the hibernation wake? "Display is turned on" shows for about 2 s with
  `capabilities=9`, a dark wake). Settling it needs a test with the display plugged directly into
  the Mac over HDMI, which may still be blurred by the same bug.
- Before a sleep test on a real Mac, run `pmset -g assertions`: a `PreventSystemSleep` held by
  another process (for example `caffeinate -s` started by another agent session) keeps a Mac on
  its power adapter from sleeping. Sleep Now then only turns it into a dark wake ("Entering
  DarkWake state" in `pmset -g log`, the "Sleep/Wakes since boot" count unchanged), the daemon
  rightly leaves that sleep and wake out of the journal, and no wake test means anything (MacBook,
  2026-12-10). On battery the assertion does not hold.
- A Mac mini (Intel 2018, macOS 15.8.3, `hibernatemode` 25 by the owner's choice, standard
  non-admin account: `log show` is refused) covers desktop Macs and Intel. Its external
  disk "Photos CS" is the owner's: ask before any disk test. Apple menu Sleep stays greyed for
  about 2 minutes after an agent turn (`SleepDisabled`); a display-off test needs about 11 minutes
  untouched; a mouse wake after a Bluetooth DarkWake needs a second click (wake with a key).
- Light and dark mode do not change the menu bar on macOS 27: check the icon by eye once.
