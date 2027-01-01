"""The Lua error catcher: errors are saved newest first, repeats count up, the old handler still runs."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402


class DebugTest(unittest.TestCase):
    def test_errors_saved_and_chained(self):
        env = Env()
        env.run(STUBS)
        env.run("""FLT.QUEST_DB = {}; FLT.QUEST_ENT = {}; PREV = 0
          local h = function() PREV = PREV + 1 end
          geterrorhandler = function() return h end
          seterrorhandler = function(f) h = f end""")
        env.load("Ess/QuestCore.lua")
        env.load("Ess/Debug.lua")
        r = env.run("""
          local h = geterrorhandler()
          h("boom"); h("other"); h("boom")
          local l = FLT.Ess.Debug.Log()
          return #l, l[1].msg, l[1].n, l[2].msg, PREV
        """)
        self.assertEqual(r, (2, "boom", 2, "other", 3))


if __name__ == "__main__":
    unittest.main()
