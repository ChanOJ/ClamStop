# UI test plan: Sleep Steward (Developer ID edition)

How to run and report: [README.md](README.md). Capture:

```bash
scripts/ui-test.sh full tmp/ui-test/full
```

Each section names its shot. The image is `<folder>/<lang>/<shot>-<appearance>.png`; one shot
alone is captured with:

```bash
scripts/screenshots.sh --app dist/SleepSteward.app --all tmp/ui-test/full --lang en --appearance light --shots general
```

The flags under each shot are what `scripts/screenshots.sh` passes to the app (with
`--appearance` and `--snapshot <png>`). Check IDs start with `F-`.

## Global checks (every image, every language)

- **F-G-1** Window titles and texts name the app "Sleep Steward", never "ClamStop Lite".
- **F-G-2** No text cut short: no label, value, button or note ending in "…" where the English
  text has none, no text clipped at a window or card edge. Buttons that open a dialog end in "…"
  by design ("Add Rule…", "Add App…").
- **F-G-3** Nothing overlaps: texts, switches, pop-up buttons and icons each keep their own space.
- **F-G-4** In de, es, fr, ja and zh-Hans every interface text is translated. English stays only
  in names: Sleep Steward, ChanOJ, the agents (Claude Code, Codex, Gemini CLI, Antigravity, Cursor,
  GitHub Copilot CLI, Mistral Vibe, Kiro CLI), Aider, ChatGPT, HandBrake, ffmpeg, Music, Safari,
  Time Machine, Handoff, caffeinate, GitHub, macOS, MacBook, MIT License, clamshut and its author,
  the "©" line, "Settings > Hooks" and "/hooks" (Codex help), and the sample sleep reasons
  ("Playing audio", "Video playing", "caffeinate command-line tool").
- **F-G-5** Dark images (English): every text readable on its background, no white card left on a
  dark window, links and accents visible.

## General tab

### F-GEN: `general` (on battery)

Flags: `--preview-settings --on-battery --tab general`

- **F-GEN-1** MUST: title "Sleep Steward Settings"; on a portable, seven tabs: General, Stay Awake, Rules, Safety,
  Diagnostics, App, About.
- **F-GEN-2** MUST: summary card says that on battery the lid puts the Mac to sleep even with a
  screen, that it hibernates after 15 minutes asleep, and that it stays awake while AI agents or
  chosen apps work.
- **F-GEN-3** MUST: "When I close the lid" with a pop-up button and an ⓘ button; "Hibernate on
  power adapter" set to "After 1 hour" with its note on hibernation.
- **F-GEN-4** MUST: "On battery" section: "Different settings on battery" (on; its note mentions
  the hibernation delay), "On battery, when I close the lid", "Hibernate on battery" set to
  "After 15 minutes".
- **F-GEN-5** MUST: "Menu bar" section: "Show in the menu bar" (Recommended), "Menu bar icon"
  showing the icon and "Sleep Steward", "Show the time left of Stay Awake", "Animate the icon while
  staying awake".
- **F-GEN-6** MUST NOT: the Lite sentence "Stay Awake and rules keep it awake with the lid closed
  only with the power adapter and an external screen plugged in".

### F-GENA: `general-adapter` (on power adapter, external screen)

Flags: `--preview-settings --tab general`

- **F-GENA-1** MUST: summary says a rule applies now and the Mac stays awake when the lid closes.
- **F-GENA-2** MUST NOT: the Lite lid-closed limit sentence.

### F-LID: `lid-help` (ⓘ popover next to "When I close the lid")

Flags: `--preview-settings --tab general --show-help`

- **F-LID-1** MUST: window title "Sleep Steward"; heading "Why Sleep Steward?"; three paragraphs: clamshell
  mode with no option in System Settings, Sleep Steward can put the Mac to sleep, and hibernation after
  the chosen delay.
- **F-LID-2** MUST NOT: a mention of a macOS version.

### F-APR: `approval` (service waiting for approval)

Flags: `--preview-approval`

- **F-APR-1** MUST: General tab with the summary "Waiting for approval in System Settings"; the
  lid and hibernation pop-up buttons greyed out.
- **F-APR-2** MUST: in the Diagnostics tab, the window is no taller than the General tab; the
  health check scrolls (tabs are capped at 680 points, less on a small screen).

## Stay Awake tab

### F-SES: `sessions`

Flags: `--preview-settings --tab sessions`

- **F-SES-1** MUST: "Screens while staying awake" with "Let them sleep".
- **F-SES-2** MUST: "Stay awake while AI agents work" with an ⓘ button and a switch (on).
- **F-SES-3** MUST: a "Claude Code" row with its icon and "Working now"; a "Codex" row with an
  orange warning sign after its name and "Idle"; an "Ollama" row ("Idle", no remove button); the
  footnote on the hook. MUST NOT: "AI agent hooks", "Install Hooks…", "Remove Hooks".
- **F-SES-4** MUST: footnote on heat and the Safety tab.
- **F-SES-5** MUST: "Stay awake while these apps work" with "Add App…"; rows "HandBrake"
  ("Working now", remove button) and "ffmpeg" ("Not running", remove button), not Ollama; footnote
  on when an app works.
- **F-SES-6** MUST NOT: the Lite footnote "your Mac can stay awake only with the power adapter and
  an external screen plugged in".

### F-AGT: `agent-help` (ⓘ next to "Stay awake while AI agents work")

Flags: `--preview-settings --tab sessions --show-help agent`

- **F-AGT-1** MUST: heading "About AI agents"; supported agents listed (Claude Code, Codex, Gemini
  CLI, Antigravity, Cursor, GitHub Copilot CLI, Mistral Vibe,
  Kiro CLI); the hook paragraph; the note on Aider, Ollama and LM Studio; the two privacy
  paragraphs (technical details only, messages never read); Safety guards paragraph; clamshut credit and the link "github.com/IshaanChamoli/clamshut".

### F-CDX: `codex-help` (warning sign on the Codex row)

Flags: `--preview-settings --tab sessions --show-help codex`

- **F-CDX-1** MUST: heading "About the Codex hook"; "Sleep Steward has not heard from Codex yet. This
  warning goes away at the first Codex task."; the trust note naming "Settings > Hooks" and "/hooks".

### F-HIB: `hibernate-confirm` (Hibernate Now with external disks)

Flags: `--preview-settings --hibernate-confirm` (sample disks)

- **F-HIB-1** MUST: "Hibernate now?" with an ⓘ button; the note that hibernation can cut the power to
  external disks; two rows with an icon: "Photos" in use by Capture One, Finder, HandBrake and
  Photos (warning sign), "Backup" unmounted (check mark) with an orange warning sign before "Encrypted: Sleep Steward unlocks it after the wake with the password saved in your keychain. If macOS asks, enter your login password and click **Always Allow**."; the note to quit the apps or eject.
- **F-HIB-3** Without any disk (add `no-disk` to the flags; no shot): no ⓘ, the explanation is
  written under the title.
- **F-HIB-2** MUST: "Cancel" and a greyed "Hibernate" button without a countdown.

### F-HIP: `hibernate-paused` (Hibernate Now, countdown paused)

Flags: `--preview-settings --hibernate-confirm paused`

- **F-HIP-1** MUST: one row, "Backup" unmounted with its encrypted note; "Cancel" and the default
  "Hibernate (6 ⏸)" button, not cut.

### F-UNT: `until` (menu > Stay Awake > Until…)

Flags: `--preview-settings --until`

- **F-UNT-1** MUST: title "Stay Awake"; "Keep your Mac awake until:"; a time field with stepper;
  "Now" link; "Today" or "Tomorrow"; "Cancel" and "Stay Awake" (default) buttons.

## Rules tab

### F-RUL: `rules`

Flags: `--preview-settings --tab rules`

- **F-RUL-1** MUST: intro card on rules; "Rules" with "The first rule that matches applies." and
  "Add Rule…".
- **F-RUL-2** MUST: rule 1 "With an external screen · On power adapter", "Stay awake", "Applies
  now"; rule 2 "Every day 11:00 PM–7:00 AM" (local time format in other languages), "Sleep and
  hibernate immediately". Each row: switch, up and down arrows, "Edit…", delete.
- **F-RUL-3** MUST: footnote "When no rule matches, the settings of the General tab apply."

### F-RED: `rule-editor` (new rule, "Stay awake", on battery, 22:00 to 07:00)

Flags: `--preview-settings --tab rules --edit-rule`

- **F-RED-1** MUST: window title "Sleep Steward"; "New Rule"; "When all of these are true" with Power
  "Battery", External screen "Does not matter", Time "Between two times", From, To, the seven day
  buttons all selected, and the "Ends the next day" note. Power and External screen are enabled
  (not greyed).
- **F-RED-2** MUST: "Then": "When I close the lid" set to "Stay awake"; the note "Your Mac stays
  awake with the lid closed. Do not put it in a bag…"; the orange warning that without both a
  screen and the power adapter the Mac does not sleep by itself and to use Sleep Now in the
  Sleep Steward menu.
- **F-RED-3** MUST: "Cancel" and "Save" (default) buttons.
- **F-RED-4** MUST NOT: the Lite note "your Mac stays awake only with the power adapter and an
  external screen plugged in".

## Safety tab

### F-SAF: `safety`

Flags: `--preview-settings --tab safety`

- **F-SAF-1** MUST: "These settings apply when the lid is closed"; "Sleep when the Mac gets hot"
  (Recommended, on); "Sleep when the power adapter is unplugged"; "Longest time to stay awake"
  ("No limit").
- **F-SAF-2** MUST: "Sleep when the battery falls below" (Recommended, "20%"); "Hibernate when the
  battery is low" with "10%" and a switch (on).
- **F-SAF-3** MUST: "Screen lock" section: "Lock the screen when your Mac sleeps", "Lock the screen
  when the lid closes", each with its note.

## Diagnostics tab

### F-DIA: `diagnostics`

Flags: `--preview-settings --tab diagnostics`

- **F-DIA-0** MUST: on the Diagnostics tab's icon, the sign of the worst row (here the orange
  warning); none on the other tabs' shots (the `approval` shot aside: the service waits there).
- **F-DIA-1** MUST: "Health check" with "Check Again"; green rows "Sleep Steward is in the Applications
  folder", "Background service running", "No leftover setting blocks sleep", "Hibernation mode as
  expected", "No leftover wake-up", "Notifications allowed", "Sleep Steward opens at login", "Menu bar
  icon shown"; an orange row "AI agents without Sleep Steward's hook" naming Cursor, with "Install
  Hooks…".
- **F-DIA-1c** MUST (`--preview-settings --tab diagnostics --preview-approval --old-copy-in-trash`,
  by hand): under the red row "Waiting for approval in System Settings", "1. Remove the old copy"
  (the note asking for Control-click or right-click and Delete Immediately, "Show in Trash"), then "2. Turn on Sleep Steward" (the System
  Settings sentence, the picture, "Open System Settings…", "Reinstall Background Service" and the
  "Already turned on?" footnote); no detail or button on the row itself. Without
  `--old-copy-in-trash`: the same without step 1 and without numbers.
- **F-DIA-1b** MUST (`--preview-settings --tab diagnostics --former-app`, by hand): a red row
  "ClamStop is still installed" right after the Applications folder row, with "Open ClamStop" and
  the advice to click "Uninstall ClamStop…" in its App tab; the tab's badge turns red.
- **F-DIA-2** MUST: "What keeps my Mac awake?" with "Show…"; "Sleep journal" (note mentions
  hibernation) with "Show…"; "Sleep report" with a switch and no warning sign. With
  `--notifications-denied`, turning it on leaves it off and shows the alert "Notifications are
  turned off" (Open Notification Settings…, Cancel). Once the notifications are allowed after
  "Open Notification Settings…", the report turns on by itself (manual test).
- **F-DIA-3** MUST: "Report a problem" (note mentions watched apps and commands), "GitHub needs an
  account, and its issues are public.", buttons "Report on GitHub…", "Report by Email…", "Copy
  Diagnostics".
- **F-DIA-4** MUST: "Reset settings" with "Reset…".

### F-JRN: `journal` (Diagnostics > Sleep journal > Show…)

Flags: `--preview-settings --journal`

- **F-JRN-1** MUST: title "Sleep Journal"; columns Time, Activity, Battery; groups "Today" and
  "Yesterday"; footer "Kept for 30 days, on this Mac only."
- **F-JRN-2** MUST: entries "Hibernated" (one with the details of a sleep, no "Went to sleep" just after it), a "Woke up" line with "resumed from disk" and "woke
  briefly 1 time" in its details, another with "resumed from memory", "Staying awake with the lid
  closed" with "AI agents working", "Mac hot", "Stopped staying awake" with "Battery too low · Mac
  hot".
- **F-JRN-3** MUST: "Mac started up", "Sleep Steward updated" with "Version …", "Power adapter plugged
  in", "Hibernation cancelled", "Disk mounted" and "Disk removed without being ejected" with
  "Backup", "Sleep prevented" with "Kept awake by Transmission and VLC", "Session locked",
  "Session unlocked", "Screens turned off", "Screens turned on", "External screen connected" with
  "DELL S2719DM", "Sleep Now requested in Sleep Steward" (before "Session locked" when the screen
  locks before sleeping), "Went to sleep" with "Asked by Sleep Steward" and
  with "Lid closed", "Woke up" with "Keyboard, mouse or trackpad". Times have seconds. Every entry
  is visible without scrolling.
- **F-JRN-4** MUST: ⚠️ before "Stopped staying awake", "Mac hot" and "Sleep prevented"; 🛑 before
  "Disk removed without being ejected"; no sign on the other entries.

### F-AWK: `awake` (Diagnostics > What keeps my Mac awake? > Show…)

Flags: `--preview-settings --awake`

- **F-AWK-1** MUST: title "What Keeps My Mac Awake?"; intro naming "your Sleep Steward settings";
  section "Sleep Steward" with "Stay Awake from the menu" and "AI agents working" (Claude Code),
  and the note that Apple menu > Sleep is greyed out while Sleep Steward keeps the Mac awake;
  section "Apps" with Music, Safari, caffeinate and their durations; a collapsed "macOS (2)" row.

## App tab

### F-APP: `app`

Flags: `--preview-settings --tab app`

- **F-APP-1** MUST: "App": "Open at login" (Recommended), "Language" ("System Language"),
  "Keyboard shortcuts" whose note lists Sleep Now and Hibernate Now.
- **F-APP-2** MUST: "Updates": "Automatically check for updates" (Recommended), "Version x.y.z (n)",
  "Check for Updates…", footnote that Sleep Steward checks GitHub once a week.
- **F-APP-2b** MUST: "Suggest an improvement" (like Diagnostics' "Report a problem"): the note on
  votes in GitHub Discussions, "GitHub needs an account, and its discussions are public.",
  "Suggest on GitHub…" (opens the Ideas category, most voted first) and "Suggest by Email…" (a
  new e-mail to the report address, subject "Sleep Steward: an idea"). Full edition only.
- **F-APP-3** MUST: "Uninstall…" with, on its left, the note that it removes everything Sleep
  Steward added (moving the app to the Trash leaves its background service); no service state (it
  is in Diagnostics).
- **F-APP-4** MUST: donation footnote and the "Buy me a coffee" link.

## About tab

### F-ABT: `about`

Flags: `--preview-settings --tab about`

- **F-ABT-1** MUST: app icon; "Sleep Steward"; "Version x.y.z (n)"; tagline ending with "or leave long
  tasks running".
- **F-ABT-2** MUST: links "Website", "Source code", "Vote for features"; donation text with "Buy me
  a coffee"; clamshut credit; "© 2026 ChanOJ · MIT License".
- **F-ABT-3** MUST NOT: "Help" and "Privacy Policy" links (Lite only).

## First-run assistant

### F-WEL1: `welcome-1` (lid choice, AI agents selected)

Flags: `--preview-settings --welcome 1 agents`

- **F-WEL1-1** MUST: title "Welcome to Sleep Steward"; "Step 1 of 2" (the preview's service already
  runs, so the approval step is skipped); "What should happen when you close the lid?".
- **F-WEL1-2** MUST: three choices: "Sleep, even when a screen is plugged in", "Stay awake when a
  screen is plugged in", "Stay awake while AI agents work, then sleep" (selected, with the hook
  note and the orange heat warning); "Continue".

### F-WEL2: `welcome-2` (background service approval)

Flags: `--preview-approval --welcome 2`

- **F-WEL2-1** MUST: "Step 2 of 3"; "Allow Sleep Steward in System Settings"; the two numbered steps;
  the drawn "Background App Activity" row ("Allow in the
  Background" on macOS 15, in step 2 too) with the Sleep Steward icon and a switch circled in orange;
  "Open System Settings" and "Waiting for you to turn it on…"; "Back" and a greyed "Continue".
- **F-WEL2-2** MUST: in other languages the drawn row uses the System Settings wording of that
  language.

### F-WEL3: `welcome-3` (hibernation)

Flags: `--preview-settings --welcome 3`

- **F-WEL3-1** MUST: "Step 3 of 3"; the question on stopping battery use after a while asleep with
  its hibernation explanation; choices "After 1 hour" (selected) and "Never"; note on choosing
  another delay; "Back" and "Done".

## Menu bar menu (text)

An open menu cannot be captured without Screen Recording: `menu`, `menu-session` and `menu-blockers` write
`<lang>/menu-light.txt` and `menu-session-light.txt` (`--preview-settings [--preview-session]
--dump-menu <file>`), one item per line: `[header]` lines, `---` separators, submenus indented,
shortcuts in brackets, "(disabled)" when greyed. Read them like the images, in every language.
The icon itself is drawn by `--export-icons` and checked by eye in the menu bar (manual-full.md).

### F-MNU: `menu`, `menu-session`

- **F-MNU-1** MUST: a bold header (sleep prevented, the working agent, the rule) then items in
  this order: Stay Awake (submenu: Until I Turn It Off, durations from 5 minutes to 8 hours,
  Until…), Sleep Now [⌃⌘S], Hibernate Now [⌃⇧⌘S], Donate…, Settings… [⌘,], Check for Updates…,
  "Quit Sleep Steward" [⌘Q].
- **F-MNU-5** MUST (`menu-blockers`, other apps keep the Mac awake, no agent): header "Sleep
  prevented for 14 min", then "Kept awake by Time Machine backup and caffeinate" (service name
  translated, app name kept).
- **F-MNU-7** MUST (`--export-menu-header`): each grey header line starts with a grey symbol in
  one column, no color: sparkles (AI agents and AI apps), the raised hand (other apps), the Apple
  logo before "> Sleep is greyed out: use Sleep Now", a battery before "Stops using the battery…";
  a cup for a Stay Awake session, an hourglass for an app added by hand, a laptop or a display for
  the lid line, a list for a rule, a warning triangle for "Sleep is disabled".
- **F-MNU-6** MUST (`--preview-approval --dump-menu`): header "Waiting for approval in System
  Settings", then "Open System Settings…" before the other items.
- **F-MNU-2** MUST (`menu-session`): "Turn Off Stay Awake" and "Add 30 Minutes" after Stay Awake;
  the header says until when it stays awake.
- **F-MNU-3** MUST: every item translated (no English left in de, es, fr, ja, zh-Hans), no item
  disabled with the service running.

## Desktop Mac (`--desktop`)

The same windows as on a Mac mini (no lid, no battery): each shot adds `--desktop` to the flags of
the shot without the suffix. The Mac is named "Mac mini" in the texts.

### F-DSK: `general-desktop`, `sessions-desktop`, `diagnostics-desktop`, `about-desktop`, `journal-desktop`, `menu-desktop`

- **F-DSK-1** MUST: five tabs: General, Stay Awake, Diagnostics, App, About (no Rules, no Safety).
- **F-DSK-2** MUST (`general-desktop`): no "When I close the lid" picker and no battery section;
  "Hibernate" (never "on power adapter") without "Immediately", with the note naming the Mac mini; "Lock the screen
  when your Mac sleeps" in General.
- **F-DSK-3** MUST: no text mentions the lid, clamshell mode, a bag, the battery or the Safety tab
  (`sessions-desktop` footnotes and ⓘ, `diagnostics-desktop` sleep report note).
- **F-DSK-4** MUST (`about-desktop`): tagline "Fine-tune how your Mac mini sleeps, hibernates, and
  stays awake while long tasks run."
- **F-DSK-5** MUST (`journal-desktop`): no Battery column; a "Copy" button at the bottom.
- **F-DSK-7** MUST (`general-desktop`, `general`): "Sleep when inactive" with its value ("10
  minutes" in previews) and "Change…" (help: "Open Lock Screen Settings"); first row of the section
  on every Mac; on a desktop its note quotes "Turn display off when inactive".
- **F-DSK-6** MUST (`menu-desktop`): header line "Hibernates after 1 hour asleep", no lid or
  battery line.

### F-WDK: `welcome-1-desktop`, `welcome-3-desktop`

- **F-WDK-1** MUST: "Step 1 of 2"; "Should your Mac mini stay awake while AI agents work?"; two
  choices, the agents one selected; "Continue".
- **F-WDK-2** MUST: "Step 3 of 3" (the preview starts there); "When your Mac mini has been asleep for a while, should it turn
  itself off?" with no battery wording; the note "from 5 minutes to 4 hours"; "Back" and "Done".

## Manual checklist (not covered by screenshots)

See [manual-full.md](manual-full.md).
