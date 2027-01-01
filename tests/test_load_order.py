"""The core's own code loads in the game's order from an empty namespace (2026-12-21: after the Quests module moved out,
nothing made FLT.Ess before Ess/Debug.lua used it - every test had made it itself, so none saw it)."""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env, ESS  # noqa: E402


class LoadOrderTest(unittest.TestCase):
    def test_data_makes_the_namespace(self):
        env = Env()
        env.run("FLT.Ess = nil")
        env.load("Data.lua")
        self.assertIsNotNone(env.flt.Ess)
        self.assertEqual(env.run("return Essential == FLT"), True)   # the modules reach the core through it

    def test_nothing_in_ess_before_data_uses_it(self):
        # the files the TOC loads before Data.lua must not touch FLT.Ess
        files = []
        for line in open(os.path.join(ESS, "Essential.toc"), encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#"):
                files.append(line.replace("\\", "/"))
        before = files[:files.index("Data.lua")]
        for f in before:
            text = open(os.path.join(ESS, f), encoding="utf-8", errors="replace").read()
            self.assertIsNone(re.search(r"FLT\.Ess\b", text), f)

    def test_ess_xml_loads_after_data_without_errors_from_a_missing_namespace(self):
        env = Env()
        env.run("FLT.Ess = nil")
        env.load("Data.lua")
        xml = open(os.path.join(ESS, "Ess", "Ess.xml"), encoding="utf-8").read()
        for f in re.findall(r'file="([^"]+)"', xml):
            try:
                env.load("Ess/" + f)
            except Exception as e:  # other gaps of the mock game are fine here; a missing namespace is not
                self.assertNotIn("field 'Ess'", str(e), f)


if __name__ == "__main__":
    unittest.main()
