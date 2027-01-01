-- Essential: gathering statistics. Every herb, ore vein and fishing catch is counted with what it gave, where and
-- when, into EssGatherDB. Gathers less than IDLE apart form one session; the time between two gathers counts for the
-- zone of the second, so zones can be compared per hour. Values come from the Auction tab's prices when shown.
-- How a gather is seen: the gathering spell (UNIT_SPELLCAST_SENT gives the node's name) followed by a loot window
-- (LOOT_READY), or a loot window the game marks as fishing loot. Items: the "You receive loot" chat lines while that
-- window is open (and shortly after), so auto loot and Quicker loot don't hide them.
local _, FLT = ..., Essential

local G = {}
FLT.Ess.Gather = G

G.IDLE = 8 * 60        -- a longer pause starts a new session
G.KEEP_SESSIONS = 200
G.KEEP_LAYERS = 5000
local CAST_WINDOW, AFTER_CLOSE = 5, 2
-- gathering spells (all ranks); matched by name so any rank and client language works
local SPELLS = { herb = { 2366, 2368, 3570, 11993 }, mine = { 2575, 2576, 3564, 10248 } }
local FALLBACK = { herb = "Herb Gathering", mine = "Mining" }

-- EssGatherDB = { v = 1,
--   nodes = { [node name] = { kind, n, zones = { [zone] = n }, items = { [itemID] = qty } } },
--   zones = { [zone] = { [kind] = { n, secs } } },
--   items = { [itemID] = { name, n } },
--   spots = { [mapID] = { { x, y, node, n, last, k }, ... } },   where each node was picked (uiMapIDs); n = 0 / k = kind:
--                                                              known from GatherMate2's import, not picked yet
--   shared = { [mapID] = { { x, y, node, k, who, heard, by }, ... } },   spots told by others (Ess/GatherShare.lua), asked = { [mapID] =
--                                                              time the guild last answered for that zone }
--   gm2 = time GatherMate2's nodes were imported,
--   layers = { { t, layer, cont, map, x, y, node, kind }, ... }   each herb / ore picked with the layer you were on (only when known),
--                                                              newest last, KEEP_LAYERS (to test whether each layer spawns its own nodes)
--   sessions = { { start, last, n, kinds = { [kind] = n }, zones = { [zone] = n }, nodes = { [name] = n },
--                  items = { [itemID] = qty }, lastGather }, ... } }   newest last (last: also the kills, Ess/Farm.lua)
function G.DB()
  if type(EssGatherDB) ~= "table" then EssGatherDB = {} end
  local db = EssGatherDB
  db.v = db.v or 1
  for _, k in ipairs({ "nodes", "zones", "items", "sessions", "spots", "mobs", "shared", "asked", "layers" }) do
    if type(db[k]) ~= "table" then db[k] = {} end
  end
  return db
end

local listeners = {}
function G.OnUpdate(fn) listeners[#listeners + 1] = fn end
-- what = "nodes": a gather or its loot (the pins only redraw for these, not for every kill)
local function changed(what) for _, fn in ipairs(listeners) do FLT.SafeCall("Gathering", fn, what) end end
G.Changed = changed

local function zoneName()
  local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
  return z ~= "" and z or "?"
end
G.ZoneName = zoneName

local spellKind
local function kindOfSpell(spellID, name)
  if not spellKind then
    spellKind = {}
    for kind, ids in pairs(SPELLS) do
      spellKind[FALLBACK[kind]] = kind
      for _, id in ipairs(ids) do
        spellKind[id] = kind
        local n = GetSpellInfo and GetSpellInfo(id)
        if type(n) == "string" then spellKind[n] = kind end
      end
    end
  end
  if spellID and spellKind[spellID] then return spellKind[spellID] end
  if not name and spellID and GetSpellInfo then name = GetSpellInfo(spellID) end
  return type(name) == "string" and spellKind[name] or nil
end

function G.Current()
  local s = G.DB().sessions
  return s[#s]
end

function G.NewSession(zone, now)
  return { start = now, last = now, n = 0, zone = zone, kinds = {}, zones = { [zone] = 0 }, nodes = {}, items = {} }
end
function G.PushSession(s)
  local list = G.DB().sessions
  list[#list + 1] = s
  while #list > G.KEEP_SESSIONS do table.remove(list, 1) end
end

-- one gather (a loot window from a node or fishing): starts or extends the session
function G.AddGather(kind, node, zone, now)
  now = now or time()
  local db = G.DB()
  node = (type(node) == "string" and node ~= "") and node or (kind == "fish" and "Fishing" or "?")
  local s = G.Current()
  local gap
  -- a session is one zone: gathering in another zone starts a new one (sessions before s.zone: by their zones list)
  local sameZone = s and (s.zone == zone or (not s.zone and s.zones[zone] ~= nil))
  if s and not s.closed and sameZone and now - s.last <= G.IDLE then
    -- (not since s.last: a kill between two gathers sets it too)
    gap = s.lastGather and now - s.lastGather
    if gap and gap > G.IDLE then gap = nil end
  else
    -- (kills just before it in this zone count with it)
    s = FLT.Ess.Farm and FLT.Ess.Farm.TakePre(zone, now) or G.NewSession(zone, now)
    G.PushSession(s)
  end
  s.last, s.lastGather, s.n = now, now, s.n + 1
  s.kinds[kind] = (s.kinds[kind] or 0) + 1
  s.zones[zone] = (s.zones[zone] or 0) + 1
  s.nodes[node] = (s.nodes[node] or 0) + 1

  local nd = db.nodes[node] or { kind = kind, n = 0, zones = {}, items = {} }
  db.nodes[node] = nd
  nd.n = nd.n + 1
  nd.zones[zone] = (nd.zones[zone] or 0) + 1

  local z = db.zones[zone] or {}
  db.zones[zone] = z
  local zk = z[kind] or { n = 0, secs = 0 }
  z[kind] = zk
  zk.n = zk.n + 1
  if gap then zk.secs = zk.secs + gap end
  changed("nodes")
  return s, nd
end

function G.AddItem(node, id, name, qty)
  qty = qty or 1
  local db, s = G.DB(), G.Current()
  if s then s.items[id] = (s.items[id] or 0) + qty; s.got = s.got or {}; s.got[id] = true end
  local nd = db.nodes[node]
  if nd then nd.items[id] = (nd.items[id] or 0) + qty end
  local it = db.items[id] or { n = 0 }
  db.items[id] = it
  it.n, it.name = it.n + qty, name or it.name
  changed("nodes")
end

-- the session that is running: not stopped and gathered in during the last G.IDLE seconds; nil when none
function G.Running(now)
  local s = G.Current()
  if s and not s.closed and (now or time()) - (s.last or 0) <= G.IDLE then return s end
end
-- ends the running session (2026-12-21, user: "when a gathering session is running, give the option to stop the session"):
-- the next gather starts a new one; returns the session stopped, nil when none was running
function G.EndSession()
  local s = G.Running()
  if s then s.closed = true; changed() end
  return s
end

-- value of { [itemID] = qty } (what it really brings: Ess/Farm.lua): copper, items without a price
function G.Value(items)
  local r = FLT.Ess.Farm.Sum(items)
  return math.floor(r.value + 0.5), r.missing
end

-- seconds a session lasted (at least a minute, so one gather doesn't read as an endless rate)
function G.Duration(s) return math.max(60, (s.last or 0) - (s.start or 0)) end

-- "You receive loot: %s." -> Lua patterns for the item link (and the count)
local lootPatterns
local function patterns()
  if lootPatterns then return lootPatterns end
  lootPatterns = {}
  local function add(fmt)
    if type(fmt) ~= "string" then return end
    local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    lootPatterns[#lootPatterns + 1] = "^" .. p .. "$"
  end
  add(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.")
  add(LOOT_ITEM_SELF or "You receive loot: %s.")
  add(LOOT_ITEM_PUSHED_SELF_MULTIPLE or "You receive item: %sx%d.")
  add(LOOT_ITEM_PUSHED_SELF or "You receive item: %s.")
  return lootPatterns
end
-- itemID, name, quantity, true for a "receive item" line (quest reward, mail, ...) from a loot chat line, or nil
function G.ParseLoot(msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return nil end
  for i, p in ipairs(patterns()) do
    local link, n = msg:match(p)
    if link then
      local id = tonumber(link:match("item:(%d+)"))
      if id then return id, link:match("%[(.-)%]"), tonumber(n) or 1, i > 2 end
    end
  end
  return nil
end

-- where a node was picked: gathers within SPOT_YARDS of each other count for the same spot -------------------------
G.SPOT_YARDS = 15
local function hbd() return LibStub and LibStub("HereBeDragons-2.0", true) end
local function playerPos()
  local h = hbd()
  if h and h.GetPlayerZonePosition then
    local x, y, map = h:GetPlayerZonePosition()
    if x and map then return map, x, y end
  end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if pos then local x, y = pos:GetXY(); return map, x, y end
end
local function yards(map, x1, y1, x2, y2)
  local h = hbd()
  local d = h and h.GetZoneDistance and h:GetZoneDistance(map, x1, y1, map, x2, y2)
  if d then return d end
  return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) * 3000 -- shortcut: no HereBeDragons, a zone taken as ~3000 yards wide
end
G.Yards = yards
-- the spots to show on a map (GatherShare.lua adds the others')
function G.SpotsOn(map) return G.DB().spots[map] or {} end
-- the spots of node (all nodes when nil) within SPOT_YARDS of map x/y: times picked, last time
function G.SpotStats(map, x, y, node)
  local n, last = 0, nil
  for _, s in ipairs(G.DB().spots[map] or {}) do
    if (not node or s.node == node) and yards(map, x, y, s.x, s.y) <= G.SPOT_YARDS then
      n = n + s.n
      if s.last and (not last or s.last > last) then last = s.last end
    end
  end
  return n, last
end
function G.AddSpot(node, map, x, y, now)
  if not (map and x and y) then map, x, y = playerPos() end
  if not (map and x and y) then return end
  local list = G.DB().spots[map] or {}
  G.DB().spots[map] = list
  for _, s in ipairs(list) do
    if s.node == node and yards(map, x, y, s.x, s.y) <= G.SPOT_YARDS then
      s.n, s.last = s.n + 1, now or time()
      return s, map
    end
  end
  local s = { x = x, y = y, node = node, n = 1, last = now or time() }
  list[#list + 1] = s
  -- (told by others before: now it is yours)
  local others = G.DB().shared[map]
  for i = #(others or {}), 1, -1 do
    local o = others[i]
    if o.node == node and yards(map, x, y, o.x, o.y) <= G.SPOT_YARDS then table.remove(others, i) end
  end
  return s, map
end

-- a node picked on map x/y: written with the layer (Essential/Ess/Layers.lua) when it is known
-- (2026-12-30, user: "I think every layer has a set of herbs defined ... store the layer so in the future we can check")
function G.LogLayer(node, kind, map, x, y, now)
  local Y = FLT.Ess.Layers
  if not Y then return end
  local layer, cont = Y.Layer()
  if not (layer and map and x and y) then return end
  local list = G.DB().layers
  list[#list + 1] = { t = now or time(), layer = layer, cont = cont, map = map, x = x, y = y, node = node, kind = kind }
  while #list > G.KEEP_LAYERS do table.remove(list, 1) end
end

-- the kind of a spot: its own (imported) or its node's
function G.SpotKind(s)
  local nd = G.DB().nodes[s.node]
  return s.k or (nd and nd.kind)
end

-- GatherMate2's nodes, once, into the spots (2026-12-17, user: remove GatherMate2): its saved nodes keep only IDs, so this runs
-- while GatherMate2 is still loaded (its GetNameForNode names them). Spots already there (picked by you) are not doubled.
local GM2 = { herb = { "GatherMate2HerbDB", "Herb Gathering" }, mine = { "GatherMate2MineDB", "Mining" }, fish = { "GatherMate2FishDB", "Fishing" } }
function G.ImportGM2()
  local gm, db = _G.GatherMate2, G.DB()
  if db.gm2 or not (gm and gm.GetNameForNode) then return nil end
  local added = 0
  for kind, src in pairs(GM2) do
    for map, nodes in pairs(type(_G[src[1]]) == "table" and _G[src[1]] or {}) do
      local list = db.spots[map] or {}
      db.spots[map] = list
      local mine = #list -- (GatherMate2 has no doubles of its own: only the spots before the import are compared)
      for coord, id in pairs(type(nodes) == "table" and nodes or {}) do
        local ok, name = pcall(gm.GetNameForNode, gm, src[2], id)
        if ok and type(name) == "string" and type(coord) == "number" then
          local x, y = math.floor(coord / 1000000) / 10000, math.floor(coord % 1000000 / 100) / 10000
          local dup = false
          for i = 1, mine do
            local s = list[i]
            if s.node == name and yards(map, x, y, s.x, s.y) <= G.SPOT_YARDS then dup = true; break end
          end
          if not dup then list[#list + 1] = { x = x, y = y, node = name, n = 0, k = kind }; added = added + 1 end
        end
      end
    end
  end
  db.gm2 = time()
  changed("nodes")
  return added
end

-- pins (Ess/GatherPins.lua; GatherMate2's while it is loaded) carry zone, coords and title: add the picks to their tooltip
function G.OnPinTooltip(tt)
  local pin = tt and tt.GetOwner and tt:GetOwner()
  if type(pin) ~= "table" or not (pin.zone and pin.coords and pin.title) then return false end
  local x, y = math.floor(pin.coords / 1000000) / 10000, math.floor(pin.coords % 1000000 / 100) / 10000
  local n, last = G.SpotStats(pin.zone, x, y, pin.title)
  local L = FLT.L or {}
  local line = n == 0 and (L["Never picked here"] or "Never picked here")
    or string.format(L["Picked %d times  ·  last %s"] or "Picked %d times  ·  last %s", n, FLT.Ess.Ago(last))
  -- already in the tooltip (2026-12-23, user: the minimap pins still showed the picks and prices twice): the tooltip is
  -- shown again after other lines were added, so a line count can't tell; look for our own line instead
  local name = tt.GetName and tt:GetName()
  for i = 1, (tt.NumLines and tt:NumLines() or 0) do
    local fs = name and _G[name .. "TextLeft" .. i]
    if fs and fs.GetText and fs:GetText() == line then return false end
  end
  if n == 0 then tt:AddLine(line, 0.6, 0.6, 0.6) else tt:AddLine(line, 1, 0.82, 0) end
  local told = FLT.Ess.GatherShare and FLT.Ess.GatherShare.Line(pin.spot)
  if told then tt:AddLine(told, 0.5, 0.8, 1) end
  local A = FLT.Ess.Auction
  for _, id in ipairs(G.NodeItems(pin.title)) do
    local p, e = FLT.Ess.Price(id), A and A.Get(id)
    if p then tt:AddDoubleLine((e and e.n or (GetItemInfo and GetItemInfo(id)) or ("item " .. id)), FLT.Ess.Money(p), 0.8, 0.8, 0.8, 1, 1, 1) end
  end
  return true
end

-- how many nodes gave each item of session s (2026-12-22, user: "you can have 7 x Dreamfoil (3 nodes) instead of 2 categories"):
-- every node counts for its main item (the one it gave most), when the session has it; fishing has no nodes. Returns
-- { [itemID] = nodes }, and the nodes no item of the session stands for: { { name, n } }
function G.NodeCounts(s)
  local per, rest = {}, {}
  for node, n in pairs(s and s.nodes or {}) do
    local nd = G.DB().nodes[node]
    local main = nd and nd.kind ~= "fish" and G.NodeItems(node)[1]
    if main and s.items[main] then per[main] = (per[main] or 0) + n
    elseif not (nd and nd.kind == "fish") then rest[#rest + 1] = { name = node, n = n } end
  end
  table.sort(rest, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
  return per, rest
end

-- the items a node gives, most first: what it gave you (EssGatherDB), else by name from the Auction tab's prices
-- (herb nodes carry the herb's name; "Rich Thorium Vein" / "Mithril Deposit" give "Thorium Ore" / "Mithril Ore")
local byName, hooked
function G.NodeItems(node)
  local nd = type(node) == "string" and G.DB().nodes[node]
  local out = {}
  if nd then
    for id in pairs(nd.items) do out[#out + 1] = id end
    table.sort(out, function(a, b) return nd.items[a] > nd.items[b] end)
    while #out > 3 do table.remove(out) end
    if #out > 0 then return out end
  end
  local A = FLT.Ess.Auction
  if type(node) ~= "string" or not A then return out end
  if not byName then
    byName = {}
    for id, e in A.Each() do if e.n then byName[e.n] = id end end
    if not hooked then hooked = true; A.OnUpdate(function() byName = nil end) end
  end
  local ore = node:gsub("^Ooze Covered ", ""):gsub("^Small ", ""):gsub("^Rich ", "")
  ore = ore:gsub(" Mineral Vein$", " Ore"):gsub(" Vein$", " Ore"):gsub(" Deposit$", " Ore")
  out[1] = byName[node] or byName[ore]
  return out
end

-- event wiring ----------------------------------------------------------------------------------------------------
local cast, ctx -- cast = { kind, node, t } of the last gathering spell; ctx = the loot window being counted:
-- { node } of a gather, else { mob, src = { [itemID] = mob } } of corpses (Ess/Farm.lua; both nil: a chest)
local function clock() return GetTime and GetTime() or time() end
-- the loot window open now or closed a moment ago (chat lines come after it)
local function window() if ctx and not (ctx.closed and clock() - ctx.closed > AFTER_CLOSE) then return ctx end end
function G.LootMob() local c = window(); return c and c.mob end
local function readCorpses(c)
  local F = FLT.Ess.Farm
  if F and not F.Away() then F.ReadCorpses(c) end
end

function G.OnEvent(e, a1, a2, a3, a4)
  if e == "UNIT_SPELLCAST_SENT" then
    if a1 ~= "player" then return end
    local kind = kindOfSpell(a4)
    if kind then cast = { kind = kind, node = FLT.Str and FLT.Str(a2) or a2, t = clock() } end
  elseif e == "UNIT_SPELLCAST_FAILED" or e == "UNIT_SPELLCAST_INTERRUPTED" then
    if a1 == "player" and cast and kindOfSpell(a3) then cast = nil end
  elseif e == "LOOT_READY" or e == "LOOT_OPENED" then
    if ctx and not ctx.closed then -- the same window again (LOOT_OPENED after LOOT_READY, full bags)
      if not ctx.node and not ctx.mob then readCorpses(ctx) end -- (its slots may not be known at LOOT_READY)
      return
    end
    local kind, node
    if IsFishingLoot and IsFishingLoot() then kind, node = "fish", "Fishing"
    elseif cast and clock() - cast.t <= CAST_WINDOW then kind, node = cast.kind, cast.node end
    cast = nil
    if not kind then ctx = {}; readCorpses(ctx); return end
    local zone = zoneName()
    G.AddGather(kind, node, zone)
    if kind ~= "fish" then
      local s, map = G.AddSpot(node or "?")
      if s then G.LogLayer(node or "?", kind, map, s.x, s.y) end
      if s and FLT.Ess.GatherShare then FLT.SafeCall("GatherShare", FLT.Ess.GatherShare.Picked, s, map, kind) end
    end
    ctx = { node = node or (kind == "fish" and "Fishing" or "?") }
  elseif e == "LOOT_CLOSED" then
    if ctx then ctx.closed = clock() end
  elseif e == "CHAT_MSG_LOOT" then
    local id, name, n, given = G.ParseLoot(a1)
    if not id then return end
    local c = window()
    if c and c.node then G.AddItem(c.node, id, name, n)
    -- (no window: loot won by a roll; "receive item" lines are quest rewards, mail, trades)
    elseif not given and FLT.Ess.Farm and not FLT.Ess.Farm.Away() then
      FLT.Ess.Farm.AddLoot(id, name, n, c and (c.src and c.src[id] or c.mob), zoneName())
    end
  end
end

local ev = CreateFrame("Frame")
G._frame = ev
for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "LOOT_READY",
  "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_LOOT" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...) G.OnEvent(e, ...) end)
if hooksecurefunc and GameTooltip and GameTooltip.Show then
  local adding = false
  -- once per fill: the pin's tooltip is shown more than once (GatherMate2, tooltip skins) and the lines came three times
  -- (user 17.12.); a new SetText (fewer lines) or another owner fills it again
  local doneOwner, doneLines
  hooksecurefunc(GameTooltip, "Show", function(tt)
    if adding then return end
    local owner = tt.GetOwner and tt:GetOwner()
    if owner == doneOwner and tt:NumLines() == doneLines then return end
    adding = true
    if G.OnPinTooltip(tt) then tt:Show(); doneOwner, doneLines = owner, tt:NumLines() end -- again, so the tooltip grows to the new line
    adding = false
  end)
  GameTooltip:HookScript("OnHide", function() doneOwner, doneLines = nil, nil end)
end

-- known nodes per zone (the spots: picked ones and GatherMate2's imported ones) { [zone] = { herb = n, mine = n, fish = n } }
function G.KnownNodes()
  local out = {}
  for mapID, list in pairs(G.DB().spots) do
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    local name = info and info.name or ("map " .. tostring(mapID))
    for _, s in ipairs(list) do
      local kind = G.SpotKind(s)
      if kind then
        out[name] = out[name] or {}
        out[name][kind] = (out[name][kind] or 0) + 1
      end
    end
  end
  return out
end

-- history kept by other addons (read only) -------------------------------------------------------------------------
-- Forever Fishing: catches per "Zone: Subzone" { [zone] = n }; a copy is kept (db.ffLocations), so it stays once it is removed
function G.FishingHistory()
  local out = {}
  local t = type(ForeverFishingDB) == "table" and ForeverFishingDB.fishingLocations
  if type(t) == "table" then
    local copy = {}
    for k, v in pairs(t) do copy[k] = v end
    G.DB().ffLocations = copy
  else
    t = G.DB().ffLocations
  end
  if type(t) == "table" then
    for place, n in pairs(t) do
      local zone = tostring(place):match("^(.-):") or tostring(place)
      if type(n) == "number" then out[zone] = (out[zone] or 0) + n end
    end
  end
  return out
end
