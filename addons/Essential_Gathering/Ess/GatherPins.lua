-- Essential: the gathering nodes on the world map and the minimap (2026-12-17, replaces GatherMate2's pins). The nodes are
-- the spots of Ess/Gather.lua: every herb and ore you pick, plus GatherMate2's nodes imported once at login. Drawn with
-- HereBeDragons-Pins (Libs). The icon is the item the node gives; hovering shows the times picked and the auction prices.
-- While GatherMate2 is still loaded it draws its own pins, so these stay off (no double icons).
local _, FLT = ..., Essential
local G = FLT.Ess.Gather

local P = {}
FLT.Ess.GatherPins = P
P.SIZE = { world = 12, mini = 14 } -- (world: 18 was too big, user 24.12.)
-- pictures without a background (tools/gather_icons.py; user 24.12.: "the background" of the icons); an item without one keeps
-- the game's square icon
P.ART = "Interface\\AddOns\\Essential_Gathering\\Ess\\icons\\"
P.ICON = { herb = P.ART .. "inv_misc_flower_02", mine = P.ART .. "inv_ore_copper_01", fish = P.ART .. "inv_misc_fish_02" }

-- the node's icon (a game icon is cut round on the world map; on the minimap masks don't take); near you on the minimap (P.Near) the icon
-- goes and only a ring stays, so the game's yellow tracking dot shows inside it when the node is there (as GatherMate2
-- did; user 18.12.: "icons of the plants must stay ... nearby a circle, only border"). Always in colour: the grey icons of
-- nodes picked or found empty are gone (user 2026-12-28: "is not needed")
P.COLOR = { herb = { 0, 1, 0 }, mine = { 1, 0, 0 }, fish = { 1, 1, 0 } } -- the ring, in GatherMate2's colours (user 24.12.: "the green circles")
P.CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
P.NEAR_RING = "Interface\\AddOns\\Essential_Gathering\\Ess\\gather_ring" -- (rr_ring_w is a square)
P.NEAR_KEEP = 1.05 -- a ring turns back into the icon only this much farther out, so it does not flip at the edge
P.NEAR_SCALE = 1.0 -- the switch to the ring: at the tracking ring (Ess/TrackRing.lua: where the game's dots start)

local DEFAULTS = { world = true, minimap = true }
function P.Settings() return FLT.Ess.Sub("gatherPins", DEFAULTS) end

local function pinsLib() return LibStub and LibStub("HereBeDragons-Pins-2.0", true) end
local function gm2Loaded()
  local M = FLT.Ess.Modules
  return _G.GatherMate2 ~= nil or (M and M.isLoaded and M.isLoaded("GatherMate2")) or false
end
function P.Active(where) return P.Settings()[where] and not gm2Loaded() and pinsLib() ~= nil end

-- WHAT THE WORLD MAP SHOWS (the bar under the map, UI/MapBar.lua): kinds and single nodes can be hidden; the minimap is not changed
-- settings: noKind = { [herb | mine | fish] = true }, noNode = { [node name] = true }
P.rev = 0 -- goes up with every change of what is hidden or known
local function hidden(which) local s = P.Settings(); if type(s[which]) ~= "table" then s[which] = {} end return s[which] end
local function kindOf(s) return G.SpotKind(s) or "herb" end
function P.CanShow() return not gm2Loaded() and pinsLib() ~= nil end
function P.KindShown(kind) return P.Settings().world and not hidden("noKind")[kind] or false end
function P.ShowKind(kind, on)
  local s, no = P.Settings(), hidden("noKind")
  if on and not s.world then s.world = true; no.herb, no.mine, no.fish = true, true, true end -- (all were off: only this one comes back)
  no[kind] = not on or nil
  P.rev = P.rev + 1
end
function P.NodeHidden(name) return hidden("noNode")[name] == true end
function P.ShowNode(name, on) hidden("noNode")[name] = not on or nil; P.rev = P.rev + 1 end
-- the nodes of a kind known on a map: { { name, count, hidden }, ... } by name
function P.NodesOn(map, kind)
  local by, out = {}, {}
  for _, s in ipairs(map and G.SpotsOn(map) or {}) do
    if s.node and kindOf(s) == kind then
      local n = by[s.node]
      if not n then n = { name = s.node, count = 0, hidden = P.NodeHidden(s.node) }; by[s.node] = n; out[#out + 1] = n end
      n.count = n.count + 1
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end
function P.AnyHidden(map, kind)
  for _, n in ipairs(P.NodesOn(map, kind)) do if n.hidden then return true end end
  return false
end
local function worldSpots(spots)
  local kinds, nodes = hidden("noKind"), hidden("noNode")
  if not next(kinds) and not next(nodes) then return spots end
  local out = {}
  for _, s in ipairs(spots) do if not kinds[kindOf(s)] and not nodes[s.node or ""] then out[#out + 1] = s end end
  return out
end

-- the node's icon: the item it gives most, else its kind's
local iconCache = {}
function P.Icon(s)
  local key = s.node or "?"
  if iconCache[key] then return iconCache[key] end
  local id = G.NodeItems(s.node)[1]
  local own = id and FLT.Ess.GatherIcons and FLT.Ess.GatherIcons[id]
  local ic = own and P.ART .. own or id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
  ic = ic or P.ICON[G.SpotKind(s) or "herb"]
  iconCache[key] = ic
  return ic
end

-- smooth when small (user 24.12.: "pixelated"): a 64 px icon shown this small needs its smaller versions ("TRILINEAR") and
-- must not be moved to whole pixels. Our own pictures are made at about the size they are shown at (16 px): "LINEAR", as mixing in
-- a smaller version blurs them (user 24.12.)
local function setTex(tex, file, filter) tex:SetTexture(file, nil, nil, filter or "TRILINEAR") end
local function smooth(tex)
  if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false); tex:SetTexelSnappingBias(0) end
end

-- the pin's picture: our own is shown whole, a game icon without its frame and (world map) round
local function setIcon(f, icon)
  local own = type(icon) == "string" and icon:sub(1, #P.ART) == P.ART
  if own then f.tex:SetTexCoord(0, 1, 0, 1) else f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
  if f.mask and f.masked == own then
    f.masked = not own
    if own then f.tex:RemoveMaskTexture(f.mask) else f.tex:AddMaskTexture(f.mask) end
  end
  setTex(f.tex, icon, own and "LINEAR" or nil)
end

-- pin frames, reused; one pool per place
local pools = { world = {}, mini = {} }
local function pin(where, i)
  local pool = pools[where]
  local f = pool[i]
  if f then return f end
  f = CreateFrame("Button", nil, where == "mini" and Minimap or UIParent)
  f:SetSize(P.SIZE[where], P.SIZE[where])
  f.ring = f:CreateTexture(nil, "ARTWORK")
  setTex(f.ring, P.NEAR_RING); smooth(f.ring)
  f.ring:SetAllPoints()
  f.ring:Hide()
  f.tex = f:CreateTexture(nil, "ARTWORK"); smooth(f.tex)
  f.tex:SetAllPoints()
  local mask = where == "world" and f.CreateMaskTexture and f:CreateMaskTexture()
  if mask and f.tex.AddMaskTexture and f.tex.RemoveMaskTexture then
    mask:SetTexture(P.CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "TRILINEAR"); smooth(mask)
    mask:SetAllPoints(f.tex)
    f.mask, f.masked = mask, false -- (put on in setIcon)
  end
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.title)
    GameTooltip:Show() -- Gather.lua's Show hook adds the picks and prices (G.OnPinTooltip)
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pool[i] = f
  return f
end

-- puts the spots of map on the world map / the minimap; returns how many. keep: pins that already show just these spots stay
-- (only their icon is set again), as taking them off and on again makes them flash
local placedMap = {}
local function place(where, map, keep)
  local lib = pinsLib()
  if not lib then return 0 end
  local active = map and P.Active(where == "world" and "world" or "minimap")
  local spots = active and G.SpotsOn(map) or {}
  if where == "world" then spots = worldSpots(spots) end
  local shown = P._placed and P._placed[where]
  local same = keep and active and placedMap[where] == map and shown == #spots
  -- (as many, but maybe others: a spot told by the guild became yours)
  if same then for i, s in ipairs(spots) do if pools[where][i].spot ~= s then same = false; break end end end
  if same then
    for i, s in ipairs(spots) do setIcon(pools[where][i], P.Icon(s)) end
    return shown
  end
  placedMap[where] = active and map or nil
  local ref = "Essential" .. where
  if where == "world" then lib:RemoveAllWorldMapIcons(ref) else lib:RemoveAllMinimapIcons(ref) end
  for _, f in ipairs(pools[where]) do f:Hide() end
  P._placed = P._placed or {}
  P._placed[where] = 0
  if where == "mini" then P._look() end
  if not active then return 0 end
  local HBD = where == "mini" and LibStub("HereBeDragons-2.0", true)
  local n = 0
  for _, s in ipairs(spots) do
    n = n + 1
    local f = pin(where, n)
    f.zone, f.title = map, s.node
    f.coords = math.floor(s.x * 10000 + 0.5) * 1000000 + math.floor(s.y * 10000 + 0.5) * 100 -- (GatherMate2's encoding, G.OnPinTooltip)
    f.spot, f.where = s, where
    f.wx, f.wy, f.winst = nil, nil, nil -- (the minimap's pins: the spot in world yards, for P.NearTick)
    if HBD and HBD.GetWorldCoordinatesFromZone then f.wx, f.wy, f.winst = HBD:GetWorldCoordinatesFromZone(s.x, s.y, map) end
    setIcon(f, P.Icon(s))
    local c = P.COLOR[G.SpotKind(s)] or P.COLOR.herb
    f.ring:SetVertexColor(c[1], c[2], c[3], 1)
    f.near = nil; P.Near(f, false)
    if where == "world" then lib:AddWorldMapIconMap(ref, f, map, s.x, s.y, 0)
    else lib:AddMinimapIconMap(ref, f, map, s.x, s.y, false, false) end
  end
  P._placed[where] = n
  if where == "mini" then P.NearTick() end -- (rings at once, not an icon first)
  return n
end

-- a minimap pin within the tracking distance (Ess/TrackRing.lua, /ess ring) turns into a hollow ring in its colour, so the
-- game's yellow tracking dot shows through it (as GatherMate2 did; user 17.12.: "always icon, can't see the yellow dot")
-- (user 17./18.12.: "the circle should happen when close and no plant", "the circle ... should be yellow", "the icon never
-- disappears")
function P.Near(f, near)
  near = near and true or false
  if f.near == near then return end
  f.near = near
  f.ring:SetShown(near)
  -- near: the icon 2 px smaller just under the ring, so the plant is still known and the dot inside stays free (user 18.12.)
  f.tex:ClearAllPoints()
  if near then
    local s = P.SIZE[f.where or "mini"] - 2
    f.tex:SetSize(s, s)
    f.tex:SetPoint("TOP", f, "BOTTOM", 0, -1)
  else
    f.tex:SetAllPoints()
  end
end
-- yards from the player to a minimap pin: HereBeDragons-Pins' vector, else the zone distance; nil when unknown
function P.Distance(f)
  local lib = pinsLib()
  if lib and lib.GetVectorToIcon then
    local _, d = lib:GetVectorToIcon(f)
    if type(d) == "number" then return d end
  end
  local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
  if not (HBD and HBD.GetZoneDistance and f.spot) then return nil end
  local px, py, map = HBD:GetPlayerZonePosition()
  if not (px and map == f.zone) then return nil end
  return HBD:GetZoneDistance(map, px, py, map, f.spot.x, f.spot.y)
end
function P.NearYards()
  local TR = FLT.Ess.TrackRing
  return (TR and TR.Yards() or 0) * P.NEAR_SCALE
end
-- the pins close enough to matter at the last look, and what that look saw: standing still, only these are checked again
local close, look = {}, { near = 0 }
function P._look() close, look = {}, { near = 0 } end -- (other pins now: look at all of them again)
-- returns how many pins are near and the nearest distance (for /ess ring)
-- (2026-12-24: four times a second over every node of the zone, up to 300: the player's place is asked once, the far pins only
-- compared by their world coordinates, and not even that while you stand still)
function P.NearTick()
  local yards = P.NearYards()
  local count = P._placed and P._placed.mini or 0
  local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
  local px, py, inst
  if HBD and HBD.GetPlayerWorldPosition then px, py, inst = HBD:GetPlayerWorldPosition() end
  if not (px and look.count == count and look.x == px and look.y == py and look.inst == inst and look.yards == yards) then
    local reach = yards * math.max(1, P.NEAR_KEEP)
    local near, best, n, pool = 0, math.huge, 0, pools.mini
    local far = reach * reach
    for i = 1, count do
      local f = pool[i]
      local d2 -- the distance squared
      if px and f.winst == inst and f.wx then
        local dx, dy = f.wx - px, f.wy - py
        d2 = dx * dx + dy * dy
      else
        d2 = P.Distance(f)
        d2 = d2 and d2 * d2 or math.huge
      end
      if d2 < best then best = d2 end
      if d2 <= far or f.near then
        n = n + 1; close[n] = f
        f.dist = d2 < math.huge and d2 ^ 0.5 or nil
        if f.dist and f.dist <= yards then near = near + 1 end
      end
    end
    best = best < math.huge and best ^ 0.5 or nil
    for i = #close, n + 1, -1 do close[i] = nil end
    look.x, look.y, look.inst, look.yards, look.count, look.near, look.best = px, py, inst, yards, count, near, best
  end
  for i = 1, #close do
    local f = close[i]
    local d = f.dist
    P.Near(f, d and d <= yards * (f.near and P.NEAR_KEEP or 1))
    if P.onDistance then P.onDistance(f, d, yards) end -- (GatherAlert.lua: a sound when a known spot is near)
  end
  return look.near, look.best
end
P.NEAR_EVERY = 0.25 -- seconds

function P.RefreshWorld(keep)
  local map = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  if map and FLT.Ess.GatherShare then FLT.Ess.GatherShare.Ask(map) end
  return place("world", map, keep == true)
end
-- shortcut: the minimap shows the player's zone only (nodes over a zone border appear once you cross it)
function P.RefreshMinimap(keep)
  local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
  local map = HBD and select(3, HBD:GetPlayerZonePosition())
  return place("mini", map, keep == true)
end
function P.Refresh(keep)
  FLT.SafeCall("GatherPins", P.RefreshMinimap, keep)
  FLT.SafeCall("GatherPins", P.RefreshWorld, keep)
end

-- Essential QoL rows (UI/QoL.lua)
local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local g = group(c, "Gathering nodes")
  check(g, "Nodes on the world map", "Herbs, ore and fishing pools you know, with the times picked and auction prices.", nil, nil, nil,
    function() return P.Settings().world end, function(v)
      P.Settings().world = v
      if v and not (P.KindShown("herb") or P.KindShown("mine") or P.KindShown("fish")) then P.Settings().noKind = nil end
      P.rev = P.rev + 1; P.Refresh()
    end)
  check(g, "Nodes on the minimap", "The same nodes around you on the minimap.", nil, nil, nil,
    function() return P.Settings().minimap end, function(v) P.Settings().minimap = v; P.Refresh() end)
end

local pending, full
local function later(keep)
  full = full or not keep
  if pending then return end
  pending = true
  local function run() local all = full; pending, full = false, false; P.Refresh(not all) end
  if C_Timer and C_Timer.After then C_Timer.After(1, run) else run() end
end
P.Later = later -- (GatherShare.lua)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then
    local n = G.ImportGM2()
    if n then
      local say = FLT.Msg or print
      say(string.format("Gathering: %d GatherMate2 nodes imported. You can uninstall GatherMate2 now (Essential shows the nodes).", n))
    end
    G.FishingHistory() -- (keeps a copy of Forever Fishing's catches per place before it is removed)
    G.OnUpdate(function(what) if what == "nodes" then iconCache = {}; P.rev = P.rev + 1; later(true) end end)
    local wait = 0
    ev:SetScript("OnUpdate", function(_, dt)
      wait = wait - dt
      if wait > 0 then return end
      wait = P.NEAR_EVERY
      FLT.SafeCall("GatherPins", P.NearTick)
    end)
    if WorldMapFrame then
      FLT.OnMapShown(function() FLT.SafeCall("GatherPins", P.RefreshWorld) end) -- (MapWatch.lua: no hook on the map with the Gamepad UI)
      if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", function() FLT.SafeCall("GatherPins", P.RefreshWorld) end) end
    end
  end
  later()
end)
