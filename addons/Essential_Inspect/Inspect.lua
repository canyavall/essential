-- Essential: Inspect (2026-12-20, user: "a new feature, can be enabled / disabled: when inspecting someone we can see talents and
-- as much information as we can from that character ... like the Examiner addon does"). Own code. When you inspect a player
-- (the game's inspect window, or Inspect in Essential's Inspect tab) his gear, stat totals, talents, guild and PvP rank are read
-- and kept (EssInspectDB.players, the last 300), so the Inspect tab shows him again later. The window: InspectUI.lua.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local I = {}
FLT.Ess.Inspect = I
I.MAX = 300
-- the slots in the order of the character window: left column, right column, weapons
I.SLOTS = { 1, 2, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
-- slots most players enchant: a missing enchant is pointed out (head, legs and shoulders need reputation; rings, ranged: rarely)
I.ENCHANT_EXPECTED = { [15] = true, [5] = true, [9] = true, [10] = true, [8] = true, [16] = true }

function I.DB()
  if type(EssInspectDB) ~= "table" then EssInspectDB = {} end
  local d = EssInspectDB
  d.players = type(d.players) == "table" and d.players or {}
  return d
end

-- links -------------------------------------------------------------------------------------------------------------------
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
function I.ItemID(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
function I.EnchantID(link)
  local e = type(link) == "string" and tonumber(link:match("item:%d+:(%d+)")) or nil
  return e and e > 0 and e or nil
end
function I.Enchant(link)
  local e = I.EnchantID(link)
  if not e then return nil end
  local en = FLT.ENCHANTS and FLT.ENCHANTS[e]
  return e, en and en[1] or string.format(L["Enchant %d"], e), en
end
function I.ItemLevel(link)
  local lv
  if C_Item and C_Item.GetDetailedItemLevelInfo then lv = C_Item.GetDetailedItemLevelInfo(link) end
  if not lv and GetItemInfo then lv = select(4, GetItemInfo(link)) end
  return lv
end
-- average item level over the gear slots (not shirt and tabard); a two-hander with an empty off hand counts twice
function I.AverageLevel(items)
  local sum, n, missing = 0, 0, false
  for _, slot in ipairs(I.SLOTS) do
    if slot ~= 4 and slot ~= 19 then
      local link = items[slot]
      if slot == 17 and not link then
        local mh = items[16]
        local loc = mh and GetItemInfoInstant and select(4, GetItemInfoInstant(mh))
        if loc == "INVTYPE_2HWEAPON" then link = mh end
      end
      if link then
        local lv = I.ItemLevel(link)
        if lv then sum = sum + lv else missing = true end
      end
      n = n + 1
    end
  end
  if n == 0 or sum == 0 then return nil end
  return sum / n, missing
end

-- stat totals -------------------------------------------------------------------------------------------------------------
local PERCENT = { hit = true, crit = true, haste = true, dodge = true, parry = true, block = true, shit = true, scrit = true, shaste = true }
local RES = { FIRE_RES = "RESISTANCE2_NAME", NATURE_RES = "RESISTANCE3_NAME", FROST_RES = "RESISTANCE4_NAME",
  SHADOW_RES = "RESISTANCE5_NAME", ARCANE_RES = "RESISTANCE6_NAME" }
local function add(out, k, v) k = RES[k] or k; out[k] = (out[k] or 0) + v end
-- items { [slot] = link } -> { [GetItemStats key] = total } from the items, their enchants and the set bonuses worn;
-- 2nd value: true when an item's stats are not loaded yet (the client asks the server; GET_ITEM_INFO_RECEIVED)
-- Hit, crit and so on as the percent they give (key "PCT_..."), not as rating: by the game's own rates for a player of your level
-- (lv), else by those of level 60 (GEAR_RATING).
function I.Stats(items, lv)
  local KEYS, RATING, S = FLT.GEAR_STAT_KEYS or {}, FLT.GEAR_RATING or {}, FLT.Ess.CharStats
  local rates = S and S.Rates and (not lv or lv == UnitLevel("player")) and S.Rates() or {}
  local out = {}
  local open = FLT.GearStats.Each(items, function(_, k, v)
    local s = KEYS[k]
    if s and PERCENT[s] and RATING[s] then
      local own = s == "shit" and "hit" or s == "scrit" and "crit" or s == "shaste" and "haste" or s
      k, v = "PCT_" .. k, v * (rates[own] or 1 / RATING[s])
    end
    add(out, k, v)
  end, true)
  for k, v in pairs(out) do if k:find("^PCT_") then out[k] = math.floor(v * 100 + 0.5) / 100 end end
  return out, open
end
-- what a stat key is called; 2nd value: a percent
function I.StatLabel(k)
  local pk = k:match("^PCT_(.+)$")
  if pk then return (type(_G[pk]) == "string" and _G[pk] or pk), true end
  if k == "WEAPON_DAMAGE" then return L["Weapon damage"] end
  if type(_G[k]) == "string" then return _G[k] end
  return (k:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower())
end
-- the order stats are listed in: main stats, offense, defense, regeneration, resistances, the rest by name
local ORDER = { "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_INTELLECT_SHORT",
  "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "ITEM_MOD_SPELL_POWER_SHORT",
  "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_HIT_RATING_SHORT", "PCT_ITEM_MOD_HIT_RATING_SHORT",
  "ITEM_MOD_CRIT_RATING_SHORT", "PCT_ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT", "PCT_ITEM_MOD_HIT_SPELL_RATING_SHORT",
  "ITEM_MOD_SPELL_CRIT_RATING_SHORT", "PCT_ITEM_MOD_SPELL_CRIT_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT", "PCT_ITEM_MOD_HASTE_RATING_SHORT",
  "WEAPON_DAMAGE", "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "RESISTANCE0_NAME", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
  "ITEM_MOD_DODGE_RATING_SHORT", "PCT_ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "PCT_ITEM_MOD_PARRY_RATING_SHORT",
  "ITEM_MOD_BLOCK_RATING_SHORT", "PCT_ITEM_MOD_BLOCK_RATING_SHORT", "ITEM_MOD_BLOCK_VALUE_SHORT", "ITEM_MOD_POWER_REGEN",
  "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_HEALTH_REGENERATION_SHORT", "ITEM_MOD_HEALTH_SHORT", "ITEM_MOD_MANA_SHORT",
  "RESISTANCE2_NAME", "RESISTANCE3_NAME", "RESISTANCE4_NAME", "RESISTANCE5_NAME", "RESISTANCE6_NAME" }
local rank = {}
for i, k in ipairs(ORDER) do rank[k] = i end
-- both totals -> rows { key, label, pct, them, you } in list order
function I.StatRows(them, you)
  local keys, seen = {}, {}
  for _, t in ipairs({ them or {}, you or {} }) do
    for k, v in pairs(t) do if not seen[k] and v ~= 0 then seen[k] = true; keys[#keys + 1] = k end end
  end
  table.sort(keys, function(a, b)
    local ra, rb = rank[a] or 999, rank[b] or 999
    if ra ~= rb then return ra < rb end
    return I.StatLabel(a) < I.StatLabel(b)
  end)
  local out = {}
  for _, k in ipairs(keys) do
    local label, pct = I.StatLabel(k)
    out[#out + 1] = { key = k, label = label, pct = pct, them = (them or {})[k] or 0, you = (you or {})[k] or 0 }
  end
  return out
end
function I.MyItems()
  local out = {}
  for _, slot in ipairs(I.SLOTS) do local l = GetInventoryItemLink and GetInventoryItemLink("player", slot); if l then out[slot] = l end end
  return out
end

-- reading a player --------------------------------------------------------------------------------------------------------
local function guidOf(unit) return UnitGUID and FLT.Str(UnitGUID(unit)) or nil end -- (nil while the game hides it)
local function inspectConfig()
  return type(Constants) == "table" and type(Constants.TraitConsts) == "table" and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1
end
function I.KeyOf(name, realm)
  realm = (realm and realm ~= "") and realm or (GetRealmName and GetRealmName()) or ""
  return name .. "-" .. realm:gsub("%s", ""), realm
end
-- reads the unit into its saved entry; 2nd value: something is not loaded yet (read again a moment later)
function I.Read(unit)
  if not (unit and UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return nil end
  local name, realm = UnitName(unit)
  name, realm = FLT.Str(name), FLT.Str(realm)
  if not name or name == "" or name == (UNKNOWNOBJECT or "Unknown") then return nil end
  local key
  key, realm = I.KeyOf(name, realm)
  local d = I.DB()
  local r = d.players[key] or {}
  r.name, r.realm, r.key, r.guid = name, realm, key, guidOf(unit) or r.guid
  r.lv = UnitLevel and UnitLevel(unit) or r.lv
  local _, cls, classID = UnitClass(unit)
  r.class, r.classID = cls or r.class, classID or r.classID
  if UnitRace then local rn, rf = UnitRace(unit); r.race, r.raceFile = rn or r.race, rf or r.raceFile end
  r.sex = UnitSex and UnitSex(unit) or r.sex
  r.faction = UnitFactionGroup and UnitFactionGroup(unit) or r.faction
  if GetGuildInfo then local g, gr = GetGuildInfo(unit); r.guild, r.guildRank = g, g and gr or nil end
  r.t = time and time() or 0
  r.zone = GetRealZoneText and GetRealZoneText() or r.zone
  -- gear: a slot with a picture but no link yet is still loading; then the last known link stays
  local open = false
  local items = {}
  for _, slot in ipairs(I.SLOTS) do
    local link = GetInventoryItemLink and GetInventoryItemLink(unit, slot)
    if link then items[slot] = link
    elseif GetInventoryItemTexture and GetInventoryItemTexture(unit, slot) then
      open = true
      items[slot] = type(r.items) == "table" and r.items[slot] or nil
    end
  end
  r.items = items
  -- talents: the game keeps the inspected player's build as its own config
  local ok, build = false, nil
  if FLT.TalentBuildOf and r.classID then ok, build = pcall(FLT.TalentBuildOf, inspectConfig(), r.classID) end
  if ok and build and (build.pts[1] + build.pts[2] + build.pts[3]) > 0 then r.talents = build
  elseif (r.lv or 0) >= 10 then open = true end
  if C_Traits and C_Traits.GenerateInspectImportString then
    local ok, s = pcall(C_Traits.GenerateInspectImportString, unit)
    if ok and type(s) == "string" and s ~= "" then r.gameCode = s end
  end
  -- PvP rank (Classic: 0 = none)
  if UnitPVPRank then
    local ok, pr = pcall(UnitPVPRank, unit)
    if ok and type(pr) == "number" then
      local nm = pr > 0 and GetPVPRankInfo and select(1, GetPVPRankInfo(pr, unit))
      r.pvpName = type(nm) == "string" and nm or nil
    end
  end
  d.players[key] = r
  I.Prune()
  return r, open
end
-- keep the last I.MAX
function I.Prune()
  local d = I.DB()
  local list = {}
  for k, r in pairs(d.players) do list[#list + 1] = { k, type(r) == "table" and r.t or 0 } end
  if #list <= I.MAX then return end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  for i = I.MAX + 1, #list do d.players[list[i][1]] = nil end
end
function I.Forget(key) I.DB().players[key] = nil; I.Changed(nil) end
-- the saved players, newest first; text filters by name, guild, class
function I.List(text)
  local out = {}
  text = text and text:lower() or ""
  for _, r in pairs(I.DB().players) do
    if type(r) == "table" and r.name then
      local hay = (r.name .. " " .. (r.guild or "") .. " " .. (r.class or "") .. " " .. (r.realm or "")):lower()
      if text == "" or hay:find(text, 1, true) then out[#out + 1] = r end
    end
  end
  table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return out
end

-- listeners: the window shows a read as it comes in
I.listeners = {}
function I.OnChange(fn) I.listeners[#I.listeners + 1] = fn end
function I.Changed(r) for _, fn in ipairs(I.listeners) do FLT.SafeCall("Inspect", fn, r) end end

-- which unit an INSPECT_READY is for: the inspect window's, the one we asked for, or a unit with that GUID
local asked -- { unit, guid, t }
local function unitFor(guid)
  local cands = {}
  if type(InspectFrame) == "table" and InspectFrame.unit then cands[#cands + 1] = InspectFrame.unit end
  if asked then cands[#cands + 1] = asked.unit end
  for _, u in ipairs({ "target", "mouseover", "focus" }) do cands[#cands + 1] = u end
  for i = 1, 4 do cands[#cands + 1] = "party" .. i end
  for i = 1, 40 do cands[#cands + 1] = "raid" .. i end
  for i = 1, 40 do cands[#cands + 1] = "nameplate" .. i end
  for _, u in ipairs(cands) do
    if UnitExists and UnitExists(u) and (not guid or guidOf(u) == guid) then return u end
  end
end
-- that player as a unit when he is near you (his model), else nil
function I.UnitOf(guid) return guid and unitFor(guid) or nil end
-- kept only when you inspect (the inspect window is open, or Essential asked): other addons inspect quietly too
local function wanted()
  if asked and (not time or time() - asked.t < 10) then return true end
  return type(InspectFrame) == "table" and InspectFrame.IsShown and InspectFrame:IsShown() and true or false
end
-- the player the game was last asked about, by anyone: its talents are that one's, so a later read of someone else stops
local lastGUID
if type(NotifyInspect) == "function" and hooksecurefunc then
  hooksecurefunc("NotifyInspect", function(unit)
    local g = unit and UnitGUID and UnitGUID(unit)
    if FLT.IsSecret and FLT.IsSecret(g) then g = nil end
    lastGUID = g
  end)
end
local function readLater(unit, guid, tries)
  if not (C_Timer and C_Timer.After) then return end
  C_Timer.After(tries == 1 and 0.5 or 1.5, function()
    if guidOf(unit) ~= guid or lastGUID and lastGUID ~= guid then return end
    local r, open = I.Read(unit)
    if r then I.Changed(r) end
    if open and tries < 4 then readLater(unit, guid, tries + 1) end
  end)
end
function I.OnInspectReady(guid)
  if not wanted() or FLT.IsSecret(guid) then return end
  -- the answer to another addon's question: ours still comes (with the inspect window open it may be the window's)
  local other = asked and asked.guid and guid and guid ~= asked.guid and (not time or time() - asked.t < 10)
  if other and not (type(InspectFrame) == "table" and InspectFrame.IsShown and InspectFrame:IsShown()) then return end
  local unit = unitFor(guid)
  if not unit then return end
  local r, open = I.Read(unit)
  if not r then return end
  I.Changed(r)
  if open then readLater(unit, guidOf(unit), 1) end
  if not other then asked = nil end
end
-- inspect a unit from Essential (the game's inspect window opens too: its data comes with it)
function I.Inspect(unit)
  unit = unit or "target"
  if not (UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return false, L["Target a player first."] end
  if CanInspect and not CanInspect(unit) then return false, L["Too far away to inspect."] end
  asked = { unit = unit, guid = guidOf(unit), t = time and time() or 0 }
  if InspectUnit then InspectUnit(unit) elseif NotifyInspect then NotifyInspect(unit) end
  return true
end

-- inspect without opening the game's window (the Guild module: guild members you target or mouse over); false when the game
-- cannot (too far, not a player, the inspect window is open for someone else)
function I.Quiet(unit)
  if not (unit and UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) or not NotifyInspect then return false end
  if CanInspect and not CanInspect(unit) then return false end
  if type(InspectFrame) == "table" and InspectFrame.IsShown and InspectFrame:IsShown() then return false end
  asked = { unit = unit, guid = guidOf(unit), t = time and time() or 0 }
  NotifyInspect(unit)
  return true
end
-- the saved entry of a player: by GUID, else by name (and realm when given). With a GUID a name alone only finds an entry that has
-- none: characters share first names on Forever
function I.Find(guid, name)
  local lname = name and name:lower()
  local byName
  for _, r in pairs(I.DB().players) do
    if type(r) == "table" then
      if guid and r.guid == guid then return r end
      if lname and r.name and not (guid and r.guid) and (r.name:lower() == lname or (r.key and r.key:lower() == lname)) then byName = byName or r end
    end
  end
  return byName
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("INSPECT_READY")
ev:SetScript("OnEvent", function(_, event, guid)
  if event == "INSPECT_READY" then FLT.SafeCall("Inspect", I.OnInspectReady, guid) end
end)
I._setAsked = function(a) asked = a end -- (tests)
