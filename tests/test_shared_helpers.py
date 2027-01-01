"""The core's shared helpers in Data.lua: which bags are carried and which are the bank's, the walk over their items, and the quest
log with its one idea of "complete" - and that Core, Characters, the Crafting List's lists and the Quests module use them."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

FOREVER = "Enum = { BagIndex = { Backpack = 0, ReagentBag = 5, BankBag_1 = 6, Bank = -1, Reagentbank = -3 } }\n"
# 14256 lies in the backpack (3), in the reagent bag (60) and in the bank (5); 14257 only in the reagent bank
STOCK = r"""
STOCK = { [0] = { { itemID = 14256, stackCount = 3 }, false, { itemID = 9 } }, [5] = { { itemID = 14256, stackCount = 60 } },
  [-1] = { { itemID = 14256, stackCount = 5 } }, [6] = { { itemID = 10, stackCount = 2 } }, [-3] = { { itemID = 14257, stackCount = 7 } } }
C_Container = { GetContainerNumSlots = function(b) return STOCK[b] and #STOCK[b] or 0 end,
  GetContainerItemInfo = function(b, s) return STOCK[b] and STOCK[b][s] or nil end,
  GetContainerItemID = function(b, s) IDS = (IDS or 0) + 1; local i = STOCK[b] and STOCK[b][s]; return i and i.itemID or nil end }
function COUNT(bags, idOnly)
  local t, out = {}, {}
  FLT.EachBagItem(bags, function(id, n) t[id] = (t[id] or 0) + n end, idOnly)
  for id, n in pairs(t) do out[#out + 1] = id .. "x" .. n end
  table.sort(out); return table.concat(out, " ")
end
"""


def core_function(name):
    """One FLT: function of Core.lua (the whole file needs the game)."""
    text = open(os.path.join(os.path.dirname(__file__), "..", "addons", "Essential", "Core.lua"), encoding="utf-8").read()
    start = text.index("function FLT:%s(" % name)
    return text[start:text.index("\nend\n", start) + 5]


class BagsTest(unittest.TestCase):
    def env(self, enum):
        e = Env()
        e.run(enum + STOCK.replace("FLT.", "Essential."))
        return e

    def test_the_reagent_bag_is_carried_and_the_bank_starts_after_it(self):
        r = self.env(FOREVER).run("local a, b = FLT.BagLists(); return table.concat(a, ','), table.concat(b, ',')")
        self.assertEqual(r, ("0,1,2,3,4,5", "-1,6,7,8,9,10,11,12,-3"))

    def test_a_client_without_a_reagent_bag(self):
        r = self.env("").run("local a, b = FLT.BagLists(); return table.concat(a, ','), table.concat(b, ',')")
        self.assertEqual(r, ("0,1,2,3,4", "-1,5,6,7,8,9,10,11"))

    def test_counts_skip_empty_slots(self):
        r = self.env(FOREVER).run("local a, b = FLT.BagLists(); return COUNT(a), COUNT(b), IDS")
        self.assertEqual(r, ("14256x63 9x1", "10x2 14256x5 14257x7", None))

    def test_ids_only_makes_no_slot_tables(self):
        r = self.env(FOREVER).run("C_Container.GetContainerItemInfo = function() error('asked') end; return COUNT((FLT.BagLists()), true)")
        self.assertEqual(r, "14256x2 9x1")

    def test_the_old_api(self):
        r = self.env(FOREVER).run("""C_Container = nil
          GetContainerNumSlots = function(b) return b == 0 and 2 or 0 end
          GetContainerItemInfo = function(b, s) if s == 2 then return "icon", 4, nil, 1, nil, nil, "|Hitem:77::|h[x]|h" end end
          return COUNT({ 0, 1 })""")
        self.assertEqual(r, "77x4")

    def test_core_books_and_bank_ids(self):
        e = self.env(FOREVER)
        e.run("OneForAllCharDB = {}; wipe = function(t) for k in pairs(t) do t[k] = nil end end; time = function() return 1 end\n"
              + core_function("ScanBags") + core_function("ScanBank"))
        r = e.run("""FLT:ScanBags(); FLT:ScanBank()
          return FLT.bagItems[14256], FLT.bagItems[14257], FLT.bankItems[14257], OneForAllCharDB.bankItems[10], FLT.bankItems[9]""")
        self.assertEqual(r, (True, None, True, True, None))

    def test_a_bank_saved_with_the_reagent_bag_is_put_right_once(self):
        """Before 2026-12-24 Characters.lua counted the reagent bag as bank: its items would count twice until the next visit."""
        e = self.env(FOREVER)
        e.run("""time = function() return 1 end
          OneForAllDB, OneForAllCharDB = { chars = { P = { bank = { [14256] = 65, [10] = 2 } } } }, {}
          FLT.CharKey = function() return "P" end; FLT.CharSave = function(t, d) t.P = d end
          UnitXPMax = function() return 100 end; FLT.MyProfessions = function() return {} end
          STOCK[-1], STOCK[6], STOCK[-3] = nil, nil, nil -- the bank is closed""")
        e.load("Characters.lua")
        r = e.run("""local C, d = FLT.Chars, OneForAllDB.chars.P
          C._mark("bags"); local first = d.bank[14256]
          C._mark("bags")
          return first, d.bank[14256], d.bank[10], d.bags[14256]""")
        self.assertEqual(r, (5, 5, 2, 63))


class QuestLogTest(unittest.TestCase):
    LOG = r"""
      LOG = { { title = "Zone", isHeader = true }, { questID = 1, title = "flag", isComplete = true }, { questID = 2, title = "asked" },
        { questID = 3, title = "failed", isComplete = -1 }, { questID = 4, title = "open", isComplete = false },
        { questID = 5, title = "failed too" }, { questID = 0, title = "no id", isComplete = 1 } }
      C_QuestLog = { GetNumQuestLogEntries = function() return #LOG end, GetInfo = function(i) return LOG[i] end,
        IsComplete = function(id) return id == 2 or id == 3 or id == 5 end, IsFailed = function(id) return id == 5 end,
        GetLogIndexForQuestID = function(id) for i, q in ipairs(LOG) do if q.questID == id then return i end end end }
    """
    WALK = """local out = {}
      FLT.EachLogQuest(function(id, title, complete, i) out[#out + 1] = table.concat({ tostring(id), title, tostring(complete), i }, ":") end)
      return table.concat(out, " ")"""

    def test_complete_failed_and_missing_ids(self):
        e = Env()
        e.run(self.LOG)
        self.assertEqual(e.run(self.WALK), "1:flag:true:2 2:asked:true:3 3:failed:false:4 4:open:false:5 5:failed too:false:6 nil:no id:true:7")

    def test_the_walk_can_stop(self):
        e = Env()
        e.run(self.LOG)
        self.assertEqual(e.run("local n = 0; FLT.EachLogQuest(function(id) n = n + 1; return id == 2 end); return n"), 2)

    def test_the_old_api(self):
        e = Env()
        e.run("""C_QuestLog = nil
          GetNumQuestLogEntries = function() return 4 end
          GetQuestLogTitle = function(i)
            local r = ({ { "Zone", true }, { "done", nil, 1, 11 }, { "failed", nil, -1, 12 }, { "open", nil, nil, 13 } })[i]
            return r[1], 60, nil, r[2], nil, r[3], nil, r[4]
          end""")
        self.assertEqual(e.run(self.WALK), "11:done:true:2 12:failed:false:3 13:open:false:4")

    def test_in_log(self):
        e = Env()
        e.run(self.LOG)
        self.assertEqual(e.run("return FLT.QuestInLog(2), FLT.QuestInLog(99), FLT.QuestInLog(nil)"), (True, False, False))
        self.assertEqual(e.run("C_QuestLog = nil; GetQuestLogIndexByID = function(q) return q == 7 and 3 or 0 end; return FLT.QuestInLog(7), FLT.QuestInLog(8)"),
                         (True, False))

    def test_the_quests_tab_sees_them_the_same_way(self):
        e = Env()
        e.run(self.LOG)
        e.load("Ess/QuestCore.lua")
        r = e.run("local l = FLT.Ess.Quests.QuestLog(true); return l[1].complete, l[2].complete, l[3].complete, l[5].complete, l[2].index")
        self.assertEqual(r, (True, True, False, False, 3))


class ShoppingReportTest(unittest.TestCase):
    def test_what_the_chat_says(self):
        e = Env()
        e.load("SkillUp.lua")
        r = e.run("""local out = {}
          FLT.Msg = function(s) out[#out + 1] = s:match("^[^(%-.]+"):gsub("%s+$", "") end
          local list, own = FLT.SkillUp.ReportShopping("My List"), FLT.SkillUp.ReportShopping(nil, "made", "failed")
          list(true, 2); list(false, 0); list(true, 0, "tsm"); list(false, 0, "tsm"); list(false, 0, "essential"); own(true, 2); own(false, 0)
          return table.concat(out, "|")""")
        self.assertEqual(r, 'Shopping list "My List" is in Auctionator|2 materials could not be added yet|Auctionator did not take the list|'
                            'The TSM search could not be made yet|The shopping list could not be made yet|made|failed')


if __name__ == "__main__":
    unittest.main()
