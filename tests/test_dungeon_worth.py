"""Dungeon page > "Worth it?" (Ess/DungeonWorth.lua): upgrades and wishlist items, open quests, reputation per quest, kill and run."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env as auction_env  # noqa: E402

DATA = r"""
DUNGEON = { key = "strat", name = "Stratholme", instanceID = 329,
  bosses = { { name = "Barthilas", npcID = 10435, loot = { { 1, "Same" }, { 2, "Helm" }, { 3, "Ring" } } },
             { name = "Rivendare", npcID = 10440, loot = { { 2, "Helm" }, { 4, "Wished" } } }, { name = "Other class", npcID = 5, loot = { { 5, "Sword" } } } },
  trashLoot = { { 6, "Cloak" } },
  quests = { { id = 10, name = "Done" }, { id = 11, name = "Open" }, { id = 12, name = "Later" }, { id = 13, name = "Other side" } } }
KINDS = { [2] = { "up", 4 }, [3] = { "up", 9 }, [5] = { "up", 50 }, [6] = { "new" }, [20] = { "up", 7 }, [30] = { "up", 3 }, [31] = { "up", 5 } }
CACHED, ASKED = {}, 0
C_Item = C_Item or {}
C_Item.IsItemDataCachedByID = function(id) return CACHED[id] ~= false end
C_Item.RequestLoadItemDataByID = function() ASKED = ASKED + 1 end
FLT.GearValue = { Change = function(id) if KINDS[id] then return unpack(KINDS[id]) end return "down", 1 end, Pct = function(p) return tostring(p) end }
FLT.IsOnWishlist = function(id) return id == 4 end
FLT.BossForMe = function(b) return b.npcID ~= 5 end
FLT.GetDropChance = function(_, boss, id) return id == 3 and boss == "Barthilas" and 12 or nil end
FLT.QUEST_REWARDS = { items = "\n20,0,11,Quest Cloak\n21,0,11/12,Bad Boots\n" }
FLT.DUNGEON_REP = { quests = "11=529:150,72:25\n12=529:100\n10=529:999", kill = { [10435] = { 529, 25, 8 }, [10440] = { 529, 50, 8 } },
  trash = { { 329, 529, 6, 5, 5 }, { 289, 749, 6, 5, 5 } } }
FLT.ARMORY_REPUTATION = { { id = 529, n = "Argent Dawn", i = { { 30, "Old", "Neck", 3, 1, 4, "gear" }, { 31, "Mantle", "Shoulder", 3, 1, 7, "gear" },
  { 32, "Recipe", nil, 1, 1, 6, "recipe" } } } }
STATUS = { [10] = "completed", [11] = "available", [12] = "unavailable", [13] = "unavailable" }
FLT.UI.QualityColor = function() return 1, 1, 1 end
FLT.UI.DungeonHelpers = { getDungeonQuestStatus = function(_, q) return STATUS[q.id] end,
  getUnavailableReason = function(q) if q.id == 12 then return "level", 60 end return "side", "Horde" end }
REP = { [529] = { 6, 100, 12000 }, [72] = { 5, 10, 6000 } }
FLT.Who = { Standing = function(f) if REP[f] then return unpack(REP[f]) end return false end }
RUNS = {}
FLT.RunTracker = { Runs = function() return RUNS end }
OneForAllCharDB = {}
"""


def make_env():
    env = auction_env()
    env.run(DATA)
    env.run("FLT.Ess.BattleTracker = { Standings = function() local t = {}; for f, v in pairs(NOW or {}) do t[f] = { v = v } end return t end }")
    env.load("Ess/DungeonStats.lua")
    env.load("Ess/DungeonWorth.lua")
    return env


class DungeonWorthTest(unittest.TestCase):
    def test_items(self):
        r = make_env().run("""
          local list, pending = FLT.Ess.DungeonWorth.Items(DUNGEON)
          local ids = {}; for i, e in ipairs(list) do ids[i] = e.id end
          return table.concat(ids, ","), pending, list[1].from[1].chance, #list[2].from, list[4].from[1].boss == nil, list[3].wish
        """)
        # best first; the two-boss helm once with both; a boss of another class left out; trash last (no percent)
        self.assertEqual(r[0], "3,2,4,6")
        self.assertEqual(r[1:], (0, 12, 2, True, True))

    def test_items_not_loaded_yet(self):
        r = make_env().run("CACHED[2] = false; local _, n = FLT.Ess.DungeonWorth.Items(DUNGEON); return n, ASKED")
        self.assertEqual(r, (1, 1))

    def test_quests(self):
        r = make_env().run("""
          local q = FLT.Ess.DungeonWorth.Quests(DUNGEON)
          return #q, q[1].q.id, q[1].up.id, #q[1].items, #q[1].rep, q[2].q.id, q[2].level
        """)
        self.assertEqual(r, (2, 11, 20, 1, 2, 12, 60))

    def test_reputation(self):
        r = make_env().run("""
          RUNS = { { key = "strat", rep = { [529] = 400 } }, { key = "strat", rep = { [529] = 200, [609] = 30 } }, { key = "strat" }, { key = "x", rep = { [59] = 9 } } }
          local l = FLT.Ess.DungeonWorth.Reputation(DUNGEON)
          local a = l[1]
          local names = {}; for i, e in ipairs(l) do names[i] = e.id end
          return table.concat(names, ","), a.quests, a.bosses, a.trash, a.mine, a.runs, a.ahead.all, #a.ahead.ups, a.ahead.ups[1].id, a.name
        """)
        self.assertEqual(r, ("529,609,72", 250, 75, "5", 300, 2, 2, 1, 31, "Argent Dawn"))

    def test_reputation_caps(self):
        r = make_env().run("""
          REP[529] = { 7, 0, 21000 }; local a = FLT.Ess.DungeonWorth.Reputation(DUNGEON)[1]; local trash, bosses = a.trash, a.bosses
          REP[529] = { 8, 0, 999 }; local b; for _, e in ipairs(FLT.Ess.DungeonWorth.Reputation(DUNGEON)) do if e.id == 529 then b = e end end
          return trash, bosses, a.useful, b.useful, b.ahead.all
        """)
        self.assertEqual(r, (None, 75, True, False, 0))  # normal enemies stop after Honored, all of it at Exalted

    def test_run_reputation(self):
        r = make_env().run("""
          local W, RT = FLT.Ess.DungeonWorth, FLT.RunTracker
          RUNS = { { key = "strat", t0 = 5 } }
          NOW = { [529] = 1000, [72] = 50 }; RT.active = DUNGEON; W.Watch()
          NOW = { [529] = 1100, [72] = 50 }; W.Watch()                      -- a reload inside changes nothing
          RT.active = nil; NOW = { [529] = 1375, [72] = 50 }; W.Watch()
          local first = RUNS[1].rep[529]
          NOW = { [529] = 9000 }; W.Watch()                                 -- outside: not counted
          RT.active = DUNGEON; W.Watch(); NOW = { [529] = 9010 }; RT.active = nil; W.Watch() -- the same run again: added
          RT.active = DUNGEON; W.Watch(); NOW = { [529] = 9999 }
          table.insert(RUNS, 1, { key = "scholo", t0 = 9 }); RT.active = { key = "scholo", instanceID = 289 }; W.Watch()
          return first, RUNS[2].rep[529], RUNS[2].rep[72], RUNS[1].rep, OneForAllCharDB.repIn.run
        """)
        self.assertEqual(r, (375, 385 + 989, None, None, 9))

    def test_view(self):
        r = make_env().run("""
          local detail = CreateFrame("Frame"); local band = CreateFrame("Frame", nil, detail); band.GetParent = function() return detail end
          band.headButton = function(text) return FLT.UI.GoldButton(band, text, 20, 20) end; band.paintHeads = function() end
          local btn = FLT.Ess.DungeonWorthButton(band, function() return DUNGEON end)
          local ov = FLT.Ess.DungeonWorth._open(); ov:Refresh()
          for _, k in ipairs({ "all", "items", "quests", "rep" }) do ov:Pick(k) end
          DUNGEON = { key = "x", name = "Empty", bosses = {} }; ov:Refresh()
          return btn ~= nil and ov ~= nil
        """)
        self.assertTrue(r)


if __name__ == "__main__":
    unittest.main()
