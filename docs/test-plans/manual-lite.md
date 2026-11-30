# Manual tests: ClamStop Lite (Mac App Store edition)

What screenshots and unit tests cannot check. Run before every upload meant for review, on a
sandboxed build (not the screenshot build) or a TestFlight install:

```bash
VERSION=1.0.0 scripts/build-appstore.sh
```

Quit ClamStop (full edition) first: both editions would act on the lid. Claude quits it, opens
`dist/appstore/ClamStop Lite.app`, reads the evidence after each step (same commands as in
[manual-full.md](manual-full.md)) and reopens ClamStop at the end. ClamStop Lite may ask to confirm
when it quits: quit it from its menu.

Lite keeps a closed Mac awake only with the power adapter and an external screen: macOS sleeps it
otherwise. Every step below checks that the app says so where it cannot.

## Lid and sleep

- [ ] First launch or after Settings > Diagnostics > Reset…: the welcome window opens with
      "Sleep" preselected; nothing is forced before Done.
- [ ] Power adapter and external screen, "Sleep, even with a screen plugged in": lid closed 30 s.
      The log shows "sleep requested: 0x00000000" from ClamStop Lite; wakes once on lid open.
- [ ] Battery or adapter without a screen: same (macOS sleeps too; the request is still logged).
- [ ] Sleep Now from the menu and ⌃⌘S from another app.

## Staying awake

- [ ] Stay Awake from the menu, lid closed with adapter and screen: stays awake.
- [ ] Same without the screen or on battery: sleeps, the session ends, and the journal shows
      "Could not stay awake with the lid closed" with "Needs an external screen and the power
      adapter".
- [ ] A rule (Power: Battery, then "Do what macOS does"): "Applies now" appears when the adapter is
      unplugged, disappears when it is plugged back.
- [ ] Rule editor: choosing "Stay awake" sets and locks Power adapter and Plugged in.

## Journal, notifications, diagnostics

- [ ] Sleep journal lists lid closed, sleep, lid opened with durations and battery.
- [ ] Notifications allowed: session end reminder with "+30 min"; sleep report after a sleep of
      4 h or more (Diagnostics tab, off by default).
- [ ] Copy Diagnostics: the report says "ClamStop Lite", has the journal and the log.
- [ ] Report by Email… opens the mail app with a prefilled message (do not send).
- [ ] Help and Privacy Policy links open the website pages.

## Menu, login, idle

- [ ] Menu bar menu: no Hibernate Now, Donate… or Check for Updates…; icon in light, dark and
      tinted menu bars (by eye).
- [ ] Open at login after a restart (off until turned on). Meaningful from an install in
      /Applications or TestFlight, not from `dist/`.
- [ ] After a night idle (App Nap), closing the lid still sleeps the Mac.

## Not checked by a local build

The distribution signature, the provisioning profile, installation from the Store and Apple's
upload checks: the App Store workflow validates the package (`altool --validate-app`), and
TestFlight installs it as the Store does.
