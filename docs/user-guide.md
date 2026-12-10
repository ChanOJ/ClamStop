# Sleep Steward user guide

What each setting does, the command line, and how to uninstall. Installing:
[README](../README.md#install).

- [Features](#features): [Lid and hibernation](#lid-and-hibernation-general) ·
  [Stay Awake](#stay-awake) · [AI agents](#ai-agents) · [Apps that work](#apps-that-work) ·
  [Rules](#rules) · [Safety](#safety) · [Diagnostics](#diagnostics) ·
  [App and notifications](#app-and-notifications)
- [Command line](#command-line)
- [Uninstall](#uninstall)
- [Support](#support)

## Features

The settings window has seven tabs (⌘ with the keys 1 to 7 of the top row, on any keyboard
layout): General, Stay Awake, Rules, Safety, Diagnostics, App and About.

### Lid and hibernation (General)

- What happens when you close the lid: sleep, or do what macOS does.
- The hibernation delay: immediately, after 5 minutes to 4 hours, or never.
- Different settings on battery: sleep or not, and another delay.
- The menu bar icon.

While the Mac sleeps with hibernation planned, Sleep Steward pauses audio and video and resumes them
on wake, so the short wake before hibernation stays silent.

### Stay Awake

The menu bar menu has **Stay Awake**: keep the Mac awake until you turn it off, for 5 minutes to
8 hours, or until a time of day.

- It does not sleep when idle; with the lid closed it stays awake within the Safety guards. Any
  sleep ends it, and with the lid closed the Mac goes to sleep at the end.
- Five minutes before a session longer than 10 minutes ends, a notification offers **+30 min**
  (also **Add 30 Minutes** in the menu).
- The screens sleep as usual (default) or stay on (Stay Awake tab).

Whatever keeps the Mac awake with the lid closed (session, agents, apps, rule), the built-in
screen is switched off (zero brightness; macOS would leave it lit) and comes back to its level
when you open the lid. This uses a private macOS function, so it exists only in this edition.

The menu also has **Sleep Now** and **Hibernate Now**, also from any app with ⌃⌘S and ⇧⌃⌘S (App
tab: Keyboard shortcuts, on by default).

### AI agents

Sleep Steward keeps the Mac awake, even with the lid closed, while an AI coding agent works. Turn on
**Stay awake while AI agents work** in the Stay Awake tab or the first-run assistant: Sleep Steward adds
a hook to the settings of each supported agent it finds, and of any agent installed later. Your
other hooks are kept, and a backup of each existing file is written next to it
(`.sleepsteward-backup`). Turning the switch off, or uninstalling Sleep Steward, removes the hook and
that backup. The same switch watches AI apps that have no hook (Aider, Ollama, LM Studio,
OpenCode, Amp and others) when they are installed.

| Agent | File changed |
|---|---|
| Claude Code, including the Code sessions of the Claude desktop app | `~/.claude/settings.json` |
| Codex | `~/.codex/hooks.json` |
| Gemini CLI | `~/.gemini/settings.json` |
| Antigravity (command line and app) | `~/.gemini/config/hooks.json` |
| Cursor | `~/.cursor/hooks.json` |
| GitHub Copilot CLI | `~/.copilot/hooks/sleepsteward.json` (a file of Sleep Steward's own) |
| Mistral Vibe (3.1.3 or later) | `~/.vibe/hooks.toml` (a block between two Sleep Steward comments) |
| Kiro CLI (3.0 or later, V3 engine) | `~/.kiro/hooks/sleepsteward.json` (a file of Sleep Steward's own) |

Aider has no hook for the start of a task: add it under *Stay awake while these apps work*. OpenCode
is not supported yet.

Codex runs a new or changed hook only once you trust it: in the ChatGPT app, open
*Settings > Hooks* and trust the Sleep Steward hooks; on the command line, type `/hooks`. Until then,
Sleep Steward does not hear from Codex: its row in the Stay Awake tab shows a warning sign that says so,
until a first Codex task is reported.

Mistral Vibe and Kiro CLI say nothing when a task is interrupted (Esc): Sleep Steward then lets go after
30 minutes without any sign of work. Kiro's V2 engine, which headless runs (`--no-interactive`) use
by default, is not supported.

How it works:

- The agent runs the hook when a task starts and ends; the hook passes the event to Sleep Steward's
  background service.
- While a task runs, the service sets `pmset disablesleep 1`, the only setting that also stops the
  lid-close sleep of a Mac without external display, and sets it back to `0` as soon as no task
  runs.
- Every 15 seconds, only while a task runs, it checks that the agent process still exists and is
  still busy: its transcript is written, or the processes it started use the CPU (a long build).
  A task counts as finished 90 seconds after the agent's turn ends, or after 30 minutes without
  any sign of work. The Cursor and Antigravity apps are always busy: for them, only the hooks and
  the transcript count.
- With the lid closed, the Safety guards apply: by default the Mac only stays awake for agents on
  power adapter, and sleeps when it gets hot. On battery (guard turned off), it sleeps below 20 %.
  With the lid open, agents keep it from sleeping when idle, on battery too.

The hooks follow the formats each agent documents (read on 2026-12-01). Cursor became Grok Build
on 2026-11-30: by its documentation the app still reads `~/.cursor/hooks.json`; its new `grok`
terminal app is not supported. Whether the Cursor command line tool (`cursor-agent`) runs the same
hooks as the app is not documented.

### Apps that work

Choose apps or commands in the Stay Awake tab (the list is empty at first): ready-made entries for
those found on this Mac among about fifty apps and commands known for their long jobs (HandBrake,
Final Cut Pro, Lightroom, Logic Pro, Carbon Copy Cloner, ffmpeg, Xcode builds...), any other app,
or a command by the name of its program (`wget`) or of its Python or Node.js script.

- An app works while it, or a process it started, keeps the Mac from sleeping on its own (a power
  assertion) or uses more than 5 % of a processor core. Sleep Steward checks every 15 seconds while the
  list is not empty.
- The Mac then stays awake: with the lid open in any case, with the lid closed within the Safety
  guards. It goes to sleep 90 seconds after the work ends.
- An app that blocks sleep all the time keeps the Mac awake as long as it runs: the list shows
  "Working now", and you can remove it.

### Rules

"When these conditions are true, do this when the lid closes":

- Conditions: power adapter or battery, external screen plugged in or not, time of day and days of
  the week.
- Action: sleep (with its own hibernation delay), stay awake, or do what macOS does.
- The first matching rule applies; the Safety guards and the low battery hibernation come first,
  except under a rule that does what macOS does. Without a matching rule, the General tab applies.

Conditions are checked when the lid closes. While the Mac stays awake with the lid closed,
unplugging the screen or the power adapter, or the end of a time window, puts it to sleep (screen
and power changes after 5 seconds, time windows at the start of the minute). A rule never wakes a
sleeping Mac.

A **stay awake** rule costs nothing with both an external screen and the power adapter: macOS then
stays awake by itself. In any other case Sleep Steward has to block sleep (`pmset disablesleep`) as
long as the rule applies, even with the lid open: the Mac does not sleep when idle and Apple menu
> Sleep does nothing. **Sleep Now** in the Sleep Steward menu works.

### Safety

Guards that end staying awake with the lid closed:

- heat;
- power adapter unplugged (off by default; on in ClamStop Lite);
- longest time (no limit by default);
- battery below a level (20 % by default, can be disabled; it also ends Stay Awake from the menu
  with the lid open).

With the lid open, AI agents and watched apps keep the Mac awake whatever these guards say.

Also in this tab:

- Hibernate at once on battery below a level, when the lid closes or while the Mac stays awake
  with the lid closed.
- Lock the screen when the Mac sleeps (off by default).
- Lock the screen when the lid closes (off by default): while Sleep Steward keeps the Mac awake with
  the lid closed, the screen locks, unless an external screen is plugged in.

If the app stops responding while Sleep Steward keeps the Mac awake, the background service lets go
after 30 seconds, and puts a Mac with its lid closed to sleep unless macOS would keep it awake on
its own (external screen and power adapter).

### Diagnostics

- **Sleep journal** (**Show…**): day by day and newest first, when the lid closed and opened, when
  the Mac went to sleep, hibernated and woke (lid, keyboard, trackpad, power adapter...), and when
  it stayed awake with the lid closed, why, and why it stopped. Each line shows the battery level;
  the line that ends a sleep also shows how long it lasted, the battery used and whether the Mac
  hibernated. Brief wakes with the screen off are not listed. The journal covers the last 30 days
  and stays on this Mac.
- **Heat**: a journal line also says when the Mac was warm, hot or very hot, and changes of level
  are listed while it stays awake with the lid closed. macOS gives apps levels, not degrees; a hot
  Mac is normal under a large load, and only a very hot one is put to sleep.
- **Sleep report** (off by default): when the Mac wakes after a sleep of 4 hours or more, a
  notification says how long it lasted, the battery used and whether it hibernated. A click opens
  the journal.
- **What keeps my Mac awake?** (**Show…**): what stops the Mac, or its screen, from sleeping on its
  own, and since when: Sleep Steward's reasons (Stay Awake, AI agents, watched apps, rule), one line per
  app with its helpers, and macOS's own services folded away. Closing the lid still follows the
  Sleep Steward settings.
- **Health check**: what could stop Sleep Steward from working: where the app is, the background
  service, a leftover macOS sleep setting or wake-up, notifications, AI agent hooks, opening at
  login and the menu bar icon. A check that fails says what to do.

To report a problem:

- **Report on GitHub…** copies the diagnostics and opens a new
  [issue](https://github.com/ChanOJ/SleepSteward/issues) to paste them into. It needs a GitHub
  account, and issues are public.
- **Report by Email…** prepares an e-mail, with the diagnostics attached when Apple Mail is the
  default mail app, written in the message with another mail app (also copied, in case that app
  cuts it), and copied to paste with webmail opened by a browser.
- **Copy Diagnostics** only copies them.

The diagnostics are plain text: versions, the Mac model, the checks, the settings (with the names
of watched apps and commands), the apps keeping the Mac awake, the last 50 journal events and
Sleep Steward's log of the last hour (readable by administrator accounts only). The home folder is
written `~`. Sleep Steward sends nothing by itself: you read the report and send it.

### App and notifications

- App tab: opening at login, the language, the keyboard shortcuts, updates and Uninstall. About tab: version, links and credits.
- Sleep Steward works only while the app runs. Once you quit it (it asks first while Stay Awake is on),
  your Mac sleeps as macOS decides, as if Sleep Steward were not installed, until you open it again.
- Notifications: when a Stay Awake session ends on its own, when a Safety guard puts the Mac to
  sleep (shown when it wakes), and when the background service needs your approval. Turn them off
  in System Settings > Notifications.

## Command line

The app's binary, inside the installed app, has commands for scripts and for the AI agents' hooks.
They exist in this edition only.

```bash
/Applications/SleepSteward.app/Contents/MacOS/SleepSteward --get keep-awake-for-agents
```

- `--get enabled` or `--get keep-awake-for-agents`: prints `true` or `false`, read from the
  background service (no administrator rights, changes nothing). Exits 1 with a message when the
  service does not answer, 2 for an unknown setting.
- `--agent-hook <agent> [event]`: the command Sleep Steward writes into each agent's hook settings.
  It passes the event to the background service and always exits 0, so that it never blocks the
  agent.
- `--suspend-agent-hooks`: takes Sleep Steward's hooks out of every agent's settings; the app puts
  them back at its next launch. The Homebrew cask runs it before it removes or replaces the app.
- `--reinstall-service` (with `open /Applications/SleepSteward.app --args`): registers the
  background service again ([Updating an unsigned build](building.md#updating-an-unsigned-build)).

The background service has one command of its own, run with `sudo`:

```bash
sudo /Applications/SleepSteward.app/Contents/MacOS/SleepStewardDaemon --restore-defaults
```

It puts back the hibernation mode Sleep Steward changed, cancels the wakes it scheduled and deletes
the service's files ([Uninstall](#uninstall)).

## Uninstall

1. Open the Sleep Steward settings (menu bar icon > **Settings…**, or open the app again from the
   Applications folder).
2. Click **Uninstall…**, then **Uninstall**. Sleep Steward restores the default sleep
   settings, deletes the files of its background service, removes that service and the login
   item, then quits.
3. Sleep Steward moves itself to the Trash (macOS may ask for your password or Touch ID). If the
   Finder shows it instead, move it from the Applications folder to the Trash.
4. Optional: delete the app preferences that remain. An error saying the domain does not exist
   means there is nothing left.

   ```bash
   defaults delete io.github.chanoj.sleepsteward
   ```

Installed with Homebrew: after step 2, run this instead of steps 3 and 4.

```bash
brew uninstall --zap --cask sleep-steward
```

If the background service was not responding during step 2, run this before step 3. It puts back the
hibernation mode Sleep Steward changed, cancels the wakes scheduled by Sleep Steward and deletes the files of
the service (the command also helps whenever the sleep settings look wrong):

```bash
sudo /Applications/SleepSteward.app/Contents/MacOS/SleepStewardDaemon --restore-defaults
```

### If the app was deleted first

1. Stop the background service. An error saying it cannot be found means it is already gone.

   ```bash
   sudo launchctl bootout system/io.github.chanoj.sleepsteward.daemon
   ```

2. Only if `pmset -g` shows `hibernatemode 25` and you did not choose it, restore a MacBook's
   default:

   ```bash
   sudo pmset -a hibernatemode 3
   ```

3. If AI agents were kept awake, make sure sleep is not left disabled: if `pmset -g` lists
   `SleepDisabled 1`, run:

   ```bash
   sudo pmset -a disablesleep 0
   ```

   Then remove the Sleep Steward entries (commands containing `Sleep Steward` and `--agent-hook`) from the
   files listed in [AI agents](#ai-agents) (in Vibe's file, the whole block between the two Sleep Steward
   comments), and delete the `.sleepsteward-backup` files next to them.

4. Delete the files of the background service:

   ```bash
   sudo rm -rf "/Library/Application Support/SleepSteward"
   ```

5. Check that no wake scheduled by Sleep Steward remains in the list (a leftover one only wakes the
   Mac once):

   ```bash
   pmset -g sched
   ```

6. If Sleep Steward is still listed in **Login Items & Extensions**, turn it off there.

## Support

Sleep Steward is free, with every feature, and stays free. If it is useful to you, you can
[buy its developer a coffee](https://buy.stripe.com/9B600j1BrbSu2p9bCL6J200) (also **Donate…** in
the app's menu).

- A donation is a gift: it unlocks no feature and gives no priority support, listing or other
  benefit in return.
- Even though the app was built with the help of an AI model, its developer spent more than 85
  hours on it: in 2026, AI is not magic yet!
- Donations go to MACH 73, the company of Sleep Steward's developer, and help pay for the Apple
  developer and AI accounts, and thank them for the time spent on the app.
- No tax receipt is issued: donations are not tax-deductible.
- Payments are handled by Stripe, under its own terms. To ask for a refund, use the contact
  details on your Stripe receipt.
