"""2026-12-24: auction prices, bonus prices (AHScan) and loot rolls are saved as texts. What was saved before is taken over: nothing may
be lost, whatever state it is in, and what does not fit stays as it was."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_auction import make_env  # noqa: E402

SAME = r"""
function SAME(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not SAME(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
function COPY(t) if type(t) ~= "table" then return t end local o = {}; for k, v in pairs(t) do o[k] = COPY(v) end return o end
function SIZE(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end return n end
"""

OLD = r"""
OLD = {
  [1] = { p = 95, q = 10, t = 1797400000, n = "Linen Cloth", h = { [20803] = 90, [20802] = 100 }, r = 1, lv = 0, il = 5, a = 3 },
  [2] = { p = 7, t = 1797000000 },                                       -- no name, no history
  [3] = { p = 12345678901, q = 1, t = 1, n = "Sword: \"of, the\" Bear; 5=5", h = {}, r = -1 },
  [4] = { p = 5, q = 1, t = 2, n = "Odd", extra = { 1, 2 } },             -- a field nobody knows
  [5] = { p = "12", q = 1, t = 2, h = { x = 4 } },                       -- odd values
  [6] = { q = 3 },                                                      -- no price
  [7] = { p = 1.5, q = 0.1, t = 3, n = "Tab\tname", h = { [1] = 1 } },
  [8] = {},
  ["9"] = { p = 4, q = 1, t = 4 },
}
"""


class PricesTest(unittest.TestCase):
    def setUp(self):
        self.env = make_env()
        self.env.run(SAME + OLD)

    def test_old_prices_are_taken_over_whole(self):
        r = self.env.run("""
          EssAuctionDB = { v = 1, realms = { ["Larriane-?"] = COPY(OLD), ["Other-Horde"] = COPY(OLD), broken = 5 }, lastScan = { x = 1 },
            lists = { L = { { "a", 1 } } } }
          local A = FLT.Ess.Auction
          local db = A.DB()
          local bad = {}
          for _, realm in ipairs({ "Larriane-?", "Other-Horde" }) do
            for id, e in pairs(OLD) do if not SAME(A._unpack(db.items[realm][id]), e) then bad[#bad + 1] = realm .. id end end
          end
          return table.concat(bad, " "), type(db.items["Other-Horde"][1]), type(db.items["Other-Horde"][3]), type(db.items["Other-Horde"][4]),
            db.realms.broken, SIZE(db.realms), db.lastScan.x, db.lists.L[1][1]
        """)
        self.assertEqual(r, ("", "string", "string", "table", 5, 1, 1, "a"))

    def test_converted_twice_and_half_way(self):
        r = self.env.run("""
          EssAuctionDB = { realms = { R = COPY(OLD) } }
          local A = FLT.Ess.Auction
          local first = COPY(A.DB())
          EssAuctionDB = COPY(first)                       -- the next login: nothing changes
          local again = SAME(A.DB(), first)
          -- stopped half way: 1 and 2 are over, 1 is still in both places
          local half = { realms = { R = COPY(OLD) }, items = { R = { [1] = first.items.R[1], [2] = first.items.R[2] } } }
          half.realms.R[2] = nil
          EssAuctionDB = half
          return again, first.realms == nil, SAME(A.DB().items, first.items)
        """)
        self.assertEqual(r, (True, True, True))

    def test_an_older_essential_in_between(self):
        """It sees no prices and saves its own to realms: the newer record wins, the days of both stay."""
        r = self.env.run("""
          EssAuctionDB = { realms = { R = COPY(OLD) } }
          local A = FLT.Ess.Auction
          local db = COPY(A.DB())
          db.realms = { R = { [1] = { p = 80, q = 2, t = 1797500000, h = { [20804] = 80, [20803] = 95 } }, [50] = { p = 1, t = 5 } } }
          EssAuctionDB = db
          local e, f = A._unpack(A.DB().items.R[1]), A._unpack(A.DB().items.R[50])
          return e.p, e.q, e.t, e.n, e.il, e.h[20804], e.h[20803], e.h[20802], f.p
        """)
        self.assertEqual(r, (80, 2, 1797500000, "Linen Cloth", 5, 80, 90, 100, 1))

    def test_reading_and_writing(self):
        r = self.env.run("""
          local A = FLT.Ess.Auction
          A.Record({ [1] = { 50, 2, "Linen Cloth", 1, 4 }, [2] = { 9, 1 } }, NOW - 86400)
          A.Record({ [1] = { 60, 3 } }, NOW)
          local e, seen = A.Get(1), {}
          for id, x in A.Each() do seen[id] = x.p .. (x.n or "?") .. tostring(x.h) end
          e.p = 1                                            -- a copy: only A.Put writes
          local still = A.Price(1)
          A.Put(1, e)
          for id, x in A.Each() do if id == 1 then seen.put = x.p end end
          A.Prices()[77] = "nonsense"
          return type(A.Prices()[1]), still, SIZE(e.h), seen[1], seen[2], A.Price(1), seen.put, A.IdOf("Linen Cloth"), A.IdOf("Linen"),
            A.Get(77), A.Price(77)
        """)
        self.assertEqual(r, ("string", 60, 2, "60Linen Clothnil", "9?nil", 1, 1, 1, None, None, None))


VARS = r"""
OLD = { ["item:15373::::::0:::::0:2:1234:5678"] = 500, ["item:15373::::::0:::::0:1:9"] = 700, ["item:15373::::::-17:::::0:0"] = 3,
  ["item:88::::::5:::::0:0"] = 12, ["item:099::::::5:::::0:0"] = 13, ["item:88:a=b;c"] = 14, junk = 15, ["item:90::::::1:::::0:0"] = "x" }
function VARIANTS(id) local o = {}; for _, v in ipairs(FLT.AHScan.Variants(id) or {}) do o[v.link] = v.p end return o end
"""


class VariantsTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run("FLT.SafeCall = function(_, f, ...) return f(...) end FLT_ = FLT\n" + SAME)
        self.env.run('GetRealmName = function() return "R" end UnitFactionGroup = function() return "Horde" end time = function() return 100 end')
        self.env.load("../Essential_Auction/AHScan.lua")
        self.env.run(VARS.replace("FLT.", "FLT_."))

    def test_conversion_keeps_every_bonus(self):
        r = self.env.run("""
          local AS = FLT.AHScan
          OneForAllDB = { ahScan = { ["R-Horde"] = { t = 5, fixed = { [1] = 2 }, var = COPY(OLD), fav = { [3] = { 1, 2 } } }, ["X-Horde"] = { t = 1 }, odd = 3 } }
          AS.Convert()
          local d = OneForAllDB.ahScan["R-Horde"]
          local once = COPY(OneForAllDB)
          AS.Convert()
          local all = {}
          for _, id in ipairs({ 15373, 88, 99, 90 }) do for k, p in pairs(VARIANTS(id)) do all[k] = p end end
          all.junk = d.var.junk
          return SAME(all, OLD), type(d.vars[15373]), SIZE(d.var), SAME(once, OneForAllDB), d.t, d.fixed[1], d.fav[3][2], AS.Variants(12345),
            OneForAllDB.ahScan.odd
        """)
        self.assertEqual(r, (True, "string", 4, True, 5, 2, 2, None, 3))

    def test_half_converted(self):
        r = self.env.run("""
          local AS = FLT.AHScan
          OneForAllDB = { ahScan = { ["R-Horde"] = { var = { ["item:88::::::5:::::0:0"] = 12 }, vars = { [88] = "::::::6:::::0:0=20" } } } }
          AS.Convert()
          local d = OneForAllDB.ahScan["R-Horde"]
          return d.var, SAME(VARIANTS(88), { ["item:88::::::5:::::0:0"] = 12, ["item:88::::::6:::::0:0"] = 20 })
        """)
        self.assertEqual(r, (None, True))


ROLLS = r"""
function RUNS() return {
  { key = "a", open = true, rolls = { { id = 1, t = 5, p = {} } } },
  { key = "b", rolls = {
    { id = 7, link = "|cff1eff00|Hitem:7::::|h[Cloak, \"of\" the; Bear]|h|r", t = 100, rollID = 3, done = true, winner = "Xe Lar", doneAt = 160,
      p = { { n = "Xe Lar", c = "MAGE", k = "need", r = 88 }, { n = "Bob", k = "pass" }, { n = "Cy", r = 0 } } },
    { id = 8, t = 90, p = {} }, { id = 9, t = 80, done = false, test = true, p = { {} } } } },
  { key = "c", rolls = { { id = 7, t = 1, p = { { n = "A,b" } } } } },      -- does not fit
  { key = "d", rolls = { { id = 7, t = 1, p = {}, new = 5 }, "odd" } },     -- nor this
  { key = "e", rolls = {} }, { key = "f" } } end
"""


class RollsTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run("FLT.UI = FLT.UI or {} time = function() return 200 end\n" + SAME)
        self.env.load("UI/LootRolls.lua")
        self.env.run(ROLLS)

    def test_packed_and_read(self):
        r = self.env.run("""
          local LR, runs, old = FLT.LootRolls, RUNS(), RUNS()
          LR.PackRuns(runs)
          local once = COPY(runs)
          LR.PackRuns(runs)
          local bad = ""
          for i, c in ipairs(old) do if not SAME(LR.Of(runs[i]), c.rolls or {}) then bad = bad .. c.key end end
          return bad, SAME(once, runs), type(runs[2].rolled), runs[2].rolls, runs[1].rolled, runs[3].rolled, runs[4].rolled, #LR.Of(nil),
            LR.WinnerText(LR.Of(runs[2])[1]):find("Xe Lar") ~= nil
        """)
        self.assertEqual(r, ("", True, "string", None, None, None, None, 0, True))

    def test_both_forms(self):
        r = self.env.run("""
          local LR, runs = FLT.LootRolls, RUNS()
          LR.PackRuns(runs)
          local c = runs[2]
          c.rolls = RUNS()[2].rolls                          -- cut off before the old form was gone
          local n = #LR.Of({ rolled = c.rolled, rolls = c.rolls })
          c.rolls[4] = { id = 50, t = 200, p = {} }          -- and one more
          local d = { rolled = c.rolled, rolls = c.rolls }
          LR.PackRuns({ d })
          return n, #LR.Of(d), LR.Of(d)[1].id, d.rolls
        """)
        self.assertEqual(r, (3, 4, 50, None))


if __name__ == "__main__":
    unittest.main()
