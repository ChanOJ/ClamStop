#!/usr/bin/env python3
"""Checks that the translations match the strings of the code.

    scripts/localization.py           report missing, unused and broken translations
    scripts/localization.py --keys    print the keys of the code
    scripts/localization.py --warn-incomplete
                                      missing and unused translations only warn; broken ones fail

The keys are the English strings themselves. They are not guessed from the sources: the Swift
compiler writes them (`.stringsdata` files) for every `Text("…")`, `String(localized:)` and
`LocalizedStringKey`, with the format specifiers the app looks up. A string handed to the UI as a
plain `String` is invisible to it, and to the app: wrap it in `String(localized:)`.

Needs macOS (`swift`, `plutil`). Builds into .build/localization, apart from the other builds.
"""

import json
import os
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Sources"
LOCALIZATION = SOURCES / "SleepSteward" / "Localization"
SCRATCH = ROOT / ".build" / "localization"
# English needs no table (the keys are the strings), only its plurals.
DEVELOPMENT = "en"
LANGUAGES = ["de", "es", "fr", "ja", "zh-Hans"]
# Keys whose count can be 1: they need the plural forms of these languages in .stringsdict.
PLURAL_LANGUAGES = ["de", "en", "es", "fr"]

SPECIFIER = re.compile(r"%(?:(\d+)\$)?(lld|llu|ld|d|@|%|#@(\w+)@)")


def fail(message):
    sys.exit(f"localization.py: {message}")


def extract_keys(options):
    output = SCRATCH / "stringsdata"
    output.mkdir(parents=True, exist_ok=True)
    command = ["swift", "build", "--force-resolved-versions", "--scratch-path", str(SCRATCH),
               *options]
    for flag in ("-emit-localized-strings", "-emit-localized-strings-path", str(output)):
        command += ["-Xswiftc", flag]
    build = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    if build.returncode != 0:
        fail(f"the build failed\n{build.stdout}{build.stderr}")
    # SwiftPM's build systems put the files in the folder above or next to the object files.
    keys, files = {}, 0
    for path in SCRATCH.rglob("*.stringsdata"):
        data = json.loads(path.read_text(encoding="utf-8"))
        source = Path(data.get("source", ""))
        # Dependencies, and files removed since an earlier build, are not ours.
        if not source.is_file() or SOURCES not in source.parents:
            continue
        files += 1
        for table, entries in data.get("tables", {}).items():
            if table != "Localizable":
                fail(f"{source.name}: unexpected table {table}")
            for entry in entries:
                keys.setdefault(entry["key"], source.name)
    if not files or not keys:
        fail("the compiler wrote no keys")
    return keys


def read_plist(path):
    """A .strings or .stringsdict file as a dictionary."""
    result = subprocess.run(["plutil", "-convert", "xml1", "-o", "-", str(path)], capture_output=True)
    if result.returncode != 0:
        fail(f"{path.relative_to(ROOT)}: {result.stdout.decode().strip()}")
    return plistlib.loads(result.stdout)


def duplicates(path):
    """plutil silently keeps one of two entries with the same key."""
    seen, repeated = set(), []
    for key in re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', path.read_text(encoding="utf-8"), re.M):
        if key in seen:
            repeated.append(key)
        seen.add(key)
    return repeated


def arguments(text):
    """{position: type} of a format string, `%%` left out."""
    result, following = {}, 1
    for match in SPECIFIER.finditer(text):
        position, kind = match.group(1), match.group(2)
        if kind == "%":
            continue
        if position is None:
            position, following = following, following + 1
        result[int(position)] = "lld" if match.group(3) else kind
    return result


def stray_percent(key, text):
    """In a format string (a key with arguments or `%%`), a lone `%` would eat what follows."""
    return bool(SPECIFIER.search(key)) and "%" in SPECIFIER.sub("", text)


def check_strings(language, keys, plurals):
    errors = []
    path = LOCALIZATION / f"{language}.lproj" / "Localizable.strings"
    if not path.is_file():
        return [f"{language}: Localizable.strings is missing"]
    table = read_plist(path)
    errors += [f"{language}: twice: {key!r}" for key in duplicates(path)]
    errors += [f"{language}: unused: {key!r}" for key in sorted(set(table) - set(keys))]
    if language != DEVELOPMENT:
        # Without plural forms, a counted string is an ordinary one.
        elsewhere = set(plurals) if language in PLURAL_LANGUAGES else set()
        for key in sorted(set(keys) - set(table) - elsewhere):
            errors.append(f"{language}: missing: {key!r} ({keys[key]})")
    for key, value in table.items():
        if not value.strip():
            errors.append(f"{language}: empty: {key!r}")
        elif arguments(value) != arguments(key) or stray_percent(key, value):
            errors.append(f"{language}: format specifiers differ: {key!r} = {value!r}")
    return errors


def check_plurals(language, keys, plurals):
    errors = []
    path = LOCALIZATION / f"{language}.lproj" / "Localizable.stringsdict"
    table = read_plist(path) if path.is_file() else {}
    expected = set(plurals) if language in PLURAL_LANGUAGES else set()
    errors += [f"{language}: missing plural: {key!r}" for key in sorted(expected - set(table))]
    errors += [f"{language}: unused plural: {key!r}" for key in sorted(set(table) - set(keys))]
    for key, entry in table.items():
        outer = entry.get("NSStringLocalizedFormatKey", "")
        variables = [match.group(3) for match in SPECIFIER.finditer(outer) if match.group(3)]
        if not variables:
            errors.append(f"{language}: no plural variable: {key!r}")
        for variable in variables:
            forms = entry.get(variable, {})
            if "other" not in forms or (language in PLURAL_LANGUAGES and "one" not in forms):
                errors.append(f"{language}: plural forms missing: {key!r}")
            for category in ("zero", "one", "two", "few", "many", "other"):
                if category in forms and stray_percent(key, forms[category]):
                    errors.append(f"{language}: stray % in plural: {key!r}")
        if arguments(outer) != arguments(key):
            errors.append(f"{language}: format specifiers differ: {key!r}")
    return errors


def check_info_plist():
    tables = {}
    for language in [DEVELOPMENT, *LANGUAGES]:
        path = LOCALIZATION / f"{language}.lproj" / "InfoPlist.strings"
        tables[language] = set(read_plist(path)) if path.is_file() else set()
    everything = set().union(*tables.values())
    return [f"{language}: InfoPlist.strings misses {key}"
            for language, table in tables.items() for key in sorted(everything - table)]


def main():
    arguments_ = sys.argv[1:]
    options = []
    if "--build-system" in arguments_[:-1]:
        i = arguments_.index("--build-system")
        options, arguments_ = arguments_[i:i + 2], arguments_[:i] + arguments_[i + 2:]
    if arguments_ not in ([], ["--keys"], ["--warn-incomplete"]):
        fail("usage: scripts/localization.py [--keys | --warn-incomplete] [--build-system <name>]")
    warn_incomplete = arguments_ == ["--warn-incomplete"]
    keys = extract_keys(options)
    if arguments_ == ["--keys"]:
        for key in sorted(keys):
            print(json.dumps(key, ensure_ascii=False))
        return
    folders = sorted(path.stem for path in LOCALIZATION.glob("*.lproj"))
    errors = [f"unexpected or missing language folder: {code}"
              for code in sorted(set(folders) ^ {DEVELOPMENT, *LANGUAGES})]
    english = LOCALIZATION / f"{DEVELOPMENT}.lproj" / "Localizable.stringsdict"
    plurals = set(read_plist(english)) if english.is_file() else set()
    for language in [DEVELOPMENT, *LANGUAGES]:
        errors += check_strings(language, keys, plurals)
        errors += check_plurals(language, keys, plurals)
    errors += check_info_plist()

    if warn_incomplete:
        incomplete = [error for error in errors
                      if re.match(r"[\w-]+: (missing|unused)( plural)?: ", error)]
        errors = [error for error in errors if error not in incomplete]
        # Shown on the pull request when run by GitHub Actions.
        prefix = "::warning::" if os.environ.get("GITHUB_ACTIONS") else "warning: "
        for warning in incomplete:
            print(prefix + warning)

    if errors:
        print("\n".join(errors))
        fail(f"{len(errors)} problem(s)")
    print(f"{len(keys)} strings, translated in {', '.join(LANGUAGES)}")


if __name__ == "__main__":
    main()
