# Build Sleep Steward from source

Requirements: macOS 14 or later, with Xcode 16 or later, or with the Command Line Tools alone
if they ship Swift 6.4 or later (earlier ones cannot build the universal app):

```bash
xcode-select --install
```

Build the universal app into `dist/SleepSteward.app`, signed ad-hoc:

```bash
scripts/build-app.sh
```

Check the bundle:

```bash
scripts/verify-app.sh
```

Package it into a DMG in `dist/`:

```bash
scripts/make-dmg.sh
```

Run the tests (also works with only the Command Line Tools installed):

```bash
scripts/test.sh
```

- The version comes from the latest `v*` tag; set `VERSION=1.2.3` to choose another one.
- The app icon is drawn by `swift scripts/make-icon.swift`, which writes `Resources/AppIcon.icns`.
- The DMG opens as an install window laid out by [dmgbuild](https://github.com/dmgbuild/dmgbuild)
  (exact versions and hashes in `scripts/dmg-requirements.txt`, installed by `make-dmg.sh` in a
  virtual environment under `tmp/`; needs Python 3.10 or later). Its layout is in
  `scripts/dmg-settings.py`; its background is drawn by `swift scripts/make-dmg-background.swift`,
  which writes `Resources/DMG/background.png` and `background@2x.png` (committed).

To contribute, see [CONTRIBUTING.md](../CONTRIBUTING.md). How the code is organized:
[architecture.md](architecture.md). Tests and CI:
[testing.md](testing.md). Releases are signed, notarized and published by pushing a `v*`
tag ([signing.md](signing.md)), and installed copies update through Sparkle
([updates.md](updates.md)).

## Opening an unsigned build

Builds that are not signed with a Developer ID (your own builds, those of a fork) are blocked by
Gatekeeper at first launch. Only bypass this for a DMG downloaded from this repository, or for a
build of your own.

On macOS 15 Sequoia or later:

1. Open Sleep Steward once. In the warning, click **Done** (not "Move to Trash").
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to the message about Sleep Steward, click **Open Anyway**, then authenticate.
4. Confirm with **Open Anyway** in the last dialog.

On macOS 14 Sonoma, Control-click the app in Finder, choose **Open**, then **Open** again.

Alternative, in Terminal: remove the quarantine attribute, then open the app as usual.

```bash
xattr -dr com.apple.quarantine /Applications/SleepSteward.app
```

## Updating an unsigned build

At registration, macOS records the exact code signature of the background service. Every
unsigned (ad-hoc) build has a different one, so after replacing SleepSteward.app macOS refuses to
start the new service, and turning the switch off and on again does not help. Register the
service again instead:

1. Quit Sleep Steward (menu bar icon > **Quit Sleep Steward**) and quit System Settings.
2. Replace `/Applications/SleepSteward.app` with the new version.
3. Open Sleep Steward and register the service again: in **General**, click **Reinstall Background
   Service**, or start it from Terminal with:

   ```bash
   open /Applications/SleepSteward.app --args --reinstall-service
   ```

   The old registration is removed and the Sleep Steward switch in System Settings is now off.
4. Open **System Settings > General > Login Items & Extensions** and turn the **Sleep Steward** switch
   on **once**. Do not turn it off and on again: that brings the old registration back.
   If the switch already looks on, System Settings shows an old state: quit it and open it again.
5. If Sleep Steward does not quit and still shows "Waiting for approval" after 15 seconds, quit it and
   open it again.
6. **General** shows "Background service running".

To check the service from Terminal (`state = running`; `last exit code = 78: EX_CONFIG` means
macOS refused the new build, start again at step 1):

```bash
launchctl print system/io.github.chanoj.sleepsteward.daemon | grep -E "state|last exit"
```

Builds signed with a Developer ID keep the same signature from one version to the next and do
not need any of this. Replacing an unsigned build with a signed one changes the signature: follow
these steps once, even if the service seems to run (until the next restart it is still the old
one). "Not responding" can show for up to a minute before the service starts.
