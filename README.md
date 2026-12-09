<p align="center">
  <img src="site/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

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

<p align="center">
<!-- The screenshots of the website, refreshed by scripts/screenshots.sh. -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/img/settings-en-dark.png">
  <img src="site/img/settings-en-light.png" width="480"
       alt="Sleep Steward settings, General tab: the Mac sleeps when the lid closes, even with a screen plugged in, then hibernates after a delay set for power adapter and for battery">
</picture>
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="docs/user-guide.md">User guide</a> ·
  <a href="#vote-for-features">Vote for features</a> · <a href="#support">Support</a> ·
  <a href="#license">License</a>
</p>

## Install

> **Official downloads**: only the [releases of this repository](https://github.com/ChanOJ/SleepSteward/releases)
> and the [Sleep Steward tap](https://github.com/ChanOJ/homebrew-tap) for Homebrew. Both are
> signed and notarized.

### Homebrew

```bash
brew install --cask chanoj/tap/sleep-steward
```

### Download

1. Download `SleepSteward-<version>.dmg` from the
   [latest release](https://github.com/ChanOJ/SleepSteward/releases/latest).
2. Optional: download the `.sha256` file next to it and check the download:

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. Open the DMG and drag **Sleep Steward** onto **Applications**. Eject the DMG.

To build it yourself, see [Build from source](docs/building.md).

### First launch

1. Open Sleep Steward from the Applications folder. Releases are signed and notarized, so macOS opens
   them normally; for a build of your own, see
   [Opening an unsigned build](docs/building.md#opening-an-unsigned-build).
2. [Allow the background service](#allow-the-background-service).
3. Turn on **Open at login** (App tab): Sleep Steward works only while the app runs.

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

## What it does

- **Lid and hibernation**: sleep when the lid closes, even with an external screen, then hibernate
  after a delay, with other settings on battery.
- **Stay Awake**: from the menu bar, for a set time, until a time of day, or until you turn it off.
- **AI agents**: stay awake while Claude Code, Codex, Gemini CLI, Cursor and other agents work,
  through their hooks.
- **Apps that work**: stay awake while chosen apps or commands work.
- **Rules**: decide by power adapter, screen and time of day.
- **Safety**: guards for heat, power adapter, time and battery while the lid is closed.
- **Diagnostics**: a sleep journal, a sleep report, what keeps the Mac awake, a health check.

Every setting is described in the [user guide](docs/user-guide.md), with the
[command line](docs/user-guide.md#command-line) and how to [uninstall](docs/user-guide.md#uninstall).
How the code is organized: [docs/architecture.md](docs/architecture.md); to contribute, see
[CONTRIBUTING.md](CONTRIBUTING.md).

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