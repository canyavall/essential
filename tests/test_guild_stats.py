"""Guild stats (addons/Essential_Guild/GuildStats.lua): members by class and profession, raid attunements, the Stats view."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_guild  # noqa: E402


class GuildStatsTest(unittest.TestCase):
    setUp = test_guild.GuildTest.setUp  # (the Guild tests' game and files, without running their tests again)

    def test_class_counts(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          table.insert(ROSTER, { "Bo-Larriane", "Member", 3, 60, "Warrior", "", "", "", true, 0, "WARRIOR", 0, 0, false, false, 0, "G-4" })
          local c = G.ClassCounts(G.List("", false))
          return #c, c[1].key, c[1].n, c[1].max, c[2].key, c[2].n, c[2].max""")
        self.assertEqual(r, (3, "WARRIOR", 2, 2, "MAGE", 1, 0))

    def test_profession_counts(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          FLT.GuildProfessionsOf = function(n)
            if n == "Grom" then return { Blacksmithing = { skill = 300 }, Mining = { skill = 280 } } end
            if n == "Sylv" then return { Tailoring = { skill = 300 } } end
          end
          local c = G.ProfessionCounts(G.List("", false))
          local by = {}
          for _, p in ipairs(c) do by[p.key] = p.n .. "/" .. p.max end
          return #c, by.Blacksmithing, by.Mining, by.Tailoring""")
        self.assertEqual(r, (3, "1/1", "1/0", "1/1"))

    def test_raid_attunements_you_and_sharers(self):
        r = self.env.run("""local G = FLT.Ess.Guild
          local e = { name = "Molten Core", item = 1, raid = true }
          FLT.Attune = {
            List = function() return { e, { name = "Scarlet Key", item = 2, raid = false } } end,
            Guild = function() return { Grom = { q = { [5] = true } }, Ann = { q = {} } } end,
            Mine = function() return {}, {} end,
            Graph = function() return {} end,
            Progress = function(_, _, q) return { attuned = q[5] == true } end,
          }
          local c = G.RaidCounts()
          return #c, c[1].name, c[1].attuned, c[1].known""")
        self.assertEqual(r, (1, "Molten Core", 1, 3))

    def test_stats_view_draws(self):
        r = self.env.run("""
          local f = PANELS.essguild.create(CreateFrame("Frame")); f:Show(); f:Refresh()  -- the tab builds with the view
          local G = FLT.Ess.Guild
          FLT.GuildProfessionsOf = function(n) if n == "Grom" then return { Mining = { skill = 300 } } end end
          RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
          local v = G.NewStats(CreateFrame("Frame"))
          v:Set(G.List("", false))
          return #v.list""")
        self.assertEqual(r, 3)


if __name__ == "__main__":
    unittest.main()
