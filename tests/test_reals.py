"""Tarnished Undermine Reals (Reals.lua): a currency in Forever, not an item."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = r"""
CLOCK, HAVE, LOOT, HANDLER = 1000, nil, {}, nil
GetTime = function() return CLOCK end
GetServerTime = function() return CLOCK end
GetQuestResetTime = function() return 5000 end
UnitLevel = function() return 60 end
C_Item = { GetItemCount = function() return 0 end }
C_CurrencyInfo = { GetCurrencyInfo = function(id) return id == 3469 and HAVE and { quantity = HAVE } or nil end }
GetNumLootItems = function() return #LOOT end
GetLootSlotLink = function(i) return LOOT[i][1] end
GetLootSourceInfo = function(i) return "Creature-0-1-2-3-" .. LOOT[i][2] .. "-0000" end
GetMerchantNumItems = function() return 1 end
GetMerchantItemLink = function() return "|cff|Hitem:272406::|h[Channeler's Ring]|h|r" end
GetMerchantItemCostInfo = function() return 1 end
GetMerchantItemCostItem = function() return 1, 60, "|cff|Hcurrency:3469:0|h[Tarnished Undermine Real]|h|r", "Tarnished Undermine Real" end
FLT.SafeCall = function(_, fn, ...) return fn(...) end
FLT.DUNGEONS = { { bosses = { { npcID = 10363, name = "Drakkisath" }, { npcID = 9736, name = "Zigris" } } } }
FLT.REAL_REWARDS = { { 272406, "Channeler's Ring", "gear", 3, 75 } }
OneForAllDB = { reals = { bosses = { [10363] = 0, [9736] = 2 } } }
OneForAllCharDB = {}
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, _, fn) HANDLER = fn end } end
function EV(e) HANDLER(nil, e) end
REAL = "|cff|Hcurrency:3469:1|h[Tarnished Undermine Real]|h|r"
"""


class RealsTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("Reals.lua")

    def test_count_is_the_currency(self):
        self.assertEqual(self.env.run("local a = FLT.Reals.Count(); HAVE = 82; return a, FLT.Reals.Count()"), (0, 82))

    def test_looted_real_belongs_to_its_boss(self):
        r = self.env.run("""
          local R, B = FLT.Reals, FLT.DUNGEONS[1].bosses
          EV("PLAYER_LOGIN"); HAVE = 80; EV("CURRENCY_DISPLAY_UPDATE"); local first = R.Today()  -- (what is there is no gain)
          LOOT = { { REAL, 10363 } }; EV("LOOT_READY"); HAVE = 81; EV("CURRENCY_DISPLAY_UPDATE")
          return first, R.Today(), R.Got(B[1]), R.Gives(nil, B[1])
        """)
        self.assertEqual(r, (0, 1, 1, 1, True))

    def test_wrongly_learned_bosses_are_forgotten_once(self):
        r = self.env.run("""
          local b = OneForAllDB.reals.bosses
          FLT.Reals.Cost(1); local drakk, zigris = b[10363], b[9736]
          LOOT = { { "|Hitem:1::|h[x]|h", 10363 } }; EV("LOOT_READY"); FLT.Reals.Cost(1)
          return drakk, zigris, b[10363]
        """)
        self.assertEqual(r, (None, 2, 0))

    def test_merchant_price(self):
        r = self.env.run("local a, s = FLT.Reals.Cost(272406); EV('MERCHANT_SHOW'); local b, t = FLT.Reals.Cost(272406); return a, s, b, t")
        self.assertEqual(r, (75, False, 60, True))


if __name__ == "__main__":
    unittest.main()
