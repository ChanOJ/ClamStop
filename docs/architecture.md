# Architecture

How Sleep Steward is built, for contributors. What users see is in the [README](../README.md) and the [user guide](user-guide.md); the
design goals in [functional-spec.md](functional-spec.md) (spec IDs such as C1 below); what macOS
was seen doing in [macos-behavior.md](macos-behavior.md).

## Targets

SwiftPM package, no Xcode project.

| Target | Role |
|---|---|
| `Sleep Steward` | Menu bar app (SwiftUI, AppKit menu) |
| `SleepStewardDaemon` | Root LaunchDaemon, registered with `SMAppService` |
| `SleepStewardShared` | What the daemon needs: XPC protocol, identifiers, settings model, power logic |
| `SleepStewardAppCore` | App-only logic, testable without the UI: health check, reports, journal, hooks, screen dimming |
| `SleepStewardTests` | Unit tests ([testing.md](testing.md)) |

App bundle (assembled by `scripts/build-app.sh`, templates in `Resources/`):
`SleepSteward.app/Contents/MacOS/SleepSteward`, `Contents/MacOS/SleepStewardDaemon`,
`Contents/Library/LaunchDaemons/io.github.chanoj.sleepsteward.daemon.plist`
(`BundleProgram` = `Contents/MacOS/SleepStewardDaemon`, `MachServices` = the XPC name),
`Contents/Info.plist` with `LSUIElement` = true, `LSMinimumSystemVersion` = 14.0.

The daemon does not link `SleepStewardAppCore`: app-only code goes there, so that changing it leaves
the daemon unchanged (a new daemon needs the user's approval again on ad-hoc builds).

The Mac App Store edition (ClamStop Lite) is the same package built with
`CLAMSTOP_EDITION=appstore`: no daemon, no Sparkle ([app-store-edition.md](app-store-edition.md)).

## Decisions: `SleepPolicy` and `PowerController`

The daemon decides through the pure `SleepPolicy.decide`: `SleepStewardSettings.lidPlan` (first
matching rule, else the power-source profile), low battery hibernation, then agents, sessions and
"stay awake" rules within the Safety guards (time limit, heat, power adapter only, battery floor).
`PowerController` (`SleepStewardShared`) applies the decision through `PowerEffects` (real in the
daemon, fake in the tests) and persists its state, so that a restart or an uninstall can undo
everything:

- **Delayed hibernation**: on a lid-close sleep, a wake is scheduled after the delay; on that
  wake, `hibernatemode 25` and sleep again; the mode saved before comes back on a user wake, after
  hibernation or at uninstall, which leaves a mode Sleep Steward did not change. When the current mode
  cannot be read (two `pmset -g` failures), the Mac sleeps normally and the mode is left alone:
  Sleep Steward never guesses a mode to put back.
  When the service cannot restore the sleep settings at uninstall (not running, or the call fails), the app
  stops and says so: its Copy Command button copies the `--restore-defaults` command (user guide), and
  Uninstall Anyway leaves the clipboard alone (it may hold the user's own content). When the
  daemon's folder `/Library/Application Support/SleepSteward` does not exist, the daemon never
  started (or already restored), so there is nothing to restore and the uninstall goes on without
  the alert (Mac mini 2026-12-09, where launchd refused the daemon).
- **Stale copies at registration**: before registering the service (first launch, Install or
  Reinstall Background Service, automatic repair), the app reads `lsregister -dump` and
  unregisters its other copies on ejected disk images or deleted (`StaleAppCopies`). A copy in
  the Trash is left alone but shown: while the service does not run, the approval screen and
  Settings > Diagnostics (under the approval row, with the approval steps; the App tab keeps only
  Uninstall) say to delete it in the Finder with Delete Immediately, with "Show in Trash"
  (`OldCopyInTrashNote`): the signed app may not delete it itself (MacBook, rc.2, 2026-12-09), so
  there is no "Remove from Trash" button. It matters since macOS can refuse the new
  daemon until then (`docs/macos-behavior.md`). Full edition only.
- **Hooks and the welcome**: the service starts with "Stay awake while AI agents work" on, so the
  app changes agent hooks by itself only once the welcome is closed and its choice applied
  (`mayChangeAgentHooksAlone`).
- **Desktop Mac** (`PowerEffects.hasLid` false, from `HibernateMode.isPortable`: no internal
  battery; there is no lid, `AppleClamshellState` stays false): delayed hibernation follows any
  sleep, not a lid-close one, with `SleepStewardSettings.hibernateDelay` (no lid plan). A full
  wake before the deadline cancels the plan (on a laptop, only opening the lid does); a dark wake
  keeps it. When the published mode (`Hibernate Mode` in SCDynamicStore, no `pmset` call while
  going to sleep) is already 25, no wake is scheduled: the Mac would be restored from disk only to
  hibernate again (ClamStop 1.x on the Mac mini left mode 25). The master switch still applies;
  the app turns it on once on a desktop (`AppModel.turnOnWithoutLid`), since there is no lid
  setting to turn off.
- **Staying awake with the lid closed**: `pmset disablesleep 1` (and an idle-sleep assertion),
  recorded in `PersistedState.sleepDisabledBySleepSteward`.
- **Inactive without the app**: the app's status poll is the XPC call `appStatus`; the daemon
  watches that process (`DaemonService.appConnected`, `DispatchSource` exit), and
  `PowerController.appRunning` makes `decide` return `leaveAlone` while no app runs (also after a
  daemon start, until the app connects; not with `--foreground`). The agent hook never calls
  `appStatus`.
- **Watchdog** (spec E4): the app calls `appHeartbeat` every 5 s from a common-modes timer, and
  holds off App Nap while sleep is held off. After 6 silent checks while awake the daemon acts as
  if the app quit, until it reports again: with the lid closed it requests sleep unless there is
  a screen and the power adapter. Test by freezing the app (`kill -STOP <pid>`, then
  `kill -CONT <pid>`).
- **Menu actions**: Sleep Now and Hibernate Now go through XPC (`sleepNow`, `hibernateNow`).
  Both release `disablesleep` and keep it off until the wake (`sleepPending`, not cleared by
  "will sleep", which macOS can send without sleeping), or for 30 s if no sleep comes. A lid
  closed after "will sleep" (Sleep Now, then the lid) keeps nothing awake and schedules the
  hibernation wake at once (at least 60 s): the returns to sleep from the dark wakes that follow
  send no "will sleep" (`docs/macos-behavior.md`).

### Defaults restored on uninstall

Undo only what Sleep Steward changed: the saved `hibernatemode`
(`PersistedState.savedHibernateMode`; a desktop Mac or the person may use another than 3), cancel any wake the daemon scheduled, `disablesleep 0` only if Sleep Steward set it
(`PersistedState.sleepDisabledBySleepSteward`), and remove the agent hooks from every file of
`AgentHookTarget.all` (done by the app). Do not write `standbydelay*` (no effect on Apple silicon);
on Intel Macs restore `standbydelayhigh 86400`, `standbydelaylow 10800`.

The app also deletes what macOS and Sparkle keep under its bundle id in `~/Library` (`Caches`,
`HTTPStorages`, `WebKit`, `Saved Application State`). Last, the installed copy (Applications
folder, full edition) moves itself to the Trash with
`NSWorkspace.recycle` (macOS may ask for Touch ID or the password); a copy elsewhere, a failed
move, or Uninstall Anyway (its `--restore-defaults` command runs from inside the app) shows the
app in the Finder instead.

## XPC and who may call

- The system checks the caller's signature (`ClientRequirement`): Developer ID and the daemon's
  Team ID, read once at start; ad-hoc builds: the exact cdhash.
- `CallerPolicy` then lets only root, the console user or the followed app's user change anything;
  other accounts read the status, and get an empty sleep journal (`getSleepLog`). New XPC methods
  go behind `XPCServer.control`.
- The daemon keeps its settings, state and journal as JSON files (`FileStore`) in
  `/Library/Application Support/SleepSteward`: folder 0700, files 0600, root only (after 1.0.0;
  earlier versions left them readable by every account, fixed at the next daemon start).
- The unified log can be read by other accounts: a settings change is logged with every value but
  the watched apps, replaced by their count (`SleepStewardSettings.logDescription`, since 1.1.0). The
  diagnostics report still holds them all.
- Limits: settings and agent message sizes, `AgentTracker.maxLeases`, only the sender's files count
  as transcript activity, and decoded settings are clamped in their `init(from:)`.

## Features

### Stay Awake sessions (spec C1, C2, C4)

`PowerController.startSession(until:)`: an idle-sleep assertion while it runs, named after what
holds it (`IdleSleepReason`: session, AI agents, watched apps); with the lid closed,
`disablesleep` within the guards (same path as agents, `LidDecision.keepAwake`). Any sleep, Sleep
Now or the battery floor ends it. The session-end reminder (`SessionEnd`, app) is posted from the
status poll; "+30 min" starts a new session through XPC. macOS asks the app to reopen when a
notification is clicked: ignored for 2 s after a click.

### AI agents (spec C7)

Adapted from [clamshut](https://github.com/IshaanChamoli/clamshut) (MIT, notice in
`THIRD_PARTY_NOTICES.md`, copied into the app; never reuse its Noto Emoji logo).

- One switch (owner's design, 2026-12-08): "Stay awake while AI agents work" (Stay Awake tab,
  welcome) installs the hooks of every agent found, or removes them all
  (`AppModel.setKeepAwakeForAgents`). While it is on, an agent installed later gets its hook at
  the next check of the agents' files (`installMissingAgentHooks`, every 20 s and when the Stay
  Awake tab opens; installed copy only, not during the uninstall).
  It also watches the AI apps with no hook that are on this Mac (`KnownApps` with `ai`: Aider,
  Ollama, LM Studio, OpenCode, Amp… list and reasons in
  [research/ai-agents-2026-12.md](research/ai-agents-2026-12.md)), stored in `watchedApps` and listed with the agents; turning
  it off forgets them. No confirmation sheet: the ⓘ help says what the hooks send.
- The app writes a hook into each agent's settings:
  `SleepSteward.app/Contents/MacOS/SleepSteward --agent-hook <agent> [event]` (entry point
  `Sources/SleepSteward/Main.swift`). The hook sends the event to the daemon over XPC: same binary, so
  it passes the cdhash requirement.
- The hook always exits 0 and prints only what the agent expects (`hookReply`): nothing for
  Claude Code, which adds a `UserPromptSubmit` hook's output to the conversation.
- Claude Code waiting for the person (`AskUserQuestion`, `ExitPlanMode`): `PreToolUse` pauses
  the turn like `Stop`, `PostToolUse` resumes it. Permission prompts do not pause: measured
  2026-12-02, nothing fires between the approval and the end of the tool, so a long approved
  command could let the Mac sleep (it stays awake up to the 30 min idle timeout instead).
- `AgentTracker` keeps one lease per session. Lid open: an idle-sleep assertion whatever the
  Safety guards, which are for a closed lid (`DaemonStatus.idleSleepPrevented`). While a lease
  exists the daemon probes every 15 s (libproc: process alive, process tree CPU; transcript dates)
  and holds `disablesleep 1`.
- Process anchor: the nearest ancestor recognized as the agent (`ProcessTable.agentKind`, by its
  name such as `claude` or `codex`, or by its script), never the outermost. Agents run by node are
  found by their script; Vibe's server (`vibe-app-server`, Python) rewrites its
  arguments with its own name. The Cursor and Antigravity apps are not anchors (always busy).
- `AgentHookTarget.all` lists each agent's file, layout and events;
  `AgentHookMessage.fromHookInput` and `hookReply` translate their names to Claude Code's. Codex
  reports an interrupted turn with `Interrupt` (translated to `Stop`) and skips a new or changed
  hook until the person trusts it (seen on 2026-12-01 with a test hook in the ChatGPT app 26.1120,
  free plan: untrusted hooks are skipped silently; once trusted, `SessionStart`,
  `UserPromptSubmit`, `Stop`, `Interrupt` on the stop button and `SessionEnd` on a full quit arrive
  from the `codex app-server` process; no subagent could be started; Sleep Steward's own hook not
  tried): the Codex row carries a warning with the steps until the app sees a Codex session in the
  status (`heardFromCodex`, cleared when the hook is added, changed or removed). Gemini CLI,
  Antigravity, Cursor and Copilot CLI follow their documentation only (none tried). Cursor
  `subagentStart` is not hooked (a wrong reply blocks the subagent). Aider: a watched command.
  OpenCode: not yet, its plugin event names were not found. Grok Build, Cursor's name since
  2026-11-30: its app reads `~/.cursor/hooks.json` by its documentation; its `grok` terminal app is
  not supported. Qoder CLI: not supported (its test of 2026-12-01 stopped there, model requests
  stayed queued). A scheduled task checks the agents' documentation monthly.
- Mistral Vibe (seen on 2026-12-01 with a test hook, 3.1.5, free plan): its `hooks.toml` has no
  parser here, so Sleep Steward appends one block between two comments and removes it as a whole
  (`AgentHookBlock`; a file where that would break TOML is refused). `pre_agent` and `pre_llm`
  (before each model call, the sign of work of a long turn) start or refresh the lease;
  `post_agent`, a `turn_failed` notification and `session_end` end it. Each subagent has its own
  `session_id`, followed as a session of its own: no counter that an interrupted turn could leave
  up. No hook at all on Esc: the idle timeout applies. `transcript_path` is a folder written mostly
  at tool and turn boundaries: ignored. Not seen: `turn_failed`, `/clear`, Vibe Desktop; Sleep Steward's
  own hook not tried.
- Kiro CLI (seen on 2026-12-01 with a test hook, 3.8.0, V3 engine, free plan): a file of Sleep Steward's
  own in `~/.kiro/hooks/`, run with the default agent. `UserPromptSubmit` starts the lease,
  `PostToolUse` refreshes it, `Stop` and `SessionEnd` end it; a subagent shares the session's
  `session_id` (no start event). The command ends with `|| true`: by Kiro's documentation a failing
  hook blocks the prompt (and the tool for `PreToolUse`, left out), so a deleted app must not break
  Kiro (its code runs the command through a shell; not tried in a session). The hook prints
  nothing: Kiro adds its output to the conversation. No hook on Esc. Process anchor: the Node.js
  server (`kiro-cli/kas/`), never `kiro-cli`, whose interface uses the processor while idle. Not
  seen: the V2 engine, Kiro IDE; Sleep Steward's own hook not tried.
- `AgentHookFile` writes through symbolic links and deletes its backup when the hook is removed.
  Only a copy in an Applications folder repoints outdated hooks on its own.
- `SleepSteward --get enabled|keep-awake-for-agents` (full edition, 2.0) prints `true` or `false`
  from the service's status and exits 0, without root and without starting the app; 1 when the
  service does not answer (5 s), 2 for an unknown setting. Read-only: it uses `getStatus`, which
  `XPCServer.control` does not guard, and the caller must still pass `CallerPolicy` (the app's
  own binary). For scripts, such as a benchmark checking the AI agents switch before a night run.
- `SleepSteward --suspend-agent-hooks` (full edition, after 1.0.0) removes Sleep Steward's hooks from
  every file of `AgentHookTarget.all`, keeps the list of agents in the app's preferences
  (`AgentHookSuspension`) and exits without starting the app; non-zero when a file could not be
  changed. The next launch from an Applications folder puts them back, and Codex shows its warning
  again. For the Homebrew cask, which runs it on uninstall and on every upgrade (Homebrew cannot
  tell them apart): a plain uninstall leaves no hook behind, a reinstall brings them back.
  The agents switch, Diagnostics' **Install Hooks** and **Uninstall…** forget the list. Earlier
  versions take the option for a normal launch: never run it on them. Removal tried on
  2026-12-01 on an ad-hoc copy with a test bundle id and a temporary home folder
  (`CFFIXED_USER_HOME`); putting back only in unit tests.
- Test without hooks: `SleepStewardDaemon --foreground --simulate-agent SECONDS`.

### Watched apps (spec C5)

`WatchedApps.swift`, `GPUUsage.swift`, `AppMonitor.swift`, `WatchedAppsView.swift`. Busy = a power
assertion (`IOPMCopyAssertionsByProcess`, "AssertionTrueType", the on-behalf PID for audio), over
5 % of a core, or over 5 % of the GPU's time, for the app's process tree (children started since
the last probe included). Probed every 15 s only while the list is not empty; 90 s grace (covers
the gaps between a runner's requests and its model reloads). Same keep-awake path and guards as
agents. The AI apps of `KnownApps` are not offered under "Add App…" nor listed there: the agents
switch adds and lists them.

GPU time: GPU runners (Ollama, LM Studio) use 1-3 % of a core while they generate, so the CPU
alone misses them ([research/watched-apps-gpu.md](research/watched-apps-gpu.md)). `GPUUsage` reads,
for each user client of each `IOAccelerator`, its creator PID and the sum of `accumulatedGPUTime`
in `AppUsage` (`docs/macos-behavior.md` "GPU time per process"). Empty where the driver does not
publish it: then only the CPU and assertions count.

### Rules (spec D1)

`Rules.swift`, `RulesTab.swift`. Conditions: power, external screen, time window. The app reports
the external screen in `appStatus` (CoreGraphics: the root daemon has no window server); the daemon
hears power changes through `notify` and checks time windows each minute.
`PowerController.conditionsChanged` waits 5 s (a screen can drop for a moment). A rule alone takes
`disablesleep` only without screen and adapter, and never during a dark wake.

### Screens (spec C3, G2)

`keepScreensOn` adds a display-sleep assertion during menu sessions. With the lid closed macOS
leaves the built-in panel lit under `disablesleep`, so the app (`ScreenDimmer`,
`BuiltInScreen.swift`: private DisplayServices, user session only) sets it to 0 while the daemon
keeps the Mac awake, saves the level in the app's defaults and restores it on lid open, quit,
uninstall or next launch.

### Locking (spec F2)

`LidLock` (lock on lid close) and `SleepLock` (lock when the Mac sleeps, `IORegisterForSystemPower`:
locks before every sleep and holds it 0.5 s; Sleep Now and Hibernate Now lock 1 s before asking).

Hibernation cuts the ports' power, so an external disk comes back "not ejected properly" (seen
2026-12-02). "Hibernate Now" unmounts external volumes first (`ExternalDisks`, DiskArbitration,
from the app): `HibernateConfirm` lists them with their icons, names the apps holding a busy one (`lsof`),
retries every 2 s and keeps "Hibernate" off until none is left, then counts down 10 s (5 s was
too short to read, 2026-12-03) and hibernates. A click in the window, outside its buttons,
pauses the countdown ("Hibernate (6 ⏸)") and another resumes it (user's request, 2026-12-04).
The window is sized by `HibernateConfirm.fit` after each change, not by the hosting
controller (`.preferredContentSize` made AppKit loop on constraints and abort, 2026-12-04). Cancel mounts them again at once, and the app
does at wake (`DiskMount`: `diskutil mount` by volume UUID, checked with `diskutil info`; 3 tries
5 s apart while the volume is not back), with a notification that opens Disk Utility on the
internal volume (`DiskUtility.internalVolumeURL`, mounted at "/": "Macintosh HD" unless renamed)
for those left out: Disk Utility opens on the volume handed to it as a document
(`NSWorkspace.openURLs:withApplicationAtURL:`), and reopens on the one selected last without one
— often the disk that stayed unmounted. An unmounted FileVault volume locks at once, and
neither `diskutil mount` nor DiskArbitration unlocks it (`mountDisk` and a whole-disk `DADiskMount`
report success; the latter mounts the EFI partition instead), seen 2026-12-03 on macOS 15.8.3.
Its passphrase, when macOS
saved it, is a generic password of the login keychain whose service and account are the volume
UUID (label: the volume name, kind "Encrypted Volume Password"): the app reads it with
`SecItemCopyMatching` and pipes it to `diskutil apfs unlockVolume <uuid> -stdinpassphrase` (no
administrator needed), never keeping or logging it. macOS asks for the login password: with
Allow, twice at every wake; with "Always Allow", once, then never (the app joins the item's
access list, next to Disk Utility and APFSUserAgent); Deny gives `errSecUserCanceled`. A locked
volume is not tried again. The window's row for an encrypted volume says to click "Always
Allow". Before the first keychain dialog of any kind (that read at wake, DiskArbitration while
unmounting one, the screen lock), the app posts a one-time notification that "Always Allow" is the
answer to give (`KeychainWarning`, `DefaultsKey.keychainWarningShown`). Tried with an ad-hoc test
binary only: the dialog for the signed app, and whether the access survives an update, are not
checked. Network shares and disk images are left alone. Automatic hibernations (lid,
delay) do not unmount yet.
`ScreenLocker` calls the private `SACLockScreenImmediate` (`login.framework`, full edition only;
falls back to `pmset displaysleepnow`). Audio pause before a planned hibernation is automatic
(spec F1, `AudioPauser`, private MediaRemote): sent when the Mac goes to sleep with the lid
closed, never at lid close alone (the Mac may stay awake); playback resumes at lid open.

### Heat (`ThermalLevel`)

The warmer of macOS's pressure level and `ProcessInfo.thermalState`. Sleep from "very hot"
(trapping, or `serious`) only: heavy is the plateau of long jobs (user's choice, 2026-11-28). Each
journal event holds the level; the daemon logs every change, journals those while it stays awake
with the lid closed, and the heat guard looks again after the 5 s settle delay.

### Sleep journal and report (spec H3, B5)

- The daemon journals its events (full wakes only), shown by day in `JournalView`, a resizable
  window, with seconds (events often share a minute). A full wake with no kernel sleep since
  the last "will sleep" (`kern.sleeptime` older than that message, minus 60 s, or than the
  previous wake: `KernelSleep`) removes that sleep and is not journaled: with `disablesleep 1`
  macOS sends both when the screens turn off without sleeping. On a Mac without a battery
  (`HibernateMode.isPortable`) wakes carry no lid detail and no "lid" reason, and any wake ends
  the sleep session. Wake reasons come from `IOPMrootDomain` "Wake Reason" / "Wake Type" (`WakeReason`,
  matched on strings seen on this Mac); entries written by earlier versions have no reason.
  Dates are stored in UTC (ISO 8601 with milliseconds, `SavedDates`; older files with whole
  seconds are read too), shown in local time with seconds; the diagnostics report writes local
  time with its offset. The journal is kept sorted by date (`SleepLog.sorted`, stable: events of
  the same millisecond keep the order they were recorded in; the user's request, 2026-12-05).
- The daemon journals `.hibernate` when it gets the Mac ready to hibernate, before macOS turns the
  screens off and sleeps (5 s later on the MacBook, 15 s on the Mac mini). The journal shows no
  line for it: the sleep it led to (`SleepLog.hibernationSleep`: the next sleep within
  `hibernationTimeout`, with no wake, cancel or other hibernation between) reads "Hibernated", and
  its session counts as hibernated, Hibernate Now included (the owner's request, 2026-12-09). A
  hibernation with no such sleep keeps its own "Hibernated" line.
  In `hibernatemode 25` (the person's choice), macOS hibernates at every sleep: the daemon then
  journals `.hibernate` just before each `.sleep` it did not ask to hibernate, so those sleeps
  read "Hibernated" too (Mac mini, 2026-12-10: the sleep report said "asleep" for a night in
  hibernation). A session also counts as hibernated when its closing wake resumed from disk
  (`fromDisk`, from `pmset -g log`; macOS standby).
  At most 5 000 events, 30 days.
- Since 1.1.0 (`SleepEvent.Kind`, pure logic in `JournalSources.swift`), only what macOS reports
  reliably without the unified log (`log show` is refused on a standard account):
  - startup and shutdown (`BootHistory`): `kern.boottime` at the daemon's start, compared with
    the boot and the stop time the previous run saved (`JournalState`, `journal-state.json`;
    SIGTERM and the update takeover save the stop). A new boot without a saved stop is an
    unexpected shutdown (power cut, crash, forced shutdown); the same boot without one is a
    crash of the daemon. Shutdown and restart cannot be told apart.
  - `pmset -g log` (no administrator needed), read 15 s after each full wake and each "screens
    turned on" (one read at a time, up to 3 tries while a wake is missing, about 1 s of CPU, off
    the main queue), for the events of the last 3 hours, or from the last sleep not read yet, up
    to 72 hours back (`PowerLogAnnotation`):
    - the real date of a sleep: its "Entering Sleep state" line, up to 16 s after "will sleep"
      (sent when the screens turn off), and its cause from the first sleep line's quotes
      (`SleepCause`): "Idle Sleep", "Clamshell Sleep", "Maintenance Sleep" / "… Back to Sleep",
      "Software Sleep pid=N": Sleep Steward when N is one of its `pmset sleepnow` processes
      (`SystemPower.sleepNowPIDs`) or the daemon, the Apple menu when N is `loginwindow`, else
      the app of that process if it still runs;
    - for a full wake: the first "Wake from …" or "DarkWake to FullWake from …" line ("Hibernate"
      = disk; "Standby", logged by an Intel Mac mini for both, = unknown), the `DarkWake` lines
      before it (a count, not one line each), and its "due to" text, which replaces the IOKit
      reason unless it says nothing: a mouse click on the Mac mini first makes a dark wake
      ("EC.Bluetooth/Maintenance", what IOKit still says), a second click the full wake
      ("HID Activity"). Keyboard, mouse and trackpad cannot be told apart there;
    - screens off and on: the nearest "Display is turned off/on" line within 30 s (the app's
      notification came 14 s late once).
    The recorded date is kept when it falls within the log's second (the log has whole
    seconds), else the log's date is used, so the journal shows the times of `pmset -g log`
    (the app's screen notifications came up to a second early). A wake dated after a "screens
    on" or "session unlocked" that followed its sleep moves just before them
    (`PowerLogAnnotation.wakesFirst`): with the power button macOS tells of the wake about 5 s
    after "Display is turned on". ClamStop Lite cannot run
    `pmset`: its sleeps keep the "will sleep" time and have no cause.
  - "Sleep Now requested in Sleep Steward" / "Hibernate Now requested in Sleep Steward": the XPC
    `sleepNow` / `hibernateNow` (menu or shortcut; Lite: its own `sleepNow`). Since 2.0 the app
    journals "Hibernate Now requested" when asked, before its confirmation and countdown (an
    `appEvent`), and the daemon skips its own while that request is pending
    (`SleepLog.requestPending`; Sleep Now likewise since 2.0.1, before the screen lock); a cancel then follows it.
  - power adapter plugged in or unplugged: `kIOPSNotifyPowerSource`, only when the state changes.
  - `hibernatemode` changed by others: the SCDynamicStore key
    `State:/IOKit/PowerManagement/CurrentSettings` ("Hibernate Mode"); the values Sleep Steward sets
    are left out (`HibernateModeWatch`).
  - external volumes (`DiskMonitor`, DiskArbitration, `ExternalVolume.isExternal`): mounted,
    unmounted (an encrypted one "and locked"), removed while mounted ("not ejected properly",
    not verified on a real Mac). The volumes there at start are not journaled.
  - the app's starts (version, "updated" when it changed), quits, and ends without its quit
    message (`appEvent(.appQuit)` from `applicationWillTerminate`): a crash or a forced quit.
  - sleep prevented: every minute, once macOS's idle delay ("System Sleep Timer") plus a minute
    has passed with the lid open and Sleep Steward not keeping the Mac awake, the apps whose
    assertions stop idle sleep, by app name (`ProcessNames.appName`, never assertion names).
  - seen by the app (`JournalObserver`) and sent with the XPC `appEvent`, limited to
    `SleepEvent.appJournalKinds`: screens off and on (`NSWorkspace.screensDidSleep/Wake`: macOS
    turns every screen off together), external screens connected or disconnected with their
    name (`NSScreen.localizedName`, compared 5 s after a change), session locked and unlocked
    (`com.apple.screenIsLocked` / `screenIsUnlocked`; "Session", the user's wording,
    2026-12-05), and "Hibernate Now" cancelled in its confirmation. Each carries the time the app
    saw it (`AppJournalEvent.date`, used when within the last 10 minutes). Nothing while the app
    is not running.
  - ClamStop Lite records the app's events, the adapter, its starts and quits itself; no boot,
    disk, `hibernatemode`, dark wake or sleep-prevented events.
- "Mac warm", "hot" or "very hot" follow only sleep, wake, hibernation and staying-awake lines,
  where heat counts (the level is stored with every event). The Diagnostics description of the
  journal leaves out the lid, adapter and battery on a desktop Mac.
- Each event has a severity (`SleepEvent.severity`, derived, so older entries get one): info,
  warning (⚠️: staying awake stopped by a guard such as heat or battery, "Mac hot", sleep
  prevented, `hibernatemode` changed by others, Lite unable to stay awake) or critical (🛑:
  unexpected shutdown, daemon or app crash, disk not ejected, "Mac very hot", app not
  responding). The report writes `severity=1|2` (user's request, 2026-12-04).
  Volume, screen and app names go into the diagnostics report too: the person reads it before
  sending (decided 2026-12-04).
- Sleep report (app only): on `didWakeNotification` and on lid open, 5 s and 30 s later,
  `SleepReport.latest` reads the journal (newest sleep of 4 h or more, ended less than 1 h ago,
  once). On a desktop Mac (`Mac.hasLid` false: no internal battery) the report says
  neither the power adapter nor the battery: `SleepReport` takes the Mac's kind and leaves both
  out. Not while the screen is locked (macOS shows "Notification" without its text there and the
  banner went unseen on the Mac mini): the unlock (`com.apple.screenIsUnlocked`) reports it, within
  the hour after the wake. Try it with a 2-minute minimum, then delete the key:

  ```bash
  defaults write io.github.chanoj.sleepsteward sleepReportMinimumMinutes -int 2
  ```

### What keeps my Mac awake (spec H2)

The app alone reads `IOPMCopyAssertionsByProcess` (`AssertionReader`, no root). `AwakeList` groups
by outermost app bundle, follows "on behalf of" and sets macOS services apart. Reports name the
apps, never the assertions (they can hold titles or file names). Not verified in a sandboxed
build. While the service holds `disablesleep` itself (`AwakeList.sleepDisabledBySleepSteward`),
macOS greys out the Sleep item of the Apple menu: the window says so under the "Sleep Steward"
section, and the menu header carries the same line (after the Apple logo) - use Sleep Now in the
Sleep Steward menu. Each grey line of the menu header starts with a monochrome SF Symbol: the
menu bar badge of what keeps the Mac awake, then the lid line, the Apple logo and, for the
hibernation line, the battery on a MacBook or a snowflake on a desktop Mac (`MenuHeaderView.Line`,
owner's choices 2026-12-09).

### Diagnostics and problem reports (spec H4)

Checks in `HealthCheck`, report text in `DiagnosticsReport` (home folder as `~`, at most 60 000
characters for a GitHub issue), prefilled issue and e-mail in `ProblemReport`. The app sends
nothing itself and holds no secret (no SMTP, no GitHub token). E-mail reports go to
`Links.reportEmail`, an alias for Sleep Steward alone. A browser as mail app gets a short `mailto:`.
`DiagnosticsReport` and the GitHub issue stay in English (read by the maintainer).
`--export-diagnostics <file>` writes the real report without telling the daemon that the app runs
(installed copy only: another build gets no XPC answer).

The badge on the Diagnostics tab and the symbols of its rows take the level colors of
`Contrast.swift`: at least 4.5:1 against the settings window's background in both appearances
(WCAG AA), the selected tab's fill included; `LevelColorTests` pins the values.

The `hibernatemode` check warns only when the daemon still has a mode to put back
(`DaemonStatus.hibernateModeToRestore`, the saved `PersistedState.savedHibernateMode`) while idle:
a mode the person or another tool chose is never a fault, whatever the macOS default (3 on
portables, 0 on desktops; decided 2026-12-04 after the Mac mini test).

ClamStop 1.x installed too (`FormerApp`, full edition only): Sleep Steward is a separate app, not
its update (decided 2026-12-08), so both could run, each with its own root daemon acting on every
sleep. A ClamStop copy (bundle id `io.github.chanoj.clamstop`) in an Applications folder adds a
red row "ClamStop is still installed" with "Open ClamStop", and an alert at each launch says to
uninstall it from ClamStop's App tab. Copies in the Trash or a build folder do not count; the Mac
App Store edition (`.appstore`) is not ClamStop 1.x. Preview: `--former-app`.

### Notifications (spec H5)

The root daemon cannot post them: `PowerController.notify` keeps the last `Notice`s in
`DaemonStatus.notices`, and the app's `Notifier` posts the new ones (`DefaultsKey.lastNoticeDate`).
The approval notice comes from the app's own view of the service.

### Waiting for the service (`ServiceWait`)

The app looks every second, posts the approval notification again after
`ServiceWait.reminderDelay` (5 min) if the switch is still off, and after twice the delay looks
every 5 s (every second again after "Open System Settings…").

### First run

`WelcomeView` opens at first launch; its choices reach the daemon once the service answers
(`AppModel.applyPendingFirstRun`). The app tells a desktop Mac from a portable the same way the
daemon does, `HibernateMode.isPortable` (an internal battery in `IOPSCopyPowerSourcesList`),
through `Mac.hasLid` (`Mac.swift`). The welcome has three screens on every Mac: on a desktop the
first asks about AI agents instead of the lid (default: stay awake for them), then approval, then
hibernation (no battery wording, 5 minutes to 4 hours).

### Desktop Mac (Mac mini, Mac Studio, iMac, Mac Pro)

- Texts name the Mac: `Mac.name` is the family from `product-name` of `IODeviceTree:/product` on
  Apple silicon ("Mac mini (2024)" -> "Mac mini"), or from the `hw.model` prefix on Intel, whose
  platform device gives the model identifier as `product-name` ("Macmini8,1", Mac mini 2018)
  (`MacModel.familyName`, tested; fallback "Mac"). The diagnostics report writes it with the kind
  ("Mac: Macmini8,1 (Mac mini, desktop)") and leaves `adapter=` out of a desktop's journal lines.
- macOS sleeps a desktop when its screen turns off (System Settings > Lock Screen > "Turn display
  off when inactive", `displaysleep`; Energy > "Prevent automatic sleeping when the display is
  off" sets `sleep 0`). General says so and opens Lock Screen settings (both kinds of Mac; the
  owner could not find the setting on the Mac mini). Sleep Steward does not write `sleep` or
  `displaysleep`. The About tagline
  uses it on a desktop; the website and the App Store stay generic.
- Hidden: the Rules and Safety tabs (their settings are about the lid, battery and heat with the
  lid closed), the lid picker, the battery section, "Immediately" among the hibernation delays,
  the journal's Battery column. "Lock the screen when your Mac sleeps" moves to General.
- Menu header: "Sleeps when its screen turns off" and "Hibernates after …".
- Development runs: `--desktop` shows the desktop variant (name "Mac mini"); other previews show a
  laptop ("MacBook"). `--export-diagnostics` reads the real Mac.
- Not done yet: ClamStop Lite on a desktop (after Apple approves Lite).
- The keychain warning is posted when a lock or disk switch is turned on, not at the lock (the
  Mac sleeps at once, so nobody saw it on the Mac mini).

## App and UI

- Settings window: seven tabs (`SettingsTab`, `SettingsRootView` in `SettingsView.swift`, the
  other tabs in `SettingsTabs.swift` and `DiagnosticsTab.swift`; rows and cards in
  `Components.swift`). Only settings with real behavior are shown.
- Menu bar menu: AppKit `NSStatusItem` (`StatusMenuController`, `StatusMenu.swift`, adapted from
  DigUp, MIT), rebuilt on each opening; the header is a SwiftUI view.
- Menu bar icon: template images only (`MenuBarIconStyle`, `MenuBarIcon.swift`; default `appIcon`
  since 2026-11-30), so macOS tints them for every menu bar. The clam is drawn in code
  (`ClamGlyph`, isometric line art). Crossed-out variants mean a service problem only; "Do what
  macOS does" keeps the plain icon (user's choice, 2026-11-29).
- Badge (`AwakeReason`), first that applies: Stay Awake session (cup), AI agents (sparkles), a
  watched app (hourglass) while Sleep Steward holds sleep off, then any other app or service that
  keeps the Mac itself awake (raised hand, 2026-12-08). Left out: screen-only assertions and every
  macOS service but Time Machine (`AwakeList.countedServices`; Handoff, Contacts sync,
  background downloads and powerd came and went all the time). A macOS helper working for an
  app counts as that app (`responsibility_get_pid_responsible_for_pid`, full edition: WebKit
  playing a Safari web app's sound), and apps go by their Dock name. The app reads the assertions at most every 5 s on its status refresh. The menu header then says "Sleep
  prevented for …" (since the oldest assertion) and "Kept awake by …", whatever Sleep Steward
  does; on a desktop Mac that line replaces "Sleeps when its screen turns off". With the lid, the
  lid line stays: the lid still puts the Mac to sleep.
- No screenshots of System Settings in the app: `ApprovalIllustration` draws the row to turn on,
  in the current appearance and language.
- Windows are sized with `NSHostingController.sizeThatFits` (`FittedWindow`).
- Everything is free. Full edition: "Buy me a coffee" (`Links.donation`) in the About tab and at
  the bottom of the App tab, "Donate…" in the menu; `Edition.current` turns it off in the Store
  edition.

## Updates

Sparkle 2 and the daemon takeover after an update: [updates.md](updates.md).
