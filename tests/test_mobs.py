"""Mob tooltip: kills from PARTY_KILL, looted corpses and drop rates from the loot window's sources."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env as auction_env  # noqa: E402

WOLF1 = "Creature-0-5250-0-12-525-0000AAAA01"
WOLF2 = "Creature-0-5250-0-12-525-0000AAAA02"
GAME = r"""
IsFishingLoot = function() return false end
LOOT = {}
GetNumLootItems = function() return #LOOT end
GetLootSlotLink = function(s) local x = LOOT[s]; return x.id and ("|Hitem:" .. x.id .. "::|h[" .. x.name .. "]|h") or nil end
GetLootSourceInfo = function(s) return unpack(LOOT[s].src) end
"""


def make_env():
    env = auction_env()
    env.run(GAME)
    env.load("Ess/Creatures.lua")
    env.load("Ess/Mobs.lua")
    env.load("Ess/MobsUI.lua")
    return env


class MobsTest(unittest.TestCase):
    def test_kills_drops_and_tooltip(self):
        env = make_env()
        r = env.run(f"""
          local MB = FLT.Ess.Mobs
          local f = MB._frame
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "{WOLF1}")
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "{WOLF2}")
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "Player-1-OTHER")       -- a player: not a mob
          -- area loot: two wolves, meat from both, one fang from wolf 2, coins
          LOOT = {{ {{ id = 769, name = "Chunk of Boar Meat", src = {{ "{WOLF1}", 1, "{WOLF2}", 1 }} }},
                   {{ id = 5, name = "Fang", src = {{ "{WOLF2}", 1 }} }},
                   {{ src = {{ "{WOLF1}", 0 }} }} }}
          f._scripts.OnEvent(f, "LOOT_READY")
          f._scripts.OnEvent(f, "LOOT_OPENED")                 -- same window again
          LOOT = {{ {{ id = 2318, name = "Light Leather", src = {{ "{WOLF1}", 1 }} }} }}
          f._scripts.OnEvent(f, "LOOT_READY")                  -- skinning the same corpse: no drop
          local n = MB.DB().npcs[525]
          UNITS.mouseover = {{ guid = "{WOLF1}" }}
          local tt = {{ lines = {{}}, GetUnit = function() return "Wolf", "mouseover" end,
            AddLine = function(self, t) self.lines[#self.lines + 1] = t end,
            AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = l .. "=" .. r end }}
          MB.OnUnitTooltip(tt)
          return n.k, n.l, n.items[769], n.items[5], n.items[2318], tt.lines[1], tt.lines[2], tt.lines[3], MB.TipLines(1)
        """)
        self.assertEqual(r, (2, 2, 2, 1, None, "Killed 2  ·  looted 2", "  Chunk of Boar Meat=100%", "  Fang=50%", None))

    def test_empty_corpse_counts(self):
        env = make_env()
        r = env.run(f"""
          local MB = FLT.Ess.Mobs
          local f = MB._frame
          UnitIsDead = function(u) return UNITS[u] and UNITS[u].dead end
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "{WOLF1}")
          LOOT = {{}}
          UNITS.target = {{ guid = "{WOLF1}", dead = false }}
          f._scripts.OnEvent(f, "LOOT_READY")                  -- (a living target: pickpocket, not a corpse)
          local alive = MB.DB().npcs[525].l
          UNITS.target.dead = true
          f._scripts.OnEvent(f, "LOOT_READY")                  -- empty window, the corpse is the target
          f._scripts.OnEvent(f, "LOOT_OPENED")                 -- same window again
          UNITS.target = nil
          return alive, MB.DB().npcs[525].l, MB.TipLines(525)[1][1]
        """)
        self.assertEqual(tuple(r), (0, 1, "Killed 1  ·  looted 1"))

    def test_names_zones_and_tab(self):
        env = make_env()
        r = env.run(f"""
          local MB, MUI = FLT.Ess.Mobs, FLT.Ess.MobsUI
          local f = MB._frame
          UNITS.target = {{ guid = "{WOLF1}", name = "Gray Wolf", level = 12 }}
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "{WOLF1}")
          UNITS.target = {{ guid = "{WOLF2}", name = "Gray Wolf", level = 14 }}
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "{WOLF2}")
          f._scripts.OnEvent(f, "PARTY_KILL", "Player-1-ME", "Creature-0-1-0-1-99-0001")   -- never seen: no name
          LOOT = {{ {{ id = 2318, name = "Light Leather", src = {{ "{WOLF1}", 1 }} }} }}
          f._scripts.OnEvent(f, "LOOT_READY")
          FLT.Ess.Auction.Record({{ [2318] = {{ 40, 1, "Light Leather" }} }})
          local n = MB.DB().npcs[525]
          local byName = MUI.Matches("wolf")
          local byZone = MUI.Matches("silith")
          local byDrop = MUI.Matches("leather")
          local over1 = MUI.Matches(">1")
          local all = MUI.Matches("", "value")
          MUI.Open()
          local sel = MUI._state.selected
          FLT.Ess.Sub("mobsTab", {{}}).zones = true
          MUI._panel:Refresh()
          local groups = MUI.ByZone(MUI.Matches(""))
          return n.name, n.lo, n.hi, n.zones.Silithus, #byName, #byZone, #byDrop, #over1, all[1], MUI.PerCorpse(n),
                 sel, MUI._state.selected, groups[1].zone, groups[1].kills
        """)
        # 40 less the auction house's cut; grouped: a zone's heading is never the selection; Silithus has all three kills
        self.assertEqual(r, ("Gray Wolf", 12, 14, 2, 1, 2, 1, 1, 525, 38, 525, 525, "Silithus", 3))

    def test_zones_fold(self):
        env = make_env()
        r = env.run("""
          local MB, MUI = FLT.Ess.Mobs, FLT.Ess.MobsUI
          local npcs = MB.DB().npcs
          npcs[1] = { name = "Boar", k = 9, l = 0, items = {}, zones = { Durotar = 9 } }
          npcs[2] = { name = "Crab", k = 2, l = 0, items = {}, zones = { Durotar = 2 } }
          npcs[3] = { name = "Wolf", k = 5, l = 0, items = {}, zones = { Mulgore = 5 } }
          FLT.Ess.Sub("mobsTab", {}).zones = true
          GetRealZoneText = function() return "Mulgore" end
          MUI.Open()
          local here, sel = MUI._list(), MUI._state.selected   -- the zone you are in is open
          MUI._fold("Durotar"); MUI._fold("Mulgore")
          local other = MUI._list()
          MUI._state.text = "wolf"; MUI._panel:Refresh()       -- searching: open
          local found = MUI._list()
          MUI._state.text = ""; FLT.Ess.Sub("mobsTab", {}).zones = nil; MUI._panel:Refresh()
          GetRealZoneText = nil
          return here, sel, other, found, MUI._list()
        """)
        self.assertEqual(r, ("+Durotar -Mulgore 3", 1, "-Durotar 1 2 +Mulgore", "-Mulgore 3", "1 3 2"))

    def test_rare_drops_keep_decimals_and_search_is_shown(self):
        env = make_env()
        r = env.run("""
          local MB, MUI = FLT.Ess.Mobs, FLT.Ess.MobsUI
          MB.DB().npcs[1] = { name = "Boar", k = 400, l = 400, items = { [5] = 1 }, zones = {} }
          MUI.Open()
          MUI._panel.box = { SetText = function(_, t) BOX = t end }
          MUI.Open("boar")
          return MB.TipLines(1)[2][2], BOX, MUI._state.text
        """)
        self.assertEqual(r, ("0.25%", "boar", "boar"))

    def test_npc_id(self):
        env = make_env()
        r = env.run("""local M = FLT.Ess.Mobs
          return M.NpcID("Creature-0-1-2-3-4567-89AB"), M.NpcID("Player-1-ABC"), M.NpcID("GameObject-0-1-2-3-1731-0"), M.NpcID(nil)""")
        self.assertEqual(r, (4567, None, None, None))


if __name__ == "__main__":
    unittest.main()
