"""Baut dist/BuffBazaar-<Version>.zip zum Testen oder fuer den manuellen Upload auf CurseForge.

Aufruf (im Addon-Ordner):  python tools/build_zip.py
Nimmt nur, was ins Spiel gehoert (gleiche Ausnahmen wie .pkgmeta).
"""
import os
import re
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "BuffBazaar"

SKIP_DIRS = {".git", ".github", "assets", "tools", "tests", "docs", "dist"}
SKIP_FILES = {".gitignore", ".pkgmeta", "RELEASE.md", "CURSEFORGE.md"}


def main():
    toc = open(os.path.join(ROOT, NAME + ".toc"), encoding="utf-8").read()
    version = re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)
    os.makedirs(os.path.join(ROOT, "dist"), exist_ok=True)
    out = os.path.join(ROOT, "dist", f"{NAME}-{version}.zip")
    count = 0
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for base, dirs, files in os.walk(ROOT):
            dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
            for f in sorted(files):
                rel = os.path.relpath(os.path.join(base, f), ROOT)
                if rel in SKIP_FILES:
                    continue
                z.write(os.path.join(base, f), NAME + "/" + rel.replace(os.sep, "/"))
                count += 1
    print(f"{out}  ({count} Dateien)")


if __name__ == "__main__":
    main()
