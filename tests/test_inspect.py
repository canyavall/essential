"""The Inspect module (addons/Essential_Inspect): reading an inspected player, stat totals, the saved list, the view."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = r"""
local makeFrame = CreateFrame
CreateFrame = function(kind, name, parent, ...)
  local f = makeFrame(kind, name, parent, ...)
  f._kids = {}
  if parent and parent._kids then table.insert(parent._kids, f) end
  f.Show = function(s) s._hidden = false end
  f.Hide = function(s) s._hidden = true end
  f.SetShown = function(s, on) s._hidden = not on end
  f.IsShown = function(s) return not s._hidden end
  f.IsVisible = function(s) return not s._hidden end
  f.HookScript = function(s, ev, fn) local old = s._scripts and s._scripts[ev]; s:SetScript(ev, function(...) if old then old(...) end fn(...) end) end
  f.GetHeight = function() return 34 end
  f.GetChildren = function(s) return unpack(s._kids) end
  return f
end
NOW = 1797400000
time = function() return NOW end
GetRealmName = function() return "Larriane" end
FLT.Ess = FLT.Ess or {}
FLT.Ess.Ago = function() return "just now" end
FLT.SafeCall = function(_, fn, ...) return fn(...) end
FLT.IsSecret = function(v) return issecretvalue and issecretvalue(v) or false end -- (Core.lua)
FLT.Str = function(v) if type(v) ~= "string" or FLT.IsSecret(v) then return nil end return v end
-- the inspected player: an orc warrior in a 2H, a set of two pieces, an enchanted cloak
UNITS = { target = { name = "Grom", guid = "G-1", lv = 60, class = { "Warrior", "WARRIOR", 1 }, race = "Orc", guild = { "Horde Elite", "Officer" },
  items = { [16] = "item:100:0:0", [15] = "item:200:1888:0", [1] = "item:300:0:0", [5] = "item:301:0:0" } } }
UnitExists = function(u) return UNITS[u] ~= nil end
UnitIsPlayer = function(u) return UNITS[u] ~= nil end
UnitName = function(u) return UNITS[u] and UNITS[u].name or "Me" end
UnitGUID = function(u) return UNITS[u] and UNITS[u].guid end
UnitLevel = function(u) return UNITS[u] and UNITS[u].lv or 30 end
UnitClass = function(u) return unpack(UNITS[u] and UNITS[u].class or { "Hunter", "HUNTER", 3 }) end
UnitRace = function(u) return UNITS[u] and UNITS[u].race end
UnitSex = function() return 2 end
UnitFactionGroup = function() return "Horde" end
GetGuildInfo = function(u) return unpack(UNITS[u] and UNITS[u].guild or {}) end
GetInventoryItemLink = function(u, slot) local t = UNITS[u]; if t then return t.items[slot] end; return MINE[slot] end
GetInventoryItemTexture = function(u, slot) return GetInventoryItemLink(u, slot) and 1 or nil end
MINE = { [15] = "item:200:0:0" }
STATS = { [100] = { ITEM_MOD_STRENGTH_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 10 }, [200] = { ITEM_MOD_STAMINA_SHORT = 5 },
  [300] = { ITEM_MOD_STAMINA_SHORT = 15 }, [301] = { ITEM_MOD_STAMINA_SHORT = 20 } }
ILVL = { [100] = 60, [200] = 50, [300] = 62, [301] = 62 }
C_Item = {
  GetItemStats = function(link) return STATS[tonumber(link:match("item:(%d+)"))] end,
  GetItemInfo = function(link) local id = tonumber(tostring(link):match("item:(%d+)") or link); return "Item " .. id, link, 3, ILVL[id] end,
  GetItemInfoInstant = function(link) local id = tonumber(tostring(link):match("item:(%d+)") or link); return id, "", "", id == 100 and "INVTYPE_2HWEAPON" or "INVTYPE_CLOAK", 134400 end,
}
ITEM_MOD_STAMINA_SHORT = "Stamina"; ITEM_MOD_STRENGTH_SHORT = "Strength"; ITEM_MOD_AGILITY_SHORT = "Agility"
FLT.ENCHANTS = { [1888] = { "+5 All Resistances", { FIRE_RES = 5, ITEM_MOD_AGILITY_SHORT = 3 } } }
FLT.ITEM_SETS = { items = { [300] = 7, [301] = 7 }, bonus = { [7] = { { 2, { ITEM_MOD_STAMINA_SHORT = 8 } }, { 4, { ITEM_MOD_STAMINA_SHORT = 100 } } } } }
FLT.TalentBuildOf = function(cfg, classID)
  return { pts = { 31, 20, 0 }, code = "OFA1:WARRIOR:31/20/0:x", list = { { tree = 1, row = 1, col = 1, name = "Improved Heroic Strike", icon = 1, rank = 3, max = 3 } } }
end
FLT.TalentTreeNames = function() return { "Arms", "Fury", "Protection" } end
IMPORTED = nil
FLT.TalentImport = function(code) IMPORTED = code end
local function btn(parent) local b = CreateFrame("Button", nil, parent); b.SetLabel = function(s, l) s.label = l end; b.SetActive = function(s, on) s.active = on end; return b end
PANELS = {}
FLT.OpenPanel = function(_, k) if PANELS[k] and PANELS[k].frame then PANELS[k].frame:Show() end end
FLT.UI = { GoldButton = function(parent, label) local b = btn(parent); b.label = label; return b end,
  PlaceScrollBar = function() end, WheelStep = function() end, PlacePanel = function() end, FramedPanel = function() end,
  Card = function() return { SetBorder = function() end } end,
  NewLine = function(parent) return FLT.NewFS(parent) end, GOLD = { 1, 0.82, 0.2 },
  CardRow = function() return { SetSelected = function() end } end,
  PageHeader = function(parent) local h = { box = CreateFrame("EditBox", nil, parent) }; function h:Set() end; return h end,
  RegisterPanel = function(spec) PANELS[spec.key] = spec end }
FLT.SkinBlizz = function(f) return f end
FLT.NewFS = function(parent) local fs = parent:CreateFontString(); fs.GetStringWidth = function() return 100 end; return fs end
"""


class InspectTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("Ess/CharStats.lua"); self.env.run("FLT.Ess.CharStats.COLOR_OF = {}; FLT.TextC = FLT.TextC or function(...) return ... end"); self.env.load("UI/GearStats.lua"); self.env.load("../Essential_Inspect/Inspect.lua")
        self.env.load("Ess/Sheet.lua")
        self.env.load("../Essential_Inspect/InspectUI.lua")
        self.env.load("../Essential_Inspect/Doll.lua")

    def test_read_and_saved(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          local r, open = I.Read("target")
          return r.key, r.class, r.guild, r.guildRank, r.talents.pts[1], r.items[15], open, EssInspectDB.players["Grom-Larriane"] == r""")
        self.assertEqual(r, ("Grom-Larriane", "WARRIOR", "Horde Elite", "Officer", 31, "item:200:1888:0", False, True))

    def test_only_kept_when_you_inspect(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          I.OnInspectReady("G-1")                         -- another addon inspected: nothing kept
          local before = next(I.DB().players)
          I._setAsked({ unit = "target", guid = "G-1", t = NOW })
          I.OnInspectReady("G-1")
          return before, (next(I.DB().players))""")
        self.assertEqual(r, (None, "Grom-Larriane"))

    def test_stats_with_enchants_and_set_bonus(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          local s = I.Stats(UNITS.target.items)
          return s.ITEM_MOD_STAMINA_SHORT, s.ITEM_MOD_STRENGTH_SHORT, s.ITEM_MOD_AGILITY_SHORT, s.RESISTANCE2_NAME""")
        self.assertEqual(r, (10 + 5 + 15 + 20 + 8, 20, 3, 5))   # 2 of 4 set pieces: the 2-piece bonus only

    def test_ratings_are_shown_as_percent(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          FLT.GEAR_STAT_KEYS = { ITEM_MOD_HIT_RATING_SHORT = "hit", ITEM_MOD_CRIT_RATING_SHORT = "crit" }
          FLT.GEAR_RATING = { hit = 10, crit = 14 }
          ITEM_MOD_HIT_RATING_SHORT = "Hit"
          STATS[300].ITEM_MOD_HIT_RATING_SHORT = 10; STATS[301].ITEM_MOD_CRIT_RATING_SHORT = 10
          STATS[100].PCT_ITEM_MOD_HIT_RATING_SHORT = 1
          local s = I.Stats(UNITS.target.items, 60)
          FLT.Ess.CharStats = { Rates = function() return { hit = 0.2 } end }     -- (the game's rates at your level)
          local mine = I.Stats(UNITS.target.items, UnitLevel("player"))
          local label, pct = I.StatLabel("PCT_ITEM_MOD_HIT_RATING_SHORT")
          return I.Num(s.PCT_ITEM_MOD_HIT_RATING_SHORT, pct), I.Num(s.PCT_ITEM_MOD_CRIT_RATING_SHORT, true), s.ITEM_MOD_HIT_RATING_SHORT, label,
            I.Num(mine.PCT_ITEM_MOD_HIT_RATING_SHORT, true)""")
        self.assertEqual(r, ("2%", "0.71%", None, "Hit", "3%"))

    def test_stat_rows_compare(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          local rows = I.StatRows(I.Stats(UNITS.target.items), I.Stats(I.MyItems()))
          return rows[1].label, rows[1].them, rows[1].you, rows[2].label""")
        self.assertEqual(r, ("Stamina", 58, 5, "Strength"))

    def test_average_item_level_counts_a_two_hander_twice(self):
        r = self.env.run("return FLT.Ess.Inspect.AverageLevel(UNITS.target.items)")
        self.assertAlmostEqual(r[0], (60 * 2 + 50 + 62 + 62) / 17)

    def test_list_filter_and_prune(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          I.MAX = 2
          local d = I.DB()
          d.players.A = { name = "A", t = 1 }; d.players.B = { name = "B", t = 3, guild = "Night" }; d.players.C = { name = "C", t = 2 }
          I.Prune()
          return d.players.A == nil, #I.List(), I.List("night")[1].name""")
        self.assertEqual(r, (True, 2, "B"))

    def test_view_pages(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          local rec = I.Read("target")
          local v = I.NewView(CreateFrame("Frame"))
          v:SetRecord(rec)
          local out = {}
          for _, page in ipairs({ "gear", "stats", "talents" }) do v.page = page; v:Refresh(); out[#out + 1] = page end
          -- the talent page's button opens the build in Talents
          for _, k in ipairs({ v:GetChildren() }) do if k.label == "Open in Talents" and k:IsShown() then k._scripts.OnClick(k) end end
          return table.concat(out, ","), IMPORTED""")
        self.assertEqual(r, ("gear,stats,talents", "OFA1:WARRIOR:31/20/0:x"))

    def test_dock_next_to_the_inspect_window(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          InspectFrame = CreateFrame("Frame", "InspectFrame")
          I._buildDock()
          InspectFrame._scripts.OnShow(InspectFrame)
          local dock = EssentialInspectDock
          I._setAsked({ unit = "target", guid = "G-1", t = NOW })
          I.OnInspectReady("G-1")
          local shownName = dock.view.rec and dock.view.rec.name
          -- the button hides it, and it stays hidden the next time
          local btn
          for _, k in ipairs({ InspectFrame:GetChildren() }) do if k.label then btn = k end end
          btn._scripts.OnClick(btn)
          InspectFrame._scripts.OnShow(InspectFrame)
          return shownName, dock:IsShown(), EssInspectDB.noDock""")
        self.assertEqual(r, ("Grom", False, True))

    def test_tab_shows_the_armory_and_the_trees(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          FLT.TALENT_EMBED_W, FLT.TALENT_EMBED_H = 816, 512
          FLT.CreateTalentPlannerPanel = function(_, parent, o) OPTS = o
            local p = CreateFrame("Frame", nil, parent); p:Hide(); p.RefreshTalentPlanner = function() end; return p end
          I.Read("target")
          local f = PANELS.essinspect.create(CreateFrame("Frame")); f:Show(); f:Refresh()
          local v = I._view
          local doll = v._pages()
          local worn = 0
          for _, s in ipairs(doll._slots) do if s.link then worn = worn + 1 end end
          v.page = "talents"; v:Refresh()
          local _, trees = v._pages()
          return worn, doll:IsShown(), trees:IsShown(), OPTS.embed.class(), OPTS.embed.build()""")
        self.assertEqual(r[:5], (4, False, True, 1, "OFA1:WARRIOR:31/20/0:x"))

    def test_armory_panel_like_the_gear_planner(self):
        """2026-12-31: icons in two columns with the weapons and enchant fields - each item once (no list beside it), the item level
        in a box above the numbers."""
        r = self.env.run("""local I = FLT.Ess.Inspect
          I.Read("target")
          local f = PANELS.essinspect.create(CreateFrame("Frame")); f:Show(); f:Refresh()
          local doll = I._view._pages()
          local worn, enchanted = 0, 0
          for _, b in ipairs(doll._slots) do
            if b.link then worn = worn + 1 end
            if b.ench:IsShown() and b.ench.text then enchanted = enchanted + 1 end
          end
          local back = doll._slots[4]
          return #doll._slots, worn, enchanted, back.slot, back.ench.text, doll._level:GetText()""")
        self.assertEqual(r[:5], (19, 4, 1, 15, "+5 All Resistances"))
        self.assertRegex(r[5], r"^\d+\.\d$")

    def test_stats_in_the_armory_box_with_a_hover(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          FLT.TALENT_EMBED_W, FLT.TALENT_EMBED_H = 816, 512
          FLT.CreateTalentPlannerPanel = function(_, parent) local p = CreateFrame("Frame", nil, parent); p:Hide(); return p end
          I.Read("target")
          local f = PANELS.essinspect.create(CreateFrame("Frame")); f:Show(); f:Refresh()
          local box = I._view._pages()._stats
          GameTooltip._lines = {}
          box.Tip({ key = "stat3" })
          return box:IsShown(), box.who, GameTooltip._lines[1], #GameTooltip._lines > 1""")
        self.assertEqual(tuple(r), (True, "Grom", "Stamina", True))

    def test_tab_lists_and_forgets(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          I.Read("target")
          local f = PANELS.essinspect.create(CreateFrame("Frame")); PANELS.essinspect.frame = f
          f:Show(); f:Refresh()
          local n = #I.List()
          I.Forget("Grom-Larriane"); f:Refresh()
          return n, #I.List()""")
        self.assertEqual(r, (1, 0))

    def test_find_does_not_take_a_namesake(self):
        """2026-12-24: characters share first names on Forever."""
        r = self.env.run("""local I = FLT.Ess.Inspect
          I.Read("target")
          local other, byName, own = I.Find("G-9", "Grom"), I.Find(nil, "grom"), I.Find("G-1", "Grom")
          local name, mine = byName and byName.guid, own and own.guid
          I.List()[1].guid = nil                               -- an entry without a GUID: the name is all there is
          return other, name, mine, I.Find("G-9", "Grom") ~= nil""")
        self.assertEqual(r, (None, "G-1", "G-1", True))

    def test_answer_to_another_addon_does_not_end_ours(self):
        r = self.env.run("""local I = FLT.Ess.Inspect
          UNITS.party1 = { name = "Bob", guid = "G-2", lv = 60, class = { "Mage", "MAGE", 8 }, race = "Troll", items = {} }
          I._setAsked({ unit = "target", guid = "G-1", t = NOW })
          I.OnInspectReady("G-2"); I.OnInspectReady("G-1")
          return I.Find("G-1") ~= nil, I.Find("G-2") ~= nil""")
        self.assertEqual(r, (True, False))

    def test_late_talents_only_while_the_game_is_still_on_him(self):
        """The game keeps one inspected player's talents: once someone else is asked about, the late read stops."""
        self.env.run("""
          TIMERS, BUILD = {}, nil
          C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end }
          FLT.TalentBuildOf = function() return BUILD end
          NotifyInspect = function() end""")
        self.env.load("Inspect.lua")
        r = self.env.run("""local I = FLT.Ess.Inspect
          UNITS.party1 = { name = "Bob", guid = "G-2", lv = 60, class = { "Mage", "MAGE", 8 }, race = "Troll", items = {} }
          local function late(unit)
            TIMERS, BUILD = {}, nil
            NotifyInspect("target"); I._setAsked({ unit = "target", guid = "G-1", t = NOW }); I.OnInspectReady("G-1")
            NotifyInspect(unit)
            BUILD = { pts = { 1, 2, 3 }, list = {}, code = "late" }
            TIMERS[1]()
            local tb = I.Find("G-1").talents
            I.Forget(I.Find("G-1").key)
            return tb and tb.code
          end
          return late("target"), late("party1")""")
        self.assertEqual(r, ("late", None))


class TalentStatsPreview(unittest.TestCase):
    """2027-01-01, user: "stats in guild dont count talents, it should count them ... as hit or crit"."""
    def game(self, sv=""):
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools", "preview"))
        import preview as P
        return P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }\n' + sv, (1920, 1080))

    def test_talents_add_to_the_numbers(self):
        r = self.game().lua.execute("""
          local GS, TC = Essential.GearStats, Essential.TalentCode
          local function base() return { mhit = 2, rhit = 2, mcrit = 5, rcrit = 5, shit = 1, scrit = 3, stat4 = 100, mana = 1500, ap = 200, mdps = 50, rdps = 0 } end
          local war = TC.Encode(1, { cruelty = 5, ["furious precision"] = 3 })
          local w, wf = GS.AddTalents(base(), "WARRIOR", 60, GS.TalentRanks(war))
          local m = GS.AddTalents(base(), "MAGE", 60, GS.TalentRanks(TC.Encode(8, { precision = 3, ["arcane mind"] = 5 })))
          local n = GS.AddTalents(base(), "WARRIOR", 60, GS.TalentRanks(nil))
          return w.mhit, w.mcrit, wf.mhit[1][1], m.shit, m.stat4, m.mana, n.mhit, n.mcrit""")
        self.assertEqual(tuple(r), (5, 10, "Furious Precision", 4, 115, 1725, 2, 5))

    def test_guild_sheet_counts_them_and_names_them_in_the_tooltip(self):
        sv = InspectFitsPreview.SV.replace('class = "WARRIOR", classID = 1,', 'class = "WARRIOR", classID = 1, talents = { pts = { 0, 8, 0 }, list = {}, code = "%s" },')
        g = self.game()
        code = g.lua.execute('return Essential.TalentCode.Encode(1, { cruelty = 5, ["furious precision"] = 3 })')
        g = self.game(sv % code)
        r = g.lua.execute("""Essential:OpenPanel("essinspect")
          local box = Essential.Ess.Inspect._view._pages()._stats
          local lines = {}
          local add = GameTooltip.AddDoubleLine
          GameTooltip.AddDoubleLine = function(self, a, b, ...) lines[#lines + 1] = tostring(a) .. " " .. tostring(b); return add(self, a, b, ...) end
          box.Tip({ key = "mhit" })
          GameTooltip.AddDoubleLine = add
          return box.them and box.them.mhit, table.concat(lines, "|")""")
        self.assertGreaterEqual(r[0], 3)
        self.assertIn("Talent: Furious Precision +3", r[1])


class InspectFitsPreview(unittest.TestCase):
    """2026-12-31 (coordinator): the armory view fits the page without scrolling, at 1920x1080 and 1365x768, in every look."""
    SV = """EssInspectDB = { players = { ["Grom-Larriane"] = { name = "Grom", realm = "Larriane", key = "Grom-Larriane", lv = 60,
      class = "WARRIOR", classID = 1, race = "Orc", raceFile = "Orc", sex = 2, t = 1,
      items = { [1] = "item:12640:0", [3] = "item:12927:0", [5] = "item:11726:1891", [7] = "item:15062:0", [10] = "item:13957:0",
        [8] = "item:12555:0", [16] = "item:12784:1900", [11] = "item:13098:0", [15] = "item:13340:0", [6] = "item:13142:0",
        [9] = "item:13400:0", [2] = "item:13091:0", [12] = "item:13166:0", [13] = "item:13965:0", [14] = "item:11815:0",
        [17] = "item:12651:0", [18] = "item:12653:0" } } } }"""

    def test_no_scrolling(self):
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools", "preview"))
        import preview as P
        for size in ((1920, 1080), (1365, 768)):
            for look in ("ember", "grove", "onyx", "classic"):
                g = P.Game([], None, 'OneForAllDB = { window = { look = "%s" } }\n%s' % (look, self.SV), size)
                r = g.lua.execute("""Essential:OpenPanel("essinspect")
                  local doll = Essential.Ess.Inspect._view._pages()
                  local sf = doll:GetChildren()
                  local child = sf:GetScrollChild()
                  local low = 0
                  local floor = sf:GetBottom() * sf:GetEffectiveScale() -- (the icons sit in the scaled panel: compare on the screen)
                  for _, r in ipairs(doll._slots) do low = math.max(low, floor - r:GetBottom() * r:GetEffectiveScale()) end
                  -- his name only in the sheet's head above, not again in the view
                  local twice = 0
                  local function scan(fr)
                    for _, rg in ipairs({ fr:GetRegions() }) do
                      if rg.GetText and rg:IsShown() and tostring(rg:GetText() or ""):find("Grom") then twice = twice + 1 end
                    end
                    for _, c in ipairs({ fr:GetChildren() }) do scan(c) end
                  end
                  scan(doll)
                  return child:GetHeight(), sf:GetHeight(), low, doll._stats:IsShown(), twice""")
                self.assertLessEqual(r[0], r[1] + 0.5, (size, look, r))
                self.assertLessEqual(r[2], 0.5, (size, look, r))  # no icon below the visible page
                self.assertTrue(r[3], (size, look))
                self.assertEqual(r[4], 0, (size, look))


if __name__ == "__main__":
    unittest.main()
