"""The Auction tab's browse view (Ess/AuctionUI.lua AUI.Browse / CatList): item type and subtype, rarity, required level, sorting;
rarity and levels kept with the price at the scan (Ess/Auction.lua)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env  # noqa: E402

ITEMS = r"""
FLT.QoL = { Money = function(c) return c .. "c" end }
-- id = { name, rarity, required level, item level, classID, subclassID, class name, subclass name }
ITEMS = {
  [1] = { "Linen Cloth", 1, 0, 5, 7, 5, "Trade Goods", "Cloth" },
  [2] = { "Peacebloom", 1, 0, 5, 7, 9, "Trade Goods", "Herb" },
  [3] = { "Sword of Tests", 3, 20, 25, 2, 7, "Weapon", "One-Handed Swords" },
  [4] = { "Helm of Tests", 2, 40, 45, 4, 4, "Armor", "Plate" },
  [5] = { "Gray Junk", 0, 0, 1, 15, 0, "Miscellaneous", "Junk" },
}
C_Item = {
  GetItemInfo = function(id) local x = ITEMS[id]; if x then return x[1], "link" .. id, x[2], x[4], x[3] end end,
  GetItemInfoInstant = function(id) local x = ITEMS[id]; if x then return id, x[7], x[8], "", 100 + id, x[5], x[6] end end,
}
"""


def make():
    env = make_env()
    env.run(ITEMS)
    # Auction.lua and AuctionUI.lua read C_Item when they load: load them again with it in place
    env.load("Ess/Auction.lua")
    env.load("Ess/AuctionUI.lua")
    env.run("""
      local A = FLT.Ess.Auction
      A.Record({ [1] = { 10, 200, "Linen Cloth", 1 }, [2] = { 30, 50, "Peacebloom", 1 }, [3] = { 5000, 1, "Sword of Tests", 3 },
                 [4] = { 900, 2, "Helm of Tests", 2 }, [5] = { 1, 9, "Gray Junk", 0 } })
    """)
    return env


class BrowseTest(unittest.TestCase):
    def ids(self, env, f):
        return env.run("""
          local rows = FLT.Ess.AuctionUI.Browse(%s)
          local out = {}
          for _, r in ipairs(rows) do out[#out + 1] = r.id end
          return table.concat(out, ",")
        """ % f)

    def test_levels_kept_with_the_price(self):
        env = make()
        r = env.run("local e = FLT.Ess.Auction.Get(3); return e.r, e.lv, e.il")
        self.assertEqual(r, (3, 20, 25))

    def test_all_sorted_by_name_and_price(self):
        env = make()
        self.assertEqual(self.ids(env, '{ text = "", sort = "name" }'), "5,4,1,2,3")
        self.assertEqual(self.ids(env, '{ text = "", sort = "p", desc = true }'), "3,4,2,1,5")

    def test_type_subtype_rarity_level(self):
        env = make()
        self.assertEqual(self.ids(env, '{ text = "", cls = 7 }'), "1,2")                 # Trade Goods
        self.assertEqual(self.ids(env, '{ text = "", cls = 7, sub = 9 }'), "2")          # Herb
        self.assertEqual(self.ids(env, '{ text = "", rarity = 2 }'), "4,3")              # Uncommon or better
        self.assertEqual(self.ids(env, '{ text = "", minLv = 10, maxLv = 30 }'), "3")    # required level 10-30
        self.assertEqual(self.ids(env, '{ text = "test", maxLv = 60 }'), "4,3")          # with the name search

    def test_type_counts_follow_the_other_filters(self):
        env = make()
        r = env.run("""
          local UI = FLT.Ess.AuctionUI
          local _, cats, total = UI.Browse({ text = "", rarity = 1 })
          local out = {}
          for _, c in ipairs(UI.CatList(cats)) do out[#out + 1] = c[2].name .. "=" .. c[2].n end
          return table.concat(out, ","), total, cats[7].subs[5].n
        """)
        # the auction house's order: Weapon, Armor, ... Trade Goods; no Miscellaneous (the junk is Poor)
        self.assertEqual(r, ("Weapon=1,Armor=1,Trade Goods=2", 4, 1))


if __name__ == "__main__":
    unittest.main()
