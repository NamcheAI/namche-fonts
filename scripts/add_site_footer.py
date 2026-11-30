#!/usr/bin/env python3
"""Add the Namche imprint and privacy links to every published HTML page.

GitHub Pages publishes `out/`: the hand-written `scripts/index.html` and the
pages that diffenator2 generates under `out/proof/`. Austrian law (section 5
ECG, section 25 MedienG) wants the imprint reachable from every public page,
so this script appends a legal footer after the proofs are generated.

`out/googlefonts/` is skipped: it holds the Google Fonts submission packages,
whose `DESCRIPTION.en_us.html` is a description fragment for Google Fonts and
must stay byte-identical with the reproducible package build.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path

MARKER = 'class="namche-legal"'
FOOTER = (
    '<footer class="namche-legal" aria-label="Legal">\n'
    '<p><a href="https://namche.ai/en/imprint">Imprint</a> | '
    '<a href="https://namche.ai/en/privacy">Privacy</a></p>\n'
    '</footer>\n'
)
SKIPPED_DIRS = ("googlefonts",)


def add_footer(html: str) -> str:
    """Return `html` with the legal footer, inserted before the closing body."""
    if MARKER in html:
        return html
    # Search case-insensitively without lower(): lowering can change the
    # string length on some non-ASCII characters and shift the index.
    for tag in ("</body>", "</html>"):
        matches = list(re.finditer(re.escape(tag), html, re.IGNORECASE))
        if matches:
            index = matches[-1].start()
            return html[:index] + FOOTER + html[index:]
    return html.rstrip("\n") + "\n" + FOOTER


def published_pages(root: Path) -> list[Path]:
    return sorted(
        path
        for path in root.rglob("*.html")
        if not any(part in SKIPPED_DIRS for part in path.relative_to(root).parts)
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path, help="published site directory, e.g. out")
    parser.add_argument("--check", action="store_true",
                        help="fail if a published page lacks the footer")
    args = parser.parse_args()

    missing = []
    for path in published_pages(args.root):
        html = path.read_text(encoding="utf-8")
        if MARKER in html:
            continue
        if args.check:
            missing.append(path)
        else:
            path.write_text(add_footer(html), encoding="utf-8")
    if missing:
        for path in missing:
            print(f"missing legal footer: {path}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
