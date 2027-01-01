-- Essential: a sound when a herb, ore or fishing pool is near (2026-12-20, user: "for any type of gathering, is it possible a
-- configuration where we can detect a plant or mine and it does a noise when detected? one addon can do it").
-- The game does not tell addons which nodes have spawned (the yellow minimap dots cannot be read). Two ways, each a switch:
--   * found: the game picks the node as your interact target (soft targeting, the "Enable Interact Key" option; the Loot
--     sparkles module turns it on) - the node is really there. Forever gives that target only within about 15 yards.
--   * spots: a node spot you know (picked before, or imported from GatherMate2) comes within the tracking ring on the minimap
--     (Ess/TrackRing.lua: where the game's dots start) - farther, but the node may not have spawned. Needs the minimap pins.
-- Per kind (herbs, ore, fishing pools); not in combat; one sound per node for a few minutes.
local _, FLT = ..., Essential
local G, P = FLT.Ess.Gather, FLT.Ess.GatherPins
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local A = {}
FLT.Ess.GatherAlert = A
A.PICKED = 10 * 60 -- seconds a spot you picked stays quiet
A.AGAIN = 5 * 60   -- seconds before the same node sounds again
A.GAP = 2          -- seconds between two sounds at least
local KIND_LABEL = { herb = "Herb", mine = "Ore", fish = "Fishing pool" }

local DEFAULTS = { herb = false, mine = false, fish = false, found = true, spots = false, loud = false, text = true }
function A.Settings() return FLT.Ess.Sub("gatherAlert", DEFAULTS) end
function A.AnyOn() local s = A.Settings(); return s.herb or s.mine or s.fish end

-- node name -> kind: the nodes you picked and every known spot (imported ones included)
local kinds
function A.KindOf(name)
  if type(name) ~= "string" or name == "" then return nil end
  if not kinds then
    kinds = {}
    local db = G.DB()
    for n, nd in pairs(db.nodes or {}) do if type(nd) == "table" and nd.kind then kinds[n] = nd.kind end end
    for _, list in pairs(db.spots or {}) do
      for _, s in ipairs(list) do if s.node and not kinds[s.node] then kinds[s.node] = G.SpotKind(s) end end
    end
  end
  return kinds[name]
end
G.OnUpdate(function() kinds = nil end)

-- the sound and the line on screen
local heard, last = {}, -100
local function clock() return GetTime and GetTime() or 0 end
function A.Sound()
  local kit = type(SOUNDKIT) == "table" and (A.Settings().loud and SOUNDKIT.RAID_WARNING or SOUNDKIT.MAP_PING) or nil
  if kit and PlaySound then PlaySound(kit, "Master") end
end
-- id: one node (its name + where); true = it sounded
function A.Alert(kind, name, id, how)
  local s = A.Settings()
  if not (kind and s[kind]) then return false end
  if InCombatLockdown and InCombatLockdown() then return false end
  local now = clock()
  if heard[id] and now - heard[id] < A.AGAIN then return false end
  if now - last < A.GAP then return false end
  heard[id], last = now, now
  A.Sound()
  if s.text and UIErrorsFrame and UIErrorsFrame.AddMessage then
    UIErrorsFrame:AddMessage(string.format(how == "spot" and L["%s spot nearby: %s"] or L["%s found: %s"], L[KIND_LABEL[kind]], name), 1, 0.82, 0)
  end
  return true
end

-- found: the interact target is a known herb, ore or pool
function A.OnSoftTarget()
  local s = A.Settings()
  if not (s.found and A.AnyOn()) then return end
  if not (UnitExists and UnitExists("softinteract")) then return end
  local name = UnitName("softinteract")
  if issecretvalue and issecretvalue(name) then return end
  local kind = A.KindOf(name)
  if not kind then return end
  -- where: the player's place, rounded to ~30 yards, so two nodes of a kind are told apart
  local where = ""
  local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
  if HBD then
    local x, y, map = HBD:GetPlayerZonePosition()
    if x then where = string.format("%s:%d:%d", tostring(map), math.floor(x * 200), math.floor(y * 200)) end
  end
  A.Alert(kind, name, "f:" .. name .. ":" .. where, "found")
end

-- spots: called by the minimap pins every quarter second with each pin's distance (GatherPins.lua P.NearTick)
-- (yards: the tick's distance limit, worked out once per tick)
function A.OnPin(f, d, yards)
  if type(d) ~= "number" then return end
  local s = A.Settings()
  if not (s.spots and f and f.spot) then return end
  if d > (yards or P.NearYards()) then return end
  local kind = G.SpotKind(f.spot)
  if not (kind and s[kind]) then return end
  if f.spot.last and time() - f.spot.last < A.PICKED then return end -- (you just picked it)
  A.Alert(kind, f.spot.node or "?", f.spot, "spot")
end
P.onDistance = A.OnPin

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_SOFT_INTERACT_CHANGED")
ev:SetScript("OnEvent", function() FLT.SafeCall("GatherAlert", A.OnSoftTarget) end)

-- the switches: Quality of Life > Gathering nodes (after the pins' rows)
local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local g = group(c, "Gathering nodes")
  local s = A.Settings
  check(g, "Sound for herbs", "A sound when a herb is near.", "How it finds them: the two switches below.", nil, nil,
    function() return s().herb end, function(v) s().herb = v end)
  check(g, "Sound for ore", "A sound when a mining node is near.", nil, nil, nil, function() return s().mine end, function(v) s().mine = v end)
  check(g, "Sound for fishing pools", "A sound when a fishing pool is near.", nil, nil, nil, function() return s().fish end, function(v) s().fish = v end)
  check(g, "When the game finds it", "The node is really there: the game picks it as your interact target.",
    "Needs the interact key (Options > Controls > Enable Interact Key, or the Loot sparkles module). The game only does this within about 15 yards.",
    nil, 20, function() return s().found end, function(v) s().found = v end)
  check(g, "When a known spot is near", "A spot where you picked before comes into the tracking ring of the minimap.",
    "Farther than the interact target, but the node may not have spawned (the game does not tell addons). Needs Nodes on the minimap.",
    nil, 20, function() return s().spots end, function(v) s().spots = v end)
  check(g, "Louder sound", "The raid warning sound instead of the map ping.", nil, nil, 20,
    function() return s().loud end, function(v) s().loud = v; A.Sound() end)
  check(g, "Line on screen", "Also names the node in the middle of the screen.", nil, nil, 20,
    function() return s().text end, function(v) s().text = v end)
end
A._reset = function() heard, last, kinds = {}, -100, nil end -- (tests)
