# Manual tests: ClamStop (full edition)

What screenshots and unit tests cannot check: the lid, sleep, hibernation, the background service,
notifications, installs and updates. Run on a real MacBook with the build to test installed (see
CLAUDE.md, "Installing a new build on this Mac"), before each release candidate tag is called good
and after any change to the daemon, `ClamStopShared` or the power logic.

The person testing does the hardware steps (lid, cables, switches, passwords); Claude prepares the
build, reads the evidence after each step and reports. Do one step at a time.

## Evidence Claude reads after each step

```bash
pmset -g log | grep -E "Entering Sleep|Wake from|DarkWake" | tail -4
```

```bash
/usr/bin/log show --last 10m --predicate 'subsystem == "io.github.chanoj.clamstop"' --style compact
```

```bash
pmset -g
```

```bash
pmset -g sched
```

End every session with `hibernatemode 3`, `SleepDisabled 0` (unless a Stay Awake session runs)
and no ClamStop wake in `pmset -g sched`.

## Install and service

- [ ] Signed build: `spctl -a -vv` accepts the app ("Notarized Developer ID"), no quarantine
      warning at first launch.
- [ ] First install or changed daemon (ad-hoc builds): the approval switch in System Settings >
      General > Login Items & Extensions, then the menu icon is not crossed out within about 5 s.
- [ ] Update over an earlier signed build: the old daemon exits ("a new daemon build is installed"
      in the log) and the new one starts without a switch.
- [ ] Health check (Settings > Diagnostics): every line green or explained.

## Lid and sleep

- [ ] Battery, nothing connected: lid closed 30 s, then open. Sleeps, wakes once, no second sleep.
- [ ] Power adapter and external screen, "Sleep, even with a screen plugged in": same. The log shows
      ClamStop's sleep request; `pmset -g log` says "Software Sleep" or "Clamshell Sleep".
- [ ] "Do what macOS does": with adapter and screen, the Mac stays awake (clamshell mode).
- [ ] Sleep Now from the menu and ⌃⌘S from another app; Hibernate Now (asks first) and ⇧⌃⌘S.

## Hibernation

- [ ] Delay set to 5 min, lid closed 10 min: "Wake from Hibernate" in `pmset -g log`,
      `hibernatemode 3` afterwards, no stray wake left in `pmset -g sched`.
- [ ] Low battery hibernation (if the battery level allows): below the level with the lid closed,
      it hibernates at once.

## Staying awake

- [ ] Stay Awake from the menu, lid closed on battery: stays awake; the session end reminder offers
      "+30 min".
- [ ] A "Stay awake" rule (external screen, adapter): applies when its condition changes ("Applies
      now" in the Rules tab), about 5 s after a cable change.
- [ ] AI agent: a long Claude Code task, lid closed on the adapter without a screen: stays awake,
      sleeps about 90 s after the task ends. The built-in screen stays dark.
- [ ] Watched app (if one is set): busy keeps the Mac awake, idle lets it sleep after 90 s.
- [ ] Safety guards end staying awake: adapter unplugged (when "only on power adapter" is on),
      battery floor (warning first), longest time.
- [ ] Watchdog: `kill -STOP` the app with the lid closed while staying awake; the daemon requests
      sleep after about 30 s. Then `kill -CONT`.

## Notifications and menu

- [ ] Notifications: approval reminder, session end, battery warning, sleep report (lower the
      threshold with `defaults write io.github.chanoj.clamstop sleepReportMinimumMinutes -int 2`,
      delete it afterwards).
- [ ] Menu bar menu: header lines, Stay Awake submenu, Sleep Now, Hibernate Now, Donate…, Check
      for Updates…; icon in light, dark, tinted and "Reduce transparency" menu bars (by eye:
      `screencapture` from a shell is black).
- [ ] Lock the screen when the Mac sleeps: the password is asked on wake.

## Accounts and login

- [ ] Open at login after a restart.
- [ ] Fast user switching (second account): the other account can read the status but not change
      settings; switching back, a change is applied.
- [ ] Language change in the App tab, then "Restart ClamStop".

## Updates and uninstall

- [ ] Check for Updates… reaches the feed (signed builds only; ad-hoc builds cannot update).
- [ ] Sparkle update between two signed releases (once per release; verified v0.1.0 → v1.0.0 on
      2026-11-30). A daemon without takeover (v0.1.0) needs a restart afterwards.
- [ ] Uninstall ClamStop… (App tab): `hibernatemode 3`, no scheduled wake, `disablesleep 0`, agent
      hooks removed from every file of `AgentHookTarget.all`, the service unregistered.

## Accessibility

- [ ] VoiceOver reads each settings tab in order (`--dump-accessibility`, CLAUDE.md).
