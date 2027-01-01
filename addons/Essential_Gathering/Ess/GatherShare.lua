-- Essential: gathering spots shared with the guild and the group (2026-12-28, user: "that our gatherer share information
-- between people using same addon"). One switch, off by default (Quality of Life > Gathering nodes): it sends and it shows.
--   * live: a herb or vein you pick is told at once
--   * catching up: in a zone (or with its world map open) the others are asked for the spots they know there
-- Only map, place, kind and name of a node go out, never sessions, loot or gold; and only your own spots, never what others
-- told, so a wrong one can't travel on. What comes in is a claim by somebody else: checked, limited and kept apart in
-- EssGatherDB.shared, so it counts nowhere as yours; picking there makes the spot your own.
-- Messages (tab separated, prefix "EssGather", up to 255 bytes; id = a random word per login, to know the own echo):
--   1 P id locale map kind name place          this node was just picked
--   1 Q id map                                 which spots do you know there?
--   1 S id locale map kind name places         an answer: up to 40 places of one node
-- place: 4 characters, x and y in 1/4095 of the map (about a yard)
local _, FLT = ..., Essential
local G, P = FLT.Ess.Gather, FLT.Ess.GatherPins
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local S = { PREFIX = "EssGather", MAX_MSG = 255, MAX_NAME = 60, PLACES = 40, MAX_SPOTS = 400, MAX_ANSWER = 400,
  GAP = 1.2, HOLD = 10, BACKOFF = 5, TRIES = 3, WAIT = 600, QUEUE = 60, ANSWER_AGAIN = 300, ASK_AGAIN = 1800, ASK_KNOWN = 6 * 3600,
  FLOOD = 120, FLOOD_SPAN = 60, SENDERS = 100, RECENT = 3600 }
FLT.Ess.GatherShare = S

local DEFAULTS = { on = false }
function S.Settings() return FLT.Ess.Sub("gatherShare", DEFAULTS) end
function S.On() return S.Settings().on == true end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
-- a game function's first two answers; nil when it is missing, fails or gives a secret
local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if not ok or secret(a) or secret(b) then return nil end
  return a, b
end
local function clock() return GetTime and GetTime() or time() end
local function locale() return call(GetLocale) or "enUS" end

-- places -------------------------------------------------------------------------------------------------------------------------
local ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local VALUE = {}
for i = 1, 64 do VALUE[ABC:byte(i)] = i - 1 end
function S.Pack(x, y)
  local out = ""
  for _, v in ipairs({ x, y }) do
    local n = math.floor(math.max(0, math.min(1, v)) * 4095 + 0.5)
    local a, b = math.floor(n / 64) + 1, n % 64 + 1
    out = out .. ABC:sub(a, a) .. ABC:sub(b, b)
  end
  return out
end
function S.Unpack(s)
  local a, b, c, d = s:byte(1, 4)
  a, b, c, d = VALUE[a], VALUE[b], VALUE[c], VALUE[d]
  if not (a and b and c and d) then return nil end
  return (a * 64 + b) / 4095, (c * 64 + d) / 4095
end

-- the spots others told -------------------------------------------------------------------------------------------------------------
local KINDS = { herb = true, mine = true, fish = true }
-- the spot of list at x/y with this name (other = named in another language: with this kind)
local function find(list, map, x, y, node, kind, other)
  for i, s in ipairs(list or {}) do
    if math.abs(s.x - x) < 0.05 and math.abs(s.y - y) < 0.05 and (s.node == node or (other and G.SpotKind(s) == kind))
      and G.Yards(map, x, y, s.x, s.y) <= G.SPOT_YARDS then return s, i end
  end
end
-- the spots to show on a map: yours, then the others' while sharing is on
function G.SpotsOn(map)
  local db = G.DB()
  local own, others = db.spots[map] or {}, S.On() and db.shared[map]
  if not others or #others == 0 then return own end
  local out = {}
  for i, s in ipairs(own) do out[i] = s end
  for _, s in ipairs(others) do out[#out + 1] = s end
  return out
end
-- true = a new spot. picked: just now, else from a list
function S.Take(m, x, y, who, picked)
  local db = G.DB()
  local other = m.locale ~= locale()
  local list = db.shared[m.map]
  local s = find(db.spots[m.map], m.map, x, y, m.node, m.kind, other) or find(list, m.map, x, y, m.node, m.kind, other)
  local new = not s
  if new then
    if not list then list = {}; db.shared[m.map] = list end
    if #list >= S.MAX_SPOTS then return false end
    s = { x = x, y = y, node = m.node, n = 0, k = m.kind, who = who }
    list[#list + 1] = s
  end
  if picked then s.heard, s.by = time(), who end
  return new
end
-- a tooltip line about spot s; nil = nothing told by others
function S.Line(s)
  if not (s and S.On()) then return nil end
  local ago = s.heard and time() - s.heard
  if ago and ago >= 0 and ago < S.RECENT then return string.format(L["%s picked it %s (maybe on another layer)"], s.by or "?", FLT.Ess.Ago(s.heard)) end
  if s.who then return string.format(L["Shared by %s"], s.who) end
end

-- messages -------------------------------------------------------------------------------------------------------------------------
local me -- (a word per login; not at load: every client would start with the same random numbers)
local function id()
  if not me then
    me = ""
    for _ = 1, 6 do local i = math.random(64); me = me .. ABC:sub(i, i) end
  end
  return me
end
local function fits(name) return type(name) == "string" and name ~= "" and name ~= "?" and #name <= S.MAX_NAME and not name:find("[%c|]") end
local function encode(what, map, kind, name, places)
  return table.concat({ "1", what, id(), locale(), tostring(map), kind, name, places }, "\t")
end
-- text -> { what, id, map, locale, kind, node, places = { { x, y }, ... } } or nil. Never raises, whatever comes in
function S.Decode(text)
  if type(text) ~= "string" or secret(text) or #text > S.MAX_MSG then return nil end
  local f = {}
  for v in (text .. "\t"):gmatch("([^\t]*)\t") do
    f[#f + 1] = v
    if #f > 8 then return nil end
  end
  if f[1] ~= "1" or not (f[3] or ""):find("^[%w_%-]+$") or #f[3] > 12 then return nil end
  local q = f[2] == "Q" and #f == 4
  if not q and not ((f[2] == "P" or f[2] == "S") and #f == 8) then return nil end
  local map = f[q and 4 or 5]
  map = #map <= 6 and map:find("^%d+$") and tonumber(map)
  if not map then return nil end
  if C_Map and C_Map.GetMapInfo and not call(C_Map.GetMapInfo, map) then return nil end
  if q then return { what = "Q", id = f[3], map = map } end
  if not f[4]:find("^%a%a%a%a$") or not KINDS[f[6]] or not fits(f[7]) then return nil end
  local n = #f[8]
  if n == 0 or n % 4 ~= 0 or n > S.PLACES * 4 or (f[2] == "P" and n ~= 4) then return nil end
  local m = { what = f[2], id = f[3], locale = f[4], map = map, kind = f[6], node = f[7], places = {} }
  for i = 1, n, 4 do
    local x, y = S.Unpack(f[8]:sub(i, i + 3))
    if not x then return nil end
    m.places[#m.places + 1] = { x, y }
  end
  return m
end

-- sending --------------------------------------------------------------------------------------------------------------------------
-- a queue with a pause between messages. An entry: { channel, text } or { channel, make } (make() gives the next text of an
-- answer when its turn comes, so what others said meanwhile is left out)
local queue, busy = {}, false
S._queue = queue
local function channels()
  local out = {}
  if call(IsInGuild) then out[1] = "GUILD" end
  if call(IsInRaid) then out[#out + 1] = "RAID" elseif call(IsInGroup) then out[#out + 1] = "PARTY" end
  return out
end
local function open(channel)
  for _, c in ipairs(channels()) do if c == channel then return true end end
  return false
end
local function held() -- (battlegrounds have their own group; the game stops addon messages in some fights)
  return call(InCombatLockdown) or (C_ChatInfo and call(C_ChatInfo.InChatMessagingLockdown)) or call(IsInInstance) or false
end
local function drop() -- (sent, too old or not possible: done() tells the answer it is over)
  local m = table.remove(queue, 1)
  if m.done then m.done() end
end
local function pump()
  if busy then return end
  local m, wait = queue[1], S.GAP
  if not m then return end
  if not S.On() or not open(m.channel) or clock() - m.at > S.WAIT then drop(); wait = 0
  elseif held() then wait = S.HOLD
  else
    if not m.text then m.text = m.make() end
    if not m.text then drop(); wait = 0
    else
      local ok, res = pcall(C_ChatInfo.SendAddonMessage, S.PREFIX, m.text, m.channel)
      if secret(res) then res = nil end
      if ok and (res == nil or res == true or res == 0) then
        m.tries = 0
        if m.make then m.text = nil else drop() end
      else
        m.tries = m.tries + 1
        if m.tries >= S.TRIES then drop() end
        wait = S.BACKOFF * m.tries
      end
    end
  end
  if queue[1] then
    busy = true
    C_Timer.After(wait, function() busy = false; FLT.SafeCall("GatherShare", pump) end)
  end
end
local function send(channel, text, make, first, done)
  if #queue >= S.QUEUE or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  local m = { channel = channel, text = text, make = make, done = done, at = clock(), tries = 0 }
  if first and queue[1] then table.insert(queue, 2, m) else queue[#queue + 1] = m end -- (a pick does not wait for a long answer)
  pump()
end

-- you picked a node (Ess/Gather.lua)
function S.Picked(s, map, kind)
  if not (S.On() and s and map and KINDS[kind] and fits(s.node)) then return end
  local text = encode("P", map, kind, s.node, S.Pack(s.x, s.y))
  for _, c in ipairs(channels()) do send(c, text, nil, true) end
end

-- ask for a zone's spots: again after half an hour, after six hours when somebody answered
local asked = {} -- [channel .. map] = clock of the last question
function S.Ask(map)
  if not (S.On() and type(map) == "number") or secret(map) or call(IsInInstance) then return end
  local info = C_Map and call(C_Map.GetMapInfo, map)
  if not info or (info.mapType and info.mapType ~= 3) then return end -- (3 = a zone: no continents, no dungeons)
  for _, c in ipairs(channels()) do
    local key, got = c .. map, G.DB().asked[map]
    -- (the answer kept is the guild's: a group is asked in any case)
    local known = c == "GUILD" and got and time() - got >= 0 and time() - got < S.ASK_KNOWN
    if not known and not (asked[key] and clock() - asked[key] < S.ASK_AGAIN) then
      asked[key] = clock()
      send(c, table.concat({ "1", "Q", id(), tostring(map) }, "\t"))
    end
  end
end

-- somebody asks: my own spots there, one answer per zone and channel in five minutes (a question meanwhile is answered after them)
local answers, lastAnswer = {}, {} -- [channel .. map] = { said = { [name] = { places others or I told } } }, clock of the last one
local function same(list, x, y)
  for _, p in ipairs(list or {}) do if math.abs(p[1] - x) < 0.0005 and math.abs(p[2] - y) < 0.0005 then return true end end
  return false
end
function S.Answer(map, channel)
  local key = channel .. map
  if answers[key] or not G.DB().spots[map] then return end
  local job = { said = {} }
  answers[key] = job
  local wait = 2 + math.random() * 10
  if lastAnswer[key] then wait = math.max(wait, lastAnswer[key] + S.ANSWER_AGAIN - clock()) end
  C_Timer.After(wait, function()
    if answers[key] ~= job then return end
    if not S.On() or #queue >= S.QUEUE then answers[key] = nil; return end
    lastAnswer[key] = clock()
    local left = S.MAX_ANSWER
    FLT.SafeCall("GatherShare", send, channel, nil, function()
      local name, kind, places = nil, nil, {}
      for _, s in ipairs(G.DB().spots[map] or {}) do
        local k = G.SpotKind(s)
        if left > 0 and #places < S.PLACES and KINDS[k] and fits(s.node) and (not name or (s.node == name and k == kind)) then
          job.said[s.node] = job.said[s.node] or {}
          if not same(job.said[s.node], s.x, s.y) then
            name, kind, left = s.node, k, left - 1
            places[#places + 1] = S.Pack(s.x, s.y)
            table.insert(job.said[name], { s.x, s.y })
          end
        end
      end
      if not name then return nil end
      return encode("S", map, kind, name, table.concat(places))
    end, nil, function() if answers[key] == job then answers[key] = nil end end)
  end)
end

-- receiving ------------------------------------------------------------------------------------------------------------------------
local flood, senders = {}, 0
local function flooded(from)
  local now, f = clock(), flood[from]
  if not f then
    if senders >= S.SENDERS then flood, senders = {}, 0 end
    f = { at = now, n = 0 }; flood[from] = f; senders = senders + 1
  end
  if now - f.at > S.FLOOD_SPAN then f.at, f.n = now, 0 end
  f.n = f.n + 1
  return f.n > S.FLOOD
end
function S.OnMessage(prefix, text, channel, sender)
  if secret(prefix) or prefix ~= S.PREFIX or not S.On() then return end
  if secret(channel) or secret(sender) or type(sender) ~= "string" or #sender > 80 then return end
  if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" then return end
  local who = sender:match("^([^%-|%c]+)")
  if not who or flooded(who) then return end
  local m = S.Decode(text)
  if not m or m.id == id() then return end -- (my own echo)
  if m.what == "Q" then S.Answer(m.map, channel); return end
  local job, new = answers[channel .. m.map], false
  for _, p in ipairs(m.places) do
    if job then
      job.said[m.node] = job.said[m.node] or {}
      -- (my spot there counts as said; places are compared as they were packed)
      local mine = m.locale == locale() and find(G.DB().spots[m.map], m.map, p[1], p[2], m.node)
      if mine then table.insert(job.said[m.node], { mine.x, mine.y }) end
    end
    if S.Take(m, p[1], p[2], who, m.what == "P") then new = true end
  end
  if m.what == "S" and channel == "GUILD" then G.DB().asked[m.map] = time() end
  if new then P.rev = P.rev + 1; P.Later(true) end
end

-- the switch, the command and the zones ----------------------------------------------------------------------------------------------
local function here()
  local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
  if HBD and HBD.GetPlayerZonePosition then return (select(3, HBD:GetPlayerZonePosition())) end
  return C_Map and call(C_Map.GetBestMapForUnit, "player")
end
function S.Set(on)
  S.Settings().on = on and true or false
  if not on then for i = #queue, 1, -1 do queue[i] = nil end; answers = {} end
  P.rev = P.rev + 1; P.Later()
  if on then S.Ask(here()) end
end
function S.Count()
  local n, who, people = 0, {}, 0
  for _, list in pairs(G.DB().shared) do
    for _, s in ipairs(list) do
      n = n + 1
      if s.who and not who[s.who] then who[s.who] = true; people = people + 1 end
    end
  end
  return n, people
end
-- /ess gather share [on | off | clear]
function S.Slash(rest)
  local say = FLT.Msg or print
  if rest == "on" or rest == "off" then S.Set(rest == "on")
  elseif rest == "clear" then
    local n = S.Count()
    G.DB().shared, G.DB().asked, asked = {}, {}, {}
    P.rev = P.rev + 1; P.Later()
    say(string.format(L["%d spots shared by others were removed."], n))
    return
  end
  say(string.format(S.On() and L["Sharing gathering spots is on: %d spots from %d players."]
    or L["Sharing gathering spots is off (%d spots from %d players are kept, hidden). /ess gather share on turns it on."], S.Count()))
end

local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  check(group(c, "Gathering nodes"), "Share spots with guild and group", "Herbs and ore you pick show on the map of guild and group members who also turn this on, and theirs on yours.",
    "Tells them where you gather and which zone you ask about. Never your loot or gold. Their spots do not count in your statistics.", nil, nil, S.On, S.Set)
end

S._reset = function() -- (tests)
  for i = #queue, 1, -1 do queue[i] = nil end
  busy, me, asked, answers, lastAnswer, flood, senders = false, nil, {}, {}, {}, {}, 0
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "ZONE_CHANGED_NEW_AREA", "GROUP_JOINED", "CHAT_MSG_ADDON" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...)
  if e == "CHAT_MSG_ADDON" then
    if (...) == S.PREFIX then FLT.SafeCall("GatherShare", S.OnMessage, ...) end
    return
  end
  local wait = 5
  if e == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, S.PREFIX) end
    wait = 15 + math.random() * 10 -- (the guild is known a little after the login)
  end
  C_Timer.After(wait, function() FLT.SafeCall("GatherShare", function() S.Ask(here()) end) end)
end)
