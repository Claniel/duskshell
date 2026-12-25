#!/usr/bin/env python3
"""The app speaks only English. Reads every text that people see, in the app and in the practice server, and finds what
does not belong there. Run from the root of the repository."""
import json
import pathlib
import re
import sys
import unicodedata

CALL = re.compile(r'\bT\(\s*"((?:[^"\\]|\\.)*)"')
TEXT = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
COMMENT = re.compile(r"^\s*//.*$|(?<=\s)//\s.*$", re.M)
# Letters that are typed with a Cyrillic keyboard, or that a server may ask with. Nobody is shown them.
KEYS = {"PracticeShell.swift": {"я"}}
wrong = []


def is_foreign(text):
    return any(c.isalpha() and not unicodedata.name(c, "").startswith("LATIN") for c in text)


used = set()
for path in sorted(pathlib.Path("App/Sources").rglob("*.swift")):
    code = path.read_text(encoding="utf-8")
    for found in CALL.finditer(code):
        text = json.loads(f'"{found[1]}"')
        used.add(text)
        if not text.strip():
            wrong.append(f"{path.name}: an empty text")
        if "—" in text or "–" in text:
            wrong.append(f"{path.name}: “{text}” has a long dash")

shown = [*pathlib.Path("App/Sources").rglob("*.swift"), *pathlib.Path("Core/Sources/TerminalCore/Practice").glob("*.swift"),
         pathlib.Path("Core/Sources/TerminalCore/SSH/KeepWorkRunning.swift"), pathlib.Path("project.yml")]
for path in sorted(shown):
    for line in COMMENT.sub("", path.read_text(encoding="utf-8")).splitlines():
        for text in TEXT.findall(line) if path.suffix == ".swift" else [line]:
            if is_foreign(text) and text not in KEYS.get(path.name, ()):
                wrong.append(f"{path.name}: “{text}” is not English")

for folder in ("App", "Core"):
    for path in pathlib.Path(folder).rglob("*"):
        if ".build" not in path.parts and path.suffix in (".xcstrings", ".strings", ".stringsdict", ".lproj"):
            wrong.append(f"{path}: a translation")
if "CFBundleLocalizations: [en]\n" not in pathlib.Path("project.yml").read_text(encoding="utf-8"):
    wrong.append("project.yml: CFBundleLocalizations has to be [en]")

print("\n".join(wrong) or f"{len(used)} texts, all English")
sys.exit(1 if wrong else 0)
