"""Layers (addons/Essential/Ess/Layers.lua): the layer read from the creatures you see."""
import os
import unittest

from lupa.lua51 import LuaRuntime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STUBS = r"""
CLOCK, GUIDS, INSIDE, REFRESHED = 1000, {}, false, 0
function GetTime() return CLOCK end
function IsInInstance() return INSIDE end
function UnitGUID(u) return GUIDS[u] end
function UnitPlayerControlled() return false end
function CreateFrame() return { RegisterEvent = function() end, SetScript = function(_, _, f) HANDLER = f end } end
FLT = { Ess = {}, SafeCall = function(_, f, ...) return f(...) end, InfoBar = { Refresh = function() REFRESHED = REFRESHED + 1 end } }
function EVENT(...) HANDLER(nil, ...) end
function NPC(server, zone) GUIDS.target = "Creature-0-" .. server .. "-1-" .. zone .. "-1234-000012ABCD"; EVENT("PLAYER_TARGET_CHANGED") end
"""


class LayersTest(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(STUBS)
        with open(os.path.join(ROOT, "addons", "Essential", "Ess", "Layers.lua"), encoding="utf-8") as h:
            self.lua.eval("function(s) assert(loadstring(s))('Essential', FLT) end")(h.read())
        self.lua.execute("Y = FLT.Ess.Layers")

    def test_the_zone_number_is_the_layer(self):
        L = self.lua.eval
        self.assertIsNone(L("Y.Layer()"))
        self.lua.execute("NPC(5000, 150477)")
        self.assertEqual(L("Y.Layer()"), ("150477", "1"))
        self.lua.execute("NPC(6123, 150477)")  # another server number, same layer: no refresh
        self.assertEqual((L("Y.Layer()"), L("REFRESHED")), (("150477", "1"), 1))
        self.lua.execute("CLOCK = CLOCK + 601")
        self.assertIsNone(L("Y.Layer()"))
        self.lua.execute("NPC(1, 9); EVENT('PLAYER_ENTERING_WORLD')")
        self.assertIsNone(L("Y.Layer()"))
        self.lua.execute("INSIDE = true; NPC(1, 9)")
        self.assertIsNone(L("Y.Layer()"))

    def test_only_creatures(self):
        self.assertIsNone(self.lua.eval("Y.Parse('Pet-0-100-0-150477-1234-000012ABCD')"))
        self.assertIsNone(self.lua.eval("Y.Parse('Player-100-0001')"))
        self.assertEqual(self.lua.eval("Y.Parse('Vehicle-0-100-0-150477-1234-000012ABCD')"), ("150477", "0"))


if __name__ == "__main__":
    unittest.main()
