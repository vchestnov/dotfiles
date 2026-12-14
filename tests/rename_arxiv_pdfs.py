#!/usr/bin/env python3
"""Offline integration checks for arXiv PDF identification and renaming."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]
SCRIPT = REPO / "scripts/rename-arxiv-pdfs"
PDFTOTEXT = shutil.which("pdftotext")


class RenameTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="rename-arxiv-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / "PDF inbox"
        self.target = self.root / "home/docs/lit/papers/arxiv"
        self.bin = self.root / "bin"
        self.source.mkdir()
        self.bin.mkdir()
        self.records = {}
        self.env = {
            **os.environ,
            "HOME": str(self.root / "home"),
            "PATH": str(self.bin) + os.pathsep + os.environ["PATH"],
            "ARXIV_TEST_ROOT": str(self.root),
        }
        self.stub("wget", '''
import json, os, sys
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from xml.sax.saxutils import escape
root = Path(os.environ["ARXIV_TEST_ROOT"])
identifier = parse_qs(urlsplit(sys.argv[-1]).query)["id_list"][0]
with (root / "requests").open("a") as log:
    log.write(identifier + "\\n")
record = json.loads((root / "records.json").read_text()).get(identifier)
if record is None:
    sys.exit(1)
if "xml" in record:
    print(record["xml"])
else:
    authors = "".join("<author><name>" + escape(name) + "</name></author>"
                      for name in record.get("authors", ["Ada Smith", "Max Müller"]))
    print('<feed xmlns="http://www.w3.org/2005/Atom"><title>Query results</title>'
          '<entry><id>http://arxiv.org/abs/' + identifier + '</id><title>'
          + escape(record.get("title", "  A useful\\n    result  "))
          + '</title>' + authors + '</entry></feed>')
''')
        self.stub("pdftotext", '''
import os, sys
from pathlib import Path
assert sys.argv[1:6] == ["-f", "1", "-l", "1", "-raw"], sys.argv
assert sys.argv[-1] == "-", sys.argv
real = os.environ.get("ARXIV_TEST_PDFTOTEXT")
if real:
    os.execv(real, [real, *sys.argv[1:]])
text = Path(sys.argv[6]).with_suffix(".txt")
if not text.exists():
    sys.exit(1)
print(text.read_text())
''')
        self.stub("sleep", 'import sys\nassert sys.argv[1:] == ["3"]\n')

    def stub(self, name, code):
        path = self.bin / name
        path.write_text(f"#!{sys.executable}\n" + code)
        path.chmod(0o755)

    def pdf(self, name, text=None):
        path = self.source / name
        path.write_bytes(b"PDF fixture: " + name.encode())
        if text is not None:
            path.with_suffix(".txt").write_text(text)
        return path

    def run_script(self, *arguments, success=True):
        (self.root / "records.json").write_text(json.dumps(self.records))
        result = subprocess.run(
            [str(SCRIPT), *(arguments or [str(self.source)])],
            env=self.env, capture_output=True, text=True, timeout=20,
        )
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def requests(self):
        path = self.root / "requests"
        return path.read_text().splitlines() if path.exists() else []

    def assert_renamed(self, source, identifier):
        destination = self.target / f"{identifier}-smith-mueller-a-useful-result.pdf"
        original = source.read_bytes()
        self.run_script()
        self.assertFalse(source.exists())
        self.assertEqual(destination.read_bytes(), original)

    def test_modern_identifiers(self):
        for name, identifier in [
            ("0706.0001.pdf", "0706.0001"),
            ("arXiv:2411.01234v2.pdf", "2411.01234v2"),
        ]:
            with self.subTest(name=name):
                self.records[identifier] = {}
                self.assert_renamed(self.pdf(name), identifier)
        self.assertEqual(self.requests(), ["0706.0001", "2411.01234v2"])

    def test_flattened_legacy_identifiers(self):
        for name, identifier in [
            ("hep-th9901001.pdf", "hep-th/9901001"),
            ("hep-ph-9901002v3.pdf", "hep-ph/9901002v3"),
            ("arXiv:astro-ph_9901003.pdf", "astro-ph/9901003"),
            ("math.GT0309136.pdf", "math/0309136"),
            ("cond-mat_0601001.pdf", "cond-mat/0601001"),
            ("alg-geom9501001.pdf", "alg-geom/9501001"),
        ]:
            with self.subTest(name=name):
                self.records[identifier] = {}
                self.assert_renamed(self.pdf(name), identifier.replace("/", "-"))

    def test_numeric_legacy_identifier_from_pdf(self):
        source = self.pdf("9901001v2.pdf", """
Reference: hep-ph/9901002 and hep-ex/99010010.
arXiv:hep-th/9901001v2  3 Jan 1999
hep-th/9901001v2
"""
        )
        self.records["hep-th/9901001v2"] = {}
        self.assert_renamed(source, "hep-th-9901001v2")
        self.assertEqual(self.requests(), ["hep-th/9901001v2"])

    def test_wrapped_stamp_and_unversioned_filename(self):
        source = self.pdf("arXiv:0309136.pdf", "arXiv:math.GT /\n0309136v4\nmath/0309136")
        self.records["math/0309136"] = {}
        self.assert_renamed(source, "math-0309136")
        self.assertEqual(self.requests(), ["math/0309136"])

    def test_unresolved_or_ambiguous_categories_are_left_alone(self):
        for name, text in [
            ("9901001.pdf", "hep-th/99010010 hep-th/9901002 [hep-th]"),
            ("9901002.pdf", "hep-th/9901002 and hep-ph/9901002"),
            ("9901003.pdf", None),  # PDF text extraction fails.
            ("notes.pdf", "hep-th/9901004"),
        ]:
            self.pdf(name, text)
        before = {path.name: path.read_bytes() for path in self.source.iterdir()}
        self.run_script()
        self.assertEqual(before, {path.name: path.read_bytes() for path in self.source.iterdir()})
        self.assertEqual(self.requests(), [])
        self.assertFalse(self.target.exists())

    def test_missing_metadata_does_not_stop_other_papers(self):
        missing = self.pdf("hep-th9901001.pdf")
        self.records["hep-th/9901002"] = {}
        self.assert_renamed(self.pdf("hep-th9901002.pdf"), "hep-th-9901002")
        self.assertTrue(missing.exists())

    def test_missing_pdftotext_only_skips_numeric_legacy_files(self):
        (self.bin / "pdftotext").unlink()
        # Restrict PATH to the tools the existing rename flow needs.
        for name in ["bash", "sed", "tr", "grep", "tail", "awk", "paste", "mkdir", "mv"]:
            (self.bin / name).symlink_to(shutil.which(name))
        self.env["PATH"] = str(self.bin)
        source = self.pdf("9901001.pdf")
        self.pdf("hep-th9901002.pdf")
        self.records["hep-th/9901002"] = {}
        output = self.run_script()
        self.assertTrue(source.exists())
        self.assertIn("Install poppler-utils", output)
        self.assertEqual(self.requests(), ["hep-th/9901002"])
        self.assertTrue((self.target / "hep-th-9901002-smith-mueller-a-useful-result.pdf").exists())

    def test_incomplete_metadata_is_skipped(self):
        for index, record in enumerate([
            {"xml": "<feed><title>Query results</title></feed>"},
            {"title": "   "},
            {"authors": []},
            {"title": "!!!"},
        ], 1):
            identifier = f"hep-th/990100{index}"
            self.records[identifier] = record
            self.pdf(identifier.replace("/", "") + ".pdf")
        self.run_script()
        self.assertEqual(len(list(self.source.glob("*.pdf"))), 4)
        self.assertFalse(self.target.exists())

    def test_existing_destinations_are_preserved(self):
        self.target.mkdir(parents=True)
        for index, kind in enumerate(["file", "directory", "symlink"], 1):
            identifier = f"hep-th/990100{index}"
            source = self.pdf(identifier.replace("/", "") + ".pdf")
            destination = self.target / f"hep-th-990100{index}-smith-mueller-a-useful-result.pdf"
            if kind == "file":
                destination.write_bytes(b"existing paper")
            elif kind == "directory":
                destination.mkdir()
            else:
                destination.symlink_to(self.root / "absent.pdf")
            self.records[identifier] = {}
            self.run_script()
            self.assertTrue(source.exists())
            if kind == "file":
                self.assertEqual(destination.read_bytes(), b"existing paper")
            elif kind == "directory":
                self.assertEqual(list(destination.iterdir()), [])
            else:
                self.assertTrue(destination.is_symlink())

    def test_long_titles_fit_filename_limit(self):
        source = self.pdf("hep-th9901001.pdf")
        self.records["hep-th/9901001"] = {"title": "long title " * 60}
        self.run_script()
        self.assertFalse(source.exists())
        destination, = self.target.iterdir()
        self.assertLessEqual(len(destination.name.encode()), 255)
        self.assertTrue(destination.name.startswith("hep-th-9901001-long-title-"))

    def test_empty_directory_and_cli_errors(self):
        self.assertEqual(self.run_script(), "")
        self.assertEqual(self.requests(), [])
        self.assertFalse(self.target.exists())
        self.assertIn("Usage:", self.run_script("--help"))
        self.assertIn("Usage:", self.run_script(str(self.source), "extra", success=False))
        self.assertIn("Not a directory:", self.run_script(str(self.root / "missing"), success=False))
        result = subprocess.run([str(SCRIPT)], env=self.env, capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Usage:", result.stderr)

    @unittest.skipUnless(PDFTOTEXT, "pdftotext is not installed")
    def test_real_rotated_pdf_stamp(self):
        # A minimal one-page PDF with the same rotated text as arXiv's stamp.
        source = self.pdf("9901001.pdf")
        text = b"BT /F1 10 Tf 0 1 -1 0 30 100 Tm (arXiv:hep-th/9901001v1) Tj ET"
        objects = [
            b"<< /Type /Catalog /Pages 2 0 R >>",
            b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
            b"/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
            b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
            b"<< /Length " + str(len(text)).encode() + b" >>\nstream\n" + text + b"\nendstream",
        ]
        content = b"%PDF-1.4\n"
        offsets = [0]
        for index, obj in enumerate(objects, 1):
            offsets.append(len(content))
            content += f"{index} 0 obj\n".encode() + obj + b"\nendobj\n"
        start = len(content)
        content += b"xref\n0 6\n0000000000 65535 f \n"
        content += b"".join(f"{offset:010} 00000 n \n".encode() for offset in offsets[1:])
        content += f"trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n".encode()
        source.write_bytes(content)
        self.env["ARXIV_TEST_PDFTOTEXT"] = PDFTOTEXT
        self.records["hep-th/9901001"] = {}
        self.assert_renamed(source, "hep-th-9901001")


if __name__ == "__main__":
    unittest.main()
