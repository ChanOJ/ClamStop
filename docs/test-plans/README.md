# Test plans

When each test runs, unit tests, CI and code scanning: [../testing.md](../testing.md).

## UI test plans

Screenshot-based checks of every window, one plan per edition:

- [full.md](full.md): Sleep Steward, the Developer ID edition (website, background service).
- [lite.md](lite.md): ClamStop Lite, the Mac App Store edition (sandboxed, no background service).

Run them before a release, after a change to the UI or its texts, and after any change that
touches what one edition shows (`Edition.current`, `#if APPSTORE`). They catch texts that do not
match an edition's behavior, controls shown in the wrong edition, missing translations and
truncated or overlapping text. They cannot check behavior: see "Manual checklist" in each plan.

### How to run

1. Capture the screenshots (builds the edition, about 5 minutes for the build and 5 for the
   images; nothing shows on screen, no permission is needed):

   ```bash
   scripts/ui-test.sh lite tmp/ui-test/lite
   ```

   `scripts/ui-test.sh full <folder>` for the full edition. `--no-build` reuses the app already in
   `dist/`; `--lang "en fr"` limits the languages. The images land in
   `<folder>/<lang>/<shot>-<appearance>.png`: every shot in English in light and dark, every shot
   in light in de, es, fr, ja and zh-Hans. The menu bar menu comes as text
   (`menu-light.txt`, `menu-session-light.txt`): an open menu cannot be captured without Screen
   Recording. The build holds this Mac's architecture only (`NATIVE_ARCH=1`), so that it also
   works where a universal build asks for Xcode (an Intel Mac with the Command Line Tools).
   `<folder>/run.txt` names the edition, commit and
   version. The Lite images come from an ad-hoc build without the sandbox
   (`APPSTORE_SANDBOX=0 scripts/build-appstore.sh`): never submit it.

2. Review them. Another session on a cheaper model is enough. Prompt:

   > Run docs/test-plans/lite.md and report. The screenshots are in tmp/ui-test/lite
   > (capture them first with `scripts/ui-test.sh lite tmp/ui-test/lite` if the folder is
   > missing). Read each image the plan lists, check every MUST and MUST NOT, and the global checks
   > for every language. Change nothing in the repository.

   Use `full.md` and `full` for the full edition.

3. Report format: one table, one line per check ID, then the failures in a short list.

   | Check | Result | Screenshot | Note |
   |---|---|---|---|
   | L-GEN-1 | PASS | `en/general-light.png` | |
   | L-RED-2 | FAIL | `en/rule-editor-light.png` | Power shows "Battery", not "Power adapter" |
   | L-G-2 (de) | FAIL | `de/general-light.png` | "Im Batteriebetrieb beim Schließen des Deckels" value cut: "angeschlossenem…" |

   Result is PASS, FAIL or N/A (screenshot missing: say why). A FAIL names what was seen. When
   an expectation itself looks wrong (the app changed on purpose), report it as "plan outdated"
   rather than FAIL; the plan is then updated in the same pull request as the change.

### Writing checks

- The screenshots come from the development flags (`--preview-settings` and others, see
  `scripts/screenshots.sh` and `Sources/SleepSteward/AppDelegate+Development.swift`): sample settings,
  a running service (full edition), one working agent, sample journal and "What keeps my Mac
  awake" entries. Checks describe that sample state, not a fresh installation.
- Check meaning and presence, not exact wording, unless the wording is the point (edition name,
  a term from macOS). Translations are checked for truncation and untranslated English, not
  re-reviewed (see the `translation-review` skill for that).
- A new window or state gets a shot name in `scripts/screenshots.sh`, its name in
  `scripts/ui-test.sh` and a section in each plan where it shows.
