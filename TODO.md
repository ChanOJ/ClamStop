# To do

Open work after 1.1.0 (released 2026-12-06). Design notes per feature live in
[docs/architecture.md](docs/architecture.md); ideas open to votes are on GitHub Discussions.

## Next version (maybe 2.0.0)

- Menu bar icon that pulses whenever a process holds a sleep-preventing assertion
  (`PreventUserIdleSystemSleep`, `PreventSystemSleep`), `bluetoothd` and `powerd` excepted (for
  example a Time Machine backup blocking idle sleep); the menu header summary says so too. Name
  the app, never the assertion's title.
- Stay Awake tab with one button that sets up every installed AI agent and engine (hooks and
  watched apps) at once.
- Desktop Macs: no laptop wording or option. The welcome asks the lid question; the sleep report
  says "battery used"; the diagnostics fix proposes a laptop `hibernatemode`.
- Explain why the Apple menu's Sleep is greyed while ClamStop holds `disablesleep` for an agent
  ("What keeps my Mac awake?" or the menu).
- Sleep journal:
  - Screens off and on sometimes 1 s off `pmset -g log`, not corrected.
  - Power button wake: `pmset` dates the wake about 5 s after "Display is turned on", so "Woke up"
    shows after "Session unlocked"; order the wake first.
  - "Hibernate Now requested" is dated at the end of the countdown (accepted for now).
- Hibernate Now alert: a click outside the buttons pauses the countdown ("Hibernate (6 ⏸)"),
  another resumes it.
- Uninstall moves ClamStop.app to the Trash itself and opens the Finder only if that fails.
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
