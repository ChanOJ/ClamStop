#!/usr/bin/env python3
"""Prints docs/release-notes/<version>.md as HTML for the Sparkle update window (make-appcast.sh).

Only what the release notes use: "## " headings, "- " lists, paragraphs, **bold**, `code` and
[links](url). Sparkle shows the result in a web view: the style follows the system font and the
light or dark appearance.

Usage: scripts/release-notes-html.py docs/release-notes/2.0.0.md
"""
import html
import re
import sys

STYLE = (
    "<style>:root{color-scheme:light dark}"
    "body{font:13px -apple-system,sans-serif;margin:0}"
    "h3{font-size:13px;margin:0.8em 0 0.4em}h3:first-child{margin-top:0}"
    "ul{margin:0;padding-left:1.3em}li{margin:0.25em 0}p{margin:0.6em 0}"
    "code{font:12px ui-monospace,monospace}</style>"
)


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    return re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)",
                  lambda m: f'<a href="{html.escape(m.group(2))}">{m.group(1)}</a>', text)


def convert(markdown):
    out, in_list, paragraph = [], False, []

    def flush():
        nonlocal in_list
        if paragraph:
            out.append(f"<p>{inline(' '.join(paragraph))}</p>")
            paragraph.clear()
        if in_list:
            out.append("</ul>")
            in_list = False

    for line in markdown.splitlines():
        stripped = line.strip()
        if not stripped:
            flush()
        elif stripped.startswith("#"):
            flush()
            out.append(f"<h3>{inline(stripped.lstrip('#').strip())}</h3>")
        elif stripped.startswith("- "):
            if paragraph:
                flush()
            if not in_list:
                out.append("<ul>")
                in_list = True
            out.append(f"<li>{inline(stripped[2:])}</li>")
        elif in_list and line.startswith(" ") and out[-1].endswith("</li>"):
            # A list item continued on the next line.
            out[-1] = out[-1][:-5] + " " + inline(stripped) + "</li>"
        else:
            paragraph.append(stripped)
    flush()
    return STYLE + "".join(out)


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as file:
        result = convert(file.read())
    # The feed puts it in a CDATA section.
    if "]]>" in result:
        sys.exit("release notes must not contain ]]>")
    print(result)
