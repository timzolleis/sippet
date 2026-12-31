#!/usr/bin/env python3
"""Every string the app shows has German (ios.md Language). Run after `xcodebuild -exportLocalizations`, which
syncs the catalogs with the code; exits 1 and lists the strings without German. Strings of only format specifiers
and spacing are marked `shouldTranslate: false` instead."""
import glob, json, re, sys

FORMAT_ONLY = re.compile(r"^(%(\d\$)?(@|lld|d)|[\s\u00a0\u202f·()])+$")
missing = []
for path in sorted(glob.glob("ios/*/*.xcstrings")):
    catalog = json.load(open(path))
    for key, entry in catalog["strings"].items():
        if key == "" or entry.get("shouldTranslate") is False or entry.get("extractionState") == "stale":
            continue
        if FORMAT_ONLY.match(key):
            missing.append(f"{path}: {key!r} is only format; mark it shouldTranslate: false")
        elif "de" not in entry.get("localizations", {}):
            missing.append(f"{path}: {key!r} has no German")
print("\n".join(missing) or "every string has German")
sys.exit(1 if missing else 0)
