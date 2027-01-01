-- Essential: which mobs drop an item (the Items page, Ess/DropsUI.lua). An addon cannot ask the internet, so the list is on disk,
-- in an addon of its own (Essential_DropData, LoadOnDemand): the game reads it at the first search, before that it takes no memory.
-- On top of it: chances measured in Forever for dungeon bosses (core, FLT.GetDropChance) and your own kills (Ess/Mobs.lua).
local _, FLT = ..., Essential
local MB = FLT.Ess.Mobs
local IS = FLT.Ess.ItemSources -- (what no mob drops: crafted, quests, vendors ..., Ess/ItemSources.lua)

local DR = {}
FLT.Ess.Drops = DR
local DATA = "Essential_DropData"
DR.MAX_RESULTS = 200

local items, npcs -- { { id, name, lower name, quest, total, drops text } ... }, { [npcID] = the rest of its line }
local byId

local function parse()
  items, byId, npcs = {}, {}, {}
  for id, name, quest, total, drops in (FLT.DROP_ITEMS or ""):gmatch("(%d+)\t([^\t\n]*)\t(q?)\t(%d+)\t([^\n]*)") do
    local it = { id = tonumber(id), name = name, low = name:lower(), quest = quest == "q", total = tonumber(total), drops = drops }
    items[#items + 1] = it
    byId[it.id] = it
  end
  for id, rest in (FLT.DROP_NPCS or ""):gmatch("(%d+)\t([^\n]*)") do npcs[tonumber(id)] = rest end
  FLT.DROP_ITEMS, FLT.DROP_NPCS = nil, nil
end

function DR.Loaded() return items ~= nil end
-- reads the drop list (once); false + the game's reason when it is not there or turned off
function DR.Load()
  if items then return true end
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  local ok, done, why = pcall(load, DATA)
  if not FLT.DROP_ITEMS then return false, ok and why or nil end
  parse()
  return true, done
end

-- items matching a name, an item ID or an item link: { { id, name } ... } (exact name first, then names starting with it), number of all
function DR.Search(text)
  text = (text or ""):lower():match("^%s*(.-)%s*$")
  local id = tonumber(text:match("item:(%d+)") or text:match("^%d+$"))
  local hits, seen = {}, {}
  local function add(iid, name, low)
    if seen[iid] then return end
    seen[iid] = true
    hits[#hits + 1] = { id = iid, name = name, rank = low == text and 0 or low:sub(1, #text) == text and 1 or 2 }
  end
  if id then
    local name = byId and byId[id] and byId[id].name or IS.Name(id) or MB.DB().names[id]
    if name then add(id, name, name:lower()) end
  elseif #text >= 2 then
    for _, it in ipairs(items or {}) do if it.low:find(text, 1, true) then add(it.id, it.name, it.low) end end
    IS.Find(text, add)
    for iid, name in pairs(MB.DB().names) do -- what you looted yourself and the list does not have
      local low = name:lower()
      if low:find(text, 1, true) then add(iid, name, low) end
    end
  end
  table.sort(hits, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  local n = #hits
  for i = n, DR.MAX_RESULTS + 1, -1 do hits[i] = nil end
  return hits, n
end

local function mob(id)
  local m = { id = id }
  local name, lo, hi, rank, area, map, x, y, single, friend = (npcs and npcs[id] or ""):match("^([^\t]*)\t(%d+)\t(%d+)\t(%d+)\t(%-?%d+)\t(%d+)\t([^\t]*)\t([^\t]*)\t(s?)\t([AH]*)$")
  if name then
    m.name, m.lo, m.hi, m.rank, m.area = name, tonumber(lo), tonumber(hi), tonumber(rank), tonumber(area)
    m.single, m.friend = single == "s", friend
    if tonumber(map) > 0 and tonumber(x) then m.map, m.x, m.y = tonumber(map), tonumber(x), tonumber(y) end
  end
  return m
end

-- the mobs dropping an item that your faction can attack, best chance first (unknown last):
-- { { id, name, lo, hi, rank, area, map, x, y, chance = percent or nil, forever = measured in Forever, place = dungeon,
--     single = boss, rare or one of a kind, friend = "A" / "H" / "AH" (cannot be attacked by), mine = { times it dropped, corpses you looted } } ... }, number of all mobs, quest drop only
function DR.Who(itemID)
  local out, by, names = {}, {}, {}
  local it = byId and byId[itemID]
  local side = UnitFactionGroup and UnitFactionGroup("player")
  side = side == "Alliance" and "A" or side == "Horde" and "H" or "-"
  for id, chance in (it and it.drops or ""):gmatch("(%d+):?([%d%.]*)") do
    local m = mob(tonumber(id))
    m.chance = tonumber(chance)
    if not (m.friend and m.friend:find(side, 1, true)) then
      out[#out + 1], by[m.id] = m, m
      if m.name then names[m.name] = m end
    end
  end
  local total = it and it.total or 0
  for dungeon, bosses in pairs(FLT.DUNGEON_DROP_CHANCE or {}) do
    for boss, loot in pairs(bosses) do
      if loot[itemID] then
        local m = names[boss]
        local chance, kills = loot[itemID], nil
        if FLT.GetDropChance then chance, kills = FLT.GetDropChance(dungeon, boss, itemID) end
        if not m then m = { name = boss, rank = 3, single = true }; out[#out + 1], names[boss], total = m, m, total + 1 end
        m.place = dungeon
        -- the chance the Dungeons & Raids page shows, not this list's own (a boss in two places: the one measured in Forever)
        if chance and (kills or not m.forever) then m.chance, m.forever = chance, kills ~= nil end
      end
    end
  end
  for id, n in pairs(MB.DB().npcs) do
    local c = n.items and n.items[itemID]
    if c and (n.l or 0) > 0 then
      local m = by[id] or (n.name and names[n.name])
      if not m then
        m = mob(id)
        m.name, m.lo, m.hi = m.name or n.name, m.lo or n.lo, m.hi or n.hi
        out[#out + 1] = m
        if not (it and it.total > #out) then total = total + 1 end
      end
      m.id = m.id or id
      m.mine = { c, n.l }
    end
  end
  -- (only your own kills known: five more empty corpses are assumed, so "1 of 1" does not come before everything)
  local function key(m) return m.chance or (m.mine and m.mine[1] * 100 / (m.mine[2] + 5)) or -1 end
  table.sort(out, function(a, b)
    local x, y = key(a), key(b)
    if x ~= y then return x > y end
    if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
    return (a.id or 0) < (b.id or 0)
  end)
  return out, math.max(total, #out), it and it.quest or false
end

function DR.ZoneName(m)
  if m.place then return m.place end
  if m.area and m.area > 0 and C_Map and C_Map.GetAreaInfo then
    local ok, name = pcall(C_Map.GetAreaInfo, m.area)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  local info = m.map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m.map)
  return info and info.name or nil
end

DR.Percent = MB.Percent
