"""Farming: kills, loot and coin in sessions (Essential_Gathering/Ess/Farm.lua) and the tracker window (Ess/GatherTracker.lua)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: F401,E402
from test_gather import make_env  # noqa: E402

FARM = r"""
-- id = { name, rarity, vendor price, class, subclass, bind }
ITEMS = {
  [2447] = { "Peacebloom", 1, 10, 7, 9 }, [765] = { "Silverleaf", 1, 10, 7, 9 }, [2589] = { "Linen Cloth", 1, 13, 7, 5 },
  [7073] = { "Broken Fang", 0, 6, 15, 0 }, [5000] = { "Fine Blade", 3, 900, 2, 7 }, [5001] = { "Bound Blade", 2, 700, 2, 7, 1 },
  [5002] = { "Pattern", 2, 500, 9, 2 }, [858] = { "Lesser Healing Potion", 1, 25, 0, 1 }, [6000] = { "Head of Bob", 1, 0, 12, 0, 4 },
}
C_Item = C_Item or {}
C_Item.GetItemInfo = function(id)
  local i = ITEMS[id]
  if i then return i[1], "link", i[2], 1, 1, "", "", 1, "", 1, i[3], i[4], i[5], i[6] or 0 end
end
C_Item.GetItemInfoInstant = nil
GetItemInfo, GetItemInfoInstant = nil, nil
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
INSTANCE = false
IsInInstance = function() return INSTANCE, INSTANCE and "party" or "none" end
UnitIsDead = function() return false end
SLOTS = {}
GetNumLootItems = function() return #SLOTS end
GetLootSlotLink = function(s) local x = SLOTS[s]; return x[1] and ("|Hitem:" .. x[1] .. "::|h[" .. ITEMS[x[1]][1] .. "]|h") or nil end
GetLootSourceInfo = function(s) return SLOTS[s].guid, 1 end
FLT.SafeCall = function(_, fn, ...) return fn(...) end
local SP = 0
function GUID(npc) SP = SP + 1; return "Creature-0-1-2-3-" .. npc .. "-" .. SP end
-- kill a creature and loot { { item, qty } } and a coin line
function KILL(npc, name, loot, coin)
  local g = GUID(npc)
  UNITS.target = { guid = g, name = name }
  FLT.Ess.Farm.OnEvent("PARTY_KILL", "Player-1-ME", g)
  if not loot then return end
  SLOTS = {}
  for _, l in ipairs(loot) do SLOTS[#SLOTS + 1] = { l[1], guid = g } end
  if coin then SLOTS[#SLOTS + 1] = { nil, guid = g } end
  CLOCK = CLOCK + 5
  local G = FLT.Ess.Gather
  G.OnEvent("LOOT_READY"); G.OnEvent("LOOT_OPENED")
  if coin then FLT.Ess.Farm.OnEvent("CHAT_MSG_MONEY", coin) end
  for _, l in ipairs(loot) do
    G.OnEvent("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:" .. l[1] .. "::|h[" .. ITEMS[l[1]][1] .. "]|h|rx" .. (l[2] or 1) .. ".")
  end
  G.OnEvent("LOOT_CLOSED")
end
FLT.Ess.Farm._reset()
"""


class FarmTest(unittest.TestCase):
    def setUp(self):
        self.env = make_env()
        self.env.run(FARM)
        self.env.run("""
          SHOWN = nil
          local cf = CreateFrame
          CreateFrame = function(kind, name, ...)
            local f = cf(kind, name, ...)
            if name == "EssentialGatherTracker" then
              f.Show = function() SHOWN = true end
              f.Hide = function() SHOWN = false end
            end
            return f
          end
        """)

    def test_fifth_kill_starts_a_session_with_the_loot_before(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          for i = 1, 4 do KILL(100, "Bandit", { { 2589, 2 } }, "You loot 1 Silver, 20 Copper"); NOW = NOW + 10 end
          local before = #G.DB().sessions
          KILL(100, "Bandit", { { 2589, 2 }, { 7073 } }, "You loot 5 Copper")
          local s, m = G.Running(), G.DB().mobs[100]
          return before, #G.DB().sessions, s.kills, s.n, s.items[2589], s.coin, NOW - s.start, m.n, m.k, m.l, m.items[2589], m.c, SHOWN
        """)
        self.assertEqual(r, (0, 1, 5, 0, 10, 485, 40, "Bandit", 5, 5, 10, 485, True))

    def test_slow_kills_other_zones_and_instances_start_nothing(self):
        r = self.env.run("""
          local G, F = FLT.Ess.Gather, FLT.Ess.Farm
          for i = 1, 8 do KILL(100, "Bandit"); NOW = NOW + 200 end           -- one every few minutes
          local slow = #G.DB().sessions
          F._reset()
          for i = 1, 8 do F.AddKill(100, i % 2 == 0 and "A" or "B") end        -- to and fro over a border
          local border = #G.DB().sessions
          INSTANCE = true; F._reset()
          for i = 1, 9 do KILL(200, "Boss", { { 2589 } }, "You loot 1 Silver") end
          return slow, border, #G.DB().sessions, G.DB().mobs[200]
        """)
        self.assertEqual(r, (0, 0, 0, None))

    def test_gather_takes_the_kills_before_it(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          KILL(100, "Bandit", { { 2589, 2 } })
          NOW = NOW + 30
          GATHER("Peacebloom", { { 2447, "Peacebloom", 3 } })
          NOW = NOW + 30
          KILL(100, "Bandit", { { 2589, 1 } })
          local s = G.Running()
          return #G.DB().sessions, s.kills, s.n, s.items[2589], s.items[2447], s.got[2447], s.got[2589]
        """)
        self.assertEqual(r, (1, 2, 1, 3, 3, True, None))

    def test_only_loot_counts(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          for i = 1, 5 do KILL(100, "Bandit") end
          CLOCK = CLOCK + 60
          G.OnEvent("CHAT_MSG_LOOT", "You receive item: |Hitem:5000::|h[Fine Blade]|h.")   -- quest reward, mail
          local given = G.Running().items[5000]
          G.OnEvent("CHAT_MSG_LOOT", "You receive loot: |Hitem:5000::|h[Fine Blade]|h.")   -- won by a roll
          FLT.Ess.Farm.OnEvent("PARTY_KILL", "Player-1-ME", "Player-1-ENEMY")              -- a player is no creature
          return given, G.Running().items[5000], G.Running().kills
        """)
        self.assertEqual(r, (None, 1, 5))

    def test_worth_and_categories(self):
        r = self.env.run("""
          local F = FLT.Ess.Farm
          FLT.Ess.Auction.Record({ [2589] = { 100, 1, "Linen" }, [7073] = { 5000, 1, "Fang" }, [5001] = { 90000, 1, "Bound" },
            [5002] = { 20000, 1, "Pattern" }, [858] = { 20, 1, "Potion" } })
          local function w(id) local v, sure = F.Worth(id); return tostring(v) .. (sure and "s" or "") .. " " .. F.Cat(id) end
          return w(2589), w(7073), w(5001), w(5002), w(858), F.Cat(6000), F.Cat(2447), F.Cat(858, true), F.Cat(5000)
        """)
        # cloth at the auction house less 5 %; grey and soulbound: vendor; a potion cheaper at the auction house than the vendor pays
        self.assertEqual(r, ("95 materials", "6s trash", "700s other", "19000 valuable", "25s other", "quest", "gathered", "gathered", "valuable"))

    def test_summary_and_rows_stay_short(self):
        r = self.env.run("""
          local G, T = FLT.Ess.Gather, FLT.Ess.GatherTracker
          for i = 1, 30 do ITEMS[9000 + i] = { "Stuff" .. i, 0, i, 15, 0 }; ITEMS[8000 + i] = { "Cloth" .. i, 1, i, 7, 5 } end
          local loot = { { 6000 } }
          for i = 1, 30 do loot[#loot + 1] = { 9000 + i }; loot[#loot + 1] = { 8000 + i } end
          for i = 1, 5 do KILL(100, "Bandit", i == 1 and loot or nil, "You loot 1 Silver") end
          NOW = NOW + 400
          local sum = T.Summary(G.Running())
          local open = T.Rows(sum)
          T.Settings().shut.materials = true
          local shut = T.Rows(sum)
          T.Settings().shut.materials = nil
          T.Paint(G.Running())
          return #open, open[2].cat, open[3].item.id, open[6].text, open[7].cat, #shut, sum.value, sum.coin, sum.sure, sum.perHour, sum.missing
        """)
        # coin, materials + 3 best + "+27 more", trash; the quest item nowhere
        self.assertEqual(r, (7, "materials", 8030, "+27 more", "trash", 3, 1030, 100, 930, 9270, 0))

    def test_shows_while_running_hides_on_stop_off_and_instance(self):
        r = self.env.run("""
          local G, T = FLT.Ess.Gather, FLT.Ess.GatherTracker
          local before = SHOWN
          GATHER("Peacebloom", { { 2447, "Peacebloom", 3 } })
          local running = SHOWN
          G.EndSession()
          local stopped = SHOWN
          NOW = NOW + 30
          GATHER("Peacebloom", {})
          local again = SHOWN
          T.Settings().enabled = false; T.Update()
          local off = SHOWN
          T.Settings().enabled = true; T.Update()
          local on = SHOWN
          INSTANCE = true; T.Update()
          local inside = SHOWN
          INSTANCE = false; T.Update()
          NOW = NOW + G.IDLE + 5; T.Update()
          return before, running, stopped, again, off, on, inside, SHOWN
        """)
        self.assertEqual(r, (None, True, False, True, False, True, False, False))

    def test_zones_and_creatures_in_the_tab(self):
        r = self.env.run("""
          local G, F, GUI = FLT.Ess.Gather, FLT.Ess.Farm, FLT.Ess.GatherUI
          for i = 1, 6 do KILL(100, "Bandit", { { 2589, 2 } }, "You loot 10 Copper"); NOW = NOW + 60 end
          KILL(101, "Lucky", { { 5000 } })
          local z = GUI.Zones().Silithus
          local v, each = F.MobPay(G.DB().mobs[100])
          GUI.Open("mobs"); local best = GUI._state.selected     -- the lucky single kill is not first
          GUI.Open("zones"); local zone = GUI._state.selected
          GUI.Open("sessions")
          return z.kills, z.secs, z.value, each, best, zone, GUI._state.selected
        """)
        # 12 cloth x 13 + 60 coin + the blade's 900; 36 per bandit
        self.assertEqual(r, (7, 360, 1116, 36, 100, "Silithus", 1))

    def test_mobs_tab_values_a_creature_the_same(self):
        self.env.load("Ess/Mobs.lua")
        self.env.load("Ess/MobsUI.lua")
        r = self.env.run("""
          local G, F, MUI = FLT.Ess.Gather, FLT.Ess.Farm, FLT.Ess.MobsUI
          FLT.Ess.Auction.Record({ [2589] = { 100, 1, "Linen Cloth" } })
          for i = 1, 5 do KILL(100, "Bandit", { { 2589, 2 }, { 7073 }, { 6000 } }, "You loot 10 Copper") end
          local own = { k = 5, l = 5, items = { [2589] = 5, [7073] = 5, [6000] = 5 } }
          local _, farm = F.MobPay(G.DB().mobs[100])
          local same = MUI.PerCorpse(own, 100)
          FLT.Ess.Gather, FLT.Ess.Farm = nil, nil              -- the Gathering module off: the drop rates alone
          local alone = MUI.PerCorpse(own, 100)
          FLT.Ess.Auction = nil                                -- Auction off too: vendor prices
          return farm, same, alone, MUI.PerCorpse(own, 100)
        """)
        # 2 cloth x 95 + a fang for 6 + 10 coin; quest items count nowhere
        self.assertEqual(r, (206, 206, 101, 19))

    def test_old_sessions_still_read(self):
        r = self.env.run("""
          local G, T, GUI = FLT.Ess.Gather, FLT.Ess.GatherTracker, FLT.Ess.GatherUI
          G.DB().sessions[1] = { start = NOW - 900, last = NOW - 300, n = 4, kinds = { herb = 4 }, zones = { A = 3, B = 1 }, nodes = {}, items = { [2447] = 40 } }
          local z = GUI.Zones()
          GUI.Open("sessions")
          return z.A.value, z.B.value, z.A.secs, T.Summary(G.DB().sessions[1]).value
        """)
        self.assertEqual(r, (300, 100, 450, 400))

    def test_money_and_clock(self):
        r = self.env.run("""
          local T, F = FLT.Ess.GatherTracker, FLT.Ess.Farm
          return T.Clock(125), T.Clock(3725), T.ShortMoney(5), T.ShortMoney(1234), T.ShortMoney(123456),
            F.ParseCoin("Your share of the loot is 2 Gold, 3 Copper."), F.ParseCoin("nothing")
        """)
        self.assertEqual(r[0:2], ("2:05", "1:02:05"))
        self.assertTrue(r[2].startswith("5"))
        self.assertTrue(r[3].startswith("12") and " 34" in r[3])
        self.assertTrue(r[4].startswith("12") and " 34" in r[4])
        self.assertEqual(r[5:], (20003, 0))

    def test_a_kill_between_two_gathers_keeps_the_time(self):
        """2026-12-24: the time since the kill counted, not since the last gather: far too many per hour."""
        r = self.env.run("""
          local G, F = FLT.Ess.Gather, FLT.Ess.Farm
          G.AddGather("herb", "Peacebloom", "Elwynn", 1000)
          F.AddKill(99, "Elwynn", 1290)
          G.AddGather("herb", "Peacebloom", "Elwynn", 1300)
          local z = G.DB().zones.Elwynn.herb
          return z.n, z.secs, #G.DB().sessions
        """)
        self.assertEqual(r, (2, 300, 1))


if __name__ == "__main__":
    unittest.main()
