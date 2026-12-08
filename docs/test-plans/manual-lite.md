# Manual tests: ClamStop Lite (Mac App Store edition)

What screenshots ([lite.md](lite.md)) and unit tests cannot check. Built to take little of the
tester's time: the assistant (the coding agent running the test with the tester) does everything
that needs no hands, and each physical step checks several things at once. Do one step at a time;
after each, the assistant reads the evidence (same commands as in
[manual-full.md](manual-full.md)) and says pass or fail.

- **Core run** (before every upload meant for review, about 10 minutes): parts A and B.
- **Extra modules** (part C): only when the area changed.

Lite keeps a closed Mac awake only with the power adapter and an external screen; macOS sleeps it
otherwise. The run checks that the app says so where it cannot.

## A. The assistant alone (no hands)

- Build the sandboxed app (not the screenshot build), quit Sleep Steward (full edition: both would act
  on the lid), open `dist/appstore/ClamStop Lite.app`:

  ```bash
  VERSION=1.0.0 scripts/build-appstore.sh
  ```

- `scripts/verify-appstore.sh` passed in the build; no sandbox violation in the log at launch.
- At the end: ask the tester to quit Lite from its menu (it asks to confirm), reopen Sleep Steward.

## B. Core run (the tester's hands)

Start with the power adapter and the external screen plugged in.

1. **Reset.** Settings > Diagnostics > Reset…, confirm; the welcome window opens with "Sleep"
   preselected; click Done.
   Checks: reset, welcome, nothing forced before Done, then "Sleep" chosen.
2. **Lid with screen and adapter.** Close the lid 30 s, then open it.
   Checks: ClamStop Lite requests sleep ("sleep requested: 0x00000000"), one wake, journal lines.
3. **Stay Awake.** Menu > Stay Awake > For 15 minutes; close the lid 30 s; open it.
   Checks: stays awake with screen and adapter.
4. **Unplug the screen.** Keep the session; close the lid 30 s; open it. Open the sleep journal.
   Checks: sleeps, the session ends, the journal shows "Could not stay awake with the lid closed"
   with "Needs an external screen and the power adapter".
5. **Rule.** Rules > Add Rule…: choose "Stay awake" (Power and External screen lock to Power
   adapter and Plugged in), cancel; then a rule Power: Battery → "Do what macOS does", save.
   Unplug the adapter 10 s, plug it back.
   Checks: locked conditions, "Applies now" appears and disappears.
6. **Diagnostics.** Copy Diagnostics (paste it to the assistant); Report by Email… (do not send);
   the Help and Privacy Policy links.
   Checks: "ClamStop Lite" in the report with journal and log, prefilled mail, pages open.

## C. Extra modules (only when the area changed)

- **Keyboard and menu**: ⌃⌘S from another app; menu without Hibernate Now, Donate… or Check for
  Updates…; icon in light and dark mode (by eye).
- **Notifications** (allowed): session end reminder with "+30 min"; sleep report after 4 h or more.
- **Open at login**: from an install in /Applications or TestFlight, not from `dist/`; restart.
- **Idle**: after a night idle (App Nap), closing the lid still sleeps the Mac.

A local build does not check the distribution signature, the provisioning profile, installation
from the Store or Apple's upload checks: the App Store workflow validates the package, and
TestFlight installs it as the Store does.
