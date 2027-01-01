"""One-button fishing (Ess/Fishing.lua): the button's macro (cast, or the best lure the skill allows), double right-click
arming the second click, and the Fish key reeling in while Fishing is channelled."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

SETUP = r"""
local FLT = ...
FLT.Ess = FLT.Ess or {}
FLT.SafeCall = function(_, fn, ...) return pcall(fn, ...) end
local subs = {}
FLT.Ess.Sub = function(k, d) subs[k] = subs[k] or d; return subs[k] end
GetSpellInfo = function(id) return id == 7620 and "Fishing" or nil end
POLE, LURED, SKILL, BAGS, COMBAT, CHANNEL = true, false, 120, {}, false, nil
GetInventoryItemID = function() return POLE and 6256 or 25 end
GetItemInfoInstant = function(id) if id == 6256 then return id, "Weapon", "Fishing Poles", "INVTYPE_2HWEAPON", 1, 2, 20 end return id, "Weapon", "x", "x", 1, 2, 7 end
GetWeaponEnchantInfo = function() return LURED end
GetNumSkillLines = function() return 2 end
GetSkillLineInfo = function(i) if i == 1 then return "Secondary Skills", true end return "Fishing", false, nil, SKILL end
GetItemCount = function(id) return BAGS[id] or 0 end
InCombatLockdown = function() return COMBAT end
UnitChannelInfo = function() return CHANNEL end
IsModifierKeyDown = function() return false end
NOW, CX, CY = 10, 100, 100
GetTime = function() return NOW end
GetCursorPosition = function() return CX, CY end
WorldFrame = {}
GetMouseFoci = function() return { WorldFrame } end
BOUND = {}
SetOverrideBindingClick = function(_, _, key, btn) BOUND[key] = "click:" .. btn end
SetOverrideBinding = function(_, _, key, action) BOUND[key] = action end
ClearOverrideBindings = function() BOUND = {} end
TIMERS = {}
C_Timer = { After = function(_, fn) TIMERS[#TIMERS + 1] = fn end }
GetBindingKey = function(name) return name == "CLICK EssFishButton:LeftButton" and "SPACE" or nil end
"""


class FishingTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(SETUP)
        self.env.load("Ess/Fishing.lua")

    def test_macro_and_lures(self):
        r = self.env.run("""
          local F = FLT.Ess.Fishing
          local a = F.Macro()                        -- no lure in the bags: cast
          BAGS = { [6529] = 2, [6532] = 1 }
          local b = F.Macro()                        -- best the skill allows: Bright Baubles (100)
          SKILL = 60
          local c = F.Macro()                        -- skill 60: Shiny Bauble
          LURED = true
          local d = F.Macro()                        -- lure on: cast
          LURED = false; FLT.Ess.Fishing.Settings().autoLure = false
          local e = F.Macro()
          return a, b, c, d, e
        """)
        self.assertEqual(tuple(r), ("/cast Fishing", "/use item:6532\n/use 16", "/use item:6529\n/use 16", "/cast Fishing", "/cast Fishing"))

    def test_double_click_and_reel(self):
        r = self.env.run("""
          local F = FLT.Ess.Fishing
          local function click(held, dx)
            F.OnMouse("GLOBAL_MOUSE_DOWN", "RightButton")
            NOW = NOW + (held or 0.1); CX = CX + (dx or 0)
            F.OnMouse("GLOBAL_MOUSE_UP", "RightButton")
          end
          click(0.5)                                 -- held: camera turning
          local held = BOUND.BUTTON2
          click(0.1, 40)                             -- moved: dragging
          local moved = BOUND.BUTTON2
          click()
          local armed = BOUND.BUTTON2
          F._button:GetScript("PostClick")(F._button)  -- the second click cast: binding gone
          local after = BOUND.BUTTON2
          click(); for _, fn in ipairs(TIMERS) do fn() end   -- no second click: the window runs out
          local expired = BOUND.BUTTON2
          POLE = false; click()
          local nopole = BOUND.BUTTON2
          POLE = true; CHANNEL = "Fishing"; click()
          local fishing = BOUND.BUTTON2              -- the right-click loots the bobber
          F.OnChannel(true)
          local reel = BOUND.SPACE
          F.OnChannel(false)
          return held, moved, armed, after, expired, nopole, fishing, reel, BOUND.SPACE
        """)
        self.assertEqual(tuple(r), (None, None, "click:EssFishButton", None, None, None, None, "INTERACTTARGET", None))

    def test_off_with_forever_fishing(self):
        r = self.env.run("""
          FLT.Ess.Modules = { isLoaded = function(n) return n == "ForeverFishing" end }
          return FLT.Ess.Fishing.CanArm()
        """)
        self.assertFalse(r)


if __name__ == "__main__":
    unittest.main()
