# To do

Open work after 2.0.0 (released 2026-12-09; Homebrew cask `sleep-steward` and the mach73.eu card
followed on 2026-12-10). Design notes per feature live in
[docs/architecture.md](docs/architecture.md); ideas open to votes are on GitHub Discussions.

## Next version (2.0.1)

- 2026-12-12: **2.0.1 released** (build 230, after rc.1 to rc.3). Sparkle offered it to rc.3 on
  the MacBook and installed it; the daemon binary was the same as rc.3's (same cdhash), so no
  takeover. Its website job failed (environment `website` allowed `main` only, fixed with a `v*`
  tag rule), then ran: the site shows 2.0.1. Move what is left below to the next version.
- 2026-12-10: scope chosen by the owner: 2.0.1 (fixes since 2.0.0, no new feature), first
  candidate `v2.0.1-rc.1`: the changes merged since 2.0.0, the daemon and hook tests, a README in
  each language of the app (separate branch), notes in `docs/release-notes/2.0.1.md`. Before the
  final tag: the checks of "Tests not run yet" marked "Next candidate", the Mac mini plan and the
  power button wake below. Out of scope: "Later", ClamStop Lite.
- 2026-12-07: ClamStop Lite 1.0.0 (build 81) still "Waiting for Review" since 2026-11-30; case
  with Apple App Review support: 103036158995 (contact form
  <https://developer.apple.com/contact/topic/SC1103/subtopic/select>). Follow up if no answer.
- 2026-12-08: renamed to **Sleep Steward** (code, identifiers, docs, website; #166, #167; SwiftPM
  targets and folders, Sparkle feed, release workflow paths, ClamStop warning in this change). The
  Mac App Store edition keeps the name ClamStop Lite until Apple approves it.
  - Decided 2026-12-08: a separate app, no migration from ClamStop 1.x. Sleep Steward warns while
    ClamStop is installed (`FormerApp`); its feed is `sleepsteward-appcast.xml`, so ClamStop 1.x
    never offers it.
  - Ad-hoc test builds are named `2.0.0-adhoc.N` from the next one (rc.1 and rc.2 were local
    ad-hoc DMGs, never tagged); `rc` is kept for signed tags.
  - 2026-12-09: repository renamed to ChanOJ/SleepSteward (GitHub redirects git, web and release
    downloads); the former site's pages redirect from `ClamStop/` in ChanOJ.github.io (the Lite
    listing links to `ClamStop/help/` and `ClamStop/privacy/`); links updated in the app, the site,
    the docs, the Homebrew tap, mach73.eu and `ci-unstick.sh`.
  - Done 2026-12-10: Search Console (domain property `mach73.eu`: sitemap submitted, indexing
    requested for `/` and `/fr/`) and Bing (same) for `https://sleepsteward.mach73.eu/`. Review
    both on 2026-12-17 (sitemap read, pages indexed; scheduled reminder of that day).
  - Left: `appstore-metadata.swift` once Lite is approved.
    Done 2026-12-10: local folder `~/Code/ClamStop` moved to `~/Code/SleepSteward` (worktrees
    repaired, `install.sh` run, `~/.vibe/local_projects.toml` updated, scheduled tasks' folder,
    prompts and titles updated); `~/Code/ClamStop-private` became `SleepSteward-private`. Stripe Payment Link renamed
    by the owner on 2026-12-08 (checked: "A voluntary tip for Sleep Steward, the free app.").
  - After Lite's approval: its name, `CLAMSTOP_EDITION`, `Resources/AppStore/ClamStop.entitlements`; show it again on the website (`LITE_ON_SALE` in ChanOJ/SleepSteward-site's `src/build.py`) and in `SECURITY.md` (commented out).
  - On the author's MacBook, ClamStop 1.1.0 and an ad-hoc Sleep Steward both run their daemon:
    uninstall one before the next lid tests.
- 2026-12-08: desktop Mac variant (design in [docs/architecture.md](docs/architecture.md)
  "Desktop Mac"): delayed hibernation after any sleep, Rules and Safety hidden, lid and battery
  settings hidden, texts naming the Mac, Mac mini 2.0.0-rc.2 bugs fixed (welcome, menu header,
  journal Battery column and Copy button, sleep report times, keychain warning, Sparkle keys at
  uninstall). Left: run [docs/test-plans/manual-desktop-mac-mini.md](docs/test-plans/manual-desktop-mac-mini.md)
  on `2.0.0-adhoc.4` (adhoc.3 passed on 2026-12-08 except the Mac name, fixed); ClamStop Lite on a desktop (decide after Lite's approval: 4 variants,
  full or Lite on a laptop or a desktop).
- Mac mini (2026-12-09): launchd refused the daemon (exit 78, "needs LWCR update") because older
  copies were in the Trash; emptying it fixed it (details in
  [docs/macos-behavior.md](docs/macos-behavior.md)). The app now shows that case and forgets
  stale copies; the welcome no longer lets hooks in before its choice; uninstall copies the
  restore command only on Copy Command. Left there: sections 3, 3b, the raised hand and 6 of the
  Mac mini plan on the signed 0.0.0 build (running); later, an install with an old copy in the
  Trash to see the note (manual-full "Old copy in the Trash"); on the MacBook the case did not
  happen (same daemon binary, the service started at once, 2026-12-09).
- Uninstall on the MacBook (2026-12-09): app to the Trash with no prompt, service, hooks, wakes,
  Library leftovers gone, `hibernatemode 3`; an empty preferences file (42 bytes) stays in
  ~/Library/Preferences (none on the Mac mini). Hooks arrive only at the welcome's Done.
- Sleep journal and raised hand badge (checked on the MacBook 2026-12-08): screen times match
  `pmset -g log`, Hibernate Now requested then cancelled is journaled, the Touch ID wake comes
  before the unlock, no app shows the hand all the time. The power button wake reads "Power
  button" (#185): Mac mini 2.0.1-rc.1 (2026-12-11) and MacBook rc.3 (2026-12-12).
- AI agents (research of 2026-12-08, [docs/research/ai-agents-2026-12.md](docs/research/ai-agents-2026-12.md)):
  hooks for Factory Droid, Qwen Code and Auggie (Claude Code-like formats), then Devin CLI, Junie,
  Kimi and goose; each needs a real payload first. Check what the Claude Code hook does when
  Continue CLI or Devin CLI runs it (no Claude Code process above it).
- Mac App Store edition: next build with the description and keywords of
  [docs/brand.md](docs/brand.md) section 8 (locked while 1.0.0 is in review).
- 2026-12-08: OpenCode and Amp have JavaScript plugins only (no shell hook): a small plugin that
  reports working and done, like a hook, would beat watching their CPU (an agent mostly waits on
  the network).
- 2026-12-09: README shortened (centered top, install in the style of
  [hidden](https://github.com/consolelabs/hidden), short feature list), settings, command line and
  uninstall moved to `docs/user-guide.md`, building to `docs/building.md`. Done 2026-12-10: a
  README in each language of the app (`README.<lang>.md`, links at the top, like
  [opencode](https://github.com/anomalyco/opencode/)); a native-speaker reading of de, es, ja and
  zh-Hans is still open, as for the app. Left: an animated image like [clamshut](https://github.com/IshaanChamoli/clamshut)'s showing what Sleep
  Steward does (done 2026-12-10: the menu bar and open menu, then the settings, an animated PNG
  made by `scripts/menu-animation.sh` of ChanOJ/SleepSteward-site in six languages, for the README, the website and mach73.eu); the Mac App Store edition under Install (first, with its badge) once Apple approves it.

## Later

- 2026-12-12, release checklist: `scripts/screenshots.sh` reads the Mac's own settings (the
  Safety shots showed "Lock the screen when your Mac sleeps" on, the author's choice), and it
  writes uncompressed images over the website's compressed ones (ChanOJ/SleepSteward-site #6).
  Make the screenshot runs use default settings, and compress the site images in the script.
  The 2.0.1 run was discarded (no UI change since 2.0.0).
- 2026-12-12: Sparkle's update window is too short for the 2.0.1 notes (the owner made it taller
  to read them all); see whether its height can be set, or keep the notes shorter.

- 2026-12-12, MacBook rc.3: after a hibernation, the wake logs "still awake 120 s after
  requesting hibernation: restoring" (the check's timer fires at the wake); harmless, as
  `hibernatemode` is restored, but the message reads like a failure. Skip it when a sleep or a
  wake came since the request.
- 2026-12-12, owner's request: a website FAQ question (ChanOJ/SleepSteward-site, six languages,
  from `docs/brand.md`): why the battery can read higher after a sleep or a hibernation on battery
  (macOS recalibrates its percentage after a rest; facts in `docs/macos-behavior.md`).

- 2026-12-10, owner's suggestion (Mac mini): offer "Immediately" as a hibernation delay on a
  desktop Mac too, so that every sleep hibernates, macOS's own included (desktops in
  `hibernatemode` 0 or 3).
- 2026-12-10, MacBook rc.1: a Sleep Now that only became a dark wake (system sleep prevented)
  left "Went to sleep" in the journal: the wake came with `capabilities=9` (dark), then turned
  into a full wake that the daemon did not see, so the "no sleep since" check never ran for it.
- 2026-12-10, Mac mini rc.1: after Hibernate Now, the raw journal had a "sleep" with no cause 15 s
  before the real sleep, and a wake with no `darkWakes`; the window showed it right. Not looked into.
- 2026-12-10: website moved to its own repository, ChanOJ/SleepSteward-site, served by bunny.net
  since that day (same URLs, HTTP headers); this repository's GitHub Pages is unpublished. 2.0.1
  (2026-12-12) was the first release to start its Deploy through `SITE_TOKEN`. `SITE_TOKEN` (environment `website`) expires on 2027-12-10: regenerate it before then.
  Sleep Steward 2.0.0 links to `chanoj.github.io/SleepSteward/` (website, help, privacy): those
  pages redirect to the new host from ChanOJ.github.io (`SleepSteward/`) until 2.0.0 is gone.
- 2026-12-10: website search work (plan in the private notes, `plan-seo.md`). English first; the
  de, es, fr, ja and zh-Hans texts written for it (tab title, FAQ questions battery, agents,
  caffeinate, Macs) get one translation review at the end (owner's choice). 2026-12-10: custom
  domain `sleepsteward.mach73.eu`; since then in its own repository, ChanOJ/SleepSteward-site.
- Mac mini freeze (2026-12-09, `docs/macos-behavior.md` "Login window loop after a hibernation"):
  watch for it again; if it comes back, run the control test (Apple menu > Sleep in
  `hibernatemode 25`, keyboard wake) and, if macOS alone does it, say in the app or the user guide
  that a desktop Mac with FileVault may hang at the login window after hibernating, woken by a key.

- Deferred hibernations (lid, delay) unmount external disks too, network shares and disk images
  included; option "no hibernation while an external disk is mounted".
- Encrypted volume remount on macOS 15: DiskArbitration, DiskManagement and Disk Utility's
  keychain route not tried.
- Richer journal: sleep blocked and by whom, unclean boots, wake causes beyond `pmset -g log`.
- Chat apps (Claude's Chat tab, ChatGPT): check whether the app holds a sleep assertion during a
  long answer or a research; if it does, offer it as an AI app watched while the switch is on.
- Permission prompts may not pause an agent (not checked).
- Watched apps on the GPU (done 2026-12-08; an Ollama run alone kept the MacBook awake on
  2026-12-10, see "Tests not run yet"): see the GPU reason once (Ollama was always caught by its processor time first). The Intel Mac
  mini publishes `accumulatedGPUTime` (12 entries, 2026-12-08).
- Document the "Disk Not Ejected Properly" behavior in [docs/macos-behavior.md](docs/macos-behavior.md)
  if it is not there.
- Website wording leftovers: `features.*.text` fragments, `privacy.rights.text_html`.
- Optional security: a minimum app build in the XPC requirement (decided not for v1).
- 2026-12-10, MacBook: four sleep and "DarkWake from Hibernate" cycles in 40 s at 04:40 (cause
  "lid IOPortFeatureLDCM.measurement"), then a normal sleep; not looked into. The night before,
  `cloudd` (iCloud) kept the Mac awake from 02:35 to 04:40, not Sleep Steward.

## Tests not run yet

- Next candidate (2.0.1-rc.2), added 2026-12-10, from the Mac mini's rc.1 report: with "Lock the
  screen when your Mac sleeps" on, Sleep Now journals "Sleep Now requested" before "Session
  locked", once; with the sleep report at 2 minutes, the notification's duration and times match
  the journal's "Woke up" line (the report now waits for `pmset -g log`, up to about a minute).
  On the MacBook too. rc.1 on the Mac mini (2026-12-10): sections 3, 3b, 6, the raised hand and the
  screen lock passed; the update from 2.0.0 took over the daemon by itself; "Old copy in the
  Trash" not run (the app was replaced in the Finder).
- MacBook, rc.1 (2026-12-10): installed over 2.0.0, the daemon took over by itself. Music pause
  and resume and the screen lock before Sleep Now passed, but on the power adapter with another
  session's `caffeinate -is` running, so the Mac never really slept (`docs/testing.md` "Test
  machines"). Left for 2026-12-11, without that `caffeinate`: a real sleep, then the power button
  wake reads "Power button" (#185), then the rc.2 checks above. The rc.1 order bug was seen there too
  ("Session locked" 21:38:29, "Sleep Now requested" 21:38:30).
  Passed the same evening (ModelsBenchmarks night run, 2026-12-10 21:49 to 2026-12-11 00:21, no
  `caffeinate`): the watched Ollama app kept the Mac awake on the power adapter, the daemon's
  "Watched apps at work" assertion held without a break, no sleep in `pmset -g log`.
- Mac mini (`hibernatemode 25`), night of 2026-12-10, rc.1: passed. The journal reads "Hibernated",
  the sleep report ends with "hibernated" (PR #218), and the power button wake reads "Power button"
  (#185). `hibernatemode` 25 and no Sleep Steward wake after the night. All Mac mini rc.1 checks are
  done.
- MacBook, rc.2 (2026-12-11) and rc.3 (2026-12-12): passed. Each installed over the previous
  candidate, the daemon took over by itself. "Sleep Now requested" comes before "Session locked"
  (five times); the sleep report's times match the journal; an idle sleep of 5 h 47 min kept
  "Inactivity" (the 3-hour read fixed in rc.2); the lid closed 1.9 s after Sleep Now's "will
  sleep" logged "lid closed while going to sleep" and scheduled the hibernation wake (rc.2
  scheduled none, 2026-12-11 16:27 to 17:33); a lid-closed sleep of 1 h 15 min hibernated after
  60 min and resumed from disk, `hibernatemode` back to 3; the power button wake reads "Power
  button" (Touch ID also unlocked the session). No Sleep Steward wake left.
- Next Mac mini test (rc.3 and 2.0.1 moved the will-sleep scheduling into `planHibernation`; the
  desktop tests cover it): a sleep still schedules the hibernation wake.
- rc.2, Mac mini, added 2026-12-11: after a night asleep, the idle sleep reads "Inactivity" at
  the time of `pmset -g log`'s "Idle Sleep", not at screen-off, and the sleep report shows the
  journal's duration. rc.1 and 2.0.0 left any sleep longer than 3 hours unread (the power log read
  looked only 3 hours back).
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
Awake on fast user switching, 146 pre-release updates channel, 244 D4 (wake for scheduled jobs,
then sleep; report jobs missed while asleep). Other spec items not built: partial A2, A4, C1, C7
(OpenCode); low priority A6, A7, C9, F4, G1, H6 ([docs/functional-spec.md](docs/functional-spec.md)).
Pinning the announcement is manual; not confirmed done.

## Other

- Tests left from the code review of 2026-12-09 (full report in ChanOJ/ModelsBenchmarks,
  `code-review/2026-12-09-sleep-steward.md`). Done 2026-12-10: daemon tests (`FileStore` with
  damaged files, refused `XPCServer` calls), the hook's exit 0 for every agent, the
  `delayOverride` comment, the merges and deletions of the review's test assessment. An accepted
  `XPCServer` call stays untested (owner's decision of 2026-12-10, `docs/testing.md`).
- PrivacyInfo.xcprivacy: left as is (file timestamps are read only by the daemon, absent from
  Lite); revisit only if Apple flags it (ITMS-91053).
- Not confirmed by a test: the short webmail message in Gmail; sleep on a very hot Mac; a sleep
  report after a real 4 h sleep or a hibernation; the screen lock that must not happen with an
  external screen.
