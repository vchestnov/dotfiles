#!/usr/bin/python3
"""Offline checks for PDF code references and Vim regular-expression matching."""

from pathlib import Path
import json
import os
import runpy
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest


repo = Path(__file__).resolve().parents[1]
inverse = runpy.run_path(str(repo / "scripts/tex-inverse-search"))
regexp = runpy.run_path(str(repo / "scripts/pdf-regex-search"))


class CodeReferenceTests(unittest.TestCase):
    def test_literal_target_is_relative_to_original_source(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            marker = root / "report.coderef-1.tex"
            origin = root / "docs/report.tex"
            marker.write_text(
                "% coderef-generated-v1\n"
                + rf"\codereftarget{{{origin}}}{{../code file's.m}}{{2}}{{4}}%"
                + "\n"
            )
            request = inverse["code_reference"](marker, 3, 1)
            self.assertEqual(request, {
                "file": str(root / "code file's.m"), "line": 2, "end": 4, "code": 1,
            })

    def test_ordinary_source_keeps_normal_inverse_search(self):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "report.tex"
            source.write_text(r"\coderef{example.m}{1}{2}{Example}")
            self.assertIsNone(inverse["code_reference"](source, 1, 1))

    def test_invalid_line_ranges_are_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            marker = Path(folder) / "marker.tex"
            for first, last in [("0", "2"), ("4", "2"), ("1+1", "3")]:
                with self.subTest(first=first, last=last):
                    marker.write_text("% coderef-generated-v1\n"
                                      + rf"\codereftarget{{/docs/report.tex}}{{file.m}}{{{first}}}{{{last}}}" + "\n")
                    with self.assertRaises(ValueError):
                        inverse["code_reference"](marker, 2, 1)


    @unittest.skipUnless(shutil.which('nvim'), 'Neovim is unavailable')
    def test_neovim_inverse_search_preserves_the_open_code_buffer(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            with socket.socket(socket.AF_UNIX) as probe:
                try:
                    probe.bind(str(root / 'socket-check'))
                except PermissionError:
                    self.skipTest('Unix sockets are blocked in this test environment')

            nvim = shutil.which('nvim')
            env = dict(os.environ, XDG_RUNTIME_DIR=folder, NVIM_LOG_FILE=str(root / 'nvim.log'))
            report, code, marker = root / 'report.tex', root / "code's file.wl", root / 'marker.tex'
            report.write_text('first\nsecond\n')
            code.write_text('first\nsecond\nthird\n')
            marker.write_text('% coderef-generated-v1\n'
                              + rf'\codereftarget{{{report}}}{{{code}}}{{2}}{{3}}%' + '\n')
            origin, target = root / '1.sock', root / '2.sock'
            editors = []

            def remote(server, expression):
                result = subprocess.run([nvim, '--server', str(server), '--remote-expr', expression],
                                        env=env, text=True, capture_output=True, check=True, timeout=5)
                return json.loads(result.stdout)

            try:
                for endpoint, source in [(origin, report), (target, code)]:
                    editor = subprocess.Popen([
                        nvim, '--headless', '-u', 'NONE', '-i', 'NONE', '-n', '--listen', str(endpoint),
                        '--cmd', 'execute "set runtimepath^=" . fnameescape(' + inverse['vim_string'](str(repo / 'vim')) + ')',
                        str(source),
                    ], env=env, cwd=root, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
                    editors.append(editor)
                    for _ in range(200):
                        if endpoint.exists() or editor.poll() is not None:
                            break
                        time.sleep(0.01)
                    self.assertTrue(endpoint.is_socket(), f'Could not start {endpoint.name}')

                remote(target, "setline(2, 'unsaved edit')")
                for source, line in [(report, 2), (marker, 1)]:
                    subprocess.run([
                        sys.executable, str(repo / 'scripts/tex-inverse-search'), '--backend', 'nvim',
                        '--vim', nvim, '--server', str(origin), '--source', str(source), '--line', str(line),
                    ], env=env, text=True, capture_output=True, check=True, timeout=10)
                self.assertEqual(remote(origin, "line('.')"), 2)
                self.assertEqual(remote(target, "json_encode([line('.'), getline(2), len(getmatches())])"),
                                 [2, 'unsaved edit', 1])
                self.assertEqual(code.read_text(), 'first\nsecond\nthird\n')
            finally:
                for editor in editors:
                    if editor.poll() is None:
                        editor.terminate()
                    editor.communicate(timeout=5)


class RegexpTests(unittest.TestCase):
    def test_whole_words_use_unicode_character_offsets(self):
        pages = ["BP ABP BPs BP_1 αBP GB BP", "bp BP\nGB"]
        with tempfile.TemporaryDirectory() as folder:
            matches = regexp["vim_matches"](r"\<\(BP\|GB\)\>", pages, folder)
        texts = [[text[start:end] for start, end in spans]
                 for text, spans in zip(pages, matches)]
        self.assertEqual(texts, [["BP", "GB", "BP"], ["BP", "GB"]])

    def test_invalid_expression_is_reported(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaises(ValueError):
                regexp["vim_matches"](r"\(", ["BP"], folder)

    def test_expression_cannot_execute_ex_commands(self):
        with tempfile.TemporaryDirectory() as folder:
            sentinel = Path(folder) / "should-not-exist"
            pattern = rf"\V|call writefile(['unexpected'], '{sentinel}')"
            self.assertEqual(regexp["vim_matches"](pattern, ["BP"], folder), [[]])
            self.assertFalse(sentinel.exists())


if __name__ == "__main__":
    unittest.main()
