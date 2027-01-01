"""The Reputation tab (UI/Reputation.lua): the factions in the groups of the game's own reputation window."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env as auction_env  # noqa: E402

GAME = r"""
local UI = FLT.UI
UnitFactionGroup = function() return "Horde", "Horde" end
FLT.DOT = "-"
UI.Column = UI.Column or function() end
UI.AutoHideScrollBar = UI.AutoHideScrollBar or function() end
local PANEL
local reg = UI.RegisterPanel
UI.RegisterPanel = function(spec) REP = spec; if reg then reg(spec) end end
UI.ArmoryKit = { GOLD = { 1, 1, 1 }, TEXT = { 1, 1, 1 }, DIM = { 1, 1, 1 }, prefs = function() return {} end, slotWord = function(w) return w end,
  itemName = function(_, n) return n end, setItemIcon = function() end, qualityColor = function() return 1, 1, 1 end, ownedWhere = function() end,
  sideOK = function(f) return f.side ~= "A" end, setFontSize = function() end, itemTooltip = function() end, itemClick = function() end,
  newText = function(p) return p:CreateFontString() end,
  scrollList = function(p) local s = CreateFrame("ScrollFrame", nil, p); s.child = CreateFrame("Frame", nil, s); return s end }
FLT.ARMORY_REPUTATION = {
  { id = 529, n = "Argent Dawn", st = 1, v = {}, i = { { 1, "Manna Biscuit", nil, 1, 1, 4, "other" } } },
  { id = 21, n = "Booty Bay", st = 1, v = {}, i = {} }, { id = 510, n = "The Defilers", st = 1, side = "H", v = {}, i = {} },
  { id = 509, n = "League of Arathor", st = 1, side = "A", v = {}, i = {} }, { id = 270, n = "Zandalar Tribe", st = 0, v = {}, i = {} } }
SAVED = { { n = "Orgrimmar", id = 76, st = 6, v = 10, m = 12000, h = "Horde" }, { n = "Newcomers", id = 9001, st = 4, v = 5, m = 3000, h = "Horde" },
  { n = "Darkmoon Faire", id = 909, st = 4, v = 0, m = 3000, h = "Sonstiges" }, { n = "Argent Dawn", id = 529, st = 5, v = 7, m = 6000, h = "Sonstiges" } }
FLT.Who = { RepList = function() return SAVED end, Standing = function(id)
  for _, r in ipairs(SAVED) do if r.id == id then return r.st, r.v, r.m, r.n end end return false end }
"""


class ReputationTest(unittest.TestCase):
    def test_groups_of_the_game(self):
        env = auction_env()
        env.run(GAME)
        env.load("UI/Reputation.lua")
        r = env.run("""local out = {}
          for _, g in ipairs(REP.create(CreateFrame("Frame"))._groups()) do
            local names = {}
            for i, e in ipairs(g.list) do names[i] = e.name .. ":" .. (e.st and (e.st .. "/" .. (e.v or "?") .. "/" .. (e.m or "?")) or "-") end
            out[#out + 1] = g.key .. "=" .. g.label .. "=" .. table.concat(names, ",")
          end
          return table.concat(out, "|")""")
        self.assertEqual(r.split("|"), [
            "home=Horde=Newcomers:4/5/3000,Orgrimmar:6/10/12000",       # a faction we do not know: where the game has it
            "forces=Horde Forces=The Defilers:-",                       # not met yet; the other side's is left out
            "cartel=Steamwheedle Cartel=Booty Bay:-",
            "other=Other=Argent Dawn:5/7/6000,Darkmoon Faire:4/0/3000",
            "later=Not in Forever yet=Zandalar Tribe:-"])


if __name__ == "__main__":
    unittest.main()
