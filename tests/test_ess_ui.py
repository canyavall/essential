"""Load Essential's own files with the REAL generated quest data and stubbed OneForAll UI widgets,
then drive the Quests tab, tooltips, settings pages, slash commands and the dungeon hook."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

STUBS = r"""
local FLT = ...
local function frame() return CreateFrame("Frame") end
FLT.L = setmetatable({}, { __index = function(_, k) return k end })
FLT.NewFS = function(owner) return frame() end
FLT.SkinBlizz = function(f) return f end
FLT.TextC = function(...) return ... end
FLT.SkinC = function(...) return ... end
FLT.SetTex = function(t, p) t:SetTexture(p) end
FLT.IsSecret = function() return false end
FLT.Str = function(s) return type(s) == "string" and s or nil end
PANELS, OPENED, MAPPED, LOGOPEN = {}, {}, {}, {}
FLT.UI = setmetatable({
  RegisterPanel = function(spec) PANELS[spec.key] = spec end,
  PageHeader = function() local h = frame(); h.Set = function() end; return h end,
  GoldButton = function() local b = frame(); b.SetLabel = function(self, t) self._label = t end; return b end,
  OpenDropDown = function(owner, opts, cur, onPick) LASTDROP = { opts = opts, pick = onPick } end,
  CardRow = function() local c = frame(); c.SetSelected = function(self, on) self._sel = on end; return c end,
  NAV_LINKS = {}, ASSET_ROOT = "x",
}, { __index = function() return function() return frame() end end })
local built = {}
function FLT:OpenPanel(key)
  OPENED[#OPENED + 1] = key
  local spec = PANELS[key]
  if spec and not built[key] then built[key] = spec.create(UIParent) end
  local p = built[key]
  if p and p._scripts and p._scripts.OnShow then p._scripts.OnShow(p) end
  return p
end
function FLT:ShowOnMap(loc) MAPPED[#MAPPED + 1] = loc end
FLT.OpenQuestInLog = function(id) LOGOPEN[#LOGOPEN + 1] = id end
FLT.DUNGEONS = {
  { key = "dm", name = "The Deadmines", raid = false, quests = { { id = 214, rewards = { { id = 2074 } } } } },
  { key = "ony", name = "Onyxia's Lair", raid = true, quests = {} },
}
FLT.DUNGEON_KEYS = { ["Onyxia's Lair"] = { { name = "Drakefire Amulet", steps = { { quest = 4182 } } } } }
FLT.ITEM_SETS = { items = { [2074] = 1 } }
FLT.QUEST_MISSABLE = { [1198] = "1200" }
FLT.QUEST_REWARDS = { items = "60,0,6,Layered Tunic\n2074,0,214,Solid Shortblade\n" }
API_PAGES = {}
OneForAll_API = { version = 1, RegisterPanel = function(spec) API_PAGES[spec.key] = spec; return true end,
                  OpenPanel = function(k) API_OPENED = k end }
SlashCmdList.ONEFORALL = function(msg) OFA_SLASH = msg end
"""

FILES = ["Ess/Pane.lua", "Ess/Data/QuestDB.lua", "Ess/QuestCore.lua", "Ess/QuestTags.lua", "Ess/QuestsUI.lua",
         "Ess/QuestTips.lua", "Ess/ModuleManager.lua", "Ess/Modules.lua"]


class EssUITest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.env = Env()
        cls.env.run(STUBS)
        for f in FILES:
            cls.env.load(f)
        cls.g = cls.env.g
        cls.Q = cls.env.flt.Ess.Quests

    def test_real_data_kobold_chain(self):
        self.assertEqual(self.Q.Name(7), "Kobold Camp Cleanup")
        chain = Env.pylist(self.Q.Chain(7))
        self.assertIn(7, chain)
        self.assertIn(15, chain)                               # 7 -> next in chain 15
        self.assertLess(chain.index(7), chain.index(15))
        name, m, *_ = self.Q.Ent("n", 197)
        self.assertEqual((name, m), ("Marshal McBride", 1429))

    def test_tags_from_oneforall_data(self):
        self.assertEqual(set(Env.pylist(self.Q.Tags(214))) >= {"D", "T"}, True)
        self.assertIn("AT", Env.pylist(self.Q.Tags(4182)))
        self.assertIn("M", Env.pylist(self.Q.Tags(1198)))
        self.assertEqual(self.Q.Dungeons(214)[1].name, "The Deadmines")
        self.assertIn("Drakefire Amulet", self.Q.Keys(4182)[1])

    def test_special_rewards(self):
        # the Armory's old "Special Quests": a type of the Quests tab, each quest of the chain names the reward
        self.assertIn("S", Env.pylist(self.Q.Tags(79976)))
        self.assertEqual(list(self.Q.SpecialRewards(79976).values()), [211527, 216619])
        self.assertEqual(list(self.Q.SpecialRewards(95140).values()), [267369])
        self.assertEqual(len(list(self.Q.SpecialRewards(7).values())), 0)
        self.assertEqual(len(list(self.env.run('return FLT.Ess.Quests.Search({ tag = "S" })').values())), 19)

    def test_registrations(self):
        self.assertIsNotNone(self.g.PANELS["essquests"])
        self.assertEqual(self.g.PANELS["essquests"].order, 9)
        self.assertEqual(len(list(self.g.API_PAGES.keys())), 0)          # no plugin pages: the plugins tab is gone
        self.assertEqual(len(list(self.env.flt.UI.NAV_LINKS.keys())), 0)  # no "Modules" group in the side menu (user 21.12.)

    def test_settings_rows_callable(self):
        # the Quality of Life rows (were the plugin pages): every get / set pair works
        self.env.run("OneForAllDB = {}")
        r = self.env.run("""
          local n = 0
          FLT.Ess.QoLRows({}, function(c, t) return t end, function(g, label, desc, tip, key, indent, get, set)
            set(get()); n = n + 1 end)
          return n
        """)
        self.assertEqual(r, 2)   # quest lines, Alt+click (Auction.lua not loaded here)
        self.assertEqual(self.g.OneForAllDB.ess.tip, True)

    def test_quests_tab_flow(self):
        self.env.run("OneForAllDB = {}")
        ui = self.env.flt.Ess.QuestsUI
        ui.OpenQuest(7)
        self.assertEqual(self.g.OPENED[len(self.g.OPENED)], "essquests")
        state = ui._state
        self.assertEqual(state.selected, 7)
        ui.OpenQuest(15)
        self.assertEqual(state.selected, 15)
        self.assertEqual(state.back[len(state.back)].qid, 7)   # back button returns to 7
        ui._panel.Refresh(ui._panel)
        # every filter + tag combination renders
        for f in ("mine", "all", "avail", "log", "done", "open"):
            for t in ("any", "D", "RA", "K", "AT", "T", "S", "C", "P", "M", "E", "R"):
                state.filter, state.tag = f, t
                ui._panel.Refresh(ui._panel)
        state.filter, state.tag = "all", "any"
        # the count line has the done / not done totals
        t = ui.DoneText(12, 30)
        self.assertIn("12 done", t)
        self.assertIn("30 not done", t)
        ui.Open("kobold")
        self.assertEqual(state.text, "kobold")
        # an item with quests and a bag view
        self.env.state.bags[0] = self.env.lua_list([8593])
        ui.OpenItem(8593)
        self.assertEqual(state.item, 8593)
        ui.OpenBags()
        self.assertEqual(state.mode, "bags")

    def test_attunements_in_quests(self):
        """Quests > Attunements: a key in the list, its quest opens in Quests, Back returns to the key."""
        r = self.env.run("""
          OneForAllDB = {}
          local e = { item = 1, name = "Test Key", raid = true, dungeons = {}, key = { steps = { { quest = 7 } } } }
          FLT.Attune = { List = function() return { e } end }
          FLT.UI.CreateAttunements = function(parent)
            local p = CreateFrame("Frame", nil, parent)
            p.Show1 = function(x) p.selected = x; if p.onSelect then p.onSelect(x) end end
            p.NavLabel = function(x) return x.name end
            p.NavCount = function() return "0/1" end
            p.Progress = function() return { count = 0, total = 1 } end
            return p
          end
          local ui = FLT.Ess.QuestsUI
          local found = ui.AttuneOf(7)[1] == e
          FLT.ShowAttunements(e)
          local s = ui._state
          local inAtt = s.mode == "attune" and s.att == e
          ui.OpenQuest(7)
          return found, inAtt, s.mode, s.selected, s.back[#s.back].att == e
        """)
        self.assertEqual(tuple(r), (True, True, "quests", 7, True))

    def test_render_many_real_quests(self):
        """Render a spread of real quests: catches nil errors on unusual data shapes."""
        self.env.run("OneForAllDB = {}")
        ui = self.env.flt.Ess.QuestsUI
        ui.OpenQuest(7)
        ids = sorted(int(k) for k in self.env.flt.QUEST_DB.keys())
        for qid in ids[:: max(1, len(ids) // 400)]:
            ui._selectQuest(qid)
        for item in (8593, 5026, 6652, 1129, 884):
            ui._selectItem(item)
        # a quest with saved rewards and gear from the quest data
        self.env.run(r"""FLT.QUEST_REWARDS = { items = "884,0,7,Some Gear\n" }
          FLT.Ess.Sub("questRewards")[7] = { c = { { 1129, 1 } }, r = { { 5026, 2 } }, m = 1234, xp = 500, lv = 10 }""")
        ui._selectQuest(7)

    def test_tooltip_lines(self):
        self.env.run("OneForAllDB = {}")
        lines = [ln[1] for ln in Env.pylist(self.env.flt.Ess.QuestTips.Lines(8593))]
        self.assertTrue(any("Scrimshank" in ln for ln in lines), lines)
        self.assertEqual(len(Env.pylist(self.env.flt.Ess.QuestTips.Lines(999999))), 0)
        tt = self.g.GameTooltip
        tt._item = 8593
        tt._lines = self.env.lua.table()
        self.env.flt.Ess.QuestTips.OnItemTooltip(tt)
        self.assertGreater(len(tt._lines), 0)

    def test_slash_and_modules(self):
        sl = self.g.SlashCmdList.ESSENTIAL
        sl("options")
        self.assertEqual(self.g.OPENED[len(self.g.OPENED)], "qol")
        sl("reset")
        self.assertEqual(self.g.OFA_SLASH, "reset")           # everything else goes to OneForAll's /ofa
        self.env.run("SLASH_TESTX1 = '/testx'; SlashCmdList.TESTX = function(m) TESTX = 'ran' .. m end")
        self.assertTrue(self.env.flt.Ess.Modules.RunSlash("/TESTX", "!"))
        self.assertEqual(self.g.TESTX, "ran!")
        self.assertFalse(self.env.flt.Ess.Modules.RunSlash("/nothere"))

    def test_duplicate_guard(self):
        self.env.run("C_AddOns = { IsAddOnLoaded = function(n) return n == 'OneForAll' end, "
                     "DisableAddOn = function(n) DISABLED = n end }")
        self.assertTrue(self.env.flt.Ess.Modules.CheckDuplicate())
        self.assertEqual(self.g.DISABLED, "OneForAll")
        self.env.run("C_AddOns = nil")

    def test_dungeon_hook(self):
        right = self.g.CreateFrame("Frame")
        q = self.env.lua.table()
        q.id = 214
        self.env.flt.Ess.OnDungeonQuest(right, q)
        self.assertEqual(right.essQuestButton.qid, 214)


if __name__ == "__main__":
    unittest.main()
