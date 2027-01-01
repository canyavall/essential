"""The battleground tracker (Ess/BattleTracker.lua): honor and reputation gained in a battleground."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402

GAME = r"""
NOW, KIND, MAP = 1000, "none", 0
time = function() return NOW end
IsInInstance = function() return KIND ~= "none", KIND end
GetInstanceInfo = function() return MAP == 30 and "Alterac Valley" or "Warsong Gulch", KIND, 0, "", 40, 0, false, MAP end
GetHonorCurrency = nil
CURRENCY = nil
C_CurrencyInfo = { GetCurrencyInfo = function(id) return id == 1901 and CURRENCY and { quantity = CURRENCY } or nil end }
COMBATLOG_HONORGAIN = "%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)"
COMBATLOG_HONORAWARD = "You have been awarded %d honor."
FACTION_STANDING_LABEL4, FACTION_STANDING_LABEL5 = "Neutral", "Friendly"
REP = { { 47, "Ironforge", 5, 3000, 9000, 4000 }, { 890, "Silverwing Sentinels", 4, 0, 3000, 100 } }
local function data(r)
  return { factionID = r[1], name = r[2], reaction = r[3], currentReactionThreshold = r[4], nextReactionThreshold = r[5], currentStanding = r[6] }
end
C_Reputation = {
  GetNumFactions = function() return 1 end, -- the battlegrounds' group is folded
  GetFactionDataByIndex = function(i) return data(REP[i]) end,
  GetFactionDataByID = function(id) for _, r in ipairs(REP) do if r[1] == id then return data(r) end end end,
}
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return { Cancel = function() end } end }
FLT.SafeCall = function(_, fn, ...) return fn(...) end
OneForAllDB = {}
function GO(kind, map) KIND, MAP = kind, map; FLT.Ess.BattleTracker.OnEvent("PLAYER_ENTERING_WORLD") end
function HONOR(t) FLT.Ess.BattleTracker.OnEvent("CHAT_MSG_COMBAT_HONOR_GAIN", t) end
"""


class BattleTrackerTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(STUBS)
        self.env.load("Ess/QuestCore.lua")
        self.env.run(GAME)
        self.env.load("Ess/TrackerWindow.lua")
        self.env.load("Ess/BattleTracker.lua")

    def test_reputation_and_honor_from_chat(self):
        r = self.env.run("""
          local B = FLT.Ess.BattleTracker
          GO("party", 5); local dungeon = B.Wanted()
          GO("pvp", 489)
          HONOR("Bob dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
          HONOR("You have been awarded 198 honor.")
          REP[2][6] = 135; NOW = NOW + 600
          B.OnEvent("UPDATE_FACTION")
          local s = B.Summary(B.Wanted())
          return dungeon, s.honor, s.kills, s.secs, s.perHour, #s.rows, s.rows[1].name, s.rows[1].gain
        """)
        self.assertEqual(r, (None, 210, 1, 600, 1260, 1, "Silverwing Sentinels", 35))

    def test_currency_wins_over_chat(self):
        r = self.env.run("""
          CURRENCY = 500; GO("pvp", 489)
          CURRENCY = 713; HONOR("You have been awarded 198 honor.")
          return FLT.Ess.BattleTracker.Summary(FLT.Ess.BattleTracker.Current()).honor
        """)
        self.assertEqual(r, 213)

    def test_reload_goes_on_leaving_ends_close_hides(self):
        r = self.env.run("""
          local B = FLT.Ess.BattleTracker
          GO("pvp", 489); HONOR("You have been awarded 10 honor.")
          NOW = NOW + 60; GO("pvp", 489)                    -- /reload
          local reload = B.Current().chat
          GO("none", 0); local after = B.Wanted() ~= nil    -- the result stays a while
          HONOR("You have been awarded 5 honor.")
          local counted = B.Current().chat
          NOW = NOW + B.STAY + 1; local gone = B.Wanted()
          GO("pvp", 30); local fresh, zone = B.Current().chat, B.Current().zone
          B.Current().closed = true; local closed = B.Wanted()
          GO("none", 0); GO("pvp", 30); local again = B.Wanted() ~= nil
          B.Settings().enabled = false
          return reload, after, counted, gone, fresh, zone, closed, again, B.Wanted()
        """)
        self.assertEqual(r, (10, True, 10, None, 0, "Alterac Valley", None, True, None))

    def test_secret_values_are_left_out(self):
        r = self.env.run("""
          FLT.IsSecret = function() return true end
          FLT.Str = function() return nil end
          GO("pvp", 489); HONOR("x")
          local s = FLT.Ess.BattleTracker.Summary(FLT.Ess.BattleTracker.Current())
          return s.honor, #s.rows
        """)
        self.assertEqual(r, (0, 0))

    def test_a_run_of_another_character_is_dropped(self):
        """2026-12-24: the settings are the account's; an alt showed his own standings minus those of the one in the battleground."""
        r = self.env.run("""
          local B = FLT.Ess.BattleTracker
          local me = "Player-A"
          UnitGUID = function() return me end
          CURRENCY = 5000; GO("pvp", 489); HONOR("You have been awarded 10 honor.")
          me = "Player-B"; REP[1][6] = 100; CURRENCY = 20; NOW = NOW + 60
          GO("none", 0); local outside = B.Current()
          me = "Player-A"; GO("pvp", 489); HONOR("You have been awarded 10 honor.")
          me = "Player-B"; NOW = NOW + 60; GO("pvp", 489)      -- the same battleground
          return outside, B.Current().guid, B.Current().chat, #B.Summary(B.Current()).rows
        """)
        self.assertEqual(r, (None, "Player-B", 0, 0))

    def test_an_old_open_run_is_dropped_a_quiet_one_is_not(self):
        r = self.env.run("""
          local B = FLT.Ess.BattleTracker
          UnitGUID = function() return "Player-A" end
          GO("pvp", 489); HONOR("You have been awarded 10 honor.")
          NOW = NOW + B.RESUME + 60; GO("none", 0)             -- nothing happened for long, then you leave
          local quiet = B.Current() and B.Current().out ~= nil
          B.Settings().run = { map = 489, zone = "x", guid = "Player-A", start = 1, last = NOW - B.RESUME, chat = 0, kills = 0, rep = {} }
          GO("none", 0)                                        -- logged out in it, back much later
          return quiet, B.Current()
        """)
        self.assertEqual(r, (True, None))


if __name__ == "__main__":
    unittest.main()
