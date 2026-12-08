# To do

Open work after 1.1.0 (released 2026-12-06). Design notes per feature live in
[docs/architecture.md](docs/architecture.md); ideas open to votes are on GitHub Discussions.

## Next version (maybe 2.0.0)

- 2026-12-07: ClamStop Lite 1.0.0 (build 81) still "Waiting for Review" since 2026-11-30; case
  with Apple App Review support: 103036158995 (contact form
  <https://developer.apple.com/contact/topic/SC1103/subtopic/select>). Follow up if no answer.
- 2026-12-08: renamed to **Sleep Steward** (code, identifiers, docs, website; #166, #167). The Mac
  App Store edition keeps the name ClamStop Lite until Apple approves it. The GitHub repository
  keeps the name ChanOJ/ClamStop for now, so links and the site URL are unchanged.
- Menu bar icon that pulses whenever a process holds a sleep-preventing assertion
  (`PreventUserIdleSystemSleep`, `PreventSystemSleep`), `bluetoothd` and `powerd` excepted (for
  example a Time Machine backup blocking idle sleep); the menu header summary says so too. Name
  the app, never the assertion's title.
- Stay Awake tab with one button that sets up every installed AI agent and engine (hooks and
  watched apps) at once.
- Desktop Macs: no laptop wording or option. The welcome asks the lid question; the sleep report
  says "battery used"; the diagnostics fix proposes a laptop `hibernatemode`.
- Explain why the Apple menu's Sleep is greyed while Sleep Steward holds `disablesleep` for an agent
  ("What keeps my Mac awake?" or the menu).
- Sleep journal:
  - Screens off and on sometimes 1 s off `pmset -g log`, not corrected.
  - Power button wake: `pmset` dates the wake about 5 s after "Display is turned on", so "Woke up"
    shows after "Session unlocked"; order the wake first.
  - "Hibernate Now requested" is dated at the end of the countdown (accepted for now).
- Hibernate Now alert: a click outside the buttons pauses the countdown ("Hibernate (6 ⏸)"),
  another resumes it.
- Uninstall moves SleepSteward.app to the Trash itself and opens the Finder only if that fails.
- Warn before the first keychain dialog that "Always Allow" is the answer to give.
- The notification about a disk not mounted again opens Disk Utility on Macintosh HD, not on that
  disk.
- Diagnostics badge contrast is about 3.1:1, below WCAG AA (4.5:1).
- Mac App Store edition: next build with the description and keywords of
  [docs/brand.md](docs/brand.md) section 8 (locked while 1.0.0 is in review).

## Later

- Deferred hibernations (lid, delay) unmount external disks too, network shares and disk images
  included; option "no hibernation while an external disk is mounted".
- Encrypted volume remount on macOS 15: DiskArbitration, DiskManagement and Disk Utility's
  keychain route not tried.
- Richer journal: sleep blocked and by whom, unclean boots, wake causes beyond `pmset -g log`.
- Help popover: chat apps (Claude's Chat tab) are not detected.
- Permission prompts may not pause an agent (not checked).
- Count GPU time for watched apps (`ioreg` AGXDeviceUserClient AppUsage); measure first.
- Document the "Disk Not Ejected Properly" behavior in [docs/macos-behavior.md](docs/macos-behavior.md)
  if it is not there.
- Website wording leftovers: `features.*.text` fragments, `privacy.rights.text_html`.
- Optional security: a minimum app build in the XPC requirement (decided not for v1).

## Tests not run yet

- In a future candidate on an Intel desktop Mac: encrypted disk unmount and remount, Hibernate
  Now Cancel, power button wake.
- `brew uninstall` from the tap (module "Hooks around a Homebrew removal" of
  [docs/test-plans/manual-full.md](docs/test-plans/manual-full.md)).
- Codex hooks module (needs the ChatGPT app); Vibe and Kiro: Esc, app renamed, Remove Hooks,
  subagent; caller checks for fast user switching; Open at login and language after a restart.
- No native reading of the German, Spanish, Japanese and Chinese texts.

## After Lite's approval

ClamStop Lite 1.0.0 (build 81) was submitted on 2026-11-30 with manual release; its review status
was still "Waiting for Review" on 2026-12-06 (a request to App Review support is open; do not cancel
the submission, it would go back to the end of the queue). Check App Store Connect before acting. Steps once approved: "After approval" in
[docs/app-store-edition.md](docs/app-store-edition.md). Publishing the site for the App Store link
also publishes what `main` describes: check what is released first.

## AI agents (monthly check, [docs/routines/](docs/routines/))

- State after 2026-12-01: Codex, Mistral Vibe and Kiro CLI merged; Qoder CLI dropped by the owner.
  Open, proposed only: Grok Build (`grok`, `~/.grok/hooks/*.json`, rename "Cursor" in the UI);
  OpenCode V2 plugin (turn event names not documented). Vibe 3.2.0 changed no hook file or event.
- Each new client: the owner approves its design, then tests it for real on a free plan, guided
  one step at a time, before any code.

## Feature votes (GitHub Discussions "Ideas")

Announcement 41; 42 A3, 43 B6, 44 C6, 45 C8, 46 D3, 47 D5, 48 F3, 49 I1 (Sleep Now and Hibernate
Now shortcuts ship; a Stay Awake shortcut or custom keys are still asked), 50 I2, 51 I3, 52 I4, 53
J4 (six languages ship; other languages asked), 144 end Stay Awake on Low Power Mode, 145 end Stay
Awake on fast user switching, 146 pre-release updates channel. Other spec items not built: partial
A2, A4, C1, C7 (OpenCode); low priority A6, A7, C9, D4, F4, G1, H6 ([docs/functional-spec.md](docs/functional-spec.md)).
Pinning the announcement is manual; not confirmed done.

## Other

- PrivacyInfo.xcprivacy: left as is (file timestamps are read only by the daemon, absent from
  Lite); revisit only if Apple flags it (ITMS-91053).
- Not confirmed by a test: the short webmail message in Gmail; sleep on a very hot Mac; a sleep
  report after a real 4 h sleep or a hibernation; the screen lock that must not happen with an
  external screen.
