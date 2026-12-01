"""The opening of README.md must say what the in-app help says (LidHelpView).

Same check as Tests/ClamStopTests/HelpTextSyncTests.swift, for pull requests that change only
README.md and therefore skip the Swift tests (ci.yml).
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent
view = (root / "Sources/ClamStop/SettingsView.swift").read_text(encoding="utf-8")
readme = " ".join((root / "README.md").read_text(encoding="utf-8").split())

start = view.find("struct LidHelpView")
end = view.find("\n}\n", start)
if start < 0 or end < 0:
    sys.exit("LidHelpView not found in Sources/ClamStop/SettingsView.swift")
paragraphs = [p for p in re.findall(r'Text\("([^"]+)"\)\s*\n', view[start:end]) if p != "Why ClamStop?"]
if len(paragraphs) != 3:
    sys.exit(f"expected 3 paragraphs in LidHelpView, found {len(paragraphs)}")
missing = [p for p in paragraphs if p not in readme]
for p in missing:
    print(f"::error file=README.md::README.md does not contain the in-app help paragraph: {p}")
sys.exit(1 if missing else 0)
