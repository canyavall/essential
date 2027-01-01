"""The header's class + archetype pick: FLT.ViewClass for the tabs, FLT.Who.UnitClass / Who.DB for the Gear Value,
own class = the Gear Value spec, menu and button."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env as auction_env  # noqa: E402

GAME = r"""
UnitClass = function(u) return "Hunter", "HUNTER", 3 end
OneForAllCharDB = OneForAllCharDB or {}
FLT.GEAR_WEIGHTS = { HUNTER = { specs = { { name = "Beast Mastery" }, { name = "Marksmanship" }, { name = "Survival" } } },
                     MAGE = { specs = { { name = "Arcane" }, { name = "Fire" }, { name = "Frost" } } } }
SPECS_SET = {}
FLT.GearValue = { Retarget = function() RETARGETED = (RETARGETED or 0) + 1 end,
                  SetSpec = function(i) OneForAllCharDB.gearSpec = i; SPECS_SET[#SPECS_SET + 1] = i or "active" end }
FLT.UI.ActiveTab = function() return "x" end
REFRESHED = 0
FLT.UI.EnsurePanel = function() return { IsShown = function() return true end, Refresh = function() REFRESHED = REFRESHED + 1 end } end
LOCALIZED_CLASS_NAMES_MALE = { HUNTER = "Hunter", MAGE = "Mage" }
"""


def make_env():
    env = auction_env()
    env.run(GAME)
    env.load("Characters.lua")
    env.load("Ess/ViewAs.lua")
    return env


class ViewTest(unittest.TestCase):
    def test_own_class_sets_gear_spec(self):
        env = make_env()
        r = env.run("""
          local V = FLT.Ess.View
          V.Pick("HUNTER:2")
          return FLT.ViewClass(), FLT.ViewOther(), OneForAllCharDB.gearSpec, V.Label(), select(2, FLT.Who.UnitClass("player")),
                 FLT.Who.DB() == OneForAllCharDB, REFRESHED
        """)
        self.assertEqual(r, ("HUNTER", None, 2, "Hunter  ·  Marksmanship", "HUNTER", True, 1))

    def test_other_class_browses(self):
        env = make_env()
        r = env.run("""
          local V = FLT.Ess.View
          OneForAllCharDB.gearSpec = 1
          local seen = 0
          V.OnChange(function() seen = seen + 1 end)
          V.Pick("MAGE:3")
          local cls = select(2, FLT.Who.UnitClass("player"))
          local other = FLT.Who.DB()
          local a = { FLT.ViewClass(), FLT.ViewOther(), cls, other.gearSpec, OneForAllCharDB.gearSpec, V.Label(), seen,
                      (select(2, FLT.Who.UnitClass("target"))) }
          V.Pick("HUNTER:")                                   -- back to your own, active talents
          a[#a + 1] = tostring(FLT.ViewOther())
          a[#a + 1] = SPECS_SET[#SPECS_SET]
          return unpack(a)
        """)
        self.assertEqual(r, ("MAGE", "MAGE", "MAGE", 3, 1, "Mage  ·  Frost", 1, "HUNTER", "nil", "active"))

    def test_menu_and_quest_filter(self):
        env = make_env()
        r = env.run("""
          local V = FLT.Ess.View
          local items = V.MenuItems()
          local hunter
          for _, it in ipairs(items) do if it.key == "HUNTER:" then hunter = it end end
          local Q = FLT.Ess.Quest
          FLT.QUEST_ENT = FLT.QUEST_ENT or {}
          return #items, hunter.children[1].label, #hunter.children, hunter.checked
        """)
        self.assertEqual(r, (9, "Active spec", 4, True))

    def test_a_broken_listener_is_logged(self):
        env = make_env()
        r = env.run("""
          TAGS, AFTER = {}, false
          FLT.SafeCall = function(tag, fn, ...) local ok = pcall(fn, ...); if not ok then TAGS[#TAGS + 1] = tag end return ok end
          FLT.Ess.View.OnChange(function() error("x") end)
          FLT.Ess.View.OnChange(function() AFTER = true end)
          FLT.Ess.View.Pick("MAGE:1")
          return TAGS[1], AFTER
        """)
        self.assertEqual(r, ("ViewAs", True))


if __name__ == "__main__":
    unittest.main()


class WantShownTest(unittest.TestCase):
    def test_ldb_buttons_wanted(self):
        env = make_env()
        env.load("Ess/Modules.lua")
        r = env.run("""
          local function btn(n) return { GetName = function() return n end } end
          local objs = { LayerSwap = { db = { hide = false } }, Hidden = { db = { hide = true } }, NoDb = {} }
          LibStub = function() return { objects = objs } end
          local W = FLT.Ess.WantShown
          return W(btn("LibDBIcon10_LayerSwap")), W(btn("LibDBIcon10_Hidden")), W(btn("LibDBIcon10_NoDb")),
                 W(btn("LibDBIcon10_Gone")), W(btn("SomeOtherButton"))
        """)
        self.assertEqual(r, (True, False, True, False, False))
