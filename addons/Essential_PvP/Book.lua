-- Essential: PvP (2026-12-24, user: "recreate the Revenge Book in our addon, simpler"). Own code. Who killed you and whom you killed,
-- open world only: nothing from battlegrounds, arenas, dungeons or duels is written down (Detect.lua decides that).
-- EssPvPDB = { v = 1, people = { [id] = person }, chars = { my characters' full names }, tot = { lost, won }, heard (Share.lua), mates (Mates.lua),
--   recap (Detect.lua), hello (Share.lua) }
-- id = the player's GUID; "n:first surname" for one whose GUID nobody knew (some taken over from the old Revenge Book). First names repeat on this client, so
-- a first name alone never finds anybody.
-- person = { name, c = class, lv = last known level, gu = guild, lost = times he killed me, won = times I killed him, last = time of the
--   last of them, gk = time of the last kill that made him a ganker, log = { event, ... newest first } }
-- An event is one text (small in memory and in the file): kind;time;his level;my level;my character;map;x;y;flag;zone;subzone
--   kind k = he killed me, w = I killed him; flag p = by a pet, ? = by a pet whose owner is a good guess
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local B = { MAX_LOG = 30, MAX_PEOPLE = 1000, MAX_EVENTS = 6000, SHORT_LOG = 10, SAME = 10,
  GANK_KILLS = 4, GANK_SPAN = 600, GANK_LIVE = 1800 }
FLT.Ess.PvP = B

local DEFAULTS = { killer = true, alert = true, sound = true, bg = true, lineup = true, share = true, receive = true, friends = true }
function B.Settings() return FLT.Ess.Sub("pvp", DEFAULTS) end

local Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end
local function Num(v)
  if (issecretvalue and issecretvalue(v)) or type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then return nil end
  return v
end
local function True(v) return not (issecretvalue and issecretvalue(v)) and v and true or false end
-- a game function that may be missing or refuse: its results, else nothing
local function Call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  return unpack(r, 2, 12)
end
B.Str, B.Num, B.True, B.Call = Str, Num, True, Call

-- the saved book -----------------------------------------------------------------------------------------------------------------
local count, nameless -- how many people, and how many without a GUID (nil: not counted yet)
local ready -- the table that was checked already
function B.DB()
  if ready and ready == EssPvPDB then return ready end
  if type(EssPvPDB) ~= "table" then EssPvPDB = {} end
  local db = EssPvPDB
  if db.v ~= 1 then db.v = 1 end
  for _, k in ipairs({ "people", "chars", "tot", "heard", "mates" }) do if type(db[k]) ~= "table" then db[k] = {} end end
  count, nameless = 0, 0
  for id, p in pairs(db.people) do
    if type(id) ~= "string" or type(p) ~= "table" then db.people[id] = nil else
      if type(p.log) ~= "table" then p.log = {} end
      count = count + 1
      if id:sub(1, 2) == "n:" then nameless = nameless + 1 end
    end
  end
  ready = db
  return db
end
function B.Count() B.DB(); return count end
function B.HasNameless() B.DB(); return nameless > 0 end

local listeners = {}
function B.OnChange(fn) listeners[#listeners + 1] = fn end
function B.Changed() for _, fn in ipairs(listeners) do FLT.SafeCall("pvp change", fn) end end

-- "First", "Surname" / "First Surname" / "First-Surname" -> "First Surname" (or the first name alone)
function B.Full(first, surname)
  first, surname = Str(first), Str(surname)
  if not first or first == "" or first == UNKNOWNOBJECT then return nil end
  if surname and surname ~= "" and not first:find("[ %-]") then first = first .. " " .. surname end
  first = first:gsub("[%c|;]", ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
  if not first:find(" ", 1, true) then first = first:gsub("%-", " ", 1) end
  return first ~= "" and #first <= 64 and first or nil
end
local function whole(name) return name ~= nil and name:find(" ", 1, true) ~= nil end
B.Whole = whole
-- the same name? Only two full names can say so for sure; a first name alone: nil (nobody knows)
function B.SameName(a, b)
  if not a or not b then return nil end
  if whole(a) and whole(b) then return a:lower() == b:lower() end
  if a:match("^%S+"):lower() ~= b:match("^%S+"):lower() then return false end
  return nil
end
function B.IsPlayerGUID(g) g = Str(g); return g ~= nil and g:find("^Player%-") ~= nil end
function B.MyName()
  if not B._me then B._me = B.Full(Call(UnitName, "player")) end
  return B._me
end

-- the person of a GUID or a full name; an entry without a GUID takes the GUID when its full name is seen with it
function B.Get(guid, name, class)
  local db = B.DB()
  local p = guid and db.people[guid]
  if p then return p, guid end
  if nameless == 0 or not whole(name) then return nil end
  local id = "n:" .. name:lower()
  p = db.people[id]
  if not p or (p.c and class and p.c ~= class) then return nil end
  if guid then
    db.people[id], db.people[guid] = nil, p
    nameless = nameless - 1
    return p, guid
  end
  return p, id
end

-- one leaves when the book is full: the one not met for the longest time, a ganker last
local function evict(db, keep)
  local old, at, oldG, atG
  for id, p in pairs(db.people) do
    if id ~= keep then
      local t = p.last or 0
      if p.gk then if not atG or t < atG then oldG, atG = id, t end
      elseif not at or t < at then old, at = id, t end
    end
  end
  old = old or oldG
  if old then B.Remove(old) end
end
-- mine: removed by hand, his kills and deaths leave the totals too
function B.Remove(id, mine)
  local db = B.DB()
  local p = db.people[id]
  if not p then return end
  if mine then for _, f in ipairs({ "lost", "won" }) do db.tot[f] = math.max(0, (db.tot[f] or 0) - (p[f] or 0)) end end
  db.people[id] = nil
  count = count - 1
  if id:sub(1, 2) == "n:" then nameless = nameless - 1 end
end

-- who = { guid, name, class, level, guild }
local function make(who)
  local db = B.DB()
  local guid = B.IsPlayerGUID(who.guid) and who.guid or nil
  local p, id = B.Get(guid, who.name, who.class)
  if not p then
    if not guid and not who.name then return nil end
    id = guid or ("n:" .. who.name:lower())
    p = { lost = 0, won = 0, log = {} }
    db.people[id] = p
    count = count + 1
    if not guid then nameless = nameless + 1 end
    if count > B.MAX_PEOPLE then evict(db, id) end
  end
  if who.name and (not p.name or whole(who.name) or not whole(p.name)) then p.name = who.name end
  p.c, p.lv, p.gu = who.class or p.c, who.level or p.lv, who.guild or p.gu
  return p, id
end

-- events ---------------------------------------------------------------------------------------------------------------------------
local function pack(e)
  local function n(v) return v and tostring(v) or "" end
  local function s(v) return v and (v:gsub("[;%c|]", " ")) or "" end
  return table.concat({ e.kind, n(e.t), n(e.lv), n(e.my), n(e.me), n(e.mapID), n(e.x), n(e.y), e.flag or "", s(e.zone), s(e.sub) }, ";")
end
function B.Event(text)
  local f, i = {}, 0
  for v in (text .. ";"):gmatch("([^;]*);") do i = i + 1; f[i] = v ~= "" and v or nil end
  return { kind = f[1], t = tonumber(f[2]) or 0, lv = tonumber(f[3]), my = tonumber(f[4]), me = tonumber(f[5]), mapID = tonumber(f[6]),
    x = tonumber(f[7]), y = tonumber(f[8]), flag = f[9], zone = f[10], sub = f[11] }
end
local function kindTime(text) local k, t = text:match("^(%a);(%d+)"); return k, tonumber(t) or 0 end

local function charIndex(name)
  if not name then return nil end
  local list = B.DB().chars
  for i, n in ipairs(list) do if n == name then return i end end
  list[#list + 1] = name
  return #list
end

-- GANKING: his 4th kill of me within 600 seconds ("more than 3 times within 10 minutes"). The time of the last such kill is kept in
-- p.gk for good (the red mark with its date); the live warning ends B.GANK_LIVE after it.
local function gank(p)
  local t = {}
  for _, e in ipairs(p.log) do
    local k, at = kindTime(e)
    if k == "k" then
      t[#t + 1] = at
      local newest = t[#t - B.GANK_KILLS + 1]
      if newest and newest - at <= B.GANK_SPAN then
        if not p.gk or newest > p.gk then p.gk = newest end
        return
      end
    end
  end
end
function B.Ganking(p, now) return p.gk ~= nil and (now or time()) - p.gk <= B.GANK_LIVE end

-- writes one kill down: kind "k" / "w", who (see make), e = { t, my, me = my character's name, mapID, x, y, zone, sub, flag }.
-- The same kill again (same kind within a few seconds: a second source, a second import) is not. Returns person, id or nil, "dup"
-- imported: an event too old for the kept ones is not counted (it may have been before; Import compares the totals afterwards)
function B.Add(kind, who, e, imported)
  local p, id = make(who)
  if not p then return nil, "nobody" end
  local at = 1
  for i, text in ipairs(p.log) do
    local k, t = kindTime(text)
    if k == kind and math.abs(t - e.t) <= B.SAME then return nil, "dup" end
    if t > e.t then at = i + 1 end
  end
  if at <= B.MAX_LOG then
    table.insert(p.log, at, pack({ kind = kind, t = math.floor(e.t), lv = who.level, my = e.my, me = charIndex(e.me), mapID = e.mapID,
      x = e.x, y = e.y, flag = e.flag, zone = e.zone, sub = e.sub }))
    p.log[B.MAX_LOG + 1] = nil
  elseif imported then return p, id end
  B.Raise(p, kind == "k" and "lost" or "won", 1)
  if not p.last or e.t > p.last then p.last = math.floor(e.t) end
  if kind == "k" then gank(p) end
  return p, id
end
function B.Raise(p, field, by)
  p[field] = (p[field] or 0) + by
  local tot = B.DB().tot
  tot[field] = (tot[field] or 0) + by
end

-- a very large book keeps the newest few events of each player; the totals are separate and stay
function B.Compact()
  local db, n = B.DB(), 0
  for _, p in pairs(db.people) do n = n + #p.log end
  if n <= B.MAX_EVENTS then return end
  for _, p in pairs(db.people) do for i = #p.log, B.SHORT_LOG + 1, -1 do p.log[i] = nil end end
end

-- what the lists show --------------------------------------------------------------------------------------------------------------
function B.Label(p, plain)
  local name = p.name or L["Unknown player"]
  if plain then return name end
  return FLT.Ess.ClassHex(p.c) .. name .. "|r"
end
-- "killed you 4x, you killed them 1x"
function B.Score(p)
  local a = (p.lost or 0) > 0 and string.format(L["killed you %dx"], p.lost)
  local b = (p.won or 0) > 0 and string.format(L["you killed them %dx"], p.won)
  return (a and b) and (a .. ", " .. b) or a or b or ""
end
-- the last time he killed me ("lost") or I him ("won"); from the totals' date when no such fight is kept
local function lastOf(p, field)
  local kind = field == "lost" and "k" or "w"
  for _, e in ipairs(p.log) do local k, t = kindTime(e); if k == kind then return t end end
  return p.last or 0
end
-- field "lost" or "won", text = a search, sort = "last" or "most": { { id, p = person, at = lastOf }, ... }, those
-- ganking you first
function B.List(field, text, sort)
  local out, now = {}, time()
  text = text and text ~= "" and text:lower() or nil
  for id, p in pairs(B.DB().people) do
    if (p[field] or 0) > 0 then
      local hit = not text or ((p.name or "") .. "\1" .. (p.gu or "") .. "\1" .. FLT.Ess.ClassName(p.c)):lower():find(text, 1, true)
      if not hit then for _, e in ipairs(p.log) do if e:lower():find(text, 1, true) then hit = true; break end end end
      if hit then out[#out + 1] = { id = id, p = p, at = lastOf(p, field), live = field == "lost" and B.Ganking(p, now) } end
    end
  end
  table.sort(out, function(a, b)
    if a.live ~= b.live then return a.live end
    if sort == "most" and a.p[field] ~= b.p[field] then return a.p[field] > b.p[field] end
    if a.at ~= b.at then return a.at > b.at end
    return a.id < b.id
  end)
  return out
end

function B.Login()
  B.DB()
  B.Compact()
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() FLT.SafeCall("pvp login", B.Login) end)
