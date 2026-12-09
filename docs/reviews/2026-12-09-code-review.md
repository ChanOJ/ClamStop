# Code review, 2026-12-09

Review of `Sources/`, `Tests/`, `scripts/`, the README and the contributor files before 2.0.0, by
Claude (the most capable model tier) with a second opinion from a local model, Gemma 4 26B-A4B
(Ollama, 32k context, temperature 0). Axes: documentation, clean and compact code, readability,
open source and Apple practice. Tidying only: no behavior change, nothing in the daemon's
semantics, the XPC protocol, identifiers, signing or releases.

How it ran: 26 rounds, one file or module each (Gemma cannot read the repository, so each round
sent it the files and the rules: no behavior change, no `@State`, no String Catalog, whole
translated sentences). Gemma proposed up to eight points per round; Claude checked each one in
the code and answered agreed, amended or rejected with a reason; Gemma replied. A last round put
ten of the rejected points back to Gemma and asked which it still defended.

## Applied

- [#193](https://github.com/ChanOJ/ClamStop/pull/193): doc comments and comments (a misplaced uninstall doc comment, the deliberate double
  `hibernatemode` read, first-run types, Shared and daemon doc lines) and a pull request template.
- [#194](https://github.com/ChanOJ/ClamStop/pull/194): settings and welcome views: one tab title switch, shared picker options, one
  health-facts modifier, `.sheet(item:)` for the rule editor, one Continue button.
- [#195](https://github.com/ChanOJ/ClamStop/pull/195): one display check (`Mac.externalDisplayConnected`, three copies before), a generic
  XPC call, whole-sentence helpers in `AppModel+Text`, one duration formatter, one preview guard,
  PNG exports that report failures, an unused local, a dead test helper value.
  It also notes in AGENTS.md that a plain Store-edition `swift build` rewrites
  `Package.resolved` (found when #194's first CI run failed).

## Still disagreed: for the owner

### 1. Health facts refresh with `.task(id:)`

File: `Sources/SleepSteward/SettingsView.swift` (`readsHealthFacts`, used by the settings root
and the Diagnostics tab).

- Gemma: replace `.task` + `.onChange(of: serviceState) { Task {...} }` with
  `.task(id: model.serviceState)`; today a quick series of state changes can start overlapping
  reads, and `.task(id:)` is the idiomatic way to keep work and state in step. After 2.0.0.
- Claude: `.task(id:)` cancels a read in progress when the state changes, a behavior change;
  the reads are short (a few system probes).
- Recommendation: keep it for 2.0.0. Since the trio now lives in one modifier, try `.task(id:)`
  after the release if overlapping reads ever show up in the log.

### 2. Graphics state around the menu bar icon's cut-out

File: `Sources/SleepSteward/MenuBarIcon.swift` (`ClamGlyph`, `AppIconGlyph`: the
`.destinationOut` slash).

- Gemma: wrap the `compositingOperation` change in `saveGraphicsState()` /
  `restoreGraphicsState()`; changing the current context without restoring it is a side effect
  that a future macOS could expose. After 2.0.0.
- Claude: the drawing runs in an `NSImage(size:flipped:)` handler that gets its own context each
  time, and the operation is set back to `.sourceOver` on the next line.
- Recommendation: no change.

### 3. Code of conduct

File: none yet (`CODE_OF_CONDUCT.md`, linked from `CONTRIBUTING.md`).

- Gemma: add one (Contributor Covenant): it gives a solo maintainer a written rule to point to,
  instead of ad-hoc decisions when someone behaves badly.
- Claude: a code of conduct must name who enforces it and how to reach them, which only the
  owner can decide; not added without that.
- Recommendation: add the Contributor Covenant 2.1 if you are willing to give a contact address
  (a dedicated alias); otherwise leave it out, as many small projects do.

## Rejected by both

Gemma proposed these, then agreed with the reason given (round numbers in the session log):

- Would have been bugs: observing `didWakeNotification` on `NotificationCenter.default` (only
  `NSWorkspace`'s center posts it); dropping `MainActor.assumeIsolated` in `Timer` and KVO
  callbacks (not on the main actor); sending `journalQuit` from a `Task` (the process exits
  first); a Task loop for the hibernation countdown (does not run during `runModal`); stopping
  the agent hook's stdin read at 1 MB (the agent's write would fail); removing `synchronize()`
  before `exit()`; removing the "redundant" second `currentHibernateMode()` read (a retry);
  `--show-bin-path` taken for a second build; `allPIDs()` taken for an O(N²) loop.
- Translation rule: building sentences from pieces (`hibernateDescription`, `formatDuration`,
  a localized list separator); a `.stringsdict` for "1 hour" (one/other forms only in the six
  languages); moving journal and health-check strings out of the app target (their translations
  live there; the event types are daemon code). An accessibility pass that merges a rule row
  into one VoiceOver element is left for after 2.0.0 (it changes what VoiceOver reads).
- Daemon and Shared code frozen before the release: renames (`isAgentTimeUp`, `isFullWake`,
  `currentCallerUID`, `runAfter`, locals), a `DaemonStatus` factory, `AgentKind` display names
  in Shared, an unstable `sorted(by:)` for the journal.
- Already there or not worth a jump: doc comments that already existed (about ten), constants
  used once, one-line helpers, `CustomStringConvertible` for a log line, splitting guards and
  short functions, `URL` instead of path strings where a prefix test is needed.

The full session log (prompts, Gemma's answers, replies) stays outside the repository.
