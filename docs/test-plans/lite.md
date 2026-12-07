# UI test plan: ClamStop Lite (Mac App Store edition)

How to run and report: [README.md](README.md). Capture:

```bash
scripts/ui-test.sh lite tmp/ui-test/lite
```

Each section names its shot. The image is `<folder>/<lang>/<shot>-<appearance>.png`; one shot
alone is captured with:

```bash
scripts/screenshots.sh --app "dist/appstore/ClamStop Lite.app" --all tmp/ui-test/lite --lang en --appearance light --shots general
```

The flags under each shot are what `scripts/screenshots.sh` passes to the app (with
`--appearance` and `--snapshot <png>`). Check IDs start with `L-`.

What Lite is: a sandboxed app with no background service. Closing the lid puts the Mac to sleep;
there is no hibernation, no AI agents, no watched apps, no battery floor, no donation, no
software update (the App Store updates it) and no uninstall. With the lid closed, macOS keeps the
Mac awake only with the power adapter and an external screen plugged in; the app must say so
wherever it offers to stay awake.

## Global checks (every image, every language)

- **L-G-1** Wherever the app's name shows (window titles, texts, menu bar icon name, health
  check, help), it is "ClamStop Lite", never "Sleep Steward" alone. Exception: the clamshut credit is
  absent anyway; "© 2026 ChanOJ · MIT License" stays.
- **L-G-2** No text cut short: no label, value, button or note ending in "…" where the English
  text has none, no text clipped at a window or card edge. Buttons that open a dialog end in "…"
  by design ("Add Rule…", "Report by Email…").
- **L-G-3** Nothing overlaps: texts, switches, pop-up buttons and icons each keep their own space.
- **L-G-4** In de, es, fr, ja and zh-Hans every interface text is translated. English stays only
  in names: ClamStop Lite, ChanOJ, Music, Safari, Time Machine, Handoff, caffeinate, macOS, MacBook,
  MIT License, the "©" line, and the sample sleep reasons ("Playing audio", "Video playing",
  "caffeinate command-line tool").
- **L-G-5** Dark images (English): every text readable on its background, no white card left on a
  dark window, links and accents visible.
- **L-G-6** MUST NOT anywhere: hibernation or "Hibernate" (including "Hibernate Now" and
  "hibernated" in journal details), AI agents or hooks, watched apps ("Stay awake while these apps
  work", "Add App…"), battery floor ("Sleep when the battery falls below", "Battery too low"),
  "Buy me a coffee" or donation text, "Source code", "Vote for features", "Report on GitHub…",
  "Check for Updates…" or an Updates section, "Uninstall", "Background service".

## General tab

### L-GEN: `general` (on battery)

Flags: `--preview-settings --on-battery --tab general`

- **L-GEN-1** MUST: title "ClamStop Lite Settings"; seven tabs: General, Stay Awake, Rules, Safety,
  Diagnostics, App, About.
- **L-GEN-2** MUST: summary says that on battery the lid puts the Mac to sleep even with a screen,
  then the lid-closed limit: Stay Awake and rules keep it awake with the lid closed only with the
  power adapter and an external screen plugged in.
- **L-GEN-3** MUST: "When I close the lid" with a pop-up button and an ⓘ button, no "Hibernate"
  row below it.
- **L-GEN-4** MUST: "On battery": "Different settings on battery" whose note does not mention
  hibernation ("Choose another lid action when unplugged."), "On battery, when I close the lid";
  no "Hibernate on battery".
- **L-GEN-5** MUST: "Menu bar" section with "Menu bar icon" showing "ClamStop Lite".

### L-GENA: `general-adapter` (on power adapter, external screen)

Flags: `--preview-settings --tab general`

- **L-GENA-1** MUST: summary says a rule applies now and the Mac stays awake, followed by the
  lid-closed limit sentence.

### L-LID: `lid-help` (ⓘ popover next to "When I close the lid")

Flags: `--preview-settings --tab general --show-help`

- **L-LID-1** MUST: window title "ClamStop Lite"; heading "Why ClamStop Lite?"; two paragraphs:
  clamshell mode with no option in System Settings, and ClamStop Lite can put the Mac to sleep.
- **L-LID-2** MUST NOT: the hibernation paragraph; a mention of a macOS version.

## Stay Awake tab

### L-SES: `sessions`

Flags: `--preview-settings --tab sessions`

- **L-SES-1** MUST: "Screens while staying awake" with "Let them sleep".
- **L-SES-2** MUST: footnote with the lid-closed limit: the Mac can stay awake with the lid closed
  only with the power adapter and an external screen plugged in.
- **L-SES-3** MUST NOT: "Stay awake while AI agents work", "AI agent hooks", "Claude Code",
  "Stay awake while these apps work", HandBrake, ffmpeg.

### L-UNT: `until` (menu > Stay Awake > Until…)

Flags: `--preview-settings --until`

- **L-UNT-1** MUST: title "Stay Awake"; "Keep your Mac awake until:"; a time field with stepper;
  "Now" link; "Today" or "Tomorrow"; "Cancel" and "Stay Awake" (default) buttons.

## Rules tab

### L-RUL: `rules`

Flags: `--preview-settings --tab rules`

- **L-RUL-1** MUST: intro card; "Rules" with "Add Rule…"; rule 1 "With an external screen · On
  power adapter", "Stay awake", "Applies now"; rule 2 "Every day 11:00 PM–7:00 AM" (local time
  format in other languages) with "Sleep" alone (no "hibernate"); footnote on the General tab.

### L-RED: `rule-editor` (new rule; the preview asks for "Stay awake" on battery, 22:00 to 07:00)

Flags: `--preview-settings --tab rules --edit-rule`

- **L-RED-1** MUST: window title "ClamStop Lite"; "New Rule"; Time "Between two times", From, To,
  the seven day buttons; "Then": "When I close the lid" set to "Stay awake".
- **L-RED-2** MUST: Power shows "Power adapter" and External screen shows "Plugged in", both
  greyed out (locked) because the action is "Stay awake".
- **L-RED-3** MUST: a note with the lid-closed limit (the Mac stays awake with the lid closed only
  with the power adapter and an external screen plugged in).
- **L-RED-4** MUST NOT: Power "Battery" or External screen "Does not matter"; a "Hibernate" picker;
  the full edition's notes ("Do not put it in a bag", "Use Sleep Now in the Sleep Steward menu").
- **L-RED-5** MUST: "Cancel" and "Save" (default) buttons.

## Safety tab

### L-SAF: `safety`

Flags: `--preview-settings --tab safety`

- **L-SAF-1** MUST: "These settings apply when the lid is closed"; "Sleep when the Mac gets hot"
  (Recommended, on); "Longest time to stay awake" ("No limit").
- **L-SAF-2** MUST NOT: "Sleep when the power adapter is unplugged", "Sleep when the battery falls
  below", "Hibernate when the battery is low", the "Screen lock" section.

## Diagnostics tab

### L-DIA: `diagnostics`

Flags: `--preview-settings --tab diagnostics`

- **L-DIA-1** MUST: "Health check" ("What could stop ClamStop Lite from working on this Mac.") with
  "Check Again"; rows "No leftover setting blocks sleep", "Notifications allowed", "ClamStop Lite
  opens at login", "Menu bar icon shown".
- **L-DIA-2** MUST NOT: "Applications folder", "Background service running", "Hibernation mode",
  "No leftover wake-up", "AI agents without … hook", "Install Hooks…".
- **L-DIA-3** MUST: "What keeps my Mac awake?" and "Sleep journal" (note without hibernation), each
  with "Show…"; "Sleep report".
- **L-DIA-4** MUST: "Report a problem" (note names ClamStop Lite, no watched apps), "Report by
  Email…" and "Copy Diagnostics"; MUST NOT: "Report on GitHub…", the GitHub account note.
- **L-DIA-5** MUST: "Reset settings" with "Reset…".

### L-JRN: `journal` (Diagnostics > Sleep journal > Show…)

Flags: `--preview-settings --journal`

- **L-JRN-1** MUST: title "Sleep Journal"; columns Time, Activity, Battery; "Today" and
  "Yesterday"; footer "Kept for 30 days, on this Mac only."
- **L-JRN-2** MUST NOT: "Hibernated", "hibernated" in details, "AI agents working", "Battery too
  low".
- **L-JRN-3** MUST: an entry "Could not stay awake with the lid closed" with "Needs an external
  screen and the power adapter" (what Lite writes when a closed Mac is put to sleep by macOS).
- **L-JRN-4** MUST: "Sleep Steward opened", "Power adapter plugged in", "Session locked", "Session
  unlocked", "Screens turned off", "Screens turned on", "Sleep Now requested in Sleep Steward"; MUST NOT: "Mac started up", "Disk …",
  "Sleep prevented", "resumed from disk".
- **L-JRN-5** MUST: ⚠️ before "Could not stay awake with the lid closed"; no sign on the other
  entries.

### L-AWK: `awake` (Diagnostics > What keeps my Mac awake? > Show…)

Flags: `--preview-settings --awake`

- **L-AWK-1** MUST: title "What Keeps My Mac Awake?"; intro naming "your ClamStop Lite settings";
  section "ClamStop Lite" with "Stay Awake from the menu"; "Apps" with Music, Safari, caffeinate;
  a collapsed "macOS (2)" row.
- **L-AWK-2** MUST NOT: "AI agents working".

## App tab

### L-APP: `app`

Flags: `--preview-settings --tab app`

- **L-APP-1** MUST: "App": "Open at login" (Recommended), "Language", "Keyboard shortcuts" whose
  note lists Sleep Now only.
- **L-APP-2** MUST NOT: "Hibernate Now", the "Updates" section, "Check for Updates…",
  "Background service running", "Uninstall Sleep Steward…", "Buy me a coffee".

## About tab

### L-ABT: `about`

Flags: `--preview-settings --tab about`

- **L-ABT-1** MUST: app icon; "ClamStop Lite"; "Version x.y.z (n)"; tagline "Fine-tune how your
  MacBook sleeps when you close the lid or plug in an external screen." (no long tasks); links
  "Help" and "Privacy Policy"; "© 2026 ChanOJ · MIT License".
- **L-ABT-2** MUST NOT: "Website", "Source code", "Vote for features", donation text, the
  clamshut credit.

## First-run assistant

### L-WEL: `welcome` (single screen)

Flags: `--preview-settings --welcome 1`

- **L-WEL-1** MUST: title "Welcome to ClamStop Lite"; no "Step 1 of …"; "What should happen when
  you close the lid?"; two choices: "Sleep, even when a screen is plugged in" (selected) and "Do
  what macOS does" ("ClamStop Lite does nothing when you close the lid."); note that ClamStop Lite
  works while it runs, with its icon in the menu bar; "Done".
- **L-WEL-2** MUST NOT: the AI agents choice, a background service approval step, a hibernation
  step.

## Menu bar menu (text)

An open menu cannot be captured without Screen Recording: `menu` and `menu-session` write
`<lang>/menu-light.txt` and `menu-session-light.txt` (`--preview-settings [--preview-session]
--dump-menu <file>`), one item per line: `[header]` lines, `---` separators, submenus indented,
shortcuts in brackets, "(disabled)" when greyed. Read them like the images, in every language.

### L-MNU: `menu`, `menu-session`

- **L-MNU-1** MUST: a bold header then items in this order: Stay Awake (submenu: Until I Turn It
  Off, durations from 5 minutes to 8 hours, Until…), Sleep Now [⌃⌘S], Settings… [⌘,],
  "Quit ClamStop Lite" [⌘Q].
- **L-MNU-2** MUST (`menu-session`): "Turn Off Stay Awake" and "Add 30 Minutes" after Stay Awake;
  the header says until when it stays awake.
- **L-MNU-3** MUST NOT: Hibernate Now, Donate…, Check for Updates… or Update Available…, AI agents
  in the header, the name "Sleep Steward" without "Lite".
- **L-MNU-4** MUST: every item translated (no English left in de, es, fr, ja, zh-Hans), no item
  disabled.

## Manual checklist (not covered by screenshots)

See [manual-lite.md](manual-lite.md).
