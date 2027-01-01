-- Essential: the Items page, how to get an item besides killing mobs (2026-12-26, user: "mantle of the timbermaw is in game but not in
-- our items database ... check other items too": the page knew only what mobs drop). No list of its own: it joins what Essential has
-- already - recipes, quest rewards, reputations, sets, dungeon loot, vendors, herbs and ore, the Gear Planner's item names and, for
-- the rest, the names your auction house scans saw. Joined at the first search of the page, never before.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function NM(s) return FLT.Name and FLT.Name(s) or s end

local IS = {}
FLT.Ess.ItemSources = IS
IS.MAX_ROWS = 8 -- places per section

local GREY, GOLD = "|cff9a968c", "|cffffd100"
local info -- { [itemID] = { id, name, low, craft = { { prof, recipe } }, teach = the same, quests = { id }, rep = { { faction, rank } }, sets, loot } }
local list

local function build()
  if info then return end
  info, list = {}, {}
  local function get(id, name)
    if type(id) ~= "number" then return nil end
    local e = info[id]
    if not e then
      if type(name) ~= "string" or name == "" then return nil end
      e = { id = id, name = name, low = name:lower() }
      info[id] = e; list[#list + 1] = e
    end
    return e
  end
  local function put(e, field, v)
    if not e then return end
    if not e[field] then e[field] = {} end
    table.insert(e[field], v)
  end
  for prof, recipes in pairs(FLT.PROFESSION_RECIPES or {}) do
    for _, r in ipairs(recipes) do
      if r.i then put(get(r.i, r.n), "craft", { prof, r }) end
      if r.ri then put(get(r.ri, r.rn), "teach", { prof, r }) end
      for _, g in ipairs(r.r or {}) do get(g[1], g[3]) end
    end
  end
  for id, quests, name in ((FLT.QUEST_REWARDS and FLT.QUEST_REWARDS.items) or ""):gmatch("(%d+),%d*,([%d/]+),([^\n]*)") do
    local e = get(tonumber(id), name)
    for q in quests:gmatch("%d+") do put(e, "quests", tonumber(q)) end
  end
  for _, f in ipairs(FLT.ARMORY_REPUTATION or {}) do
    for _, it in ipairs(f.i or {}) do put(get(it[1], it[2]), "rep", { f, it[6], it[8] }) end
  end
  for _, s in ipairs(FLT.ARMORY_SETS or {}) do
    for _, it in ipairs(s.i or {}) do put(get(it[1], it[2]), "sets", { s, it[6] }) end
  end
  for _, d in ipairs(FLT.DUNGEONS or {}) do
    for _, b in ipairs(d.bosses or {}) do
      for _, it in ipairs(b.loot or {}) do put(get(it.id, it.name), "loot", { d, b.name }) end
    end
    for _, it in ipairs(d.trashLoot or {}) do put(get(it.id, it.name), "loot", { d }) end
    for _, q in ipairs(d.quests or {}) do
      for _, it in ipairs(q.rewards or {}) do
        local e, known = get(it.id, it.name), false
        for _, id in ipairs(e and e.quests or {}) do if id == q.id then known = true end end
        if q.id and not known then put(e, "quests", q.id) end
      end
    end
  end
end

local function clientName(id)
  local ok, name = pcall(C_Item and C_Item.GetItemNameByID or error, id)
  return ok and type(name) == "string" and name ~= "" and name or nil
end
-- names only your auction house scans know: { [itemID] = name }, read again after a new scan. The Gear Planner's names (12,000) stay
-- the one text they are (FLT.EachItemName), a table for each would take megabytes.
local scanned, scannedAt
local function auctionNames()
  local A = FLT.Ess.Auction
  if not (A and A.Each) then return {} end
  local at = A.LastScan and A.LastScan() or 0
  if scanned and scannedAt == at then return scanned end
  scanned, scannedAt = {}, at
  local known = {}
  for id in (FLT.ITEM_NAMES or ""):gmatch("(%d+)\t") do known[tonumber(id)] = true end
  for id, e in A.Each() do
    if not info[id] and not known[id] then
      local name = e.n or clientName(id) -- (some were scanned before the game had their name)
      if type(name) == "string" and name ~= "" then scanned[id] = name end
    end
  end
  return scanned
end
-- fn(id, name, lower name) for every item with that text (lower case) in its name
function IS.Find(text, fn)
  build()
  for _, e in ipairs(list) do if e.low:find(text, 1, true) then fn(e.id, e.name, e.low) end end
  if FLT.EachItemName then FLT.EachItemName(text, function(id, name) if not info[id] then fn(id, name, name:lower()) end end) end
  for id, name in pairs(auctionNames()) do
    local low = name:lower()
    if low:find(text, 1, true) then fn(id, name, low) end
  end
end
function IS.Name(id)
  build()
  if info[id] then return info[id].name end
  return ("\n" .. (FLT.ITEM_NAMES or "")):match("\n" .. id .. "\t([^\n]+)") or auctionNames()[id] or clientName(id)
end
-- one word for the list on the left: "Tailoring", "Quest" ...; nil when only its drops or nothing is known
function IS.Tag(id)
  build()
  local e = info[id]
  if not e then return nil end
  return e.craft and L[e.craft[1][1]] or e.quests and L["Quest"] or e.rep and L["Reputation"] or nil
end

local function mySide()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end
local function place(name, map, x, y)
  return type(map) == "number" and type(x) == "number" and type(y) == "number" and { mapID = map, x = x, y = y, name = name, label = name } or nil
end
local function zone(map)
  local i = map and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
  return i and i.name or nil
end
local function placeRow(rows, name, where, loc)
  rows[#rows + 1] = { text = name .. (where and where ~= "" and ("  " .. GREY .. where .. "|r") or ""), loc = loc }
end
-- the first places only, those of the zone you are in before the others
local function cut(rows)
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local out, rest = {}, {}
  for _, r in ipairs(rows) do local t = here and r.loc and r.loc.mapID == here and out or rest; t[#t + 1] = r end
  for _, r in ipairs(rest) do out[#out + 1] = r end
  local n = #out
  for i = n, IS.MAX_ROWS + 1, -1 do out[i] = nil end
  if n > IS.MAX_ROWS then out[#out + 1] = { text = GREY .. string.format(L["and %d more"], n - IS.MAX_ROWS) .. "|r" } end
  return out
end

-- where a recipe is learned
local function learn(r)
  local rows, src, side = {}, r.src or {}, mySide()
  local rep = FLT.RecipeRepText and FLT.RecipeRepText(r.ri)
  if rep then rows[#rows + 1] = { text = L["Needs"] .. ": " .. rep } end
  local function npcs(npcList, word)
    for _, n in ipairs(type(npcList) == "table" and npcList or {}) do
      if type(n[2]) == "string" and not (side and n.fac and not n.fac:find(side, 1, true)) then
        placeRow(rows, NM(n[2]), word .. (n[3] and ("  ·  " .. NM(n[3])) or ""), place(NM(n[2]), n[4], n[5], n[6]))
      end
    end
  end
  npcs(src.v, L["Vendor"]); npcs(src.t, L["Trainer"]); npcs(src.d, L["Drop"]); npcs(src.o, L["Found in the world"])
  for _, q in ipairs(src.qs or {}) do
    local qu = FLT.QuestInfo and FLT.QuestInfo(q[1])
    placeRow(rows, string.format(L["Quest: %s"], NM(q[2])), qu and qu.giver, qu and qu.loc and place(qu.giver or q[2], qu.loc.mapID, qu.loc.x, qu.loc.y))
  end
  if src.ci then placeRow(rows, NM(src.ci), L["Found inside"]) end
  if src.fish then placeRow(rows, L["Fishing"]) end
  if src.mk then placeRow(rows, string.format(L["Made with %s"], L[src.mk[1]])) end
  if r.fav then placeRow(rows, L["Merchant's Favor"]) end
  if #rows == 0 and (src.t or r.start or not r.ri) then placeRow(rows, L["Profession trainer"]) end
  return cut(rows)
end
local function openRecipe(prof, r)
  return function()
    FLT:OpenPanel("professions")
    if FLT.UI.EnsurePanel then FLT.UI.EnsurePanel("professions") end
    if FLT.ShowRecipeInProfessions then FLT.ShowRecipeInProfessions(prof, r.s) end
  end
end

-- how to get it: { { title, rows = { { text, loc = place for the map, btn = label, click = function } } } }; drops = mobs known to drop it
function IS.Get(id, drops)
  build()
  local out, e = {}, info[id] or {}
  local side = mySide()
  local function section(title, rows) if #rows > 0 then out[#out + 1] = { title = title, rows = rows } end end

  for _, c in ipairs(e.craft or {}) do
    local prof, r = c[1], c[2]
    local rows, need = {}, {}
    rows[1] = { text = GOLD .. L[prof] .. (r.req and (" " .. r.req) or "") .. "|r"
      .. (FLT.RecipeNotInForever and FLT.RecipeNotInForever(r) and ("  " .. GREY .. L["not in WoW Forever yet"] .. "|r") or ""),
      btn = L["Recipe"], click = openRecipe(prof, r) }
    for _, g in ipairs(r.r or {}) do need[#need + 1] = (g[2] or 1) .. " " .. NM(g[3] ~= "" and g[3] or ("item " .. g[1])) end
    if #need > 0 then rows[#rows + 1] = { text = table.concat(need, ", "), wrap = true } end
    section(L["Crafted"], rows)
    section(r.ri and string.format(L["Learned from: %s"], NM(r.rn or "?")) or L["Learned from"], learn(r))
  end
  for _, c in ipairs(e.teach or {}) do
    local rows = learn(c[2])
    table.insert(rows, 1, { text = GOLD .. L[c[1]] .. (c[2].req and (" " .. c[2].req) or "") .. "|r  " .. NM(c[2].n), btn = L["Recipe"], click = openRecipe(c[1], c[2]) })
    section(L["Teaches"], rows)
  end
  local rows, other = {}, 0
  for _, q in ipairs(e.quests or {}) do
    local qu = FLT.QuestInfo and FLT.QuestInfo(q)
    if qu and side and (qu.side == "A" or qu.side == "H") and qu.side ~= side then other = other + 1
    elseif qu then
      local where = {}
      if (qu.lvl or 0) > 0 then where[1] = string.format(L["Level %d"], qu.lvl) end
      where[#where + 1] = qu.giver
      where[#where + 1] = qu.loc and zone(qu.loc.mapID)
      placeRow(rows, qu.name, table.concat(where, "  ·  "), qu.loc and place(qu.giver or qu.name, qu.loc.mapID, qu.loc.x, qu.loc.y))
    end
  end
  if #rows == 0 and other > 0 then rows[1] = { text = L["Only for the other faction."] } end
  section(L["Quest reward"], cut(rows))
  if not e.teach then -- (a recipe's reputation is with its vendor above)
    for _, x in ipairs(e.rep or {}) do
      local f, rank, sellers = x[1], x[2], {}
      for _, id2 in ipairs(x[3] or {}) do sellers[id2] = true end
      rows = {}
      local st = rank and _G["FACTION_STANDING_LABEL" .. (rank + 1)]
      rows[1] = { text = GOLD .. NM(f.n) .. "|r" .. (type(st) == "string" and (" - " .. st) or "")
        .. (f.st == 0 and ("  " .. GREY .. L["not in WoW Forever yet"] .. "|r") or "") }
      if f.side == "A" or f.side == "H" then rows[1].text = rows[1].text .. "  " .. GREY .. L[f.side == "A" and "Alliance" or "Horde"] .. "|r" end
      for _, v in ipairs(f.v or {}) do if sellers[v[1]] then placeRow(rows, NM(v[2]), v[6] and NM(v[6]) or zone(v[3]), place(NM(v[2]), v[3], v[4], v[5])) end end
      section(L["Reputation"], rows)
    end
  end
  rows = {}
  local seen = {}
  if drops == 0 then
    for _, x in ipairs(e.loot or {}) do
      local d = x[1]
      placeRow(rows, x[2] and NM(x[2]) or L["trash"], FLT.DungeonName and FLT.DungeonName(d.name) or d.name)
      seen[d.name] = true
    end
  end
  section(L["Dungeon loot"], cut(rows))
  for _, x in ipairs(e.sets or {}) do
    rows = { { text = GOLD .. NM(x[1].n) .. "|r" .. (x[1].st ~= 1 and ("  " .. GREY .. L["not known yet how to get it"] .. "|r") or "") } }
    if x[1].st == 1 and not e.quests and not e.craft and #out == 0 and drops == 0 then
      for _, s in ipairs(type(x[2]) == "table" and x[2] or {}) do rows[#rows + 1] = { text = s } end
    end
    section(L["Part of a set"], rows)
  end

  rows = {}
  local S = FLT.REAGENT_SOURCES and FLT.REAGENT_SOURCES[id]
  local sellers = {}
  for _, ids in ipairs({ S and S.v or {}, FLT.VENDOR_REAGENTS and FLT.VENDOR_REAGENTS[id] or {} }) do
    for _, npc in ipairs(ids) do
      local v = FLT.REAGENT_VENDORS and FLT.REAGENT_VENDORS[npc]
      if v and not sellers[npc] and not (side and v[5] and v[5] ~= side) then
        sellers[npc] = true
        placeRow(rows, NM(v[1]), zone(v[2]), place(NM(v[1]), v[2], v[3], v[4]))
      end
    end
  end
  section(L["Sold by"], cut(rows))
  rows = {}
  for _, z in ipairs(S and S.oz or {}) do
    placeRow(rows, NM(S.o or "?"), zone(z[1]), place(NM(S.o or "?"), z[1], z[2], z[3]))
  end
  section(L["Gathered"], cut(rows))

  if #out == 0 and drops == 0 then
    local B = FLT.BOE_ITEMS or {}
    for i = 1, #B - 1, 2 do
      if B[i] == id then section(L["World drop"], { { text = L["Any enemy around its level can drop it, or the auction house has it."], wrap = true } }); break end
    end
  end
  return out
end
IS._reset = function() info, list, scanned = nil, nil, nil end -- (tests)
