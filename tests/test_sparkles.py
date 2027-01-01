"""Loot sparkles: the ported Herbs & Ores code runs inside Essential, the QoL switches drive it, and the
quest item sparkle setting is kept on (and off when switched off)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402

GAME = r"""
CVARS = { outlineModeShowLootEffectWhenDisabled = "0", SoftTargetInteract = "1", graphicsquality = "5" }
C_CVar = { GetCVar = function(k) return CVARS[k] end, SetCVar = function(k, v) CVARS[k] = tostring(v); return true end,
           GetCVarDefault = function() return "0" end }
GetCVar = C_CVar.GetCVar; SetCVar = C_CVar.SetCVar
InCombatLockdown = function() return false end
FLT.Msg = function(s) MSGS[#MSGS + 1] = s end
MSGS = {}
"""
FILES = ["Ess/QuestCore.lua", "Ess/Auction.lua", "Ess/SparklesGlue.lua", "Ess/Sparkles/Coloring.lua",
         "Ess/Sparkles/IconHider.lua", "Ess/Sparkles/Sparkles.lua"]


def make_env(imported=""):
    env = Env()
    env.run(STUBS)
    env.run("FLT.QUEST_DB = {}; FLT.QUEST_ENT = {}\n" + GAME + imported)
    for f in FILES:
        env.load(f)
    env.run("local f = FLT.Ess.Sparkles._frame; f._scripts.OnEvent(f, 'ADDON_LOADED', 'Essential')")
    return env


class SparklesTest(unittest.TestCase):
    def test_starts_with_defaults_and_quest_items(self):
        env = make_env()
        env.run("local f = FLT.Ess.Sparkles._frame; f._scripts.OnEvent(f, 'PLAYER_LOGIN')")
        r = env.run("""local db = FLT.Ess.SparkleNS.db
          return db.sparkleHerbs, db.sparkleOre, db.sparkleQuest, EssSparklesDB == db, CVARS.outlineModeShowLootEffectWhenDisabled""")
        self.assertEqual(r, (True, True, False, True, "1"))

    def test_master_switch_keeps_choices(self):
        env = make_env()
        rows = env.run("""
          local rows = {}
          local function group(c, t) return { title = t } end
          local function check(g, label, desc, tip, key, indent, get, set) rows[#rows + 1] = { label = label, get = get, set = set } end
          FLT.Ess.QoLRows({}, group, check)
          return rows""")
        labels = [rows[i].label for i in range(1, len(rows) + 1)]
        self.assertEqual(labels[0], "Loot sparkles")
        self.assertIn("Herbs", labels)
        self.assertIn("Only my professions", labels)
        env.g.ROWS = rows
        r = env.run("""
          local rows = ROWS
          local db, s = FLT.Ess.SparkleNS.db, FLT.Ess.Sparkles.Settings()
          s.cats.sparkleOre = false
          rows[1].set(false)                                  -- whole feature off
          local a, b, c = db.sparkleHerbs, db.sparkleCorpseLoot, CVARS.outlineModeShowLootEffectWhenDisabled
          rows[1].set(true)                                   -- on again: the categories as chosen
          return a, b, c, db.sparkleHerbs, db.sparkleOre, rows[1].get()
        """)
        self.assertEqual(r, (False, False, "0", True, False, True))

    def test_imported_settings(self):
        env = make_env("""EssSparklesDB = { sparkleHerbs = false, sparkleOre = true, onlyOwnProfessions = false,
          savedCVars = { SoftTargetInteract = "3" } }""")
        r = env.run("""local db, s = FLT.Ess.SparkleNS.db, FLT.Ess.Sparkles.Settings()
          return s.cats.sparkleHerbs, s.cats.sparkleOre, db.sparkleHerbs, db.onlyOwnProfessions, db.savedCVars.SoftTargetInteract""")
        self.assertEqual(r, (False, True, False, False, "3"))

    def test_texture_path(self):
        with open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                               "addons", "Essential_Sparkles", "Ess", "Sparkles", "Sparkles.lua"), encoding="utf-8") as fh:
            src = fh.read()
        self.assertIn(r'"Interface\\AddOns\\Essential_Sparkles\\Ess\\Sparkles\\flare"', src)
        self.assertTrue(os.path.exists(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                                    "addons", "Essential_Sparkles", "Ess", "Sparkles", "flare.tga")))


if __name__ == "__main__":
    unittest.main()
