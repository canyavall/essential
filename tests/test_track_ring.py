"""The minimap tracking ring: 80% of the minimap radius (auto) or a fixed distance; it follows the zoom; /ess ring toggles it."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402


class TrackRingTest(unittest.TestCase):
    def test_radius_zoom_and_toggle(self):
        env = Env()
        env.run(STUBS)
        env.run("FLT.QUEST_DB = {}; FLT.QUEST_ENT = {}; MSGS = {}; FLT.Msg = function(s) MSGS[#MSGS + 1] = s end")
        env.load("Ess/QuestCore.lua")
        env.load("Ess/TrackRing.lua")
        r = env.run("""
          local TR = FLT.Ess.TrackRing
          Minimap = CreateFrame("Frame")
          TR.Update()                                   -- builds the ring without errors
          local r0, r4, rin = TR.Radius(110, 0, false, 140), TR.Radius(110, 4, false, 140), TR.Radius(30, 0, true, 140)
          TR.Slash("")
          local off = TR.Settings().enabled
          local auto = math.floor(TR.Yards() + 0.5)    -- 80% of the minimap's 233 yd radius (zoom 0, outdoors)
          TR.Slash("150")
          local fixed = TR.Yards()
          TR.Slash("auto")
          return math.floor(r0 + 0.5), math.floor(r4 + 0.5), rin, off, TR.Settings().enabled, auto, fixed, TR.Settings().yards, TR._tex ~= nil
        """)
        # 110 yd on a 466.67 yd wide, 140 px minimap = 33 px radius; at zoom 4 (200 yd) = 77 px; indoors 30 of 300 yd = 14 px
        self.assertEqual(r, (33, 77, 14, False, True, 187, 150, None, True))

if __name__ == "__main__":
    unittest.main()
