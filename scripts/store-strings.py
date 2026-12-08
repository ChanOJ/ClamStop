#!/usr/bin/env python3
"""Renames the app in the string tables of an assembled Mac App Store bundle.

    scripts/store-strings.py <Contents/Resources> <SwiftPM scratch folder>
    scripts/store-strings.py --check <Contents/Resources>

The sources and the translations say "Sleep Steward" (full edition); the Store edition is still
"ClamStop Lite" until Apple approves the rename. The first form rewrites the values of every
.strings and .stringsdict file of the bundle, and adds an entry for each string of the code that
names the app and has none (English has no table: its keys are the strings). The compiler lists
those keys in the `.stringsdata` files of the scratch folder (`-emit-localized-strings`, see
scripts/build-app.sh). The second form fails if a value still holds the full edition's name.
"""

import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"

# Not the executables nor the bundle's file name. A German compound ("Sleep-Steward-Menü") takes a
# second hyphen ("ClamStop-Lite-Menü").
OLD_NAME = re.compile(r"Sleep[ -]Steward(?!Daemon|\.app)(-(?=\w))?")


def fail(message):
    sys.exit(f"store-strings.py: {message}")


def rename(value):
    """A string, or the strings of a plural entry, with the Store name."""
    if isinstance(value, str):
        return OLD_NAME.sub(lambda match: "ClamStop-Lite-" if match.group(1) else "ClamStop Lite", value)

    if isinstance(value, dict):
        return {key: rename(item) for key, item in value.items()}
    return value


def read(path):
    result = subprocess.run(["plutil", "-convert", "xml1", "-o", "-", str(path)], capture_output=True)
    if result.returncode != 0:
        fail(f"{path}: {result.stdout.decode().strip()}")
    return plistlib.loads(result.stdout)


def tables(resources):
    for pattern in ("*.lproj/*.strings", "*.lproj/*.stringsdict"):
        yield from sorted(resources.glob(pattern))


def keys_naming_the_app(scratch):
    keys = set()
    for path in scratch.rglob("*.stringsdata"):
        data = json.loads(path.read_text(encoding="utf-8"))
        source = Path(data.get("source", ""))
        if not source.is_file() or SOURCES not in source.parents:
            continue
        for entry in data.get("tables", {}).get("Localizable", []):
            if OLD_NAME.search(entry["key"]):
                keys.add(entry["key"])
    if not keys:
        fail(f"the compiler listed no string naming the app under {scratch} (remove it and build again)")
    return keys


def write(path, table):
    # An XML property list is a valid .strings file.
    path.write_bytes(plistlib.dumps(table))


def main(arguments):
    if len(arguments) == 2 and arguments[0] == "--check":
        resources = Path(arguments[1])
        if not (resources / "en.lproj" / "Localizable.strings").is_file():
            fail("no English table: the app was not renamed")
        for path in tables(resources):
            for key, value in read(path).items():
                if rename(value) != value:
                    fail(f"{path.relative_to(resources)}: old name in the value of {key!r}")
        return
    if len(arguments) != 2:
        fail("usage: store-strings.py <Resources> <scratch> | --check <Resources>")
    resources, scratch = Path(arguments[0]), Path(arguments[1])
    keys = keys_naming_the_app(scratch)
    (resources / "en.lproj").mkdir(exist_ok=True)
    for folder in sorted(resources.glob("*.lproj")):
        strings = folder / "Localizable.strings"
        table = read(strings) if strings.is_file() else {}
        for key in keys:
            table.setdefault(key, key)
        write(strings, table)
    for path in tables(resources):
        write(path, rename(read(path)))


if __name__ == "__main__":
    main(sys.argv[1:])
