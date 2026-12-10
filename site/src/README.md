# Website

Published at <https://sleepsteward.mach73.eu/> by `.github/workflows/pages.yml`, which runs
the generator and deploys `site/` (without `src/`) from `main`.

Custom domain since 2026-12-10: `sleepsteward.mach73.eu`, a CNAME to `chanoj.github.io` at
Infomaniak (DNS of mach73.eu), verified for the ChanOJ account (TXT
`_github-pages-challenge-ChanOJ.sleepsteward`: keep it) and set in **Settings > Pages > Custom
domain** (no `CNAME` file: the site is deployed by a workflow). GitHub redirects
`chanoj.github.io/SleepSteward/...` to it.

## When it is published

- **At each final release**: `release.yml` runs the Pages workflow once the GitHub Release is
  out (not for release candidates). Before pushing the tag, merge the site changes: texts checked
  against the app, screenshots and Open Graph images refreshed.
- **At any other time**, such as a fix to the site: **Actions > Pages > Run workflow** on `main`.
  Merging alone publishes nothing. Check first that `main` describes nothing unreleased.

## Going online

The site has been online since 2026-11-28. On a fork, or after switching it off, publish it with:

1. **Settings > Pages > Build and deployment > Source**: **GitHub Actions**.
2. **Settings > Secrets and variables > Actions > Variables > New repository variable**: name
   `PUBLISH_SITE`, value `true`.
3. **Actions > Pages > Run workflow** on `main`.

The download buttons point to `releases/latest/download/SleepSteward.dmg`, the fixed-name copy of
the DMG that `scripts/publish-release.sh` uploads with each release. Releases before 2.0.0 have
`ClamStop.dmg` instead: do not publish the site by hand before 2.0.0 is out.

Before that, check that a stable release has this file. The Sleep Steward
Lite button leads to the App Store's home until it is on sale, and the home page leaves out
ClamStop Lite (`LITE_ON_SALE = False`: the template parts between `<!-- lite -->` and
`<!-- /lite -->`; owner's request, 2026-12-09). Once it is on sale: set `LITE_ON_SALE` and `APP_STORE_URL` in
`build.py` to its product page and run the workflow.

`site.js` is the only script of the site (no cookie, nothing sent):

- English is the default address (`/`, `help/`, `privacy/`): it leads to the language last chosen
  in the menu (local storage), else to the browser's, among those of the site. Addresses of a
  language (`fr/`...) are shown as asked.
- The language menu closes on a click elsewhere and on Escape.
- The titles of the home page (`hero.title` and `hero.title.*`) show in turn and stop under the
  pointer; no rotation with reduced motion (no pause button, a deliberate choice). `hero.title` is
  the page's heading, the slogan of `docs/brand.md`: it comes first, and the Open Graph image
  (`og.tagline`) says the same.
- It assembles the contact address of the help and privacy pages: never write that address as such
  in a template or a string. Write `{{@contact}}` alone in a string: it becomes the whole element,
  which `site.js` turns into a link.

`help/` and `privacy/` are the pages behind **Help** and **Privacy Policy** in ClamStop Lite (the
Mac App Store edition), and its App Store support and privacy URLs: no download or donation link
there, no link to the home page or the publisher's site, and no mention of another edition. Help for
Sleep Steward itself is in the questions of the home page.

## Guides

Four pages of Sleep Steward answer one search question each (`docs/brand.md`, section 7b):
`sleep-with-external-monitor/`, `hibernation/`, `lid-closed/` and `ai-agents/`, in every language
and with the same English folder names (`fr/hibernation/`). They are listed in `GUIDES` in
`build.py`, apart from `SUBPAGES` (ClamStop Lite's pages), with the commands of their "without an
app" part, and share one template, `guide.html`: there `{{guide.page.x}}` reads the string
`guide.<folder>.x`. Each guide has an `Article` about the app (`#app` of the home page) and a
`FAQPage` of its three questions as `schema.org` data, and links to the other guides and the
home page. The home page links to them from its footer ("Guides") and from the matching FAQ
answers (`<p class="guide-link">`, left out of the home page's FAQ data).

Facts in a guide come from `docs/macos-behavior.md` only; setting names are the app's, in each
language. To add a guide: an entry in `GUIDES`, its strings in every language (copy the keys of
one guide), its row in `docs/brand.md`, and links from the home page where they fit. Update the date of `privacy.updated` with the
policy.

## Edit

Change `template.html`, `help.html`, `privacy.html`, `guide.html`, `404.html`, `strings/*.json` or
`../style.css`, then build and commit the generated files too:

```bash
python3 site/src/build.py
```

Preview (open it from a phone with the Mac's LAN
address):

```bash
python3 -m http.server 3387 --bind 0.0.0.0 --directory site
```

## Menu animation

The home page shows the open menu, then the settings window (`img/menu-settings-<lang>-*.png`,
an animated PNG), in each language that has captures of the open menu in `src/menu/` (light and dark); the
others show the settings alone. With reduced motion, the settings alone. Refresh with
`scripts/menu-animation.sh` after `scripts/screenshots.sh` (header of the script: how to capture
the menu).

## mach73.eu card

The Sleep Steward card of mach73.eu shows copies of `img/icon-256.png`, `img/settings-{en,fr}-*`
and `img/menu-settings-{en,fr}-*`. Its build (`src/build.py` in ChanOJ/mach73.eu) copies those
that changed from a SleepSteward checkout next to it. When they change on `main`,
`.github/workflows/mach73-images.yml` runs that build and opens a pull request on mach73.eu;
merging it deploys mach73.eu.

It needs the secret `MACH73_TOKEN` in the environment `mach73` (**Settings > Environments**,
deployment branches: `main` only): a fine-grained token with access to ChanOJ/mach73.eu only,
permissions **Contents** and **Pull requests** read and write.

## Texts

Titles, descriptions, headlines and the order of the features come from `docs/brand.md`: change it
first.

## Style

Sizes, spacing and layout follow <https://www.mach73.eu/>, with Sleep Steward's colors (`style.css`).
Texts use the straight apostrophe of the keyboard (`'`): the build also replaces the curly ones of
the taglines taken from the app.

## Search engines

Each page has its canonical address, `hreflang` links and Open Graph tags; the home pages also
describe the app as `schema.org` structured data (version from the latest final release tag,
features, `sameAs` GitHub and the Homebrew tap, author linked to mach73.eu), and the guides as
articles about it. The build also writes, at the root of `sleepsteward.mach73.eu`:

- `sitemap.xml` and `robots.txt`;
- `llms.txt`, the site for AI assistants (llmstxt.org): summary, pages, features and the
  questions of the home page, in English, from the same strings;
- `<INDEXNOW_KEY>.txt`: after each deployment, the Pages job "Notify IndexNow" sends to IndexNow
  (Bing, Yandex, Seznam, Naver, Yep) the addresses of the pages that changed: before deploying,
  the build compares each page of the sitemap with the one online; nothing is sent if none
  changed (IndexNow asks for changed pages only). IndexNow checks that this file is served. The
  key is public by design; to change it, change `INDEXNOW_KEY` in `build.py` (the old file is
  removed by the build). A failure there only warns: the site is already online.

## Languages

One `strings/<code>.json` per language of the app (`en`, `de`, `es`, `fr`, `ja`, `zh-Hans`): a home,
a help and a privacy page and the guides in `site/<code>/` (English at the root), with the language switcher,
`hreflang` links and sitemap entries. Keys ending in `_html` hold markup. The build makes every link that leaves the site open in a new tab: write none of those attributes by hand. The build fails on a missing or unused key.
The 404 page stays in English. UI names quoted in the texts are those of the app's translations
(`Sources/SleepSteward/Localization`).

The lead of the home page and the introduction of the help page are the taglines of the app's
About tab (Sleep Steward and ClamStop Lite): the build reads them from `WelcomeView.swift` and the app's
translations, so they have no entry in `strings/`. After changing them in the app, run the build
and commit the pages.

To add a language, copy `strings/en.json`, translate the values, set `lang.name` (in that
language) and `meta.og_locale`, add it to `scripts/screenshots.sh`, run it, then build.

## Images (`../img/`)

| File | Content |
| --- | --- |
| `settings-<code>-light.png`, `settings-<code>-dark.png` | Settings window, 2x pixels |
| `stay-awake-<code>-*.png`, `safety-<code>-*.png` | Stay Awake and Safety tabs, for the guides (`GUIDES` in `build.py`), 2x pixels |
| `og-<code>.png` | Open Graph image (`og.tagline`) |
| `icon-64.png`, `icon-256.png` | Extracted from `Resources/AppIcon.icns` by the build: do not edit |
| `icon-96.png`, `../favicon.ico` | Favicons: `swift site/src/favicons.swift` after a change of icon |

A missing localized image falls back to the English one. Refresh the settings screenshots (the guides' tabs included) and Open
Graph images in every language with a local build (demonstration settings, no Screen Recording
permission, nothing shown on screen), then build the pages again:

```bash
scripts/build-app.sh
```

```bash
scripts/screenshots.sh
```

After a change of icon, `swift site/src/og-image.swift <code>` redraws one Open Graph image (the
icons themselves are refreshed by each deployment).
