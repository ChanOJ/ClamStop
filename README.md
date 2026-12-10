<p align="center">
  <img src="https://sleepsteward.mach73.eu/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

<!-- Translations: README.<lang>.md, one per app language. A change here goes into each of them in the same pull request. -->
<p align="center">
  <a href="README.md">English</a> |
  <a href="README.de.md">Deutsch</a> |
  <a href="README.es.md">Español</a> |
  <a href="README.fr.md">Français</a> |
  <a href="README.ja.md">日本語</a> |
  <a href="README.zh-Hans.md">简体中文</a>
</p>

<!-- The lead and the short summary of docs/brand.md (sections 3 and 5b): change them there first. -->
Fine-tune how your MacBook sleeps when you close the lid, plug in an external screen, or leave
long tasks running.

Your Mac stays awake while AI agents, apps or commands work, or for as long as you choose, then
can sleep once they are done. Closing the lid can put it to sleep, even with an external display,
and a sleeping Mac can hibernate to spare the battery. Rules and safety guards (heat, power
adapter, battery) handle the rest.

One app for what usually takes several. Free, with every feature, and it will stay free.

Requires macOS 14 Sonoma or later (Apple silicon or Intel).

Website: <https://sleepsteward.mach73.eu/>

<p align="center">
<!-- The menu, then the settings: images of the website (ChanOJ/SleepSteward-site, scripts/menu-animation.sh). -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://sleepsteward.mach73.eu/img/menu-settings-en-dark.png">
  <img src="https://sleepsteward.mach73.eu/img/menu-settings-en-light.png" width="440"
       alt="The Sleep Steward menu under the menu bar, then its settings window. The menu shows what keeps the Mac awake, such as Claude Code, then Stay Awake, Sleep Now and Hibernate Now. The settings, General tab: closing the lid puts the Mac to sleep even with a screen plugged in, and it hibernates after 1 hour.">
</picture>
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="docs/user-guide.md">User guide</a> ·
  <a href="#questions-and-answers">Questions and answers</a> ·
  <a href="#vote-for-features">Vote for features</a> ·
  <a href="#license">License</a>
</p>

## Install

> **Official downloads**: only the [releases of this repository](https://github.com/ChanOJ/SleepSteward/releases)
> and the [Sleep Steward tap](https://github.com/ChanOJ/homebrew-tap) for Homebrew. Both are
> signed and notarized.

### Homebrew

Homebrew loads a cask from another tap than its own only once you trust it:

```bash
brew trust --cask chanoj/tap/sleep-steward
```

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
   The status then updates within a few seconds.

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

## Questions and answers

<!-- Shortened from the website's FAQ (ChanOJ/SleepSteward-site, src/strings/en.json, keys faq.*): keep them in step. -->

### Why doesn't my MacBook sleep when I close the lid with an external monitor?

When a MacBook is connected to power and to an external display, macOS keeps it awake after the
lid closes (clamshell mode). System Settings has no option to turn this off. Sleep Steward can put
the Mac to sleep as soon as the lid closes.

### How do I keep my Mac awake with the lid closed?

Choose **Stay Awake** in the Sleep Steward menu for as long as you need, add a rule for your desk
setup, or set **When I close the lid** to **Do what macOS does**. Safety guards end it if the Mac
gets very hot or the battery runs low.

### Why does my MacBook battery drain while sleeping?

A sleeping Mac keeps its memory powered and wakes now and then for the network and maintenance,
so the battery runs down over a few days. In hibernation, the memory is saved to disk and the Mac
stops drawing power. On a Mac with Apple silicon, the standby delays of `pmset` have no effect, so
Sleep Steward hibernates the Mac itself: after the delay you choose, from 5 minutes to 4 hours of
sleep, or at once when the battery is low.

### How do I keep my Mac awake while Claude Code, Codex or Cursor works?

Turn on **Stay awake while AI agents work** in the settings. Sleep Steward adds hooks to the
agents and keeps the Mac awake while one of them works, even with the lid closed, then lets it
sleep once they are done. Hooks exist for Claude Code, Codex, Gemini CLI, Antigravity, Cursor,
GitHub Copilot CLI, Mistral Vibe and Kiro CLI.

### Can I use `caffeinate` or `pmset` instead?

Yes, both come with macOS: `caffeinate` keeps the Mac awake while a command runs, and `pmset`
changes the sleep settings of the whole system. Sleep Steward does the same from the menu bar,
stops by itself when the work is done, handles the lid and hibernation, and puts back the
settings it changed when you uninstall it.

### Does it work on MacBook Air, MacBook Pro and desktop Macs?

Yes, on any Mac with Apple silicon or an Intel processor and macOS 14 Sonoma or later. A Mac mini,
iMac, Mac Studio or Mac Pro has no lid: staying awake works the same, and a sleeping Mac
hibernates after the delay you choose.

More answers on the [website's FAQ](https://sleepsteward.mach73.eu/#faq).

## Vote for features

Help choose what comes next: upvote the features you would use in
[Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop)
with the arrow next to each one (a GitHub account is needed). Something missing? Start a new idea
there. Problems and bugs go to [Issues](https://github.com/ChanOJ/SleepSteward/issues); security
issues to a private report ([SECURITY.md](SECURITY.md)). The app links to the same page:
**About > Vote for features**.

## License

MIT, see [LICENSE](LICENSE).

The AI agent keep-awake feature adapts ideas and rules from
[clamshut](https://github.com/IshaanChamoli/clamshut) by Ishaan Chamoli (MIT), and updates use
[Sparkle](https://sparkle-project.org) (MIT): see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).