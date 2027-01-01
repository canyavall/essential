"""Recipe sharing in the guild (addons/Essential/UI/ProfessionGuild.lua): what one member sends arrives at another one, lists are
replaced only when complete, professions given up are forgotten, own messages and strangers are not listed."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = r"""
CLOCK, NOW, TIMERS, SENT, REFRESHED = 100, 1000000, {}, {}, 0
GetTime = function() return CLOCK end
time = function() return NOW end
C_Timer = { After = function(s, fn) TIMERS[#TIMERS + 1] = { at = CLOCK + s, fn = fn } end }
-- lets the time pass: every timer that is due runs, in order
function ADVANCE(sec)
  local stop = CLOCK + sec
  while true do
    local best
    for i, t in ipairs(TIMERS) do if t.at <= stop and (not best or t.at < TIMERS[best].at) then best = i end end
    if not best then break end
    local t = table.remove(TIMERS, best); CLOCK = math.max(CLOCK, t.at); t.fn()
  end
  CLOCK = stop
end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
GUILD = "Night Watch"
IsInGuild = function() return GUILD ~= nil end
GetGuildInfo = function() return GUILD end
UnitGUID = function() return "G-" .. ME end
UnitName = function() return ME end
Ambiguate = function(n) return (n:gsub("%-.*$", "")) end
ROSTER = { { "Anna", 60, "MAGE", "Durotar", true }, { "Bert", 42, "ROGUE", "Barrens", true }, { "Cleo", 30, "DRUID", "", false } }
GetNumGuildMembers = function() return #ROSTER end
GetGuildRosterInfo = function(i)
  local r = ROSTER[i]
  return r[1] .. "-Realm", "Member", 3, r[2], r[3], r[4], "", "", r[5], 0, r[3], 0, 0, false, false, 0, "G-" .. r[1]
end
C_ChatInfo = { RegisterAddonMessagePrefix = function(p) PREFIXES = (PREFIXES or "") .. p .. " " end,
  SendAddonMessage = function(prefix, msg, way)
    if REFUSE and REFUSE > 0 then REFUSE = REFUSE - 1; return 3 end -- throttled
    SENT[#SENT + 1] = { prefix, msg, way }; return 0
  end }
local full
FLT.FullName = function(n) if n then full = n end return full end
FLT.RefreshRecipeBrowser = function() REFRESHED = REFRESHED + 1 end
local list = {}
for i = 1, 150 do list[i] = { s = 10000 + i } end
FLT.PROFESSION_RECIPES = { Tailoring = list, Cooking = { { s = 7 }, { s = 8 } } }
OneForAllDB, OneForAllCharDB = {}, { professions = {} }
function EVENT(...) EV._scripts.OnEvent(EV, ...) end
"""


def member(name):
    env = Env()
    env.run('ME = "%s"' % name)
    env.run(GAME)
    env.load("UI/ProfessionGuild.lua")
    env.run("EV = CREATED[#CREATED]; EVENT('PLAYER_LOGIN'); EVENT('GUILD_ROSTER_UPDATE')")
    return env


def messages(env):
    """What was sent since the last call."""
    out = [tuple(env.g.SENT[i][k] for k in (1, 2, 3)) for i in range(1, len(env.g.SENT) + 1)]
    env.run("SENT = {}")
    return out


def deliver(env, sender, msgs):
    env.g.INBOX = env.lua_list([env.lua_list(m) for m in msgs])
    env.run("for _, m in ipairs(INBOX) do EVENT('CHAT_MSG_ADDON', m[1], m[2], m[3], '%s-Realm') end" % sender)


def knows(env, prof, spell):
    return env.run("""local k, out = FLT.GetGuildRecipeKnowers("%s", %d) or {}, {}
      for i, e in ipairs(k) do out[i] = table.concat({ e[1], tostring(e[2]), tostring(e[3]), tostring(e.level), tostring(e.class) }, ",") end
      return table.concat(out, ";")""" % (prof, spell))


class GuildRecipesTest(unittest.TestCase):
    def setUp(self):
        self.a, self.b = member("Anna"), member("Bert")
        self.a.run("""local t = {}; for i = 1, 140 do t[10000 + i] = true end
          OneForAllCharDB.professions = { Tailoring = { known = t }, Cooking = { known = { [7] = true } } }""")
        self.a.run("ADVANCE(60)")
        self.b.run("ADVANCE(60)")
        self.sent = messages(self.a)
        messages(self.b)

    def test_login_sends_everything_to_the_guild_only(self):
        self.assertEqual({(p, way) for p, _, way in self.sent}, {("OFAPR", "GUILD")})
        kinds = [m.split("\t")[0] for _, m, _ in self.sent]
        self.assertEqual(kinds[:3], ["H", "P", "B"])
        self.assertGreater(kinds.count("D"), 2)  # 140 recipes need several packets
        self.assertTrue(all(len(m) <= 240 for _, m, _ in self.sent))

    def test_the_list_arrives_with_the_roster_data(self):
        deliver(self.b, "Anna", self.sent)
        for spell in (10001, 10140):
            self.assertEqual(knows(self.b, "Tailoring", spell), "Anna,true,Durotar,60,MAGE")
        self.assertEqual(knows(self.b, "Tailoring", 10141), "")
        self.assertEqual(knows(self.b, "Cooking", 7), "Anna,true,Durotar,60,MAGE")
        self.assertEqual(self.b.run("return FLT.GuildKnowsRecipe('Cooking', 7), FLT.GuildKnowsRecipe('Cooking', 8)"), (True, False))
        before = self.b.g.REFRESHED
        self.b.run("ADVANCE(2)")
        self.assertEqual(self.b.g.REFRESHED, before + 1)  # the browser is drawn again once

    def test_an_incomplete_list_does_not_replace_the_old_one(self):
        deliver(self.b, "Anna", self.sent)
        lost = [m for m in self.sent if not (m[1].startswith("D\tTailoring") and "#2." in m[1])]
        self.b.run('OneForAllDB.guildRecipes["Night Watch"].Anna.Tailoring = { [10150] = true }')
        deliver(self.b, "Anna", lost)
        self.assertEqual(knows(self.b, "Tailoring", 10150), "Anna,true,Durotar,60,MAGE")
        self.assertEqual(knows(self.b, "Tailoring", 10001), "")

    def test_a_profession_given_up_is_forgotten(self):
        deliver(self.b, "Anna", self.sent)
        self.a.run("OneForAllCharDB.professions.Cooking = nil; FLT.OnProfessionScan(); ADVANCE(30)")
        deliver(self.b, "Anna", messages(self.a))
        self.assertEqual(knows(self.b, "Cooking", 7), "")
        self.assertNotEqual(knows(self.b, "Tailoring", 10001), "")

    def test_a_hello_is_answered_but_not_twice_in_a_row(self):
        self.a.run("ADVANCE(30)")
        deliver(self.a, "Bert", [("OFAPR", "H\tabc", "GUILD")] * 2)
        self.a.run("ADVANCE(15)")
        first = messages(self.a)
        self.assertEqual([m.split("\t")[0] for _, m, _ in first].count("P"), 1)
        deliver(self.a, "Bert", [("OFAPR", "H\tabc", "GUILD")])
        self.a.run("ADVANCE(15)")
        self.assertEqual(messages(self.a), [])

    def test_own_echo_strangers_and_nonsense(self):
        deliver(self.a, "Anna", self.sent)  # own messages come back
        self.assertEqual(knows(self.a, "Tailoring", 10001), "")
        self.assertEqual(self.a.run("return FLT.FullName()"), "Anna")
        deliver(self.b, "Zed", self.sent)  # not in the roster any more
        self.assertEqual(knows(self.b, "Cooking", 7), "")
        deliver(self.b, "Cleo", [("OFAPR", "D\tCooking\t%s" % "zzz", "GUILD"), ("OFAPR", "D\tNothing\t7", "GUILD"),
                                 ("OTHER", "D\tCooking\t7", "GUILD"), ("OFAPR", "D\tCooking\t7", "WHISPER")])
        self.assertEqual(knows(self.b, "Cooking", 7), "")
        deliver(self.b, "Cleo", [("OFAPR", "D\tCooking\t7", "GUILD")])  # a 6.0 sender, without packet numbers; offline
        self.assertEqual(knows(self.b, "Cooking", 7), "Cleo,false,nil,30,DRUID")

    def test_a_throttled_message_is_sent_again(self):
        self.a.run("""OneForAllCharDB.professions.Cooking.known[8] = true
          FLT.OnProfessionScan(); REFUSE = 2; ADVANCE(60)""")
        kinds = [m.split("\t")[0] for _, m, _ in messages(self.a)]
        self.assertEqual(kinds[0], "P")

    def test_without_a_guild_nothing_is_sent(self):
        env = Env()
        env.run('ME = "Anna"')
        env.run(GAME + "\nGUILD = nil")
        env.load("UI/ProfessionGuild.lua")
        env.run("EV = CREATED[#CREATED]; EVENT('PLAYER_LOGIN'); ADVANCE(60)")
        self.assertEqual(messages(env), [])
        self.assertEqual(env.run("return FLT.GetGuildRecipeKnowers('Cooking', 7), FLT.GuildKnowsRecipe('Cooking', 7)"), (None, False))


# the game's own list: Cooking folded, Tailoring open; Ann Smith without the addon, a "Bo" twice in the guild
GAMELIST = r"""
ROSTER = { { "Anna", 60, "MAGE", "Durotar", true }, { "Ann Smith", 50, "PRIEST", "Orgrimmar", true }, { "Cleo Holm", 30, "DRUID", "", false },
  { "Bo Reed", 20, "ROGUE", "", false }, { "Bo Hill", 21, "ROGUE", "", false } }
EVENT("GUILD_ROSTER_UPDATE")
FLT.ProfFromName = function(n, line) return ({ [185] = "Cooking", [197] = "Tailoring" })[line] end
FOLD = { [185] = true, [197] = false }
MEMBERS = { [185] = { { "Cleo", "CleoHolm-Realm", 75, false }, { "Ann Smith", "AnnSmith-Realm", 120, true } },
  [197] = { { "Anna", "Anna-Realm", 200, true }, { "Ann Smith", "AnnSmith-Realm", 90, true } } }
local function lines()
  local t = {}
  for _, id in ipairs({ 185, 197 }) do
    t[#t + 1] = { id, FOLD[id], 1, id == 185 and "Cooking" or "Tailoring", 1, 2, id == 185 and 3 or 2 }
    if not FOLD[id] then for _, m in ipairs(MEMBERS[id]) do t[#t + 1] = { id, nil, 1, nil, nil, nil, nil, m[1], m[2], "x", m[4], m[4] and "Orgrimmar" or "", m[3], "PRIEST" } end end
  end
  return t
end
GetNumGuildTradeSkill = function() return #lines() end
GetGuildTradeSkillInfo = function(i) return unpack(lines()[i], 1, 14) end
ExpandGuildTradeSkillHeader = function(id) UNFOLDS = (UNFOLDS or 0) + 1; FOLD[id] = false; EVENT("GUILD_TRADESKILL_UPDATE") end
QueryGuildRecipes = function() ASKED = (ASKED or 0) + 1 end
function LIST(prof)
  local l, more = FLT.GetGuildCrafters(prof)
  local o = {}
  for i, c in ipairs(l) do o[i] = table.concat({ c.name, tostring(c.skill), tostring(c.online), tostring(c.recipes), tostring(c.guid), tostring(c.line) }, ",") end
  return table.concat(o, ";"), more
end
"""


class GameGuildListTest(unittest.TestCase):
    def setUp(self):
        self.a = Env()
        self.a.run('ME = "Anna"')
        self.a.run(GAME + "\nC_GuildInfo = { QueryGuildMemberRecipes = function(g, l) OPENED = g .. ' ' .. l end }")
        self.a.load("UI/ProfessionGuild.lua")
        self.a.run("EV = CREATED[#CREATED]; EVENT('PLAYER_LOGIN')")
        self.a.run(GAMELIST + 'EVENT("GUILD_TRADESKILL_UPDATE")')

    def test_who_has_the_profession(self):
        self.assertEqual(self.a.run("return LIST('Cooking')"),
                         ("Ann Smith,120,true,nil,G-Ann Smith,185;Cleo Holm,75,false,nil,G-Cleo Holm,185", 1))
        self.assertEqual(self.a.run("return LIST('Tailoring')"), ("Ann Smith,90,true,nil,G-Ann Smith,197", 0))  # not the player
        self.assertEqual(self.a.run("return LIST('Alchemy')"), ("", 0))

    def test_the_professions_of_a_member(self):
        """The Guild tab: the same list, asked by member; who listens hears of a new one."""
        r = self.a.run("""local p = FLT.GuildProfessionsOf("Ann Smith-Realm")
          local before = p.Cooking.skill .. "," .. p.Cooking.line .. "," .. p.Tailoring.skill
          FLT.OnGuildRecipes(function() HEARD = true end)
          MEMBERS[185][2][3] = 130; EVENT("GUILD_TRADESKILL_UPDATE"); ADVANCE(2)
          return before, FLT.GuildProfessionsOf("ann smith").Cooking.skill, FLT.GuildProfessionsOf("Bo Reed"), HEARD""")
        self.assertEqual(r, ("120,185,90", 130, None, True))

    def test_folded_by_the_player_stays_folded(self):
        self.a.run('FOLD[185] = true; EVENT("GUILD_TRADESKILL_UPDATE")')
        self.assertEqual(self.a.run("return UNFOLDS, FOLD[185]"), (1, True))
        self.assertIn("Cleo Holm", self.a.run("return (LIST('Cooking'))"))

    def test_asked_once_a_minute(self):
        self.a.run("FLT.RequestGuildCrafters(); FLT.RequestGuildCrafters()")
        self.assertEqual(self.a.g.ASKED, 1)
        self.a.run("ADVANCE(61); FLT.RequestGuildCrafters()")
        self.assertEqual(self.a.g.ASKED, 2)

    def test_the_window_of_a_member_is_remembered(self):
        self.a.run("FLT.OpenGuildCrafter((FLT.GetGuildCrafters('Cooking'))[2])")
        self.assertEqual(self.a.g.OPENED, "G-Cleo Holm 185")
        self.assertFalse(self.a.run("return FLT.OnOtherRecipes('Tailoring', { 10001 }, true)"))  # another profession
        self.assertTrue(self.a.run("return FLT.OnOtherRecipes('Cooking', { 7, 999 }, true)"))
        self.assertEqual(knows(self.a, "Cooking", 7), "Cleo Holm,false,nil,30,DRUID")
        self.assertIn("Cleo Holm,75,false,1", self.a.run("return (LIST('Cooking'))"))
        self.assertFalse(self.a.run("return FLT.OnOtherRecipes('Cooking', {}, true)"))  # still loading: nothing is lost
        self.a.run("FLT.OnOtherRecipes('Cooking', { 8 }, false)")  # a filtered window only adds
        self.assertNotEqual(knows(self.a, "Cooking", 7), "")
        self.a.run("FLT.OnOtherRecipes('Cooking', { 8 }, true)")
        self.assertEqual(knows(self.a, "Cooking", 7), "")
        self.assertFalse(self.a.run("ADVANCE(20); return FLT.OnOtherRecipes('Cooking', { 7 }, true)"))  # long ago: whose is it?

    SCAN = """
      RECIPE = { [7] = { { "Ann Smith", true }, { "Cleo", "CleoHolm-Realm" }, { "Anna", true }, { "Stranger", true } }, [8] = {} }
      QUERIES, ALIVE, IN_EVENT = {}, true, false
      C_GuildInfo.QueryGuildMembersForRecipe = function(line, s)
        QUERIES[#QUERIES + 1] = line .. ":" .. s
        if MUTE then return end
        C_Timer.After(0.2, function() LAST = s; IN_EVENT = true; EVENT("GUILD_RECIPE_KNOWN_BY_MEMBERS"); IN_EVENT = false end)
      end
      GetGuildRecipeInfoPostQuery = function() assert(IN_EVENT, "would crash the client"); return 185, LAST, #RECIPE[LAST] end
      GetGuildRecipeMember = function(i) assert(IN_EVENT, "would crash the client"); return unpack(RECIPE[LAST][i]) end
      function GO(first) FLT.ScanGuildRecipes("Cooking", first, function() return ALIVE end) end
    """

    def test_the_game_is_asked_who_knows_each_recipe(self):
        self.a.run(self.SCAN + "GO(8); GO(8); ADVANCE(10)")
        self.assertEqual(self.a.run("return table.concat(QUERIES, ' ')"), "185:8 185:7")  # the picked one first, each once
        self.assertEqual(knows(self.a, "Cooking", 7), "Ann Smith,true,Orgrimmar,50,PRIEST;Cleo Holm,false,nil,30,DRUID")
        self.assertEqual(knows(self.a, "Cooking", 8), "")
        r = self.a.run("GO(7); ADVANCE(5); local l = OneForAllDB.guildRecipeScan[GUILD].Cooking; return #QUERIES, l.asked, l.answers, l.t ~= nil")
        self.assertEqual(r, (2, 2, 2, True))

    def test_asking_stops_with_the_page_and_waits_for_the_games_windows(self):
        self.a.run(self.SCAN + "ProfessionsFrame = { IsShown = function() return OPEN end }; OPEN = true; GO(7); ADVANCE(10)")
        self.assertEqual(self.a.run("return #QUERIES"), 0)
        self.a.run("OPEN = false; ALIVE = false; ADVANCE(10)")
        self.assertEqual(self.a.run("return #QUERIES"), 0)
        self.a.run("ALIVE = true; GO(7); ADVANCE(10)")
        self.assertEqual(self.a.run("return #QUERIES"), 2)

    def test_a_game_that_does_not_answer_is_left_alone(self):
        self.a.run(self.SCAN + "MUTE = true; for i = 10, 40 do FLT.PROFESSION_RECIPES.Cooking[#FLT.PROFESSION_RECIPES.Cooking + 1] = { s = i } end; GO(7); ADVANCE(300)")
        self.assertEqual(self.a.run("GO(8); ADVANCE(60); return #QUERIES, FLT.GuildScanState('Cooking')"), (8, "off"))

    def test_a_profession_that_leaves_the_list_ends_the_asking(self):
        self.a.run(self.SCAN + "GO(7); MEMBERS = { [185] = {}, [197] = {} }; GetNumGuildTradeSkill = function() return 0 end")
        self.a.run("EVENT('GUILD_TRADESKILL_UPDATE'); ADVANCE(20)")  # (no error, nothing asked)
        self.assertEqual(self.a.run("return #QUERIES, tostring(FLT.GuildScanState('Cooking') or 'not asking')"), (0, "not asking"))

    def test_who_knows_it_is_kept_until_something_changes(self):
        self.a.run(self.SCAN + "SOME = {}; FLT.OnGuildRecipes(function(s) SOME[#SOME + 1] = tostring(s) end); ADVANCE(3); SOME = {}")
        self.assertEqual(knows(self.a, "Cooking", 7), "")
        self.a.run("GO(7); ADVANCE(1.2)")  # the answer for 7
        self.assertIn("Ann Smith,true", knows(self.a, "Cooking", 7))
        self.assertTrue(self.a.run("ADVANCE(5); return SOME[1] == 'true' and FLT.GetGuildRecipeKnowers('Cooking', 7) == FLT.GetGuildRecipeKnowers('Cooking', 7)"))
        self.a.run("ROSTER[2][5] = false; EVENT('GUILD_ROSTER_UPDATE')")  # she logs out
        self.assertIn("Ann Smith,false", knows(self.a, "Cooking", 7))
        deliver(self.a, "Bo Hill", [])
        self.a.run("OneForAllDB.guildRecipes[GUILD]['Ann Smith'] = nil; EVENT('GUILD_TRADESKILL_UPDATE')")
        self.assertNotIn("Ann Smith", knows(self.a, "Cooking", 7))

    def test_first_names(self):
        """A first name alone finds a member only when no other has it."""
        self.a.run("MEMBERS[185] = { { 'Bo', nil, 10, false }, { 'Cleo', nil, 20, false } }; FOLD[185] = false; EVENT('GUILD_TRADESKILL_UPDATE')")
        names = self.a.run("return (LIST('Cooking'))")
        self.assertIn("Cleo Holm,20", names)
        self.assertNotIn("Bo Reed", names); self.assertNotIn("Bo Hill", names)

    def test_why_nothing_was_asked_is_kept(self):
        why = "return OneForAllDB.guildRecipeCheck.why"
        self.a.run(self.SCAN + "FLT.ScanGuildRecipes('Alchemy')")
        self.assertIn("Alchemy: not in the game's list", self.a.run(why))
        self.a.run("GetGuildRecipeMember = nil; GO(7)")
        self.assertEqual(self.a.run(why), "missing in the game: GetGuildRecipeMember")

    def test_offline_members_are_shown_for_a_moment(self):
        r = self.a.run("""
          SHOW, SETS = false, {}
          GetGuildRosterShowOffline = function() return SHOW end
          SetGuildRosterShowOffline = function(v) SHOW = v; SETS[#SETS + 1] = tostring(v); EVENT("GUILD_TRADESKILL_UPDATE") end
          local base, num = GetGuildTradeSkillInfo, GetNumGuildTradeSkill
          local bo = { 185, nil, 1, nil, nil, nil, nil, "Bo Hill", "BoHill-Realm", "x", false, "", 60, "ROGUE" }
          GetNumGuildTradeSkill = function() return num() + (SHOW and 1 or 0) end
          GetGuildTradeSkillInfo = function(i)
            if not SHOW or i < 4 then return base(i) end
            if i == 4 then return unpack(bo, 1, 14) end
            return base(i - 1)
          end
          CLOCK = CLOCK + 1000
          EVENT("GUILD_TRADESKILL_UPDATE"); ADVANCE(5)
          local names, more = LIST("Cooking")
          return names:find("Bo Hill,60,false", 1, true) ~= nil, more, table.concat(SETS, " "), SHOW""")
        self.assertEqual(r, (True, 0, "true false", False))

    LOAD = """
      OPEN, CLOSED, LOG = nil, 0, {}
      C_TradeSkillUI = { CloseTradeSkill = function() CLOSED = CLOSED + 1; OPEN = nil end }
      hooksecurefunc = nil
      C_GuildInfo.QueryGuildMemberRecipes = function(g, l)
        LOG[#LOG + 1] = g .. ":" .. l; LASTASK = { g, l }
        if SILENT == l or SILENT == "all" then return end
        C_Timer.After(0.5, function() FLT.OnOtherRecipes(l == 185 and "Cooking" or "Tailoring", l == 185 and { 7, 8 } or { 10001, 10002, 10003 }, true) end)
      end
    """

    def loader(self):
        """The game answers with the window of the member; the hook that remembers whose it is comes with the file, so the fake is first."""
        a = Env()
        a.run('ME = "Anna"')
        a.run(GAME + "\nC_GuildInfo = {}\n" + self.LOAD + """
          hooksecurefunc = function(t, k, fn) local old = t[k]; t[k] = function(...) old(...); fn(...) end end""")
        a.load("UI/ProfessionGuild.lua")
        a.run("EV = CREATED[#CREATED]; EVENT('PLAYER_LOGIN')")
        a.run(GAMELIST + 'EVENT("GUILD_TRADESKILL_UPDATE")')
        a.run("""function LOADALL() return FLT.LoadMemberRecipes("Ann Smith", "G-Ann Smith", { { prof = "Cooking", line = 185 }, { prof = "Tailoring", line = 197 } }) end
          function COUNT(p) local n = 0; for _ in pairs((OneForAllDB.guildRecipes and OneForAllDB.guildRecipes[GUILD]["Ann Smith"] or {})[p] or {}) do n = n + 1 end return n end""")
        return a

    def test_all_recipes_of_a_member_with_one_click(self):
        r = self.loader().run("""local ok, twice = LOADALL(), LOADALL()
          local at, of, who = FLT.MemberRecipesLoading()
          ADVANCE(10)
          return ok, twice, at, of, who, table.concat(LOG, " "), COUNT("Cooking"), COUNT("Tailoring"), CLOSED, FLT.MemberRecipesLoading()""")
        self.assertEqual(r[:9], (True, False, 1, 2, "Ann Smith", "G-Ann Smith:185 G-Ann Smith:197", 2, 3, 2))
        self.assertEqual(r[9:], (None,) * len(r[9:]))

    def test_a_window_that_does_not_come_is_skipped(self):
        r = self.loader().run("""SILENT = 185; LOADALL(); ADVANCE(20)
          local failed, other = FLT.MemberRecipesFailed("Ann Smith", "Cooking"), FLT.MemberRecipesFailed("Ann Smith", "Tailoring")
          SILENT = nil; LOADALL(); ADVANCE(20)
          InCombatLockdown = function() return true end
          return failed, other, COUNT("Tailoring"), COUNT("Cooking"), FLT.MemberRecipesFailed("Ann Smith", "Cooking"), LOADALL()""")
        self.assertEqual((r[0], r[1] or False, r[2], r[3], r[4] or False, r[5]), (True, False, 3, 2, False, False))

    AUTO = """
      UIParent = { on = true, IsEventRegistered = function(s) return s.on end, UnregisterEvent = function(s) s.on = false end, RegisterEvent = function(s) s.on = true end }
      TAB = true
      local ask = C_GuildInfo.QueryGuildMemberRecipes
      C_GuildInfo.QueryGuildMemberRecipes = function(g, l)
        ask(g, l)
        if SILENT ~= l and SILENT ~= "all" then C_Timer.After(0.2, function()
          if UIParent.on then SEEN = (SEEN or 0) + 1 end; EVENT("TRADE_SKILL_SHOW") end) end
      end
      function START(first) FLT.AutoGuildRecipes(first, function() return TAB end) end
    """

    def test_members_online_load_by_themselves(self):
        r = self.loader().run(self.AUTO + """
          ROSTER[4][5] = true; MEMBERS[185][3] = { "Bo Reed", "BoReed-Realm", 40, true }
          EVENT("GUILD_ROSTER_UPDATE"); EVENT("GUILD_TRADESKILL_UPDATE"); ADVANCE(3)
          START("Bo Reed"); START("Bo Reed"); ADVANCE(60)
          local log = table.concat(LOG, " ")
          START("Bo Reed"); ADVANCE(60)                        -- all known: nothing more is asked
          local again = #LOG
          NOW = NOW + 25 * 3600; TAB = false; START(); ADVANCE(60); local closed = #LOG
          TAB = true; ProfessionsFrame = { IsShown = function() return OWN end }; OWN = true; START(); ADVANCE(60); local own = #LOG
          OWN = false; ADVANCE(60)
          return log, again, closed, own, #LOG, SEEN, UIParent.on""")
        # the picked one first; the offline ones never; the game shows none of the windows
        self.assertEqual(r, ("G-Bo Reed:185 G-Ann Smith:185 G-Ann Smith:197", 3, 3, 3, 6, None, True))

    def test_loading_by_itself_stops_when_the_game_does_not_play_along(self):
        r = self.loader().run(self.AUTO + """
          for i, k in ipairs({ "Ka Lo", "Ke Lo", "Ki Lo", "Ko Lo", "Ku Lo" }) do
            ROSTER[#ROSTER + 1] = { k, 60, "MAGE", "", true }; MEMBERS[185][#MEMBERS[185] + 1] = { k, k .. "-Realm", 10, true } end
          EVENT("GUILD_ROSTER_UPDATE"); EVENT("GUILD_TRADESKILL_UPDATE"); ADVANCE(3)
          SILENT = "all"; START(); ADVANCE(300); return #LOG, UIParent.on""")
        self.assertEqual(r, (4, True))  # three members, one of them with two professions
        r = self.loader().run(self.AUTO + """
          C_TradeSkillUI.CloseTradeSkill = function() SHOWN = false end
          ProfessionsFrame = { IsShown = function() return SHOWN end }
          UIParent.UnregisterEvent = function() end                 -- the window comes all the same
          local ask = C_GuildInfo.QueryGuildMemberRecipes
          C_GuildInfo.QueryGuildMemberRecipes = function(...) ask(...); C_Timer.After(0.2, function() SHOWN = true end) end
          ROSTER[4][5] = true; MEMBERS[185][3] = { "Bo Reed", "BoReed-Realm", 40, true }
          EVENT("GUILD_ROSTER_UPDATE"); EVENT("GUILD_TRADESKILL_UPDATE"); ADVANCE(3)
          START("Bo Reed"); ADVANCE(100); return #LOG, SHOWN""")
        self.assertEqual(r, (1, False))

    def test_everything_is_asked_when_the_game_hides_members(self):
        self.a.run(self.SCAN + """
          FLT.PROFESSION_RECIPES.Cooking = { { s = 7, req = 1 }, { s = 8, req = 300 } }
          MEMBERS[185] = { { "Ann Smith", "AnnSmith-Realm", 5, true } }; EVENT("GUILD_TRADESKILL_UPDATE")   -- 1 of 2 named, a beginner
          GO(); ADVANCE(15)""")
        self.assertEqual(self.a.run("return #QUERIES"), 2)

    def test_a_silent_profession_does_not_stop_the_others(self):
        self.a.run(self.SCAN + """
          for i = 10, 40 do FLT.PROFESSION_RECIPES.Cooking[#FLT.PROFESSION_RECIPES.Cooking + 1] = { s = i } end
          MUTE = true; GO(); ADVANCE(100); MUTE = false
          GetGuildRecipeInfoPostQuery = function() return 197, LAST, 0 end""")
        r = self.a.run("return FLT.GuildScanState('Cooking'), FLT.ScanGuildRecipes('Tailoring', nil, function() return true end)")
        self.assertEqual(r, ("off", True))

    def test_profession_links(self):
        self.a.run("IsTradeSkillLinked = function() return true, WHO end")
        for who, ok in (("Ann Smith-Realm", True), ("Stranger", False), ("Bo", False), ("Anna", False)):
            self.a.g.WHO = who
            self.assertEqual(self.a.run("return FLT.OnOtherRecipes('Cooking', { 7 }, true)"), ok, who)


if __name__ == "__main__":
    unittest.main()
