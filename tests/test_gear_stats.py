"""The numbers under the Gear Planner's character and what other gear changes in them (UI/GearStats.lua, CharStats.Rates)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = """
STATS = {
  [1] = { ITEM_MOD_INTELLECT_SHORT = 10, ITEM_MOD_SPELL_POWER_SHORT = 20, ITEM_MOD_CRIT_RATING_SHORT = 14 },
  [2] = { ITEM_MOD_INTELLECT_SHORT = 22, ITEM_MOD_STAMINA_SHORT = 5, ITEM_MOD_HIT_RATING_SHORT = 20 },
  [3] = { ITEM_MOD_STRENGTH_SHORT = 10, ITEM_MOD_AGILITY_SHORT = 20 },
  [4] = { ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = 30 }, [5] = { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 12 },
  [10] = {}, [11] = {}, [12] = {}, [20] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 50 }, [21] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 40 }, [22] = {}, [30] = {}, [31] = {},
}
LOC = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_HEAD", [3] = "INVTYPE_CHEST", [10] = "INVTYPE_FINGER", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_FINGER",
  [20] = "INVTYPE_2HWEAPON", [21] = "INVTYPE_WEAPON", [22] = "INVTYPE_HOLDABLE" }
local function id(l) return tonumber(tostring(l):match("item:(%d+)") or l) end
C_Item = { GetItemStats = function(l) return STATS[id(l)] end, GetItemInfo = function(l) return "Item " .. id(l) end,
  GetItemInfoInstant = function(l) return id(l), "", "", LOC[id(l)] end }
time = function() return 0 end
FLT.UI = { NewLine = function() end, GOLD = { 1, 1, 1 } }
FLT.IsSecret = function(v) return v == "secret" end
FLT.Str = function(v) return type(v) == "string" and v or nil end
FLT.GEAR_LOC_SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_CHEST = { 5 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_HOLDABLE = { 17 } }
FLT.ITEM_SETS = { items = { [30] = 1, [31] = 1 }, bonus = { [1] = { { 2, { PCT_ITEM_MOD_CRIT_RATING_SHORT = 1 } } } } }
FLT.ENCHANTS = { [99] = { "x", { ITEM_MOD_STAMINA_SHORT = 100 } } }
RATES = { critInt = 0.02, critAgi = 0.05, dodgeAgi = 0.05, apStr = 2, apAgi = 0, rapAgi = 0, hp = 10, regen = 0.5, crit = 0.1, hit = 0.1 }
"""


class GearStatsTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("Data/GearWeights.lua")
        self.env.load("Ess/CharStats.lua")
        self.env.load("UI/GearStats.lua")

    def delta(self, a, b, more=""):
        r = self.env.run(f"""local d, open = FLT.GearStats.Delta({a}, {b}, RATES, "MAGE", 60{more})
          local out = {{}} for k, v in pairs(d) do out[k] = math.floor(v * 1000 + 0.5) / 1000 end return out, open""")
        return dict(r[0].items()), r[1]

    def test_another_helmet(self):
        d, still = self.delta('{ [1] = "item:1" }', '{ [1] = "item:2" }')
        self.assertFalse(still)
        self.assertEqual((d["stat4"], d["stat3"], d["health"], d["mana"], d["sp_fire"], d["heal"]), (12, 5, 50, 180, -20, -20))
        self.assertAlmostEqual(d["scrit"], 12 * 0.02 - 14 * 0.1)  # intellect gives some of the lost crit back
        self.assertAlmostEqual(d["mcrit"], -1.4)
        self.assertEqual((d["shit"], d["mhit"]), (2, 2))  # one hit for everything
        self.assertNotIn("stat1", d)

    def test_attributes_give_power_and_armor(self):
        d, _ = self.delta("{}", '{ [5] = "item:3" }')
        self.assertEqual((d["ap"], d["mcrit"], d["dodge"], d["armor"], d["mdps"]), (20, 1, 1, 40, round(20 / 14, 3)))

    def test_spell_damage_does_not_heal_and_schools_stay_apart(self):
        d, _ = self.delta("{}", '{ [1] = "item:4", [2] = "item:5" }')
        self.assertEqual((d["sp_shadow"], d["sp_fire"], d.get("heal")), (42, 12, None))
        self.assertEqual(self.env.run("return FLT.GearStats.Value({ sp_fire = 100, sp_shadow = 90 }, { sp_shadow = 30 }, 'sp')"), 120)

    def test_set_bonus_and_enchants(self):
        d, _ = self.delta('{ [1] = "item:30:99" }', '{ [1] = "item:30:99", [2] = "item:31" }')
        self.assertEqual(d["mcrit"], 1)
        d, _ = self.delta('{ [1] = "item:1:99" }', '{ [1] = "item:1" }')
        self.assertEqual(d, {})  # the enchant is not counted against the new item
        d, _ = self.delta('{ [1] = "item:1" }', '{ [1] = "item:1" }', ", { { 1, FLT.ENCHANTS[99][2] } }")
        self.assertEqual((d["stat3"], d["health"]), (100, 1000))

    def test_not_loaded_yet(self):
        self.assertTrue(self.delta("{}", '{ [1] = "item:777" }')[1])

    def test_class_values_when_the_game_told_nothing(self):
        r = self.env.run("""local d = FLT.GearStats.Delta({}, { [1] = "item:2", [5] = "item:3" }, nil, "HUNTER", 60)
          return d.rap, d.shit, d.health""")
        self.assertEqual(r, (40, 2, 50))

    def place(self, tried, worn="{}"):
        r = self.env.run(f"""local W = {worn}
          local p = FLT.GearStats.Place({tried}, function(s) return W[s] end)
          local out = {{}} for k, v in pairs(p) do out[k] = v end return out""")
        return dict(r.items())

    def test_places(self):
        self.assertEqual(self.place('{ "item:10", "item:11" }'), {11: "item:10", 12: "item:11"})  # two rings side by side
        self.assertEqual(self.place('{ "item:1", "item:2" }'), {1: "item:2"})
        self.assertEqual(self.place('{ "item:20" }', '{ [16] = "item:21", [17] = "item:22" }'), {16: "item:20", 17: False})
        self.assertEqual(self.place('{ "item:22" }', '{ [16] = "item:20" }'), {16: False, 17: "item:22"})
        r = self.env.run("""local _, at = FLT.GearStats.Place({ "item:1", "item:2" }, function() end) return at[1], at[2]""")
        self.assertEqual(r, (None, 1))

    def test_a_pair_from_the_bags_like_the_percent(self):
        self.env.run("FLT.GearValue = { Upgrade = function() return 5, 1, false, 4, nil, 0, true, 22, 17 end }")
        self.assertEqual(self.place('{ "item:21" }', '{ [16] = "item:20" }'), {16: "item:21", 17: "item:22"})

    def test_texts_and_roles(self):
        r = self.env.run("""local G = FLT.GearStats
          return G.DiffText("scrit", 15.66, 14.5), G.DiffText("health", 100, 150), (G.DiffText("ap", 5, 5.2)), G.DiffText("mana", nil, 5)""")
        self.assertEqual(r[0], "-1.16%"); self.assertEqual(r[1], "+50"); self.assertIsNone(r[3])
        roles = [self.env.run(f"return FLT.GearStats.Role({a})") for a in ('"MAGE"', '"HUNTER"', '"DRUID", "Restoration"', '"DRUID", "Feral (Bear)"',
                 '"DRUID", nil, { sp_fire = 300, ap = 100 }', '"SHAMAN", nil, { sp_fire = 0, ap = 100 }')]
        self.assertEqual(roles, ["caster", "ranged", "healer", "tank", "caster", "melee"])

    def test_every_number_has_a_name_and_a_colour(self):
        r = self.env.run("""local known, bad = { sp = true }, {}
          for _, s in ipairs(FLT.Ess.CharStats.SHEETS) do for _, g in ipairs(s.groups) do for _, row in ipairs(g[2]) do known[row[1]] = true end end end
          for _, list in pairs(FLT.GearStats.ROLES) do for _, k in ipairs(list) do if not known[k] then bad[#bad + 1] = k end end end
          return #bad""")
        self.assertEqual(r, 0)

    def test_rates_from_the_game(self):
        r = self.env.run("""
          UnitStat = function(_, i) return 0, i == 5 and 50 or 100 end
          GetSpellCritChanceFromStat = function(_, v) return v / 6000 end
          GetAttackPowerForStat = function(i, v) return math.max(0, v - 10) * (i == 1 and 2 or 0) end
          UnitHPPerStamina = function() return 10 end; GetUnitMaxHealthModifier = function() return 1.1 end
          GetManaRegenFromSpirit = function() return 5 end; CR_HIT_MELEE = 6
          GetCombatRatingBonusForCombatRatingValue = function(_, v) return v / 8 end
          GetDodgeChanceFromAttribute = function() return "secret" end
          local r = FLT.Ess.CharStats.Rates()
          return r.critInt, r.apStr, r.apAgi, r.hp, r.regen, r.hit, r.crit, r.dodgeAgi, FLT.Ess.CharStats.Read().rates.apStr""")
        for got, want in zip(r, (1 / 60, 2, 0, 11, 0.5, 0.125, None, None, 2)):
            if want is None: self.assertIsNone(got)
            else: self.assertAlmostEqual(got, want)


if __name__ == "__main__":
    unittest.main()
