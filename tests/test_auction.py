"""Essential's own Auction (price DB, scan reading, Auctionator-shaped API, tab) and follow-ups (quest level filter,
Armory chain popup, QoL tab order), run with stubbed OneForAll widgets and a mocked game."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402

GAME = r"""
NOW = 1797400000
time = function() return NOW end
date = os.date
bit = { band = function(a, b) local r, p = 0, 1
  while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end
  return r end }
GetRealmName = function() return "Larriane" end
FLT.Msg = function(s) MSGS[#MSGS + 1] = s end
MSGS = {}
UnitGUID = function(u) return UNITS[u] and UNITS[u].guid end
UnitIsPlayer = function(u) return UNITS[u] ~= nil and UNITS[u].player end
UnitName = function(u) local x = UNITS[u]; if x then return x.name, x.realm end return "Tester" end
UnitLevel = function(u) return UNITS[u] and UNITS[u].level or 60 end
UNITS = { player = { guid = "Player-1-ME", name = "Xeenaa", realm = "Larriane", player = true, level = 60 } }
GetRealZoneText = function() return "Silithus" end
GetSubZoneText = function() return "Cenarion Hold" end
GetPlayerInfoByGUID = function(g) return "Priest", "PRIEST", "Gnome", "Gnome", 3, "x", "y" end
WARNED, SOUNDS = {}, {}
RaidWarningFrame = {}
RaidNotice_AddMessage = function(_, t) WARNED[#WARNED + 1] = t end
SOUNDKIT = { RAID_WARNING = 8959 }
PlaySound = function(s) SOUNDS[#SOUNDS + 1] = s end
"""

FILES = ["Ess/QuestCore.lua", "Ess/Pane.lua", "Ess/Auction.lua", "Ess/AuctionUI.lua"]


def make_env(quests="{}"):
    env = Env()
    env.run(STUBS)
    env.run("FLT.QUEST_DB = " + quests + "; FLT.QUEST_ENT = {}\n" + GAME)
    for f in FILES:
        env.load(f)
    return env


class AuctionTest(unittest.TestCase):
    def setUp(self):
        self.env = make_env()
        self.A = self.env.flt.Ess.Auction

    def test_record_history_and_prune(self):
        r = self.env.run("""
          local A = FLT.Ess.Auction
          A.Record({ [2589] = { 120, 40, "Linen Cloth" } }, NOW - 20 * 86400)  -- too old, pruned later
          A.Record({ [2589] = { 100, 50, nil } }, NOW - 86400)
          A.Record({ [2589] = { 90, 10, nil } }, NOW)
          A.Record({ [2589] = { 95, 10, nil } }, NOW)                          -- same day: low stays 90
          local e = A.Get(2589); local days = 0
          for _ in pairs(e.h) do days = days + 1 end
          return e.p, e.n, e.h[math.floor(NOW / 86400)], days, A.AgeDays(2589)
        """)
        self.assertEqual(r, (95, "Linen Cloth", 90, 2, 0))

    def test_unknown_rarity_is_filled_from_the_item(self):
        self.env.run('C_Item = C_Item or {}; C_Item.GetItemInfo = function(id) if LOADED then return "Item", "link", 3, 40, 35 end end')
        self.env.load("../Essential_Auction/Ess/Auction.lua")
        # the scan's rarity is -1 for items the game had not loaded yet: not saved, and old -1 entries are repaired
        r = self.env.run("""
          local A = FLT.Ess.Auction
          A.Record({ [100] = { 50, 1, "Blade", -1 } })
          local fresh = A.Get(100).r
          local e = A.Get(100); e.r, e.lv = -1, 35; A.Put(100, e)                    -- saved by the old code
          local before = A.Fill(100)
          LOADED = true
          local after = A.Fill(100)
          return fresh, before, after, A.Get(100).r, A.Get(100).lv
        """)
        self.assertEqual(r, (None, False, True, 3, 35))

    def test_read_full_scan(self):
        r = self.env.run("""
          local items = { -- name, count, buyout, itemID
            { "Linen Cloth", 20, 2000, 2589 }, { "Linen Cloth", 5, 400, 2589 }, { "Sword", 1, 0, 25 }, { "Gem", 1, 7777, 774 } }
          C_AuctionHouse = { GetNumReplicateItems = function() return #items end,
            GetReplicateItemInfo = function(i) local x = items[i + 1]
              return x[1], nil, x[2], nil, nil, nil, nil, nil, nil, x[3], nil, nil, nil, nil, nil, nil, x[4], true end }
          local A = FLT.Ess.Auction
          assert(A.ReadReplicate())
          return A.Price(2589), A.Get(2589).q, A.Price(774), A.Price(25), A.LastScan() == NOW, #MSGS
        """)
        self.assertEqual(r, (80, 25, 7777, None, True, 1))     # 400/5 = 80 beats 2000/20 = 100; no buyout skipped

    def test_read_browse(self):
        r = self.env.run("""
          C_AuctionHouse = { GetBrowseResults = function() return {
            { itemKey = { itemID = 10 }, minPrice = 500, totalQuantity = 3 },
            { itemKey = { itemID = 10, itemSuffix = 7 }, minPrice = 300, totalQuantity = 1 },
            { itemKey = { itemID = 11 }, minPrice = 0, totalQuantity = 1 } } end }
          C_Item = { GetItemNameByID = function(id) return "Item" .. id end }
          local n = FLT.Ess.Auction.ReadBrowse()
          return n, FLT.Ess.Auction.Price(10), FLT.Ess.Auction.Get(10).n, FLT.Ess.Auction.Price(11)
        """)
        self.assertEqual(r, (1, 300, "Item10", None))

    def test_api_for_skillup(self):
        # the calls SkillUp.lua makes through atr(): price, age, DB update, shopping list
        r = self.env.run("""
          local api, A = FLT.Ess.AuctionAPI, FLT.Ess.Auction
          local fired = 0
          api.RegisterForDBUpdate("OneForAll", function() fired = fired + 1 end)
          A.Record({ [2589] = { 100, 1, "Linen Cloth" } }, NOW - 2 * 86400)
          local s = api.ConvertToSearchString("OneForAll", { searchString = "Linen Cloth", isExact = true, quantity = 20 })
          api.CreateShoppingList("OneForAll", "Skill-Up", { s })
          local list = A.DB().lists["Skill-Up"]
          return api.GetAuctionPriceByItemID("x", 2589), api.GetAuctionPriceByItemLink("x", "|Hitem:2589::|h"),
                 api.GetAuctionAgeByItemID("x", 2589), fired >= 1, list[1][1], list[1][2]
        """)
        self.assertEqual(r, (100, 100, 2, True, "Linen Cloth", 20))

    def test_skillup_uses_essential_prices(self):
        path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "Essential", "SkillUp.lua")
        with open(path, encoding="utf-8") as fh:
            line = [ln for ln in fh if ln.startswith("local function atr()")][0]
        r = self.env.run(line + """
          FLT.Ess.Auction.Record({ [7] = { 42, 1 } })
          return atr().GetAuctionPriceByItemID("OneForAll", 7)
        """)
        self.assertEqual(r, 42)

    def test_tooltip_line(self):
        r = self.env.run("""
          FLT.QoL = { Money = function(c) return c .. "c" end }
          FLT.Ess.Auction.Record({ [5] = { 1234, 1 } }, NOW - 3 * 86400)
          GameTooltip._lines = {}; GameTooltip._item = 5
          FLT.Ess.Auction.OnItemTooltip(GameTooltip)
          GameTooltip._item = 6; FLT.Ess.Auction.OnItemTooltip(GameTooltip)
          return #GameTooltip._lines, GameTooltip._lines[1]
        """)
        self.assertEqual(r[0], 1)
        self.assertIn("1234c", r[1])
        self.assertIn("3 days ago", r[1])

    def test_tab(self):
        r = self.env.run("""
          FLT.QoL = { Money = function(c) return c .. "c" end }
          local A = FLT.Ess.Auction
          A.Record({ [1] = { 10, 1, "Zeta" }, [2] = { 20, 1, "alpha" }, [3] = { 30, 1, "Beta" } })
          local m = FLT.Ess.AuctionUI.Matches("")
          local f = FLT.Ess.AuctionUI.Matches("et")
          A.DB().lists.L = { { "alpha", 2 } }
          FLT.Ess.AuctionUI.Open("lists")
          local st = FLT.Ess.AuctionUI._state
          local sel = st.selected
          FLT.Ess.AuctionUI.Open("prices")
          return m[1], m[2], m[3], #f, sel, st.selected
        """)
        self.assertEqual(r, (2, 3, 1, 2, "L", 2))


class SlashTest(unittest.TestCase):
    def test_ess_auction_and_scan(self):
        env = make_env()
        env.load("Ess/Modules.lua")
        env.run("SlashCmdList.ESSENTIAL('auction'); SlashCmdList.ESSENTIAL('scan')")
        opened = Env.pylist(env.g.OPENED)
        self.assertEqual(opened, ["essauction"])
        self.assertIn("auction house first", env.g.MSGS[len(env.g.MSGS)])


if __name__ == "__main__":
    unittest.main()


class FollowUpTest(unittest.TestCase):
    def test_quest_level_filter(self):
        env = make_env('{ [1] = { n = "Low", lv = 5 }, [2] = { n = "Mid", lv = 30 }, [3] = { n = "Hi", lv = 58 } }')
        env.load("Ess/QuestsUI.lua")
        r = env.run("""
          local Q, QUI = FLT.Ess.Quests, FLT.Ess.QuestsUI
          local function ids(lo, hi) local t = Q.Search({ minLevel = lo, maxLevel = hi }); return table.concat(t, ",") end
          local a, b = QUI.LevelRange(21, 60)
          local c, d = QUI.LevelRange("near", 30)
          local e, f = QUI.LevelRange("any", 30)
          return ids(QUI.LevelRange(1, 60)), ids(QUI.LevelRange(51, 60)), ids(QUI.LevelRange("near", 29)), a, b, c, d, e == nil and f == nil
        """)
        self.assertEqual(r, ("1", "3", "2", 21, 30, 27, 33, True))

    def test_group_chains_and_steps(self):
        env = make_env('{ [1] = { n = "A1", lv = 10, nx = 2 }, [2] = { n = "A2", lv = 11, pre = "1", nx = 3 }, '
                       '[3] = { n = "A3", lv = 12, pre = "2" }, [7] = { n = "Solo", lv = 10 } }')
        env.load("Ess/QuestTags.lua")
        env.load("Ess/QuestsUI.lua")
        r = env.run("""
          local QUI = FLT.Ess.QuestsUI
          local g = QUI.Group({ 3, 7, 1 })
          local chain, i = QUI.ChainOf(2)
          FLT.Ess.Sub("questsTab", {}).chains = true
          QUI.Open()
          local shut = QUI._list()              -- the chains are folded, the quest without a chain at the end
          QUI._fold("A1")
          local open = QUI._list()
          QUI._search("solo")                    -- a search opens what it finds
          return #g, g[1].head, table.concat(g[1].members, ","), g[2].qid, #chain, i, shut, open
        """)
        self.assertEqual(r, (2, 1, "1,3", 7, 3, 2, "+A1 +Not part of a chain", "-A1 1 2 3 +Not part of a chain"))

    def test_group_by_zone(self):
        env = make_env('{ [1] = { n = "A", lv = 10, z = 12 }, [2] = { n = "B", lv = 10, z = 40 }, [3] = { n = "C", lv = 10, z = 12 } }')
        env.load("Ess/QuestTags.lua")
        env.load("Ess/QuestsUI.lua")
        r = env.run("""
          local Q, QUI = FLT.Ess.Quests, FLT.Ess.QuestsUI
          Q.ZoneName = function(z) return z == 12 and "Elwynn Forest" or "Westfall" end
          local g = QUI.ByZone({ 2, 3, 1 })
          FLT.Ess.Sub("questsTab", {}).zones = true
          GetRealZoneText = function() return "Westfall" end
          QUI.Open()
          local here = QUI._list()               -- the zone you are in is open, the others folded
          QUI._fold("Westfall"); QUI._fold("Elwynn Forest")
          local other = QUI._list()
          QUI._state.text = "b"; QUI._panel:Refresh() -- searching: open, whatever was folded by hand
          local found = QUI._list()
          GetRealZoneText = nil
          return #g, g[1].zone, table.concat(g[1].ids, ","), g[2].zone, here, other, found
        """)
        self.assertEqual(r, (2, "Elwynn Forest", "3,1", "Westfall", "+Elwynn Forest -Westfall 2", "-Elwynn Forest 1 3 +Westfall",
                             "-Westfall 2"))

    def test_chain_popup_opens_quests_tab(self):
        env = make_env('{ [10] = { n = "First", lv = 10 }, [11] = { n = "Second", lv = 12 }, [12] = { n = "Alt", lv = 12 } }')
        env.run("""
          FLT.QuestChain = function() return { { 10 }, { 12, 11 } } end
          FLT.ShowQuestChain = function(qid)
            local p = OneForAllQuestChain or CreateFrame("Frame", "OneForAllQuestChain")
            p.rows = p.rows or { CreateFrame("Frame"), CreateFrame("Frame") }
          end
          WOW.log = { { id = 11 } }
        """)
        env.load("Ess/QuestTags.lua")
        env.load("Ess/QuestsUI.lua")
        r = env.run("""
          FLT.ShowQuestChain(12)
          local p = OneForAllQuestChain
          local q1, q2 = p.rows[1].essQid, p.rows[2].essQid
          p.rows[2]._scripts.OnMouseUp(p.rows[2])
          return q1, q2, OPENED[#OPENED], FLT.Ess.QuestsUI._state.selected
        """)
        self.assertEqual(r, (10, 11, "essquests", 11))        # step 2 shows the quest in your log

    def test_qol_tab_last(self):
        env = make_env()
        env.run("""FLT.UI.panels = { { key = "settings", order = 0 }, { key = "qol", order = 4 }, { key = "books", order = 6 },
                  { key = "plugins", order = 8 }, { key = "essquests", order = 9 } }""")
        env.load("Ess/Modules.lua")
        keys = [env.run(f"return FLT.UI.panels[{i}].key") for i in range(1, 6)]
        self.assertEqual(keys[-1], "qol")


class ShopPanelTest(unittest.TestCase):
    """2026-12-22: shopping lists keep item IDs and bag counts; the panel beside the auction house ticks off what is bought."""
    def test_list_progress_next_and_bought(self):
        env = make_env()
        env.load("Ess/ShopPanel.lua")
        r = env.run("""
          BAG = { [2447] = 4, [765] = 0 }
          GetItemCount = function(id) return BAG[id] or 0 end
          local A, S = FLT.Ess.Auction, FLT.Ess.ShopPanel
          A.Record({ [2447] = { 25, 1, "Peacebloom" }, [765] = { 10, 1, "Silverleaf" } })
          FLT.Ess.AuctionAPI.CreateShoppingList(nil, "Essential Skill-Up", { { "Peacebloom", 10 }, { "Silverleaf", 5 }, { "Unknown", 2 } })
          local name, list = S.Current()
          local base = list[1][4]
          local first = S.Next(list, nil)
          BAG[2447] = 14                                  -- 10 Peacebloom bought (into the bags)
          local got1, left1 = S.Progress(list[1])
          S.Bought(765, 3)                                -- 3 Silverleaf bought (the auction house's purchase call)
          local got2, left2 = S.Progress(list[2])
          local nxt = S.Next(list, 1)
          return name, list[1][3], base, first, got1, left1, got2, left2, nxt, A.Settings().shopPanel
        """)
        self.assertEqual(r, ("Essential Skill-Up", 2447, 4, 1, 10, 0, 3, 2, 2, True))


class StackTipTest(unittest.TestCase):
    def test_stack_tip(self):
        env = make_env()
        r = env.run("""
          FLT.QoL = { Money = function(c) return c .. "c" end }
          local BAGS = { [0] = { { itemID = 2447, stackCount = 5 }, { itemID = 2447, stackCount = 3 } },
                         [1] = { { itemID = 765, stackCount = 1 }, false, { itemID = 6948, stackCount = 1, isBound = true } } }
          C_Container = { GetContainerNumSlots = function(b) return BAGS[b] and #BAGS[b] or 0 end,
            GetContainerItemInfo = function(b, s) local x = BAGS[b] and BAGS[b][s]; return x or nil end }
          local A = FLT.Ess.Auction
          A.Record({ [2447] = { 25, 1, "Peacebloom" } })
          local tt = { lines = {}, AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = l .. "=" .. r end, Show = function() end }
          A.OnBagItem(tt, 0, 1)
          A.OnBagItem(tt, 1, 1)                        -- no price: nothing
          return #tt.lines, tt.lines[1]
        """)
        self.assertEqual(r, (1, "Stack (x5)=125c"))
