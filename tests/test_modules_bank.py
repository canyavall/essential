"""Modules on and off (Ess/ModuleManager.lua) and the Bank module (Essential_Bank/Bank.lua)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = r"""
NOW = 1797400000
time = function() return NOW end
UnitName = function() return "Hunt" end
GetRealmName = function() return "Larriane" end
FLT.Ess = FLT.Ess or {}
FLT.SafeCall = function(_, fn, ...) return fn(...) end
MSGS = {}
FLT.Msg = function(t) MSGS[#MSGS + 1] = t end
-- the AddOns list: installed, loaded now, on for the next reload
ADDONS = {}
for _, n in ipairs({ "Essential_Quests", "Essential_Auction", "Essential_Gathering", "Essential_Mobs", "Essential_Bank",
  "Essential_Test", "Essential_Sparkles", "Essential_Fishing", "Essential_Books", "LayerSwap" }) do
  ADDONS[n] = { loaded = true, on = true }
end
C_AddOns = {
  GetAddOnInfo = function(n) if ADDONS[n] then return n, n, "", true, nil end return nil, nil, nil, false, "MISSING" end,
  IsAddOnLoaded = function(n) return ADDONS[n] and ADDONS[n].loaded or false end,
  GetAddOnEnableState = function(n) return ADDONS[n] and ADDONS[n].on and 2 or 0 end,
  EnableAddOn = function(n) ADDONS[n].on = true end,
  DisableAddOn = function(n) ADDONS[n].on = false end,
}
ASKED = {}
FLT.UI = { Confirm = function(text, onYes, label) ASKED[#ASKED + 1] = { text = text, label = label }; onYes() end,
  RegisterPanel = function(spec) PANEL = spec end }
"""


class ModulesTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("Ess/ModuleManager.lua")
        # (no shipped module needs another one now: a made-up one that needs Quests)
        self.env.run("""local MM = FLT.Ess.ModuleManager
          local m = { key = "test", folder = "Essential_Test", label = "Test", desc = "", needs = { "quests" } }
          MM.LIST[#MM.LIST + 1] = m; MM.byKey.test = m""")

    def test_dependencies(self):
        r = self.env.run("""local MM = FLT.Ess.ModuleManager
          return table.concat(MM.NeededBy("quests"), ","), table.concat(MM.Needs("test"), ","), #MM.UsedBy("auction")""")
        self.assertEqual(r, ("test", "quests", 3))           # Gathering, Mobs, Bank work better with Auction

    def test_off_asks_and_takes_dependents(self):
        r = self.env.run("""local MM = FLT.Ess.ModuleManager
          MM.Toggle("quests", false)
          return ADDONS.Essential_Quests.on, ADDONS.Essential_Test.on, #ASKED, ASKED[1].text, ASKED[1].label,
            MM.State(MM.byKey.quests), MM.Pending()""")
        self.assertEqual(r[0:3], (False, False, 1))
        self.assertIn("Test needs Quests", r[3])
        self.assertIn("Dungeons & Raids", r[3])                  # what the core loses
        self.assertEqual(r[4], "Turn all off")
        self.assertEqual(r[5:], ("offAfterReload", True))

    def test_on_takes_what_it_needs_and_plain_switch_does_not_ask(self):
        r = self.env.run("""local MM = FLT.Ess.ModuleManager
          for _, n in ipairs({ "Essential_Quests", "Essential_Test", "Essential_Fishing" }) do ADDONS[n] = { loaded = false, on = false } end
          MM.Toggle("fishing", true)
          local quiet = #ASKED
          MM.Toggle("test", true)
          return quiet, ADDONS.Essential_Fishing.on, ADDONS.Essential_Quests.on, ADDONS.Essential_Test.on, ASKED[1].text""")
        self.assertEqual(r[0:4], (0, True, True, True))
        self.assertIn("Test needs Quests. Turn them on too?", r[4])

    def test_soft_losses_listed(self):
        r = self.env.run("""local _, lost = FLT.Ess.ModuleManager.Plan("auction", false); return table.concat(lost, "|")""")
        self.assertIn("Farming: what your loot and zones are worth", r)
        self.assertIn("Armory: Cheap Upgrades", r)

    def test_missing_message(self):
        self.env.run('FLT.Ess.ModuleManager.Missing("bank")')
        self.assertIn("Bank module is turned off", self.env.g.MSGS[1])


class BankTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME + r"""
        FLT.CharKey = function() return "Player-1" end
        FLT.ShowName = function(key, d) return d.name end
        NAMES = { [2589] = "Linen Cloth", [2592] = "Wool Cloth", [6948] = "Hearthstone" }
        QUAL = { [2589] = 1, [2592] = 1, [6948] = 1 }
        C_Item = { GetItemNameByID = function(id) return NAMES[id] end, GetItemQualityByID = function(id) return QUAL[id] end }
        OneForAllDB = { chars = {
          ["Player-1"] = { name = "Hunt", realm = "Larriane", class = "HUNTER", lv = 10, bags = { [6948] = 1, [2589] = 5 } },
          ["Player-2"] = { name = "Druid", realm = "Larriane", class = "DRUID", lv = 60, bags = { [2589] = 3 },
            bank = { [2589] = 20, [2592] = 40 }, bankAt = NOW - 86400 },
        } }
        """)
        self.env.load("Bank.lua")

    def test_characters_and_items(self):
        r = self.env.run("""local B = FLT.Ess.BankUI
          local cs = B.Characters()
          local bank = B.Items("Player-2", "bank"); local all = B.Items(nil, "both")
          return cs[1].d.name, cs[2].d.name, bank[2589], bank[6948], all[2589], PANEL.key""")
        self.assertEqual(r, ("Hunt", "Druid", 20, None, 28, "essbank"))

    def test_search_and_owners(self):
        r = self.env.run("""local B = FLT.Ess.BankUI
          local l = B.List(nil, "both", "cloth")
          local o = B.Owners(2589)
          return #l, l[1].name, l[2].name, #B.List(nil, "both", "6948"), o[1].name, o[1].bank, o[1].bags, o[2].name""")
        self.assertEqual(r, (2, "Linen Cloth", "Wool Cloth", 1, "Druid", 20, 3, "Hunt"))

    def test_sort_by_type_rarity_and_name(self):
        r = self.env.run("""local B = FLT.Ess.BankUI
          -- class IDs: Wool Cloth and Linen Cloth trade goods (7), Hearthstone miscellaneous (15), a sword weapon (2)
          NAMES[100] = "Sword"; QUAL[100] = 2; QUAL[2592] = 2
          OneForAllDB.chars["Player-1"].bags[100] = 1
          KIND = { [2589] = 7, [2592] = 7, [6948] = 15, [100] = 2 }
          C_Item.GetItemInfoInstant = function(id) return id, "Type" .. KIND[id], "", "", 1, KIND[id], 0 end
          local function names(l) local o = {}; for _, it in ipairs(l) do o[#o + 1] = it.name end; return table.concat(o, ",") end
          return names(B.List(nil, "both", "", "type")), B.List(nil, "both", "", "type")[2].kindName,
            names(B.List(nil, "both", "", "rarity")), names(B.List(nil, "both", "", "name"))""")
        # weapons, trade goods (better first), miscellaneous
        self.assertEqual(r[0], "Sword,Wool Cloth,Linen Cloth,Hearthstone")
        self.assertEqual(r[1], "Trade goods")
        self.assertEqual(r[2], "Sword,Wool Cloth,Hearthstone,Linen Cloth")
        self.assertEqual(r[3], "Hearthstone,Linen Cloth,Sword,Wool Cloth")

    def test_opening_the_bank_is_noted(self):
        """2026-12-24: nothing wrote bankAt any more, every bank showed as never opened."""
        env = Env()
        env.run(GAME + r"""
          NOW = 5000; time = function() return NOW end
          OneForAllDB, OneForAllCharDB = { chars = {} }, {}
          FLT.SafeCall = function(_, fn, ...) return fn(...) end
          FLT.CharKey = function() return "Player-1" end
          FLT.CharSave = function(t, d) t["Player-1"] = d end
          UnitXPMax = function() return 100 end
          BAGS = { [-1] = { { itemID = 2589, stackCount = 7 } } }
          C_Container = { GetContainerNumSlots = function(b) return BAGS[b] and 24 or 0 end,
            GetContainerItemInfo = function(b, s) return BAGS[b] and BAGS[b][s] end }
        """)
        env.load("Characters.lua")
        r = env.run("""
          local on
          for _, f in ipairs(CREATED) do local h = f._scripts and f._scripts.OnEvent; if h then on = function(e) h(f, e) end end end
          on("BANKFRAME_OPENED"); on("BANKFRAME_CLOSED")
          local d = OneForAllDB.chars["Player-1"]
          local at = d.bankAt
          on("PLAYER_LEVEL_UP")                                -- the character is saved again
          return d.bank[2589], at, d.bankAt, d.lv ~= nil
        """)
        self.assertEqual(r, (7, 5000, 5000, True))


if __name__ == "__main__":
    unittest.main()
