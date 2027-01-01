"""Static checks: every Lua file compiles under Lua 5.1, every file a TOC / Ess.xml lists exists."""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lupa import lua51  # noqa: E402

from wowenv import ESS, ROOT  # noqa: E402

LUA = lua51.LuaRuntime(unpack_returned_tuples=True)


def lua_files(base):
    for root, _d, files in os.walk(base):
        for f in files:
            if f.endswith(".lua"):
                yield os.path.join(root, f)


def compile_errors(base):
    errs = []
    for path in lua_files(base):
        with open(path, encoding="utf-8-sig", errors="replace") as fh:
            src = fh.read()
        res = LUA.globals().loadstring(src, "@" + os.path.relpath(path, base))
        if isinstance(res, tuple) and res[0] is None:
            errs.append(res[1])
    return errs


class StaticTest(unittest.TestCase):
    def test_checker_detects_errors(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "bad.lua"), "w") as fh:
                fh.write("local = 1")
            self.assertEqual(len(compile_errors(d)), 1)

    def test_essential_compiles(self):
        self.assertEqual(compile_errors(ESS), [])

    def test_modules_compile(self):
        self.assertEqual(compile_errors(os.path.join(ROOT, "modules")), [])

    def test_dungeon_map_route_is_declared_before_its_use(self):
        """2026-12-24: declared below the tooltip that reads it, "This dungeon's path is approximate" never showed."""
        with open(os.path.join(ESS, "UI", "DungeonMap.lua"), encoding="utf-8") as fh:
            src = fh.read()
        self.assertEqual(src.count("local route "), 1)
        self.assertLess(src.index("local route "), src.index("route.approx"))

    def test_toc_files_exist(self):
        toc = os.path.join(ESS, "Essential.toc")
        with open(toc, encoding="utf-8") as fh:
            lines = [ln.strip() for ln in fh if ln.strip() and not ln.startswith("#")]
        missing = [ln for ln in lines if not os.path.exists(os.path.join(ESS, ln.replace("\\", os.sep)))]
        self.assertEqual(missing, [])
        self.assertIn("Ess\\Ess.xml", lines)
        self.assertEqual(lines[-1], "Ess\\Ess.xml", "Essential's code must load last")

    def test_ess_xml_files_exist(self):
        with open(os.path.join(ESS, "Ess", "Ess.xml"), encoding="utf-8") as fh:
            files = re.findall(r'file="([^"]+)"', fh.read())
        self.assertTrue(files)
        for f in files:
            self.assertTrue(os.path.exists(os.path.join(ESS, "Ess", f.replace("\\", os.sep))), f)

    def test_toc_metadata(self):
        with open(os.path.join(ESS, "Essential.toc"), encoding="utf-8") as fh:
            toc = fh.read()
        self.assertIn("## Title: |cff66ccffEssential|r", toc)
        self.assertIn("## Group: Essential", toc)
        self.assertIn("## SavedVariables: OneForAllDB", toc)   # settings carry over from OneForAll
        self.assertIsNone(re.search(r"AddOns\\+OneForAll\\", toc))

    def test_no_oneforall_asset_paths(self):
        bad = []
        for path in lua_files(ESS):
            with open(path, encoding="utf-8", errors="replace") as fh:
                if re.search(r"AddOns\\+OneForAll\\", fh.read()):
                    bad.append(path)
        self.assertEqual(bad, [])


if __name__ == "__main__":
    unittest.main()
