import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

FIXTURE = r"""
local _, FLT = ...
FLT.QUEST_DB = {
  [1] = { n = "Wolves", lv = 5, rl = 3, side = "A", txt = "Kill 8 wolves.", st = "n10", fi = "n10", ob = "n20", nx = 2 },
  [2] = { n = "More Wolves", lv = 6, rl = 4, side = "A", st = "n10", fi = "n11", ob = "i100", pre = "1", nx = 3 },
  [3] = { n = "Wolf King", lv = 8, rl = 6, side = "A", st = "n11", fi = "n11", ob = "i101", pre = "2" },
  [4] = { n = "Horde Thing", lv = 5, rl = 1, side = "H", ob = "i100" },
  [5] = { n = "Mage Only", lv = 10, rl = 8, cls = 128, tag = "C" },
  [6] = { n = "Group Pre", lv = 20, rl = 15, preg = "1,2" },
  [7] = { n = "Exclusive", lv = 5, rl = 1, ex = "8" },
  [8] = { n = "Other Branch", lv = 5, rl = 1 },
  [9] = { n = "Starter Item", lv = 5, rl = 1, st = "i200", src = 201 },
}
FLT.QUEST_ENT = { n10 = { "Guard Bob", 1429, 12, 40.5, 60.1 }, i100 = { "Wolf Pelt", "20" } }
FLT.QUEST_SORTS = { [-82] = "Shaman" }
FLT.QUEST_AREA_MAP = { [12] = 1429 }
"""


class QuestCoreTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        fn = self.env.g.loadstring(FIXTURE)
        fn("Essential", self.env.flt)
        self.env.load("Ess/QuestCore.lua")
        self.Q = self.env.flt.Ess.Quests

    def test_rewards_gear_seen_and_log(self):
        r = self.env.run("""local Q = FLT.Ess.Quests
          OneForAllDB = {}
          FLT.QUEST_REWARDS = { items = "500,0,1,Wolf Cloak\\n501,0,1/2,Pelt Boots\\n502,12,3,Crown\\n" }
          local gear1, gear2 = #Q.Rewards(1).gear, Q.Rewards(2).gear[1]
          -- an NPC offers quest 1: a cloak to choose, money and XP
          GetQuestID = function() return 1 end
          GetNumQuestRewards = function() return 0 end
          GetNumQuestChoices = function() return 2 end
          GetQuestItemInfo = function(kind, i) return "x", 1, 1, 2, true end
          GetQuestItemLink = function(kind, i) return "|Hitem:" .. (499 + i) .. ":0|h" end
          GetRewardMoney = function() return 1500 end
          GetRewardXP = function() return 420 end
          UnitLevel = function() return 4 end
          Q.CaptureGossipRewards()
          local w = Q.Rewards(1)
          -- quest 3 from the log: one item you get, the selection comes back
          SELECTED = 7
          GetQuestLogIndexByID = function(q) return q == 3 and 2 or 0 end
          GetQuestLogSelection = function() return SELECTED end
          SelectQuestLogEntry = function(i) SELECTED = i end
          GetNumQuestLogRewards = function() return 1 end
          GetQuestLogRewardInfo = function(i) return "Crown", 1, 1, 3, true, 502 end
          GetNumQuestLogChoices = function() return 0 end
          GetQuestLogRewardMoney = function() return 0 end
          local e3 = Q.CaptureLogRewards(3)
          return gear1, gear2, #w.seen.c, w.seen.c[2][1], w.seen.m, w.seen.xp, w.seen.lv, #w.gear,
            e3.r[1][1], SELECTED, #Q.Rewards(3).gear, Q.CaptureLogRewards(4)""")
        # quest 1: both gear items known; seen: two choices (500, 501), 15 s, 420 XP at 4; no extra gear left
        self.assertEqual(r, (2, 501, 2, 501, 1500, 420, 4, 0, 502, 7, 0, None))

    def status(self, qid):
        return self.Q.Status(qid)

    def test_lookup_and_entities(self):
        self.assertEqual(self.Q.Name(1), "Wolves")
        name, m, area, x, y = self.Q.Ent("n", 10)
        self.assertEqual((name, m, area, x, y), ("Guard Bob", 1429, 12, 40.5, 60.1))
        self.assertIsNone(self.Q.Ent("n", 999))
        self.assertEqual(self.Q.ZoneName(-82), "Shaman")
        self.assertEqual(self.Q.ZoneName(12), "Area12")

    def test_status_flow(self):
        self.assertEqual(self.status(1), "avail")
        self.assertEqual(self.status(2), "locked")
        self.env.state.done[1] = True
        self.Q.InvalidateLog()
        self.assertEqual(self.status(1), "done")
        self.assertEqual(self.status(2), "avail")
        self.env.state.log[1] = self.env.lua.eval("{ id = 2, complete = false }")
        self.Q.InvalidateLog()
        self.assertEqual(self.status(2), "log")
        self.env.state.log[1] = self.env.lua.eval("{ id = 2, complete = true }")
        self.Q.InvalidateLog()
        self.assertEqual(self.status(2), "complete")

    def test_side_class_level(self):
        self.assertEqual(self.status(4), "na")       # Horde quest, Alliance player
        self.assertEqual(self.status(5), "na")       # Mage quest, Warrior player
        self.env.state["class"] = "MAGE"
        self.assertEqual(self.status(5), "avail")
        self.env.state.level = 2
        self.assertEqual(self.status(1), "low")

    def test_all_of_and_exclusive(self):
        self.env.state.done[1] = True
        self.assertEqual(self.status(6), "locked")
        self.env.state.done[2] = True
        self.assertEqual(self.status(6), "avail")
        self.env.state.done[8] = True
        self.assertEqual(self.status(7), "na")

    def test_chain(self):
        self.assertEqual(Env.pylist(self.Q.Chain(2)), [1, 2, 3])
        self.assertEqual(Env.pylist(self.Q.Chain(1)), [1, 2, 3])
        self.assertEqual(Env.pylist(self.Q.Prev(3)), [2])
        nxt = Env.pylist(self.Q.Next(1))
        self.assertEqual(nxt[0], 2)
        self.assertIn(6, nxt)                       # all-of prerequisite counts as a next step

    def test_item_index_and_verdict(self):
        roles = {(e.qid, e.role) for e in Env.pylist(self.Q.ItemQuests(100))}
        self.assertEqual(roles, {(2, "objective"), (4, "objective")})
        self.assertEqual({e.qid for e in Env.pylist(self.Q.ItemQuests(201))}, {9})
        _, verdict = self.Q.ItemVerdict(100)
        self.assertEqual(verdict, "future")
        self.env.state.log[1] = self.env.lua.eval("{ id = 2, complete = false }")
        self.Q.InvalidateLog()
        self.assertEqual(self.Q.ItemVerdict(100)[1], "needed")
        self.env.state.log[1] = None
        self.env.state.done[1] = True
        self.env.state.done[2] = True
        self.Q.InvalidateLog()
        self.assertEqual(self.Q.ItemVerdict(100)[1], "leftover")
        self.assertIsNone(self.Q.ItemVerdict(555))

    def test_scan_bags(self):
        self.env.state.bags[0] = self.env.lua_list([100, 555, 100])
        self.env.state.done[1] = True
        self.env.state.done[2] = True
        res = Env.pylist(self.Q.ScanBags())
        self.assertEqual(len(res), 1)
        self.assertEqual((res[0].itemID, res[0].verdict), (100, "leftover"))

    def test_search(self):
        f = self.env.lua.table()
        f.text = "wol"
        self.assertEqual(Env.pylist(self.Q.Search(f)), [1, 2, 3])
        f.text = "3"
        self.assertEqual(Env.pylist(self.Q.Search(f)), [3])
        g = self.env.lua.table()
        g.mine = True
        ids = Env.pylist(self.Q.Search(g))
        self.assertNotIn(4, ids)
        self.assertNotIn(5, ids)
        h = self.env.lua.table()
        h.tag = "C"
        self.assertEqual(Env.pylist(self.Q.Search(h)), [5])
        k = self.env.lua.table()
        k.minLevel, k.maxLevel = 6, 8
        self.assertEqual(Env.pylist(self.Q.Search(k)), [2, 3])


if __name__ == "__main__":
    unittest.main()
