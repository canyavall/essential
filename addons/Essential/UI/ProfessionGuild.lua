local _, FLT = ...
-- a readable text from the game or nil (FLT.Str in Core.lua; the same here for the mock tests, no extra local)
FLT.Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Recipe sharing in the guild for the "All recipes" browser (prefix OFAPR, unchanged since 5.6): guild members send the recipe
-- spell IDs they know (per profession); shown with a green check.
-- OneForAllDB.guildRecipes[guild][member] = { t, [prof] = {spellID=true} }
-- (The search among other users over a hidden channel, 6.1.0, was switched off with 6.1.4 and removed 2026-12-24.)

local PREFIX = "OFAPR"
local GUILD_GAP = 0.35        -- seconds between guild messages
local MAX_LEN = 240           -- payload size per message
-- channels of older versions, left at login; the game may keep them (blocked), so their notices stay out of the chat
local OLD_CHANNEL = "OFAShare" -- OFAShare, OFAShare2 ... OFAShare12

local function guildName()
  if not (IsInGuild and IsInGuild()) then return nil end
  return GetGuildInfo and GetGuildInfo("player")
end

local function shortName(n)
  if not n then return nil end
  if Ambiguate then return Ambiguate(n, "short") end
  return (n:gsub("%-.*$", ""))
end

local function now() return time and time() or 0 end
local function clock() return GetTime and GetTime() or 0 end

-- Identity of the current character. On Forever several characters can share
-- the first name ("Smoergi Deadheart", "Smoergi Ironfist"), and UnitName may
-- only return the first name. The full name is taken from the guild roster
-- (matched by GUID) or from the echo of our own hello, and cached per character.
local function firstName()
  local n = UnitName and UnitName("player")
  return n and shortName(n) or nil
end
local function myName()
  return FLT.FullName()
end
local function isMe(name)
  if not name then return false end
  local n = shortName(name):lower()
  local full = myName()
  if full then return n == full:lower() end
  -- full name not known yet: only an exact match with UnitName counts
  local f = firstName()
  return f ~= nil and n == f:lower()
end

local function guildDB(create)
  local g = guildName()
  if not g or type(OneForAllDB) ~= "table" then return nil end
  OneForAllDB.guildRecipes = OneForAllDB.guildRecipes or {}
  local t = OneForAllDB.guildRecipes[g]
  if not t and create then t = {}; OneForAllDB.guildRecipes[g] = t end
  return t
end

-- base36 encoding keeps the messages short
local DIG = "0123456789abcdefghijklmnopqrstuvwxyz"
local function enc(n)
  local s = ""
  repeat local d = n % 36; s = DIG:sub(d + 1, d + 1) .. s; n = math.floor(n / 36) until n == 0
  return s
end
local function dec(s) return tonumber(s, 36) end

-- recipe spell IDs per profession (lazy, to check incoming IDs)
local spellSets = {}
local function validRecipe(prof, spell)
  local list = prof and spell and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]
  if not list then return false end
  local set = spellSets[prof]
  if not set then
    set = {}
    for _, r in ipairs(list) do if r.s then set[r.s] = true end end
    spellSets[prof] = set
  end
  return set[spell] or false
end

-- ---------------------------------------------------------------------------
-- Guild roster (online state, members who left)
-- ---------------------------------------------------------------------------
local roster, rosterCount = {}, 0
local bySquashed, byFirst = {}, {} -- for findMember: ["annsmith"] = entry; ["ann"] = entry, false when two have this first name
local knowers = {} -- [prof][spell] = FLT.GetGuildRecipeKnowers' list or false, until something changes (refreshSoon, readRoster)
-- "Ann Smith" -> "annsmith": some functions of the game give the name without the space
local function squash(n) return (shortName(n):lower():gsub("%s+", "")) end
local selfIdentified -- forward: called once the own full name is known
local function readRoster()
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
  local n = GetNumGuildMembers() or 0
  if n == 0 then return end
  wipe(roster); wipe(bySquashed); wipe(byFirst); wipe(knowers); rosterCount = 0
  for i = 1, n do
    local name, _, _, level, _, zone, _, _, online, _, classFile, _, _, _, _, _, guid = GetGuildRosterInfo(i)
    if name then
      local short = shortName(name)
      -- find the own full name: by GUID, else online + same first name, level and class
      local mine = guid and UnitGUID and guid == UnitGUID("player")
      if not mine and not guid and online then
        local f = firstName()
        local myClass = UnitClass and select(2, UnitClass("player")) -- not "a, b = f and f()": that keeps one value
        mine = f and (short == f or short:sub(1, #f + 1) == f .. " ") and level == (UnitLevel and UnitLevel("player")) and classFile == myClass
      end
      if mine and type(OneForAllCharDB) == "table" and FLT.FullName() ~= short then
        FLT.FullName(short)
        selfIdentified()
      end
      local e = {online = online and true or false, zone = zone, level = level, class = classFile, name = short, guid = guid}
      local first = short:lower():match("^(%S+)%s")
      roster[short:lower()], bySquashed[squash(short)] = e, e
      if first then
        if byFirst[first] == nil then byFirst[first] = e else byFirst[first] = false end
      end
      rosterCount = rosterCount + 1
    end
  end
  -- drop the old first-name-only entry of this character (older versions)
  local f, db = firstName(), guildDB(false)
  if f and db and db[f] and rosterCount > 0 and not roster[f:lower()] then db[f] = nil end
end

local function rosterInfo(name)
  if not name then return nil end
  return roster[shortName(name):lower()]
end

local function sortKnowers(out)
  table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] end return a[1] < b[1] end)
  return out
end

local lastRosterRequest = -100
function FLT.RequestGuildRoster()
  if not guildName() then return end
  local t = clock()
  if t - lastRosterRequest < 10 then return end
  lastRosterRequest = t
  if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
end

-- Guild members that know a recipe (without the player): list of {name, online, zone}.
-- true when a guild member (in the roster) knows it; no tables made (the recipe filter asks for every recipe, 6.2.0)
function FLT.GuildKnowsRecipe(prof, spell)
  local db = guildDB(false)
  if not db then return false end
  for member, data in pairs(db) do
    if type(data) == "table" and data[prof] and data[prof][spell] and not isMe(member)
      and (rosterCount == 0 or rosterInfo(member) ~= nil) then return true end
  end
  return false
end
function FLT.GetGuildRecipeKnowers(prof, spell)
  local db = guildDB(false)
  if not db then return nil end
  local kept = knowers[prof]
  if not kept then kept = {}; knowers[prof] = kept end
  local out = kept[spell]
  if out ~= nil then return out or nil end
  for member, data in pairs(db) do
    if not isMe(member) and type(data) == "table" and data[prof] and data[prof][spell] then
      if rosterCount == 0 or rosterInfo(member) ~= nil then
        out = out or {}
        local r = rosterInfo(member)
        out[#out + 1] = {member, r and r.online or false, r and r.online and r.zone or nil, nil, level = r and r.level, class = r and r.class}
      end
    end
  end
  if out then sortKnowers(out) end
  kept[spell] = out or false
  return out
end

-- ---------------------------------------------------------------------------
-- The game's own list of the guild's professions (user 2026-12-26: "I can not see what they have in the professions tab"): who has
-- which profession and at what skill, also of members without this addon. It has no recipes; those come from asking the game who
-- knows a recipe (FLT.ScanGuildRecipes) and with the profession window of the member, which the game opens on a click
-- (FLT.OpenGuildCrafter). Both are kept like a shared list.
-- ---------------------------------------------------------------------------
local crafters = {}     -- [prof] = { n = members with it, line = skill line, { name, skill, online, zone, class }, ... }
local byMember          -- [name, lower case] = { [prof] = { skill =, line = } }, made of crafters when first asked for
local unfolded = {}     -- [skill line] = true: unfolded once this session (folded again in the game's guild window: left alone)
local readingCrafters = false
local refreshSoon -- (below)

-- the roster entry for a name of the game's lists. loose: a first name alone will do when only one member has it
local function findMember(name, loose)
  name = FLT.Str(name)
  if not name or name == "" then return nil end
  return rosterInfo(name) or bySquashed[squash(name)] or loose and byFirst[shortName(name):lower()] or nil
end

-- a window of the game that shows these lists itself: nothing is asked or switched while it is open
local function gameWindowOpen()
  for _, n in ipairs({ "ProfessionsFrame", "TradeSkillFrame", "CraftFrame", "CommunitiesFrame", "GuildFrame" }) do
    local w = _G[n]
    if type(w) == "table" and w.IsShown and w:IsShown() then return true end
  end
  return false
end
-- The game leaves offline members out of its lists while "show offline members" is off in its guild window: switched on for two
-- seconds to read them, then back. At most every ten minutes.
local lastShowAll = -1000
local function showOffline()
  if not (GetGuildRosterShowOffline and SetGuildRosterShowOffline and C_Timer and C_Timer.After) then return end
  if clock() - lastShowAll < 600 or GetGuildRosterShowOffline() or gameWindowOpen() then return end
  lastShowAll = clock()
  SetGuildRosterShowOffline(true)
  if QueryGuildRecipes then pcall(QueryGuildRecipes) end
  C_Timer.After(2, function() SetGuildRosterShowOffline(false) end)
end

local function readCrafters()
  if readingCrafters or not (GetNumGuildTradeSkill and GetGuildTradeSkillInfo) or not guildName() then return end
  -- the members of a folded profession are not listed
  if ExpandGuildTradeSkillHeader then
    local folded = {}
    for i = 1, GetNumGuildTradeSkill() or 0 do
      local line, isFolded, _, header = GetGuildTradeSkillInfo(i)
      if header and line and isFolded and not unfolded[line] then folded[#folded + 1] = line end
    end
    readingCrafters = true -- (unfolding can send the event again at once)
    for _, line in ipairs(folded) do unfolded[line] = true; pcall(ExpandGuildTradeSkillHeader, line) end
    readingCrafters = false
  end
  local prof, list, isFolded
  local seen, before, hidden = {}, {}, false
  for i = 1, GetNumGuildTradeSkill() or 0 do
    local line, folded, _, header, _, _, total, name, fullName, _, online, zone, skill, class = GetGuildTradeSkillInfo(i)
    if header then
      prof = FLT.ProfFromName and FLT.ProfFromName(header, line)
      isFolded = folded
      if prof then
        seen[prof] = true
        -- folded: keep the members read before
        before[prof] = not isFolded and crafters[prof] or nil
        list = isFolded and crafters[prof] or {}
        list.n, list.line = total or 0, line
        crafters[prof] = list
      end
    elseif prof and not isFolded then
      local e = findMember(fullName) or findMember(name, true)
      local who = e and e.name or shortName(FLT.Str(name))
      if who and who ~= "" then
        list[#list + 1] = { name = who, skill = skill, online = online and true or false, zone = FLT.Str(zone), class = class }
      end
    end
  end
  -- offline members read before that the game leaves out now
  for p, old in pairs(before) do
    local cur, named = crafters[p], {}
    for _, c in ipairs(cur) do named[c.name:lower()] = true end
    for _, c in ipairs(old) do
      if #cur >= cur.n then break end
      if not named[c.name:lower()] and rosterInfo(c.name) then c.online, c.zone = false, nil; cur[#cur + 1] = c end
    end
    if #cur < cur.n then hidden = true end
  end
  if hidden then showOffline() end
  for p in pairs(crafters) do if not seen[p] then crafters[p] = nil end end
  byMember = nil
  refreshSoon()
end

-- the professions the game's list gives a member: { [prof] = { skill =, line = } } or nil (the Guild tab)
function FLT.GuildProfessionsOf(name)
  if not name then return nil end
  if not byMember then
    byMember = {}
    for prof, list in pairs(crafters) do
      for _, c in ipairs(list) do
        local key = shortName(c.name):lower()
        byMember[key] = byMember[key] or {}
        byMember[key][prof] = { skill = c.skill, line = list.line }
      end
    end
  end
  return byMember[shortName(name):lower()]
end

local lastCraftersAsked = -100
function FLT.RequestGuildCrafters()
  if not (QueryGuildRecipes and guildName()) then return end
  local t = clock()
  if t - lastCraftersAsked < 60 then return end
  lastCraftersAsked = t
  pcall(QueryGuildRecipes) -- the answer: GUILD_TRADESKILL_UPDATE
end

-- Who in the guild has the profession (without the player), online ones first, then by skill:
-- { { name=, skill=, online=, zone=, class=, recipes= how many of their recipes are known here or nil, guid=, line= }, ... },
-- second value: how many more have it that the game does not name (offline ones, hidden in its guild window)
function FLT.GetGuildCrafters(prof)
  local out, have = {}, {}
  local list, db = crafters[prof], guildDB(false) or {}
  local function add(name, c)
    local e, d, n = rosterInfo(name), db[name], nil
    if type(d) == "table" and type(d[prof]) == "table" then
      n = 0
      for _ in pairs(d[prof]) do n = n + 1 end
      if n == 0 then n = nil end
    end
    if not (c or n) then return end
    have[name:lower()] = true
    if isMe(name) then return end
    local online = e and e.online or (not e and c and c.online) or false
    out[#out + 1] = { name = name, skill = c and c.skill, online = online, zone = online and (e and e.zone or c and c.zone) or nil,
      class = e and e.class or c and c.class, recipes = n, guid = e and e.guid, line = list and list.line }
  end
  for _, c in ipairs(list or {}) do if not have[c.name:lower()] then add(c.name, c) end end
  local named = 0
  for _ in pairs(have) do named = named + 1 end
  -- those who share with the addon
  local shared = 0
  for name in pairs(db) do
    if not have[name:lower()] and (rosterCount == 0 or rosterInfo(name)) then
      add(name)
      if have[name:lower()] then shared = shared + 1 end
    end
  end
  table.sort(out, function(a, b)
    if a.online ~= b.online then return a.online end
    if (a.skill or 0) ~= (b.skill or 0) then return (a.skill or 0) > (b.skill or 0) end
    return a.name < b.name
  end)
  return out, math.max(0, (list and list.n or 0) - named - shared)
end

-- Who knows which recipe (user 2026-12-26: "in the list of recipes I should see the green flag if someone in the guild has it"): while
-- a profession's page is open the game is asked recipe by recipe, one at a time; it answers with GUILD_RECIPE_KNOWN_BY_MEMBERS, also
-- for members without the addon. Everything again after half a day; the picked recipe comes first. No answer to the first ones: the
-- game does not do it for this profession, not asked again this session. OneForAllDB.guildRecipeScan[guild][prof] = { t = when finished, asked =, answers = }
local SCAN_AGAIN, SCAN_GAP, SCAN_GIVE_UP = 12 * 3600, 0.35, 8
local scan = { asked = {}, answers = 0, misses = 0, silent = {} } -- silent[prof]: no answers this session; asked[prof][spell]; waiting = { prof, spell }, first = the picked recipe
local function scanLog(prof, create)
  local g = guildName()
  if not g or type(OneForAllDB) ~= "table" then return nil end
  local all = OneForAllDB.guildRecipeScan
  if not all then if not create then return nil end all = {}; OneForAllDB.guildRecipeScan = all end
  if not all[g] then if not create then return nil end all[g] = {} end
  if not all[g][prof] and create then all[g][prof] = { asked = 0, answers = 0 } end
  return all[g][prof]
end
-- the recipes to ask for, the easy ones first; none above the best skill in the guild, when the game names everybody (2026-12-28: with
-- one beginner listed only 5 recipes were asked for, and the profession counted as finished)
local function scanList(prof)
  local best, out = 0, {}
  local list = crafters[prof] or {}
  if #list >= (list.n or 0) then for _, c in ipairs(list) do best = math.max(best, c.skill or 0) end end
  for _, r in ipairs(FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof] or {}) do
    if r.s and (best == 0 or (r.req or 0) <= best) then out[#out + 1] = r end
  end
  table.sort(out, function(a, b) if (a.req or 0) ~= (b.req or 0) then return (a.req or 0) < (b.req or 0) end return a.s < b.s end)
  return out
end
-- the last reason nothing was asked, kept for the log: OneForAllDB.guildRecipeCheck = { t, why }
local function scanNote(why)
  if type(OneForAllDB) == "table" then OneForAllDB.guildRecipeCheck = { t = now(), why = why } end
end
local scanStep
local function scanLater(sec)
  scan.turn = (scan.turn or 0) + 1
  local turn = scan.turn
  C_Timer.After(sec, function() if turn == scan.turn then scanStep() end end)
end
scanStep = function()
  local w = scan.waiting
  if w then -- no answer in time (perhaps nobody knows it)
    scan.waiting, scan.misses = nil, scan.misses + 1
    if scan.answers == 0 and scan.misses >= SCAN_GIVE_UP then scan.silent[w.prof] = true; scanLog(w.prof, true).off = now() end
  end
  local prof = scan.prof
  if scan.off or scan.silent[prof] or not prof or not crafters[prof] or not guildName() or not (scan.alive and scan.alive()) then scan.prof = nil; refreshSoon(true); return end
  if gameWindowOpen() or (InCombatLockdown and InCombatLockdown()) then scanNote("waiting: a window of the game is open, or combat"); scanLater(3); return end
  local asked, spell = scan.asked[prof], nil
  if scan.first and not asked[scan.first] then spell = scan.first
  elseif scan.all then
    while scan.list[scan.i] and asked[scan.list[scan.i].s] do scan.i = scan.i + 1 end
    spell = scan.list[scan.i] and scan.list[scan.i].s
    if not spell then
      scan.all = false
      if scan.answers > 0 then scanLog(prof, true).t = now() end
    end
  end
  if not spell then scan.prof = nil; refreshSoon(true); return end
  asked[spell] = true
  local log = scanLog(prof, true)
  log.asked = (log.asked or 0) + 1
  scan.waiting = { prof = prof, spell = spell }
  local ok, err = pcall(C_GuildInfo.QueryGuildMembersForRecipe, crafters[prof].line, spell)
  if not ok then scan.off = true; scanNote("error: " .. tostring(err)) end
  scanLater(scan.answers > 0 and 1.5 or 3)
end
-- first: the picked recipe; alive(): the page is still open. true while this profession is being asked for
function FLT.ScanGuildRecipes(prof, first, alive)
  local list = crafters[prof]
  if scan.off or scan.silent[prof] then return end
  if not (C_GuildInfo and C_GuildInfo.QueryGuildMembersForRecipe and GetGuildRecipeInfoPostQuery and GetGuildRecipeMember and C_Timer and C_Timer.After) then
    scanNote("missing in the game:" .. (C_GuildInfo and C_GuildInfo.QueryGuildMembersForRecipe and "" or " QueryGuildMembersForRecipe")
      .. (GetGuildRecipeInfoPostQuery and "" or " GetGuildRecipeInfoPostQuery") .. (GetGuildRecipeMember and "" or " GetGuildRecipeMember"))
    return
  end
  if not (list and list.line and (list.n or 0) > 0) then
    scanNote(prof .. ": not in the game's list, line " .. tostring(list and list.line) .. ", members " .. tostring(list and list.n))
    return
  end
  scan.first, scan.alive = first, alive
  local asked = scan.asked[prof]
  if not asked then asked = {}; scan.asked[prof] = asked end
  if scan.prof == prof then return true end
  local log = scanLog(prof)
  local all = not (log and log.t and now() - log.t < SCAN_AGAIN)
  if all then
    scan.list, scan.i = scanList(prof), 1
    all = false
    for _, r in ipairs(scan.list) do if not asked[r.s] then all = true; break end end
  end
  if not all and (not first or asked[first]) then return end
  scan.prof, scan.all, scan.waiting, scan.answers, scan.misses = prof, all, nil, 0, 0
  scanLater(0.3)
  return true
end
-- { done, total } while the recipes of the profession are being asked for; "off" when the game does not answer
function FLT.GuildScanState(prof)
  if scan.off or scan.silent[prof] then return "off" end
  if scan.prof == prof and scan.all then return { scan.i - 1, #scan.list } end
end
-- the answer. The game's functions for it may only be called now (they can crash the client at any other time)
local function onKnownBy()
  local line, id, n = GetGuildRecipeInfoPostQuery()
  local w = scan.waiting
  local prof = w and w.prof or FLT.ProfFromName and FLT.ProfFromName(nil, line)
  local spell = prof and (validRecipe(prof, id) and id or w and w.spell)
  local db = spell and guildDB(true)
  if not db then return end
  local lost = 0
  for i = 1, n or 0 do
    local name, full = GetGuildRecipeMember(i)
    local e = findMember(full) or findMember(name, true)
    if e and not isMe(e.name) then
      local rec = db[e.name] or { t = now() }
      db[e.name] = rec
      rec[prof] = rec[prof] or {}
      rec[prof][spell] = true
    elseif not e then lost = lost + 1 end
  end
  if w and (id == w.spell or not validRecipe(prof, id)) then
    scan.waiting, scan.misses, scan.answers = nil, 0, scan.answers + 1
    local log = scanLog(prof, true)
    log.answers = (log.answers or 0) + 1
    if lost > 0 then log.lost = (log.lost or 0) + lost end -- (names not found in the roster)
    scanLater(SCAN_GAP)
  end
  if knowers[prof] then knowers[prof][spell] = nil end
  refreshSoon(true)
end

-- Opens the profession window of a member (the game asks the server; TRADE_SKILL_SHOW follows). Only on a click.
local asked -- { guid, line, t }: the window asked for last, here or in the game's guild window
function FLT.OpenGuildCrafter(c)
  local fn = C_GuildInfo and C_GuildInfo.QueryGuildMemberRecipes
  if not (fn and c and c.guid and c.line) then return false end
  return (pcall(fn, c.guid, c.line))
end
if hooksecurefunc and C_GuildInfo and C_GuildInfo.QueryGuildMemberRecipes then
  hooksecurefunc(C_GuildInfo, "QueryGuildMemberRecipes", function(guid, line)
    if FLT.IsSecret and FLT.IsSecret(guid, line) then asked = nil return end
    asked = { guid = guid, line = line, t = clock() }
  end)
end

-- whose window is open: the name the game gives with a profession link, else the member asked for a moment ago
local function windowOwner(prof)
  for _, fn in ipairs({ C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillLinked or false, IsTradeSkillLinked or false }) do
    if fn then
      local ok, linked, name = pcall(fn)
      name = ok and linked and FLT.Str(name)
      if name and name ~= "" then return findMember(name) end
    end
  end
  if not asked or clock() - asked.t > 15 or not (FLT.ProfFromName and FLT.ProfFromName(nil, asked.line) == prof) then return nil end
  for _, e in pairs(roster) do if e.guid and e.guid == asked.guid then return e end end
end

-- All recipes of the members (user 2026-12-28: "in the guild I cant see still the recipes by profession of each member", "must be a
-- button? cant it be automated?"): the game sends them only with the member's own profession window. While the Guild tab is open these
-- windows are asked for one after the other, first the picked member's, then those of the others online; each is read
-- (FLT.OnOtherRecipes), kept and closed again. The game does not get to show them: the frame that opens the window does not hear of
-- it (quiet). Not in combat, not while a profession or guild window of the game is open.
local LOAD_WAIT, LOAD_MORE, LOAD_GAP = 7, 0.8, 1.5 -- seconds for the answer; after the first recipes, for the rest; between members
local LOAD_AGAIN, LOAD_GIVE_UP = 24 * 3600, 3 -- a list is read again after a day; so many members without an answer: it stops
local loading -- { name, guid, list = { { prof =, line = }, ... }, i, turn, auto }
local loadFailed = {} -- [name][prof] = true: no answer the last time
local auto = { misses = 0 } -- alive(): the tab is open; first: the picked member; off: given up for this session; waiting: a timer runs
local silenced = {}
local function loud()
  for i = #silenced, 1, -1 do pcall(silenced[i].RegisterEvent, silenced[i], "TRADE_SKILL_SHOW"); silenced[i] = nil end
end
local function quiet()
  for _, f in ipairs({ UIParent or false, ProfessionsFrame or false, TradeSkillFrame or false }) do
    if type(f) == "table" and f.IsEventRegistered and f.UnregisterEvent then
      local ok, on = pcall(f.IsEventRegistered, f, "TRADE_SKILL_SHOW")
      if ok and on and pcall(f.UnregisterEvent, f, "TRADE_SKILL_SHOW") then silenced[#silenced + 1] = f end
    end
  end
end
local function closeWindow()
  local fn = C_TradeSkillUI and C_TradeSkillUI.CloseTradeSkill or CloseTradeSkill
  if fn then pcall(fn) end
end
local autoNext
local function autoLater(sec)
  if auto.waiting or auto.off then return end
  auto.waiting = true
  C_Timer.After(sec, function() auto.waiting = nil; FLT.SafeCall("Guild recipes", autoNext) end)
end
local function loadNext()
  local w = loading
  loud()
  w.i, w.turn = w.i + 1, w.turn + 1
  local p, turn = w.list[w.i], w.turn
  if not p or (InCombatLockdown and InCombatLockdown()) then
    loading = nil
    if w.auto then
      auto.misses = w.got and 0 or auto.misses + 1
      if auto.misses >= LOAD_GIVE_UP then auto.off = true end
    end
    autoLater(LOAD_GAP)
    refreshSoon()
    return
  end
  local function failed()
    loadFailed[w.name] = loadFailed[w.name] or {}
    loadFailed[w.name][p.prof] = true
  end
  quiet()
  if not FLT.OpenGuildCrafter({ guid = w.guid, line = p.line }) then failed(); return loadNext() end
  C_Timer.After(LOAD_WAIT, function()
    if loading ~= w or w.turn ~= turn then return end
    failed()
    if not gameWindowOpen() then closeWindow() end -- (one that is open is your own)
    loadNext()
  end)
  refreshSoon(true)
end
-- the window of the member was read (again): the next one a moment after the last news
local function loadGot(e, prof)
  local w = loading
  local p = w and w.list[w.i]
  if not p or p.prof ~= prof or e.guid ~= w.guid then return end
  w.got = true
  if gameWindowOpen() then auto.off = true end -- (the game showed it all the same: not by itself any more)
  w.turn = w.turn + 1
  local turn = w.turn
  C_Timer.After(LOAD_MORE, function()
    if loading ~= w or w.turn ~= turn then return end
    closeWindow()
    w.turn = w.turn + 1
    C_Timer.After(0.4, function() if loading == w then loadNext() end end)
  end)
end
local function canLoad() return C_GuildInfo and C_GuildInfo.QueryGuildMemberRecipes and C_Timer and C_Timer.After and true or false end
-- list = { { prof =, line = }, ... }; true when it began
function FLT.LoadMemberRecipes(name, guid, list, byItself)
  if loading or not (guid and list and list[1]) or (InCombatLockdown and InCombatLockdown()) or not canLoad() then return false end
  loadFailed[name] = nil
  loading = { name = name, guid = guid, list = list, i = 0, turn = 0, auto = byItself }
  loadNext()
  return true
end
-- which of how many is being read, and whose; nil: none
function FLT.MemberRecipesLoading() if loading then return loading.i, #loading.list, loading.name end end
function FLT.MemberRecipesFailed(name, prof) return loadFailed[name] and loadFailed[name][prof] or false end

-- the professions of an online member that are not known in full, or too old; rec["got:" .. prof] = when the whole list came
local function missing(e, profs)
  local rec, out = (guildDB(false) or {})[e.name] or {}, {}
  for prof, line in pairs(profs) do
    if now() - (rec["got:" .. prof] or 0) > LOAD_AGAIN and not FLT.MemberRecipesFailed(e.name, prof) then out[#out + 1] = { prof = prof, line = line } end
  end
  table.sort(out, function(a, b) return a.prof < b.prof end)
  return out
end
autoNext = function()
  if auto.off or loading or not (auto.alive and auto.alive()) then return end
  if gameWindowOpen() or (InCombatLockdown and InCombatLockdown()) then autoLater(3); return end
  local who = {} -- [roster entry] = { [prof] = line }
  for prof, list in pairs(crafters) do
    if list.line and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof] then
      for _, c in ipairs(list) do
        local e = rosterInfo(c.name)
        if e and e.online and e.guid and not isMe(e.name) then who[e] = who[e] or {}; who[e][prof] = list.line end
      end
    end
  end
  local best, todo
  local first = auto.first and rosterInfo(auto.first)
  for e, profs in pairs(who) do
    if not best or e == first or (best ~= first and e.name < best.name) then
      local l = missing(e, profs)
      if l[1] then best, todo = e, l end
    end
  end
  if best then FLT.LoadMemberRecipes(best.name, best.guid, todo, true) end
end
-- the Guild tab, whenever it draws: alive() = it is still open, first = the picked member
function FLT.AutoGuildRecipes(first, alive)
  auto.first, auto.alive = first, alive
  if not loading and canLoad() then autoLater(0.5) end
end

-- ProfessionRecipes.lua read the window of someone else: kept when it is a guild member. full: the whole list, not only what the
-- filters of the window show
function FLT.OnOtherRecipes(prof, spells, full)
  local e = windowOwner(prof)
  local db = e and not isMe(e.name) and guildDB(true)
  if not db then return false end
  local set, n = {}, 0
  for _, s in ipairs(spells) do if validRecipe(prof, s) and not set[s] then set[s] = true; n = n + 1 end end
  if n == 0 then return false end
  local rec = db[e.name] or {}
  db[e.name] = rec
  if not full then for s in pairs(rec[prof] or {}) do set[s] = true end end
  rec.t, rec[prof] = now(), set
  if full then rec["got:" .. prof] = now() end
  if loadFailed[e.name] then loadFailed[e.name][prof] = nil end
  loadGot(e, prof)
  refreshSoon()
  return true
end

-- fn(some) runs when the guild's professions or recipes changed (at most once a second); some: only recipes the game was asked for
local recipeListeners = {}
function FLT.OnGuildRecipes(fn) recipeListeners[#recipeListeners + 1] = fn end
local function refreshBrowser(some)
  for _, fn in ipairs(recipeListeners) do FLT.SafeCall("Guild recipes", fn, some) end
  if FLT.RefreshRecipeBrowser then FLT.RefreshRecipeBrowser() end
end

-- Hide join/leave notices of the old channels.
if ChatFrame_AddMessageEventFilter then
  local function ours(s)
    s = FLT.Str(s) -- (channel names can come as secret values)
    return s ~= nil and s:lower():find(OLD_CHANNEL:lower(), 1, true) ~= nil
  end
  local function filter(_, _, _, _, _, chanString, _, _, _, _, chanName)
    return ours(chanName) or ours(chanString)
  end
  ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", filter)
  ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE_USER", filter)
  ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", filter)
end
local function leaveOldChannels()
  if not (GetChannelName and LeaveChannelByName) then return end
  for i = 1, 12 do
    local name = OLD_CHANNEL .. (i > 1 and i or "")
    if (GetChannelName(name) or 0) > 0 then pcall(LeaveChannelByName, name) end
  end
end

-- ---------------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------------
-- messages waiting: { msg, tries }, read with a head index
local queue, head, tail, sending = {}, 1, 0, false

-- true when the game took the message; nil/true/0 = sent, false or another code = throttled or refused
local function accepted(ok, res)
  if not ok then return false end
  return res == nil or res == true or res == 0
end

local function pump()
  if head > tail then head, tail = 1, 0; sending = false; return end
  local item = queue[head]; queue[head] = nil; head = head + 1
  local gap = GUILD_GAP
  local api = C_ChatInfo and C_ChatInfo.SendAddonMessage
  if api and guildName() then
    local ok, res = pcall(api, PREFIX, item[1], "GUILD")
    if ok and not accepted(ok, res) and (item[2] or 0) < 3 then
      -- throttled: try the same message again a little later (3 tries)
      item[2] = (item[2] or 0) + 1
      head = head - 1; queue[head] = item
      gap = gap * 4
    end
  end
  if C_Timer and C_Timer.After then C_Timer.After(gap, pump) else pump() end
end

local function send(msg)
  tail = tail + 1; queue[tail] = { msg }
  if not sending then sending = true; pump() end
end

-- Store own known recipes in the guild table (for alts) and return them.
local function ownRecipes()
  local out = {}
  if type(OneForAllCharDB) ~= "table" or type(OneForAllCharDB.professions) ~= "table" then return out end
  for prof, p in pairs(OneForAllCharDB.professions) do
    if FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof] and type(p.known) == "table" and next(p.known) then
      out[prof] = p.known
    end
  end
  local db = guildDB(true)
  local me = myName()
  if db and me then
    -- older versions stored own recipes under the first name only
    local f = firstName()
    if f and f ~= me and db[f] and db[f].own then db[f] = nil end
    local rec = {t = now(), own = true}
    for prof, known in pairs(out) do local c = {}; for s in pairs(known) do c[s] = true end; rec[prof] = c end
    db[me] = rec
  end
  return out
end

-- the own known recipes as one string (sorted spell IDs per profession), so every change is noticed
-- (the plain number missed a swap of recipes; GPT review 03.11.). Only built after a profession scan.
local function countKnown()
  local parts = {}
  if type(OneForAllCharDB) == "table" and type(OneForAllCharDB.professions) == "table" then
    for prof, p in pairs(OneForAllCharDB.professions) do
      if type(p.known) == "table" then
        local ids = {}
        for sp in pairs(p.known) do ids[#ids + 1] = tonumber(sp) or 0 end
        table.sort(ids)
        parts[#parts + 1] = prof .. ":" .. table.concat(ids, ",")
      end
    end
  end
  table.sort(parts)
  return table.concat(parts, ";")
end

local lastGuildSent = 0
local guildPending = false
local lastSentCount -- fingerprint of the recipes sent last (countKnown)
local guildTid = 0

-- own recipe lists to the guild
local function broadcastGuild()
  guildPending = false
  if not guildName() then return end
  local own = ownRecipes()
  -- which professions we have (5.6.3): receivers drop the ones that are not in the list
  local profs = {}
  for prof in pairs(own) do profs[#profs + 1] = prof end
  table.sort(profs)
  send("P\t" .. table.concat(profs, ","))
  for _, prof in ipairs(profs) do
    local ids = {}
    for s in pairs(own[prof]) do ids[#ids + 1] = enc(s) end
    table.sort(ids)
    local chunks, chunk = {}, ""
    for _, id in ipairs(ids) do
      if #chunk + #id + 1 > MAX_LEN - #prof - 3 - 12 then chunks[#chunks + 1] = chunk; chunk = "" end -- 12: "#i.tid,"
      chunk = (chunk == "" and id) or (chunk .. "," .. id)
    end
    if chunk ~= "" then chunks[#chunks + 1] = chunk end
    -- 6.1.0: "#n.tid" = number of data packets and transfer ID, each D starts with "#i.tid" (packet number);
    -- receivers keep the old list until all packets arrived. 6.0 ignores both (no valid base36 recipe ID).
    guildTid = guildTid + 1
    local tid = enc(guildTid) .. enc(math.random(0, 1295))
    send("B\t" .. prof .. "\t#" .. #chunks .. "." .. tid)
    for i, c in ipairs(chunks) do send("D\t" .. prof .. "\t#" .. i .. "." .. tid .. "," .. c) end
  end
  lastGuildSent = clock()
  lastSentCount = countKnown()
end

local function scheduleGuild(delay)
  if guildPending then return end
  guildPending = true
  if C_Timer and C_Timer.After then C_Timer.After(delay, broadcastGuild) else broadcastGuild() end
end

-- Called after the profession window was scanned.
function FLT.OnProfessionScan()
  local total = countKnown()
  if total ~= lastSentCount then
    if not lastSentCount then ownRecipes(); lastSentCount = total
    else scheduleGuild(5) end
  end
end

-- ---------------------------------------------------------------------------
-- Receiving
-- ---------------------------------------------------------------------------
-- some: only recipes the game was asked for changed (those are taken out of knowers one by one)
local refreshPending, pendingSome = false, true
refreshSoon = function(some)
  if not some then wipe(knowers); pendingSome = false end
  if refreshPending then return end
  refreshPending = true
  local function go()
    local s = pendingSome
    refreshPending, pendingSome = false, true
    refreshBrowser(s)
  end
  if C_Timer and C_Timer.After then C_Timer.After(1, go) else go() end
end

selfIdentified = function()
  ownRecipes()
  refreshSoon()
end

-- Own messages come back to us. They carry this session's token, which tells
-- us the full name of the current character (also without a guild).
local SESSION = string.format("%x%x", math.random(0, 0xFFFFFF), math.floor(clock() * 1000) % 0xFFFFFF)
local function learnOwnName(name)
  if type(OneForAllCharDB) ~= "table" or not name then return end
  if FLT.FullName() ~= name then
    FLT.FullName(name)
    selfIdentified()
  else
    refreshSoon()
  end
end

-- guild (prefix OFAPR): hello and recipe lists
local guildBuf = {} -- ["name\tprofession"] = list being received
local function onGuildMessage(msg, who)
  local kind, prof, data = msg:match("^(%a)\t?([^\t]*)\t?(.*)$")
  if kind == "H" and prof == SESSION then learnOwnName(who); return end
  if isMe(who) then return end
  if kind == "H" then
    if clock() - lastGuildSent > 20 then scheduleGuild(3 + math.random() * 7) end
    return
  end
  local db = guildDB(true)
  if not db then return end
  if kind == "P" then
    -- list of the sender's professions: forget the ones he no longer has
    local rec = db[who]
    if type(rec) == "table" then
      local has = {}
      for p in (prof or ""):gmatch("[^,]+") do has[p] = true end
      for key in pairs(rec) do if FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[key] and not has[key] then rec[key] = nil end end
      refreshSoon()
    end
    return
  end
  if not (prof and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]) then return end
  db[who] = db[who] or {}
  local rec = db[who]
  rec.t = now()
  -- 6.1.0 senders ("#n.tid"): the list is collected and replaces the stored one only when all n different packets of
  -- this transfer arrived; incomplete ones expire after 10 s and the old list stays (GPT review 03.11.).
  -- 6.0 senders (no count): their packets are only added to the stored list - a quiet time proves nothing.
  local key = who .. "\t" .. prof
  if kind == "B" then
    local n, tid = data:match("^#(%d+)%.(%w+)")
    n = tonumber(n or "")
    if not n then return end -- 6.0: nothing to clear
    if n == 0 then rec[prof] = {}; guildBuf[key] = nil; refreshSoon(); return end
    local b = { set = {}, need = n, got = 0, have = {}, tid = tid }
    guildBuf[key] = b
    if C_Timer and C_Timer.After then C_Timer.After(10, function() if guildBuf[key] == b then guildBuf[key] = nil end end) end
  elseif kind == "D" then
    local i, tid = data:match("^#(%d+)%.(%w+),")
    i = tonumber(i or "")
    local b = guildBuf[key]
    local set
    if i then
      if not (b and b.tid == tid) or i < 1 or i > b.need or b.have[i] then return end -- other transfer, nonsense, duplicate
      b.have[i] = true; b.got = b.got + 1
      set = b.set
    else
      set = rec[prof] or {}
      rec[prof] = set
    end
    for id in data:gmatch("[^,]+") do local sp = dec(id); if sp and validRecipe(prof, sp) then set[sp] = true end end
    if i then
      if b.got >= b.need then guildBuf[key] = nil; rec[prof] = b.set; rec["got:" .. prof] = now(); refreshSoon() end
    else
      refreshSoon()
    end
  end
end

local function onAddonMessage(prefix, msg, channel, sender)
  if type(msg) ~= "string" or (FLT.IsSecret and FLT.IsSecret(prefix, msg, channel, sender)) then return end
  if prefix ~= PREFIX or channel ~= "GUILD" then return end
  local who = shortName(sender)
  if who then onGuildMessage(msg, who) end
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local lastRosterRefresh = -100
local ev = CreateFrame("Frame")
for _, e in ipairs({"PLAYER_LOGIN", "CHAT_MSG_ADDON", "GUILD_ROSTER_UPDATE", "GUILD_TRADESKILL_UPDATE",
  "GUILD_RECIPE_KNOWN_BY_MEMBERS", "TRADE_SKILL_SHOW"}) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then
    onAddonMessage(...)
  elseif event == "GUILD_TRADESKILL_UPDATE" then
    readCrafters()
  elseif event == "GUILD_RECIPE_KNOWN_BY_MEMBERS" then
    onKnownBy()
  elseif event == "TRADE_SKILL_SHOW" then
    if silenced[1] then C_Timer.After(0, loud) end -- (not at once: it would still open this one)
  elseif event == "GUILD_ROSTER_UPDATE" then
    readRoster()
    local t = clock()
    if t - lastRosterRefresh > 30 then lastRosterRefresh = t; refreshSoon() end
  elseif event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
    if C_Timer and C_Timer.After then
      -- guild info and channels are only ready a few seconds after login
      C_Timer.After(12, function()
        if guildName() then
          if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
          send("H\t" .. SESSION)
          broadcastGuild()
        end
        leaveOldChannels()
      end)
    end
  end
end)
