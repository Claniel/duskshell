#!/usr/bin/env python3
"""Every text in the code has to exist in every language, with the same placeholders. Run from the root of the repository."""
import json
import pathlib
import re
import sys

LANGUAGES = ("en", "bg")
CALL = re.compile(r'\bT\(\s*"((?:[^"\\]|\\.)*)"')
PLACEHOLDER = re.compile(r"%(?:\d+\$)?(?:@|d|lld|\.\d+f)")
wrong = []

used = {}
for path in sorted(pathlib.Path("App/Sources").rglob("*.swift")):
    for found in CALL.finditer(path.read_text(encoding="utf-8")):
        used.setdefault(json.loads(f'"{found[1]}"'), path.name)

for name in ("Localizable", "InfoPlist"):
    strings = json.loads(pathlib.Path(f"App/Resources/{name}.xcstrings").read_text(encoding="utf-8"))["strings"]
    if name == "Localizable":
        wrong += [f"{used[key]}: “{key}” is missing" for key in used if key not in strings]
        wrong += [f"“{key}” is not used any more" for key in strings if key not in used]
    for key, entry in strings.items():
        for language in LANGUAGES:
            text = entry["localizations"].get(language, {}).get("stringUnit", {}).get("value", "")
            if not text.strip():
                wrong.append(f"{language}: “{key}” is empty")
            if name == "Localizable" and PLACEHOLDER.findall(text) != PLACEHOLDER.findall(key):
                wrong.append(f"{language}: “{key}” has other placeholders")
            if "—" in text or "–" in text:
                wrong.append(f"{language}: “{key}” has a long dash")
            if language == "bg" and re.search("[ѣѫыэё]", text):
                wrong.append(f"bg: “{key}” has a letter that Bulgarian does not have")

print("\n".join(wrong) or f"{len(used)} texts, {len(LANGUAGES)} languages, all there")
sys.exit(1 if wrong else 0)
