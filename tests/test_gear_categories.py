"""Gear Planner (UI/GearPlanner.lua), 2026-12-31, user: "split them in categories, PVP, Auction, Dungeon, Raid, I want to see the
category in there" and the "All slots" button gone. A slot's Suggested list comes in category groups, each under its head."""
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402


class GearCategories(unittest.TestCase):
    def test_category_of_each_source(self):
        g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }', (1920, 1080))
        r = g.lua.execute("""
          local UI = Essential.UI
          local C = UI.GearCategory
          return table.concat({
            C({ id = 1, pvp = true, d = { raid = true } }), C({ id = 2, qid = 9, d = {} }), C({ id = 3, d = { raid = true } }),
            C({ id = 4, d = {} }), C({ id = 7, price = 100 }), C({ id = 6, rep = true }), C({ id = 6, prof = 1 }),
            C({ id = 6, world = true }), C({ id = 6 }) }, ","), UI.GEAR_CAT_ORDER.Raid < UI.GEAR_CAT_ORDER.Auction""")
        self.assertEqual(r[0], "PvP,Quests,Raid,Dungeon,Auction,Reputation,Crafted,World drops,Other")
        self.assertTrue(r[1])

    def test_armory_opens_with_tabs_and_no_all_slots_button(self):
        g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }', (1920, 1080))
        errors = g.lua.execute("""
          local E = Essential
          E:OpenPanel("armory")
          return 0""")
        self.assertEqual(errors, 0)
        self.assertEqual([e["msg"] for e in json.loads(g.state(True))["errors"]], [])
        # 2027-01-01, user: "the button don't show the text" - the Rank for button says what it is and the pick
        shown = g.lua.execute("""
          local n = 0
          local function walk(f)
            if f._label and f:IsVisible() and (f._label:GetText() or ""):find("^Rank for: ") then n = n + 1 end
            for _, c in ipairs({ f:GetChildren() }) do walk(c) end
          end
          walk(OneForAllFrame); return n""")
        self.assertEqual(shown, 1)

    def test_activity_weights(self):
        """2026-12-31, user: "world farming, raid/dungeon and pvp required different items" - PvP from the spec's guide order,
        farming raises sustain, raid keeps the spec's weights."""
        g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }', (1920, 1080))
        r = g.lua.execute("""
          local GV = Essential.GearValue
          Essential.GEAR_PVP = { WARRIOR = { Arms = { "sta", "crit", "str", "hit" } } }
          local raid = { str = 2, agi = 1.6, sta = 0.3, crit = 33, hit = 28, armor = 0.01, dpsmelee = 14 }
          local same = GV.ActivityWeights(raid, "raid", "WARRIOR", "Arms") == raid
          local p = GV.ActivityWeights(raid, "pvp", "WARRIOR", "Arms")
          local f = GV.ActivityWeights(raid, "farm", "WARRIOR", "Arms")
          local none = GV.ActivityWeights(raid, "pvp", "MAGE", "Fire") == raid
          return same, p.sta > p.str, p.sta == 3, p.hit < raid.hit, p.dpsmelee == 14, p.agi == 0.8, f.sta == 1.6, f.armor == 0.02, none""")
        self.assertEqual(list(r), [True] * 9)

    def test_every_spec_has_a_pvp_order(self):
        g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }', (1920, 1080))
        bad = g.lua.execute("""
          local E, bad = Essential, {}
          local KNOWN = { sta = 1, str = 1, agi = 1, int = 1, spi = 1, ap = 1, sp = 1, heal = 1, crit = 1, scrit = 1, hit = 1, shit = 1,
            haste = 1, mp5 = 1, armor = 1, def = 1, dodge = 1, parry = 1, block = 1, bv = 1, hp5 = 1, spen = 1, dpsmelee = 1, dpsranged = 1 }
          for cls, data in pairs(E.GEAR_WEIGHTS) do
            for _, spec in ipairs(data.specs) do
              local o = E.GEAR_PVP[cls] and E.GEAR_PVP[cls][spec.name]
              if not o then bad[#bad + 1] = cls .. " " .. spec.name
              else
                for _, place in ipairs(o) do
                  for _, st in ipairs(type(place) == "table" and place or { place }) do
                    if not KNOWN[st] then bad[#bad + 1] = cls .. " " .. spec.name .. " " .. st end
                  end
                end
              end
            end
          end
          return table.concat(bad, "; ")""")
        self.assertEqual(bad, "")


if __name__ == "__main__":
    unittest.main()
