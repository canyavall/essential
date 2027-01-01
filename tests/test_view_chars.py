"""The header's pick of one of your characters (Ess/ViewAs.lua + FLT.Who in Characters.lua): the menu lists them, picking one shows
his saved class, level, spec, reputation and quests everywhere; the played character's own state (guild sync, books) stays real."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_view import make_env as view_env  # noqa: E402

CHARS = r"""
FLT.SafeCall = FLT.SafeCall or function(_, fn, ...) return pcall(fn, ...) end
FLT.CharKey = function() return "Player-1-HUNT" end
FLT.IsMyChar = function(k) return k == "Player-1-HUNT" end
FLT.ShowName = function(_, d) return d.name end
FLT.Ess.ClassHex = function() return "|cffffffff" end
UnitFactionGroup = function() return "Alliance", "Alliance" end
UnitLevel = function() return 10 end
FLT.GEAR_WEIGHTS.DRUID = { specs = { { name = "Balance" }, { name = "Feral" }, { name = "Restoration" } } }
LOCALIZED_CLASS_NAMES_MALE.DRUID = "Druid"
REAL_DONE = { [100] = true }
C_QuestLog.IsQuestFlaggedCompleted = function(q) return REAL_DONE[q] == true end
OneForAllDB = OneForAllDB or {}
OneForAllDB.chars = {
  ["Player-1-HUNT"] = { name = "Xenita", class = "HUNTER", lv = 10, faction = "Alliance" },
  ["Player-1-DRU"] = { name = "Xeenaa", class = "DRUID", lv = 60, faction = "Alliance",
    done = { 200, 300 }, qlog = { [400] = true }, rep = { { n = "Cenarion Circle", id = 609, st = 6, v = 1200, m = 6000 } },
    cfg = { gearSpec = 3 } },
  ["Player-1-HORDE"] = { name = "Orc", class = "WARRIOR", lv = 60, faction = "Horde" },
}
"""


def make_env():
    env = view_env()
    env.run(CHARS)
    env.run("""
      -- FLT:IsQuestDone as Core.lua has it (Core.lua itself needs more of the game than the mock has)
      function FLT:IsQuestDone(qid)
        local v = FLT.Who.IsQuestDone(qid); if v ~= nil then return v end
        return FLT:IsQuestDoneReal(qid)
      end
      function FLT:IsQuestDoneReal(qid) return C_QuestLog.IsQuestFlaggedCompleted(qid) end
    """)
    return env


class ViewCharsTest(unittest.TestCase):
    def test_menu_lists_your_characters_of_this_faction(self):
        env = make_env()
        r = env.run("""
          local items = FLT.Ess.View.MenuItems()
          local keys = {}
          for _, it in ipairs(items) do keys[#keys + 1] = it.key or ("-" .. it.label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
          return table.concat(keys, ",")
        """)
        keys = r.split(",")
        self.assertEqual(keys[0], "-Your characters")
        self.assertEqual(keys[1:3], ["@Player-1-HUNT:", "@Player-1-DRU:"])  # the played one first
        self.assertNotIn("@Player-1-HORDE:", keys)                         # only this faction
        self.assertEqual(keys[3], "-Any class")
        self.assertIn("DRUID:", keys)

    def test_pick_druid_balance_shows_his_data(self):
        env = make_env()
        r = env.run("""
          local V = FLT.Ess.View
          V.Pick("@Player-1-DRU:1")
          local W = FLT.Who
          local Q = FLT.Ess.Quests
          local st = { W.Standing(609) }
          return FLT.ViewClass(), select(2, W.UnitClass("player")), W.UnitLevel("player"), V.Spec(), V.Label(),
                 FLT:IsQuestDone(200), FLT:IsQuestDone(100), FLT:IsQuestDoneReal(100), Q.QuestLog()[400] ~= nil,
                 st[1], OneForAllCharDB.essView.char, REFRESHED
        """)
        self.assertEqual(r, ("DRUID", "DRUID", 60, 1, "Xeenaa  ·  Balance", True, False, True, True, 6, "Player-1-DRU", 1))

    def test_back_to_played_and_class_pick_clear_the_character(self):
        env = make_env()
        r = env.run("""
          local V = FLT.Ess.View
          V.Pick("@Player-1-DRU:")
          local spec = V.Spec()                                -- his own saved spec stays (3)
          V.Pick("@Player-1-HUNT:")
          local a = { spec, tostring(FLT.Who.key), FLT.ViewClass(), tostring(OneForAllCharDB.essView.char), FLT:IsQuestDone(100) }
          V.Pick("@Player-1-DRU:2")
          V.Pick("MAGE:1")                                     -- a class: not your druid any more
          a[#a + 1] = tostring(FLT.Who.key); a[#a + 1] = FLT.ViewClass()
          return unpack(a)
        """)
        self.assertEqual(r, (3, "nil", "HUNTER", "nil", True, "nil", "MAGE"))

    def test_restore_at_login(self):
        env = make_env()
        r = env.run("""
          local V = FLT.Ess.View
          OneForAllCharDB.essView = { char = "Player-1-DRU", cfg = {} }
          V.Restore()
          local a = { tostring(FLT.Who.key) }
          V.Pick("@Player-1-HUNT:")                            -- back to the played one
          a[#a + 1] = tostring(OneForAllCharDB.essView.char)
          OneForAllCharDB.essView.char = "Player-1-HORDE"     -- not one of this faction: dropped
          V.Restore()
          a[#a + 1] = tostring(FLT.Who.key); a[#a + 1] = tostring(OneForAllCharDB.essView.char)
          return unpack(a)
        """)
        self.assertEqual(r, ("Player-1-DRU", "nil", "nil", "nil"))

    def test_own_weights_and_gear_sets_in_the_menu(self):
        """What only the Gear Planner's own spec picker had (removed 2026-12-26): in the list of the character shown."""
        env = make_env()
        env.run("""
          LOG = {}
          local GV = FLT.GearValue
          GV.Profiles = function() return { { name = "Raid mix" } }, 1 end
          GV.SpecOptions = function()
            local s = OneForAllCharDB.gearSpec
            return { { key = 0, label = "Active spec" }, { key = 1, label = "x" }, { key = "p1", label = "Raid mix" } }, s == "custom" and "p1" or s or 0, 1
          end
          GV.DisplayName = function() return "Raid mix" end
          GV.SelectProfile = function() GV.SetSpec("custom") end
          GV.ActiveKey = function() local s = OneForAllCharDB.gearSpec; return type(s) == "number" and "s" .. s or nil end
          GV.SetPairs = function() return { { key = "s2", label = "Survival", set = { name = "Bow set" } } } end
          GV.Base = function() return BASE end
          GV.SetBase = function(n) BASE = n end
          FLT.UI.CloseCascadeMenu = function() LOG[#LOG + 1] = "closed" end
          FLT.UI.ShowWeightEditor = function() LOG[#LOG + 1] = "editor" end
          -- the ticked rows of the played character
          function TICKS()
            local out = {}
            for _, it in ipairs(FLT.Ess.View.MenuItems()) do
              if it.key == "@Player-1-HUNT:" then for _, c in ipairs(it.children) do if c.checked then out[#out + 1] = c.key end end end
            end
            return table.concat(out, " ")
          end""")
        r = env.run("""
          local V, a = FLT.Ess.View, {}
          local function note() a[#a + 1] = TICKS(); a[#a + 1] = V.Label() end
          V.Pick("!p1"); note()
          V.Pick("!set1"); note()
          V.Pick("@Player-1-HUNT:1"); note(); a[#a + 1] = tostring(BASE)
          V.Pick("!edit"); a[#a + 1] = table.concat(LOG, ","); a[#a + 1] = OneForAllCharDB.gearSpec
          V.Pick("MAGE:1")                                     -- another class: nothing of yours in it
          for _, it in ipairs(V.MenuItems()) do for _, c in ipairs(it.children or {}) do if tostring(c.key):sub(1, 1) == "!" then a[#a + 1] = c.key end end end
          return unpack(a)""")
        self.assertEqual(r[0:2], ("!p1", "Hunter  ·  Raid mix"))
        self.assertEqual(r[2], "@Player-1-HUNT:2 !set1")
        self.assertTrue(r[3].endswith("(Bow set)"), r[3])
        self.assertEqual(r[4], "@Player-1-HUNT:1")
        self.assertEqual(r[6:], ("nil", "closed,editor", "custom"))

    def test_quests_saved_at_login(self):
        env = make_env()
        r = env.run("""
          C_QuestLog.GetAllCompletedQuestIDs = function() return { 30, 10, 20 } end
          WOW.log = { { id = 55, complete = true }, { id = 56 } }
          local d = {}
          FLT.Chars._quests(d, true)
          local a = { table.concat(d.done, ","), tostring(d.qlog[55]), tostring(d.qlog[56]) }
          C_QuestLog.GetAllCompletedQuestIDs = function() return {} end   -- empty right after login: keep the last list
          WOW.log = {}
          FLT.Chars._quests(d, true)
          a[#a + 1] = table.concat(d.done, ","); a[#a + 1] = tostring(next(d.qlog))
          return unpack(a)
        """)
        self.assertEqual(r, ("10,20,30", "true", "false", "10,20,30", "nil"))


    def test_learned_saved_for_the_classes_tab(self):
        env = make_env()
        r = env.run("""
          FLT.TrainerKnownIDs = function() return { 1494, 5116 } end
          OneForAllCharDB.petAbilities = { Bite = { [1] = true, [2] = true } }
          local d = {}
          FLT.Chars._learned(d)
          OneForAllCharDB.petAbilities.Bite[3] = true                 -- a copy: his own file changes on its own
          FLT.TrainerKnownIDs = function() return {} end              -- empty right after login: keep the last list
          FLT.Chars._learned(d)
          return table.concat(d.spells, ","), d.petAbilities.Bite[2], d.petAbilities.Bite[3] == true
        """)
        self.assertEqual(r, ("1494,5116", True, True))

    def test_pet_bar_copies_the_pets_only(self):
        # PET_BAR_UPDATE fires often for hunters and warlocks: it must not scan every trainer spell (2026-12-21)
        env = make_env()
        r = env.run("""
          local scans = 0
          FLT.TrainerKnownIDs = function() scans = scans + 1; return { 1494 } end
          OneForAllCharDB.petAbilities = { Bite = { [1] = true } }
          local C = FLT.Chars
          C._mark("pet"); C._run()
          local d = OneForAllDB.chars[next(OneForAllDB.chars)]
          local afterPet, copied = scans, d.petAbilities and d.petAbilities.Bite[1] == true
          C._mark("spells"); C._run()
          return afterPet, copied, scans
        """)
        self.assertEqual(r, (0, True, 1))

    def test_quest_done_of_an_alt_without_a_saved_list(self):
        env = make_env()
        r = env.run("""
          FLT.Ess.View.Pick("@Player-1-DRU:1")
          OneForAllDB.chars["Player-1-DRU"].done = nil
          local ok, v = pcall(FLT.Who.IsQuestDone, 123)
          return ok, v""")
        self.assertEqual(r, (True, False))

class OwnBagsTest(unittest.TestCase):
    def test_item_verdict_stays_the_played_characters(self):
        """An alt who did the quest is picked in the header: your own item is still needed, the Quests list shows the alt."""
        env = make_env()
        env.run('FLT.QUEST_DB = { [900] = { n = "My quest", lv = 5, rl = 1, ob = "i7777" } }')
        env.load("Ess/QuestCore.lua")
        env.load("Ess/QuestTips.lua")
        r = env.run("""
          local Q, T = FLT.Ess.Quests, FLT.Ess.QuestTips
          WOW.log = { { id = 900 } }
          WOW.bags = { [0] = { 7777 } }
          OneForAllDB.chars["Player-1-DRU"].done = { 900 }
          local function tip() local o = {} for _, l in ipairs(T.Lines(7777)) do o[#o + 1] = l[1] end return table.concat(o, "\\n") end
          Q.InvalidateLog()
          local before = tip()
          FLT.Ess.View.Pick("@Player-1-DRU:1")
          return before == tip(), before:find("Needed for a quest in your log", 1, true) ~= nil, select(2, Q.ItemVerdict(7777)),
            #Q.ScanBags() == 1 and Q.ScanBags()[1].verdict, Q.Status(900), Q.Status(900, true)
        """)
        self.assertEqual(r, (True, True, "needed", "needed", "done", "log"))


if __name__ == "__main__":
    unittest.main()
