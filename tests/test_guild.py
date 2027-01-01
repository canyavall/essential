"""The Guild module (addons/Essential_Guild): roster, shared recipes, inspected gear, quiet inspects, the tab."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_inspect import GAME as INSPECT_GAME  # noqa: E402

GAME = INSPECT_GAME + r"""
OneForAllDB = OneForAllDB or {}
IsInGuild = function() return true end
GetGuildInfo = function(u) if u == "player" then return "Night Watch", "Member" end return unpack(UNITS[u] and UNITS[u].guild or {}) end
-- name, rank, rankIndex, level, class, zone, note, officer note, online, status, classFile, ..., guid (17th)
ROSTER = {
  { "Grom-Larriane", "Officer", 1, 60, "Warrior", "Orgrimmar", "main tank", "", true, 0, "WARRIOR", 0, 0, false, false, 0, "G-1" },
  { "Sylv-Larriane", "Member", 3, 42, "Mage", "", "", "alt of Grom", false, 0, "MAGE", 0, 0, false, false, 0, "G-2" },
  { "Ann-Larriane", "Member", 3, 55, "Priest", "", "", "", false, 0, "PRIEST", 0, 0, false, false, 0, "G-3" },
}
GetNumGuildMembers = function() return #ROSTER end
GetGuildRosterInfo = function(i) return unpack(ROSTER[i]) end
GetGuildRosterLastOnline = function(i) if i == 2 then return 0, 0, 3, 0 elseif i == 3 then return 0, 0, 0, 5 end end
Ambiguate = function(n) return (n:gsub("%-.*$", "")) end
FLT.PROFESSION_RECIPES = { Tailoring = {
  { s = 1, i = 11, n = "Mooncloth Robe", q = 3, cat = "Robes" }, { s = 2, i = 12, n = "Linen Bag", q = 1, cat = "Bags" } } }
FLT.PROFESSION_ICONS = { Tailoring = "tailor-icon" }
OneForAllDB.guildRecipes = { ["Night Watch"] = { Sylv = { t = NOW, Tailoring = { [1] = true, [2] = true, [99] = true } } } }
UnitIsUnit = function(a, b) return a == b end
UnitIsInMyGuild = function(u) return UNITS[u] ~= nil and UNITS[u].guild ~= nil end
CanInspect = function() return true end
INSPECTED = {}
NotifyInspect = function(u) INSPECTED[#INSPECTED + 1] = u end
InCombatLockdown = function() return false end
GetTime = function() return CLOCK or 100 end
MSGS = {}
FLT.Msg = function(t) MSGS[#MSGS + 1] = t end
FLT.SetTex = function(t, x) t.tex = x end
"""


class GuildTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("Ess/CharStats.lua"); self.env.run("FLT.Ess.CharStats.COLOR_OF = {}; FLT.TextC = FLT.TextC or function(...) return ... end"); self.env.load("UI/GearStats.lua"); self.env.load("../Essential_Inspect/Inspect.lua")
        self.env.load("../Essential_Inspect/InspectUI.lua")
        self.env.load("../Essential_Inspect/Doll.lua")
        self.env.load("Ess/Sheet.lua")
        self.env.load("../Essential_Guild/Guild.lua")
        self.env.load("../Essential_Guild/GuildUI.lua")
        self.env.load("../Essential_Guild/GuildStats.lua")

    def test_roster_order_and_online_only(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          local all = G.List("", false, "online")
          local lv = G.List("", false, "level")
          return #all, all[1].short, all[2].short, all[3].short, all[3].seen, lv[2].short, #G.List("", true), all[1].note, all[3].onote""")
        # online first, then the most recently seen (Ann 5 hours ago before Sylv 3 days ago)
        self.assertEqual(r, (3, "Grom", "Ann", "Sylv", 3 * 86400, "Ann", 1, "main tank", "alt of Grom"))

    def test_shared_professions_and_recipes(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          local sylv = G.List("sylv")[1]
          local p = G.Professions(sylv)
          local rec = G.Recipes(sylv, "Tailoring")
          return #p, p[1].prof, p[1].n, #rec, rec[1].n, rec[2].n, #G.Professions(G.List("grom")[1])""")
        self.assertEqual(r, (1, "Tailoring", 3, 2, "Linen Bag", "Mooncloth Robe", 0))

    def test_professions_from_the_games_list(self):
        """2026-12-26, user: the Guild page said "no info" for members the Professions page listed."""
        r = self.env.run("""
          FLT.GuildProfessionsOf = function(n) return ({ Grom = { Alchemy = { skill = 210, line = 171 } }, Sylv = { Tailoring = { skill = 150, line = 197 } } })[n] end
          FLT.ScanGuildRecipes = function(p) SCANNED = p; return true end
          FLT.RequestGuildCrafters = function() ASKED = true end
        """ + self.TAB + """
          local g, s = G.Professions(G.List("grom")[1]), G.Professions(G.List("sylv")[1])
          local found = G.List("alchemy")[1].short
          f:GetScript("OnShow")(f)
          f.Select("Grom-Larriane"); d.page = "profs"; d:Refresh()
          return #g, g[1].prof, g[1].n, g[1].skill, #s, s[1].n, s[1].skill, found, ASKED, SCANNED""")
        self.assertEqual(r, (1, "Alchemy", 0, 210, 1, 3, 150, "Grom", True, "Alchemy"))

    def test_new_recipes_draw_only_the_member(self):
        r = self.env.run("""FLT.OnGuildRecipes = function(fn) NEWS = fn end""")
        self.env.load("../Essential_Guild/Guild.lua")
        self.env.load("../Essential_Guild/GuildUI.lua")
        self.env.load("../Essential_Guild/GuildStats.lua")
        r = self.env.run(self.TAB + """
          local lists, details, list, draw = 0, 0, G.List, d.Refresh
          G.List = function(...) lists = lists + 1; return list(...) end
          d.Refresh = function(...) details = details + 1; return draw(...) end
          C_Timer.After = function(_, fn) fn() end
          NEWS(true); local a, b = lists, details
          NEWS(false)
          return a, b, lists > 0""")
        self.assertEqual(r, (0, 1, True))

    def test_the_best_matching_recipe_is_named(self):
        r = self.env.run("""local t = FLT.PROFESSION_RECIPES.Tailoring
          t[1].req, t[1].n, t[2].req, t[2].n = 40, "Quilted Bag", 290, "Quilted Robe"
          local G = FLT.Ess.Guild
          return G.List("quilted")[1].hit.n, G.List("quilted bag")[1].hit.n, #G.List("zzz")""")
        self.assertEqual(r, ("Quilted Robe", "Quilted Bag", 0))

    def test_search_by_recipe_class_and_note(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          local hit = G.List("moonclo")
          return #hit, hit[1].short, hit[1].hit.n, #G.List("tailoring"), G.List("priest")[1].short, G.List("main tank")[1].short""")
        self.assertEqual(r, (1, "Sylv", "Mooncloth Robe", 1, "Ann", "Grom"))

    def test_quiet_inspect_of_guild_members(self):
        r = self.env.run("""local G, I = FLT.Ess.Guild, FLT.Ess.Inspect
          local first = G.Consider("target")                  -- Grom: a guild member near you
          I.OnInspectReady("G-1")                             -- kept: Essential asked
          local kept = G.Inspected(G.List("grom")[1])
          G._reset()
          local again = G.Consider("target")                  -- inspected a moment ago: not again
          G._reset(); NOW = NOW + G.AGAIN + 1
          CLOCK = 101
          local later = G.Consider("target")
          CLOCK = 102
          local tooSoon = (function() NOW = NOW + G.AGAIN + 1; return G.Consider("target") end)() -- within G.GAP
          return first, kept and kept.name, again, later, tooSoon, #INSPECTED""")
        self.assertEqual(r, (True, "Grom", False, True, False, 2))

    def test_a_namesake_is_not_the_member(self):
        """2026-12-24: a player outside the guild with the member's first name: his gear was shown, the member never inspected."""
        r = self.env.run("""local G, I = FLT.Ess.Guild, FLT.Ess.Inspect
          I.Read("target")                                     -- Grom, G-1
          UNITS.mouseover = { name = "Grom", guid = "G-9", lv = 20, class = { "Mage", "MAGE", 8 }, guild = { "Night Watch" }, items = {} }
          return G.Record({ guid = "G-9", short = "Grom", name = "Grom", class = "MAGE" }), G.Consider("mouseover")""")
        self.assertEqual(r, (None, True))

    def test_sweep_reads_the_group_and_nameplates_in_turn(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          UNITS.party1, UNITS.target = UNITS.target, nil
          UNITS.nameplate3 = { name = "Sylv", guid = "G-2", lv = 42, class = { "Mage", "MAGE", 8 }, guild = { "Night Watch" }, items = {} }
          CLOCK = 100; local a = G.Sweep()
          CLOCK = 101; local gap = G.Sweep()                   -- one at a time
          CLOCK = 105; local b = G.Sweep()                     -- party1 did not answer: the next one, not him again
          CLOCK = 110; local none = G.Sweep()
          CLOCK = 100 + G.RETRY; local again = G.Sweep()
          InCombatLockdown = function() return true end
          CLOCK = 500; local combat = G.Sweep()
          return a, gap, b, none, again, combat, table.concat(INSPECTED, ",")""")
        self.assertEqual(r, (True, False, True, False, True, False, "party1,nameplate3,party1"))

    def test_strangers_are_not_inspected(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          UNITS.target.guild = nil
          return G.Consider("target"), #INSPECTED""")
        self.assertEqual(r, (False, 0))

    def test_tab_and_detail(self):
        r = self.env.run("""local G, I = FLT.Ess.Guild
          FLT.Ess.Inspect.Read("target")
          local f = PANELS.essguild.create(CreateFrame("Frame")); PANELS.essguild.frame = f
          f:Show(); f:Refresh()
          local d = G._detail
          local first = d.m and d.m.short
          d.page = "armory"; d:Refresh()
          local gear = d.m and FLT.Ess.Inspect.Find("G-1") ~= nil
          f.Select("Sylv-Larriane"); d.page = "profs"; d:Refresh()
          return first, gear, d.m.short""")
        self.assertEqual(r, ("Grom", True, "Sylv"))

    TAB = """local G = FLT.Ess.Guild
          local f = PANELS.essguild.create(CreateFrame("Frame")); PANELS.essguild.frame = f; f:Show(); f:Refresh()
          local d = G._detail
        """

    def test_armory_shows_the_gear_and_its_stats(self):
        r = self.env.run("FLT.Ess.Inspect.Read('target')" + self.TAB + """
          local doll = d._pages()
          local worn, want = 0, 0
          for _, s in ipairs(doll._slots) do if s.link then worn = worn + 1 end end
          for _ in pairs(FLT.Ess.Inspect.Find("G-1").items) do want = want + 1 end
          return d.page, worn > 0 and worn == want, #doll._slots, doll._stats:IsShown()""")
        self.assertEqual(r, ("armory", True, 19, True))

    def test_talents_show_the_three_trees(self):
        r = self.env.run("""
          FLT.TALENT_EMBED_W, FLT.TALENT_EMBED_H = 816, 512
          DRAWN = 0
          FLT.CreateTalentPlannerPanel = function(_, parent, o)
            local p = CreateFrame("Frame", nil, parent); p:Hide(); OPTS = o
            p.RefreshTalentPlanner = function() DRAWN = DRAWN + 1 end
            return p
          end
          FLT.Ess.Inspect.Read('target')
          local rec = FLT.Ess.Inspect.Find("G-1"); rec.classID = 1; rec.talents = { code = "OFA1:A", pts = { 31, 20, 0 }, list = {} }
        """ + self.TAB + """
          d.page = "talents"; d:Refresh()
          local id, code = OPTS.embed.class(), OPTS.embed.build()
          d:Refresh(); local again = DRAWN                    -- the same build is not drawn twice
          rec.talents.code = "OFA1:B"; d:Refresh()
          return id, code, OPTS.character, again, DRAWN, OPTS.embed.build()""")
        self.assertEqual(r[:5], (1, "OFA1:A", True, 0, 1))
        self.assertEqual(r[5], "OFA1:B")

    def test_reputation_only_for_your_own_characters(self):
        r = self.env.run("""OneForAllDB.chars = { ["G-2"] = { name = "Sylv", lv = 42, gear = { [1] = "item:100:0" }, pts = { 1, 2, 3 }, seen = NOW,
            rep = { { n = "Orgrimmar", id = 76, st = 6, v = 3000, m = 12000, h = "Horde" } } } }
        """ + self.TAB + """
          f.Select("Sylv-Larriane"); d.page = "rep"; d:Refresh()
          local own, page = G.Record(d.m).own, d.page
          f.Select("Ann-Larriane")                            -- not yours: back to the armory
          return own, page, d.page, G.Record(d.m)""")
        self.assertEqual(r, (True, "rep", "armory", None))

    def test_hidden_players_near_you_do_not_stop_the_page(self):
        """2026-12-27, user: "if I select my char then I can not select any other": in combat and instances names and IDs are secret."""
        r = self.env.run("""FLT.Ess.Inspect.Read("target")""" + self.TAB + """
          local secret = setmetatable({}, { __index = function() error("secret") end })
          issecretvalue = function(v) return rawequal(v, secret) end
          UNITS.nameplate1 = { name = secret, guid = secret, lv = 60, guild = { "Night Watch" }, items = {} }
          UNITS.mouseover = UNITS.nameplate1
          f.Select("Sylv-Larriane"); d.page = "profs"; d:Refresh()
          UNITS.target = nil
          f.Select("Grom-Larriane"); d.page = "armory"; d:Refresh()
          return d.m.short, d._pages().rec.name, G.UnitOf(d.m), G.Consider("mouseover"), #INSPECTED""")
        self.assertEqual(r, ("Grom", "Grom", None, False, 0))

    def test_open_on_a_member(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          local f = PANELS.essguild.create(CreateFrame("Frame")); PANELS.essguild.frame = f
          G.Open("ann")
          return G._detail.m.short""")
        self.assertEqual(r, "Ann")


class GuildWithoutInspectTest(unittest.TestCase):
    def test_works_without_the_inspect_module(self):
        env = Env()
        env.run(GAME)
        env.load("Ess/Sheet.lua")
        env.load("../Essential_Guild/Guild.lua")
        env.load("../Essential_Guild/GuildUI.lua")
        env.load("../Essential_Guild/GuildStats.lua")
        r = env.run("""local G = FLT.Ess.Guild
          local f = PANELS.essguild.create(CreateFrame("Frame")); f:Show(); f:Refresh()
          G._detail.page = "armory"; G._detail:Refresh()
          return G.Consider("target"), G.Inspected(G.List("grom")[1]), G._detail.m.short""")
        self.assertEqual(r, (False, None, "Grom"))


if __name__ == "__main__":
    unittest.main()
