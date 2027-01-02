-- Essential: your layer (2026-12-29), read from the creatures you see. Shown on the info bar ("Layer") and written with each herb / ore
-- picked (Essential_Gathering). Swapping layers is left to the LayerSwap addon (user 2027-01-02: "the normal swap layer has it already").
--   * The layer: the zone number in the GUID of a creature you see (Creature-0-<server>-<instance>-<zone>-<npc>-<spawn>). The server
--     number changes every few minutes while you stay put (2027-01-02: 52 numbers in 89 herbs of one evening), the zone number not.
local _, FLT = ...
local Y = { FRESH = 600 }
FLT.Ess.Layers = Y

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if not ok or secret(a) or secret(b) then return nil end
  return a, b
end
local function clock() return GetTime and GetTime() or time() end
local function changed() if FLT.InfoBar and FLT.InfoBar.Refresh then FLT.SafeCall("Layers", FLT.InfoBar.Refresh, "layer") end end

-- my layer ---------------------------------------------------------------------------------------------------------------------------
local mine -- { id = zone number, cont = instance (continent), at = clock of the last creature }
function Y.Layer()
  if mine and clock() - mine.at < Y.FRESH then return mine.id, mine.cont end
end
function Y.Parse(guid)
  if type(guid) ~= "string" or secret(guid) then return nil end
  local kind, cont, zone = guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-%d+%-%x+$")
  if kind ~= "Creature" and kind ~= "Vehicle" then return nil end -- (pets keep the number of where they were called)
  return zone, cont
end
function Y.See(unit)
  if call(IsInInstance) or call(UnitPlayerControlled, unit) then return end
  local id, cont = Y.Parse((call(UnitGUID, unit)))
  if not id then return end
  local old = mine
  mine = { id = id, cont = cont, at = clock() }
  if not old or old.id ~= id then changed() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a)
  if e == "PLAYER_TARGET_CHANGED" then FLT.SafeCall("Layers", Y.See, "target")
  elseif e == "UPDATE_MOUSEOVER_UNIT" then FLT.SafeCall("Layers", Y.See, "mouseover")
  elseif e == "NAME_PLATE_UNIT_ADDED" then FLT.SafeCall("Layers", Y.See, a)
  else mine = nil; changed() end -- PLAYER_ENTERING_WORLD: another continent or a dungeon, another number
end)
