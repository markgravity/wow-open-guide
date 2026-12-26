"""Build the release zip: dist/OpenGuide-<version>.zip, with both addon folders (OpenGuide, OpenGuide_BuilderData).

Each folder holds its TOC, the files the TOC lists, its pictures, fonts and licences. Everything else stays out.
Usage: python tools/package.py
"""
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOLDERS = ["OpenGuide", "OpenGuide_BuilderData"]
EXTRA = ["LICENSE", "LICENSE-THIRD-PARTY.md", "README.md", "CHANGELOG.md"]


def main():
    files = []  # (source, path in the zip)
    for folder in FOLDERS:
        toc = (ROOT / folder / f"{folder}.toc").read_text(encoding="utf-8")
        listed = [line.strip().replace("\\", "/") for line in toc.splitlines() if line.strip() and not line.startswith("#")]
        if (ROOT / folder / "Bindings.xml").is_file():
            listed.append("Bindings.xml")  # the client reads it by its name, it is in no TOC
        if "Dev.lua" in " ".join(listed):
            sys.exit("Dev.lua is in the TOC: developer aids do not ship")
        listed += sorted(p.relative_to(ROOT / folder).as_posix() for p in (ROOT / folder).rglob("*")
                         if p.is_file() and (p.relative_to(ROOT / folder).parts[0] == "Media" or "LICENSE" in p.name))
        missing = [f for f in listed if not (ROOT / folder / f).is_file()]
        if missing:
            sys.exit(f"{folder}: missing files: " + ", ".join(missing))
        files += [(ROOT / folder / f, f"{folder}/{f}") for f in [f"{folder}.toc", *listed]] + [(ROOT / "LICENSE", f"{folder}/LICENSE")]
    files += [(ROOT / f, f"OpenGuide/{f}") for f in EXTRA if f != "LICENSE"]

    version = re.search(r"^## Version:\s*(\S+)", (ROOT / "OpenGuide/OpenGuide.toc").read_text(encoding="utf-8"), re.M).group(1)
    (ROOT / "dist").mkdir(exist_ok=True)
    out = ROOT / "dist" / f"OpenGuide-{version}.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for source, path in files:
            z.write(source, path)
    print(f"{out.relative_to(ROOT)}: {len(files)} files, {out.stat().st_size / 1024:.0f} KB")


if __name__ == "__main__":
    main()
