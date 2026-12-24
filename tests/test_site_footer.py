#!/usr/bin/env python3
"""Every published Pages HTML page links the Namche imprint and privacy notice."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import add_site_footer  # noqa: E402

IMPRINT = '<a href="https://namche.ai/en/imprint">Imprint</a>'
PRIVACY = '<a href="https://namche.ai/en/privacy">Privacy</a>'


class SiteFooterTest(unittest.TestCase):
    def test_index_template_links_imprint(self) -> None:
        html = (ROOT / "scripts/index.html").read_text()
        self.assertIn(IMPRINT, html)
        self.assertIn(PRIVACY, html)
        self.assertIn(add_site_footer.MARKER, html)

    def test_workflow_adds_footer_to_pages_site(self) -> None:
        workflow = (ROOT / ".github/workflows/pages.yaml").read_text()
        self.assertIn("python3 scripts/add_site_footer.py out", workflow)
        self.assertIn("python3 scripts/add_site_footer.py --check out", workflow)

    def test_footer_inserted_before_body_end_once(self) -> None:
        page = "<html><body><p>x</p></body></html>"
        once = add_site_footer.add_footer(page)
        self.assertLess(once.index(IMPRINT), once.index("</body>"))
        self.assertIn(f"{IMPRINT} | {PRIVACY}", once)
        self.assertEqual(once, add_site_footer.add_footer(once))

    def test_non_ascii_text_keeps_closing_tag_intact(self) -> None:
        page = "<html><body><p>\u0130stanbul</p></BODY></html>"
        result = add_site_footer.add_footer(page)
        self.assertIn("</footer>\n</BODY></html>", result)
        self.assertIn("</p><footer", result)

    def test_fragment_gets_footer_appended(self) -> None:
        fragment = "<p><a href='a.html'>a</a></p>"
        self.assertTrue(add_site_footer.add_footer(fragment).rstrip().endswith("</footer>"))

    def test_cli_covers_proofs_and_skips_googlefonts(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "proof").mkdir()
            (root / "googlefonts/ofl/x").mkdir(parents=True)
            proof = root / "proof/Regular-diffbrowsers_text.html"
            proof.write_text("<html><body></body></html>")
            description = root / "googlefonts/ofl/x/DESCRIPTION.en_us.html"
            description.write_text("<p>Description</p>\n")
            script = [sys.executable, str(ROOT / "scripts/add_site_footer.py")]
            check = subprocess.run([*script, "--check", tmp], capture_output=True)
            self.assertEqual(check.returncode, 1)
            subprocess.run([*script, tmp], check=True)
            subprocess.run([*script, "--check", tmp], check=True)
            self.assertIn(IMPRINT, proof.read_text())
            self.assertEqual(description.read_text(), "<p>Description</p>\n")


if __name__ == "__main__":
    unittest.main()
