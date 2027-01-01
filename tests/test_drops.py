"""Items page (Essential_Mobs/Ess/Drops.lua, DropsUI.lua), its data addon and the generator's loot maths."""
import importlib.util
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_mobs import make_env as mobs_env  # noqa: E402
from wowenv import ROOT  # noqa: E402

DATA = os.path.join(ROOT, "addons", "Essential_DropData", "DropData.lua")
spec = importlib.util.spec_from_file_location("dropgen", os.path.join(ROOT, "tools", "dropdb", "gen.py"))
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)


def make_env(real=False):
    env = mobs_env()
    if real:
        env.g.READ_DATA = lambda: env.load(DATA)
    else:
        env.run(r"""READ_DATA = function()
          FLT.DROP_ITEMS = "\n10\tWool Cloth\t\t90\t1:30,2:12.5,3:50,4\n11\tWool\t\t1\t2:0.05\n12\tMurloc Fin\tq\t1\t2:50\n"
          FLT.DROP_NPCS = "\n1\tGnoll\t10\t11\t0\t40\t1436\t50.5\t40\t\t\n2\tOld Gnoll\t12\t12\t4\t40\t0\t\t\ts\t\n"
            .. "3\tGuard\t55\t55\t0\t12\t1429\t1\t2\t\tA\n4\tNew Mob\t20\t21\t0\t40\t1436\t1\t1\t\t\n"
        end""")
    env.run("""LOADS = 0
      C_AddOns = C_AddOns or {}
      C_AddOns.LoadAddOn = function(n) LOADS = LOADS + 1; if DATA_OFF then return nil, "DISABLED" end; READ_DATA(); return true end
      UnitFactionGroup = function() return "Alliance" end""")
    env.load("Ess/ItemSources.lua")
    env.load("Ess/Drops.lua")
    return env


class DropsTest(unittest.TestCase):
    def test_reads_the_list_once_and_searches(self):
        r = make_env().run("""local DR = FLT.Ess.Drops
          local before = LOADS
          DR.Load(); DR.Load()
          local h, n = DR.Search("wool")
          local link = DR.Search("|hitem:12::|h[murloc fin]|h")
          return before, LOADS, FLT.DROP_ITEMS == nil, n, h[1].id, h[2].id, link[1].name, #DR.Search("w"), #DR.Search("zzz"), #DR.Search("10")""")
        self.assertEqual(r, (0, 1, True, 2, 11, 10, "Murloc Fin", 0, 0, 1))   # the exact name first

    def test_turned_off_says_why(self):
        r = make_env().run("DATA_OFF = true; local ok, why = FLT.Ess.Drops.Load(); return ok, why, FLT.Ess.Drops.Loaded()")
        self.assertEqual(r, (False, "DISABLED", False))

    def test_who_best_first_without_friendly_ones(self):
        r = make_env().run("""local DR = FLT.Ess.Drops; DR.Load()
          local w, total, quest = DR.Who(10)
          local _, _, q12 = DR.Who(12)
          return #w, total, quest, q12, w[1].name, w[1].chance, w[1].map, w[1].x, w[2].name, w[2].single, w[2].map, w[3].name, w[3].chance""")
        self.assertEqual(r, (3, 90, False, True, "Gnoll", 30, 1436, 50.5, "Old Gnoll", True, None, "New Mob", None))

    def test_horde_sees_the_alliance_guard(self):
        r = make_env().run("""UnitFactionGroup = function() return "Horde" end
          FLT.Ess.Drops.Load(); local w = FLT.Ess.Drops.Who(10); return #w, w[1].name""")
        self.assertEqual(r, (4, "Guard"))

    def test_own_kills_and_forever_chances(self):
        r = make_env().run("""local DR, MB = FLT.Ess.Drops, FLT.Ess.Mobs; DR.Load()
          MB.DB().npcs[1] = { k = 9, l = 8, items = { [10] = 2 }, name = "Gnoll" }
          MB.DB().npcs[99] = { k = 4, l = 4, items = { [10] = 1, [777] = 1 }, name = "Seen Mob" }
          MB.DB().names[777] = "Odd Thing"
          FLT.DUNGEON_DROP_CHANCE = { Mines = { Boss = { [10] = 60 } } }
          FLT.GetDropChance = function() return 60, 200 end
          local w = DR.Who(10)
          local own = DR.Who(777)
          return #w, w[1].name, w[1].forever, w[1].place, w[2].mine[1], w[2].mine[2], w[4].name, w[4].chance,
            #own, own[1].name, DR.Search("odd")[1].id""")
        self.assertEqual(r, (5, "Boss", True, "Mines", 2, 8, "Seen Mob", None, 1, "Seen Mob", 777))

    def test_boss_has_the_chance_of_the_dungeon_page(self):
        r = make_env().run("""local DR = FLT.Ess.Drops; DR.Load()
          FLT.DUNGEON_DROP_CHANCE = { Mines = { Gnoll = { [10] = 7.9 } } }
          FLT.GetDropChance = function() return 7.9 end           -- (a Classic chance too: this list says 30)
          for _, m in ipairs((DR.Who(10))) do if m.name == "Gnoll" then return m.chance, m.forever, m.place end end""")
        self.assertEqual(r, (7.9, False, "Mines"))

    def test_one_lucky_kill_is_not_the_best_mob(self):
        r = make_env().run("""local DR, MB = FLT.Ess.Drops, FLT.Ess.Mobs; DR.Load()
          MB.DB().npcs[99] = { k = 1, l = 1, items = { [10] = 1 }, name = "Lucky" }
          local w = DR.Who(10); return w[1].name, w[2].name""")
        self.assertEqual(r, ("Gnoll", "Lucky"))

    def test_real_data(self):
        r = make_env(real=True).run("""local DR = FLT.Ess.Drops; DR.Load()
          local cloth, total = DR.Who(2589)
          local eye = DR.Who(17204)
          local bad = 0
          for _, id in ipairs({ 2589, 14047, 7078, 13446, 12811, 1210 }) do
            for _, m in ipairs((DR.Who(id))) do if not m.name or (m.friend or ""):find("A") then bad = bad + 1 end end
          end
          return DR.Search("linen cloth")[1].id, total > 300, #cloth <= 90, cloth[1].chance < 100, eye[1].name, bad""")
        self.assertEqual(r, (2589, True, True, True, "Ragnaros", 0))


class ItemSourcesTest(unittest.TestCase):
    """2026-12-26: items no mob drops are found too, with how to get them (Ess/ItemSources.lua)."""
    DATA = """
      FLT.EachItemName = function(q, fn) for id, n in FLT.ITEM_NAMES:gmatch("(%d+)\\t([^\\n]+)") do if n:lower():find(q, 1, true) then fn(tonumber(id), n) end end end
      FLT.ITEM_NAMES = "\\n500\\tMantle of Tests\\n501\\tLost Hat\\n502\\tWorld Belt\\n"
      FLT.BOE_ITEMS = { 502, 30 }
      FLT.PROFESSION_RECIPES = { Tailoring = { { s = 1, i = 500, n = "Mantle of Tests", req = 290, r = { { 14342, 5, "Mooncloth" } }, ri = 600,
        rn = "Pattern: Mantle of Tests", src = { v = { { 1, "Meilosh", "Felwood", 1448, 65.7, 2.8 }, { 2, "Hordeman", "Durotar", 1411, 1, 1, fac = "H" } } } } } }
      FLT.QUEST_REWARDS = { items = "700,0,6/7,Quest Tunic\\n", quests = {} }
      FLT.QuestInfo = function(q) return ({ [6] = { id = 6, name = "Ours", lvl = 5, side = "A", giver = "Bob", loc = { mapID = 1429, x = 1, y = 2 } },
        [7] = { id = 7, name = "Theirs", side = "H" } })[q] end
      FLT.ARMORY_REPUTATION = { { id = 576, n = "Timbermaw Hold", st = 1, v = { { 11557, "Meilosh", 1448, 65.7, 2.8, "Felwood" } }, i = { { 800, "Rep Ring", "Finger", 3, 1, 7, "gear", { 11557 } } } } }
      FLT.ARMORY_SETS, FLT.DUNGEONS = {}, {}
      FLT.VENDOR_REAGENTS = { [2320] = { 66 } }; FLT.REAGENT_VENDORS = { [66] = { "Tharynn", 1429, 41.8, 67.2, "A" } }
      FLT.REAGENT_SOURCES = { [14342] = { o = "Moon Herb", oz = { { 1448, 10, 20 } } } }
      FLT.Ess.Auction.Put(900, { p = 5, n = "Only In The Auction House", t = NOW or 0 })
      FLT.Ess.Auction.Put(901, { p = 5, t = NOW or 0 })       -- scanned without its name
      C_Item = C_Item or {}; C_Item.GetItemNameByID = function(id) return id == 901 and "Nameless Scan" or nil end
      DR, IS = FLT.Ess.Drops, FLT.Ess.ItemSources; DR.Load()
      function T(id) local o = {}; for _, s in ipairs(IS.Get(id, #(DR.Who(id)))) do
        local r = {}; for _, x in ipairs(s.rows) do r[#r + 1] = x.text .. (x.loc and "@" .. x.loc.mapID or "") .. (x.click and "!" or "") end
        o[#o + 1] = s.title .. "=" .. table.concat(r, "/") end return (table.concat(o, " | "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    """

    def test_finds_what_no_mob_drops(self):
        r = make_env().run(self.DATA + """
          return DR.Search("mantle of tests")[1].id, DR.Search("mooncloth")[1].id, DR.Search("quest tunic")[1].id, DR.Search("rep ring")[1].id,
            DR.Search("only in the auction")[1].id, DR.Search("500")[1].name, DR.Search("900")[1].name, #DR.Search("wool"), IS.Tag(500), DR.Search("nameless")[1].id, #DR.Search("999999")""")
        self.assertEqual(r, (500, 14342, 700, 800, 900, "Mantle of Tests", "Only In The Auction House", 2, "Tailoring", 901, 0))

    def test_how_to_get_it(self):
        r = make_env().run(self.DATA + "return T(500), T(600), T(700), T(800), T(14342), T(2320), T(502), T(501)")
        self.assertEqual(r[0], "Crafted=Tailoring 290!/5 Mooncloth | Learned from: Pattern: Mantle of Tests=Meilosh  Vendor  ·  Felwood@1448")
        self.assertEqual(r[1], "Teaches=Tailoring 290  Mantle of Tests!/Meilosh  Vendor  ·  Felwood@1448")
        self.assertTrue(r[2].startswith("Quest reward=Ours  Level 5  ·  Bob"), r[2])
        self.assertNotIn("Theirs", r[2])
        self.assertIn("Reputation=Timbermaw Hold", r[3])
        self.assertIn("/Meilosh  Felwood@1448", r[3])
        self.assertTrue(r[4].startswith("Gathered=Moon Herb"), r[4])
        self.assertTrue(r[5].startswith("Sold by=Tharynn"), r[5])
        self.assertTrue(r[6].startswith("World drop="), r[6])
        self.assertEqual(r[7], "")


class GeneratorTest(unittest.TestCase):
    def test_chances(self):
        refs = {7: [(100, 0, 1, 1, 1), (101, 0, 1, 1, 1)]}
        out = gen.chances([(1, 25.0, 0, 1, 1), (2, -40.0, 0, 1, 1), (3, 30.0, 1, 1, 1), (4, 0, 1, 1, 1), (5, 0, 1, 1, 1), (7, 10.0, 0, -7, 1)], refs)
        self.assertAlmostEqual(out[1][0], 0.25)
        self.assertEqual(out[2], (0.4, True))
        self.assertAlmostEqual(out[4][0], 0.35)                # the group's rest, shared
        self.assertAlmostEqual(out[100][0], 0.05)              # 10% to roll the table, half of it
        two = gen.chances([(7, 100.0, 0, -7, 2)], refs)
        self.assertAlmostEqual(two[100][0], 0.75)              # two rolls

    def test_rows_with_quotes_and_brackets(self):
        sql = "INSERT INTO `t` VALUES (1,'a (b), it\\'s',2),(3,'',4);\n"
        self.assertEqual(list(gen.rows(sql, "t")), [["1", "a (b), it\\'s", "2"], ["3", "", "4"]])

    def test_pick_leaves_out_who_nobody_can_attack(self):
        friend = {1: "AH", 2: "", 3: "A"}.get
        kept, n = gen.pick([(1, 1.0), (2, 0.1), (3, 0.5)], friend, lambda _n: False)
        self.assertEqual((kept, n), ([(3, 0.5), (2, 0.1)], 2))
        self.assertEqual(gen.pick([(1, 1.0)], friend, lambda _n: False)[0], [(1, 1.0)])


if __name__ == "__main__":
    unittest.main()
