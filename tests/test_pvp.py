"""The PvP module (addons/Essential_PvP): who killed whom in the open world, warnings, sharing, line-up, the tab."""
import os
import sys
import unittest
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
from wowenv import Env  # noqa: E402

# invented players: G-A "Mordak Vale" and G-B "Mordak Thorn" share a first name
GAME = r"""
NOW, CLOCK, KIND = 1800000000, 1000, "none"
time = function() return NOW end
date = os.date
GetTime = function() return CLOCK end
unpack = unpack or table.unpack
SECRET = {}                                   -- a value the game hides
issecretvalue = function(v) return v == SECRET end
FLT.IsSecret = function(...) for i = 1, select("#", ...) do if (select(i, ...)) == SECRET then return true end end return false end
FLT.Str = function(v) if type(v) ~= "string" then return nil end return v end
MSGS = {}; FLT.Msg = function(t) MSGS[#MSGS + 1] = t end
FLT.NewFS = function(o) return o:CreateFontString() end
IsInInstance = function() return KIND ~= "none", KIND end
TIMERS = {}
C_Timer = { After = function(s, fn) TIMERS[#TIMERS + 1] = { at = CLOCK + s, fn = fn } end, NewTicker = function() return { Cancel = function() end } end }
function WAIT(s)
  local to = CLOCK + s
  while true do
    local k
    for i, t in ipairs(TIMERS) do if t.at <= to and (not k or t.at < TIMERS[k].at) then k = i end end
    if not k then break end
    local t = table.remove(TIMERS, k)
    NOW, CLOCK = NOW + math.max(0, t.at - CLOCK), math.max(CLOCK, t.at); t.fn()
  end
  NOW, CLOCK = NOW + (to - CLOCK), to
end
A, B2, C2, MATE = "Player-1-0000000A", "Player-1-0000000B", "Player-1-0000000C", "Player-1-0000000D"
UNITS = { player = { "Tester", "Prime", "Player-1-00000001", 58, "MAGE" }, pet = { "Imp", nil, "Pet-0-1-1-1-1-MINE", 58 } }
UnitGUID = function(u) return UNITS[u] and UNITS[u][3] end
UnitName = function(u) if UNITS[u] then return UNITS[u][1], UNITS[u][2] end end
UnitLevel = function(u) return UNITS[u] and UNITS[u][4] end
UnitClass = function(u) return UNITS[u] and UNITS[u][5], UNITS[u] and UNITS[u][5] end
UnitIsPlayer = function(u) return UNITS[u] ~= nil and UNITS[u][5] ~= nil end
UnitCanAttack = function() return true end
KNOWN = { [A] = { "WARLOCK", "Mordak" }, [B2] = { "ROGUE", "Mordak" }, [C2] = { "WARRIOR", "Elira" } }
GetPlayerInfoByGUID = function(g) local k = KNOWN[g]; if k then return k[1], k[1], "Orc", "Orc", 2, k[2], "" end end
GetRealZoneText = function() return "Silverpine Forest" end
GetSubZoneText = function() return "The Sepulcher" end
C_Map = { GetBestMapForUnit = function() return 1421 end, GetPlayerMapPosition = function() return { GetXY = function() return 0.4321, 0.5 end } end }
RECAP, RID = nil, 0
C_DeathRecap = { GetRecapEvents = function() return RECAP end, GetRecapLink = function() return "|Hdeath:" .. RID .. "|h" end }
SOUNDKIT = { RAID_WARNING = 1, READY_CHECK = 2 }
SOUNDS = {}; PlaySound = function(k) SOUNDS[#SOUNDS + 1] = k end
hooksecurefunc = nil
OneForAllDB = {}
"""
FILES = ("Book", "Detect", "Alerts", "Share", "Mates")
AFTER = r"""
P = FLT.Ess.PvP
SHOWN = {}
P.Alerts.Show = function(name, line, red) SHOWN[#SHOWN + 1] = { name, line, red } end
function BLOW(guid, name, x)
  RID = RID + 1
  local e = { sourceGUID = guid, sourceName = name, overkill = 10, amount = 100, timestamp = NOW }
  for k, v in pairs(x or {}) do e[k] = v end
  RECAP = { e }
end
function DIE(guid, name, x) BLOW(guid, name, x); P.Detect.OnDead(); WAIT(10) end
function LOOK(unit, t) UNITS[unit] = t; return P.Alerts.Seen(unit) end
VALE = { "Mordak", "Vale", A, 60, "WARLOCK" }
THORN = { "Mordak", "Thorn", B2, 41, "ROGUE" }
function N() local n = 0; for _ in pairs(P.DB().people) do n = n + 1 end return n end
"""


class PvPTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("Ess/Sheet.lua")
        self.env.run("FLT.Ess.Ago = function(t) return math.floor((time() - t) / 60) .. ' min ago' end")
        for f in FILES:
            self.env.load("../Essential_PvP/" + f + ".lua")
        self.env.run(AFTER)

    def run_(self, code):
        return self.env.run(code)

    # detection ------------------------------------------------------------------------------------------------------------
    def test_a_death_in_the_open_world(self):
        r = self.run_("""
          UNITS.target = VALE
          DIE(A, "Mordak Vale")
          local p = P.DB().people[A]
          local e = P.Event(p.log[1])
          return p.name, p.c, p.lost, p.won, e.kind, e.lv, e.my, e.zone, e.sub, e.x, e.y, e.mapID, P.DB().chars[e.me], e.t""")
        self.assertEqual(r, ("Mordak Vale", "WARLOCK", 1, 0, "k", 60, 58, "Silverpine Forest", "The Sepulcher", 43.2, 50, 1421,
                             "Tester Prime", 1800000000))

    def test_nothing_from_battlegrounds_arenas_dungeons(self):
        r = self.run_("""
          for _, k in ipairs({ "pvp", "arena", "party", "raid", SECRET }) do
            KIND = k; DIE(A, "Mordak Vale"); P.Detect.OnPartyKill("Player-1-00000001", A)
          end
          -- died in the battleground, already outside when the recap is read: still nothing
          KIND = "pvp"; BLOW(A, "Mordak Vale"); P.Detect.OnDead(); KIND = "none"; WAIT(10)
          return N()""")
        self.assertEqual(r, 0)

    def test_hidden_unknown_and_creature_killers(self):
        r = self.run_("""
          DIE(SECRET, SECRET); DIE(A, "Mordak Vale", { hideCaster = true }); DIE("Creature-0-1-1-1-1-1", "Wolf"); DIE(nil, nil)
          RECAP = nil; P.Detect.OnDead(); WAIT(10)
          C_DeathRecap.GetRecapEvents = function() error("no") end; P.Detect.OnDead(); WAIT(10)
          return N()""")
        self.assertEqual(r, 0)

    def test_late_and_stale_recap(self):
        r = self.run_("""
          DIE(A, "Mordak Vale")
          -- the next death: the old recap is still there at first, the new one comes after 1.5 seconds
          P.Detect.OnDead(); WAIT(1.5); local before = P.DB().people[A].lost
          BLOW(C2, "Elira Dawn"); WAIT(10)
          -- a death by nobody: the recap stays the old one
          P.Detect.OnDead(); WAIT(10)
          return before, P.DB().people[A].lost, P.DB().people[C2].lost""")
        self.assertEqual(r, (1, 1, 1))

    def test_killing_blow_of_several(self):
        r = self.run_("""
          DIE(A, "Mordak Vale")
          RID = RID + 1
          RECAP = { { sourceGUID = A, amount = 5, timestamp = NOW - 3, overkill = 0 }, { sourceGUID = C2, sourceName = "Elira Dawn", amount = 9, overkill = 4, timestamp = NOW - 1 },
            { sourceGUID = A, amount = 7, timestamp = NOW, overkill = -1 } }
          P.Detect.OnDead(); WAIT(10)
          return P.DB().people[C2].lost, P.DB().people[A].lost""")
        self.assertEqual(r, (1, 1))

    def test_pets(self):
        r = self.run_("""
          UNITS.nameplate4, UNITS.nameplate4pet = VALE, { "Felhunter", nil, "Pet-0-9", 60 }
          DIE("Pet-0-9", "Felhunter")
          local known = P.Event(P.DB().people[A].log[1]).flag
          UNITS.nameplate4, UNITS.nameplate4pet = nil, nil
          WAIT(20); RID = RID + 1                                        -- owner out of sight: the only player in the recap
          RECAP = { { sourceGUID = "Pet-0-9", overkill = 5, amount = 1, timestamp = NOW }, { sourceGUID = A, amount = 2, timestamp = NOW - 1 } }
          P.Detect.OnDead(); WAIT(10)
          local guess = P.Event(P.DB().people[A].log[1]).flag
          WAIT(20); RID = RID + 1                                        -- a rogue has no pet; two players: nobody knows
          RECAP = { { sourceGUID = "Pet-0-9", overkill = 5, amount = 3, timestamp = NOW }, { sourceGUID = B2, amount = 2, timestamp = NOW - 1 } }
          P.Detect.OnDead(); WAIT(10)
          RID = RID + 1; RECAP[1].amount = 4; RECAP[3] = { sourceGUID = A, amount = 2, timestamp = NOW }
          P.Detect.OnDead(); WAIT(10)
          return known, guess, P.DB().people[A].lost, N()""")
        self.assertEqual(r, ("p", "?", 2, 1))

    def test_my_kills(self):
        r = self.run_("""
          local K, me = P.Detect.OnPartyKill, "Player-1-00000001"
          UNITS.target = VALE; P.Alerts.Seen("target"); UNITS.target = nil   -- seen before, gone when he dies
          K(me, A); K(me, A)                                                  -- the same kill twice
          WAIT(60); K("Pet-0-1-1-1-1-MINE", A)
          K(MATE, C2); K(me, "Creature-0-1"); K(SECRET, C2); K(me, SECRET); K(me, me)
          local p = P.DB().people[A]
          return p.won, p.lost, p.name, P.Event(p.log[1]).flag, P.Event(p.log[2]).lv, N()""")
        self.assertEqual(r, (2, 0, "Mordak Vale", "p", 60, 1))

    def test_duels(self):
        r = self.run_("""
          local D, K, me = P.Detect, P.Detect.OnPartyKill, "Player-1-00000001"
          D.DuelStart("Mordak Vale"); D.DuelStart(nil, nil, true)
          DIE(A, "Mordak Vale"); K(me, A)
          local during = N()
          DIE(C2, "Elira Dawn")                       -- somebody else during the duel counts
          local other = P.DB().people[C2].lost
          D.DuelEnd(); WAIT(5); K(me, A); local after = P.DB().people[A]
          WAIT(40); K(me, A)
          local later = P.DB().people[A].won
          -- to the death, known by GUID: the namesake counts
          D.DuelStart("Mordak", A); K(me, B2); K(me, A)
          D._reset(); D.DuelStart(nil, nil, true)     -- the opponent is unknown: nobody counts
          WAIT(30); K(me, C2)
          return during, other, after, later, P.DB().people[B2].won, P.DB().people[A].won, P.DB().people[C2].won""")
        self.assertEqual(r, (0, 1, None, 1, 1, 1, 0))

    def test_namesakes(self):
        r = self.run_("""
          DIE(A, "Mordak"); WAIT(60); DIE(B2, "Mordak")
          local n = N()
          P.Add("w", { name = "Elira" }, { t = NOW })           -- a first name without a GUID finds nobody
          local none = LOOK("target", { "Elira", "Dawn", C2, 60, "WARRIOR" })
          P.Add("w", { name = "Elira Dawn" }, { t = NOW })      -- the full name does, and the entry takes the GUID
          local hit = P.Alerts.Seen("target")
          return n, none, hit, P.DB().people[C2].won, P.DB().people["n:elira dawn"]""")
        self.assertEqual(r, (2, None, True, 1, None))

    # ganking --------------------------------------------------------------------------------------------------------------
    def gank(self, *times):
        t = "{" + ",".join(map(str, times)) + "}"
        return self.run_("for _, s in ipairs(" + t + """) do P.Add("k", { guid = A, name = "Mordak Vale" }, { t = 1800000000 + s }) end
          local p = P.DB().people[A]
          return p.gk and p.gk - 1800000000 or nil""")

    def test_three_kills_are_not_ganking(self):
        self.assertIsNone(self.gank(0, 100, 200))

    def test_four_kills_at_600_seconds(self):
        self.assertEqual(self.gank(0, 100, 200, 600), 600)

    def test_four_kills_at_601_seconds(self):
        self.assertIsNone(self.gank(0, 100, 200, 601))

    def test_gank_warning_ends_the_mark_stays(self):
        r = self.run_("""
          for i = 1, 4 do DIE(A, "Mordak Vale"); WAIT(60) end
          local p = P.DB().people[A]
          local red, text = SHOWN[#SHOWN][3], #SHOWN
          local live = P.Ganking(p)
          WAIT(1800)
          LOOK("target", VALE)
          return red, text, live, P.Ganking(p), p.gk ~= nil, SHOWN[#SHOWN][3], SHOWN[#SHOWN][2]""")
        self.assertEqual(r[:5], (True, 1, True, False, True))
        self.assertFalse(r[5])
        self.assertIn("killed you 4x", r[6])

    # warnings -------------------------------------------------------------------------------------------------------------
    def test_warning_and_throttle(self):
        r = self.run_("""
          DIE(A, "Mordak Vale"); P.Add("w", { guid = A }, { t = NOW })
          local first = LOOK("mouseover", VALE)
          local again = LOOK("target", VALE)
          WAIT(100); local soon = LOOK("focus", VALE)
          WAIT(250); local later = LOOK("mouseover", VALE)
          local stare = 0
          for i = 1, 40 do WAIT(10); if LOOK("mouseover", VALE) then stare = stare + 1 end end
          local stranger = LOOK("target", THORN)
          return first, again, soon, later, stare, stranger, #SHOWN, #SOUNDS, SHOWN[1][1], SHOWN[1][2]""")
        self.assertEqual(r[:8], (True, None, None, True, 0, None, 2, 2))
        self.assertIn("Mordak Vale", r[8])
        self.assertIn("60", r[8])
        self.assertIn("killed you 1x, you killed them 1x, last 0 min ago", r[9])

    def test_warnings_by_place_and_switch(self):
        r = self.run_("""
          DIE(A, "Mordak Vale")
          local s, A2 = P.Settings(), P.Alerts
          local function look(kind) A2._reset(); KIND = kind; return LOOK("target", VALE) or false end
          local bg, arena, world = look("pvp"), look("arena"), look("none")
          s.bg = false; local bgOff = look("pvp"); s.bg = true
          s.sound = false; local n = #SOUNDS; look("none"); local quiet = #SOUNDS == n
          s.alert = false; local off = look("none"); s.alert = true
          return bg, arena, world, bgOff, quiet, off""")
        self.assertEqual(r, (True, False, True, False, True, False))

    def test_hidden_units_do_not_break_the_look(self):
        r = self.run_("""
          DIE(A, "Mordak Vale")
          local a = LOOK("target", { SECRET, SECRET, SECRET, SECRET, SECRET })
          local b = LOOK("target", { SECRET, SECRET, A, SECRET, SECRET })
          return a, b, P.DB().people[A].name""")
        self.assertEqual(r, (None, True, "Mordak Vale"))

    # limits ---------------------------------------------------------------------------------------------------------------
    def test_events_are_capped_totals_stay(self):
        r = self.run_("""
          for i = 1, 100 do P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW - i * 5000 }) end
          for i = 1, 20 do P.Add("w", { guid = A }, { t = NOW + i * 5000 }) end
          local p = P.DB().people[A]
          local sorted = true
          for i = 2, #p.log do if P.Event(p.log[i]).t > P.Event(p.log[i - 1]).t then sorted = false end end
          return #p.log, p.lost, p.won, sorted, P.DB().tot.lost""")
        self.assertEqual(r, (30, 100, 20, True, 100))

    def test_people_are_capped(self):
        r = self.run_("""
          P.MAX_PEOPLE = 50
          for i = 1, 80 do P.Add("w", { guid = "Player-9-" .. i }, { t = NOW + i * 100 }) end
          return N(), P.Count(), P.DB().people["Player-9-1"], P.DB().people["Player-9-80"] ~= nil, P.DB().tot.won""")
        self.assertEqual(r, (50, 50, None, True, 80))

    # sharing --------------------------------------------------------------------------------------------------------------
    NET = """
      SENT, ESS = {}, {}
      IsInGuild = function() return true end
      C_ChatInfo = { SendAddonMessage = function(p, t, c, to) local s = p .. " " .. c .. " " .. t .. (to and (" >" .. to) or "")
        if p == "EssPvP" then ESS[#ESS + 1] = s else SENT[#SENT + 1] = s end; return 0 end }
      function WHISPER(p, text, from) S.OnMessage(p, text, "WHISPER", from) end
      FRIENDS = {}
      C_FriendList = { GetNumFriends = function() return #FRIENDS end, GetFriendInfoByIndex = function(i) return FRIENDS[i] end }
      S = P.Share
      function IN(text, from) S.OnMessage("DeathNote", text, "GUILD", from or "Annika Reed") end
      function K(key, t, victim, kind) return table.concat({ "1", kind or "K", key, "", "ROGUE", "60", "", tostring(t), victim or "Annika Reed" }, "\\t") end
      function HEARD() local n = 0; for _ in pairs(P.DB().heard) do n = n + 1 end return n end
    """

    def test_a_death_is_told_without_the_place(self):
        r = self.run_(self.NET + """
          UNITS.target = VALE
          DIE(A, "Mordak Vale")
          P.Settings().share = false; WAIT(60); DIE(A, "Mordak Vale")
          P.Settings().share = true; WAIT(60); DIE(A, "Mordak Vale")
          return #SENT, SENT[1]""")
        self.assertEqual(r, (2, "DeathNote GUILD 1\tK\tMordak-Vale\t\tWARLOCK\t60\t\t1800000000\tTester Prime"))

    def test_messages_wait_out_combat_and_battlegrounds(self):
        r = self.run_(self.NET + """
          local fight = true
          InCombatLockdown = function() return fight end
          DIE(A, "Mordak Vale"); local a = #SENT
          fight = false; KIND = "pvp"; WAIT(60); local b = #SENT
          KIND = "none"; WAIT(60)
          return a, b, #SENT""")
        self.assertEqual(r, (0, 0, 1))

    def test_an_answer_has_only_my_own_sure_deaths(self):
        r = self.run_(self.NET + """
          UNITS.target = VALE
          IN(K("Zed-Moor", NOW))                                                     -- somebody's report: never passed on
          P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW - 100, me = "Tester Prime" })
          P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW - 200, me = "Tester Prime", flag = "?" })
          P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW - 300, me = "Other Char" })
          P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW - 90000, me = "Tester Prime" })
          P.Add("w", { guid = A, name = "Mordak Vale" }, { t = NOW - 400, me = "Tester Prime" })
          P.Add("k", { guid = C2, name = "Elira" }, { t = NOW - 50, me = "Tester Prime" })     -- no surname: can not be said
          local since = NOW - 86400
          IN("1\\tH\\t" .. since .. "\\t1.9.0"); WAIT(20)
          local n = #SENT
          IN("1\\tH\\t" .. since .. "\\t1.9.0"); WAIT(20)                              -- asked again at once
          return n, #SENT, SENT[1]:match("1\\t(%a)\\t([^\\t]+)")""")
        self.assertEqual(r, (1, 1, "R", "Mordak-Vale"))

    def test_hello(self):
        r = self.run_(self.NET + """
          S.Hello(); S.Hello(); WAIT(20)
          local n, first = #SENT, SENT[1]
          WAIT(700); P.Settings().receive = false; S.Hello(); WAIT(5)
          return n, first, #SENT""")
        self.assertEqual((r[0], r[2]), (1, 1))
        self.assertRegex(r[1], r"^DeathNote GUILD 1\tH\t\d+\t0$")

    def test_reports_are_kept_apart(self):
        r = self.run_(self.NET + """
          IN(K("Mordak-Vale", NOW - 10)); IN(K("Mordak-Vale", NOW - 10, nil, "R")); IN(K("Mordak-Vale", NOW - 5))
          local h = P.DB().heard["Mordak-Vale"]
          local _, all = S.Reports(h)
          return all, h.c, h.lv, N(), LOOK("target", VALE), S.About("Mordak Vale") == h, S.About("Mordak")""")
        self.assertEqual(r, (2, "ROGUE", 60, 0, None, True, None))

    def test_senders_speak_only_for_themselves(self):
        r = self.run_(self.NET + """
          IN(K("Zed-Moor", NOW, "Someone Else")); IN(K("Zed-Moor", NOW, "Annika Stone")); local a = HEARD()
          IN(K("Zed-Moor", NOW, "Tester Prime"), "Tester Prime")                       -- my own echo
          IN(K("Tester-Prime", NOW))                                                    -- me as somebody's killer
          local b = HEARD()
          -- the client gives first names only: the guild's roster knows the surname
          GetNumGuildMembers = function() return 1 end; GetGuildRosterInfo = function() return "Annika Reed-Realm" end
          CLOCK = CLOCK + 100
          IN(K("Zed-Moor", NOW, "Annika Stone"), "Annika-Realm"); IN(K("Zed-Moor", NOW, "Berta Lund"), "Berta-Realm"); local c = HEARD()
          IN(K("Zed-Moor", NOW), "Annika-Realm")
          P.Settings().receive = false; IN(K("Yan-Moor", NOW))
          return a, b, c, HEARD()""")
        self.assertEqual(r, (0, 0, 0, 1))

    def test_malformed_messages(self):
        r = self.run_(self.NET + r"""
          local t = tostring(NOW)
          local bad = { "", "1", "1\tK", "2\tK\tA-B\t\tROGUE\t60\t\t" .. t .. "\tAnnika Reed", K("NoSurname", NOW), K("-Moor", NOW), K("A b-Moor", NOW),
            K("Zed-Moor", NOW + 9999), K("Zed-Moor", NOW - 200 * 86400), K("Zed-Moor", "nan"), K("Zed-Moor", "-5"), K("Zed-Moor", "1e9"),
            K("Zed%zz-Moor", NOW), K("Zed%7Cc-Moor", NOW), K("Zed|cffff0000-Moor", NOW), K("Zed%0A-Moor", NOW), K("Zed-" .. ("x"):rep(80), NOW),
            K("Zed-Moor", NOW) .. "\textra", K("Zed-Moor", NOW) .. ("y"):rep(300), (K("Zed-Moor", NOW):gsub("ROGUE", "rogue")),
            (K("Zed-Moor", NOW):gsub("\t60\t", "\t101\t")), (K("Zed-Moor", NOW):gsub("\t60\t", "\tx\t")), ("\t"):rep(200), "1\tH\tx\t1", "1\tH\t5",
            "1\tL\tZed-Moor\t" .. t .. "\tAnnika Reed\t1\t2\t3", "1\tK\t" .. ("\t"):rep(40) }
          for _, m in ipairs(bad) do IN(m) end
          S.OnMessage("DeathNote", 5, "GUILD", "Annika Reed"); S.OnMessage("DeathNote", nil, "GUILD", nil); S.OnMessage(SECRET, SECRET, SECRET, SECRET)
          S.OnMessage("DeathNote", K("Zed-Moor", NOW), "WHISPER", "Annika Reed"); S.OnMessage("Other", K("Zed-Moor", NOW), "GUILD", "Annika Reed")
          S.OnMessage("DeathNote", K("Zed-Moor", NOW), "GUILD", ("z"):rep(100))
          local n = HEARD()
          IN(K("Zed-Moor", NOW))                                                       -- the well-formed one is taken
          return n, HEARD()""")
        self.assertEqual(r, (0, 1))

    FRIEND = NET + """
      FRIENDS = { { name = "Dora Falk", connected = true, guid = "Player-1-000000AA" }, { name = "Emil", connected = false } }
      function W(char, key, t) return table.concat({ "1", "W", char, key, "MAGE", "44", tostring(t) }, "\\t") end
    """

    def test_a_friend_is_greeted_and_told(self):
        r = self.run_(self.FRIEND + """
          UNITS.target = VALE
          P.Mates.Greet(); P.Mates.Greet(); WAIT(20)
          local hello, book, n = ESS[1], SENT[1], #ESS + #SENT
          WHISPER("EssPvP", "1\\tT\\tDora Falk\\t7\\t9\\t" .. NOW, "Dora Falk")
          WHISPER("EssPvP", W("Dora Falk", "Zed-Moor", NOW - 50), "Dora Falk")
          SENT, ESS = {}, {}
          P.Detect.OnPartyKill("Player-1-00000001", A); WAIT(20)
          local kill = {}
          for _, s in ipairs(ESS) do kill[#kill + 1] = s:match("^%S+ (%S+) 1\\t(%a)") .. (s:match(" >(.+)$") or "") end
          local row = P.Mates.List()[1]
          FRIENDS[1].connected = false; WAIT(10); ESS = {}
          P.Detect.OnPartyKill("Player-1-00000001", C2); WAIT(20)
          local off = 0
          for _, s in ipairs(ESS) do if s:find("WHISPER") then off = off + 1 end end
          return hello, book, n, table.concat(kill, ","), row.name, row.lost, row.won, row.m.kills["Zed Moor"].lv, off, P.Mates.Kind("Dora Falk", row.m)""")
        self.assertRegex(r[0], r"^EssPvP WHISPER 1\tH\t\d+ >Dora Falk$")
        self.assertRegex(r[1], r"^DeathNote WHISPER 1\tH\t\d+\t0\tPlayer-1-00000001 >Dora Falk$")
        self.assertEqual(r[2:], (2, "GUILD,WHISPERDora Falk,GUILD,WHISPERDora Falk", "Dora Falk", 7, 9, 44, 0, "friend"))

    def test_whispers_of_strangers_and_for_others_are_dropped(self):
        r = self.run_(self.FRIEND + """
          WHISPER("EssPvP", W("Some Body", "Zed-Moor", NOW), "Some Body"); WHISPER("DeathNote", K("Zed-Moor", NOW, "Some Body"), "Some Body")
          WHISPER("EssPvP", W("Annika Reed", "Zed-Moor", NOW), "Dora Falk"); WHISPER("DeathNote", K("Zed-Moor", NOW), "Dora Falk")
          WHISPER("EssPvP", W("Dora Falk", "Zed", NOW), "Dora Falk"); WHISPER("EssPvP", W("Dora Falk", "Zed-Moor", NOW + 9999), "Dora Falk")
          local bad = #P.Mates.List()
          P.Settings().friends = false; WHISPER("DeathNote", K("Zed-Moor", NOW, "Dora Falk"), "Dora Falk"); local off = #P.Mates.List()
          P.Settings().friends = true; WHISPER("DeathNote", K("Zed-Moor", NOW, "Dora Falk"), "Dora Falk-Realm")
          return bad, off, #P.Mates.List(), HEARD()""")
        self.assertEqual(r, (0, 0, 1, 1))

    def test_an_answer_with_my_kills(self):
        r = self.run_(self.FRIEND + """
          P.Add("w", { guid = A, name = "Mordak Vale", class = "WARLOCK", level = 60 }, { t = NOW - 100, me = "Tester Prime" })
          P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW - 200, me = "Tester Prime" })
          S.OnMessage("EssPvP", "1\\tH\\t0", "GUILD", "Annika Reed"); WAIT(20); local a = table.concat(ESS, "|")
          ESS = {}; WHISPER("DeathNote", "1\\tH\\t0\\t1.9.0\\tPlayer-1-000000AA", "Dora Falk"); WAIT(20)
          return a, #ESS, #SENT, SENT[1]:match("1\\t(%a)"), SENT[2]:match("WHISPER 1\\t(%a)")""")
        self.assertEqual(r, ("EssPvP GUILD 1\tT\tTester Prime\t1\t1\t%d|EssPvP GUILD 1\tW\tTester Prime\tMordak-Vale\tWARLOCK\t60\t1799999900"
                             % int(r[0].split("\t")[5].split("|")[0]), 0, 2, "H", "R"))

    def test_a_new_member_is_asked_for_older_fights_once(self):
        r = self.run_(self.NET + """
          for i = 1, 30 do
            S.OnMessage("EssPvP", "1\\tH\\t0", "GUILD", "Annika Reed"); S.OnMessage("EssPvP", "1\\tH\\t0", "GUILD", "Solo"); WAIT(400)
          end
          local n = 0
          for _, s in ipairs(ESS) do if s:find("1\\tH") then n = n + 1 end end
          return n""")
        self.assertEqual(r, 1)

    def test_a_flood_is_limited(self):
        r = self.run_(self.NET + """
          for i = 1, 400 do IN(K("Zed" .. i .. "-Moor", NOW - i)) end
          local one = HEARD()
          for i = 1, 60 do for s = 1, 10 do IN(K("Q" .. s .. "x" .. i .. "-Moor", NOW - i, "Guild Member" .. s), "Guild Member" .. s) end end
          for i = 1, 40 do IN(K("Zed1-Moor", NOW - 1000 - i)) end
          local most = 0
          for _, h in pairs(P.DB().heard) do for _, l in pairs(h.by) do most = math.max(most, #l) end end
          return one, HEARD(), most <= 10""")
        self.assertEqual(r, (40, 400, True))

    def test_messages_match_the_original(self):
        """The wire format, both ways: these texts are what the original Revenge Book (1.9.0) wrote or read without complaint."""
        r = self.run_(self.NET + r"""
          return S.Encode("K", { name = "Mordak Vale", class = "WARLOCK", level = 60, t = NOW, victim = "Tester Prime" }),
            S.Encode("R", { name = "Zoë Arden", t = NOW - 5, victim = "Tester Prime" }),
            P.Mates.BookHello("1799000000", "Player-1-000000AA")""")
        self.assertEqual(r, ("1\tK\tMordak-Vale\t\tWARLOCK\t60\t\t1800000000\tTester Prime",
                             "1\tR\tZoë-Arden\t\t\t0\t\t1799999995\tTester Prime",
                             "1\tH\t1799000000\t0\tPlayer-1-000000AA"))
        r = self.run_(r"""
          local m = S.Decode("1\tV\tMordak-Vale\tAnnika Reed\t1799999000\t0", NOW)
          IN("1\tK\tMordak-Vale\tMordak Vale\tROGUE\t33\tZul'Farrak  100%25\t1800000000\tAnnika Reed")
          local h = P.DB().heard["Mordak-Vale"]
          return m.kind, m.key, m.char, m.t, h.lv, h.by["Annika Reed"][1], S.Decode("1\tH\t1799000000\t1.10.0", NOW).kind""")
        self.assertEqual(r, ("V", "Mordak-Vale", "Annika Reed", 1799999000, 33, 1800000000, "H"))


class LineupTest(unittest.TestCase):
    def test_enemies_and_teammates(self):
        env = Env()
        env.run(GAME)
        env.load("Ess/Sheet.lua")
        env.run("""
          FLT.Ess.Ago = function() return "now" end
          FLT.UI = {}
          DRAWN = 0
          FLT.Ess.TrackerWindow = { New = function() local f = CreateFrame("Frame")
            f.icon, f.title, f.sub = f:CreateTexture(), f:CreateFontString(), f:CreateFontString()
            f.cells = { f:CreateFontString(), f:CreateFontString(), f:CreateFontString() }
            f.Row = function() return { icon = f:CreateTexture(), name = f:CreateFontString(), qty = f:CreateFontString(), val = f:CreateFontString() } end
            f.Finish = function(n) DRAWN = n end; return f end }
          PEOPLE = { ["Annika Reed"] = { note = "good healer", runs = {} }, ["Berta Lund"] = { runs = { {}, {} }, guid = "other" }, ["Cara Holm"] = { runs = {} } }
          FLT.Ess.Roster = { Person = function(k) return PEOPLE[k] end, Group = function()
            return { { key = "Annika Reed", class = "PRIEST", guid = MATE }, { key = "Berta Lund", guid = "g2" }, { key = "Cara Holm" }, { key = "Nobody Known" } } end }""")
        for f in FILES + ("Lineup",):
            env.load("../Essential_PvP/" + f + ".lua")
        env.run(AFTER)
        r = env.run("""
          P.Add("k", { guid = A, name = "Mordak Vale" }, { t = NOW }); P.Add("w", { guid = C2, name = "Elira Dawn" }, { t = NOW })
          P.Add("w", { guid = B2, name = "Mordak" }, { t = NOW })
          SCORES = { { name = "Mordak Vale" }, { name = "Mordak" }, { guid = C2, name = "Elira" }, { guid = MATE, name = "Mordak Vale" } }
          GetNumBattlefieldScores = function() return #SCORES end
          C_PvP = { GetScoreInfo = function(i) return SCORES[i] end }
          local U = P.Lineup
          U.OnEvent("PLAYER_ENTERING_WORLD"); local outside = select(3, U._state())
          KIND = "pvp"; U.OnEvent("PLAYER_ENTERING_WORLD"); U.OnEvent("UPDATE_BATTLEFIELD_SCORE")
          local rows, ne, nm = U.Rows()
          local names = rows[1].p.name .. ", " .. rows[2].p.name .. ", " .. rows[3].mate
          UNITS.nameplate1 = THORN; U.OnEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
          local _, plates = U.Rows()
          local before = N()
          KIND = "none"; U.OnEvent("PLAYER_ENTERING_WORLD")
          local left = #U.Rows()
          P.Settings().lineup = false; KIND = "pvp"; U.OnEvent("PLAYER_ENTERING_WORLD")
          return outside, ne, nm, names, plates, DRAWN, left, select(3, U._state()), before""")
        self.assertEqual(r, (False, 2, 1, "Mordak Vale, Elira Dawn, Annika Reed", 3, 4, 0, False, 3))


class TabTest(unittest.TestCase):
    """In the offline preview: the real window."""

    def game(self, off=()):
        import preview as V
        order = [a for a in V.addon_order() if a not in off]
        with mock.patch.object(V, "addon_order", lambda: order):
            return V.Game([], None, None, (1920, 1080))

    def test_the_tab(self):
        g = self.game()
        r = g.lua.execute("""
          local P = Essential.Ess.PvP
          local now = time()
          for i = 0, 3 do P.Add("k", { guid = "Player-1-0A", name = "Mordak Vale", class = "WARLOCK", level = 60 }, { t = now - 60 - i * 60, zone = "Westfall", mapID = 1436, x = 40, y = 50, my = 58 }) end
          P.Add("w", { guid = "Player-1-0A" }, { t = now - 5000 })
          P.Add("w", { guid = "Player-1-0B", name = "Elira Dawn", class = "WARRIOR", level = 30 }, { t = now - 90000 })
          P.Share.Store({ key = "Zed-Moor", t = now - 60, victim = "Annika Reed", class = "ROGUE" })
          Essential:OpenPanel("esspvp")
          -- three columns (2027-01-01): the kinds in the side list with their counts, the names of the chosen one, the player
          local f, F, S = P._panel, P._pane.fold, P._state
          local function counts() local o = {} for _, k in ipairs({ "lost", "won", "mates", "heard" }) do o[#o + 1] = P._nav[k].count:GetText() end return table.concat(o, ",") end
          local first, n = S.group .. " " .. F.asText("key") .. " " .. tostring(S.sel), counts()
          P._nav.won:GetScript("OnClick")(P._nav.won); local won = S.group .. " " .. F.asText("key")
          P._nav.lost:GetScript("OnClick")(P._nav.lost)
          S.text = "elira"; f:Refresh(); local found = S.group .. " " .. F.asText("key") .. " " .. counts(); S.text = ""
          S.sel, S.group = "r:Zed-Moor", nil; f:Refresh(); local rep = S.group .. " " .. S.sel
          S.sel, S.group = "m:Annika Reed", nil; f:Refresh(); assert(S.sel == "m:Annika Reed" and S.group == "mates")
          S.settings = true; f:Refresh(); S.settings = nil
          P._nav.lost:GetScript("OnClick")(P._nav.lost)
          SlashCmdList.ESSENTIAL("pvp mordak"); local slash = S.group .. " " .. F.asText("key"); P._panel.box:SetText("")
          P.Open("Player-1-0B"); local opened = S.group .. " " .. S.sel
          P.Remove("Player-1-0B", true); P.Changed(); f:Refresh()
          return first, n, won, found, rep, slash, opened, P.DB().tot.won
        """)
        self.assertEqual(r[0], "lost Player-1-0A Player-1-0A")
        self.assertEqual(r[1], "1,2,1,1")
        self.assertEqual(r[2], "won Player-1-0A Player-1-0B")
        self.assertEqual(r[3], "won Player-1-0B ,1,,")
        self.assertEqual(r[4], "heard r:Zed-Moor")
        self.assertEqual(r[5], "lost Player-1-0A")
        self.assertEqual(r[6], "won Player-1-0B")
        self.assertEqual(r[7], 1)
        import json
        self.assertEqual([e["msg"] for e in json.loads(g.state(True))["errors"]], [])

    KILLED = """
      local P, U = Essential.Ess.PvP, { player = { "Tester", "Player-1-01", 58, "MAGE" }, nameplate3 = { "Mordak Vale", "Player-1-0A", 60, "WARLOCK" } }
      G = "Player-1-0A"; UNIT = U
      UnitGUID = function(u) return U[u] and U[u][2] end
      UnitName = function(u) return U[u] and U[u][1] end; UnitNameUnmodified = UnitName
      UnitLevel = function(u) return U[u] and U[u][3] end
      UnitClass = function(u) return U[u] and U[u][4], U[u] and U[u][4] end
      UnitRace = function(u) return U[u] and "Undead", "Scourge", 5 end
      UnitCanAttack = function(_, u) return U[u] ~= nil and u ~= "player" end
      UnitHealth = function() return 1480 end; UnitHealthMax = function() return 4350 end
      UnitPVPRank = function() return 9 end; GetPVPRankInfo = function() return "Blood Guard" end
      GetGuildInfo = function(u) if U[u] then return "Night Shift", "Officer" end end
      IsInInstance = function() return false, KIND or "none" end
      GetRealZoneText = function() return "Westfall" end; GetSubZoneText = function() return "Sentinel Hill" end
      C_Spell = C_Spell or {}; C_Spell.GetSpellTexture = function() return 136197 end
      ALIVE = false; UnitIsDeadOrGhost = function() return not ALIVE end
      TIMERS = {}; C_Timer.After = function(_, fn) TIMERS[#TIMERS + 1] = fn end
      local n = 0
      C_DeathRecap = { GetRecapEvents = function() return RECAP end, GetRecapLink = function() return "|Hdeath:" .. n .. "|h" end }
      function DIE(gone)
        n = n + 1
        local now = time()
        RECAP = { { sourceGUID = G, sourceName = "Mordak Vale", event = "SPELL_DAMAGE", spellId = 11661, spellName = "Shadow Bolt", amount = 812, overkill = 120, critical = true, timestamp = now },
          { sourceGUID = G, amount = 344, spellName = "Corruption", spellId = 1, timestamp = now - 1 }, { sourceGUID = "Player-1-0B", sourceName = "Elira Dawn", amount = 90, timestamp = now - 2 } }
        TIMERS = {}
        P.Detect._reset(); P.Detect.OnDead()
        if gone then U.nameplate3 = nil end
        local t = TIMERS; for _, fn in ipairs(t) do fn() end
      end
    """

    def errors(self, g):
        import json
        return [e["msg"] for e in json.loads(g.state(True))["errors"]]

    def test_the_killer_card(self):
        g = self.game()
        r = g.lua.execute(self.KILLED + """
          DIE(true) -- the killer is out of sight when the recap comes: known from the moment of death
          local f = P.Killer._frame
          local function T(x) return (x:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "" end
          local out = { f:IsShown(), T(f.title), T(f.name), T(f.who), T(f.guild), T(f.rank), T(f.blow), T(f.help) }
          for i = 1, 4 do out[#out + 1] = T(f.box[i].value) .. " " .. T(f.box[i].note) end
          out[#out + 1] = f.class:IsShown()
          return table.concat({ tostring(out[1]), unpack(out, 2, 12) }, "|") .. "|" .. tostring(out[13])""")
        self.assertEqual(r.split("|"), ["true", "YOU WERE KILLED BY", "Mordak Vale", "Level 60 Undead Warlock", "<Night Shift>  Officer", "Blood Guard",
                                        "Killing blow: Shadow Bolt  812 critical  (120 overkill)", "Helped by Elira Dawn",
                                        "60 2 above you", "35% of 4,350", "1156 last 2 hits", "1 / 0 first time", "true"])
        self.assertEqual(self.errors(g), [])

    def test_the_killer_card_comes_and_goes(self):
        g = self.game()
        r = g.lua.execute(self.KILLED + """
          local s = P.Settings()
          s.killer = false; DIE(); local off = P.Killer._frame == nil; s.killer = true
          KIND = "pvp"; DIE(); local bg = P.Killer._frame == nil; KIND = nil
          P.DB().people = {}; P.Detect._reset()
          DIE(); local f = P.Killer._frame
          local ev = {}; local model = f.model:IsShown()
          f:Hide(); P.Killer.Show(P.DB().people[G], G); local byHand = f:IsShown() and not f.blow:IsShown()
          -- hidden values: the card still opens
          UnitHealth = function() error("no") end; UnitRace, UnitPVPRank, GetGuildInfo = nil, nil, nil
          P.DB().people = {}; DIE()
          return off, bg, model, byHand, f:IsShown(), f.box[2].value:GetText()""")
        self.assertEqual(r[:2], (True, True))
        self.assertEqual(r[3:], (True, True, "-"))
        self.assertEqual(self.errors(g), [])

    def test_module_off(self):
        g = self.game(off=("Essential_PvP",))
        r = g.lua.execute("""
          SlashCmdList.ESSENTIAL("pvp")
          local tab = false
          for _, s in ipairs(Essential.UI.panels) do if s.key == "esspvp" then tab = true end end
          return Essential.Ess.PvP, tab, EssPvPDB""")
        self.assertEqual(r, (None, False, None))
        import json
        self.assertEqual([e["msg"] for e in json.loads(g.state(True))["errors"]], [])


if __name__ == "__main__":
    unittest.main()
