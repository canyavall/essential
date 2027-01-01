"""Professions > All recipes: who in the guild knows a recipe - the flag and count in the list, names on mouseover and under the
recipe's title (addons/Essential/UI/ProfessionRecipes.lua). In the offline preview."""
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402

PAGE = """
KNOW = { [2540] = { { "Ann Smith", true, "Durotar" }, { "Bo Reed", false }, { "Cy Holm", false } }, [2538] = { { "Bo Reed", false } } }
Essential.GetGuildRecipeKnowers = function(prof, spell) return prof == "Cooking" and KNOW[spell] or nil end
OneForAllDB.recipeKnowFilter = nil
Essential:OpenPanel("professions"); Essential.UI.EnsurePanel("professions")
Essential.ShowRecipeInProfessions("Cooking", 2540)
local rows, texts = {}, {}
local function each(f)
  for _, c in ipairs({ f:GetChildren() }) do if c:IsShown() then
    if c.guildN and c.recipe then rows[c.recipe.s] = c end
    each(c)
  end end
  for _, t in ipairs({ f:GetRegions() }) do if t.GetText and t:IsShown() then texts[#texts + 1] = t:GetText() end end
end
each(OneForAllFrame)
ALL = table.concat(texts, "\\n")
TIP = {}
local function line(_, a, b) TIP[#TIP + 1] = b and type(b) == "string" and (a .. "=" .. b) or a end
GameTooltip.AddLine, GameTooltip.AddDoubleLine = line, line
"""


class GuildMarkTest(unittest.TestCase):
    def setUp(self):
        self.g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" }, recipeShowOffline = true }', (1920, 1080))

    def tearDown(self):
        self.assertEqual([e["msg"] for e in json.loads(self.g.state(True))["errors"]], [])

    def test_flag_count_and_who(self):
        r = self.g.lua.execute(PAGE + """
          local a, b, none = rows[2540], rows[2538], nil
          for s, x in pairs(rows) do if not KNOW[s] then none = x end end
          a:GetScript("OnEnter")(a); local tip = table.concat(TIP, "|"); TIP = {}
          none:GetScript("OnEnter")(none)
          return a.checks[2]:IsShown(), a.guildN:GetText(), b.checks[2]:IsShown(), b.guildN:GetText() or "", none.checks[2]:IsShown(),
            tip, #TIP, a.checks[1]:IsShown()""")
        self.assertEqual(r[:5], (True, "3", True, "", False))
        self.assertIn("Ann Smith=Durotar|Bo Reed=offline|Cy Holm=offline", r[5])
        self.assertEqual(r[6:], (0, False))

    def test_names_under_the_title_and_offline_ones_listed(self):
        text, setting = self.g.lua.execute(PAGE + "return ALL, OneForAllDB.recipeShowOffline")
        self.assertRegex(text, r"Guild: \S*Ann Smith\|r.*Bo Reed\|r.*\+1")
        self.assertIn("Cy Holm", text)
        self.assertIsNone(setting)

    def test_button_with_the_crafters(self):
        r = self.g.lua.execute("""
          Essential.GetGuildCrafters = function(p)
            if p ~= "Cooking" then return {}, 0 end
            return { { name = "Ann Smith", skill = 120, online = true, zone = "Durotar", recipes = 9 }, { name = "Bo Reed", skill = 75, online = false } }, 2
          end
          Essential.OpenGuildCrafter = function(c) OPENED = c.name return true end
          OPTS = nil
          Essential.UI.OpenDropDown = function(_, o, _, pick) OPTS, PICK = o, pick end""" + PAGE + """
          local btn
          local function find(f) for _, c in ipairs({ f:GetChildren() }) do if c.crafterBtn then btn = c.crafterBtn end; find(c) end end
          find(OneForAllFrame)
          local shown, label = btn:IsShown(), btn._label:GetText()
          btn:GetScript("OnClick")(btn); PICK(2)
          Essential.ShowRecipeInProfessions("Alchemy", Essential.PROFESSION_RECIPES.Alchemy[1].s)
          return shown, label, OPTS[1].label, OPTS[1].checked, OPTS[2].label, OPTS[2].checked, OPTS[3].label, OPENED, btn:IsShown()""")
        self.assertEqual(r[:2], (True, "In the guild: 4"))
        self.assertRegex(r[2], r"Ann Smith\|r  120  \S*Durotar")
        self.assertRegex(r[4], r"Bo Reed\|r  75  \S*offline")
        self.assertEqual((r[3], r[5]), (True, False))
        self.assertIn("+2", r[6])
        self.assertEqual(r[7:], ("Bo Reed", False))

    def test_a_long_list_of_crafters_goes_on(self):
        r = self.g.lua.execute("""
          local UI, picked = Essential.UI, nil
          local o = { max = 20 }; for i = 1, 45 do o[i] = { key = i, label = "n" .. i } end
          UI.OpenDropDown(OneForAllFrame or UIParent, o, nil, function(k) picked = k end, 200)
          local menu
          for _, f in ipairs({ UIParent:GetChildren() }) do if f.rows and f.rows[21] and f:IsShown() then menu = f end end
          local r = menu.rows
          local a = r[21].text:GetText(); r[21]:Click()
          local b, c = r[1].text:GetText(), r[21].text:GetText(); r[21]:Click()
          local d, e = r[20].text:GetText(), r[21].text:GetText()
          menu:GetScript("OnMouseWheel")(menu, 1); local g = r[20].text:GetText()
          r[20]:Click()
          return a, b, c, d, e, g, picked, menu:IsShown()""")
        self.assertIn("+25", r[0]); self.assertEqual(r[1], "n21"); self.assertIn("+5", r[2]); self.assertEqual(r[3], "n45")
        self.assertIn("Back", r[4]); self.assertEqual(r[5:], ("n42", 42, False))

    def test_a_members_window_is_not_stored_as_our_own(self):
        r = self.g.lua.execute("""
          GOT = nil
          Essential.OnOtherRecipes = function(p, s, full) GOT = p .. " " .. #s .. " " .. tostring(full) end
          local T, list = C_TradeSkillUI, Essential.PROFESSION_RECIPES.Alchemy
          T.IsTradeSkillGuildMember = function() return true end
          T.GetAllRecipeIDs = function() return { list[1].s, list[2].s, list[3].s } end
          T.GetRecipeInfo = function(id) return { learned = id ~= list[3].s } end
          T.GetBaseProfessionInfo = function() return { professionName = "Alchemy", professionID = 171, skillLevel = 90, maxSkillLevel = 150 } end
          OneForAllCharDB.professions = {}
          Essential.ScanProfessions()
          local a = OneForAllCharDB.professions.Alchemy
          local first = GOT; GOT = nil
          T.IsNPCCrafting = function() return true end
          Essential.ScanProfessions()
          return first, a and next(a.known) or nil, GOT""")
        self.assertEqual(r, ("Alchemy 2 true", None, None))


if __name__ == "__main__":
    unittest.main()
