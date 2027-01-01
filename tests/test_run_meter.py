"""Run meter (Ess/RunMeter.lua): after each fight in a run the damage meter's new sessions are added per player; the first
fight counts only itself; secret values are left out."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

SETUP = r"""
local FLT = ...
FLT.Ess = FLT.Ess or {}
FLT.SafeCall = function(_, fn, ...) return pcall(fn, ...) end
Enum = { DamageMeterType = { DamageDone = 0, HealingDone = 2, Deaths = 9 } }
SECRET = {}
issecretvalue = function(v) return v == SECRET end
SESSIONS = {
  [7] = { [0] = { { name = "Ann", classFilename = "MAGE", totalAmount = 1000 }, { name = "Bob", totalAmount = 400 } },
          [2] = { { name = "Cid", classFilename = "PRIEST", totalAmount = 900 } }, [9] = {} },
  [8] = { [0] = { { name = "Ann", totalAmount = 500 }, { name = SECRET, totalAmount = 50 } },
          [2] = {}, [9] = { { name = "Bob", classFilename = "WARRIOR" } } },
}
C_DamageMeter = {
  GetAvailableCombatSessions = function() local o = {} for id in pairs(SESSIONS) do o[#o + 1] = { sessionID = id } end return o end,
  GetCombatSessionFromID = function(id, kind) return { durationSeconds = 10, combatSources = SESSIONS[id][kind] } end,
}
RUN = { key = "dm" }
FLT.RunTracker = { active = true, Current = function() return RUN end }
"""


class RunMeterTest(unittest.TestCase):
    def test_collect_per_fight(self):
        env = Env()
        env.run(SETUP)
        env.load("Ess/RunMeter.lua")
        r = env.run("""
          local M = FLT.Ess.RunMeter
          M.Collect()                       -- first fight of the run: only the newest session (8)
          local first = RUN.meter.dmg.Ann
          SESSIONS[9] = { [0] = { { name = "Ann", totalAmount = 200 } }, [2] = { { name = "Cid", totalAmount = 100 } }, [9] = {} }
          M.Collect()                       -- next fight: 9 only (8 already counted)
          M.Collect()                       -- nothing new
          local rows = M.Rows(RUN)
          return first, RUN.meter.dmg.Ann, RUN.meter.heal.Cid, RUN.meter.deaths.Bob, RUN.meter.class.Bob, #rows, rows[1].name,
                 RUN.meter.secs, M.Short(2500000), M.Short(1234)
        """)
        self.assertEqual(tuple(r), (500, 700, 100, 1, "WARRIOR", 3, "Ann", 20, "2.5M", "1.2k"))

    def test_boss_and_trash_apart(self):
        """2026-12-22: a boss fight's numbers also go to meter.boss; trash = total - boss; runs before it have no split."""
        env = Env()
        env.run(SETUP)
        env.load("Ess/RunMeter.lua")
        r = env.run("""
          local M = FLT.Ess.RunMeter
          M.Collect(false)                  -- trash fight (session 8)
          SESSIONS[9] = { [0] = { { name = "Ann", classFilename = "MAGE", totalAmount = 300 } }, [2] = {}, [9] = {} }
          M.Collect(true)                   -- boss fight (session 9)
          local bd, td = M.Split(RUN, "Ann")
          local rows = M.Rows(RUN)
          local old = { meter = { dmg = { Ann = 50 }, heal = {}, deaths = {}, class = {}, secs = 5 } }
          local obd, otd = M.Split(old, "Ann")
          return RUN.meter.dmg.Ann, bd, td, rows[1].bdmg, rows[1].tdmg, obd, otd
        """)
        self.assertEqual(tuple(r), (800, 300, 500, 300, 500, 0, 50))

    def test_outside_a_run_nothing(self):
        env = Env()
        env.run(SETUP)
        env.load("Ess/RunMeter.lua")
        r = env.run("FLT.RunTracker.active = false; FLT.Ess.RunMeter.Collect(); return RUN.meter == nil")
        self.assertTrue(r)

    def test_reset_meter_counts_a_fight_once(self):
        """2026-12-24: after a reset the newest session was counted again with every look."""
        env = Env()
        env.run(SETUP)
        env.load("Ess/RunMeter.lua")
        r = env.run("""
          local M = FLT.Ess.RunMeter
          M.Collect()                       -- session 8: Ann 500
          SESSIONS = { [1] = { [0] = { { name = "Ann", totalAmount = 100 } }, [2] = {}, [9] = {} } }
          M.Collect(); M.Collect()
          local once = RUN.meter.dmg.Ann
          SESSIONS[2] = { [0] = { { name = "Ann", totalAmount = 30 } }, [2] = {}, [9] = {} }
          M.Collect()
          -- the newest session's number is hidden: no reset
          local none = #M.NewSessions({ meter = { last = 8 } }, { { sessionID = 7 }, { sessionID = SECRET } })
          return once, RUN.meter.dmg.Ann, none
        """)
        self.assertEqual(tuple(r), (600, 630, 0))

    def test_pulled_again_before_the_numbers_are_read(self):
        """2026-12-24: nothing is read during the next fight, and the boss stays with his own session."""
        env = Env()
        env.run(SETUP)
        env.load("Ess/RunMeter.lua")
        r = env.run("""
          local M = FLT.Ess.RunMeter
          TIMERS = {}
          C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end }
          local function s(n) return { [0] = { { name = "Ann", totalAmount = n } }, [2] = {}, [9] = {} } end
          M.Collect()                                          -- session 8: Ann 500
          M.FightStarted(); M.BossSeen(); SESSIONS[9] = s(300); M.FightEnded()
          M.FightStarted(); SESSIONS[10] = s(1)                -- pulled within the delay, its session runs
          TIMERS[1](); local during = RUN.meter.dmg.Ann
          SESSIONS[10] = s(40); M.FightEnded(); TIMERS[2]()
          local boss, trash = M.Split(RUN, "Ann")
          -- two fights the game keeps as one session: a boss in either makes it the boss's
          M.FightStarted(); M.BossSeen(); M.FightEnded(); M.FightStarted(); M.FightEnded()
          SESSIONS[11] = s(7); TIMERS[3](); TIMERS[4]()
          return during, boss, trash, (M.Split(RUN, "Ann"))
        """)
        self.assertEqual(tuple(r), (500, 300, 540, 307))


if __name__ == "__main__":
    unittest.main()
