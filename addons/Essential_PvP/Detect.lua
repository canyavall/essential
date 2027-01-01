-- Essential: PvP, who killed whom. The combat log is closed to addons on this client, so:
--   * my death: PLAYER_DEAD, then the death recap (it fills late: read after 0.5, 2 and 4 seconds). The killing blow counts, a pet's for its
--     owner. A blow the game hides, or by a creature, is nobody's.
--   * my kill: PARTY_KILL (attacker's and victim's GUID), only when the attacker is me or my pet.
-- Where it happened is read at the moment itself: only the open world counts. Duels, also those to the death, never do.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local B = FLT.Ess.PvP
local Str, Num, True, Call = B.Str, B.Num, B.True, B.Call

local D = { TRIES = { 0.5, 2, 4 }, STALE = 60, CACHE = 60, DUEL_AFTER = 30, DUEL_ASKED = 60, DUEL_ASKED_KNOWN = 300, DUEL_MAX = 900 }
B.Detect = D

-- "world", "bg" (battleground) or nil: dungeon, raid, arena, or the game does not say
function B.Place()
  if not IsInInstance then return nil end
  local inside, kind = IsInInstance()
  if FLT.IsSecret and FLT.IsSecret(inside, kind) then return nil end
  if kind == "pvp" then return "bg" end
  if not inside and (kind == nil or kind == "none") then return "world" end
  return nil
end

local function here()
  local w = { zone = Str(Call(GetRealZoneText)), sub = Str(Call(GetSubZoneText)), my = Num(Call(UnitLevel, "player")), me = B.MyName(), t = time() }
  if w.sub == "" then w.sub = nil end
  local map = C_Map and Num(Call(C_Map.GetBestMapForUnit, "player"))
  local pos = map and Call(C_Map.GetPlayerMapPosition, map, "player")
  if type(pos) == "table" and pos.GetXY then
    local x, y = Call(pos.GetXY, pos)
    x, y = Num(x), Num(y)
    if x and y then w.mapID, w.x, w.y = map, math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10 end
  end
  return w
end

-- a player's unit: { guid, name, class, level, guild }, what the game hides is missing
function D.ReadUnit(unit)
  local guid = Str(Call(UnitGUID, unit))
  if not B.IsPlayerGUID(guid) then return nil end
  local _, class = Call(UnitClass, unit)
  local lv = Num(Call(UnitLevel, unit))
  return { guid = guid, name = B.Full(Call(UnitNameUnmodified or UnitName, unit)), class = Str(class), level = lv and lv > 0 and lv or nil,
    guild = Str((Call(GetGuildInfo, unit))) }
end

-- enemies you targeted or pointed at lately: a kill or a recap gives a GUID and at best a first name. The newest D.CACHE of them.
local cache, order, slot = {}, {}, 0
function D.Note(unit, guid)
  local had = cache[guid]
  if had and had.name and had.level then return end
  if not True(Call(UnitCanAttack, "player", unit)) then return end
  local who = D.ReadUnit(unit)
  if not who then return end
  if not had then
    slot = slot % D.CACHE + 1
    if order[slot] then cache[order[slot]] = nil end
    order[slot] = guid
  end
  cache[guid] = who
end

local UNITS = { "target", "focus", "mouseover", "targettarget" }
for i = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. i end
local PETS = { "targetpet", "focuspet", "mouseoverpet" }
for i = 1, 40 do PETS[#PETS + 1] = "nameplate" .. i .. "pet" end
local function unitOf(guid, list)
  for _, u in ipairs(list) do if Str(Call(UnitGUID, u)) == guid then return u end end
  return nil
end
D.UNITS = UNITS
function D.UnitOf(guid) return unitOf(guid, UNITS) end
-- all that is known of a GUID: the unit on the screen, else as it was seen last, else class and first name from the game
function D.Who(guid, name)
  local u = unitOf(guid, UNITS)
  local who = u and D.ReadUnit(u) or nil
  local old = cache[guid]
  if not who then who = old and { guid = guid, name = old.name, class = old.class, level = old.level, guild = old.guild } or { guid = guid }
  elseif old then who.name, who.level = who.name or old.name, who.level or old.level end
  name = B.Full(name)
  if name and (not who.name or (B.Whole(name) and not B.Whole(who.name))) then who.name = name end
  if not who.class or not who.name then
    local _, class, _, _, _, first = Call(GetPlayerInfoByGUID, guid)
    who.class, who.name = who.class or Str(class), who.name or B.Full(first)
  end
  return who
end

-- duels --------------------------------------------------------------------------------------------------------------------------
-- the duel under way or just over: { at, guid, name, started, ended }. Somebody else who kills me meanwhile still counts when the
-- opponent is known; with an unknown opponent nobody does.
local duel
function D.DuelStart(name, guid, started)
  local t = GetTime()
  if duel and not duel.ended and not name and not guid then duel.started = duel.started or (started and t) or nil; return end
  duel = { at = t, name = B.Full(name), guid = B.IsPlayerGUID(guid) and guid or nil, started = started and t or nil }
end
function D.DuelEnd() if duel then duel.ended = duel.ended or GetTime() end end
function D.IsDuel(guid, name)
  local d = duel
  if not d then return false end
  local t = GetTime()
  local known = d.guid or d.name
  local over
  if d.ended then over = t - d.ended > D.DUEL_AFTER
  elseif d.started then over = t - d.started > D.DUEL_MAX
  else over = t - d.at > (known and D.DUEL_ASKED_KNOWN or D.DUEL_ASKED) end
  if over then duel = nil; return false end
  if d.guid and guid then return d.guid == guid end
  return B.SameName(d.name, B.Full(name)) ~= false
end

-- my death -----------------------------------------------------------------------------------------------------------------------
-- the recap's killing blow: the largest overkill, else the newest, else the first
function D.Blow(events)
  local best, most, newest, at, differs
  for _, e in ipairs(events) do
    if type(e) == "table" then
      local over, t = Num(e.overkill), Num(e.timestamp)
      if over and over > 0 and (not most or over > most) then best, most = e, over end
      if t then
        if at and t ~= at then differs = true end
        if not at or t > at then newest, at = e, t end
      end
    end
  end
  return best or (differs and newest) or (type(events[1]) == "table" and events[1]) or nil
end
local function sourceOf(e)
  if type(e) ~= "table" or True(e.hideCaster) then return nil end
  return Str(e.sourceGUID), Str(e.sourceName)
end
local PET_CLASS = { HUNTER = true, WARLOCK = true, MAGE = true, PRIEST = true }
-- GUID, name, flag of the player behind the killing blow, or nil
function D.Killer(events)
  local guid, name = sourceOf(D.Blow(events))
  if not guid then return nil end
  local mine = Str(Call(UnitGUID, "player"))
  if B.IsPlayerGUID(guid) then
    if guid == mine then return nil end
    return guid, name
  end
  if not guid:find("^Pet%-") then return nil end
  local u = unitOf(guid, PETS)
  local owner = u and Str(Call(UnitGUID, (u:gsub("pet$", "")))) -- "targetpet" -> "target"
  if B.IsPlayerGUID(owner) then return owner, nil, "p" end
  -- the owner is out of sight: the only other player in the recap, if his class has pets
  local one, oneName
  for _, e in ipairs(events) do
    local g, n = sourceOf(e)
    if B.IsPlayerGUID(g) and g ~= mine then
      if one and one ~= g then return nil end
      one, oneName = g, n
    end
  end
  if one and PET_CLASS[D.Who(one).class or ""] then return one, oneName, "?" end
  return nil
end

-- the recap now and a mark to know it again; without an answer the call takes the ID of the recap's link
function D.Recap()
  local R = C_DeathRecap
  if not (R and R.GetRecapEvents) then return nil end
  local link = Str(Call(R.GetRecapLink))
  local id = link and link:match("death:(%d+)")
  local ev = Call(R.GetRecapEvents)
  if (type(ev) ~= "table" or #ev == 0) and id then ev = Call(R.GetRecapEvents, tonumber(id)) end
  if type(ev) ~= "table" or (issecrettable and issecrettable(ev)) or #ev == 0 then return nil end
  local mark = {}
  for i = 1, math.min(3, #ev) do
    local e = type(ev[i]) == "table" and ev[i] or {}
    mark[#mark + 1] = tostring(Num(e.timestamp) or "") .. "/" .. (Str(e.sourceGUID) or "") .. "/" .. tostring(Num(e.amount) or "")
  end
  return ev, (id or "") .. ":" .. table.concat(mark, ",")
end
local function stale(ev, mark, t)
  if mark == B.DB().recap then return true end -- (the recap of the death before)
  local blow = D.Blow(ev)
  local at = blow and Num(blow.timestamp)
  return at ~= nil and at > 1e9 and math.abs(at - t) > D.STALE
end

local lastDead
function D.OnDead()
  local now = GetTime()
  if lastDead and now - lastDead < 5 then return end
  lastDead = now
  if B.Place() ~= "world" then return end
  local w = here()
  if B.Killer then FLT.SafeCall("pvp killer", B.Killer.Snapshot) end
  local done = false
  local function try()
    if done then return end
    local ev, mark = D.Recap()
    if not ev or stale(ev, mark, w.t) then return end
    local guid, name, flag = D.Killer(ev)
    if not guid then return end
    done = true
    B.DB().recap = mark
    if D.IsDuel(guid, name) then return end
    w.flag = flag
    D.Lost(D.Who(guid, name), w, ev)
  end
  for _, s in ipairs(D.TRIES) do C_Timer.After(s, function() FLT.SafeCall("pvp death", try) end) end
end
function D.Lost(who, w, events)
  local p, id = B.Add("k", who, w)
  if not p then return end
  if B.Alerts then B.Alerts.Killed(p, id) end
  if B.Share then B.Share.Death(p, who, w) end
  if B.Mates then B.Mates.Fight(p, who, w, false) end
  if B.Killer then FLT.SafeCall("pvp killer", B.Killer.Killed, p, id, w, events) end
  B.Changed()
end

-- my kill ------------------------------------------------------------------------------------------------------------------------
function D.OnPartyKill(attacker, victim)
  attacker, victim = Str(attacker), Str(victim)
  if not attacker or not B.IsPlayerGUID(victim) then return end
  local me, pet = Str(Call(UnitGUID, "player")), Str(Call(UnitGUID, "pet"))
  if attacker ~= me and attacker ~= pet then return end
  if victim == me or B.Place() ~= "world" then return end
  local who = D.Who(victim)
  if D.IsDuel(victim, who.name) then return end
  local w = here()
  if attacker == pet then w.flag = "p" end
  local p = B.Add("w", who, w)
  if not p then return end
  if B.Mates then B.Mates.Fight(p, who, w, true) end
  if FLT.Msg then FLT.Msg(string.format(L["PvP: you killed %s (%s)."], B.Label(p), B.Score(p))) end
  B.Changed()
end

-- events ------------------------------------------------------------------------------------------------------------------------
local ON = {
  PLAYER_LOGIN = function() local _, mark = D.Recap(); if mark then B.DB().recap = mark end end, -- (a death before the login)
  PLAYER_DEAD = D.OnDead,
  PARTY_KILL = D.OnPartyKill,
  DUEL_REQUESTED = function(name) D.DuelStart(name) end,
  DUEL_TO_THE_DEATH_REQUESTED = function(name) D.DuelStart(name, Str((Call(GetDuelerInfo)))) end,
  DUEL_INBOUNDS = function() D.DuelStart(nil, nil, true) end,
  DUEL_OUTOFBOUNDS = function() D.DuelStart(nil, nil, true) end,
  DUEL_FINISHED = D.DuelEnd,
  PLAYER_ENTERING_WORLD = D.DuelEnd, -- (a loading screen ends a duel)
}
local ev = CreateFrame("Frame")
for e in pairs(ON) do pcall(ev.RegisterEvent, ev, e) end -- (an event this client lacks: no error)
ev:SetScript("OnEvent", function(_, e, ...) FLT.SafeCall("pvp " .. e, ON[e], ...) end)
if hooksecurefunc then
  if StartDuel then
    hooksecurefunc("StartDuel", function(who) -- a unit or a name
      who = Str(who)
      if not who then return end
      local guid = Str(Call(UnitGUID, who))
      D.DuelStart(guid and B.Full(Call(UnitName, who)) or who, guid)
    end)
  end
  if AcceptDuel then hooksecurefunc("AcceptDuel", function() D.DuelStart(nil, nil, true) end) end
end
D._reset = function() duel, lastDead, cache, order, slot = nil, nil, {}, {}, 0 end
