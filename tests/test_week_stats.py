"""The Calendar tab (Ess/Week.lua, CalendarUI.lua), the Statistics tab (Ess/CharStats.lua, StatsUI.lua) and the boss guides."""
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402

SETUP = r"""
  W, S = Essential.Ess.Week, Essential.Ess.CharStats
  MINE = Essential.CharKey()
  OneForAllDB.chars = OneForAllDB.chars or {}
  OneForAllDB.chars[MINE] = OneForAllDB.chars[MINE] or { name = "Tester", class = "MAGE" }
  ME = OneForAllDB.chars[MINE]; ME.lv = 60; ME.week = nil
  LOG, DONE, LOCKS = {}, {}, {}
  Essential.EachLogQuest = function(fn) for _, q in ipairs(LOG) do if fn(q[1], "", q[2]) then return end end end
  C_QuestLog.IsQuestFlaggedCompleted = function(id) return DONE[id] or false end
  C_QuestLog.GetQuestObjectives = function() return { { finished = true }, { finished = false }, { finished = false } } end
  C_DateAndTime.GetSecondsUntilWeeklyReset = function() return 200000 end
  GetNumSavedInstances = function() return #LOCKS end
  GetSavedInstanceInfo = function(i) return unpack(LOCKS[i]) end
  GetSavedInstanceEncounterInfo = function(_, j) return "Boss " .. j, 0, j <= 2 end
"""


class Tabs(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = P.Game([], None, None, (1920, 1080))

    def run_lua(self, body):
        return self.g.lua.execute(body)

    def setUp(self):
        self.run_lua(SETUP)

    def test_weekly_quest(self):
        r = self.run_lua("""
          local function q() W.Save(); local o = W.Of(MINE, ME); return o.quest, o.have, o.need end
          local a = q()
          LOG = { { 96075, false } }; local b, have, need = q()
          LOG = { { 96075, true } }; local c = q()
          LOG = {}; W.OnEvent("QUEST_TURNED_IN", 96075); local d = q()
          ME.week.turned[96075] = time() - 7 * 86400; local e = q()   -- last week's
          DONE[96088] = true; local f = q()
          return a, b, have, need, c, d, e, f
        """)
        self.assertEqual(r, ("open", "log", 1, 3, "ready", "done", "open", "done"))

    def test_another_character_after_the_reset(self):
        r = self.run_lua("""
          local alt = { lv = 60, class = "ROGUE", bags = {}, bank = {},
            week = { turned = { [96076] = time() - 100 }, logAt = 1, log = { 96075, 1, 3 }, locks = { { name = "The Barrow Deeps", till = time() + 50, of = 8, done = 2, dead = {} },
              { name = "Hyjal Summit", till = time() - 1, of = 13, done = 13, dead = {} } }, reals = { n = 4, till = time() - 1 }, inHand = 12 } }
          local o = W.Of("Player-1-ALT", alt)
          local raids = {}
          for _, r in ipairs(W.Raids()) do local k = W.LockOf(o, r); raids[#raids + 1] = r.name .. "=" .. (k and k.done or "-") end
          table.sort(raids)
          alt.week.turned[96076] = time() - 6 * 86400
          return o.quest, o.reals, o.inHand, table.concat(raids, " "), W.Of("Player-1-ALT", alt).quest
        """)
        self.assertEqual(r, ("done", 0, 12, "Barrow Deeps=2 Hyjal Summit=- Onyxia's Lair=-", "open"))

    def test_raid_locks(self):
        r = self.run_lua("""
          LOCKS = { { "Onyxia's Lair", 1, 5000, 3, true, false, 0, true, 40, "", 3, 2, false, 249 }, { "Scholomance", 1, 5000, 1, true, false, 0, false, 5, "", 3, 2, false, 289 } }
          W.Save()
          local k = ME.week.locks
          return #k, k[1].name, k[1].done, table.concat(k[1].dead, ",")
        """)
        self.assertEqual(r, (1, "Onyxia's Lair", 2, "Boss 1,Boss 2"))

    def test_events_from_the_list_and_from_the_game(self):
        r = self.run_lua("""
          local function names(y, m) local o = {} for _, e in ipairs(W.Events(y, m)) do o[#o + 1] = e.name .. date(" %d.%m", e.a) .. date("-%d.%m", e.b) end return table.concat(o, "; ") end
          local list = names(2027, 3)
          local get, num, info = C_Calendar.GetDayEvent, C_Calendar.GetNumDayEvents, C_Calendar.GetMonthInfo
          C_Calendar.GetMonthInfo = function() return { year = 2027, month = 2 } end
          C_Calendar.GetNumDayEvents = function(off, day) return off == 1 and day >= 8 and day <= 10 and 1 or 0 end
          C_Calendar.GetDayEvent = function() return { title = "Faire", calendarType = "HOLIDAY", startTime = { year = 2027, month = 3, monthDay = 8, hour = 0, minute = 1 },
            endTime = { year = 2027, month = 3, monthDay = 10, hour = 4, minute = 0 } } end
          local game = names(2027, 3)
          C_Calendar.GetDayEvent, C_Calendar.GetNumDayEvents, C_Calendar.GetMonthInfo = get, num, info
          return list, game
        """)
        self.assertEqual(r, ("Darkmoon Faire 08.03-14.03; Noblegarden 29.03-29.03", "Faire 08.03-10.03"))

    def test_calendar_page(self):
        r = self.run_lua("""
          Essential:OpenPanel("esscal")
          local st, p = W._state, W._panel
          st.year, st.month = 2027, 1; p:Refresh()
          local bars, shown = 0, {}
          for _, b in ipairs(W._bars) do if b:IsShown() then bars = bars + 1; shown[b.text:GetText()] = true end end
          st.day = 5; p:Refresh()
          st.view = "chars"; p:Refresh()
          local rows = W._rows[1]:IsShown()
          st.view, st.year, st.day = "month", nil, nil; p:Refresh()
          return bars, shown["Darkmoon Faire"], shown["Feast of Winter Veil"], shown["Arathi Basin"], rows, st.month == tonumber(date("%m"))
        """)
        self.assertEqual(r[1:], (True, True, True, True, True))

    def test_statistics(self):
        r = self.run_lua("""
          SECRET = {}
          local real = issecretvalue
          UnitStat = function(_, i) return 100 + i, 110 + i, 10, 0 end
          GetCritChance = function() return 12.345 end
          UnitAttackPower = function() return 200, 30, -10 end
          C_SkillInfo = { GetNumSkillLines = function() return 3 end, GetSkillLineInfo = function(i)
            return ({ { name = "Weapon Skills", isHeader = true }, { name = "Bows", rank = 290, maxRank = 300, modifier = 5, tempPoints = 0 },
              { name = "Empty", isHeader = true } })[i] end }
          local kept = S.Read()
          local str, crit, ap = kept.v.stat1, S.Text("p", kept.v.mcrit), kept.v.ap
          local skill = #kept.skills .. kept.skills[1].rows[1][1] .. kept.skills[1].rows[1][4]
          -- hidden in combat: the last number stays; outside it is gone
          Essential.IsSecret = function(...) for i = 1, select("#", ...) do if (select(i, ...)) == SECRET then return true end end return false end
          GetCritChance = function() return SECRET end
          local lock = InCombatLockdown
          InCombatLockdown = function() return true end
          local k2, hidden = S.Read(); local fight = k2.v.mcrit
          InCombatLockdown = lock
          local after = S.Read().v.mcrit
          return str, crit, ap, skill, hidden, fight, after
        """)
        self.assertEqual(r, (111, "12.35%" if r[1] == "12.35%" else "12.34%", 220, "1Bows5", True, 12.35 if r[5] == 12.35 else 12.34, None))

    def test_statistics_page(self):
        r = self.run_lua("""
          GetStatisticsCategoryList = function() return { 1, 2, 3 } end
          GetCategoryInfo = function(i) return ({ "Character", "Combat", "Deaths" })[i], i == 3 and 2 or -1 end
          GetCategoryNumAchievements = function() return 3 end
          GetStatistic = function(c, i) return i == 2 and "--" or tostring(c * i), i == 3, c * 10 + i end
          GetAchievementInfo = function(id) return id, "Number " .. id end
          Essential:OpenPanel("essstats")
          local n = {}
          for _, tab in ipairs({ "general", "melee", "ranged", "spells", "defense", "skills", "life" }) do S._state.tab = tab; S._panel:Refresh(); n[#n + 1] = tab end
          local last = S._list[#S._list]
          S._state.text = "number 11"; S._panel:Refresh()
          local found = #S._list .. S._list[1].title
          S._state.text, S._state.tab = "", "general"
          return #n, last.title, #last.rows, last.rows[1][1], last.rows[1][2], found
        """)
        self.assertEqual(r, (7, "Combat: Deaths", 1, "Number 31", "3", "1Character"))

    def test_every_number_has_a_colour(self):
        """Each number of the sheets has one; the magic schools and the five attributes can be told apart."""
        r = self.run_lua("""
          local missing, seen, same, keys = {}, {}, 0, 0
          for _, sheet in ipairs(S.SHEETS) do for _, g in ipairs(sheet.groups) do
            for _, row in ipairs(g[2]) do if S.COLOR_OF[row[1]] then keys = keys + 1 else missing[#missing + 1] = row[1] end end
          end end
          for _, group in ipairs({ { "sp_holy", "sp_fire", "sp_nature", "sp_frost", "sp_shadow", "sp_arcane" }, { "stat1", "stat2", "stat3", "stat4", "stat5" } }) do
            seen = {}
            for _, k in ipairs(group) do local c = S.COLOR_OF[k]; if seen[c] then same = same + 1 end; seen[c] = true end
          end
          for k, c in pairs(S.COLOR_OF) do -- the look leaves them alone
            local x, y, z = Essential.Look.Ink(c[1], c[2], c[3])
            if x ~= c[1] or y ~= c[2] or z ~= c[3] then missing[#missing + 1] = "ink:" .. k end
          end
          GetSpellBonusDamage = function(i) return i == 3 and 120 or 0 end
          Essential:OpenPanel("essstats"); S._state.tab = "spells"; S._panel:Refresh()
          local fire, frost
          for _, b in ipairs(S._list) do for _, e in ipairs(b.rows) do if e.color == S.COLOR_OF.sp_fire then fire = e.none elseif e.color == S.COLOR_OF.sp_frost then frost = e.none end end end
          S._state.tab = "general"
          return table.concat(missing, " "), same, keys > 40, fire, frost
        """)
        self.assertEqual(r, ("", 0, True, False, True))

    def test_boss_guides(self):
        """Every guide belongs to a boss we have; roles and lengths are right; every raid boss has one."""
        r = self.run_lua("""
          local bad, raid, dungeon = {}, 0, 0
          local known = {}
          for _, d in ipairs(Essential.DUNGEONS) do
            known[d.name] = {}
            for _, b in ipairs(d.bosses or {}) do
              known[d.name][b.name] = true
              local g = Essential.BossGuide(d, b)
              if g then if d.raid then raid = raid + 1 else dungeon = dungeon + 1 end
              elseif d.raid then bad[#bad + 1] = "no guide: " .. b.name end
            end
          end
          for _, all in ipairs({ Essential.BOSS_GUIDE_RAIDS, Essential.BOSS_GUIDE_DUNGEONS }) do
            for dn, t in pairs(all) do for bn, g in pairs(t) do
              if not (known[dn] and known[dn][bn]) then bad[#bad + 1] = dn .. "/" .. bn end
              for _, l in ipairs(g) do
                if not ({ all = 1, tank = 1, healer = 1, dps = 1 })[l[1]] or #l[2] > 140 then bad[#bad + 1] = bn .. ": " .. l[2] end
              end
            end end
          end
          return table.concat(bad, "\\n"), raid, dungeon
        """)
        self.assertEqual(r[0], "")
        self.assertEqual(r[1], 23)
        self.assertGreater(r[2], 280)

    def tearDown(self):
        errors = self.run_lua("local o = {} for _, e in ipairs(PV.errors or {}) do o[#o + 1] = tostring(e.msg) end return table.concat(o, '\\n')")
        self.assertEqual(errors, "")


if __name__ == "__main__":
    unittest.main()
