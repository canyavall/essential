"""Dungeons & Raids > Settings in the tab's side list (2026-12-21: moved there from the Settings page)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env, ESS  # noqa: E402


class DungeonSettingsTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run("""OneForAllDB = {}
          FLT.UI = FLT.UI or {}
          FLT.UI.RegisterPanel = FLT.UI.RegisterPanel or function() end
          FLT.NewFS = FLT.NewFS or function(p, n, l, t) return p:CreateFontString(n, l, t) end
          FLT.SkinBlizz = FLT.SkinBlizz or function(f) return f end
          FLT.UI.PageHeader = FLT.UI.PageHeader or function(p) local h = CreateFrame("Frame", nil, p); h.Set = function() end; return h end
          FLT.DUNGEONS = { { name = "Wailing Caverns", minLevel = 17 }, { name = "Scholomance", minLevel = 58 } }
          FLT.UI.DUNGEON_BRACKETS = { { id = "low", label = "Level 10-29", min = 10, max = 29 },
            { id = "mid", label = "Level 30-49", min = 30, max = 49 }, { id = "high", label = "Level 50-60", min = 50, max = 60 } }
          REFRESHED = 0
          FLT.UI.RefreshDungeonList = function() REFRESHED = REFRESHED + 1 end""")
        # the block at the end of UI/Dungeons.lua (the rest of that file needs the whole addon)
        text = open(os.path.join(ESS, "UI", "Dungeons.lua"), encoding="utf-8").read()
        block = text[text.index("-- Dungeons & Raids > Settings (in this file"):]
        self.env.run('local L = setmetatable({}, { __index = function(_, k) return k end })\n' + block)

    def test_rows_and_saved_values(self):
        r = self.env.run("""local brackets, other = FLT.UI.DungeonSettingRows()
          other[1][4](true)          -- only dungeons for my level
          other[2][4](true)          -- highest first
          other[3][4](false)         -- no recipe drops
          brackets[1][4](false)      -- hide the first bracket shown
          local b = OneForAllDB.dungeonBrowse
          return #brackets, b.onlyFit, b.highFirst, OneForAllDB.dungeonRecipes, b.hiddenBrackets.low, brackets[1][3](), REFRESHED""")
        # brackets without a dungeon are not offered; every list change redraws the list
        self.assertEqual(r, (2, True, True, False, True, False, 3))

    def test_pane_builds(self):
        self.assertTrue(self.env.run("return FLT.UI.CreateDungeonSettings(UIParent) ~= nil"))

    def test_gone_from_the_settings_page(self):
        text = open(os.path.join(ESS, "UI", "Settings.lua"), encoding="utf-8").read()
        self.assertNotIn('section(1, L["Dungeons | Raids"]', text)


if __name__ == "__main__":
    unittest.main()
