local _, FLT = ...

-- Characters (6.7.0, user 01.12.2026: "im armory gerne eine uebersicht meiner alts ... am besten alle charactere"):
-- what is kept of every character of the account when he logs in and plays, for the header's character list, the Bank, Quests, Reputation ...
-- (the Armory's own Characters page was removed 2026-12-23, user):
-- OneForAllDB.chars[FLT.CharKey()] = { name, realm, class, full (FLT.CharSave), lv, seen (epoch), race, faction, gear = {[slot] = item string}, profs = {{name, rank, max}}, rep = {{n, id, st, v, m, h}},
--   bags = {[item ID] = count}, bank = {[item ID] = count}, bankAt = when it was last open }
-- Gold and profession cooldowns stay where they are (OneForAllDB.infoGold / profCD, UI/InfoBar.lua).
-- Lean: one debounced pass (3 s) after the events, only the parts that changed; nothing runs on a timer.

local C = {}
FLT.Chars = C
-- after the saved data changed: every C.OnChange(fn) (the Bank module)
local listeners = {}
function C.OnChange(fn) listeners[#listeners + 1] = fn end
function C.Changed()
  for _, fn in ipairs(listeners) do FLT.SafeCall("Characters", fn) end
end

local function db()
  if type(OneForAllDB) ~= "table" or not FLT.CharKey then return nil end
  OneForAllDB.chars = OneForAllDB.chars or {}
  local t, key = OneForAllDB.chars, FLT.CharKey()
  if not key then return nil end
  local d = t[key]
  if type(d) ~= "table" then d = {}; FLT.CharSave(t, d) end
  return d
end

-- own professions (and Lockpicking): { {name, rank, max}, ... } - also for the tooltip of the Professions tab (UI/InfoBar.lua)
function FLT.MyProfessions()
  local seen, rows = {}, {}
  local function add(name, rank, maxRank)
    local key = FLT.SkillKey and FLT.SkillKey(name) or name
    rank = tonumber(rank)
    if not rank or not key or seen[key] or not ((FLT.PROF_SPELLS and FLT.PROF_SPELLS[key]) or key == "Lockpicking") then return end
    seen[key] = true; rows[#rows + 1] = { name, rank, tonumber(maxRank) }
  end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for k = 1, 6 do
      if list[k] then local ok, n, _, r, m = pcall(GetProfessionInfo, list[k]); if ok then add(n, r, m) end end
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() or 0 do
      local n, header, _, r, _, _, m = GetSkillLineInfo(i)
      if not header then add(n, r, m) end
    end
  end
  return rows
end

local function base(d)
  d.seen = time()
  -- some realms give no name (user's screenshot 01.12.: an empty realm heading): the name without spaces then
  if d.realm == "" and GetNormalizedRealmName then d.realm = GetNormalizedRealmName() or "" end
  local lv, xpMax = UnitLevel and UnitLevel("player"), UnitXPMax and UnitXPMax("player")
  if not (lv and lv > 0 and xpMax and xpMax > 0) then return end -- not ready yet
  d.lv = lv
  d.maxLv, d.xp, d.xpMax, d.rested, d.resting, d.zone = nil, nil, nil, nil, nil, nil -- (the removed Characters page's)
  if UnitRace then local rn, rf, rid = UnitRace("player"); d.race, d.raceFile, d.raceID = rn or d.race, rf or d.raceFile, rid or d.raceID end
  d.faction = UnitFactionGroup and UnitFactionGroup("player") or d.faction
  d.sex = UnitSex and UnitSex("player") or d.sex -- (the race / gender picture in the Gear Planner, beta6)
end

local function gear(d)
  if not GetInventoryItemLink then return end
  d.gear = d.gear or {}
  for slot = 1, 19 do
    local link = GetInventoryItemLink("player", slot)
    d.gear[slot] = type(link) == "string" and link:match("|H(item:[^|]+)|h") or nil
  end
end

local function rep(d)
  local out, head = {}, nil
  local CR = type(C_Reputation) == "table" and C_Reputation
  local n = (CR and CR.GetNumFactions and CR.GetNumFactions()) or (GetNumFactions and GetNumFactions()) or 0
  for i = 1, n do
    local name, st, lo, hi, val, isHeader, hasRep, fid, shut
    if CR and CR.GetFactionDataByIndex then
      local f = CR.GetFactionDataByIndex(i)
      if type(f) == "table" then
        name, st, lo, hi, val = f.name, f.reaction, f.currentReactionThreshold, f.nextReactionThreshold, f.currentStanding
        isHeader, hasRep, fid, shut = f.isHeader, f.isHeaderWithRep, f.factionID, f.isCollapsed
      end
    elseif GetFactionInfo then
      local _
      name, _, st, lo, hi, val, _, _, isHeader, shut, hasRep, _, _, fid = GetFactionInfo(i)
    end
    if name then
      if isHeader and not hasRep then
        head = name
        -- a group folded in the game's own window lists none of its factions: keep the ones saved before (2026-12-23)
        if shut then for _, r in ipairs(type(d.rep) == "table" and d.rep or {}) do if r.h == name then out[#out + 1] = r end end end
      elseif st then out[#out + 1] = { n = name, id = fid, st = st, v = (val or 0) - (lo or 0), m = (hi or 0) - (lo or 0), h = head } end
    end
  end
  if #out > 0 then d.rep = out end -- (an empty list right after login: keep the last one)
end

local function count(bags, old)
  local t = old or {}
  for k in pairs(t) do t[k] = nil end
  FLT.EachBagItem(bags, function(id, n) t[id] = (t[id] or 0) + n end)
  return t
end
-- up to 2026-12-24 the reagent bag was saved with the bank: taken out of it once, or its items count twice until the next visit
local function fixOldBank(d)
  if d.reagentBag then return end
  d.reagentBag = true
  local bag = FLT.BagLists()[6]
  if not (bag and type(d.bank) == "table") then return end
  FLT.EachBagItem({ bag }, function(id, n) local left = (d.bank[id] or 0) - n; d.bank[id] = left > 0 and left or nil end)
end

-- the bank: read right away while it is open (the game already bundles its bag events), never after it closed - the slots
-- can read empty then (the Crafting List lost its bank counts that way, 6.2.6)
local function readBank()
  local d = db()
  if d and FLT.BagSlots(-1) > 0 then
    local _, bank = FLT.BagLists()
    d.bank, d.bankAt, d.reagentBag = count(bank, d.bank), time(), true
    C.Changed()
  end
end

-- Essential (user 20.12.2026: "the profile on top shows the data of all my chars"): the quests of the character, so the Quests tab,
-- Dungeons & Raids and attunements can show another of your characters (FLT.Who.IsQuestDone / QuestLog): d.done = sorted list of
-- completed quest IDs, d.qlog = { [quest ID] = true (ready to turn in) / false } for the quest log
local function quests(d, withDone)
  local ids
  local CQ = C_QuestLog
  if not withDone then -- (the log only)
  elseif CQ and CQ.GetAllCompletedQuestIDs then
    local ok, list = pcall(CQ.GetAllCompletedQuestIDs)
    if ok and type(list) == "table" then ids = {}; for _, id in ipairs(list) do ids[#ids + 1] = id end end
  end
  if withDone and not ids and GetQuestsCompleted then
    local ok, set = pcall(GetQuestsCompleted)
    if ok and type(set) == "table" then ids = {}; for id, v in pairs(set) do if v then ids[#ids + 1] = id end end end
  end
  if ids and #ids > 0 then table.sort(ids); d.done = ids end -- (an empty answer right after login: keep the last list)
  local log = {}
  FLT.EachLogQuest(function(id, _, complete) if id then log[id] = complete end end)
  d.qlog = log
end
C._quests = quests -- (tests)

-- what the character has learned, for the Classes tab from any other character (2026-12-20): the class trainer's spells and
-- weapon skills he knows (d.spells, FLT.TrainerKnownIDs), and copies of his pets' ranks (hunters) and his demons' spells
-- (warlocks) - those live in OneForAllCharDB, which no other character can read
local function copy(v) if type(v) ~= "table" then return v end local o = {}; for k, x in pairs(v) do o[k] = copy(x) end; return o end
-- the pets' copies alone (PET_BAR_UPDATE fires often for hunters and warlocks: 2026-12-21 it ran the whole scan below each time)
local function pets(d)
  local cdb = OneForAllCharDB
  if type(cdb) == "table" then
    if type(cdb.petAbilities) == "table" then d.petAbilities = copy(cdb.petAbilities) end
    if type(cdb.demonKnown) == "table" then d.demonKnown = copy(cdb.demonKnown); d.demonSeen = copy(cdb.demonSeen) end
  end
end
local function learned(d)
  if FLT.TrainerKnownIDs then
    local ok, ids = pcall(FLT.TrainerKnownIDs)
    if ok and type(ids) == "table" and #ids > 0 then d.spells = ids end -- (an empty answer right after login: keep the last list)
  end
  pets(d)
end
C._learned = learned

local dirty, pending, bankOpen = {}, false, false
local CFG_KEYS = { "gearSpec", "gearCustom", "gearCustomV", "gearProfiles", "gearProfile", "gearUsePawn", "gvOther" }
-- the Gear Value settings of this character, for planning for him from another one (6.7.0-beta5); the same tables while he plays
local function config(d)
  if type(OneForAllCharDB) ~= "table" then return end
  d.cfg = d.cfg or {}
  for _, k in ipairs(CFG_KEYS) do d.cfg[k] = OneForAllCharDB[k] end
end
local function run()
  pending = false
  local d = db(); if not d then return end
  if dirty.base then
    FLT.CharSave(OneForAllDB.chars, d); base(d) -- (stamps the name again: the surname comes later)
    config(d)
  end
  if dirty.talents and FLT.TalentPointsPerTree then
    local ok, pts = pcall(FLT.TalentPointsPerTree)
    if ok and type(pts) == "table" then d.pts = { pts[1] or 0, pts[2] or 0, pts[3] or 0 } end
    -- his whole build (2026-12-22): Character > Talents shows it for this character from any other
    local cfg = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    local _, _, classID = UnitClass("player")
    local okB, b = false, nil
    if cfg and classID and FLT.TalentBuildOf then okB, b = pcall(FLT.TalentBuildOf, cfg, classID) end
    if okB and type(b) == "table" and b.code then d.build = b.code end
  end
  if dirty.gear then gear(d) end
  if (dirty.gear or dirty.base or dirty.profs) and FLT.Ess and FLT.Ess.CharStats then FLT.SafeCall("Statistics", FLT.Ess.CharStats.Read) end
  if dirty.profs then local p = FLT.MyProfessions(); if #p > 0 then d.profs = p end end
  if dirty.rep then rep(d) end
  if dirty.quests or dirty.qlog then quests(d, dirty.quests) end
  if dirty.spells then learned(d) elseif dirty.pet then pets(d) end
  if dirty.bags then fixOldBank(d); d.bags = count(FLT.BagLists(), d.bags) end
  if dirty.gold and FLT.SaveGold then FLT.SaveGold(dirty.gold == "money") end -- OneForAllDB.infoGold (UI/InfoBar.lua), also with the info bar off
  for k in pairs(dirty) do dirty[k] = nil end
  d.seen = time()
  C.Changed()
end
local function mark(...)
  for i = 1, select("#", ...) do dirty[select(i, ...)] = true end
  if pending then return end
  pending = true
  if C_Timer and C_Timer.After then C_Timer.After(3, function() FLT.SafeCall("Characters", run) end) else run() end
end
C._run, C._mark = run, mark -- (tests)

local EV = {
  CHARACTER_POINTS_CHANGED = "talents", TRAIT_CONFIG_UPDATED = "talents", PLAYER_TALENT_UPDATE = "talents",
  PLAYER_LEVEL_UP = "base", PLAYER_EQUIPMENT_CHANGED = "gear", SKILL_LINES_CHANGED = "profs", UPDATE_FACTION = "rep",
  LEARNED_SPELL_IN_TAB = "spells", PET_BAR_UPDATE = "pet", CRAFT_CLOSE = "pet",
  QUEST_TURNED_IN = "quests", QUEST_ACCEPTED = "qlog", QUEST_REMOVED = "qlog", QUEST_LOG_UPDATE = "qlog",
}
-- events that also change what he has learned (weapon skills; a level reached)
local EV_SPELLS = { SKILL_LINES_CHANGED = true, PLAYER_LEVEL_UP = true }
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("PLAYER_LOGOUT"); f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("BANKFRAME_OPENED"); f:RegisterEvent("BANKFRAME_CLOSED"); f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
f:RegisterEvent("PLAYER_MONEY")
for e in pairs(EV) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    mark("base", "gear", "profs", "rep", "bags", "talents", "gold", "quests", "spells")
    if type(OneForAllDB) == "table" then OneForAllDB.whoHidden = nil end -- (characters taken off the Gear Planner's portraits, gone 2026-12-26)
    if type(OneForAllDB) == "table" then OneForAllDB.modelTest = nil end -- (6.7.0-beta8's model check, no longer written)
  elseif event == "PLAYER_LOGOUT" then -- (bags are not read here: they can be empty at logout)
    local d = db(); if d then d.seen = time(); config(d); pcall(learned, d) end
  elseif event == "BAG_UPDATE_DELAYED" then mark("bags"); if bankOpen then readBank() end
  elseif event == "BANKFRAME_OPENED" then bankOpen = true; readBank()
  elseif event == "PLAYERBANKSLOTS_CHANGED" then if bankOpen then readBank() end
  elseif event == "BANKFRAME_CLOSED" then bankOpen = false
  elseif event == "PLAYER_MONEY" then mark("gold"); dirty.gold = "money"
  elseif EV[event] then mark(EV[event]); if EV_SPELLS[event] then mark("spells") end end
end)

-- PLANNING FOR ANOTHER CHARACTER (6.7.0-beta5, user 01.12.2026: "vom bankcharacter auch den gearplanner fuer einen anderen character
-- nutzen ... portraits von den eigenen characteren ... ausgewaehlt ist immer der aktuell gespielte"; "wishlist muss auch pro character
-- funktionieren"; "nur die eigene fraktion"). FLT.Who.key = the character the Gear Planner plans for (nil = the one played). While it is
-- set, the planner and the Gear Value read that character's saved data through the functions below instead of the game's - they keep
-- the game's names and arguments (UnitClass("player"), GetInventoryItemLink("player", slot) ...) and are used as locals there.
-- Essential (20.12.2026): set from the window's header too (Ess/ViewAs.lua) and kept until another is picked - every tab then shows
-- that character (gear, level, spec, reputation, quests). FLT.Who.OnChange(fn) for the parts that draw again.
local Who = {}
FLT.Who = Who
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local function alt()
  local k = Who.key
  local t = k and type(OneForAllDB) == "table" and OneForAllDB.chars
  return type(t) == "table" and t[k] or nil
end
Who.Data = alt
function Who.Active() return alt() ~= nil end
local function real(name, ...) local fn = _G[name]; if fn then return fn(...) end end
local function gearOf(d, slot) return type(d.gear) == "table" and d.gear[slot] or nil end
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
function Who.UnitClass(unit, ...)
  local d = unit == "player" and alt()
  if d then return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[d.class]) or d.class, d.class, CLASS_ID[d.class] end
  local v = unit == "player" and FLT.ViewOther and FLT.ViewOther() -- Essential: the class picked in the header
  if v then return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[v]) or v, v, CLASS_ID[v] end
  return real("UnitClass", unit, ...)
end
function Who.UnitLevel(unit, ...) local d = unit == "player" and alt(); if d then return d.lv or 1 end return real("UnitLevel", unit, ...) end
function Who.UnitFactionGroup(unit, ...) local d = unit == "player" and alt(); if d then return d.faction, d.faction end return real("UnitFactionGroup", unit, ...) end
function Who.UnitRace(unit, ...) local d = unit == "player" and alt(); if d then return d.race, d.raceFile, d.raceID end return real("UnitRace", unit, ...) end
function Who.UnitName(unit, ...) local d = unit == "player" and alt(); if d then return d.name end return real("UnitName", unit, ...) end
function Who.GetInventoryItemLink(unit, slot, ...) local d = unit == "player" and alt(); if d then return gearOf(d, slot) end return real("GetInventoryItemLink", unit, slot, ...) end
function Who.GetInventoryItemID(unit, slot, ...) local d = unit == "player" and alt(); if d then return idOf(gearOf(d, slot)) end return real("GetInventoryItemID", unit, slot, ...) end
function Who.GetInventoryItemTexture(unit, slot, ...)
  local d = unit == "player" and alt()
  if d then local id = idOf(gearOf(d, slot)); return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil end
  return real("GetInventoryItemTexture", unit, slot, ...)
end
function Who.GetInventoryItemQuality(unit, slot, ...)
  local d = unit == "player" and alt()
  if d then
    local link = gearOf(d, slot); if not link then return nil end
    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(link)
    local gii = (C_Item and C_Item.GetItemInfo) or GetItemInfo -- (the Forever client has only C_Item's)
    if not q and gii then q = select(3, gii(link)) end
    return q
  end
  return real("GetInventoryItemQuality", unit, slot, ...)
end
-- the per-character settings of the Gear Value (spec, own weights ...): the played character's OneForAllCharDB, else a copy kept
-- with the other character (choices made here stay for planning; when he plays, his own settings count again)
function Who.DB()
  local d = alt()
  if d then d.cfg = d.cfg or {}; return d.cfg end
  local v = FLT.ViewDB and FLT.ViewDB(); if v then return v end -- Essential: another class picked in the header keeps its own settings
  return OneForAllCharDB
end
-- quests of the character viewed: true / false; nil = the played one (ask the game). His list comes from his last login.
local doneOf, doneSet
function Who.IsQuestDone(qid)
  local d = alt(); if not d then return nil end
  -- (2026-12-21: an alt with no saved list yet - d.done nil, like doneOf at the start - left doneSet nil: an error that took the
  -- page with it)
  if doneSet == nil or doneOf ~= d.done then
    doneOf, doneSet = d.done, {}
    for _, id in ipairs(type(d.done) == "table" and d.done or {}) do doneSet[id] = true end
  end
  return doneSet[qid] == true
end
-- his quest log: { [quest ID] = ready to turn in }; nil = the played one
function Who.QuestLog() local d = alt(); if not d then return nil end return type(d.qlog) == "table" and d.qlog or {} end
-- his saved reputation with a faction: standing (1-8), value in the rank, rank size, name; nil = the played one or not met
function Who.Standing(fid)
  local d = alt(); if not d then return nil end
  for _, r in ipairs(type(d.rep) == "table" and d.rep or {}) do
    if r.id == fid then return r.st, r.v or 0, r.m or 0, r.n end
  end
  return false
end
-- the reputation list of the character shown, in the game's order: { { n, id, st, v, m, h = the game's group } }
function Who.RepList()
  local d = alt() or db()
  return d and type(d.rep) == "table" and d.rep or {}
end
function Who.TalentPoints()
  local d = alt()
  if d then return d.pts end
  return FLT.TalentPointsPerTree and FLT.TalentPointsPerTree() or nil
end
-- how many of an item the character has (bags, bank, worn)
function Who.ItemCount(id)
  local d = alt()
  if not d then local fn = GetItemCount or (C_Item and C_Item.GetItemCount); return fn and fn(id, true) or 0 end
  local n = (type(d.bags) == "table" and d.bags[id] or 0) + (type(d.bank) == "table" and d.bank[id] or 0)
  for slot = 1, 19 do if idOf(gearOf(d, slot)) == id then n = n + 1 end end
  return n
end
-- the items in bags and bank: { [id] = count } (nil = the played character: the planner reads the game itself)
function Who.Items()
  local d = alt(); if not d then return nil end
  local t = {}
  for _, src in ipairs({ d.bags, d.bank }) do if type(src) == "table" then for id, n in pairs(src) do t[id] = (t[id] or 0) + n end end end
  return t
end
-- the professions as the Skill-Up data keeps them: { [English name] = { skill = n } } (the played character: OneForAllCharDB.professions)
function Who.Professions()
  local d = alt()
  if not d then return type(OneForAllCharDB) == "table" and OneForAllCharDB.professions or nil end
  local t = {}
  for _, p in ipairs(type(d.profs) == "table" and d.profs or {}) do
    local key = (FLT.ProfKey and FLT.ProfKey(p[1])) or (FLT.SkillKey and FLT.SkillKey(p[1])) or p[1]
    if key then t[key] = { skill = p[2] } end
  end
  return t
end
-- the characters to plan for: the played one first, then the others of this server and faction with data, highest level first
function Who.Candidates()
  local out = {}
  local t = type(OneForAllDB) == "table" and OneForAllDB.chars
  if type(t) ~= "table" then return out end
  local myKey = FLT.CharKey and FLT.CharKey()
  local server = tostring(myKey or ""):match("^Player%-(%d+)%-")
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  local me
  for k, d in pairs(t) do
    if type(d) == "table" and d.class and d.lv then
      if FLT.IsMyChar and FLT.IsMyChar(k) then me = { key = k, d = d, mine = true }
      elseif tostring(k):match("^Player%-(%d+)%-") == server and (not fac or d.faction == fac) then
        out[#out + 1] = { key = k, d = d }
      end
    end
  end
  table.sort(out, function(a, b) if (a.d.lv or 0) ~= (b.d.lv or 0) then return (a.d.lv or 0) > (b.d.lv or 0) end return tostring(a.d.name) < tostring(b.d.name) end)
  if me then table.insert(out, 1, me) end
  return out
end
-- plan for a character (nil or the played one = back to him); the Gear Value forgets what it worked out for the other one
function Who.Set(key)
  if key and FLT.IsMyChar and FLT.IsMyChar(key) then key = nil end
  if key and not (type(OneForAllDB) == "table" and type(OneForAllDB.chars) == "table" and type(OneForAllDB.chars[key]) == "table") then key = nil end
  if key == Who.key then return end
  Who.key = key
  local GV = FLT.GearValue
  if GV and GV.Retarget then GV.Retarget() end
  if Who.onChange then FLT.SafeCall("Who", Who.onChange) end
  for _, fn in ipairs(Who.listeners) do FLT.SafeCall("Who", fn) end
end
Who.listeners = {}
function Who.OnChange(fn) Who.listeners[#Who.listeners + 1] = fn end
-- the wishlist of a character (nil = the one the planner plans for; that is the played one outside the planner). Kept with the
-- account's character data since beta5 so another character can change it; the old per-character list moves over once.
function C.Wishlist(key)
  key = key or Who.key
  local d
  if not key or (FLT.IsMyChar and FLT.IsMyChar(key)) then
    -- not before the game knows the character's GUID: an entry under the old name key would be dropped at login with the list in it
    if not tostring(FLT.CharKey and FLT.CharKey() or ""):find("^Player%-") then return nil end
    d = db()
    if d and type(OneForAllCharDB) == "table" and type(OneForAllCharDB.wishlist) == "table" then
      d.wish = d.wish or {}
      for k, v in pairs(OneForAllCharDB.wishlist) do d.wish[k] = v end
      OneForAllCharDB.wishlist = nil
    end
  else
    d = type(OneForAllDB) == "table" and type(OneForAllDB.chars) == "table" and OneForAllDB.chars[key]
  end
  if type(d) ~= "table" then return nil end
  d.wish = d.wish or {}
  return d.wish
end

