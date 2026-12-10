#!/usr/bin/env python3
"""Builds the website from one template and one strings file per language.

Standard library only. Run from anywhere:

    python3 site/src/build.py

Reads site/src/{template,help,privacy,guide,404}.html and site/src/strings/<lang>.json, writes
site/index.html, site/<lang>/index.html, the help and privacy pages of each language (help/,
privacy/), the guides of each language (one folder per entry of GUIDES), site/404.html,
site/sitemap.xml and site/robots.txt, and extracts the icons of site/img/ from
Resources/AppIcon.icns. See site/src/README.md.
"""

import html
import json
import re
import struct
import subprocess
import sys
from pathlib import Path

SRC = Path(__file__).resolve().parent
SITE = SRC.parent
ICNS = SITE.parent / "Resources" / "AppIcon.icns"
APP_SOURCES = SITE.parent / "Sources" / "SleepSteward"
# The tagline of the app's About tab: one for Sleep Steward, one for ClamStop Lite.
ABOUT_VIEW = APP_SOURCES / "WelcomeView.swift"
ABOUT_TAGLINES = re.compile(
    r'Text\(Edition\.current\.hasBackgroundService\s*\?\s*"([^"\\]+)"\s*:\s*"([^"\\]+)"\)')

BASE_URL = "https://sleepsteward.mach73.eu/"
BASE_PATH = "/"
REPO_URL = "https://github.com/ChanOJ/SleepSteward"
DEFAULT_LANG = "en"
# Stripe Payment Link, same as Links.donation in the app and the link in README.md.
DONATION_URL = "https://buy.stripe.com/9B600j1BrbSu2p9bCL6J200"
# ClamStop Lite on the Mac App Store. Placeholder (the store's home) until it is on sale: put the
# product page here then, build, and run the Pages workflow.
APP_STORE_URL = "https://apps.apple.com/"
# The home page leaves out ClamStop Lite (template parts between <!-- lite --> and <!-- /lite -->)
# until it is on sale (owner's request, 2026-12-09); its help and privacy pages stay online, as
# the App Store listing links to them. Set to True with APP_STORE_URL, build, and run Pages.
LITE_ON_SALE = False
LITE_PART = re.compile(r"<!-- lite -->.*?<!-- /lite -->\n?", re.S)
# Contact of the help and privacy pages, same as Links.reportEmail in the app. Never written as
# such in a page: see obfuscated_email.
CONTACT_EMAIL = "sleepsteward@mach73.eu"
PUBLISHER_URL = "https://www.mach73.eu/"
# The author's Person on the publisher's site (its home page data), same as the mach73.eu card.
AUTHOR_ID = "https://www.mach73.eu/#charles"
# Other pages about the app, for search engines and AI assistants (schema.org sameAs).
SAME_AS = (REPO_URL, "https://github.com/ChanOJ/homebrew-tap")
# IndexNow (Bing, Yandex, Seznam...): the Pages workflow sends the sitemap's addresses after each
# deployment, and the engines check that this key is served at the root, in <key>.txt. Public by
# design: anyone may read it, it only proves that the site asked.
INDEXNOW_KEY = "29aaca1703d45e53552c891ca0976768"
# Features of the home page, in its order, for the app's schema.org featureList.
FEATURES = ("clamshell", "hibernate", "awake", "agents", "rules", "safety", "journal", "menu",
            "private")
FINAL_TAG = re.compile(r"v(\d+)\.(\d+)\.(\d+)")
# Pages every language has: the home page ("") and one folder per template of this name. These
# are ClamStop Lite's help and privacy pages (App Store rules: no download, no home page link).
SUBPAGES = ("help", "privacy")
# Guides of Sleep Steward (docs/brand.md, section 7b): one question each, every language, one
# shared template (guide.html, whose {{guide.page.x}} reads the string guide.<folder>.x). Folder
# -> the commands of its "without an app" part (the same in every language), and its screenshot
# (img/<name>-<lang>-<appearance>.png, from scripts/screenshots.sh).
GUIDES = {
    "sleep-with-external-monitor": ("pmset sleepnow", "settings"),
    "hibernation": ("sudo pmset -a hibernatemode 25\nsudo pmset -a hibernatemode 3", "settings"),
    "lid-closed": ("sudo pmset -a disablesleep 1\nsudo pmset -a disablesleep 0", "safety"),
    "ai-agents": ("caffeinate -i claude", "stay-awake"),
}
# The day the guides went online, for their schema.org data.
GUIDES_PUBLISHED = "2026-12-10"
# Strings of each guide that build.py reads itself (the others are in guide.html).
GUIDE_DATA_STRINGS = ("h1", "meta.description", "link", "shot.alt", "shot.caption",
                      *(f"q{n}.{qa}" for n in (1, 2, 3) for qa in "qa"))
# A paragraph of a home page FAQ answer that links to a guide: not part of the answer's data.
GUIDE_LINK = re.compile(r'<p class="guide-link">.*?</p>', re.S)

# Pixel size of the PNG to extract -> icns entry that holds it.
ICONS = {64: b"ic12", 256: b"ic08"}

# The opening tag of a link that leaves the site.
EXTERNAL_LINK = re.compile(rf'<a\b(?=[^>]*\shref="https?://(?!{re.escape(BASE_URL.split("://")[1])}))[^>]*')
# The site writes the apostrophe of the keyboard, also where the app writes a curly one.
STRAIGHT_APOSTROPHES = str.maketrans({"\u2018": "'", "\u2019": "'"})
PLACEHOLDER = re.compile(r"\{\{\s*([\w.@-]+)\s*\}\}")
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def fail(message):
    sys.exit(f"build.py: {message}")


def extract_icons():
    data = ICNS.read_bytes()
    if data[:4] != b"icns":
        fail(f"{ICNS} is not an icns file")
    entries, offset = {}, 8
    while offset + 8 <= len(data):
        kind = data[offset:offset + 4]
        length = struct.unpack(">I", data[offset + 4:offset + 8])[0]
        if length < 8:
            fail(f"{ICNS} is damaged")
        entries[kind] = data[offset + 8:offset + length]
        offset += length
    for size, kind in ICONS.items():
        png = entries.get(kind, b"")
        if not png.startswith(PNG_SIGNATURE):
            fail(f"{ICNS} has no PNG entry {kind.decode()} ({size} px)")
        (SITE / "img" / f"icon-{size}.png").write_bytes(png)


def about_taglines(lang):
    """The page strings taken from the app, so that both always say the same: the lead of the home
    page (Sleep Steward) and the introduction of the help page (ClamStop Lite)."""
    found = ABOUT_TAGLINES.findall(ABOUT_VIEW.read_text(encoding="utf-8"))
    if len(found) != 1:
        fail(f"the About taglines were not found in {ABOUT_VIEW}: update ABOUT_TAGLINES")
    taglines = found[0]
    if lang != DEFAULT_LANG:
        table = APP_SOURCES / "Localization" / f"{lang}.lproj" / "Localizable.strings"
        translations = dict(re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";',
                                       table.read_text(encoding="utf-8"), re.MULTILINE))
        missing = [text for text in taglines if text not in translations]
        if missing:
            fail(f"{table} has no translation of: {missing[0]}")
        taglines = [translations[text] for text in taglines]
    return dict(zip(("hero.lead", "help.intro"), taglines))


def png_size(path):
    header = path.read_bytes()[:24]
    if not header.startswith(PNG_SIGNATURE):
        fail(f"{path} is not a PNG file")
    return struct.unpack(">II", header[16:24])


def localized_image(name, lang, suffix="", fallback=True):
    """Path (relative to site/) of img/<name>-<lang><suffix>.png, else the English one (unless
    fallback is False), else None."""
    for code in (lang, DEFAULT_LANG) if fallback else (lang,):
        path = f"img/{name}-{code}{suffix}.png"
        if (SITE / path).is_file():
            return path
    return None


def screenshot(name, lang, prefix, alt, caption, fallback=True, still=None):
    """A <figure> that follows the color scheme, or nothing while the screenshots are missing.

    still: for an animated image, the image shown instead when the visitor asks for reduced motion.
    """
    light = localized_image(name, lang, "-light", fallback)
    dark = localized_image(name, lang, "-dark", fallback)
    if not light or not dark:
        return ""

    def source(media, path):
        # Screenshots are taken on a Retina display: shown at half their pixel size.
        width, height = (value // 2 for value in png_size(SITE / path))
        return f'    <source media="{media}" srcset="{prefix}{path}" width="{width}" height="{height}">\n'

    sources = ""
    if still:
        reduced = "(prefers-reduced-motion: reduce)"
        sources += source(f"{reduced} and (prefers-color-scheme: dark)",
                          localized_image(still, lang, "-dark"))
        sources += source(reduced, localized_image(still, lang, "-light"))
    sources += source("(prefers-color-scheme: dark)", dark)
    width, height = (value // 2 for value in png_size(SITE / light))
    return (
        f'<figure class="shot shot-{name}">\n'
        f"  <picture>\n"
        f"{sources}"
        f'    <img src="{prefix}{light}" width="{width}" height="{height}" '
        f'alt="{html.escape(alt)}">\n'
        f"  </picture>\n"
        f"  <figcaption>{html.escape(caption)}</figcaption>\n"
        f"</figure>"
    )


def page_path(lang):
    return "" if lang == DEFAULT_LANG else f"{lang}/"


def language_links(languages, page=""):
    """`page`: the folder of the page below each language ("", "help/" or "privacy/")."""
    links = [
        f'<link rel="alternate" hreflang="{code}" href="{BASE_URL}{page_path(code)}{page}">'
        for code in languages
    ]
    links.append(f'<link rel="alternate" hreflang="x-default" href="{BASE_URL}{page}">')
    return "\n  ".join(links)


def obfuscated_email(email, at, dot):
    """Reversed parts of an address, assembled in the browser by site/site.js; spelled out for
    pages shown without scripts."""
    user, domain = email.split("@")
    spelled = email.replace("@", f" ({at}) ").replace(".", f" ({dot}) ")
    return (
        f'<span class="mail" data-user="{html.escape(user[::-1])}" '
        f'data-domain="{html.escape(domain[::-1])}">{html.escape(spelled)}</span>'
    )


FAQ_SECTION = re.compile(r'<section id="faq".*?</section>', re.S)
FAQ_ITEM = re.compile(r"<details>\s*<summary>(.*?)</summary>(.*?)</details>", re.S)
INLINE_TAG = re.compile(r"</?(?:a|strong|em|code|span)\b[^>]*>")
TAG = re.compile(r"<[^>]+>")


def plain_text(markup):
    """Inline tags vanish (no space added inside Japanese or Chinese text); block tags such as
    paragraphs and list items become a space."""
    return " ".join(html.unescape(TAG.sub(" ", INLINE_TAG.sub("", markup))).split())


def faq_entries(template, strings, variables):
    """Questions and answers of the home page, as plain text, for the FAQPage data."""
    section = FAQ_SECTION.search(template)
    if not section:
        fail("template.html: no FAQ section")
    rendered = GUIDE_LINK.sub("", render(section.group(0), strings, variables, set()))
    return [(plain_text(q), plain_text(a)) for q, a in FAQ_ITEM.findall(rendered)]


def faq_page(lang, faq, about):
    return {
        "@type": "FAQPage",
        "inLanguage": lang,
        "about": {"@id": about},
        "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}}
            for q, a in faq
        ],
    }


def json_ld(data):
    # Inside a <script> element: no "<" may close it.
    return json.dumps(data, ensure_ascii=False).replace("<", "\\u003c")


def released_version():
    """The latest final release (tag vX.Y.Z, not a release candidate), or None without tags (a
    shallow clone): the site is published after each final release (release.yml)."""
    try:
        tags = subprocess.run(["git", "tag", "--list", "v*"], cwd=SITE.parent, capture_output=True,
                              text=True, check=True).stdout.split()
    except (OSError, subprocess.CalledProcessError):
        return None
    versions = [tuple(map(int, m.groups())) for t in tags if (m := FINAL_TAG.fullmatch(t))]
    return ".".join(map(str, max(versions))) if versions else None


def structured_data(strings, lang, variables, screenshot_path, faq, version):
    """The app and its questions described for search engines and AI assistants (schema.org),
    on the home pages. No rating: there is none to report."""
    app = {
        "@type": "SoftwareApplication",
        "@id": f"{BASE_URL}#app",
        "name": "Sleep Steward",
        # The name until 2026-12-09: links and posts about ClamStop are about this app.
        "alternateName": "ClamStop",
        "description": strings["meta.description"],
        "url": variables["@url"],
        "inLanguage": lang,
        "applicationCategory": "UtilitiesApplication",
        "operatingSystem": "macOS 14 or later",
        "isAccessibleForFree": True,
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "EUR"},
        "downloadUrl": variables["@download"],
        "license": f"{REPO_URL}/blob/main/LICENSE",
        "image": f"{BASE_URL}img/icon-256.png",
        "featureList": [strings[f"features.{name}.title"] for name in FEATURES],
        "sameAs": list(SAME_AS),
        "author": {"@id": AUTHOR_ID},
        "publisher": {"@type": "Organization", "name": "MACH 73", "url": PUBLISHER_URL},
    }
    if version:
        app["softwareVersion"] = version
    if screenshot_path:
        app["screenshot"] = f"{BASE_URL}{screenshot_path}"
    data = {"@context": "https://schema.org", "@graph": [app, faq_page(lang, faq, app["@id"])]}
    return json_ld(data)


def guide_data(strings, lang, name, url, image):
    """A guide for search engines and AI assistants: an article about the app (described on the
    home page, `#app`), and its three questions."""
    key = f"guide.{name}."
    article = {
        "@type": "Article",
        "@id": f"{url}#article",
        "headline": strings[key + "h1"],
        "description": strings[key + "meta.description"],
        "inLanguage": lang,
        "url": url,
        "mainEntityOfPage": url,
        "image": image,
        "datePublished": GUIDES_PUBLISHED,
        "about": {"@id": f"{BASE_URL}#app"},
        "author": {"@type": "Organization", "name": "MACH 73", "url": PUBLISHER_URL},
        "publisher": {"@type": "Organization", "name": "MACH 73", "url": PUBLISHER_URL},
    }
    faq = [(strings[f"{key}q{n}.q"], strings[f"{key}q{n}.a"]) for n in (1, 2, 3)]
    return json_ld({"@context": "https://schema.org",
                    "@graph": [article, faq_page(lang, faq, f"{BASE_URL}#app")]})


def guide_links(strings, prefix, current=None):
    """The list of guides, but `current`; `prefix`: the path to the language's home page."""
    items = [
        f'<li><a href="{prefix}{name}/">{html.escape(strings[f"guide.{name}.link"])}</a></li>'
        for name in GUIDES if name != current
    ]
    return f'<ul>{"".join(items)}</ul>'


def language_switcher(languages, current, prefix, page=""):
    """`prefix`: the relative path from the current page to the root of the site."""
    if len(languages) < 2:
        return ""
    items = []
    for code, strings in languages.items():
        active = ' aria-current="page"' if code == current else ""
        href = f"{prefix}{page_path(code)}{page}" or "./"
        items.append(
            f'<li><a href="{href}" lang="{code}" hreflang="{code}"{active}>'
            f'{html.escape(strings["lang.name"])}</a></li>'
        )
    label = html.escape(languages[current]["lang.switcher"])
    # A drop-down that opens without a script; site.js closes it and remembers the choice.
    return (
        f'<nav class="languages" aria-label="{label}"><details>'
        f'<summary>{html.escape(languages[current]["lang.name"])}</summary>'
        f'<ul>{"".join(items)}</ul></details></nav>'
    )


def render(template, strings, variables, used):
    """Replaces {{key}}: `@name` is a computed value, anything else a translated string.

    Strings are escaped, except keys ending in `_html`, which may hold markup and `{{@name}}`.
    """
    def replace(match):
        key = match.group(1)
        if key.startswith("@"):
            if key not in variables:
                fail(f"unknown variable {key}")
            return variables[key]
        if key not in strings:
            fail(f"{variables['@lang']}: missing string {key}")
        used.add(key)
        if key.endswith("_html"):
            return render(strings[key], strings, variables, used)
        return html.escape(strings[key])

    return PLACEHOLDER.sub(replace, template)


def open_external_links_apart(page):
    """Links that leave the site open in a new tab, whether they come from a template or from a
    translated string."""
    return EXTERNAL_LINK.sub(r'\g<0> target="_blank" rel="noopener noreferrer"', page)


def check_markup(page, folder):
    """A value holding markup (the contact address) put inside an attribute would show as text."""
    if broken := re.search(r'="[^"<>]*<', page):
        fail(f"markup inside an attribute in a page of {folder}: {page[broken.start():][:80]}")


def check_local_files(page, folder):
    for target in re.findall(r'(?:src|href|srcset)="([^"#:]+)"', page):
        path = SITE / target[len(BASE_PATH):] if target.startswith(BASE_PATH) else folder / target
        if path.is_dir():
            path /= "index.html"
        if not path.is_file():
            fail(f"broken link {target} in a page of {folder}")


def llms_txt(strings, faq, version):
    """The site for AI assistants (llmstxt.org): what the app is, its pages and its questions, in
    English plain text, from the same strings as the home page."""
    released = f" Current version: {version}." if version else ""
    lines = [
        "# Sleep Steward", "",
        f"> {strings['meta.description']}", "",
        f"{strings['meta.title']}. Free and open source (MIT), for macOS 14 or later, by MACH 73."
        f" Formerly named ClamStop.{released}", "",
        "## Pages", "",
        f"- [Home page]({BASE_URL}): what the app does, install, questions and answers",
        *(f"- [{strings[f'guide.{name}.h1']}]({BASE_URL}{name}/): "
          f"{strings[f'guide.{name}.meta.description']}" for name in GUIDES),
        f"- [Source code and releases]({REPO_URL})",
        f"- [Homebrew tap]({SAME_AS[1]}): brew install --cask chanoj/tap/sleep-steward", "",
        "## Features", "",
        *(f"- {strings[f'features.{name}.title']}: {plain_text(strings[f'features.{name}.text'])}"
          for name in FEATURES), "",
        "## Questions and answers", "",
    ]
    for question, answer in faq:
        lines += [f"### {question}", "", answer, ""]
    return "\n".join(lines)


def sitemap(languages):
    urls = []
    for page in ("", *(f"{name}/" for name in (*SUBPAGES, *GUIDES))):
        for code in languages:
            alternates = "".join(
                f'\n    <xhtml:link rel="alternate" hreflang="{other}" '
                f'href="{BASE_URL}{page_path(other)}{page}"/>'
                for other in languages
            )
            urls.append(
                f"  <url>\n    <loc>{BASE_URL}{page_path(code)}{page}</loc>{alternates}\n  </url>"
            )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"\n'
        '        xmlns:xhtml="http://www.w3.org/1999/xhtml">\n'
        + "\n".join(urls)
        + "\n</urlset>\n"
    )


def main():
    languages = {
        path.stem: json.loads(path.read_text(encoding="utf-8"))
        for path in sorted((SRC / "strings").glob("*.json"))
    }
    if DEFAULT_LANG not in languages:
        fail(f"strings/{DEFAULT_LANG}.json is missing")
    # English first in the switcher and the sitemap.
    languages = {DEFAULT_LANG: languages.pop(DEFAULT_LANG), **languages}

    for lang, strings in languages.items():
        taken = about_taglines(lang)
        if duplicated := taken.keys() & strings.keys():
            fail(f"{lang}: {', '.join(sorted(duplicated))} comes from the app, remove it")
        strings.update(taken)
        for key, value in strings.items():
            strings[key] = value.translate(STRAIGHT_APOSTROPHES)

    extract_icons()
    template = (SRC / "template.html").read_text(encoding="utf-8")
    not_found = (SRC / "404.html").read_text(encoding="utf-8")
    subpages = {name: (SRC / f"{name}.html").read_text(encoding="utf-8") for name in SUBPAGES}
    guide_template = (SRC / "guide.html").read_text(encoding="utf-8")

    version = released_version()
    written = []
    for lang, strings in languages.items():
        for name in GUIDES:
            for part in GUIDE_DATA_STRINGS:
                if f"guide.{name}.{part}" not in strings:
                    fail(f"{lang}: missing string guide.{name}.{part}")
        prefix = "" if lang == DEFAULT_LANG else "../"
        og_image = localized_image("og", lang)
        if not og_image:
            fail("img/og-en.png is missing: run swift site/src/og-image.swift")
        og_width, og_height = png_size(SITE / og_image)
        variables = {
            "@lang": lang,
            "@prefix": prefix,
            "@base_path": BASE_PATH,
            "@repo": REPO_URL,
            # The fixed-name asset of scripts/publish-release.sh (every release since 1.1.0).
            "@download": f"{REPO_URL}/releases/latest/download/SleepSteward.dmg",
            "@releases": f"{REPO_URL}/releases",
            "@donation": DONATION_URL,
            "@contact": obfuscated_email(CONTACT_EMAIL, strings["mail.at"], strings["mail.dot"]),
            "@appstore": APP_STORE_URL,
            # The publisher's site is in French and English.
            "@publisher": f"{PUBLISHER_URL}{'fr' if lang == 'fr' else 'en'}/",
            "@url": f"{BASE_URL}{page_path(lang)}",
            "@og_image": f"{BASE_URL}{og_image}",
            "@og_width": str(og_width),
            "@og_height": str(og_height),
            "@hreflang": language_links(languages),
            "@switcher": language_switcher(languages, lang, prefix),
            "@guides": guide_links(strings, ""),
        }
        # The menu, then the settings, as an animated PNG (img/menu-settings-<lang>-*.png, made by
        # scripts/menu-animation.sh from a capture of the open menu in that language); the
        # settings alone in a language without that capture.
        variables["@shot_settings"] = screenshot(
            "menu-settings", lang, prefix, strings["shot.menu.alt"], strings["shot.settings.caption"],
            fallback=False, still="settings",
        ) or screenshot(
            "settings", lang, prefix, strings["shot.settings.alt"], strings["shot.settings.caption"]
        )
        variables["@structured_data"] = structured_data(
            strings, lang, variables, localized_image("settings", lang, "-light"),
            faq_entries(template, strings, variables), version,
        )
        if lang == DEFAULT_LANG:
            llms = llms_txt(strings, faq_entries(template, strings, variables), version)

        used = {"lang.name", "lang.switcher", "og.tagline",
                "shot.settings.alt", "shot.settings.caption", "shot.menu.alt", "mail.at", "mail.dot"}
        page = render(template, strings, variables, used)
        page = LITE_PART.sub("", page) if not LITE_ON_SALE else page.replace("<!-- lite -->", "").replace("<!-- /lite -->", "")
        pages = {"index.html": page}
        # GitHub Pages serves a single 404.html, from the root of the site.
        error_page = render(not_found, strings, variables, used)
        if lang == DEFAULT_LANG:
            pages["404.html"] = error_page

        sub_rendered = {}
        for name, source in subpages.items():
            page_variables = variables | {
                "@prefix": f"{prefix}../",
                "@url": f"{BASE_URL}{page_path(lang)}{name}/",
                "@hreflang": language_links(languages, f"{name}/"),
                "@switcher": language_switcher(languages, lang, f"{prefix}../", f"{name}/"),
            }
            sub_rendered[name] = render(source, strings, page_variables, used)
        for name, (command, shot) in GUIDES.items():
            url = f"{BASE_URL}{page_path(lang)}{name}/"
            page_variables = variables | {
                "@prefix": f"{prefix}../",
                "@url": url,
                "@hreflang": language_links(languages, f"{name}/"),
                "@switcher": language_switcher(languages, lang, f"{prefix}../", f"{name}/"),
                "@command": html.escape(command),
                "@other_guides": guide_links(strings, "../", name),
                "@structured_data": guide_data(strings, lang, name, url, variables["@og_image"]),
                "@shot": screenshot(shot, lang, f"{prefix}../", strings[f"guide.{name}.shot.alt"],
                                    strings[f"guide.{name}.shot.caption"]),
            }
            used.update(f"guide.{name}.{part}" for part in GUIDE_DATA_STRINGS)
            source = guide_template.replace("{{guide.page.", f"{{{{guide.{name}.")
            sub_rendered[name] = render(source, strings, page_variables, used)

        unused = set(strings) - used
        if unused:
            fail(f"{lang}: unused strings {', '.join(sorted(unused))}")

        folder = SITE / page_path(lang)
        folder.mkdir(exist_ok=True)
        for name, content in pages.items():
            content = open_external_links_apart(content)
            written.append((content, folder))
            (folder / name).write_text(content, encoding="utf-8")
        for name, content in sub_rendered.items():
            content = open_external_links_apart(content)
            subfolder = folder / name
            subfolder.mkdir(exist_ok=True)
            written.append((content, subfolder))
            (subfolder / "index.html").write_text(content, encoding="utf-8")
        print(f"{lang}: {(folder / 'index.html').relative_to(SITE.parent)}")

    (SITE / "sitemap.xml").write_text(sitemap(languages), encoding="utf-8")
    (SITE / "llms.txt").write_text(llms, encoding="utf-8")
    # One key file only: an older one would still prove the site's requests.
    for old in SITE.glob("*.txt"):
        if re.fullmatch(r"[0-9a-f]{32}", old.stem) and old.stem != INDEXNOW_KEY:
            old.unlink()
    (SITE / f"{INDEXNOW_KEY}.txt").write_text(INDEXNOW_KEY, encoding="utf-8")
    (SITE / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\n\nSitemap: {BASE_URL}sitemap.xml\n", encoding="utf-8"
    )
    # Checked last: pages link to each other.
    for content, folder in written:
        check_markup(content, folder)
        check_local_files(content, folder)


if __name__ == "__main__":
    main()
