-- Essential: Guild (2026-12-21, user: "a new tab for the guild, which info can we get from guildmates? I'd like to know class,
-- talents, equipment, professions, patterns"). Own code. What the game and the addons give about guild members:
--   * the guild roster (everyone): name, level, class, rank, zone, online, last online, public note, officer note (if your rank
--     may read it);
--   * professions: the game's own guild list (FLT.GuildProfessionsOf, also members without an addon), as on the Professions page;
--   * recipes (patterns): from members whose OneForAll or Essential shares them with the guild (prefix OFAPR), or read from their
--     profession window (Essential/UI/ProfessionGuild.lua keeps both in OneForAllDB.guildRecipes[guild][member] = { t, [prof] = { [spell] = true } });
--   * gear and talents: the game sends them only when you inspect someone near you. The Inspect module keeps every inspect
--     (EssInspectDB.players); guild members near you (group, nameplates, target, mouseover) are inspected quietly (no
--     window), always, at most one every few seconds and each again after half an hour.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local G = {}
FLT.Ess.Guild = G
G.AGAIN = 30 * 60   -- inspect the same member again after
G.GAP = 4           -- seconds between two quiet inspects
G.RETRY = 60        -- seconds before asking for the same member again when no answer came

local DEFAULTS = { online = false, sort = "online" }
function G.Settings() return FLT.Ess.Sub("guild", DEFAULTS) end

local function now() return time and time() or 0 end
local function short(n)
  if not n then return nil end
  if Ambiguate then return Ambiguate(n, "short") end
  return (n:gsub("%-.*$", ""))
end
G.Short = short
function G.Name()
  if not (IsInGuild and IsInGuild()) then return nil end
  return GetGuildInfo and GetGuildInfo("player") or nil
end

-- the roster ----------------------------------------------------------------------------------------------------------------
-- { { name, short, rank, rankIndex, lv, class, zone, note, onote, online, status, guid, seen (seconds since last online) } }
function G.Roster()
  local out = {}
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return out end
  local n = GetNumGuildMembers() or 0
  for i = 1, n do
    local name, rank, rankIndex, lv, _, zone, note, onote, online, status, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
    if name then
      local seen
      if not online and GetGuildRosterLastOnline then
        local y, m, d, h = GetGuildRosterLastOnline(i)
        if y then seen = ((((y or 0) * 365 + (m or 0) * 30 + (d or 0)) * 24) + (h or 0)) * 3600 end
      end
      out[#out + 1] = { name = name, short = short(name), rank = rank, rankIndex = rankIndex or 99, lv = lv or 0, class = class,
        zone = zone, note = note ~= "" and note or nil, onote = onote ~= "" and onote or nil, online = online and true or false,
        status = status, guid = guid, seen = seen }
    end
  end
  return out
end
-- ask the server for a fresh roster (at most every 10 s; the core does the same for recipe sharing)
local asked = -100
function G.Request()
  local t = GetTime and GetTime() or 0
  if t - asked < 10 then return end
  asked = t
  if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
end

-- professions and recipes ------------------------------------------------------------------------------------------------------
local function shared()
  local g = G.Name()
  local all = type(OneForAllDB) == "table" and type(OneForAllDB.guildRecipes) == "table" and OneForAllDB.guildRecipes or nil
  return g and all and type(all[g]) == "table" and all[g] or nil
end
-- the shared entry of a member: { t, [prof] = { [spell] = true } } or nil
function G.Shared(m)
  local db = shared()
  if not db or not m then return nil end
  local want = (m.short or short(m.name) or ""):lower()
  local e = db[m.short] or db[m.name]
  if type(e) == "table" then return e end
  for who, d in pairs(db) do
    if type(d) == "table" and short(who):lower() == want then return d end
  end
end
local SECONDARY = { Cooking = true, ["First Aid"] = true, Fishing = true }
-- { { prof, n, skill, line }, ... }: the two main professions, then the others, by name; n = the recipes known (0: only the profession is), skill and line from the game's list
function G.Professions(m)
  local out = {}
  local game = m and FLT.GuildProfessionsOf and FLT.GuildProfessionsOf(m.short or m.name) or {}
  local e = G.Shared(m) or {}
  for prof, set in pairs(e) do
    if type(set) == "table" then
      local n, c = 0, game[prof]
      for _ in pairs(set) do n = n + 1 end
      if n > 0 then out[#out + 1] = { prof = prof, n = n, skill = c and c.skill, line = c and c.line } end
    end
  end
  for prof, c in pairs(game) do
    if type(e[prof]) ~= "table" or not next(e[prof]) then out[#out + 1] = { prof = prof, n = 0, skill = c.skill, line = c.line } end
  end
  table.sort(out, function(a, b)
    local x, z = SECONDARY[a.prof] or false, SECONDARY[b.prof] or false
    if x ~= z then return z end
    return a.prof < b.prof
  end)
  return out
end
local function byLevel(a, b)
  if (a.req or 0) ~= (b.req or 0) then return (a.req or 0) > (b.req or 0) end
  if a.n ~= b.n then return (a.n or "") < (b.n or "") end
  return a.s < b.s
end
-- the recipes of a profession the member knows, from the recipe data: { { s, i, n, q, cat, req }, ... }, the highest skill first
function G.Recipes(m, prof)
  local out = {}
  local e = G.Shared(m)
  local set = e and e[prof]
  local list = FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]
  if type(set) ~= "table" or type(list) ~= "table" then return out end
  for _, r in ipairs(list) do
    if set[r.s] then out[#out + 1] = r end
  end
  table.sort(out, byLevel)
  return out
end
function G.ProfessionIcon(prof)
  return FLT.PROFESSION_ICONS and FLT.PROFESSION_ICONS[prof] or "Interface\\Icons\\INV_Misc_Note_01"
end

-- gear and talents (the Inspect module) -----------------------------------------------------------------------------------------
function G.Inspected(m)
  local I = FLT.Ess.Inspect
  if not (I and I.Find and m) then return nil end
  return I.Find(m.guid, m.short or m.name)
end

-- one of your own characters in the guild: his saved data (Characters.lua) or nil; 2nd value: he is the one you play
function G.Own(m)
  local all = type(OneForAllDB) == "table" and OneForAllDB.chars
  local d = type(all) == "table" and m and m.guid and all[m.guid] or nil
  if type(d) ~= "table" then return nil end
  return d, (UnitGUID and UnitGUID("player") == m.guid) or false
end
local function classID(token)
  for id, c in pairs(FLT.TALENT_DATA or {}) do if c.token == token then return id end end
end
-- what is known of a member, as the Inspect module keeps it: your own character's last login (with his reputation: the game
-- sends nobody else's), else the last inspect; nil when neither
function G.Record(m)
  local d, mine = G.Own(m)
  if d and type(d.gear) == "table" and next(d.gear) then
    return { own = true, mine = mine, key = m.guid, name = m.short, lv = d.lv, class = m.class, classID = classID(m.class), race = d.race,
      raceFile = d.raceFile, sex = d.sex, items = d.gear, t = d.seen, rep = d.rep,
      talents = (d.build or d.pts) and { code = d.build, pts = d.pts or { 0, 0, 0 } } or nil }
  end
  local r = G.Inspected(m)
  if r and not r.raceFile and r.guid and GetPlayerInfoByGUID then -- (inspected before the race was kept)
    local ok, _, _, _, race = pcall(GetPlayerInfoByGUID, r.guid)
    if ok and type(race) == "string" and race ~= "" then r.raceFile = race end
  end
  return r
end

-- the recipes of a profession with the text in their name, the highest skill first: once per search, not per member
local named = {} -- { text =, [prof] = list }
local function recipesNamed(prof, text)
  if named.text ~= text then named = { text = text } end
  local list = named[prof]
  if not list then
    list = {}; named[prof] = list
    for _, r in ipairs(FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof] or {}) do
      if r.s and r.n and r.n:lower():find(text, 1, true) then list[#list + 1] = r end
    end
    table.sort(list, byLevel)
  end
  return list
end
-- search: name, class, rank, zone, notes, professions and recipe names; 2nd value: the first recipe that matched
function G.Matches(m, text)
  if not text or text == "" then return true end
  local hay = table.concat({ m.name or "", FLT.Ess.ClassName(m.class), m.class or "", m.rank or "", m.zone or "", m.note or "", m.onote or "" }, " "):lower()
  if hay:find(text, 1, true) then return true end
  for _, p in ipairs(G.Professions(m)) do
    if p.prof:lower():find(text, 1, true) or (L[p.prof] or ""):lower():find(text, 1, true) then return true end
  end
  local e = G.Shared(m)
  for _, p in ipairs(e and G.Professions(m) or {}) do
    local set = e[p.prof]
    for _, r in ipairs(type(set) == "table" and recipesNamed(p.prof, text) or {}) do if set[r.s] then return true, r end end
  end
  return false
end
-- the members shown: search, "online only" and the order ("online": online first, then level; "level"; "rank"; "name")
G.SORTS = { "online", "level", "rank", "name" }
function G.List(text, onlineOnly, sort)
  local out = {}
  for _, m in ipairs(G.Roster()) do
    if not onlineOnly or m.online then
      local ok, hit = G.Matches(m, text)
      if ok then m.hit = hit; out[#out + 1] = m end
    end
  end
  sort = sort or "online"
  table.sort(out, function(a, b)
    if sort == "online" and a.online ~= b.online then return a.online end
    if sort == "online" and not a.online and (a.seen or 0) ~= (b.seen or 0) then return (a.seen or 0) < (b.seen or 0) end
    if sort == "rank" and a.rankIndex ~= b.rankIndex then return a.rankIndex < b.rankIndex end
    if sort ~= "name" and a.lv ~= b.lv then return a.lv > b.lv end
    return (a.name or "") < (b.name or "")
  end)
  return out
end

-- inspecting guild members nearby -----------------------------------------------------------------------------------------------
local lastAsk, tried = -100, {} -- tried[guid] = when asked
-- (in combat, instances and battlegrounds the game hides who other players are: such a "secret" ID or name cannot be compared)
local function guidOf(unit) return UnitGUID and FLT.Str(UnitGUID(unit)) or nil end
local function nameOf(unit) return UnitName and FLT.Str((UnitName(unit))) or nil end
-- inspects the unit quietly when it is a guild member not inspected for G.AGAIN; true when asked
function G.Consider(unit)
  local I = FLT.Ess.Inspect
  if not (I and I.Quiet) then return false end
  if not (UnitExists and UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)) then return false end
  if UnitIsUnit and UnitIsUnit(unit, "player") then return false end
  if not (UnitIsInMyGuild and UnitIsInMyGuild(unit)) then return false end
  local guid = guidOf(unit)
  if not guid then return false end
  if InCombatLockdown and InCombatLockdown() then return false end
  local t = GetTime and GetTime() or 0
  if t - lastAsk < G.GAP then return false end
  local r = I.Find(guid, nameOf(unit))
  if r and r.t and now() - r.t < G.AGAIN then return false end
  if tried[guid] and t - tried[guid] < G.RETRY then return false end
  if not I.Quiet(unit) then return false end
  lastAsk = t
  tried[guid] = t
  return true
end
G._reset = function() lastAsk, tried = -100, {} end -- (tests)

-- everyone the game lets us look at: your group and the players whose nameplate shows
local UNITS_PARTY, UNITS_RAID, UNITS_PLATES = {}, {}, {}
for i = 1, 4 do UNITS_PARTY[i] = "party" .. i end
for i = 1, 40 do UNITS_RAID[i], UNITS_PLATES[i] = "raid" .. i, "nameplate" .. i end
-- the next one of them that is due; true when asked
function G.Sweep()
  if not (IsInGuild and IsInGuild()) or (InCombatLockdown and InCombatLockdown()) then return false end
  if (GetTime and GetTime() or 0) - lastAsk < G.GAP then return false end
  for _, list in ipairs({ (IsInRaid and IsInRaid()) and UNITS_RAID or UNITS_PARTY, UNITS_PLATES }) do
    for _, u in ipairs(list) do if G.Consider(u) then return true end end
  end
  return false
end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(G.GAP + 1, function() FLT.SafeCall("Guild", G.Sweep) end) end

-- a unit of the member near you (target, mouseover, group, nameplate), for his model
function G.UnitOf(m)
  local units = { "target", "mouseover", "focus" }
  for i = 1, 4 do units[#units + 1] = "party" .. i end
  for i = 1, 40 do units[#units + 1] = "raid" .. i end
  for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
  local want = (m.short or ""):lower()
  for _, u in ipairs(units) do
    if UnitExists and UnitExists(u) then
      local guid = guidOf(u)
      if guid and m.guid then
        if guid == m.guid then return u end
      else
        local n = nameOf(u)
        if n and n:lower() == want then return u end
      end
    end
  end
end

-- listeners: the tab redraws on a new roster, inspect or profession; fn(true): only recipes are new
G.listeners = {}
function G.OnChange(fn) G.listeners[#G.listeners + 1] = fn end
local function changed(recipes) for _, fn in ipairs(G.listeners) do FLT.SafeCall("Guild", fn, recipes == true) end end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "GUILD_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "GUILD_ROSTER_UPDATE" then changed()
  elseif event == "PLAYER_TARGET_CHANGED" then FLT.SafeCall("Guild", G.Consider, "target")
  else FLT.SafeCall("Guild", G.Consider, "mouseover") end
end)
if FLT.Ess.Inspect and FLT.Ess.Inspect.OnChange then FLT.Ess.Inspect.OnChange(changed) end
if FLT.OnGuildRecipes then FLT.OnGuildRecipes(changed) end
