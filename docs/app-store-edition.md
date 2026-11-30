# Mac App Store edition

**ClamStop Lite**: a reduced, sandboxed edition built from the same sources as ClamStop. Nothing has been uploaded or submitted
to Apple yet. Both editions are free (decided 2026-11-26): the Store edition brings discovery and
trust (Store search, no download warning), not more features.

## What it does

App Review Guideline 2.4.5 requires the App Sandbox (i) and forbids root helpers (v), so the root
daemon cannot ship. The daemon's state machine (`PowerController`) runs in the app instead, with
sandbox-safe effects (`Sources/ClamStop/Store/`).

| In the Store edition | Left out |
|---|---|
| Sleep on lid close, even with a screen plugged in (`IOPMSleepSystem`) | Hibernation (needs a root-scheduled wake and `hibernatemode`) |
| Stay Awake sessions, screens kept on or not | Staying awake with the lid closed on battery, or without an external screen (`pmset disablesleep`, root) |
| Rules, separate battery settings, safety guards | AI agent hooks (the sandbox cannot write their settings or reach a root service) |
| What keeps my Mac awake, sleep journal and report, diagnostics by e-mail | Watched apps (see below) |
| Menu bar icons, open at login, notifications | Audio pause, screen lock, screen dimming (private API) |
| Help and privacy policy links | Updates (the Store does them), uninstall button, donation and source code links |

- With the lid closed, "stay awake" works only where macOS does it by itself (power adapter and
  external screen): ClamStop Lite then does not force sleep. The interface says so.
- The first-run window is one screen. Nothing is forced until the user chooses "Sleep" there or
  in the settings (`ClamStopSettings.storeEditionFirstLaunch`).
- ClamStop Lite acts only while it runs. macOS releases its assertions if it quits or crashes.
- Settings, state and journal are JSON files in the app's container.

## Build

```bash
scripts/build-appstore.sh
```

It writes `dist/appstore/ClamStop Lite.app` (universal) and a `.pkg`, ad-hoc signed and sandboxed
without certificates, then runs `scripts/verify-appstore.sh`: one executable, no daemon, no
framework, no Sparkle keys, no private framework or command in the binary, sandbox entitlement
only. `dist/ClamStop.app` (full edition) is left alone, and nothing needs installing: open the
app from `dist/appstore/`.

Without `VERSION`, the version comes from the latest `v*` tag. For a release candidate:

```bash
VERSION=1.0.0-rc.1 scripts/build-appstore.sh
```

The app and the package then carry `1.0.0`: `CFBundleShortVersionString` takes numbers only, so
candidates differ by their build number (the number of commits). The App Store workflow has no
version field: tag the commit before running it. Pushing a `v*` tag also starts the full
edition's release workflow, which waits for approval.

| Variable | Use |
|---|---|
| `APPSTORE_IDENTITY` | "Apple Distribution" certificate |
| `APPSTORE_INSTALLER_IDENTITY` | "Mac Installer Distribution" certificate (named "3rd Party Mac Developer Installer" in the keychain) |
| `APPSTORE_PROFILE` | Mac App Store provisioning profile |
| `BUILD_NUMBER` | Higher than the last upload (default: number of commits) |
| `APPSTORE_SANDBOX=0` | Screenshot build: no sandbox (a sandboxed app cannot write images to a folder), compiled with `-DSCREENSHOTS`; never submitted |

### Is Xcode needed?

| Step | Command Line Tools alone? |
|---|---|
| Build, sign, package (`swift`, `codesign`, `productbuild`) | Yes (checked 2026-11-29, ad-hoc; not yet with the distribution certificates) |
| Upload from a Mac | `altool` is **not** in the Command Line Tools (checked). Apple's Transporter app (free, Mac App Store) uploads a `.pkg` without Xcode |
| Upload from CI | `altool`, with the Xcode of the GitHub runner |

**Upload the CI build.** `build-appstore.sh` fills the `DT*` keys of `Info.plist` (Xcode and SDK
versions) only where Xcode is installed; App Store Connect may refuse a package without them (not
tried). `notarytool` is not used: the Store does not notarize.

## CI

- `ci.yml` builds and checks the Store edition (ad-hoc) on every pull request.
- `appstore.yml` (**Actions > App Store > Run workflow**) builds, signs and packages; it uploads
  only when **upload** is ticked. Secrets live in the `appstore` environment, which must require
  a reviewer: each run then waits for an approval. Without secrets the build is ad-hoc and the
  upload is skipped. It never submits for review.

## Tests on a real Mac

- 2026-11-26, spike (`spike/store-sandbox/`), sandbox entitlement only, MacBook Pro M5 Pro,
  macOS 27.2.1: lid notification works; `IOPMSleepSystem` forced sleep in clamshell mode within
  5 s despite other apps' assertions; assertions work; `kPMSetClamshellSleepState` does not hold
  a closed lid on battery; `IOPMSchedulePowerEvent` and `hibernatemode` need root.
- 2026-11-29, the app from `dist/appstore/` (ad-hoc, sandboxed): starts watching the lid, reads
  power source, battery, external screens and thermal level; the list of apps holding sleep off
  and its own log are readable. No sandbox violation in the log at launch.
- 2026-11-29, other processes from the sandbox: `proc_pidpath` works, `proc_listallpids` returns
  nothing, `sysctl KERN_PROC_ALL` lists them, `proc_pid_rusage` is refused. Watched apps need
  processor time, so they are left out.
- 2026-11-29, lid test with the same ad-hoc build, external screen and power adapter plugged in,
  full edition quit, "Sleep, even with a screen plugged in": the app logged the lid closing and
  requested sleep within milliseconds (`IOPMSleepSystem` returned success), the Mac entered
  "Software Sleep" about 5 s later and woke when the lid was opened. No second sleep seen in the
  seconds after the wake (log read about 7 s later).
- **Not verified yet**: the sleep journal, sleep report and notices after a real cycle (the test
  build had no notification permission); lid close on battery; Stay Awake and rules on a real Mac;
  behavior after App Nap (hours idle); open at login; a TestFlight install.

### Testing a release candidate (local build)

Version 1.0.0 is tested on the local sandboxed build, without TestFlight (decided 2026-11-29).
Run these on the candidate, including what already passed on an earlier build.

1. Quit ClamStop (full edition) and any running ClamStop Lite: both editions would act on the lid.
2. Build with the candidate's `VERSION` (see [Build](#build)), then:

   ```bash
   open "dist/appstore/ClamStop Lite.app"
   ```

3. Choose "Sleep, even with a screen plugged in" and allow notifications.

| Test | Expected |
|---|---|
| External screen and power adapter plugged in, close the lid for 30 s | "Software Sleep" with the app's process ID; wakes on lid open, no second sleep |
| Same on battery, without the screen | The Mac sleeps and wakes normally |
| After those cycles | Sleep journal lists lid, sleep and wake; notices arrive |
| Sleep report turned on (Diagnostics tab, off by default), then a sleep of 4 h or more | Sleep report on wake |
| Stay Awake, lid open, then lid closed with screen and adapter | No sleep while the session runs |
| Stay Awake, lid closed on battery | The Mac sleeps: this edition cannot prevent it |
| A rule (external screen or time window) | Applied when its condition changes |
| A night idle, then close the lid | Still sleeps the Mac (App Nap) |
| Open at login, then log out and in | The app starts; turn the setting off afterwards |
| Diagnostics | Report says ClamStop Lite; the e-mail opens prefilled |

After a lid test:

```bash
pmset -g log | grep -E "Entering Sleep" | tail -3
```

When done, quit ClamStop Lite and reopen ClamStop. A local build does not check the distribution
signature, the provisioning profile, installation from the Store or Apple's upload checks.

## Name

The Store edition is **ClamStop Lite**; the full edition stays **ClamStop** (decided 2026-11-29).
Bundle, Finder and menu names come from `STORE_NAME` (`scripts/lib.sh`) and `Edition.appName`. The
strings of the code and the translations keep saying "ClamStop": `scripts/store-strings.py`
renames them in the assembled bundle, English included, and `verify-appstore.sh` checks it. The
executable, the preferences and the web addresses keep "ClamStop".

## Bundle identifier

**`io.github.chanoj.clamstop.appstore`**, distinct from the full edition's
`io.github.chanoj.clamstop` (the default of the build script). Separate preferences, login item and
signature; both can be installed and tested; Sparkle can never touch the Store copy. It cannot be
changed after the first upload.

With its own file name, a copy installed from the Store or TestFlight sits next to
`/Applications/ClamStop.app` (not tried).

## Publication plan

Menu names are those of 2026-11; Apple moves them from time to time. Keep every file and password
in Proton Pass; commit none.

### 0. Before App Store Connect

1. Web pages (in `site/` since 2026-11-30, PR 82; online once the site is published, by the
   release or by hand): `https://chanoj.github.io/ClamStop/privacy/` (privacy policy, the app
   links to it: no data collected, no network use, e-mail reports sent by the user only) and
   `https://chanoj.github.io/ClamStop/help/` (ClamStop Lite help with a contact address: the
   support URL). Neither links to a download or donation page. Check that both answer before
   submitting.
2. Store strings: translated (they ship in the same `.lproj` folders).

### 1. Identifier, certificates, profile (developer.apple.com/account)

1. **Certificates, IDs & Profiles > Identifiers > +** > App IDs > App. Description
   `ClamStop App Store`, Explicit bundle ID `io.github.chanoj.clamstop.appstore`, no capability.
   **Register**.
2. Keychain Access: **Certificate Assistant > Request a Certificate From a Certificate
   Authority…**, **Saved to disk** (as in [signing.md](signing.md)).
3. **Certificates > +** > **Apple Distribution** > upload the request > **Download**, then
   double-click the file (login keychain).
4. Same with **Mac Installer Distribution**.
5. **Profiles > +** > Distribution: **Mac App Store Connect** > profile type **Mac** > the App ID
   of step 1 > the Apple Distribution certificate > name `ClamStop Mac App Store` > **Download**.
6. Keychain Access > **My Certificates**: select both new certificates, **File > Export Items…**,
   `.p12`, name `AppStore.p12`, new password. Save file, password and profile in Proton Pass.

### 2. App record (appstoreconnect.apple.com)

1. **Business**: accept any pending agreement. A free app needs no bank or tax form.
2. **Business > Compliance** (Digital Services Act): the account is a company selling under its
   name, so declare **trader**. Apple then shows an address, phone number and e-mail on the EU
   product page (confirm the phone number to use; ask the accountant or a lawyer if in doubt).
3. **Apps > + > New App**: platform **macOS**; name `ClamStop Lite` (if taken: `ClamStop Lite: Lid Sleep`);
   primary language **English (U.S.)**; the bundle ID above; SKU `clamstop-mac`; **Full Access**.
4. **App Information**: category **Utilities**; content rights: no third-party content; **Age
   Rating**: answer "None" / "No" to every question (result: 4+).
5. **Pricing and Availability**: price **Free**. Countries: all, except **China mainland** unless
   an ICP filing number is obtained (check what App Store Connect asks).
6. **App Privacy**: privacy policy URL (step 0), **Get Started** > **No, we do not collect data
   from this app** > **Publish**.
7. Export compliance: nothing to answer, `Info.plist` has `ITSAppUsesNonExemptEncryption` =
   false (no encryption of its own, no network).

### 3. Upload key and GitHub secrets

1. **Users and Access > Integrations > App Store Connect API > Team Keys > +**: name
   `ClamStop App Store upload`, access **Developer** > **Generate**. Note the Issuer ID and Key ID,
   download the `.p8` (only once).
2. GitHub, `ChanOJ/ClamStop` > **Settings > Environments > New environment** `appstore`:
   **Required reviewers** (yourself); **Deployment branches and tags** > Selected: `main`, `v*`.
   Do this before adding any secret.
3. In the Terminal app (files in `Downloads`; commands without `<` or a pipe prompt for the
   value):

   ```bash
   base64 -i ~/Downloads/AppStore.p12 | gh secret set APPSTORE_CERTIFICATES_P12_BASE64 --repo ChanOJ/ClamStop --env appstore
   ```

   ```bash
   gh secret set APPSTORE_CERTIFICATES_PASSWORD --repo ChanOJ/ClamStop --env appstore
   ```

   ```bash
   base64 -i ~/Downloads/ClamStop_Mac_App_Store.provisionprofile | gh secret set APPSTORE_PROFILE_BASE64 --repo ChanOJ/ClamStop --env appstore
   ```

   ```bash
   base64 -i ~/Downloads/AuthKey_*.p8 | gh secret set APPSTORE_API_KEY_P8_BASE64 --repo ChanOJ/ClamStop --env appstore
   ```

   ```bash
   gh secret set APPSTORE_API_KEY_ID --repo ChanOJ/ClamStop --env appstore
   ```

   ```bash
   gh secret set APPSTORE_API_ISSUER_ID --repo ChanOJ/ClamStop --env appstore
   ```

   With several `AuthKey_*.p8` in `Downloads` (the notarization key), name the new file instead
   of using `*`. Delete the files from `Downloads` once they are in Proton Pass.

### 4. First builds

1. **Actions > App Store > Run workflow** on `main`, **upload** unticked; approve the run. This
   checks the certificates and profile.
2. Run it again with **upload** ticked. Each later upload needs a higher build number (a new
   commit, or the `build_number` field).
3. Wait for App Store Connect to finish processing (**TestFlight** tab; an e-mail reports
   refusals).

Without CI: build with the three `APPSTORE_*` variables, then drop the `.pkg` into Transporter.

### 5. TestFlight (optional)

Not planned for 1.0.0, which is tested on the local build ([above](#testing-a-release-candidate-local-build)).
To check the uploaded build as installed by Apple's tools:

1. **TestFlight > Internal Testing > +**: a group with yourself; add the build.
2. Install it with the TestFlight app. Quit ClamStop first: both would act on the lid.
3. Run the [release candidate tests](#testing-a-release-candidate-local-build) on it.
4. External testers need a short Beta App Review; not required for submission.

### 6. Product page and submission

1. Version page: add the localizations **Chinese (Simplified)**, **Japanese**, **German**,
   **French**, **Spanish (Spain)**; paste the texts of
   [app-store-metadata.md](app-store-metadata.md).
2. Screenshots (1 to 10 per language, 2880 × 1800, no transparency), from the localization
   scripts, then framed:

   ```bash
   APPSTORE_SANDBOX=0 scripts/build-appstore.sh
   ```

   ```bash
   scripts/screenshots.sh --app "dist/appstore/ClamStop Lite.app" --all tmp/store-windows --appearance light --shots "general rules safety awake journal welcome-1"
   ```

   ```bash
   for l in en de es fr ja zh-Hans; do swift scripts/appstore-frames.swift tmp/store-screenshots/$l tmp/store-windows/$l/*.png; done
   ```

   (`scripts/screenshots.sh` and off-screen snapshots arrive with the localization work. The
   screenshot build holds private calls: look at every image, then rebuild without
   `APPSTORE_SANDBOX=0`.)
3. **Support URL**: the Store help page. **Marketing URL**: leave empty (the home page offers the
   full edition and donations). **Copyright**: `2026 MACH 73` (confirm the owner to name).
4. **Build**: select the uploaded build.
5. **App Review Information**: your contact; **Sign-in required** off; notes below.
6. **Version Release**: **Manually release this version**.
7. **Add for Review**, then **Submit for Review**.

## Review notes

Paste into "Notes" (under 4000 bytes):

```text
ClamStop Lite is a menu bar app (no Dock icon). Its icon appears at the top right of the screen.

Purpose: a MacBook connected to an external display stays awake after its lid is closed
("clamshell mode"). People who close the lid expecting sleep find it awake, warm, with a drained
battery. ClamStop Lite puts the Mac to sleep when the lid closes.

User consent: at first launch the user chooses "Sleep, even when a screen is plugged in" or "Do
what macOS does". Nothing is done before that choice, and it can be changed at any time in
Settings. Quitting the app ends its effect.

How to test (a Mac laptop with an external display and power adapter): open ClamStop Lite, choose
"Sleep", close the lid. The Mac goes to sleep within a few seconds. Open the lid or press a key to
wake it. "Stay Awake" in the menu keeps the Mac from sleeping on its own, for a chosen time.

APIs: public IOKit only. Lid state: IOServiceAddInterestNotification on IOPMrootDomain
(kIOPMMessageClamshellStateChange). Sleep: IOPMSleepSystem. Staying awake: IOPMAssertion. "What
Keeps My Mac Awake" reads IOPMCopyAssertionsByProcess.

The app is sandboxed with no other entitlement, runs as the logged-in user, installs no helper,
daemon or extension, and never asks for administrator rights. It does not hibernate the Mac or
change power management settings. "Open at login" is off until the user turns it on
(SMAppService). It has no network access, collects no data and needs no account.
```

## App Review risks

| Guideline | Risk | How the build answers it |
|---|---|---|
| 2.4.5(i) sandbox | None expected | App Sandbox is the only entitlement; no temporary exception |
| 2.4.5(ii) packaging | Low | `productbuild` package, one self-contained bundle, uploaded with Apple's tools |
| 2.4.5(iii) background, login | Low | Login item off by default, user's switch; no process left after quit |
| 2.4.5(iv), (vii) downloads, updates | None | Sparkle not linked, no network |
| 2.4.5(v) root | None | No daemon, no `sudo` instructions anywhere in this edition |
| 2.5.1 public APIs | **Moderate** | Private frameworks removed and checked. Public functions only, but some `IOPMrootDomain` registry keys read (lid state, wake reason, capabilities) are undocumented, as is process path lookup (`libproc`). If refused, remove the wake reason first |
| 2.5.1, forcing sleep | Low to moderate | A reviewer may question it: the notes explain consent and use |
| 2.2 trial versions | Low to moderate | A reviewer may read "Lite" as a demo. The app is complete on its own and names no other version: never describe it as limited |
| 2.3.10, 3.1.1 | None | No donation, download, source code or other-edition mention in app or metadata. Keep it so in the web pages |
| 4.2 minimum functionality | Low | Settings, rules, sessions, journal, diagnostics |
| 5.1.1 privacy | Blocker until step 0 | Policy link in About and in App Store Connect; "Data Not Collected" |
| 5.2.5 Apple trademarks | Low | "Mac" only in descriptive text, not in name or keywords |

A refusal is answered in **App Review** (Resolution Center), with the test steps above.
