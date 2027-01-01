-- Essential: PvP, sharing with the guild and friends (friends and Essential's own messages: Mates.lua). It speaks the message protocol of the original Revenge Book (DeathNote 1.9.0, protocol "1",
-- prefix "DeathNote", guild channel), so it reaches those with the original and with Essential alike. Own code, only these three:
--   1 K name-surname display class level zone time victim    this player just killed me
--   1 R (the same fields)                                    the same, as an answer to H
--   1 H since version [GUID]                                 "send me your kills since ..." after the login
--   1 V name-surname char time e                             (only read) char killed this player, a killer of others
-- (tab separated; % | and control bytes as %XX; a field up to 64 bytes, a message up to 255.) All other messages are left alone.
-- Its rules are kept: everyone sends only his own sure open-world deaths, never what others reported; one answer per asker in 5 minutes,
-- at most 30 kills; a pause between messages; nothing in battlegrounds, arenas or combat. The zone field stays empty: it is allowed to
-- be, and where you are is nobody's business. A place somebody else tells is shown.
-- What comes in is a claim by somebody else: checked, limited, kept apart in EssPvPDB.heard, shown as "reported by others", and never
-- counted as a kill or death of yours nor a reason for a warning.
-- heard["First-Surname"] = { c = class, lv = level, last = time, by = { ["Victim Surname"] = { time, ... newest first } },
--   z = { [time] = zone } }
local _, FLT = ..., Essential
local B = FLT.Ess.PvP
local Str, True, Call = B.Str, B.True, B.Call

local S = { PREFIX = "DeathNote", PROTO = "1", MAX_MSG = 255, MAX_FIELD = 64, MAX_AGE = 180 * 86400, FUTURE = 300, LOOKBACK = 3 * 86400,
  GAP = 0.5, BACKOFF = 5, HOLD = 10, TRIES = 3, WAIT = 1800, QUEUE = 120, REPLY = 30, PER_ASKER = 300, HELLO_AGAIN = 600, ASK_NEW = 330, ASKS = 5,
  FLOOD = 150, FLOOD_SPAN = 60, SENDERS = 200, MAX_HEARD = 400, MAX_VICTIMS = 12, MAX_TIMES = 10, MAX_BY = 40, KEEP = 180 * 86400 }
B.Share = S

-- fields -------------------------------------------------------------------------------------------------------------------------
local function escape(v) return (tostring(v or ""):gsub("[%c%%|]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function unescape(s)
  if s:gsub("%%%x%x", ""):find("%", 1, true) then return nil end
  s = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  if #s > S.MAX_FIELD or s:find("[%c|]") then return nil end
  return s
end
local function int(s, lo, hi)
  if #s > 12 or not s:find("^%d+$") then return nil end
  local v = tonumber(s)
  return v and v >= lo and v <= hi and v or nil
end

-- text -> { kind, ... } or nil. Never raises, whatever comes in
function S.Decode(text, now)
  text = Str(text)
  if not text or #text > S.MAX_MSG then return nil end
  local kind = text:match("^1\t([KRHV])\t")
  if not kind then return nil end
  local f = {}
  for v in (text .. "\t"):gmatch("([^\t]*)\t") do
    f[#f + 1] = v
    if #f > 9 then return nil end
  end
  if kind == "H" then
    if #f ~= 4 and #f ~= 5 then return nil end
    local since = int(f[3], 0, now + S.FUTURE)
    return since and { kind = "H", since = since } or nil
  end
  if kind == "V" then
    if #f ~= 6 then return nil end
    local key, char = unescape(f[3]), unescape(f[4])
    local t = int(f[5], math.max(0, now - S.MAX_AGE), now + S.FUTURE)
    char = char and B.Full(char)
    if not key or not key:find("^[^%-%s]+%-[^%-]") or not char or not t then return nil end
    return { kind = "V", key = key, char = char, t = t }
  end
  if #f ~= 9 then return nil end
  local key, display, zone, victim = unescape(f[3]), unescape(f[4]), unescape(f[7]), unescape(f[9])
  if not (key and display and zone and victim) or not key:find("^[^%-%s]+%-[^%-].*$") or #key < 3 then return nil end
  local class = f[5]
  if class ~= "" and (#class > 16 or not class:find("^%u+$")) then return nil end
  local level, t = int(f[6], 0, 100), int(f[8], math.max(0, now - S.MAX_AGE), now + S.FUTURE)
  victim = B.Full(victim)
  if not level or not t or not victim then return nil end
  return { kind = kind, key = key, class = class ~= "" and class or nil, level = level > 0 and level or nil, t = t, victim = victim,
    zone = zone ~= "" and zone or nil }
end
S.Escape, S.Unescape, S.Int = escape, unescape, int
-- k = { name = "First Surname", class, level, t, victim }; nil when it can not be said (no surname: nobody could tell who it is)
function S.Encode(kind, k)
  if not B.Whole(k.name) or not k.victim then return nil end
  local key = k.name:gsub(" ", "-", 1)
  if #key > S.MAX_FIELD or #k.victim > S.MAX_FIELD then return nil end
  local class = k.class and #k.class <= 16 and k.class:match("^%u+$") or ""
  local lv = k.level and k.level > 0 and k.level <= 100 and math.floor(k.level) or 0
  local text = table.concat({ S.PROTO, kind, escape(key), "", class, tostring(lv), "", tostring(math.floor(k.t)), escape(k.victim) }, "\t")
  return #text <= S.MAX_MSG and text or nil
end

-- sending ------------------------------------------------------------------------------------------------------------------------
local queue, busy = {}, false
S._queue = queue
-- does sharing go out?
function S.CanSend()
  return B.Settings().share == true and C_ChatInfo ~= nil and C_ChatInfo.SendAddonMessage ~= nil
end
local function held()
  if True(Call(InCombatLockdown)) or True(Call(C_ChatInfo.InChatMessagingLockdown)) then return true end
  local inside, kind = Call(IsInInstance)
  kind = Str(kind)
  return True(inside) and (kind == nil or kind == "pvp" or kind == "arena")
end
-- can this message go (still)? Then the game's target of a friend
local function open(m)
  if not S.CanSend(m.prefix) then return false end
  if m.channel == "GUILD" then return True(Call(IsInGuild)) end
  if not (B.Settings().friends and B.Mates) then return false end
  local to = B.Mates.Target(m.channel, m.to)
  return to ~= nil, to
end
local function pump()
  if busy or not queue[1] then return end
  local m, wait = queue[1], S.GAP
  local ok, to = open(m)
  if not ok or GetTime() - m.at > S.WAIT then table.remove(queue, 1); wait = 0
  elseif held() then wait = S.HOLD
  else
    local sent, res
    if m.channel == "BN" then
      local fn = BNSendGameData or (C_BattleNet and C_BattleNet.SendGameData)
      if fn then sent = pcall(fn, to, m.prefix, m.text) else sent = true end -- (it returns nothing usable)
    else sent, res = pcall(C_ChatInfo.SendAddonMessage, m.prefix, m.text, m.channel, to) end
    if FLT.IsSecret(res) then res = nil end
    if sent and (res == nil or res == true or res == 0) then table.remove(queue, 1)
    else
      m.tries = m.tries + 1
      if m.tries >= S.TRIES then table.remove(queue, 1) end
      wait = S.BACKOFF * m.tries
    end
  end
  if queue[1] then
    busy = true
    C_Timer.After(wait, function() busy = false; FLT.SafeCall("pvp send", pump) end)
  end
end
S.Pump = pump
-- channel "GUILD", "WHISPER" or "BN"; to = the friend's name on the list
function S.Send(prefix, text, channel, to)
  if not text or #queue >= S.QUEUE then return end
  local m = { prefix = prefix, text = text, channel = channel, to = to, at = GetTime(), tries = 0 }
  if not open(m) then return end
  for _, q in ipairs(queue) do if q.text == text and q.channel == channel and q.to == to and q.prefix == prefix then return end end
  queue[#queue + 1] = m
  pump()
end

-- he just killed me (Detect.lua); a guess about a pet's owner is not sent
function S.Death(p, who, w)
  if w.flag == "?" or not S.CanSend(S.PREFIX) then return end
  B.Mates.Tell(S.PREFIX, S.Encode("K", { name = p.name, class = p.c, level = who.level, t = w.t, victim = w.me }))
end

-- my own sure deaths (kind "k") or kills ("w") of this character after a time, the newest first
function S.Own(since, limit, kind)
  kind = kind or "k"
  local field = kind == "k" and "lost" or "won"
  local out, me, first = {}, B.MyName(), math.max(since, time() - S.MAX_AGE)
  local mine
  for i, n in ipairs(B.DB().chars) do if n == me then mine = i end end
  if not mine then return out end
  for _, p in pairs(B.DB().people) do
    if (p.last or 0) > first and (p[field] or 0) > 0 then
      for _, text in ipairs(p.log) do
        local e = B.Event(text)
        if e.t <= first then break end
        if e.kind == kind and e.flag ~= "?" and e.me == mine then
          out[#out + 1] = { name = p.name, class = p.c, level = e.lv, t = e.t, victim = me }
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.t > b.t end)
  for i = #out, limit + 1, -1 do out[i] = nil end
  return out
end

-- somebody asks: one answer over the way it came (the guild's askers of the next seconds together), one per asker in 5 minutes
local asked, answer = {}, {} -- prefix + sender -> GetTime() of the last answer; prefix + way -> the since of an answer about to go
function S.OnHello(prefix, from, since, channel, to)
  if not S.CanSend(prefix) then return end
  local now, who, over = GetTime(), prefix .. from, prefix .. channel .. (to or "")
  if asked[who] and now - asked[who] < S.PER_ASKER then return end
  asked[who] = now
  if answer[over] then answer[over] = math.min(answer[over], since); return end
  answer[over] = since
  C_Timer.After(2 + math.random() * 6, function()
    local at = answer[over]
    answer[over] = nil
    if not at or not S.CanSend(prefix) then return end
    if prefix == B.Mates.PREFIX then B.Mates.Answer(at, channel, to); return end
    if to then S.Send(prefix, B.Mates.BookHello(tostring(time() - S.KEEP), Str(Call(UnitGUID, "player"))), channel, to) end -- (who I am, first)
    for _, k in ipairs(S.Own(at, S.REPLY)) do S.Send(prefix, S.Encode("R", k), channel, to) end
  end)
end

-- all: somebody in the guild has the addon whom I never heard: what he has from before, too
function S.Hello(all)
  local db, now = B.DB(), time()
  if not B.Settings().share or not B.Settings().receive or not True(Call(IsInGuild)) then return end
  local last = tonumber(db.hello)
  if not all and last and now - last >= 0 and now - last < S.HELLO_AGAIN then return end -- (a reload)
  local first = all or not db.asked
  local since = first and now - S.KEEP or math.max(now - S.KEEP, math.min(last or 0, now - S.LOOKBACK))
  db.hello, db.asked = now, true
  S.Send(S.PREFIX, table.concat({ S.PROTO, "H", tostring(since), "0" }, "\t"), "GUILD") -- ("0": no version of the original)
  S.Send(B.Mates.PREFIX, "1\tH\t" .. since, "GUILD")
end
-- one question for all who turn up meanwhile (they answer nobody twice in 5 minutes); once per name and at most ASKS in a session, so
-- the answers can never lead to the next question
local askAll, met, asks = false, {}, 0
local function newMember(name)
  if askAll or not name or met[name] or asks >= S.ASKS then return end
  askAll, met[name], asks = true, true, asks + 1
  C_Timer.After(S.ASK_NEW, function() askAll = false; FLT.SafeCall("pvp hello", S.Hello, true) end)
end

-- receiving ----------------------------------------------------------------------------------------------------------------------
-- the guild's members: lower first name -> { [full name] = true }, empty when the roster gives no surname ("Name", "Name-Realm")
local roster, rosterAt
local classes = {} -- lower full name -> class file
function S.ClassOf(name) return classes[name:lower()] end
-- a name as the client gives it: what follows a "-" may be a realm, so it says nothing ("Name-Realm", "Name Surname-Realm")
function S.Sender(name) return name and B.Full((name:match("^([^%-]+)"))) end
local function members()
  local now = GetTime()
  if roster and now - rosterAt < 60 then return roster end
  local n = B.Num(Call(GetNumGuildMembers)) or 0
  local t = {}
  for i = 1, n do
    local name, _, _, _, _, _, _, _, _, _, class = Call(GetGuildRosterInfo, i)
    name = S.Sender(Str(name))
    if name then
      name = name:lower()
      local first = name:match("^%S+")
      t[first] = t[first] or {}
      if B.Whole(name) then t[first][name] = true; classes[name] = Str(class) end
    end
  end
  roster, rosterAt = next(t) and t or nil, now
  return roster
end
function S.InGuild(name)
  if not B.Whole(name) then return false end
  name = name:lower()
  local m = members()
  local f = m and m[name:match("^%S+")]
  return f ~= nil and f[name] == true
end
-- a sender's full name; a first name alone when the guild has just one of it, or the friend list knows him; else nil
function S.Resolve(from)
  if B.Whole(from) then return from end
  local x = B.Mates.FriendOf(from)
  if x and B.Whole(x.full) then return x.full end
  local m = members()
  local f = m and m[from:lower()]
  local one = f and next(f)
  if one and next(f, one) == nil then return (one:gsub("^%a", string.upper):gsub(" %a", string.upper)) end
end
-- may this sender speak for this character? x = the friend he is, nil: a guild member
function S.Speaks(from, char, x)
  if not x then return S.Owns(from, char) end
  if B.Whole(from) then return from:lower() == char:lower() end
  return B.SameName(from, char) ~= false and B.SameName(x.full, char) ~= false
end
-- may this guild member speak for this victim? Everybody only for himself
function S.Owns(sender, victim)
  if sender:match("^%S+"):lower() ~= victim:match("^%S+"):lower() then return false end
  if B.Whole(sender) then return sender:lower() == victim:lower() end
  local m = members()
  local full = m and m[sender:lower()]
  if m and not full then return false end -- (not in the guild)
  return not full or next(full) == nil or full[victim:lower()] == true
end

local flood, senders = {}, 0
local function flooded(from)
  local now, f = GetTime(), flood[from]
  if not f then
    if senders >= S.SENDERS then flood, senders = {}, 0 end
    f = { at = now, n = 0 }; flood[from] = f; senders = senders + 1
  end
  if now - f.at > S.FLOOD_SPAN then f.at, f.n = now, 0 end
  f.n = f.n + 1
  return f.n > S.FLOOD
end

function S.Store(m)
  local db = B.DB()
  local heard, now = db.heard, time()
  if m.t < now - S.KEEP then return false end
  local me = B.MyName()
  if me and B.Full(m.key):lower() == me:lower() then return false end
  for _, n in ipairs(db.chars) do if n:lower() == m.victim:lower() then return false end end -- (my own deaths are in my book)
  local h = heard[m.key]
  local list = h and h.by[m.victim]
  if list then
    for _, t in ipairs(list) do
      if t == m.t then
        if m.zone and not (h.z and h.z[t]) then h.z = h.z or {}; h.z[t] = m.zone end -- (told again, now with the place)
        return false
      end
    end
    if #list >= S.MAX_TIMES and list[#list] > m.t then return false end
  else
    local said, vic = 0, 0
    for _, x in pairs(heard) do if x.by[m.victim] then said = said + 1 end end
    if said >= S.MAX_BY then return false end
    if h then for _ in pairs(h.by) do vic = vic + 1 end end
    if vic >= S.MAX_VICTIMS then return false end
  end
  if not h then
    local n, old, at = 0, nil, nil
    for k, x in pairs(heard) do n = n + 1; if not at or x.last < at then old, at = k, x.last end end
    if n >= S.MAX_HEARD then
      if at >= m.t then return false end
      heard[old] = nil
    end
    h = { last = m.t, by = {} }
    heard[m.key] = h
  end
  if not list then list = {}; h.by[m.victim] = list end
  local pos = #list + 1
  for i, t in ipairs(list) do if t < m.t then pos = i; break end end
  table.insert(list, pos, m.t)
  if m.zone then h.z = type(h.z) == "table" and h.z or {}; h.z[m.t] = m.zone end
  local out = list[S.MAX_TIMES + 1]
  if out then list[S.MAX_TIMES + 1] = nil; if h.z then h.z[out] = nil end end
  if m.t >= h.last then h.last = m.t; h.lv = m.level or h.lv end
  h.c = m.class or h.c
  return true
end
-- old reports leave at the login; what a changed file holds instead of a report too
function S.Clean()
  local heard, now = B.DB().heard, time()
  for k, h in pairs(heard) do
    if type(h) ~= "table" or type(h.by) ~= "table" or type(h.last) ~= "number" or h.last < now - S.KEEP then heard[k] = nil end
  end
end
-- reports about "First Surname": { { victim, times }, ... } most first, kills in all; nil = none
function S.Reports(h)
  if not h then return nil end
  local out, all = {}, 0
  for v, list in pairs(h.by) do out[#out + 1] = { victim = v, times = list }; all = all + #list end
  table.sort(out, function(a, b) if #a.times ~= #b.times then return #a.times > #b.times end return a.victim < b.victim end)
  return out, all
end
function S.About(name) return B.Whole(name) and B.DB().heard[(name:gsub(" ", "-", 1))] or nil end

-- a message of the Revenge Book or of Essential: channel "GUILD", "WHISPER" (friends of the list) or "BN" (id = his game account)
local own = { [S.PREFIX] = true, EssPvP = true }
function S.OnMessage(prefix, text, channel, sender)
  if FLT.IsSecret(prefix) or not own[prefix] then return end -- (every addon's messages come by here: others leave first)
  if FLT.IsSecret(text, channel, sender) or type(sender) ~= "string" or #sender > 80 then return end
  if channel ~= "GUILD" and channel ~= "WHISPER" and channel ~= "BN" then return end
  local from = S.Sender(channel ~= "BN" and type(Ambiguate) == "function" and Str(Call(Ambiguate, sender, "none")) or sender)
  if not from then return end
  local x, to
  if channel ~= "GUILD" then
    x = B.Settings().friends and B.Mates.FriendOf(from)
    if not x then return end -- (anybody can whisper such a message: only friends are heard)
    to = x.name
    if channel == "WHISPER" and not x.listed then channel = "BN" end
  end
  if flooded(from) then return end
  local me = B.MyName()
  if me and (B.SameName(from, me) or from == me:match("^%S+")) then return end -- (my own echo)
  local src = x and "f" or "g"
  if prefix ~= S.PREFIX then
    local name = S.Resolve(from)
    local known = name and B.DB().mates[name]
    B.Mates.Take(text, from, src, x, channel, to)
    if not x and not (known and known.ess) then newMember(name) end
    return
  end
  local m = S.Decode(text, time())
  if not m then return end
  if x then B.Mates.Peer(x, prefix) end
  if m.kind == "H" then
    if B.Settings().receive then
      local name = S.Resolve(from)
      local known = name and B.DB().mates[name]
      if not x and not (known and (known.bk or known.ess)) then newMember(name) end
      if name and B.Mates.Touch(name, src, not (known and known.ess) and "bk" or nil) then B.Changed() end
    end
    S.OnHello(prefix, from, m.since, channel, to)
    return
  end
  local who = m.victim or m.char
  if not B.Settings().receive or not S.Speaks(from, who, x) then return end
  local e = B.Mates.Touch(who, src)
  if e and not e.ess then e.bk = true end
  local new
  if m.kind == "V" then new = e and B.Mates.Kill(e, B.Full(m.key), nil, nil, m.t) else new = S.Store(m) end
  if new then B.Changed() end
end
function S.OnBattleNet(prefix, text, _, id)
  if FLT.IsSecret(prefix) or not own[prefix] or FLT.IsSecret(id) then return end
  local g = C_BattleNet and Call(C_BattleNet.GetGameAccountInfoByID, id)
  local name = type(g) == "table" and Str(g.characterName)
  if name then S.OnMessage(prefix, text, "BN", name) end
end

S._reset = function() for i = #queue, 1, -1 do queue[i] = nil end; busy, asked, answer, flood, senders, roster = false, {}, {}, {}, 0, nil; askAll, met, asks = false, {}, 0 end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
pcall(ev.RegisterEvent, ev, "BN_CHAT_MSG_ADDON")
ev:SetScript("OnEvent", function(_, e, ...)
  if e == "CHAT_MSG_ADDON" then FLT.SafeCall("pvp message", S.OnMessage, ...); return end
  if e == "BN_CHAT_MSG_ADDON" then FLT.SafeCall("pvp message", S.OnBattleNet, ...); return end
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, S.PREFIX) end
  S.Clean()
  C_Timer.After(8 + math.random() * 12, function() FLT.SafeCall("pvp hello", S.Hello) end)
end)
