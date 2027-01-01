"""Performance log (/ess perf, Ess/Debug.lua + FLT.SafeCall in Core.lua), the game profiler's paths (Profiler.lua) and the
settings helper in the core (2026-12-21)."""
import glob
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env, ESS  # noqa: E402

ADDONS = os.path.dirname(ESS)


def safecall_source():
    text = open(os.path.join(ESS, "Core.lua"), encoding="utf-8").read().replace("\r\n", "\n")
    body = text[text.index("function FLT.SafeCall("):]
    return "local function logError(tag, err) LOGGED = tostring(tag) end\n" + body[:body.index("\nend\n") + 5]


class PerfLogTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run("""OneForAllDB = {}
          CLOCK = 0
          debugprofilestop = function() return CLOCK end
          InCombatLockdown = function() return COMBAT end
          SAID = {}
          FLT.Msg = function(t) SAID[#SAID + 1] = t end""")
        self.env.load("Ess/Debug.lua")
        self.env.run(safecall_source())

    def test_off_costs_nothing_and_measures_nothing(self):
        r = self.env.run("""
          FLT.SafeCall("Tick", function() CLOCK = CLOCK + 5 end)
          return next(FLT.Perf.stats) == nil""")
        self.assertTrue(r)

    def test_on_times_calls_and_keeps_slow_ones(self):
        r = self.env.run("""
          FLT.Perf.Slash("on")
          for i = 1, 3 do FLT.SafeCall("Tick", function() CLOCK = CLOCK + 2 end) end
          COMBAT = true
          FLT.SafeCall("Bags", function() CLOCK = CLOCK + 45 end)       -- slow, in combat
          local ok = FLT.SafeCall("Broken", function() CLOCK = CLOCK + 1; error("x") end)
          local s = FLT.Perf.stats
          local slow = OneForAllDB.ess.debug.slow
          return s.Tick.n, s.Tick.ms, s.Bags.max, #slow, slow[1].tag, slow[1].ms, slow[1].combat, ok, LOGGED, OneForAllDB.ess.perf.on""")
        self.assertEqual(r, (3, 6, 45, 1, "Bags", 45, True, False, "Broken", True))

    def test_report_is_saved_and_said(self):
        r = self.env.run("""
          FLT.Perf.Set(true)
          FLT.SafeCall("Tick", function() CLOCK = CLOCK + 3 end)
          FLT.SafeCall("Bags", function() CLOCK = CLOCK + 7 end)
          FLT.Perf.Slash("")
          local saved = OneForAllDB.ess.debug.perf
          return saved.rows[1]:match("^Bags") ~= nil, saved.rows[2]:match("^Tick") ~= nil, saved.slow, #SAID > 3""")
        self.assertEqual(r, (True, True, 0, True))

    def test_off_and_reset(self):
        r = self.env.run("""
          FLT.Perf.Set(true)
          FLT.SafeCall("Tick", function() CLOCK = CLOCK + 50 end)
          FLT.Perf.Slash("reset")
          local cleared = next(FLT.Perf.stats) == nil and OneForAllDB.ess.debug.slow == nil
          FLT.Perf.Slash("off")
          FLT.SafeCall("Tick", function() CLOCK = CLOCK + 50 end)
          return cleared, next(FLT.Perf.stats) == nil, OneForAllDB.ess.perf.on""")
        self.assertEqual(r, (True, True, False))


    def test_off_saves_the_report_first(self):
        r = self.env.run("""
          FLT.Perf.Set(true)
          FLT.SafeCall("Tick", function() CLOCK = CLOCK + 3 end)
          FLT.Perf.Slash("off")
          local saved = OneForAllDB.ess.debug.perf
          return saved ~= nil and saved.rows[1]:match("^Tick") ~= nil""")
        self.assertTrue(r)

    def test_mem_shows_kept_and_garbage(self):
        r = self.env.run("""
          local mem = { Essential = 5000, Other = 1 }
          C_AddOns = { GetNumAddOns = function() return 2 end,
            GetAddOnInfo = function(i) return i == 1 and "Essential" or "Other" end,
            IsAddOnLoaded = function() return true end }
          UpdateAddOnMemoryUsage = function() end
          GetAddOnMemoryUsage = function(n) return mem[n] end
          local cg = collectgarbage
          collectgarbage = function(what) if what == "collect" then mem.Essential = 3000 end return cg(what) end
          FLT.Perf.Slash("mem")
          collectgarbage = cg
          local r = OneForAllDB.ess.debug.mem
          return #r.rows, r.rows[1]:match("5000 KB counted") ~= nil, r.rows[1]:match("3000 KB kept") ~= nil, r.rows[1]:match("2000 KB garbage") ~= nil""")
        self.assertEqual(r, (1, True, True, True))


class GearPlannerSliceTest(unittest.TestCase):
    def test_the_clock_is_read_often_and_whole_list_parts_start_fresh(self):
        # 2026-12-21 (/ess perf: slices of 20-80 ms instead of 5): every 8 items, and PW.pause() before the sorts and the rows
        text = open(os.path.join(ESS, "UI", "GearPlanner.lua"), encoding="utf-8").read()
        self.assertIn("PW.n % 8 == 0", text)
        self.assertGreaterEqual(text.count("PW.pause()"), 3)


class BenchTest(unittest.TestCase):
    def test_offline_bench_runs_and_stays_in_budget(self):
        sys.path.insert(0, os.path.join(os.path.dirname(ADDONS), "tools"))
        import bench
        r = bench.measure(5, [])
        self.assertGreater(r["addons"]["Essential"]["files"], 100)
        self.assertTrue(r["cases"])
        self.assertEqual(bench.check(r), [])


class ProfilerPathTest(unittest.TestCase):
    def test_paths_of_the_core_and_the_modules(self):
        text = open(os.path.join(ESS, "Profiler.lua"), encoding="utf-8").read()
        pattern = re.search(r'st:gmatch\("([^"]+)"\)', text).group(1).encode().decode("unicode_escape")
        env = Env()
        f = env.lua.eval("function(p, s) local out = {} for a, b, c in s:gmatch(p) do out[#out + 1] = a .. '|' .. b .. '|' .. c end return table.concat(out, ';') end")
        stack = ("[Interface/AddOns/Essential/Ess/Auction.lua]:268: in function\n"
                 "[Interface/AddOns/Essential_Gathering/Ess/GatherPins.lua]:174: in function\n"
                 "[Interface/AddOns/OtherAddon/x.lua]:1: in function\n")
        self.assertEqual(f(pattern, stack), "Essential|Ess/Auction.lua|268;Essential_Gathering|Ess/GatherPins.lua|174")


class SettingsHelperTest(unittest.TestCase):
    def test_sub_lives_in_the_core_only(self):
        # it was in the Quests module: with Quests off the core and most modules failed
        data = open(os.path.join(ESS, "Data.lua"), encoding="utf-8").read()
        self.assertIn("function FLT.Ess.Sub(", data)
        for f in glob.glob(os.path.join(ADDONS, "Essential_*", "**", "*.lua"), recursive=True):
            self.assertNotRegex(open(f, encoding="utf-8", errors="replace").read(), r"function\s+FLT\.Ess\.Sub\b", f)


if __name__ == "__main__":
    unittest.main()
