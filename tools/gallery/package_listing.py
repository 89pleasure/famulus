"""Bundle the five CurseForge listings with one reviewed gallery batch."""

import argparse
import re
from html import unescape
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile


ROOT = Path(__file__).resolve().parents[2]
LISTINGS = ROOT / "docs/curseforge"
FEATURES = ("chronicle", "exchange", "readiness", "campfire", "aliases")


def package(batch, output):
    files = {}
    for index, feature in enumerate(FEATURES, 1):
        source = feature + "-full.webp"
        if (batch / "website" / source).read_bytes() != (ROOT / "website/assets/shots" / source).read_bytes():
            raise ValueError(f"{feature} differs from the website. Check the selected batch.")
        name = f"images/{index:02}-{feature}.jpg"
        files[name] = (batch / "curseforge" / name).read_bytes()

    expected = [Path(name).name for name in files]
    for lang in ("en", "de", "fr", "es", "it"):
        filename = "description.html" if lang == "en" else f"description.{lang}.html"
        html = (LISTINGS / filename).read_text(encoding="utf-8")
        summary = re.search(r'<strong style="font-size:18px">([^<]+)</strong>', html)
        if not summary or f"?lang={lang}#shots" not in html:
            raise ValueError(f"Check summary and gallery link in {filename}")
        captions = (batch / "curseforge" / lang / "gallery.txt").read_text(encoding="utf-8")
        blocks = [block.splitlines() for block in captions.strip().split("\n\n")]
        if any(len(block) != 3 for block in blocks) or [block[0] for block in blocks] != expected:
            raise ValueError(f"Check gallery captions for {lang}")
        files[f"{lang}/gallery.txt"] = captions
        files[f"{lang}/summary.txt"] = unescape(summary[1]) + "\n"
        files[f"{lang}/curseforge.html"] = html

    with ZipFile(output, "x", compression=ZIP_DEFLATED) as archive:
        for name, content in files.items():
            archive.writestr(name, content)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    package(args.batch, args.output)
