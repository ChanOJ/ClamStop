# Sleep Steward

<!-- The lead and the summary of docs/brand.md (sections 3 and 5): change them there first. -->
Fine-tune how your MacBook sleeps when you close the lid, plug in an external screen, or leave
long tasks running.

Keep your Mac awake while there is work to do: from the menu bar, for a set time or until a time
of day, or while AI agents, chosen apps or commands work. With the lid closed, it goes to sleep
once they are done.

With nothing to wait for, closing the lid can put the Mac to sleep, even with an external
display plugged in. Rules can decide otherwise, according to the power adapter, the screen and
the time.

After the delay you choose, a sleeping Mac can hibernate and stop drawing power, which spares
the battery. With the lid closed, safety guards watch the heat, the power adapter and the
battery.

Requires macOS 14 Sonoma or later (Apple silicon or Intel). Free, with every feature.

Website: <https://chanoj.github.io/SleepSteward/>.

<!-- The screenshots of the website, refreshed by scripts/screenshots.sh. -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/img/settings-en-dark.png">
  <img src="site/img/settings-en-light.png" width="480"
       alt="Sleep Steward settings, General tab: the Mac sleeps when the lid closes, even with a screen plugged in, then hibernates after a delay set for power adapter and for battery">
</picture>

- [Install](#install) · [Features](#features) · [Uninstall](#uninstall) ·
  [Build from source](#build-from-source) · [Vote for features](#vote-for-features) ·
  [Support](#support) · [License](#license)

## Install

With [Homebrew](https://brew.sh), from the [Sleep Steward tap](https://github.com/ChanOJ/homebrew-tap):

```bash
brew install --cask chanoj/tap/sleep-steward
```

Then continue from step 4. Or install by hand:

1. Download `SleepSteward-<version>.dmg` from the
   [latest release](https://github.com/ChanOJ/SleepSteward/releases/latest).
2. Optional: download the `.sha256` file next to it and check the download:

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. Open the DMG and drag **Sleep Steward** onto **Applications**. Eject the DMG.
4. Open Sleep Steward from the Applications folder. Releases are signed and notarized, so macOS opens
   them normally; for a build of your own, see [Opening an unsigned build](#opening-an-unsigned-build).
5. [Allow the background service](#allow-the-background-service).
6. Turn on **Open at login** (App tab): Sleep Steward works only while the app runs.

### Allow the background service

Putting the Mac into hibernation needs administrator rights, so Sleep Steward installs a small
background service, which macOS asks you to approve.

1. At first launch, Sleep Steward registers the service. The settings window shows
   "Waiting for approval in System Settings".
2. Click **Open System Settings…**, or open **System Settings > General > Login Items &
   Extensions** (**Login Items** on macOS 14).
3. Under **Background App Activity** (**Allow in the Background** on older macOS versions),
   turn the **Sleep Steward** switch on, so that it turns blue, and authenticate as an administrator:

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="docs/images/allow-background-service-dark.png">
     <img src="docs/images/allow-background-service-light.png" width="444"
          alt="The Sleep Steward switch to turn on in System Settings">
   </picture>

4. macOS may quit Sleep Steward at that moment: open it again from the Applications folder.
   The status then shows "On" within a few seconds.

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
(`.sleep-steward-backup`). Turning the switch off, or uninstalling Sleep Steward, removes the hook and
that backup. The same switch watches AI apps that have no hook (Aider, Ollama, LM Studio,
OpenCode, Amp and others) when they are installed.

| Agent | File changed |
|---|---|
| Claude Code, including the Code sessions of the Claude desktop app | `~/.claude/settings.json` |
| Codex | `~/.codex/hooks.json` |
| Gemini CLI | `~/.gemini/settings.json` |
| Antigravity (command line and app) | `~/.gemini/config/hooks.json` |
| Cursor | `~/.cursor/hooks.json` |
| GitHub Copilot CLI | `~/.copilot/hooks/sleep-steward.json` (a file of Sleep Steward's own) |
| Mistral Vibe (3.1.3 or later) | `~/.vibe/hooks.toml` (a block between two Sleep Steward comments) |
| Kiro CLI (3.0 or later, V3 engine) | `~/.kiro/hooks/sleep-steward.json` (a file of Sleep Steward's own) |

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
- power adapter unplugged (on by default);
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
   comments), and delete the `.sleep-steward-backup` files next to them.

4. Delete the files of the background service:

   ```bash
   sudo rm -rf "/Library/Application Support/Sleep Steward"
   ```

5. Check that no wake scheduled by Sleep Steward remains in the list (a leftover one only wakes the
   Mac once):

   ```bash
   pmset -g sched
   ```

6. If Sleep Steward is still listed in **Login Items & Extensions**, turn it off there.

## Build from source

Requirements: macOS 14 or later, with Xcode 16 or later, or with the Command Line Tools alone
if they ship Swift 6.4 or later (earlier ones cannot build the universal app):

```bash
xcode-select --install
```

Build the universal app into `dist/SleepSteward.app`, signed ad-hoc:

```bash
scripts/build-app.sh
```

Check the bundle:

```bash
scripts/verify-app.sh
```

Package it into a DMG in `dist/`:

```bash
scripts/make-dmg.sh
```

Run the tests (also works with only the Command Line Tools installed):

```bash
scripts/test.sh
```

- The version comes from the latest `v*` tag; set `VERSION=1.2.3` to choose another one.
- The app icon is drawn by `swift scripts/make-icon.swift`, which writes `Resources/AppIcon.icns`.
- The DMG opens as an install window laid out by [dmgbuild](https://github.com/dmgbuild/dmgbuild)
  (exact versions and hashes in `scripts/dmg-requirements.txt`, installed by `make-dmg.sh` in a
  virtual environment under `tmp/`; needs Python 3.10 or later). Its layout is in
  `scripts/dmg-settings.py`; its background is drawn by `swift scripts/make-dmg-background.swift`,
  which writes `Resources/DMG/background.png` and `background@2x.png` (committed).

To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md). How the code is organized:
[docs/architecture.md](docs/architecture.md). Tests and CI:
[docs/testing.md](docs/testing.md). Releases are signed, notarized and published by pushing a `v*`
tag ([docs/signing.md](docs/signing.md)), and installed copies update through Sparkle
([docs/updates.md](docs/updates.md)).

### Opening an unsigned build

Builds that are not signed with a Developer ID (your own builds, those of a fork) are blocked by
Gatekeeper at first launch. Only bypass this for a DMG downloaded from this repository, or for a
build of your own.

On macOS 15 Sequoia or later:

1. Open Sleep Steward once. In the warning, click **Done** (not "Move to Trash").
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to the message about Sleep Steward, click **Open Anyway**, then authenticate.
4. Confirm with **Open Anyway** in the last dialog.

On macOS 14 Sonoma, Control-click the app in Finder, choose **Open**, then **Open** again.

Alternative, in Terminal: remove the quarantine attribute, then open the app as usual.

```bash
xattr -dr com.apple.quarantine /Applications/SleepSteward.app
```

### Updating an unsigned build

At registration, macOS records the exact code signature of the background service. Every
unsigned (ad-hoc) build has a different one, so after replacing SleepSteward.app macOS refuses to
start the new service, and turning the switch off and on again does not help. Register the
service again instead:

1. Quit Sleep Steward (menu bar icon > **Quit Sleep Steward**) and quit System Settings.
2. Replace `/Applications/SleepSteward.app` with the new version.
3. Open Sleep Steward and register the service again: in **General**, click **Reinstall Background
   Service**, or start it from Terminal with:

   ```bash
   open /Applications/SleepSteward.app --args --reinstall-service
   ```

   The old registration is removed and the Sleep Steward switch in System Settings is now off.
4. Open **System Settings > General > Login Items & Extensions** and turn the **Sleep Steward** switch
   on **once**. Do not turn it off and on again: that brings the old registration back.
   If the switch already looks on, System Settings shows an old state: quit it and open it again.
5. If Sleep Steward does not quit and still shows "Waiting for approval" after 15 seconds, quit it and
   open it again.
6. **General** shows "Background service running".

To check the service from Terminal (`state = running`; `last exit code = 78: EX_CONFIG` means
macOS refused the new build, start again at step 1):

```bash
launchctl print system/io.github.chanoj.sleepsteward.daemon | grep -E "state|last exit"
```

Builds signed with a Developer ID keep the same signature from one version to the next and do
not need any of this. Replacing an unsigned build with a signed one changes the signature: follow
these steps once, even if the service seems to run (until the next restart it is still the old
one). "Not responding" can show for up to a minute before the service starts.

## Vote for features

Help choose what comes next: upvote the features you would use in
[Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop)
with the arrow next to each one (a GitHub account is needed). Something missing? Start a new idea
there. Problems and bugs go to [Issues](https://github.com/ChanOJ/SleepSteward/issues); security
issues to a private report ([SECURITY.md](SECURITY.md)). The app links to the same page:
**About > Vote for features**.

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

## License

MIT, see [LICENSE](LICENSE).

The AI agent keep-awake feature adapts ideas and rules from
[clamshut](https://github.com/IshaanChamoli/clamshut) by Ishaan Chamoli (MIT), and updates use
[Sparkle](https://sparkle-project.org) (MIT): see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
