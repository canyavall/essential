"""The battleground timers (Ess/BattleTimers.lua): bases, flags, score, queue."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402

GAME = r"""
CLOCK, KIND, MAP = 1000, "none", 0
time = function() return CLOCK end
GetTime = function() return CLOCK end
IsInInstance = function() return KIND ~= "none", KIND end
GetInstanceInfo = function() return "Somewhere", KIND, 0, "", 15, 0, false, MAP end
POI, BARS, FLAGS, QUEUE = {}, nil, {}, {}
C_AreaPoiInfo = {
  GetAreaPOIForMap = function() local o = {} for id in pairs(POI) do o[#o + 1] = id end return o end,
  GetAreaPOIInfo = function(_, id) return { areaPoiID = id, textureIndex = POI[id] } end,
}
C_UIWidgetManager = {
  GetDoubleStatusBarWidgetVisualizationInfo = function(id) return id == 7467 and BARS and { leftBarValue = BARS[1], rightBarValue = BARS[2], leftBarMax = 2000 } or nil end,
  GetIconAndTextWidgetVisualizationInfo = function(id) local f = FLAGS[id]; return f and { text = f[1] .. "/3", state = f[2] } or nil end,
}
GetMaxBattlefieldID = function() return #QUEUE end
GetBattlefieldStatus = function(i) return QUEUE[i][1], QUEUE[i][2] end
GetBattlefieldTimeWaited = function(i) return QUEUE[i][3] end
GetBattlefieldEstimatedWaitTime = function(i) return QUEUE[i][4] end
GetBattlefieldPortExpiration = function(i) return QUEUE[i][5] end
STANDING = 1000
C_Reputation = { GetFactionDataByID = function(id) return id == 729 and { factionID = 729, currentStanding = STANDING } or nil end }
function GAIN(n) STANDING = STANDING + n; EV("UPDATE_FACTION") end
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = function() end } end }
FLT.SafeCall = function(_, fn, ...) return fn(...) end
OneForAllDB = {}
function GO(kind, map) KIND, MAP = kind, map; FLT.Ess.BattleTimers.OnEvent("PLAYER_ENTERING_WORLD") end
function EV(...) FLT.Ess.BattleTimers.OnEvent(...) end
function WIDGET(id) EV("UPDATE_UI_WIDGET", { widgetID = id }) end
function ROWS() local o = {} for _, r in ipairs(FLT.Ess.BattleTimers.Rows()) do o[#o + 1] = r.name .. (r.side or "") .. " " .. r.val end return table.concat(o, ", ") end
"""


class BattleTimersTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(STUBS)
        self.env.load("Ess/QuestCore.lua")
        self.env.run(GAME)
        self.env.load("Ess/TrackerWindow.lua")
        self.env.load("Ess/BattleTimers.lua")

    def test_bases(self):
        r = self.env.run("""
          POI = { [1] = 39, [2] = 26 }                                -- Stables already under attack by the Horde
          GO("pvp", 529)
          local late = ROWS()
          POI = { [1] = 40, [2] = 27 }; EV("AREA_POIS_UPDATED")       -- the Horde has it; the Alliance takes the Blacksmith
          CLOCK = CLOCK + 20; EV("AREA_POIS_UPDATED"); local going = ROWS()
          POI = { [1] = 40, [2] = 29 }; EV("AREA_POIS_UPDATED"); local other = ROWS()
          POI = { [1] = 40, [2] = 30 }; EV("AREA_POIS_UPDATED")
          local a, h = FLT.Ess.BattleTimers.Held()
          return late, going, other, ROWS(), a, h
        """)
        self.assertEqual(r, ("StablesH ?", "BlacksmithA 0:41", "BlacksmithH 1:01", "", 0, 2))

    def test_score_and_end(self):
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          POI = { [1] = 18, [2] = 23, [3] = 30 }; BARS = { 1000, 1500 }
          GO("pvp", 529)
          local s1, w1 = T.Ends()
          POI = { [1] = 16 }; EV("AREA_POIS_UPDATED")
          return math.floor(s1 + 0.5), w1, T.Ends()
        """)
        # Alliance 2 bases: 1000 / (10/9) = 900 s; Horde 1 base: 500 / (10/12) = 600 s
        self.assertEqual(r[:2], (600, "H"))
        self.assertEqual(len(r), 2 if r[-1] == "H" else 3)

    def test_alterac_valley_by_point(self):
        r = self.env.run("""
          POI = { [1375] = 4 }; GO("none", 0); POI = {[99] = 1}; GO("pvp", 30)
          POI = { [1378] = 12 }; EV("AREA_POIS_UPDATED"); return ROWS()
        """)
        self.assertEqual(r, "Iceblood TowerH 5:01")

    def test_alterac_valley_reputation(self):
        """2027-01-01, user: "the repu each thing gives" - below the timers, and what you really got from the game's lines."""
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          UnitFactionGroup = function() return "Horde" end
          FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
          POI = {}; GO("pvp", 30)
          POI = { [1378] = 12, [1353] = 1 }; EV("AREA_POIS_UPDATED")   -- Horde takes Iceblood Tower, Alliance a bunker
          EV("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Frostwolf Clan increased by 100. (+10.0 bonus)")
          GAIN(100)
          T.Update()
          local f, reps = T._frame(), {}
          for _, row in ipairs(T.Rows()) do reps[#reps + 1] = row.name .. "=" .. tostring(row.rep) end
          table.sort(reps)
          return table.concat(reps, ","), T.Current().earned, f.rows[3].name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. ": " .. f.rows[3].val:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""),
            f.rows[4].e.repRow, (f.rows[4].val:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
        """)
        self.assertEqual(r, ("Dun Baldar North Bunker=nil,Iceblood Tower=100", 100, "Reputation this battle: +100", True, "+0"))

    def test_alterac_valley_counts(self):
        """user: "set the number, and then we can calculate it with the gain" - towers from the timers, the rest from the gains."""
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          UnitFactionGroup = function() return "Horde" end
          FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
          POI = { [99] = 1 }; GO("pvp", 30)                             -- ([99]: an empty list is not read)
          POI = { [99] = 1, [1378] = 12, [1376] = 1 }; EV("AREA_POIS_UPDATED")  -- Horde: Iceblood Tower and Iceblood Graveyard
          CLOCK = CLOCK + 100; POI = { [99] = 1, [1378] = 12 }; EV("AREA_POIS_UPDATED")  -- the graveyard defended early: not counted
          CLOCK = CLOCK + 201; POI = { [99] = 1 }; EV("AREA_POIS_UPDATED")               -- the tower burns
          for i, n in ipairs({ 100, 100, 125 }) do                      -- (the first with the tower, the others a minute later)
            if i == 2 then CLOCK = CLOCK + 60 end
            GAIN(n)
          end
          T.Update()
          local c, f = T.RepCounts(), T._frame()
          local strip = function(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
          return c.tower, c.gy, c.mine, c.captain, c.general, f.rows[2].qty:GetText(), strip(f.rows[2].val:GetText()), f.rows[4].qty:GetText()  -- (row 1: this battle's reputation)
        """)
        self.assertEqual(r, (1, 0, 1, 1, 0, "1/4", "+100", "1/2"))

    def test_alterac_valley_records_what_each_gave(self):
        """user: "we got 275 when picking the first fort" / "record what we kill and what we get": the reputation lines around a
        base taken belong to it, its value is learned for the next timers; the rest is "other"."""
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          UnitFactionGroup = function() return "Horde" end
          FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
          local gain = GAIN
          POI = { [99] = 1 }; GO("pvp", 30)
          POI = { [99] = 1, [1378] = 12 }; EV("AREA_POIS_UPDATED")
          CLOCK = CLOCK + 300; gain(250)                                 -- the line just before the map
          CLOCK = CLOCK + 1; POI = { [99] = 1 }; EV("AREA_POIS_UPDATED"); gain(25)   -- the tower burns, one more line
          CLOCK = CLOCK + 60; gain(125)                                  -- later: something else
          POI = { [99] = 1, [1406] = 12 }; EV("AREA_POIS_UPDATED")       -- the next tower
          local o = T.Objectives()
          return o.tower.n, o.tower.rep, o.gy.rep, o.other.rep, T.Settings().learned.tower, T.Rows()[1].rep
        """)
        self.assertEqual(r, (1, 275, 0, 125, 275, 275))

    def test_one_window_with_honor_and_reputation(self):
        """2027-01-01, user: "merge the 2 dialogs in one dialog ... repu, honor, timer, all together"."""
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          local RUN = { zone = "Warsong Gulch" }
          FLT.Ess.BattleTracker = { Wanted = function() return RUN end, Current = function() return RUN end,
            Summary = function() return { secs = 600, honor = 240, perHour = 1440, kills = 3,
              rows = { { name = "Warsong Outriders", gain = 50, st = 5 } } } end }
          FLAGS = { [1891] = { 0, 1 }, [1892] = { 0, 1 } }; GO("pvp", 489)
          T.Update()
          local f = T._frame()
          local strip = function(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
          local inside = { f.sub:GetText(), strip(f.rows[1].name:GetText()) .. " " .. f.rows[1].val:GetText(),
            strip(f.rows[2].name:GetText()) .. " " .. strip(f.rows[2].val:GetText()), f.rows[3].name:GetText(), f.rows[3].qty:GetText(),
            f.labels[2]:GetText(), f.cells[2]:GetText() }
          RUN.out = 1; GO("none", 0)                                  -- left: the result stays
          local after = { T.Wanted(), f.title:GetText(), f.sub:GetText() }
          return table.concat(inside, "|"), tostring(after[1]) .. "|" .. after[2] .. "|" .. after[3]
        """)
        # (Warsong has a score: the foot keeps it, the honor goes up to the line below the title)
        self.assertEqual(r, ("240 honor|Honorable kills 3|Reputation this battle +50|Warsong Outriders|+50|Horde||cffff50400|r",
                             "true|Warsong Gulch|finished"))

    def test_bar_fills_with_the_time(self):
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          POI = { [1375] = 4 }; GO("pvp", 30)                          -- (already under attack: an empty bar, no time)
          local unknown = T.Rows()[1].part
          POI = { [1378] = 12 }; EV("AREA_POIS_UPDATED"); local new = T.Rows()[1].part
          CLOCK = CLOCK + 150.5; T.Update()
          local row = T._frame().Row(1)
          return unknown, new, T.Rows()[1].part, row.fill ~= nil, T._frame().rows[1].e.val
        """)
        self.assertEqual(r, (0, 0, 0.5, True, "2:31"))

    def test_warsong_flags_and_learning(self):
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          FLAGS = { [1891] = { 0, 2 }, [1892] = { 0, 1 } }; GO("pvp", 489)
          FLAGS[1891] = { 0, 1 }; WIDGET(1891); local drop = ROWS()
          FLAGS[1891] = { 0, 2 }; WIDGET(1891); local again = ROWS()
          FLAGS[1891] = { 1, 1 }; WIDGET(1891); local cap = ROWS()
          CLOCK = CLOCK + 18; EV("CHAT_MSG_BG_SYSTEM_NEUTRAL", "The flags are now placed at their bases.")
          local back = ROWS()
          FLAGS[1892] = { 1, 1 }; WIDGET(1892)
          return drop, again, cap, back, ROWS()
        """)
        self.assertEqual(r, ("Horde flag droppedH 0:12", "", "Flags are back 0:12", "", "Flags are back 0:18"))

    def test_darkspear_flag_and_gates(self):
        r = self.env.run("""
          POI = { [8768] = 33, [8771] = 216 }; BARS = { 100, 100 }; GO("pvp", 2997)
          EV("START_TIMER", 2, 30, 30); EV("START_TIMER", 0, 30, 120); local gates = ROWS()
          BARS = { 102, 101 }; WIDGET(7467); local tick = ROWS()
          BARS = { 104, 178 }; WIDGET(7467)
          return gates, tick, ROWS()
        """)
        self.assertEqual(r, ("Gates open 0:30", "Gates open 0:30", "Flag is back 0:23, Gates open 0:30"))

    def test_queue(self):
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          GO("none", 0); local none = T.Wanted()
          QUEUE = { { "queued", "Arathi Basin", 65000, 300000 }, { "active", "Warsong Gulch" } }; EV("UPDATE_BATTLEFIELD_STATUS", 1)
          local waiting = ROWS() .. " " .. T.Rows()[1].about
          QUEUE[1] = { "confirm", "Arathi Basin", 0, 0, 58 }; EV("UPDATE_BATTLEFIELD_STATUS", 1)
          local enter = ROWS():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
          T._frame(); local on = T.Wanted()
          T.Settings().queue = false
          return none, waiting, enter, on, T.Wanted()
        """)
        self.assertEqual(r, (False, "Arathi Basin 1:05 ~5:00", "Arathi Basin Enter 0:58", True, False))

    def test_leave_asks_while_the_battle_goes_on(self):
        r = self.env.run("""
          local T = FLT.Ess.BattleTimers
          LEFT, ASKED, WINNER = 0, nil, nil
          LeaveBattlefield = function() LEFT = LEFT + 1 end
          StaticPopup_Show = function(name) ASKED = name end
          GetBattlefieldWinner = function() return WINNER end
          T.Leave()                                  -- outside: nothing
          local outside = LEFT
          GO("pvp", 529)
          T.Leave()                                  -- going on: a question first
          local asked, during = ASKED, LEFT
          StaticPopupDialogs[ASKED].OnAccept()
          WINNER = 1; ASKED = nil
          T.Leave()                                  -- over: at once
          return outside, asked, during, LEFT, ASKED
        """)
        self.assertEqual(r, (0, "ESSENTIAL_LEAVE_BG", 0, 2, None))

    def test_test_window(self):
        self.assertEqual(self.env.run("""
          local T = FLT.Ess.BattleTimers
          T.Test(); local on, n = T.Wanted(), #T.Rows(); T.Test(); return on, n, T.Wanted(), T.Current()
        """), (True, 2, False, None))


if __name__ == "__main__":
    unittest.main()
