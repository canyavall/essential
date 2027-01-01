"""2026-12-24: languages and page-only data are LoadOnDemand addons of their own (addons/Essential/DataAddons.lua, Locales/Locale.lua)."""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools"))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools", "preview"))
import bench  # noqa: E402
import preview as P  # noqa: E402
from wowenv import Env  # noqa: E402

LANGS = ["deDE", "esES", "frFR", "ptBR"]


def toc(addon):
    with open(os.path.join(bench.ADDONS, addon, addon + ".toc"), encoding="utf-8") as fh:
        return fh.read()


class Core:
    """The core's first files with the game's LoadAddOn; at_login plays Essential's ADDON_LOADED."""
    def __init__(self, client="enUS", language=None, missing=False, off=()):
        self.env = Env()
        self.env.lua.execute(f'GetLocale = function() return "{client}" end')
        loader = self.env.lua.eval("function(s, c, a, ns) assert(loadstring(s, c))(a, ns) end")
        self.files = []

        def run(addon, rel, text):
            self.files.append(rel)
            loader(text, "@" + addon + "/" + rel, addon, self.env.lua.table())
        self.loaded, load = bench.allow_on_demand(self.env.lua, run)
        off = set(off)

        def lua_load(name, *_):
            if missing:
                return None, "MISSING"
            if name in off:
                return None, "DISABLED"
            return load(name)
        self.env.g.C_AddOns.LoadAddOn = lua_load
        self.env.g.C_AddOns.EnableAddOn = lambda n, *_: off.discard(n)
        for f in ("DataAddons.lua", "Locales/Locale.lua"):
            self.env.load(f)
        self.env.g.OneForAllDB = self.env.lua.table(language=language)
        self.env.run("""for _, f in ipairs(CREATED) do
          if f._events and f._events.ADDON_LOADED then f._scripts.OnEvent(f, "ADDON_LOADED", "Essential") end end""")


class DataAddonsTest(unittest.TestCase):
    def test_tocs(self):
        """No module, on by default, loadable while Essential itself is still loading (no dependency on it)."""
        with open(os.path.join(bench.ADDONS, "Essential", "Ess", "ModuleManager.lua"), encoding="utf-8") as fh:
            modules = fh.read()
        ours = [a for a in bench.on_demand() if a != "Essential_DropData"]
        self.assertEqual(ours, ["Essential_Data_Bosses", "Essential_Data_Items", "Essential_Data_Pets"] + ["Essential_Lang_" + x for x in LANGS])
        for a in ours:
            t = toc(a)
            self.assertNotIn(a, modules)
            self.assertNotRegex(t, r"(?m)^## (Dependencies|RequiredDeps|DefaultState|SavedVariables)")
            self.assertIn("## Interface: " + re.search(r"## Interface: (\S+)", toc("Essential")).group(1), t)
            listed = [ln.replace("\\", "/") for ln in t.splitlines() if ln and not ln.startswith("#")]
            there = [os.path.relpath(os.path.join(r, f), os.path.join(bench.ADDONS, a)).replace("\\", "/")
                     for r, _, fs in os.walk(os.path.join(bench.ADDONS, a)) for f in fs if f.endswith(".lua")]
            self.assertEqual(sorted(listed), sorted(there), a)

    def test_names_match_the_files(self):
        env = Env()
        env.load("DataAddons.lua")
        for addon, names in env.flt.ON_DEMAND.items():
            has = set()
            for _, text in bench.addon_sources(addon):
                has |= set(re.findall(r"(?m)^FLT\.([A-Z_]+) =", text))
            self.assertEqual(has, set(names.values()), addon)

    def test_read_once_when_asked(self):
        c = Core()
        self.assertEqual(c.loaded, [])
        self.assertIsNone(c.env.run("return FLT.NOTHING_LIKE_THIS"))
        self.assertGreater(c.env.run("return #FLT.PET_FAMILIES"), 10)
        self.assertEqual(c.loaded, ["Essential_Data_Pets"])
        self.assertGreater(c.env.run("return #FLT.BOE_ITEMS + #FLT.ARMORY_SETS"), 1000)
        self.assertEqual(c.loaded, ["Essential_Data_Pets", "Essential_Data_Items"])

    def test_turned_off_by_hand_and_missing(self):
        c = Core(off=["Essential_Data_Pets", "Essential_Lang_frFR"], language="frFR")
        self.assertGreater(c.env.run("return #FLT.PET_RARES"), 0)
        self.assertNotEqual(c.env.run('return FLT.L["Language"]'), "Language")
        c = Core(missing=True, language="frFR", client="frFR")
        self.assertEqual(c.env.run('return FLT.PET_RARES, FLT.L["Language"], FLT.Name("Wolf"), FLT.EnglishOf("Loup")'),
                         (None, "Language", "Wolf", "Loup"))

    def test_languages(self):
        for lang in LANGS:
            c = Core(client=lang, language=lang)
            self.assertEqual(c.loaded, ["Essential_Lang_" + lang])
            r = c.env.run("""local n = next(FLT.LOCALES)
              return FLT.L["Language"] ~= "Language", FLT.Name("Zulian Tiger") ~= "Zulian Tiger", n, rawget(FLT, "NAME_LOCALES"),
                FLT.EnglishOf(FLT.L["Language"])""")
            self.assertEqual(r, (True, True, None, None, "Language"), lang)

    def test_english(self):
        c = Core()
        self.assertEqual((c.loaded, c.env.run('return FLT.L["Language"], FLT.EnglishOf("x")')), ([], ("Language", "x")))
        c = Core(client="deDE")                      # English texts on a German client: its words only when one is asked
        self.assertEqual((c.loaded, c.env.run('return FLT.L["Language"], FLT.Name("Zulian Tiger")')), ([], ("Language", "Zulian Tiger")))
        self.assertEqual(c.env.run('return FLT.EnglishOf("Sprache"), FLT.L["Language"]'), ("Language", "Language"))
        self.assertEqual(c.loaded, ["Essential_Lang_deDE"])
        c = Core(client="esMX", language="esES")
        self.assertEqual(c.loaded, ["Essential_Lang_esES"])

    def test_nothing_is_read_at_an_english_login(self):
        r = bench.measure()
        self.assertEqual(r["read_at_login"], [])


class InGameTest(unittest.TestCase):
    """The whole addon in the offline preview, a few seconds after a login."""
    @classmethod
    def setUpClass(cls):
        cls.game = P.Game([], None, None, (1920, 1080))
        cls.lua = cls.game.lua

    def test_first_tooltip_finds_its_indexes_ready(self):
        self.lua.execute("SetCombat = nil; TIP_OLD = InCombatLockdown; InCombatLockdown = function() return true end")
        self.lua.execute("Essential.QoL._warming, Essential.QoL._questItemIdx = nil, nil; Essential.QoL.WarmTips()")
        for _ in range(100):
            self.game.pv.Tick(0.1)
        self.assertIsNone(self.lua.execute("return Essential.QoL._questItemIdx"))     # not in combat
        self.lua.execute("InCombatLockdown = TIP_OLD")
        for _ in range(150):
            self.game.pv.Tick(0.1)
        r = self.lua.execute("""local Q = Essential.QoL
          local warm = Q._questItemIdx and Q._questItemIdx.done
          local function flat(t) local o = {}; for id, l in pairs(t) do o[#o + 1] = id .. "=" .. table.concat(l, ",") end table.sort(o); return table.concat(o, " ") end
          local parts = flat(Q.QuestItemIndex())
          Q._questItemIdx = nil
          return warm, parts == flat(Q.QuestItemIndex()), #parts > 1000""")
        self.assertEqual(r, (True, True, True))

    def test_pet_teachers_are_in_the_ranks(self):
        r = self.lua.execute("""local n = 0
          for _, a in ipairs(Essential.PET_ABILITIES) do
            for _, k in ipairs(a.ranks or {}) do
              local more = (Essential.PET_TEACHERS_EXTRA[a.name] or {})[k.rank]
              for i, b in ipairs(more or {}) do
                n = n + 1
                if k.learnFrom[#k.learnFrom - #more + i] ~= b then return "missing" end
              end
            end
          end
          return n > 100""")
        self.assertTrue(r)
        self.assertNotEqual(r, "missing")

    def test_cheap_upgrades_make_only_the_bonuses_in_the_price(self):
        r = self.lua.execute("""
          local C, AS, id = Essential.GearPlanner_cheap, Essential.AHScan, Essential.BOE_RANDOM[1]
          local key = (GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName()) .. "-" .. UnitFactionGroup("player")
          local old = OneForAllDB.ahScan
          OneForAllDB.ahScan = { [key] = { t = time(), fixed = {}, var = {
            ["item:" .. id .. "::::::5:::::0:0"] = 100, ["item:" .. id .. "::::::6:::::0:0"] = 900, ["item:" .. id .. "::::::7:::::0:0"] = 200 } } }
          AS.Convert(); AS.gen = AS.gen + 1
          local rand, out = {}, {}
          for _, e in ipairs(C.index()) do if e.rand then rand[#rand + 1] = e end end
          if not rand[1] then return "no entry" end
          C.bonuses(out, rand[1], 500)
          table.sort(out, function(a, b) return a.price < b.price end)
          OneForAllDB.ahScan = old; AS.gen = AS.gen + 1
          return #rand, #out, out[1].link == "item:" .. id .. "::::::5:::::0:0", out[2].price, out[1].id == id, out[1].rand, out[1].src ~= nil
        """)
        self.assertEqual(r, (1, 2, True, 200, True, None, True))


if __name__ == "__main__":
    unittest.main()
