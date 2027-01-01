"""Layers (addons/Essential/Ess/Layers.lua): several clients, one guild channel."""
import os
import sys
import unittest

from lupa.lua51 import LuaRuntime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402

STUBS = r"""
CLOCK, TIMERS, SENT, INVITED, GUIDS, GROUP, FIGHT, INSIDE = 1000, {}, {}, {}, {}, false, false, false
function GetTime() return CLOCK end
C_Timer = { After = function(s, f) TIMERS[#TIMERS + 1] = { CLOCK + s, f } end }
C_ChatInfo = { SendAddonMessage = function(_, t, c) SENT[#SENT + 1] = { t, c }; return 0 end }
C_Map = { GetBestMapForUnit = function() return 1423 end }
C_PartyInfo = { InviteUnit = function(n) INVITED[#INVITED + 1] = n end, LeaveParty = function() GROUP = false end }
function IsInGuild() return true end
function IsInGroup() return GROUP end
function IsInRaid() return false end
function IsInInstance() return INSIDE end
function InCombatLockdown() return FIGHT end
function UnitGUID(u) return GUIDS[u] end
function UnitPlayerControlled() return false end
function UnitIsGroupLeader() return true end
function GetNumGroupMembers() return 2 end
local made
function CreateFrame() made = { RegisterEvent = function() end, SetScript = function(_, _, f) HANDLER = f end }; return made end
local saved = {}
FLT = { Ess = { Sub = function(k, d) saved[k] = saved[k] or d; return saved[k] end }, SafeCall = function(_, f, ...) return f(...) end }
function EVENT(...) HANDLER(nil, ...) end
function NPC(server, cont) GUIDS.target = "Creature-0-" .. server .. "-" .. (cont or 0) .. "-150477-1234-000012ABCD"; EVENT("PLAYER_TARGET_CHANGED") end
"""


class Client:
    def __init__(self, name, layer, helps=True, cont=0):
        self.name, self.lua = name, LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(STUBS)
        self.lua.execute("math.randomseed(%d)" % (sum(map(ord, name)) * 7919))
        with open(os.path.join(ROOT, "addons", "Essential", "Ess", "Layers.lua"), encoding="utf-8") as h:
            self.lua.eval("function(s) assert(loadstring(s))('Essential', FLT) end")(h.read())
        self.lua.execute("Y = FLT.Ess.Layers")
        if layer:
            self.lua.execute("NPC(%d, %d)" % (layer, cont))
        if helps:
            self.lua.execute("Y.Settings().help = true")

    def __call__(self, code):
        return self.lua.eval(code)

    def run(self, code):
        self.lua.execute(code)


def world(clients, secs):
    """Lets the time pass: timers fire, and every message reaches everybody."""
    for _ in range(int(secs * 10)):
        for c in clients:
            c.run("""CLOCK = CLOCK + 0.1
              for i = #TIMERS, 1, -1 do local t = TIMERS[i]; if t[1] <= CLOCK then table.remove(TIMERS, i); t[2]() end end""")
        for c in clients:
            out = [tuple(m.values()) for m in c("SENT").values()]
            c.run("SENT = {}")
            for text, channel in out:
                for other in clients:
                    other.lua.globals().EVENT("CHAT_MSG_ADDON", "EssLayer", text, channel, c.name + "-Realm")


def invited(c):
    return list(c("INVITED").values())


class LayersTest(unittest.TestCase):
    def test_a_swap(self):
        me, far, same = Client("Ann Smith", 100, False), Client("Bo Reed", 200), Client("Cy Low", 100)
        me.run("Y.Ask()")
        self.assertEqual(me("Y.State()")[0], "asking")
        world([me, far, same], 5)
        self.assertEqual(invited(far), ["Ann Smith-Realm"])
        self.assertEqual(invited(same), []) # on my own layer
        me.run('EVENT("PARTY_INVITE_REQUEST", "Bo Reed")')
        self.assertEqual(me("Y.State()")[0], "invite")
        me.run('GROUP = true; EVENT("GROUP_ROSTER_UPDATE"); NPC(100)')
        self.assertEqual(me("Y.State()")[0], "joined")
        me.run("NPC(200)")
        self.assertEqual(me("Y.State()")[0], "moved")
        me.run('Y.Leave(); EVENT("GROUP_ROSTER_UPDATE")')
        self.assertIsNone(me("Y.State()")[0])

    def test_only_one_of_many_invites_and_the_next_one_steps_in(self):
        me = Client("Ann Smith", 100, False)
        helpers = [Client(n, 200 + i) for i, n in enumerate(("Bo Reed", "Cy Low", "Di Moss", "Ed Fox", "Fay Hill"))]
        me.run("Y.Ask()")
        world([me] + helpers, 5)
        self.assertEqual(sum(len(invited(h)) for h in helpers), 1)
        world([me] + helpers, 10) # the invite never came
        self.assertEqual(sum(len(invited(h)) for h in helpers), 2)
        self.assertEqual(max(len(invited(h)) for h in helpers), 1)

    def test_nobody_is_invited_by_somebody_who_can_not_or_does_not_want_to(self):
        for name, code in (("off", "Y.SetHelp(false)"), ("fight", "FIGHT = true"), ("dungeon", "INSIDE = true"), ("asks", "Y.Ask()"),
                           ("continent", "NPC(200, 1)"), ("old", "CLOCK = CLOCK + 700"), ("raid", "function IsInRaid() return true end")):
            me, other = Client("Ann Smith", 100, False), Client("Bo Reed", 200)
            other.run(code)
            me.run("Y.Ask()")
            world([me, other], 9)
            self.assertEqual(invited(other), [], name)
            self.assertIsNone(me("Y.State()")[0], name)
            self.assertIn("No guild member", me("Y.State()")[1])

    def test_who_is_there(self):
        me, b, c, off = Client("Ann Smith", 100, False), Client("Bo Reed", 200), Client("Cy Low", 100), Client("Di Moss", 300, False)
        me.run("Y.Who()")
        world([me, b, c, off], 4)
        got = [(p["name"], p["layer"], p["can"]) for p in me("Y.People()").values()]
        self.assertEqual(got, [("Bo Reed", "200", True), ("Cy Low", "100", False)])

    def test_asking_needs_a_layer_and_no_group(self):
        for code in ("GROUP = true", "FIGHT = true", "INSIDE = true", 'EVENT("PLAYER_ENTERING_WORLD")', "function IsInGuild() return false end"):
            me = Client("Ann Smith", 100, False)
            me.run(code)
            self.assertFalse(me("Y.Ask()"), code)
            self.assertEqual(len(me("SENT")), 0)

    def test_garbage_is_ignored(self):
        me = Client("Ann Smith", 100)
        for t in ("", "1", "1\tA", "1\tA\tabc\tx\t1\t0", "2\tW\tabc", "1\tT\tabc\tdef", "1\tO\tabc\tdef", "1\tS\tabc\t1\t2\t3\t7", "1\tZ\ta", "x" * 300):
            me.lua.globals().EVENT("CHAT_MSG_ADDON", "EssLayer", t, "GUILD", "Bo Reed")
        me.lua.globals().EVENT("CHAT_MSG_ADDON", "EssLayer", "1\tW\tabc", "WHISPER", "Bo Reed")
        me.run("for _, t in ipairs(TIMERS) do t[2]() end")
        self.assertEqual((invited(me), len(me("SENT")), len(me("Y.People()"))), ([], 0, 0))
        self.assertIsNone(me("Y.Parse('Pet-0-100-0-150477-1234-000012ABCD')"))
        self.assertIsNone(me("Y.Parse('Player-100-0001')"))

    def test_the_dialog_in_every_look(self):
        for look in ("ember", "grove", "onyx", "classic"):
            g = P.Game([], None, 'OneForAllDB = { window = { look = "%s" }, qol = { infoBar = true, infoBarItems = { "clock" } } }' % look, (1920, 1080))
            r = g.lua.execute("""
              local E = Essential; local Y, bar = E.Ess.Layers, OneForAllDB.qol.infoBarItems
              IsInGuild = function() return true end
              local ran; SlashCmdList.LAYERSWAP = function(c) ran = c end; PV.loaded.LayerSwap = true
              SlashCmdList.ESSENTIAL("layer"); PV.Tick(0.1)
              local f = Y._frame
              local off = f.go:IsEnabled()
              UnitGUID = function() return "Creature-0-100-0-150477-1234-000012ABCD" end; Y.See("target")
              local on = f.go:IsEnabled()
              f.go:GetScript("OnClick")(f.go)
              local phase = Y.State()
              f.lsGuild:GetScript("OnClick")(f.lsGuild)
              OneForAll_Binding("layers")
              return off, on, phase, ran, f:IsShown(), table.concat(bar, ",")""")
            self.assertEqual(r, (False, True, "asking", "guild", False, "clock,layer"), look)


if __name__ == "__main__":
    unittest.main()
