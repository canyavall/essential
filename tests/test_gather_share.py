"""Gathering spots shared with the guild and the group (Essential_Gathering/Ess/GatherShare.lua): several clients, one guild channel."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_gather import make_env  # noqa: E402

SETUP = r"""
SENT, TIMERS, GUILD, PARTY, RESULT = {}, {}, true, false, 0
C_ChatInfo = { SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = { p, t, c }; return RESULT end, RegisterAddonMessagePrefix = function() end }
C_Timer = { After = function(s, f) TIMERS[#TIMERS + 1] = { CLOCK + s, f } end }
IsInGuild = function() return GUILD end
IsInGroup = function() return PARTY end
IsInRaid = function() return false end
IsInInstance = function() return INSIDE or false end
InCombatLockdown = function() return FIGHT or false end
GetLocale = function() return LOCALE or "enUS" end
C_Map.GetMapInfo = function(id) if id == 1451 or id == 1452 then return { name = "Silithus", mapType = 3 } elseif id == 947 then return { name = "Azeroth", mapType = 1 } end end
C_Map.GetBestMapForUnit = function() return 1451 end
C_Map.GetPlayerMapPosition = function() return { GetXY = function() return 0.5, 0.5 end } end
-- lets the time pass: every timer due in the next secs, in order
function PASS(secs)
  local stop = CLOCK + secs
  while true do
    local best
    for i, t in ipairs(TIMERS) do if t[1] <= stop and (not best or t[1] < TIMERS[best][1]) then best = i end end
    if not best then break end
    local t = table.remove(TIMERS, best)
    CLOCK = math.max(CLOCK, t[1]); t[2]()
  end
  CLOCK = stop
end
"""


def client(on=True):
    env = make_env()
    env.run(SETUP)
    env.load("Ess/GatherAlert.lua")
    env.load("Ess/GatherShare.lua")
    env.run("TIMERS = {}; FLT.Ess.GatherShare.Settings().on = %s" % ("true" if on else "false"))
    return env


def sent(env):
    n = env.run("return #SENT")
    n = n[0] if isinstance(n, tuple) else n
    out = [tuple(env.run("return SENT[%d][1], SENT[%d][2], SENT[%d][3]" % (i, i, i))) for i in range(1, n + 1)]
    env.run("SENT = {}")
    return out


def give(env, messages, who="Ann Smith"):
    for p, t, c in messages:
        env.run('FLT.Ess.GatherShare.OnMessage("%s", "%s", "%s", "%s")' % (p, t.replace("\t", "\\t"), c, who))


class GatherShareTest(unittest.TestCase):
    def test_off_by_default_and_silent(self):
        env = make_env()
        env.run(SETUP)
        env.load("Ess/GatherShare.lua")
        self.assertFalse(env.run("return FLT.Ess.GatherShare.On()"))
        env.run('GATHER("Peacebloom", {}); FLT.Ess.GatherShare.Ask(1451); PASS(60)')
        self.assertEqual(sent(env), [])
        other = client()
        other.run('GATHER("Peacebloom", {}); PASS(5)')
        give(env, sent(other))
        self.assertEqual(env.run("return FLT.Ess.GatherShare.Count()")[0], 0)

    def test_a_pick_shows_on_the_others_map_and_counts_for_nobody_else(self):
        a, b = client(), client()
        a.run('GATHER("Peacebloom", { { 2447, "Peacebloom", 3 } }); PASS(5)')
        m = sent(a)
        self.assertEqual(len(m), 1)
        self.assertEqual(m[0][2], "GUILD")
        self.assertNotIn("2447", m[0][1])
        give(b, m)
        r = b.run("""local G = FLT.Ess.Gather
          local l = G.SpotsOn(1451)
          local s = l[1]
          return #l, s.node, G.SpotKind(s), s.n, math.abs(s.x - 0.5) < 0.001, FLT.Ess.GatherShare.Line(s), next(G.DB().nodes) == nil,
            #G.DB().sessions, next(G.KnownNodes()) == nil""")
        self.assertEqual(tuple(r), (1, "Peacebloom", "herb", 0, True, "Ann Smith picked it 1 min ago (maybe on another layer)", True, 0, True))
        # the own echo is left alone; switched off they are hidden, not lost; a pick there makes it his own
        give(a, m)
        self.assertEqual(a.run("return FLT.Ess.GatherShare.Count()")[0], 0)
        r = b.run("""local G, S = FLT.Ess.Gather, FLT.Ess.GatherShare
          S.Set(false); local off = #G.SpotsOn(1451)
          S.Set(true); local on = #G.SpotsOn(1451)
          GATHER("Peacebloom", {})
          return off, on, #G.SpotsOn(1451), (S.Count()), G.SpotsOn(1451)[1].n""")
        self.assertEqual(tuple(r), (0, 1, 1, 0, 1))

    def test_catching_up_on_a_zone(self):
        a, b = client(), client()
        a.run("""local G = FLT.Ess.Gather
          G.DB().spots[1451] = {}
          for i = 1, 100 do table.insert(G.DB().spots[1451], { x = (i % 10) / 10 + 0.02, y = math.floor(i / 10) / 11 + 0.02, node = i % 2 == 0 and "Dreamfoil" or "Copper Vein", n = 0, k = i % 2 == 0 and "herb" or "mine" }) end
          G.DB().shared[1451] = { { x = 0.99, y = 0.99, node = "Peacebloom", k = "herb", n = 0, who = "Eve" } }""")
        b.run("FLT.Ess.GatherShare.Ask(1451); FLT.Ess.GatherShare.Ask(1451); FLT.Ess.GatherShare.Ask(947); PASS(5)")
        q = sent(b)
        self.assertEqual(len(q), 1)
        give(a, q)
        give(a, q)
        a.run("PASS(60)")
        s = sent(a)
        self.assertEqual(len(s), 4)  # 50 places of each node, 40 in a message
        self.assertTrue(all(len(t) <= 255 for _, t, _ in s))
        give(b, s)
        self.assertEqual(tuple(b.run("return FLT.Ess.GatherShare.Count()")), (100, 1))  # not what Eve told
        give(b, s)
        self.assertEqual(b.run("return FLT.Ess.GatherShare.Count()")[0], 100)
        # b shares only his own: nothing to say. Asked again, a waits five minutes; b does not ask again for six hours
        give(b, q)
        b.run("CLOCK = CLOCK + 3600; FLT.Ess.GatherShare.Ask(1451); PASS(30)")
        self.assertEqual(sent(b), [])
        give(a, q)
        a.run("PASS(120)")
        self.assertEqual(sent(a), [])
        a.run("PASS(300)")
        self.assertEqual(len(sent(a)), 4)

    def test_what_another_one_said_is_not_said_again(self):
        a, b, c = client(), client(), client()
        spots = """FLT.Ess.Gather.DB().spots[1451] = { { x = 0.2, y = 0.2, node = "Dreamfoil", n = 1, k = "herb" } %s }"""
        a.run(spots % "")
        b.run(spots % ', { x = 0.7, y = 0.7, node = "Dreamfoil", n = 1, k = "herb" }')
        c.run("FLT.Ess.GatherShare.Ask(1451); PASS(1)")
        q = sent(c)
        give(a, q)
        give(b, q)
        a.run("PASS(30)")
        first = sent(a)
        give(b, first)
        b.run("PASS(30)")
        second = sent(b)
        self.assertEqual(len(second), 1)
        self.assertEqual(len(second[0][1].split("\t")[7]), 4)  # only the one a did not have
        give(c, first + second)
        self.assertEqual(c.run("return FLT.Ess.GatherShare.Count()")[0], 2)

    def test_another_language_doubles_no_spot(self):
        a, b = client(), client()
        a.run('LOCALE = "deDE"; GATHER("Friedensblume", {}); PASS(5)')
        m = sent(a)
        b.run('GATHER("Peacebloom", {})')
        give(b, m)
        self.assertEqual(b.run("return #FLT.Ess.Gather.SpotsOn(1451)"), 1)

    def test_bad_messages_are_dropped(self):
        env = client()
        ok = "1\tP\tabc\tenUS\t1451\therb\tDreamfoil\tAAAA"
        bad = ["", "x", "1", "1\tP", "1\tQ\tabc\t99", "1\tQ\tabc\tx", ok + "\tx", ok.replace("1451", "77"), ok.replace("herb", "gold"),
               ok.replace("Dreamfoil", "|cffff0000x"), ok.replace("AAAA", "AAA"), ok.replace("AAAA", "AA!A"), ok.replace("AAAA", "A" * 8),
               ok.replace("Dreamfoil", "x" * 61), ok.replace("\tP\t", "\tS\t").replace("AAAA", "A" * 400), "2" + ok[1:]]
        give(env, [("EssGather", t, "GUILD") for t in bad])
        give(env, [("EssGather", ok, "WHISPER"), ("Other", ok, "GUILD")])
        self.assertEqual(env.run("return FLT.Ess.GatherShare.Count()")[0], 0)
        give(env, [("EssGather", ok, "GUILD")])
        self.assertEqual(env.run("return FLT.Ess.GatherShare.Count()")[0], 1)
        # full: no more than MAX_SPOTS of a zone
        env.run("""local S = FLT.Ess.GatherShare
          for i = 0, 999 do S.Take({ map = 1451, kind = "herb", node = "Dreamfoil", locale = "enUS" }, (i % 40) / 40, math.floor(i / 40) / 25, "Eve") end""")
        self.assertEqual(env.run("return FLT.Ess.GatherShare.Count()")[0], 400)

    def test_waits_in_combat_and_tries_again(self):
        env = client()
        env.run('FIGHT = true; PARTY = true; GATHER("Peacebloom", {}); PASS(30)')
        self.assertEqual(sent(env), [])
        env.run("FIGHT = false; RESULT = 3; PASS(11)")
        self.assertEqual(len(sent(env)), 1)
        env.run("RESULT = 0; PASS(30)")
        self.assertEqual([c for _, _, c in sent(env)], ["GUILD", "PARTY"])
        env.run('GUILD, PARTY = false, false; GATHER("Peacebloom", {}); PASS(30)')
        self.assertEqual(sent(env), [])

    def test_an_answer_that_could_not_go_does_not_block_the_zone(self):
        env = client()
        env.run('FLT.Ess.Gather.DB().spots[1451] = { { x = 0.2, y = 0.2, node = "Dreamfoil", n = 1, k = "herb" } }; RESULT = 3')
        q = [("EssGather", "1\tQ\tabc\t1451", "GUILD")]
        give(env, q)
        env.run("PASS(120)")
        self.assertEqual(len(sent(env)), 3)  # three tries, then dropped
        env.run("RESULT = 0")
        give(env, q)
        env.run("PASS(400)")
        self.assertEqual(len(sent(env)), 1)

    def test_tooltip_and_command(self):
        r = client().run("""local S, G = FLT.Ess.GatherShare, FLT.Ess.Gather
          local said = {}
          FLT.Msg = function(t) said[#said + 1] = t end
          S.Take({ map = 1451, kind = "herb", node = "Dreamfoil", locale = "enUS" }, 0.3, 0.3, "Ann")
          local lines = {}
          local tt = { GetOwner = function() return { zone = 1451, coords = 3000300000, title = "Dreamfoil", spot = G.SpotsOn(1451)[1] } end,
            AddLine = function(_, t) lines[#lines + 1] = t end, AddDoubleLine = function() end }
          G.OnPinTooltip(tt)
          S.Slash(""); S.Slash("clear"); S.Slash("off")
          return lines[1], lines[2], said[1], said[2], S.On(), #said""")
        self.assertEqual(tuple(r), ("Never picked here", "Shared by Ann", "Sharing gathering spots is on: 1 spots from 1 players.",
                                    "1 spots shared by others were removed.", False, 3))


class SettingsTest(unittest.TestCase):
    def test_every_modules_switches_are_in_the_settings(self):
        """2026-12-28: Loot sparkles, loaded last, had replaced the rows of all others."""
        sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools", "preview"))
        import preview as P
        g = P.Game([], None, "", (1365, 768))
        names = g.lua.execute("""Essential:OpenPanel("qol"); local t = {}
          for _, o in ipairs(Essential.UI.QoLOptions()) do t[#t + 1] = o.name end return table.concat(t, "\\n")""").split("\n")
        for n in ("Share spots with guild and group", "Nodes on the minimap", "Sound for herbs", "Loot sparkles", "Auction price on items"):
            self.assertEqual(names.count(n), 1, n)


if __name__ == "__main__":
    unittest.main()
