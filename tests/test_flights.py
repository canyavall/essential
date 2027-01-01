"""Flight times (addons/Essential/Flights.lua): the measured time first, also for the legs of a longer route."""
import os
import unittest

from lupa.lua51 import LuaRuntime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

STUBS = r"""
now, frames, tickers, hooks, speed, taxi, tip = 0, {}, {}, {}, 30, false, nil
local function any() -- a widget that takes every call
  local w = { scripts = {} }
  return setmetatable(w, { __index = function(_, k)
    if k == "SetScript" or k == "HookScript" then return function(self, e, f) self.scripts[e] = f end end
    if k == "GetFont" then return function() return "f", 10, "" end end
    if k == "GetStringWidth" then return function() return 30 end end
    if k == "SetText" then return function(self, t) self.said = t end end
    if k:match("^[A-Z]") then return function() return k:match("^Create") and any() or nil end end
  end })
end
function CreateFrame(_, name) local f = any(); if name then _G[name] = f end; frames[#frames + 1] = f; return f end
UIParent, GameTooltip = any(), any()
rawset(GameTooltip, "AddLine", function(_, t) tip = t end)
function wipe(t) for k in pairs(t) do t[k] = nil end end
function hooksecurefunc(n, f) local o = _G[n]; _G[n] = function(...) o(...); f(...) end end
function GetTime() return now end
function UnitOnTaxi() return taxi end
function GetUnitSpeed() return speed end
C_Timer = { After = function(_, f) f() end, NewTicker = function(_, f)
  local t = { f = f, Cancel = function(self) self.off = true end }; tickers[#tickers + 1] = t; return t end }
names = { "Undercity, Tirisfal", "Kargath, Badlands", "Grom'gol, Stranglethorn", "Booty Bay, Stranglethorn" }
ids = { 11, 21, 20, 18 }
function NumTaxiNodes() return 4 end
function TaxiNodeGetType(i) return i == here and "CURRENT" or "REACHABLE" end
function TaxiNodeName(i) return names[i] end
function GetTaxiMapID() return 1 end
C_TaxiMap = { GetAllTaxiNodes = function() local t = {}; for i, id in ipairs(ids) do t[i] = { slotIndex = i, nodeID = id } end; return t end }
function GetNumRoutes(i) return math.abs(i - here) end
function TaxiGetNodeSlot(_, hop, from) return here + hop - (from and 1 or 0) end
function TakeTaxiNode() end
function TaxiRequestEarlyLanding() end
function TaxiNodeOnButtonEnter() end
OneForAllDB, here = { flightFactor = 0.95 }, 1
FLT = { UI = setmetatable({ ASSET_ROOT = "", GoldButton = any, makeTexture = any }, { __index = function() return nil end }),
  QoL = { Get = function(k) return k == "flightTimes" or nil end, Set = function() end },
  SafeCall = function(_, f, ...) return f(...) end, SetTex = function() end, NewFS = any }
function time_of(i) tip = nil; TaxiNodeOnButtonEnter({ GetID = function() return i end }); return tip end
function fly(i, secs, sp, early)
  TakeTaxiNode(i); taxi, speed = true, sp
  for _, f in ipairs(frames) do local e = f.scripts.OnEvent; if e then e(f, "PLAYER_CONTROL_LOST") end end
  local t = tickers[#tickers]
  for s = 1, secs do
    now = now + 1
    if s == early then TaxiRequestEarlyLanding() end
    if s == secs then taxi = false end
    if not t.off then t.f() end
  end
end
"""


class FlightTest(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(STUBS)
        for f in ("Data/FlightPaths.lua", "Flights.lua"):
            with open(os.path.join(ROOT, "addons", "Essential", f), encoding="utf-8") as h:
                self.lua.eval("function(s, n) assert(loadstring(s, n))('Essential', FLT) end")(h.read(), f)

    def saved(self, key):
        return self.lua.eval("function(k) return OneForAllDB.flightTimes[k] end")(key)

    def test_a_measured_leg_counts_in_a_longer_route(self):
        # 14837 + 9376 + 2422 yards at 30 a second
        self.assertEqual(self.lua.eval("time_of(4)"), "Flight time: 14:51")
        self.lua.execute("fly(2, 294, 50)") # Undercity > Kargath is flown at 50
        self.assertEqual(self.lua.eval("time_of(2)"), "Flight time: 4:54")
        self.assertEqual(self.lua.eval("time_of(4)"), "Flight time: 11:30")
        self.assertIsNone(self.lua.eval("OneForAllDB.flightRatio")) # and does not shorten every other route
        self.assertIsNone(self.lua.eval("OneForAllDB.flightFactor"))
        self.lua.execute("fly(4, 572, 50)")
        self.assertEqual(self.lua.eval("time_of(4)"), "Flight time: 9:32")

    def test_an_early_landing_by_any_button_is_not_kept(self):
        self.lua.execute("fly(4, 600, 30, 400)")
        self.assertIsNone(self.saved("Undercity, Tirisfal>Booty Bay, Stranglethorn"))

    def test_a_slower_flight_than_the_last_one_is_measured_anew(self):
        self.lua.execute("OneForAllDB.flightTimes = { ['Undercity, Tirisfal>Kargath, Badlands'] = 294 }; fly(2, 497, 30)")
        self.assertEqual(self.saved("Undercity, Tirisfal>Kargath, Badlands"), 497)


if __name__ == "__main__":
    unittest.main()
