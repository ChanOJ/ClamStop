# Security

Sleep Steward installs a background service that runs as root, and updates itself. Reports about
either are especially welcome.

## Reporting a vulnerability

Please report privately, not in a public issue or discussion:
[report a vulnerability](https://github.com/ChanOJ/SleepSteward/security/advisories/new)
(repository **Security** tab, then **Report a vulnerability**).

Include the Sleep Steward and macOS versions, what an attacker needs (for example a local account),
what they gain, and the steps to reproduce.

Sleep Steward is maintained in spare time: expect a first answer within two weeks. A fix ships in a
new release, and the advisory is published after it.

## Supported versions

Only the [latest release](https://github.com/ChanOJ/SleepSteward/releases/latest) receives fixes.

## In scope

- The root service and who can talk to it (XPC), including the AI agent hooks and the changes
  they make to the agents' settings files.
- Software updates (Sparkle), code signing and notarization.
- What the diagnostics and problem reports contain.
<!-- Back once ClamStop Lite is on sale:
- ClamStop Lite, the Mac App Store edition (sandboxed, no root service, no updater).
-->
- The build and release workflows of this repository.

## Out of scope

- Attacks that already need root, or the account of the person at the screen: that account
  controls Sleep Steward by design (sleep, sessions, settings).
- Builds you made yourself or the ad-hoc builds of pull requests, which are not notarized.
- Keeping a Mac awake or putting it to sleep when that is what the settings ask for.
