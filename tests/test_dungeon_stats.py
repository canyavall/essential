"""Dungeon statistics: numbers from the run tracker's runs (runs, completed, boss kills, loot per boss) and the
Statistics button that UI/Dungeons.lua adds to a dungeon page."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env as auction_env  # noqa: E402

DATA = r"""
FLT.QoL = { Money = function(c) return c .. "c" end }
DUNGEON = { key = "dm", name = "The Deadmines", bosses = {
  { name = "Rhahk'Zor", loot = { { 872, "Rockslicer", "Two-Hand, Axe", 3 } } },
  { name = "Edwin VanCleef", loot = { { 5193, "Cape of the Brotherhood", "Back", 3 }, { 872, "Rockslicer", "x", 3 } } },
} }
FLT.DUNGEONS = { DUNGEON }
OneForAllCharDB = { runs = {
  { key = "dm", t0 = 1000, ts = 1000, t1 = 2800, done = true, gold = 500, deaths = 1,
    kills = { ["Rhahk'Zor"] = 120, ["Edwin VanCleef"] = 1700 }, loot = { 5193 }, items = { [5193] = 1, [2589] = 6 } },
  { key = "dm", t0 = 5000, ts = 5000, t1 = 7400, done = true, gold = 300,
    kills = { ["Rhahk'Zor"] = 180, ["Edwin VanCleef"] = 2300 }, items = { [872] = 1, [2589] = 4 } },
  { key = "dm", t0 = 9000, kills = { ["Rhahk'Zor"] = 100 }, loot = { 872 } },   -- older run: no item counts, not finished
  { key = "wc", t0 = 9500, done = true, kills = {}, items = { [1] = 1 } },       -- another dungeon
} }
"""


def make_env():
    env = auction_env()
    env.run(DATA)
    env.load("UI/RunTracker.lua")
    env.load("Ess/DungeonStats.lua")
    return env


class DungeonStatsTest(unittest.TestCase):
    def test_numbers_from_runs(self):
        env = make_env()
        r = env.run("""
          local s = FLT.Ess.DungeonStats.Stats(DUNGEON)
          local items = {}
          for _, it in ipairs(s.items) do items[it.id] = { it.n, it.boss or "-" } end
          return s.runs, s.done, s.best, s.avg, s.gold, s.deaths, s.last,
                 s.bosses[1].kills, s.bosses[1].avg, s.bosses[2].kills, s.bosses[2].avg,
                 s.items[1].id, items[2589][1], items[5193][2], items[872][1], items[872][2], items[1] == nil
        """)
        self.assertEqual(r, (3, 2, 1800, 2100, 800, 1, 9000, 3, 400 / 3, 2, 2000,
                             2589, 10, "Edwin VanCleef", 2, "-", True))

    def test_button_and_overlay(self):
        env = make_env()
        r = env.run("""
          local detail = CreateFrame("Frame")
          local band = CreateFrame("Frame", nil, detail)
          band.GetParent = function() return detail end
          band.headButton = function(text) return FLT.UI.GoldButton(band, text, 20, 20) end; band.paintHeads = function() end
          local btn = FLT.Ess.DungeonStatsButton(band, function() return DUNGEON end)
          local ov = FLT.Ess.DungeonStats._open()
          ov:Refresh()                                                 -- overview, then one boss (stub IsShown is always true)
          return btn ~= nil, ov ~= nil
        """)
        self.assertEqual(r, (True, True))

    def test_empty_dungeon(self):
        env = make_env()
        r = env.run("""local s = FLT.Ess.DungeonStats.Stats({ key = "none", bosses = { { name = "X" } } })
          return s.runs, s.bosses[1].kills, #s.items, FLT.Ess.DungeonStats.Stats(nil).runs""")
        self.assertEqual(r, (0, 0, 0, 0))


if __name__ == "__main__":
    unittest.main()
