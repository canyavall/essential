"""A sound when a herb, ore or fishing pool is near (Essential_Gathering/Ess/GatherAlert.lua)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_gather import make_env  # noqa: E402

SETUP = r"""
SOUNDS, LINES = {}, {}
SOUNDKIT = { MAP_PING = 1, RAID_WARNING = 2 }
PlaySound = function(k) SOUNDS[#SOUNDS + 1] = k end
UIErrorsFrame = { AddMessage = function(_, t) LINES[#LINES + 1] = t end }
SOFT = nil
UnitExists = function(u) return u == "softinteract" and SOFT ~= nil end
UnitName = function(u) if u == "softinteract" then return SOFT end return "Me" end
InCombatLockdown = function() return FIGHT end
GATHER("Peacebloom", { { 2447, "Peacebloom", 3 } })
GATHER("Copper Vein", { { 2770, "Copper Ore" } }, 2575)
"""


class GatherAlertTest(unittest.TestCase):
    def setUp(self):
        self.env = make_env()
        self.env.run(SETUP)
        self.env.load("Ess/GatherAlert.lua")

    def test_found_only_for_kinds_switched_on(self):
        r = self.env.run("""local A = FLT.Ess.GatherAlert
          A.Settings().herb = true
          SOFT = "Copper Vein"; A.OnSoftTarget()            -- ore is off
          SOFT = "Peacebloom"; A.OnSoftTarget()
          return #SOUNDS, SOUNDS[1], LINES[1]""")
        self.assertEqual(r, (1, 1, "Herb found: Peacebloom"))

    def test_once_per_node_not_in_combat_and_loud(self):
        r = self.env.run("""local A = FLT.Ess.GatherAlert
          A.Settings().herb = true; A.Settings().loud = true
          SOFT = "Peacebloom"; A.OnSoftTarget(); A.OnSoftTarget()   -- the same node: once
          CLOCK = CLOCK + A.AGAIN + 1
          FIGHT = true; A.OnSoftTarget()                             -- in combat: quiet
          FIGHT = false; A.OnSoftTarget()
          SOFT = "Grumbling Bandit"; A.OnSoftTarget()                -- not a node
          return #SOUNDS, SOUNDS[1]""")
        self.assertEqual(r, (2, 2))

    def test_known_spot_near_on_the_minimap(self):
        r = self.env.run("""local A, P = FLT.Ess.GatherAlert, FLT.Ess.GatherPins
          A.Settings().mine = true; A.Settings().spots = true
          P.NearYards = function() return 40 end
          local spot = { node = "Copper Vein", k = "mine", x = 0.5, y = 0.5 }
          P.onDistance({ spot = spot }, 80)                         -- outside the ring
          P.onDistance({ spot = spot }, 30)
          CLOCK = CLOCK + 10
          P.onDistance({ spot = { node = "Copper Vein", k = "mine", last = time() - 60 } }, 10)   -- just picked: quiet
          P.onDistance({ spot = { node = "Peacebloom", k = "herb" } }, 10)   -- herbs off
          return #SOUNDS, LINES[1]""")
        self.assertEqual(r, (1, "Ore spot nearby: Copper Vein"))


if __name__ == "__main__":
    unittest.main()
