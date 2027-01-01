"""Performance regressions: the offline cost against tools/bench_baseline.json, the login recorder (addons/Essential/LoadTimes.lua)
and its comparison (tools/login_times.py)."""
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools"))
import bench  # noqa: E402
import deploy  # noqa: E402
import login_times  # noqa: E402
from wowenv import Env  # noqa: E402


class BaselineTest(unittest.TestCase):
    def test_nothing_costs_more_than_the_baseline(self):
        bad = bench.worse(bench.load_baseline()[-1]["numbers"], bench.count())
        self.assertEqual(bad, [], 'costs more than before; on purpose? python tools/bench.py --save "why"')

    def test_worse_finds_a_rise(self):
        old = {"A": {"src_kb": 1000, "kept_kb": 1000, "kinstr": 1000}}
        self.assertEqual(bench.worse(old, {"A": {"src_kb": 1010, "kept_kb": 1040, "kinstr": 900}}), [])
        self.assertEqual(bench.worse(old, {"A": {"src_kb": 1000, "kept_kb": 1200, "kinstr": 1000}}), ["A: kept_kb 1000 -> 1200"])
        self.assertEqual(len(bench.worse(old, {"B": {"src_kb": 0, "kept_kb": 0, "kinstr": 500}})), 1)


class LoginRecorderTest(unittest.TestCase):
    def login(self, reload):
        env = Env()
        env.run("""NOW = 100
          OneForAllDB = { ess = { debug = { leftAt = 95 } } }
          GetTimePreciseSec = function() return NOW end
          C_Timer.After = function() end
          C_AddOns = { GetAddOnMetadata = function(_, k) return k == "X-Build" and "abc123" or nil end }
          FLT.Perf = { on = false, stats = {} }
          SAID = {}
          FLT.Msg = function(t) SAID[#SAID + 1] = t end""")
        env.load("LoadTimes.lua")
        env.run('FLT.LoadTimes.Store = function() return OneForAllDB.ess.debug end')
        return env.run("""
          local f
          for _, x in ipairs(CREATED) do if x._events and x._events.LOADING_SCREEN_DISABLED then f = x end end
          local function ev(t, ...) NOW = t; f._scripts.OnEvent(f, ...) end
          NOW = 100.5; FLT.LoadTimes.FilesDone()
          ev(100.7, "ADDON_LOADED", "Essential")
          local timed = FLT.Perf.on
          FLT.Perf.stats.Window = { n = 1, ms = 30, max = 30 }
          ev(100.705, "ADDON_LOADED", "Small")
          ev(100.905, "ADDON_LOADED", "Big")
          ev(101, "PLAYER_LOGIN")
          ev(101.1, "PLAYER_ENTERING_WORLD", not RELOAD, RELOAD)
          ev(103, "LOADING_SCREEN_DISABLED")
          local up = f._scripts.OnUpdate
          up(f, 9); up(f, 0.02); up(f, 0.3); up(f, 15)
          ev(130, "PLAYER_ENTERING_WORLD", false, false)          -- a later loading screen is not a login
          ev(131, "LOADING_SCREEN_DISABLED")
          local d = OneForAllDB.ess.debug
          local e = d.logins[1]
          FLT.LoadTimes.Slash()
          ev(140, "PLAYER_LOGOUT")
          return #d.logins, e.kind, e.build, e.total, e.before, e.files, e.saved, e.others, e.world, e.hitch, e.worst,
            table.concat(e.slow, ","), table.concat(e.tags, ","), timed, FLT.Perf.on, d.leftAt, #SAID > 3
        """.replace("RELOAD", "true" if reload else "false"))

    def test_reload_is_measured_in_full(self):
        self.assertEqual(self.login(True), (1, "reload", "abc123", 8000, 5000, 500, 200, 300, 2000, 15300, 15000, "Big 200 ms",
                                            "Window 30 ms", True, False, 140, True))

    def test_a_quick_reload_still_counts(self):
        env = Env()
        env.run("""NOW = 100
          OneForAllDB = { ess = { debug = { leftAt = 95 } } }
          GetTimePreciseSec = function() return NOW end
          C_Timer.After = function() end""")
        env.load("LoadTimes.lua")
        env.run('FLT.LoadTimes.Store = function() return OneForAllDB.ess.debug end')
        r = env.run("""
          local f
          for _, x in ipairs(CREATED) do if x._events and x._events.LOADING_SCREEN_DISABLED then f = x end end
          local function ev(t, ...) NOW = t; f._scripts.OnEvent(f, ...) end
          ev(100.7, "ADDON_LOADED", "Essential")
          ev(101, "PLAYER_LOGIN")
          ev(101.1, "PLAYER_ENTERING_WORLD", false, true)
          ev(103, "LOADING_SCREEN_DISABLED")
          ev(108, "PLAYER_LOGOUT")                                 -- 5 s later
          local d = OneForAllDB.ess.debug
          local e = d.logins and d.logins[1] or {}
          return e.kind, e.total, e.world, e.hitch, e.worst, d.leftAt""")
        self.assertEqual(r, ("reload", 8000, 2000, None, None, 108))

    def test_login_has_no_total(self):
        r = self.login(False)
        self.assertEqual(r[1:5], ("login", "abc123", None, None))


class LoginTimesTest(unittest.TestCase):
    def test_reads_and_compares_builds(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "Essential.lua")
            rows = "".join('{ ["kind"]="reload", ["build"]="%s", ["at"]="2026-12-%02d", ["total"]=%d, ["files"]=500 },' % r
                           for r in (("b", 26, 9000), ("b", 25, 9100), ("b", 24, 8900), ("a", 23, 6000), ("a", 22, 6100), ("a", 21, 5900)))
            with open(p, "w") as fh:
                fh.write('OneForAllDB = { ["ess"] = { ["debug"] = { ["logins"] = { %s } } } }' % rows)
            b = login_times.by_build(login_times.read_logins([p]), "reload")
        self.assertEqual(list(b), ["a", "b"])
        self.assertEqual(login_times.slower(b["a"], b["b"]), [("total", 6000, 9000)])
        self.assertEqual(login_times.slower(b["b"], b["a"]), [])

    def test_deploy_stamps_the_build(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "Essential.toc")
            with open(p, "w", newline="") as fh:
                fh.write("## Title: x\r\n## Version: 1.0\r\n\r\nA.lua\r\n")
            deploy.stamp_build(p, "abc123+")
            with open(p, newline="") as fh:
                self.assertEqual(fh.read(), "## Title: x\r\n## Version: 1.0\r\n## X-Build: abc123+\r\n\r\nA.lua\r\n")


if __name__ == "__main__":
    unittest.main()
