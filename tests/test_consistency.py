"""The same thing said the same way everywhere, and no way left into a module that is off: run in the offline preview."""
import os
import sys
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402


def game(off=()):
    order = [a for a in P.addon_order() if a not in off]
    with mock.patch.object(P, "addon_order", lambda: order):
        return P.Game([], None, None, (1920, 1080))


class AllOnTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = game().lua

    def test_recommended_leaves_out_what_ellesmere_does(self):
        r = self.lua.execute("""
          local Q, E = Essential.QoL, Essential.Ess.EUI
          PV.loaded.EllesmereUIForeverEssentials = true
          EllesmereUIDB = { mapTravel = { enabled = true } }
          OneForAllDB.qol.euiMain = nil
          Q.Set("lmFlight", true); Q.Set("bagsFull", false)
          E.Yield(EllesmereUIDB)
          Essential.ShowWelcome()
          local function click(f)
            for _, c in ipairs({ f:GetChildren() }) do
              if c._label and c._label.GetText and c._label:GetText() == "Recommended settings" then c:GetScript("OnClick")(c); return true end
              if click(c) then return true end
            end
          end
          local hit = click(OneForAllWelcome)
          local flight, bags = Q.Get("lmFlight"), Q.Get("bagsFull")
          Q.Set("lmFlight", true)                       -- by hand: stays, also at the next login
          local again = #E.Yield(EllesmereUIDB)
          OneForAllWelcome:Hide()
          PV.loaded.EllesmereUIForeverEssentials, EllesmereUIDB = nil, nil
          return hit, flight, bags, Q.Get("lmFlight"), again
        """)
        self.assertEqual(r, (True, False, True, True, 0))

    def test_bank_follows_the_header(self):
        r = self.lua.execute("""
          local me = Essential.CharKey()
          local alt = "Player-" .. tostring(me):match("^Player%-(%d+)%-") .. "-ALT1"
          OneForAllDB.chars[alt] = { name = "Altchar", class = "DRUID", lv = 60, faction = UnitFactionGroup("player"), realm = GetRealmName(), bags = { [6948] = 1 } }
          Essential:OpenPanel("essbank")
          local B, V = Essential.Ess.BankUI, Essential.Ess.View
          local before = B._state.key == me
          V.SetChar(alt)
          local followed = B._state.key == alt
          B._state.key = nil                             -- "All characters" picked in the list
          V.SetChar(alt, 1)                              -- only his spec changed: the list's pick stays
          local kept = B._state.key == nil
          V.SetChar(nil)
          local back = B._state.key == me
          OneForAllDB.chars[alt] = nil
          return before, followed, kept, back
        """)
        self.assertEqual(r, (True, True, True, True))

    def test_leftover_items_one_verdict(self):
        """2713: every mob drop quest is done, but another quest (531) still gives it - not to be deleted."""
        r = self.lua.execute("""
          local Q, C = Essential.QoL, C_Container
          local done = {}
          local keep = { C_QuestLog.IsQuestFlaggedCompleted, C.GetContainerNumSlots, C.GetContainerItemInfo, C.GetContainerItemLink, C.GetContainerItemID }
          C_QuestLog.IsQuestFlaggedCompleted = function(q) return done[q] == true end
          for _, q in ipairs(Q.QuestItemIndex()[2713]) do done[q] = true end
          C.GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end
          C.GetContainerItemInfo = function(b) if b == 0 then return { itemID = 2713, stackCount = 1, hyperlink = "|Hitem:2713::|h[x]|h", quality = 1 } end end
          C.GetContainerItemLink = function(b) return b == 0 and "|Hitem:2713::|h[x]|h" or nil end
          C.GetContainerItemID = function(b) return b == 0 and 2713 or nil end
          local tip, list = Q.IsLeftoverQuestItem(2713), Q.LeftoverQuestItems()[2713] ~= nil
          done[531] = true
          local tip2, list2 = Q.IsLeftoverQuestItem(2713), Q.LeftoverQuestItems()[2713] ~= nil
          done[531] = nil
          local M = Essential.Ess.Quests
          Essential.Ess.Quests = nil                     -- the Quests module off: the mob drops decide, as before
          local alone = Q.IsLeftoverQuestItem(2713)
          Essential.Ess.Quests = M
          C_QuestLog.IsQuestFlaggedCompleted, C.GetContainerNumSlots, C.GetContainerItemInfo, C.GetContainerItemLink, C.GetContainerItemID = unpack(keep, 1, 5)
          return tip, list, tip2, list2, alone
        """)
        self.assertEqual(r, (False, False, True, True, True))


class ModulesOffTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = game(("Essential_Books", "Essential_Auction")).lua

    def test_nothing_leads_to_the_missing_tab(self):
        r = self.lua.execute("""
          local U, said = Essential.UI, {}
          local msg = Essential.Msg
          Essential.Msg = function(s) said[#said + 1] = s end
          Essential:OpenPanel("armory")
          Essential:OpenPanel("books")
          Essential.Msg = msg
          Essential:OpenPanel("qol")
          local rows = {}
          for _, o in ipairs(U.QoLOptions()) do rows[o.name] = true end
          return U.ActiveTab(), said[1], #said, tostring(rows["Library Books"]), tostring(rows["Nearby Library Book alerts"]),
            tostring(rows["Essential tab in the auction house"]), rows["Skyborne: Ley Lines & Convergences"]
        """)
        self.assertEqual(r, ("qol", "The Collections module is turned off: Settings > Modules.",
                             1, "nil", "nil", "nil", True))

    def test_no_book_icons_on_the_map(self):
        n = self.lua.execute("""
          local n = 0
          for map, list in pairs(Essential.MapLandmarks._index()) do
            for _, e in ipairs(list) do if e.kind == "book" then n = n + 1 end end
          end
          return n""")
        self.assertEqual(n, 0)


if __name__ == "__main__":
    unittest.main()
