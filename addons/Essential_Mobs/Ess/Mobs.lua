-- Essential: what you learned about each mob, in its tooltip only. Times your group killed it (PARTY_KILL, the
-- combat log is forbidden on Forever), corpses you looted and how often each item dropped ("Linen Cloth 34%" =
-- in 34% of the looted corpses). Kept per NPC ID in EssMobsDB.
-- Loot: each loot slot names the corpse(s) it came from (GetLootSourceInfo), so area loot counts for every corpse.
-- A corpse counts once (opening it again, skinning it or full bags don't count twice). Corpses without loot can't be
-- opened, so the percentages are of corpses that had something.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local K = FLT.Ess.Creatures
local MB = {}
FLT.Ess.Mobs = MB
MB.TIP_ITEMS = 6

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end

-- EssMobsDB = { v = 1, npcs = { [npcID] = { k = kills, l = looted, items = { [itemID] = corpses }, name, lo, hi = levels,
--               t = last kill, zones = { [zone] = kills } } },
--               names = { [itemID] = name } }
function MB.DB()
  if type(EssMobsDB) ~= "table" then EssMobsDB = {} end
  local db = EssMobsDB
  db.v = db.v or 1
  if type(db.npcs) ~= "table" then db.npcs = {} end
  if type(db.names) ~= "table" then db.names = {} end
  return db
end
local function npc(id)
  local t = MB.DB().npcs
  t[id] = t[id] or { k = 0, l = 0, items = {} }
  t[id].zones = t[id].zones or {}
  return t[id]
end

MB.NpcID = K.NpcID

-- name and level of a unit the player can see now
function MB.Learn(unit, id)
  local name, lvl = plain(UnitName and UnitName(unit)), plain(UnitLevel and UnitLevel(unit))
  if not id or type(name) ~= "string" or name == "" then return end
  local n = npc(id)
  n.name = name
  if type(lvl) == "number" and lvl > 0 then
    n.lo, n.hi = math.min(n.lo or lvl, lvl), math.max(n.hi or lvl, lvl)
  end
end
local function learnGuid(guid, id)
  local u = K.UnitOf(guid)
  if u then MB.Learn(u, id) end
end
local function zone()
  local z = (GetRealZoneText and plain(GetRealZoneText())) or ""
  return z ~= "" and z or "?"
end

function MB.OnKill(target)
  local id = MB.NpcID(target)
  if not id then return end
  local n = npc(id)
  n.k, n.t = n.k + 1, time()
  local z = zone()
  n.zones[z] = (n.zones[z] or 0) + 1
  learnGuid(target, id)
end

local looted = {} -- corpse GUIDs already counted this game session
local lootedN = 0

-- count one loot window: every corpse once, every item once per corpse
function MB.OnLoot(slots)
  if IsFishingLoot and IsFishingLoot() then return end
  local fresh, seen = {}, {}
  for _, s in ipairs(slots) do
    for _, g in ipairs(s.guids) do
      if not looted[g] and MB.NpcID(g) then fresh[g] = true end
    end
  end
  local db = MB.DB()
  for _, s in ipairs(slots) do
    for _, g in ipairs(s.guids) do
      if fresh[g] then
        local n = npc(MB.NpcID(g))
        if not seen[g] then seen[g] = true; n.l = n.l + 1 end
        if s.id then
          n.items[s.id] = (n.items[s.id] or 0) + 1
          if s.name then db.names[s.id] = s.name end
        end
      end
    end
  end
  for g in pairs(fresh) do
    local id = MB.NpcID(g)
    if not db.npcs[id].name then learnGuid(g, id) end
    if not next(db.npcs[id].zones) then db.npcs[id].zones[zone()] = 0 end -- looted, kill not seen: at least where
    looted[g] = true
    lootedN = lootedN + 1
  end
  if lootedN > 5000 then looted, lootedN = {}, 0 end -- shortcut: forget old corpses on very long sessions
end

-- a drop chance: rare drops keep their decimals (0.30%, not 0%)
function MB.Percent(p)
  if p >= 10 then return string.format("%.0f%%", p) end
  if p >= 1 then return string.format("%.1f%%", p) end
  return string.format("%.2f%%", p)
end

-- tooltip lines for an NPC ID: { left, right } pairs (header first), nil when nothing is known
function MB.TipLines(id)
  local n = id and MB.DB().npcs[id]
  if not n or (n.k == 0 and n.l == 0) then return nil end
  local out = { { string.format(L["Killed %d  ·  looted %d"], n.k, n.l), "" } }
  if n.l > 0 then
    local ids = {}
    for item in pairs(n.items) do ids[#ids + 1] = item end
    table.sort(ids, function(a, b) if n.items[a] ~= n.items[b] then return n.items[a] > n.items[b] end return a < b end)
    for i = 1, math.min(#ids, MB.TIP_ITEMS) do
      local item = ids[i]
      local name = MB.DB().names[item] or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item)) or ("item " .. item)
      out[#out + 1] = { "  " .. name, MB.Percent(n.items[item] * 100 / n.l) }
    end
    if #ids > MB.TIP_ITEMS then out[#out + 1] = { "  " .. string.format(L["+%d more"], #ids - MB.TIP_ITEMS), "" } end
  end
  return out
end

function MB.OnUnitTooltip(tt)
  if not tt or not tt.GetUnit then return end
  local _, unit = tt:GetUnit()
  unit = plain(unit)
  local guid = unit and UnitGUID and plain(UnitGUID(unit))
  local id = MB.NpcID(guid)
  if id and MB.DB().npcs[id] then MB.Learn(unit, id) end
  local lines = MB.TipLines(id)
  if not lines then return end
  for i, l in ipairs(lines) do
    if i == 1 then tt:AddLine(l[1], 1, 0.82, 0)
    else tt:AddDoubleLine(l[1], l[2], 0.85, 0.85, 0.85, 1, 1, 1) end
  end
end

local ev = CreateFrame("Frame")
MB._frame = ev
ev:RegisterEvent("PLAYER_LOGIN")
pcall(ev.RegisterEvent, ev, "PARTY_KILL")
ev:RegisterEvent("LOOT_READY")
ev:RegisterEvent("LOOT_OPENED")
ev:SetScript("OnEvent", function(_, e, a1, a2)
  if e == "PARTY_KILL" then
    pcall(MB.OnKill, a2)
  elseif e == "LOOT_READY" or e == "LOOT_OPENED" then
    pcall(function() MB.OnLoot(K.WithCorpse(K.LootSlots())) end)
  elseif e == "PLAYER_LOGIN" then
    MB.DB()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
        if tt == GameTooltip then pcall(MB.OnUnitTooltip, tt) end
      end)
    elseif GameTooltip and GameTooltip.HookScript then
      GameTooltip:HookScript("OnTooltipSetUnit", function(tt) pcall(MB.OnUnitTooltip, tt) end)
    end
  end
end)
