# Website

Published at <https://chanoj.github.io/ClamStop/> by `.github/workflows/pages.yml`, which runs
the generator and deploys `site/` (without `src/`) on every push to `main` that touches it.

## Going online

The site has been online since 2026-11-28. On a fork, or after switching it off, publish it with:

1. **Settings > Pages > Build and deployment > Source**: **GitHub Actions**.
2. **Settings > Secrets and variables > Actions > Variables > New repository variable**: name
   `PUBLISH_SITE`, value `true`.
3. **Actions > Pages > Run workflow** on `main`.

Before that, check that a stable release exists (the download buttons point to it). ClamStop Light
is announced as coming later: add its App Store link in `template.html` once it is published.

`help/` is the page behind **Help** in the app, the only web link of the Mac App Store edition:
no download or donation link there, and no mention of another edition.

## Edit

Change `template.html`, `help.html`, `404.html`, `strings/*.json` or `../style.css`, then build
and commit the generated files too:

```bash
python3 site/src/build.py
```

Preview:

```bash
python3 -m http.server 3417 --directory site
```

## Languages

One `strings/<code>.json` per language (`en`, `de`, `es`, `fr`, `ja`, `zh-Hans`): a page and a help
page in `site/<code>/` (English at the root), with the language switcher, `hreflang` links and
sitemap entries. Keys ending in `_html` hold markup. The build fails on a missing or unused key.
The 404 page stays in English. UI names quoted in the texts are those of the app's translations
(`Sources/ClamStop/Localization`).

To add a language, copy `strings/en.json`, translate the values, set `lang.name` (in that
language) and `meta.og_locale`, add it to `scripts/screenshots.sh`, run it, then build.

## Images (`../img/`)

| File | Content |
| --- | --- |
| `settings-<code>-light.png`, `settings-<code>-dark.png` | Settings window, 2x pixels |
| `menu-<code>-light.png`, `menu-<code>-dark.png` | Menu bar menu, 2x pixels (hidden while missing) |
| `og-<code>.png` | Open Graph image (`og.tagline`) |
| `icon-*.png` | Extracted from `Resources/AppIcon.icns` by the build: do not edit |

A missing localized image falls back to the English one. Refresh the settings screenshots and Open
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
