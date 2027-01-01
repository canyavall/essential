"""The people of dungeon / raid runs (Ess/RunRoster.lua, Ess/RosterUI.lua): who was in each run, their role, damage and healing,
notes, the old ratings cleared away, and deploy handing LFG Forever's
saved data back (tools/deploy.py hand_back_lfg)."""
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools"))
from wowenv import Env, resolve  # noqa: E402
from test_ess_ui import STUBS  # noqa: E402
import deploy  # noqa: E402

GAME = r"""
local FLT = ...
NOW = 1797400000
time = function() return NOW end
date = date or os.date
FLT.SafeCall = function(_, fn, ...) return pcall(fn, ...) end
MSGS = {}
FLT.Msg = function(t) MSGS[#MSGS + 1] = t end
OneForAllDB = {}
-- the group: party1..party(n-1); you are "Me Myself"
PARTY = {
  { "Ann", "Smith", "MAGE", 60, "Player-1-A", "NONE", false },
  { "Don", "Herminio", "PRIEST", 58, "Player-1-D", "NONE", true },
}
local function unit(u)
  if u == "player" then return { "Me", "Myself", "DRUID", 60, "Player-1-M", "NONE", false } end
  local i = tonumber(u:match("^party(%d+)$")); return i and PARTY[i]
end
UnitNameUnmodified = function(u) local m = unit(u); if m then return m[1], m[2] end end
UnitName = function(u) local m = unit(u); return m and m[1] end
UnitClass = function(u) local m = unit(u); return m and m[3], m and m[3] end
UnitLevel = function(u) local m = unit(u); return m and m[4] end
UnitGUID = function(u) local m = unit(u); return m and m[5] end
UnitGroupRolesAssigned = function(u) local m = unit(u); return m and m[6] end
UnitIsInMyGuild = function(u) local m = unit(u); return m and m[7] end
IsInRaid = function() return false end
GetNumGroupMembers = function() return #PARTY + 1 end
RUN = { key = "dm", t0 = NOW - 600, last = NOW, open = true,
  meter = { dmg = { ["Ann Smith"] = 5000, ["Don Herminio"] = 100, ["Me Myself"] = 3000 },
            heal = { ["Don Herminio"] = 4000 }, deaths = { ["Ann Smith"] = 1 },
            class = { ["Ann Smith"] = "MAGE", ["Don Herminio"] = "PRIEST", ["Me Myself"] = "DRUID" }, secs = 100 } }
FLT.RunTracker = { active = true, Current = function() return RUN end, Runs = function() return { RUN } end,
  DungeonByKey = function(k) return { name = "The Deadmines", key = k } end }
"""


def make_env(ui=False):
    env = Env()
    if ui:
        env.run(STUBS)
    env.run(GAME)
    env.load("Ess/RunRoster.lua")
    if ui:
        # the page with a list and its number cards, as UI/Widgets.lua has them
        with open(resolve("UI/Widgets.lua"), encoding="utf-8") as fh:
            w = fh.read()
        env.run("local UI = FLT.UI\n" + w[w.index("function UI.ListDetail("):w.index("-- a dialog above the middle of the screen")])
        env.load("Ess/RosterUI.lua")
    return env


class RosterTest(unittest.TestCase):
    def test_key_forms(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          return R.Key("  Ann   Smith "), R.Key("Ann-Smith"), R.Key("Ann"), R.Key(""), R.Key(nil)""")
        self.assertEqual(tuple(r), ("Ann Smith", "Ann Smith", "Ann", None, None))

    def test_scan_keeps_the_group_of_the_run(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          R.Scan()
          local ann, don = RUN.roster["Ann Smith"], RUN.roster["Don Herminio"]
          local pa, pd = R.Person("Ann Smith"), R.Person("Don Herminio")
          local rows = R.Rows(RUN)
          local withMe = R.Rows(RUN, nil, true)
          return ann.class, don.guild, RUN.roster["Me Myself"] == nil, #pa.runs, pa.runs[1].dmg, pa.runs[1].deaths, pa.runs[1].by,
                 pd.runs[1].role, pd.runs[1].guessed, pd.guild, pd.lvl, #rows, rows[1].key, #withMe, pa.runs[1].secs""")
        self.assertEqual(tuple(r), ("MAGE", True, True, 1, 5000, 1, "Me", "HEALER", True, True, 58, 2, "Ann Smith", 3, 100))

    def test_sync_updates_one_entry_and_assigned_role_wins(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          R.Scan()
          RUN.meter.dmg["Ann Smith"] = 9000
          PARTY[1][6] = "TANK"
          R.Scan()
          R.Sync(RUN)
          local p = R.Person("Ann Smith")
          return #p.runs, p.runs[1].dmg, p.runs[1].role, p.runs[1].guessed""")
        self.assertEqual(tuple(r), (1, 9000, "TANK", None))

    def test_creature_in_the_meter_is_not_a_person(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          RUN.meter.dmg["Balnazzar"] = 482
          RUN.meter.class["Balnazzar"] = ""
          R.Sync(RUN)
          local found = false
          for _, row in ipairs(R.Rows(RUN, nil, true)) do if row.key == "Balnazzar" then found = true end end
          return found, R.Person("Balnazzar") == nil""")
        self.assertEqual(tuple(r), (False, True))

    def test_no_run_no_roster(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          FLT.RunTracker.active = false
          R.Scan()
          return RUN.roster == nil, #MSGS""")
        self.assertEqual(tuple(r), (True, 0))

    def test_note_and_list_filters(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          R.Scan()
          R.SetNote("Don Herminio", "  great healer  ")
          return R.Person("Don Herminio").note, #R.List(), #R.List(nil, "guild"), #R.List("healer"), #R.List("mage")""")
        self.assertEqual(tuple(r), ("great healer", 2, 1, 1, 1))

    def test_forget_a_deleted_run(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          R.Scan(); R.Forget(RUN)
          return #R.Person("Ann Smith").runs""")
        self.assertEqual(r, 0)

    def test_old_ratings_are_cleared(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          R.Scan()
          local db = R.DB()
          db["Ann Smith"].rating, db["Ann Smith"].rt = 3, 5
          db["Bg Pvp"] = { rating = 1, rt = 7, runs = {}, guid = "Player-9" }          -- only a rating: gone
          db["Kalle Eisenknie"] = { rating = 3, rt = 7, runs = {}, note = "tank" }     -- a note: stays
          OneForAllDB.peopleLFG = true
          R.DropRatings(); R.DropRatings()
          return db["Ann Smith"].rating == nil and db["Ann Smith"].rt == nil, #db["Ann Smith"].runs, db["Bg Pvp"] == nil,
                 db["Kalle Eisenknie"].note, db["Kalle Eisenknie"].rating == nil, OneForAllDB.peopleLFG == nil, #R.List()""")
        self.assertEqual(tuple(r), (True, 1, True, "tank", True, True, 3))

    def test_backfill_old_runs_once(self):
        env = make_env()
        r = env.run("""local R = FLT.Ess.Roster
          OneForAllCharDB = {}
          local n = R.Backfill()
          local again = R.Backfill()
          return n, again, #R.Person("Ann Smith").runs, R.Person("Don Herminio").runs[1].role, R.Person("Me Myself") == nil""")
        self.assertEqual(tuple(r), (1, 0, 1, "HEALER", True))

    def test_roster_pane_builds_and_selects(self):
        env = make_env(ui=True)
        r = env.run("""local R = FLT.Ess.Roster
          R.Scan()
          local pane = FLT.UI.CreateRoster(UIParent)
          pane:Refresh()
          pane:Select("Don Herminio")
          local st = R.Stats(R.Person("Don Herminio"))
          return st.n, st.role, st.heal, st.secs, R.RoleText("HEALER", true)""")
        self.assertEqual(tuple(r), (1, "HEALER", 4000, 100, "Healer (guessed)"))


class HandBackTest(unittest.TestCase):
    def test_lfg_data_goes_back_to_its_file(self):
        with tempfile.TemporaryDirectory() as wtf:
            acct = os.path.join(wtf, "Account", "1", "SavedVariables")
            char = os.path.join(wtf, "Account", "1", "Realm", "Char", "SavedVariables")
            os.makedirs(acct)
            os.makedirs(char)
            with open(os.path.join(acct, "Essential.lua"), "w", newline="") as fh:
                fh.write('\r\nOneForAllDB = {\r\n["x"] = 1,\r\n}\r\nLFGForeverDB = {\r\n["playerRatings"] = {\r\n},\r\n}\r\n'
                         'EssMobsDB = {\r\n}\r\n')
            with open(os.path.join(acct, "LFGForever.lua"), "w") as fh:
                fh.write("LFGForeverDB = { old = true }\n")
            with open(os.path.join(char, "Essential.lua"), "w", newline="") as fh:
                fh.write('\r\nOneForAllCharDB = {\r\n}\r\nLFGForeverCharDB = {\r\n["recent"] = 1,\r\n}\r\n')
            self.assertEqual(deploy.hand_back_lfg(wtf, False, "s1"), 2)
            with open(os.path.join(acct, "Essential.lua"), newline="") as fh:
                ess = fh.read()
            with open(os.path.join(acct, "LFGForever.lua"), newline="") as fh:
                lfg = fh.read()
            with open(os.path.join(char, "Essential.lua"), newline="") as fh:
                cess = fh.read()
            with open(os.path.join(char, "LFGForever.lua"), newline="") as fh:
                clfg = fh.read()
            self.assertNotIn("playerRatings", ess)
            self.assertNotIn("LFGForeverDB", ess)
            self.assertIn('OneForAllDB = {\r\n["x"] = 1', ess)
            self.assertIn("EssMobsDB = {", ess)
            self.assertTrue(lfg.startswith('LFGForeverDB = {\r\n["playerRatings"]'))
            self.assertTrue(os.path.exists(os.path.join(acct, "LFGForever.lua.bak-s1")))
            self.assertNotIn("LFGForeverCharDB", cess)
            self.assertIn("OneForAllCharDB", cess)
            self.assertIn('LFGForeverCharDB = {\r\n["recent"] = 1', clfg)
            self.assertEqual(deploy.hand_back_lfg(wtf, False, "s2"), 0)    # once
            self.assertNotIn("Essential_GroupFinder", [m for m in deploy.module_folders()])
            self.assertIn("Essential_GroupFinder", deploy.RETIRE)
            self.assertNotIn("LFGForever", deploy.RETIRE)


if __name__ == "__main__":
    unittest.main()
