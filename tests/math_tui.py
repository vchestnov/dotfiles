#!/usr/bin/env python3
"""Exercise math-tui in a PTY using the installed Linux Wolfram kernel."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import termios
import time
import unittest

import pexpect


LAUNCHER = Path(__file__).resolve().parents[1] / "scripts/math-tui"
UNSUPPORTED = "this Wolfram terminal build is unsupported"


class TerminalTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not shutil.which(os.environ.get("MATH_TUI_KERNEL", "math")):
            raise unittest.SkipTest("a Wolfram kernel is required")
        if not shutil.which(os.environ.get("CXX", "c++")):
            raise unittest.SkipTest("a C++ compiler is required")
        # Exercise dynamic loading from an XDG path containing spaces.
        cache = tempfile.TemporaryDirectory(prefix="math tui test ")
        cls.addClassCleanup(cache.cleanup)
        cls.directory = Path(cache.name)
        cls.env = dict(os.environ, XDG_CACHE_HOME=cache.name,
                       XDG_STATE_HOME=str(cls.directory / "state"), TERM="xterm-256color")
        cls.env.pop("NO_COLOR", None)
        cls.env.pop("LD_PRELOAD", None)

    def launch(self, *arguments, dimensions=(24, 60), **environment):
        child = pexpect.spawn(
            str(LAUNCHER), ["-noinit", "-nopaclet", "-nostartuppaclets", *arguments],
            cwd=str(self.directory), env={**self.env, **environment},
            timeout=35, encoding="utf-8", dimensions=dimensions,
        )
        child.str_last_chars = 12000
        self.addCleanup(child.close)
        # A fresh cache compiles the hooks and starts metadata kernels first.
        if child.expect_exact(["In[1]:=", UNSUPPORTED], timeout=90):
            self.skipTest(UNSUPPORTED)
        # The kernel prints the prompt before libterm starts reading keys.
        deadline = time.monotonic() + child.timeout
        while termios.tcgetattr(child.child_fd)[3] & termios.ICANON:
            self.assertLess(time.monotonic(), deadline, "terminal editor did not start")
            time.sleep(0.01)
        return child

    def test_completion_at_cursor_and_cycling(self):
        child = self.launch()
        child.send("SymbolName[Unevaluated[ListPloq]]")
        child.send("\x1b[D" * 3)
        child.send("\t")
        child.expect_exact("Tab 1/2 > ListPlot [System`]")
        child.send("\x1b[Z")
        child.expect_exact("Tab 2/2 > ListPlot3D")
        child.send("\t")
        child.expect_exact("Tab 1/2 > ListPlot")
        child.sendline("")
        child.sendline("")
        child.expect_exact("Out[1]= ListPlot")
        child.expect_exact("In[2]:=")

        child.sendline("SymbolName[Unevaluated[ListPlo\t\t]]")
        child.expect_exact("Out[2]= ListPlot3D")
        child.expect_exact("In[3]:=")

        child.sendline('SymbolName[Unevaluated[System`Integrat\t]]')
        child.expect_exact("Out[3]= Integrate")
        child.expect_exact("In[4]:=")

        child.sendline('"Integrat\t"')
        child.expect_exact("Out[4]= Integrat")
        child.expect_exact("In[5]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_live_symbols_packages_and_existing_post(self):
        package = self.directory / "TerminalExample.wl"
        package.write_text('BeginPackage["TerminalExample`"]\n'
                           'PublishedName::usage = "A session completion test.";\n'
                           'PublishedName = 12;\nEndPackage[]\n')
        child = self.launch("-run", "$Post := If[IntegerQ[#], # + 1, #] &;")
        child.sendline("terminalSessionValue = 41;")
        child.expect_exact("In[2]:=")
        child.sendline("terminalSessionVal\t")
        child.expect_exact("Out[2]= 42")
        child.expect_exact("In[3]:=")

        child.sendline('Get["TerminalExample.wl"];')
        child.expect_exact("In[4]:=")
        child.sendline("TerminalExample`PublishedN\t")
        child.expect_exact("Out[4]= 13")
        child.expect_exact("In[5]:=")
        child.sendline("PublishedN\t")
        child.expect_exact("Out[5]= 13")
        child.expect_exact("In[6]:=")

        child.sendline("Remove[terminalSessionValue];")
        child.expect_exact("In[7]:=")
        child.sendline("SymbolName[Unevaluated[terminalSessionVal\t]]")
        child.expect_exact("Out[7]= terminalSessionVal\r")
        child.expect_exact("In[8]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_cached_startup_usage_tracks_current_definitions(self):
        package = self.directory / "StartupUsage.wl"

        def start_with_hint(hint):
            package.write_text('BeginPackage["StartupUsage`"]\n'
                               f'StartupCacheOne::usage = "{hint}";\n'
                               'StartupCacheTwo::usage = "Second startup symbol.";\n'
                               'EndPackage[]\n')
            return self.launch("-run", 'Needs["StartupUsage`"];', dimensions=(24, 95))

        def check_hint(child, hint):
            child.send("StartupCache\t")
            child.expect_exact("StartupCacheOne [StartupUsage`]")
            child.expect_exact(hint)
            child.send("\x1b")
            child.expect_exact("StartupCache")
            child.send("\x07")

        child = start_with_hint("Original startup hint.")
        check_hint(child, "Original startup hint.")
        deadline = time.monotonic() + 10
        cached = None
        while time.monotonic() < deadline:
            for path in self.directory.glob("math-tui/*/startup-usage-v2-*"):
                if path.is_file() and "\tOriginal startup hint." in path.read_text(encoding="utf-8"):
                    cached = path
                    break
            if cached is not None:
                break
            time.sleep(0.05)
        self.assertIsNotNone(cached, "idle task did not save the startup hint")
        original_cache = cached.stat()
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

        child = start_with_hint("Original startup hint.")
        check_hint(child, "Original startup hint.")
        time.sleep(1.2)
        self.assertEqual(cached.stat().st_mtime_ns, original_cache.st_mtime_ns)
        child.sendline('StartupCacheOne::usage = "Edited live hint.";')
        child.expect_exact("In[2]:=")
        check_hint(child, "Edited live hint.")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)
        self.assertNotIn("Edited live hint.", cached.read_text(encoding="utf-8"))

        child = start_with_hint("Changed startup hint.")
        check_hint(child, "Changed startup hint.")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_system_hints_include_symbols_outside_option_cache(self):
        child = self.launch(dimensions=(24, 95))
        deadline = time.monotonic() + 15
        while not list(self.directory.glob("math-tui/*/system-hints-*")):
            self.assertLess(time.monotonic(), deadline, "background system hint cache was not written")
            time.sleep(0.05)
        child.send("Bessel\t")
        child.expect_exact("BesselFilterModel [System`]")
        child.expect_exact("BesselFilterModel[n")
        child.send("\x1b")
        child.expect_exact("Bessel")
        child.send("\x07")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_fuzzy_ranking_and_usage_across_sessions(self):
        state = str(self.directory / "ranking-state")
        child = self.launch(XDG_STATE_HOME=state)
        child.send("LP3\t")
        child.expect(r"Tab 1/\d+ > ListPlot3D \[System`\]")
        child.send("\x1b")
        child.expect_exact("\x1b[2K")
        child.sendline(" = 7;")
        child.expect_exact("In[2]:=")
        child.sendline("LP3")
        child.expect_exact("Out[2]= 7")
        child.expect_exact("In[3]:=")

        child.send("ListPlo\t")
        child.expect_exact("Tab 1/2 > ListPlot [System`]")
        child.expect_exact("ListPlot3D [System`]")
        child.send("\x1b[B")
        child.expect_exact("Tab 2/2 > ListPlot3D")
        child.sendline("")
        child.sendline("")
        child.expect_exact("Out[3]= ListPlot3D")
        child.expect_exact("In[4]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

        child = self.launch(XDG_STATE_HOME=state, dimensions=(8, 60))
        child.send("ListPlo\t")
        child.expect_exact("Tab 1/2 > ListPlot3D")
        child.send("\x1b[A")
        child.expect_exact("Tab 2/2 > ListPlot")
        child.send("\x1b")
        child.expect_exact("ListPlo")
        child.send("\x07")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_get_and_needs_complete_against_live_paths(self):
        work = self.directory / "work"
        first = self.directory / "first"
        second = self.directory / "second"
        for root, result in [(work, 1), (first, 2), (second, 3)]:
            (root / "sub").mkdir(parents=True)
            (root / "sub" / 'café "fixture".wl').write_text(f"{result}\n")
        (work / "here.m").write_text("42\n")
        (second / "there.m").write_text("43\n")
        (first / "TerminalPathPkg.wl").write_text(
            'BeginPackage["TerminalPathPkg`"]\n'
            'PkgOne::usage = "PkgOne[] returns 12.";\n'
            'PkgTwo::usage = "PkgTwo[] returns 13.";\n'
            'PkgOne[] := 12; PkgTwo[] := 13;\nEndPackage[]\n'
        )
        child = self.launch(dimensions=(24, 95))
        child.sendline('SetDirectory["work"]; $Path = {"../first", {"../second", "."}};')
        child.expect_exact("In[2]:=")
        child.send('Get["sub/caf\t')
        child.expect_exact('Tab 1/3 > sub/café "fixture".wl')
        child.sendline('"]')
        child.expect_exact("Out[2]= 2")
        child.expect_exact("In[3]:=")

        child.send('Get["sub/caf\t')
        child.expect_exact('Tab 1/3 > sub/café "fixture".wl')
        child.send("\x1b[B")
        child.expect(r'Tab 2/3 > .*/second/sub/café "fixture".wl')
        child.sendline('"]')
        child.expect_exact("Out[3]= 3")
        child.expect_exact("In[4]:=")

        child.sendline('Get["./her\t"]')
        child.expect_exact("Out[4]= 42")
        child.expect_exact("In[5]:=")
        child.sendline('Needs["TerminalPathP\t"];')
        child.expect_exact("In[6]:=")
        child.send("Pkg\t")
        child.expect_exact("PkgOne[] returns 12.")
        child.sendline("[]")
        child.expect_exact("Out[6]= 12")
        child.expect_exact("In[7]:=")
        child.sendline('SetDirectory["../second"];')
        child.expect_exact("In[8]:=")
        child.sendline('Get["./the\t"]')
        child.expect_exact("Out[8]= 43")
        child.expect_exact("In[9]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_option_completion_and_escape_restore_draft(self):
        child = self.launch()
        child.sendline("HoldComplete[Plot[x, {x,0,1}, PlotSty\t Red]] === "
                       "HoldComplete[Plot[x, {x,0,1}, PlotStyle -> Red]]")
        child.expect_exact("Out[1]= True")
        child.expect_exact("In[2]:=")

        child.send("HoldComplete[Plot[x, {x,0,1}, PlotRang")
        child.send("\t")
        child.expect_exact("Tab 1/3 > PlotRange ->")
        child.send("\x1b")
        child.expect_exact("PlotRang")
        child.sendline("]] === HoldComplete[Plot[x, {x,0,1}, PlotRang]]")
        child.expect_exact("Out[2]= True")
        child.expect_exact("In[3]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_option_cache_keeps_plot_keys_when_help_times_out(self):
        output = self.directory / "slow-options.tsv"
        wolfram = LAUNCHER.parent / "lib/math-tui.wl"
        subprocess.run(
            [os.environ.get("MATH_TUI_KERNEL", "math"),
             "-noinit", "-noprompt", "-nopaclet", "-nostartuppaclets", "-run",
             'Get[Environment["MATH_TUI_WOLFRAM"]];'
             'Block[{MathTUI`Private`optionHeads = {"Plot"},'
             'MathTUI`Private`argumentPattern, MathTUI`Private`usageText},'
             'MathTUI`Private`argumentPattern[_] := (Pause[.5]; "slow signature");'
             'MathTUI`Private`usageText[_] := (Pause[.5]; "slow hint");'
             'MathTUI`Private`systemOptions[]]; Quit[]'],
            env={**self.env, "MATH_TUI_WOLFRAM": str(wolfram),
                 "MATH_TUI_OPTIONS_OUTPUT": str(output)},
            stdin=subprocess.DEVNULL, capture_output=True, check=True, timeout=20,
        )
        name, keys, signature, hint = output.read_text(encoding="utf-8").rstrip("\n").split("\t")
        self.assertEqual(name, "System`Plot")
        self.assertIn("PlotRange", keys.split(","))
        self.assertEqual((signature, hint), ("", ""))

    def test_bracket_matching_and_history_search(self):
        child = self.launch()
        child.send('Length[{"]", 1}]')
        child.expect_exact("\x1b[7m[\x1b[0m")
        child.expect_exact("\x1b[7m]\x1b[0m")
        child.sendline("")
        child.expect_exact("Out[1]= 2")
        child.expect_exact("In[2]:=")

        child.sendline("2 + 40")
        child.expect_exact("Out[2]= 42")
        child.expect_exact("In[3]:=")
        child.sendline("2 + 41")
        child.expect_exact("Out[3]= 43")
        child.expect_exact("In[4]:=")
        child.send("1 + ")
        child.send("\x12")
        child.expect_exact("Ctrl-R [] 2 + 41")
        child.send("Length")
        child.expect_exact('Ctrl-R [Length] Length[{"]", 1}]')
        # Cancellation and the next ordinary key can share one terminal read.
        child.sendline("\x1b3")
        child.expect_exact("Out[4]= 4")
        child.expect_exact("In[5]:=")

        child.send("\x12")
        child.send("2 +")
        child.expect_exact("Ctrl-R [2 +] 2 + 41")
        child.send("\x12")
        child.expect_exact("Ctrl-R [2 +] 2 + 40")
        child.sendline("")
        child.expect_exact("40")
        child.sendline(" + 1")
        child.expect_exact("Out[5]= 43")
        child.expect_exact("In[6]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_submitted_input_repaints_matching_brackets(self):
        (self.directory / "BracketFixture.wl").write_text('Print["loaded fixture"];\n')
        child = self.launch()
        child.send('Get["BracketFixture.wl"]')
        child.expect_exact("\x1b[7m[\x1b[0m")
        child.expect_exact("\x1b[7m]\x1b[0m")

        child.sendline("")
        child.expect_exact("loaded fixture")
        self.assertIn('\x1b[36mGet\x1b[0m[\x1b[32m"BracketFixture.wl"\x1b[0m]', child.before)
        self.assertNotIn("\x1b[7m", child.before)
        child.expect_exact("In[2]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_matrix_output_does_not_repaint_submitted_input(self):
        (self.directory / "OmegaFixture.wl").write_text(
            "p = z^2 + a z + b;\n"
            "omega = {{a/z + b/z^2 + c/p}}\n"
        )
        child = self.launch(dimensions=(24, 120))
        for number in (1, 2):
            child.send('Get["OmegaFixture.wl"]')
            child.expect_exact("\x1b[7m[\x1b[0m")
            child.expect_exact("\x1b[7m]\x1b[0m")
            child.sendline("")
            child.expect_exact(f"In[{number + 1}]:=")
            output = child.before
            self.assertEqual(output.count(f"In[{number}]:="), 1, output)
            self.assertNotIn("\x1b[7m", output)
            self.assertRegex(output, rf"\r+\n +b +a +c *\r+\nOut\[{number}\]= \{{\{{")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_live_colors_and_native_evaluation(self):
        child = self.launch()
        child.send("Integrat\t")
        child.expect_exact("\x1b[36mIntegrate\x1b[0m")
        child.sendline("[x,x] // InputForm")
        child.expect_exact("Out[1]//InputForm= x^2/2")
        child.expect_exact("In[2]:=")

        child.send("(*" + "a" * 60 + "(*inner*) tail*) 7")
        child.expect_exact("\x1b[90ma\x1b[0m")
        child.expect_exact("\x1b[90mt\x1b[0m")
        child.expect_exact("\x1b[33m7\x1b[0m")
        child.sendline("")
        child.expect_exact("Out[2]= 7")
        child.expect_exact("In[3]:=")

        child.send('"a"')
        child.expect_exact("\x1b[32ma\x1b[0m")
        child.sendline("")
        child.expect_exact("Out[3]= a")
        child.expect_exact("In[4]:=")

        child.sendline('"first')
        child.expect_exact("\r\n")
        child.send("2")
        child.expect_exact("\x1b[32m2\x1b[0m")
        child.sendline('"')
        child.expect_exact("In[5]:=")

        child.sendline('RunProcess[{"printenv", "LD_PRELOAD"}, "ExitCode"]')
        child.expect_exact("Out[5]= 1")
        child.expect_exact("In[6]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_completion_with_color_disabled(self):
        child = self.launch(NO_COLOR="1")
        child.sendline("Integrat\t[x,x] // InputForm")
        child.expect_exact("Out[1]//InputForm= x^2/2")
        self.assertNotRegex(child.before, r"\x1b\[(7|32|33|36|90)m")
        child.expect_exact("In[2]:=")
        child.sendline("Quit[]")
        child.expect(pexpect.EOF)

    def test_finished_hint_worker_preserves_unsubmitted_input(self):
        kernel = Path(shutil.which(os.environ.get("MATH_TUI_KERNEL", "math"))).resolve()
        library = Path("SystemFiles/Libraries/Linux-x86-64/libterm.so")
        installation = next((parent for parent in kernel.parents if (parent / library).is_file()), None)
        if installation is None:
            self.skipTest("a native Wolfram installation is required")
        fixture = self.directory / "delayed worker installation"
        for relative in [library, Path("SystemFiles/Kernel/TextResources/English/Usage.m"),
                         Path("SystemFiles/Kernel/Binaries/Linux-x86-64/WolframKernel")]:
            target = fixture / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.symlink_to(installation / relative)
        started, release, finished = (self.directory / name for name in
                                      ("worker-started", "worker-release", "worker-finished"))
        wrapper = fixture / "Executables/math"
        wrapper.parent.mkdir()
        wrapper.write_text(
            '#!/usr/bin/python3\nimport os, pathlib, subprocess, sys, time\n'
            'if os.environ.get("MATH_TUI_HINTS_OUTPUT"):\n'
            f'    pathlib.Path({str(started)!r}).touch()\n'
            '    deadline = time.monotonic() + 30\n'
            f'    while not pathlib.Path({str(release)!r}).exists():\n'
            '        if time.monotonic() > deadline: sys.exit(2)\n'
            '        time.sleep(.01)\n'
            f'    result = subprocess.run([{str(kernel)!r}, *sys.argv[1:]])\n'
            f'    pathlib.Path({str(finished)!r}).touch()\n'
            '    sys.exit(result.returncode)\n'
            f'os.execv({str(kernel)!r}, [{str(kernel)!r}, *sys.argv[1:]])\n'
        )
        wrapper.chmod(0o700)
        try:
            child = self.launch(MATH_TUI_KERNEL=str(wrapper),
                                XDG_CACHE_HOME=str(self.directory / "delayed worker cache"))
            self.assertTrue(started.exists(), "help-cache worker did not start")
            child.send("1 + ")
            release.touch()
            deadline = time.monotonic() + 30
            while not finished.exists():
                self.assertLess(time.monotonic(), deadline, "help-cache worker did not finish")
                time.sleep(.01)
            with self.assertRaises(pexpect.TIMEOUT):
                child.expect_exact("In[2]:=", timeout=.5)
            child.sendline("2")
            child.expect_exact("Out[1]= 3")
            child.expect_exact("In[2]:=")
            child.sendline("Quit[]")
            child.expect(pexpect.EOF)
        finally:
            release.touch()


class PassthroughTests(unittest.TestCase):
    def test_batch_and_unsupported_builds_forward_arguments(self):
        with tempfile.TemporaryDirectory(prefix="math-tui-passthrough-") as root:
            directory = Path(root)
            stub = directory / "math stub"
            stub.write_text('#!/bin/sh\nprintf "passed: %s\\n" "$@"\n')
            stub.chmod(0o700)
            cache = directory / "cache"
            env = dict(os.environ, TERM="xterm-256color",
                       MATH_TUI_KERNEL=str(stub), XDG_CACHE_HOME=str(cache))
            batch = subprocess.run(
                [str(LAUNCHER), "-run", "2 + 2"], env=env, text=True,
                capture_output=True, check=True,
            )
            self.assertEqual(batch.stdout, "passed: -run\npassed: 2 + 2\n")
            self.assertEqual(batch.stderr, "")

            child = pexpect.spawn(str(LAUNCHER), ["-noinit"], env=env, encoding="utf-8")
            try:
                child.expect_exact(UNSUPPORTED)
                child.expect_exact("passed: -noinit")
                child.expect(pexpect.EOF)
            finally:
                child.close()
            self.assertFalse(cache.exists())


if __name__ == "__main__":
    unittest.main()
