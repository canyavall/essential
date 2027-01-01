"""Character > Talents (TalentPlanner.lua): the current talents first, planning for any class on the same page. In the offline preview."""
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402

# the game's talent trees, made from our own data: node = class * 1000 + n, the player's talents (config 1) = MINE[node] = rank
TRAITS = """
MINE = {}
do
  local D, view, ranks = Essential.TALENT_DATA, nil, {}
  Constants = Constants or {}; Constants.TraitConsts = { VIEW_TRAIT_CONFIG_ID = -3 }
  local me = select(3, UnitClass("player"))
  local function ref(node) return D[math.floor(node / 1000)].talents[node % 1000] end
  GetSpecializationInfoForClassID = function(c) return c end
  C_ClassTalents = { InitializeViewLoadout = function(s) view, ranks = s, {} end, GetActiveConfigID = function() return 1 end,
    ViewLoadout = function(list) for _, e in ipairs(list) do ranks[e.nodeID] = e.ranksPurchased end return true end }
  C_Traits = {
    GetConfigInfo = function(c) return { treeIDs = { c == 1 and me or view } } end,
    GetTreeNodes = function(t) local o = {} for i in ipairs(D[t].talents) do o[i] = t * 1000 + i end return o end,
    GetNodeInfo = function(c, n) local t, have = ref(n), c == 1 and MINE or ranks
      return { posX = t[1] * 6000 + t[3] * 600, posY = t[2] * 600, maxRanks = t[4], entryIDs = { n }, isVisible = true, currentRank = have[n] or 0 } end,
    GetEntryInfo = function(_, e) return { definitionID = e } end,
    GetDefinitionInfo = function(d) return { overrideName = ref(d)[5], overrideIcon = "Interface\\\\Icons\\\\INV_Misc_QuestionMark" } end,
  }
end
"""
# what the page shows: points in the three trees, and its buttons by name
PAGE = """
local U = Essential.UI
Essential:OpenPanel("talents")
local page = U.EnsurePanel("talents")
local function each(f, fn) for _, c in ipairs({ f:GetChildren() }) do if c:IsShown() then fn(c); each(c, fn) end end end
function BTN(label) local b; each(page, function(c) if c._label and c._label:GetText() == label then b = b or c end end); return b end
function PRESS(label) BTN(label):GetScript("OnClick")(BTN(label), "LeftButton") end
function POINTS() local o = {}; each(page, function(c) if c.points then o[#o + 1] = c.points:GetText():match("%d+") end end); return table.concat(o, "/") end
function TALENT(name, mouse) HIT = false; each(page, function(c) if c.name == name and c.node and not HIT then HIT = true; c:GetScript("OnClick")(c, mouse or "LeftButton") end end) end
function STATE() return POINTS() .. (BTN("Save preset") and " plan" or " now") end
"""


class TalentsTest(unittest.TestCase):
    def setUp(self):
        self.g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }', (1920, 1080))
        self.run_ = self.g.lua.execute
        self.run_(TRAITS)
        self.run_("""local c = select(3, UnitClass("player")); FIRST = Essential.TALENT_DATA[c].talents[1]
          NAME, SECOND = FIRST[5], Essential.TALENT_DATA[c].talents[2][5]; MINE[c * 1000 + 1] = FIRST[4]""")
        self.max = self.run_("return FIRST[4]")

    def tearDown(self):
        self.assertEqual([e["msg"] for e in json.loads(self.g.state(True))["errors"]], [])

    def test_one_page_in_the_menu(self):
        r = self.run_("""local o, l = {}, {} for _, s in ipairs(Essential.UI.panels) do o[s.key] = s.label end
          return o.talents, o.mytalents""")
        self.assertEqual(r, ("Talents", None))

    def test_opens_with_the_current_talents_read_only(self):
        r = self.run_(PAGE + 'local a = STATE(); TALENT(SECOND); TALENT(NAME, "RightButton"); return a, STATE()')
        self.assertEqual(r, (f"{self.max}/0/0 now",) * 2)

    def test_plan_from_them_and_back(self):
        r = self.run_(PAGE + """
          PRESS("Plan with these talents"); local a = STATE()
          TALENT(SECOND); local b = STATE()
          PRESS("Current talents"); local c = STATE()
          local asked; Essential.UI.Confirm = function(t, yes) asked = t; yes() end
          PRESS("Plan with these talents")                     -- the plan above was not saved: asked first
          return a, b, c, asked ~= nil, STATE()""")
        n = self.max
        self.assertEqual(r, (f"{n}/0/0 plan", f"{n + 1}/0/0 plan", f"{n}/0/0 now", True, f"{n}/0/0 plan"))

    def test_plan_for_another_class(self):
        r = self.run_(PAGE + """
          PRESS("Mage"); local a = STATE()
          TALENT(Essential.TALENT_DATA[8].talents[1][5]); local b = STATE()
          Essential:OpenPanel("armory"); Essential:OpenPanel("talents")   -- still planning
          local c = STATE()
          Essential.UI.TalentsClass(1); PRESS("Mage")
          return a, b, c, STATE()""")
        self.assertEqual(r[0], "0/0/0 plan")
        self.assertEqual(r[1:], (r[1],) * 3)
        self.assertIn("1", r[1])

    def test_follows_the_header(self):
        r = self.run_("""
          local me = Essential.CharKey()
          ALT = "Player-" .. tostring(me):match("^Player%-(%d+)%-") .. "-ALT1"
          local t = Essential.TALENT_DATA[8].talents[1]
          OneForAllDB.chars[ALT] = { name = "Altchar", class = "MAGE", lv = 60, faction = UnitFactionGroup("player"), realm = GetRealmName(),
            build = Essential.TalentCode.Encode(8, { [t[5]:lower()] = 1 }) }
        """ + PAGE + """
          local V = Essential.Ess.View
          PRESS("Priest"); local a = STATE()
          V.SetChar(ALT); local b = STATE()                               -- his talents
          V.Set("ROGUE"); local c = STATE()                               -- a class only: its plan
          V.Set(nil)
          return a, b, c, STATE()""")
        self.assertEqual((r[0], r[2], r[3]), ("0/0/0 plan", "0/0/0 plan", f"{self.max}/0/0 now"))
        self.assertRegex(r[1], "1.* now$")

    def test_import_goes_to_planning(self):
        r = self.run_(PAGE + 'Essential.TalentImport(Essential.TalentCode.Encode(8, {})); return STATE()')
        self.assertEqual(r, "0/0/0 plan")


if __name__ == "__main__":
    unittest.main()
