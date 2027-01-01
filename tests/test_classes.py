"""What each character has learned, saved for later (UI/TrainerSpells.lua)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = r"""
-- frames that know whether they are shown and who their children are (the drawing hides rows and buttons)
local makeFrame = CreateFrame
CreateFrame = function(kind, name, parent, ...)
  local f = makeFrame(kind, name, parent, ...)
  f._kids = {}
  if parent and parent._kids then table.insert(parent._kids, f) end
  f.Show = function(s) s._hidden = false end
  f.Hide = function(s) s._hidden = true end
  f.SetShown = function(s, on) s._hidden = not on end
  f.IsShown = function(s) return not s._hidden end
  f.IsVisible = function(s) return not s._hidden end
  f.GetChildren = function(s) return unpack(s._kids) end
  return f
end
UnitClass = function() return "Hunter", "HUNTER", 3 end
UnitRace = function() return "Orc", "Orc", 2 end
UnitLevel = function() return 12 end
UnitFactionGroup = function() return "Horde", "Horde" end
IsSpellKnown = function(id) return id == 1494 end
FLT.SafeCall = function(_, fn, ...) return fn(...) end
FLT.SkinC = function(...) return ... end
FLT.TextC = function(...) return ... end
FLT.SetTex = function(t, p) t:SetTexture(p) end
FLT.Desat = function() end
FLT.CharKey = function() return "Player-1" end
RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, WARLOCK = { r = 0.53, g = 0.53, b = 0.93 } }
OneForAllDB = { chars = {
  ["Player-1"] = { name = "Hunt", class = "HUNTER", lv = 12 },
  ["Player-2"] = { name = "Lock", class = "WARLOCK", lv = 60, raceID = 2, faction = "Horde", seen = 1797400000,
    spells = { 348, 688, 172 }, done = {}, qlog = {}, demonKnown = { [6307] = true }, demonSeen = { Imp = true } },
} }
OPENED = {}
FLT.OpenPanel = function(_, k) OPENED[#OPENED + 1] = k; if PANELS[k] and PANELS[k].frame then PANELS[k].frame:Show() end end
PANELS = {}
local function btn(parent) local b = CreateFrame("Button", nil, parent); b.SetLabel = function(s, l) s.label = l end; b.SetActive = function(s, on) s.active = on end; return b end
FLT.UI = { ASSET_ROOT = "x\\", FramedPanel = function() end, OrnateFrame = function() return {} end, CloseButton = btn,
  GoldButton = function(parent, label) local b = btn(parent); b.label = label; return b end,
  AutoHideScrollBar = function() end, PlaceScrollBar = function() end, WheelStep = function() end,
  PlacePanel = function() end,
  PageHeader = function(parent) local h = { box = CreateFrame("EditBox", nil, parent) }; function h:Set(_, t) h.text = t end; return h end,
  RegisterPanel = function(spec) PANELS[spec.key] = spec end }
FLT.SkinBlizz = function(f) return f end
FLT.CLASS_WEAPONS = { HUNTER = { 2, 0 } } -- (UI/GearPlanner.lua in game)
FLT.NewFS = function(parent) local fs = parent:CreateFontString(); fs.GetStringWidth = function() return 100 end; return fs end
"""


class ClassesTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        for f in ("Data/TrainerSpells.lua", "Data/ClassQuests.lua", "Data/PetTrainers.lua", "Data/WarlockGrimoires.lua",
                  "Data/WeaponTrainers.lua", "UI/TrainerSpells.lua"):
            self.env.load(f)

    def test_saved_known_spells(self):
        r = self.env.run("""local ids = FLT.TrainerKnownIDs(); local s = {}; for _, id in ipairs(ids) do s[id] = true end
          return s[1494] or false, #ids""")
        self.assertEqual(r, (True, 1))                       # Track Beasts is the only one this hunter knows


if __name__ == "__main__":
    unittest.main()
