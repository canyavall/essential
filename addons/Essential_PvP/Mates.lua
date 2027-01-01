-- Essential: PvP, the book of your friends and guild (2026-12-24, user: "I want to see the data of my friend and guild if they have the
-- revenge book and or my addon"). Two sources:
--   the Revenge Book's messages (Share.lua): who killed them; of their own kills it only tells those of somebody's killer (V)
--   Essential's own (prefix "EssPvP", guild channel and friends): also everybody they killed, and their totals
--     1 T char lost won t                 char's totals now          1 W char name-surname class level t    char killed this player
--     1 H since                           "send me yours": T and the newest W come back
-- Friends: those of the friend list and of Battle.net who are online. Something is only sent to a friend who is on the list, and only
-- taken from one; a friend in your guild hears the guild channel. Everybody speaks only for himself (S.Speaks). Where you are is never said.
-- Kept apart from your own book in EssPvPDB.mates["First Surname"] = { at = last heard, g = guild, f = friend, ess = has Essential,
--   bk = has the Revenge Book, lost, won, kills = { ["Name Surname"] = { c = class, lv = level, t = { times, newest first } } } }
-- Who killed them stays in EssPvPDB.heard (Share.lua).
local _, FLT = ..., Essential
local B = FLT.Ess.PvP
local S = B.Share
local Str, Num, True, Call = B.Str, B.Num, B.True, B.Call

local M = { PREFIX = "EssPvP", MAX_MATES = 150, MAX_KILLS = 60, MAX_TIMES = 10, MAX_FRIENDS = 200, SCAN = 5, HELLOS = 30, HELLO_GAP = 300 }
B.Mates = M

-- FRIENDS ------------------------------------------------------------------------------------------------------------------------
-- { name = as the list has it (a whisper goes there), full = its name for us, online, guid, bn = Battle.net game account }
local friends, friendsAt = {}, nil
local function scan()
  local list, by = {}, {}
  local CF, BN = C_FriendList, C_BattleNet
  local function add(raw, x)
    local full = S.Sender(Str(raw))
    if not full or #raw > 80 then return end
    for _, o in ipairs(list) do
      if B.SameName(o.full, full) or (B.SameName(o.full, full) == nil) then -- (the same friend on both lists)
        o.bn = o.bn or x.bn; o.online = o.online or x.online
        if B.Whole(full) then o.full = full end
        return
      end
    end
    x.name, x.full = raw, full
    list[#list + 1] = x; by[raw] = x
  end
  for i = 1, math.min(CF and B.Num(Call(CF.GetNumFriends)) or 0, M.MAX_FRIENDS) do
    local f = Call(CF.GetFriendInfoByIndex, i)
    if type(f) == "table" and Str(f.name) then
      local on = True(f.connected)
      add(f.name, { online = on, listed = on, guid = B.IsPlayerGUID(f.guid) and f.guid or nil })
    end
  end
  for i = 1, math.min(BN and Num(Call(BNGetNumFriends)) or 0, M.MAX_FRIENDS) do
    local a = Call(BN.GetFriendAccountInfo, i)
    local g = type(a) == "table" and a.gameAccountInfo
    if type(g) == "table" and True(g.isOnline) and Str(g.clientProgram) == (BNET_CLIENT_WOW or "WoW")
      and (not WOW_PROJECT_ID or Num(g.wowProjectID) == WOW_PROJECT_ID) and Str(g.characterName) and Num(g.gameAccountID) then
      add(g.characterName, { online = true, bn = g.gameAccountID })
    end
  end
  friends, friendsAt = list, GetTime()
end
function M.Friends()
  if not friendsAt or GetTime() - friendsAt > M.SCAN then scan() end
  return friends
end
-- the friend behind a name: equal, or the same first name when one side has no surname
function M.FriendOf(name)
  if not name then return nil end
  local maybe
  for _, x in ipairs(M.Friends()) do
    local same = B.SameName(x.full, name)
    if same then return x end
    if same == nil then maybe = maybe or x end
  end
  return maybe
end
local function way(x) -- how a message reaches this friend now
  if not x.online then return nil end
  if x.listed then return "WHISPER", x.name end
  if x.bn then return "BN", x.name end
end
-- (the queue asks right before sending: he may have left)
function M.Target(channel, name)
  for _, x in ipairs(M.Friends()) do
    if x.name == name then
      if channel == "BN" then return x.online and x.bn or nil end
      return x.listed and x.name or nil
    end
  end
end
local function inMyGuild(x) return S.InGuild(x.full) end

-- those who answered with one of the two addons in this session: a live message goes to them. [prefix][list name] = true
local peers = { [S.PREFIX] = {}, [M.PREFIX] = {} }
function M.Peer(x, prefix) peers[prefix][x.name] = true end
-- one message to the guild and to every such friend who is not in it
function M.Tell(prefix, text)
  if not text then return end
  S.Send(prefix, text, "GUILD")
  if not B.Settings().friends then return end
  for _, x in ipairs(M.Friends()) do
    local ch, to = way(x)
    if ch and peers[prefix][x.name] and not inMyGuild(x) then S.Send(prefix, text, ch, to) end
  end
end

-- WHAT IS KEPT -------------------------------------------------------------------------------------------------------------------
local function mine(name)
  for _, n in ipairs(B.DB().chars) do if n:lower() == name:lower() then return true end end
  local me = B.MyName()
  return me ~= nil and me:lower() == name:lower()
end
-- name was heard; src = "g" guild or "f" friend, has = "ess" or "bk"
function M.Touch(name, src, has, at)
  if not B.Whole(name) or mine(name) then return nil end
  local all = B.DB().mates
  local m = all[name]
  if not m then
    local n, old, oldAt = 0, nil, nil
    for k, x in pairs(all) do n = n + 1; if not oldAt or (x.at or 0) < oldAt then old, oldAt = k, x.at or 0 end end
    if n >= M.MAX_MATES then
      if oldAt >= (at or time()) then return nil end
      all[old] = nil
    end
    m = { at = 0, kills = {} }
    all[name] = m
  end
  m.at = math.max(m.at, at or time())
  if src then m[src] = true end
  if has then m[has] = true end
  return m
end
-- m killed this player at t; true = new
function M.Kill(m, name, class, level, t)
  if not B.Whole(name) then return false end
  local k = m.kills[name]
  if not k then
    local n, old, oldAt = 0, nil, nil
    for who, x in pairs(m.kills) do n = n + 1; if not oldAt or (x.t[1] or 0) < oldAt then old, oldAt = who, x.t[1] or 0 end end
    if n >= M.MAX_KILLS then
      if oldAt >= t then return false end
      m.kills[old] = nil
    end
    k = { t = {} }
    m.kills[name] = k
  end
  k.c = class or k.c
  local pos = #k.t + 1
  for i, at in ipairs(k.t) do
    if math.abs(at - t) <= 2 then return false end -- (told by both addons)
    if at < t then pos = i; break end
  end
  if pos > M.MAX_TIMES then return false end
  table.insert(k.t, pos, t)
  k.t[M.MAX_TIMES + 1] = nil
  if pos == 1 then k.lv = level or k.lv end
  return true
end
function M.Clean()
  local all, now = B.DB().mates, time()
  for name, m in pairs(all) do
    if type(name) ~= "string" or type(m) ~= "table" or type(m.kills) ~= "table" or type(m.at) ~= "number" or m.at < now - S.KEEP or mine(name) then all[name] = nil
    else for who, k in pairs(m.kills) do if type(k) ~= "table" or type(k.t) ~= "table" or type(k.t[1]) ~= "number" then m.kills[who] = nil end end end
  end
end

-- what the tab shows: { { name, m = entry or nil, lost, won, last, by = { { key, h, times } } }, ... }, the last fight first
function M.List(text)
  local rows, out = {}, {}
  local function get(name)
    local r = rows[name]
    if not r then r = { name = name, m = B.DB().mates[name], lost = 0, won = 0, last = 0, by = {} }; rows[name] = r; out[#out + 1] = r end
    return r
  end
  for name in pairs(B.DB().mates) do get(name) end
  for key, h in pairs(B.DB().heard) do
    for victim, times in pairs(h.by) do
      if #times > 0 then
        local r = get(victim)
        r.by[#r.by + 1] = { key = key, h = h, times = times }
        r.lost = r.lost + #times
        r.last = math.max(r.last, times[1])
      end
    end
  end
  for i = #out, 1, -1 do
    local r = out[i]
    local hit = not text or text == "" or r.name:lower():find(text, 1, true)
    for _, x in ipairs(r.by) do hit = hit or x.key:gsub("%-", " "):lower():find(text, 1, true) end
    if r.m then
      for who, k in pairs(r.m.kills) do
        r.won = r.won + #k.t
        r.last = math.max(r.last, k.t[1])
        hit = hit or who:lower():find(text, 1, true)
      end
      r.lost, r.won = math.max(r.lost, r.m.lost or 0), math.max(r.won, r.m.won or 0) -- (the totals know more than the newest fights)
    end
    table.sort(r.by, function(a, b) if a.times[1] ~= b.times[1] then return a.times[1] > b.times[1] end return a.key < b.key end)
    if not hit then table.remove(out, i) end
  end
  table.sort(out, function(a, b) if a.last ~= b.last then return a.last > b.last end return a.name < b.name end)
  return out
end
function M.Kills(m)
  local out = {}
  for name, k in pairs(m and m.kills or {}) do out[#out + 1] = { name = name, k = k } end
  table.sort(out, function(a, b) if a.k.t[1] ~= b.k.t[1] then return a.k.t[1] > b.k.t[1] end return a.name < b.name end)
  return out
end
-- "friend" / "guild" / nil
function M.Kind(name, m)
  local x = M.FriendOf(name)
  if x and B.SameName(x.full, name) or m and m.f then return "friend" end
  if S.InGuild(name) or m and m.g then return "guild" end
end

-- ESSENTIAL'S OWN MESSAGES -------------------------------------------------------------------------------------------------------
local function totals()
  local me, tot = B.MyName(), B.DB().tot
  if not B.Whole(me) then return nil end
  return table.concat({ "1", "T", S.Escape(me), tostring(tot.lost or 0), tostring(tot.won or 0), tostring(math.floor(time())) }, "\t")
end
function M.Encode(k) -- k as S.Own gives it
  if not B.Whole(k.name) or not B.Whole(k.victim) then return nil end
  local lv = k.level and k.level > 0 and k.level <= 100 and math.floor(k.level) or 0
  local text = table.concat({ "1", "W", S.Escape(k.victim), S.Escape((k.name:gsub(" ", "-", 1))), k.class and k.class:match("^%u+$") or "",
    tostring(lv), tostring(math.floor(k.t)) }, "\t")
  return #text <= S.MAX_MSG and text or nil
end
function M.Decode(text, now)
  text = Str(text)
  if not text or #text > S.MAX_MSG then return nil end
  local f = {}
  for v in (text .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v; if #f > 7 then return nil end end
  if f[1] ~= "1" then return nil end
  if f[2] == "H" and #f == 3 then
    local since = S.Int(f[3], 0, now + S.FUTURE)
    return since and { kind = "H", since = since } or nil
  end
  local char = f[3] and S.Unescape(f[3])
  char = char and B.Full(char)
  if not B.Whole(char) then return nil end
  if f[2] == "T" and #f == 6 then
    local lost, won, t = S.Int(f[4], 0, 999999), S.Int(f[5], 0, 999999), S.Int(f[6], 0, now + S.FUTURE)
    return lost and won and t and { kind = "T", char = char, lost = lost, won = won, t = t } or nil
  end
  if f[2] == "W" and #f == 7 then
    local key = S.Unescape(f[4])
    local name = key and key:find("^[^%-%s]+%-[^%-]") and B.Full(key)
    local lv, t = S.Int(f[6], 0, 100), S.Int(f[7], math.max(0, now - S.MAX_AGE), now + S.FUTURE)
    if not B.Whole(name) or not lv or not t or (f[5] ~= "" and (#f[5] > 16 or not f[5]:find("^%u+$"))) then return nil end
    return { kind = "W", char = char, name = name, class = f[5] ~= "" and f[5] or nil, level = lv > 0 and lv or nil, t = t }
  end
end

-- a fight of mine (Detect.lua): the totals, and a kill
function M.Fight(p, who, w, won)
  if not B.Settings().share then return end
  if won then M.Tell(M.PREFIX, M.Encode({ name = p.name, class = p.c, level = who.level, t = w.t, victim = w.me })) end
  M.Tell(M.PREFIX, totals())
end
-- the answer to H, over the way it came
function M.Answer(since, channel, to)
  S.Send(M.PREFIX, totals(), channel, to)
  for _, k in ipairs(S.Own(since, S.REPLY, "w")) do S.Send(M.PREFIX, M.Encode(k), channel, to) end
end
-- a message of Essential from somebody who may speak: src "g" / "f"
function M.Take(text, from, src, x, channel, to)
  local m = M.Decode(text, time())
  if not m then return end
  if x then M.Peer(x, M.PREFIX) end
  if m.kind == "H" then
    if B.Settings().receive then M.Touch(S.Resolve(from), src, "ess") end
    S.OnHello(M.PREFIX, from, m.since, channel, to)
    return
  end
  if not B.Settings().receive or not S.Speaks(from, m.char, x) then return end
  local e = M.Touch(m.char, src, "ess")
  if not e then return end
  if m.kind == "T" then
    if m.t >= (e.tt or 0) then e.lost, e.won, e.tt = m.lost, m.won, m.t end
  else M.Kill(e, m.name, m.class, m.level, m.t) end
  B.Changed()
end

-- HELLO TO FRIENDS: once each when they are first seen online, again after HELLO_GAP at the earliest
local greeted, hellos = {}, 0
function M.Greet()
  local s = B.Settings()
  if not (s.friends and s.share and s.receive) then return end
  local since, now = tostring(time() - S.KEEP), GetTime()
  local guid = Str(Call(UnitGUID, "player"))
  for _, x in ipairs(M.Friends()) do
    local ch, to = way(x)
    if not ch then greeted[x.name] = nil -- (offline: greeted again when he comes back)
    elseif not greeted[x.name] and not inMyGuild(x) and hellos < M.HELLOS then
      greeted[x.name] = now; hellos = hellos + 1
      S.Send(M.PREFIX, "1\tH\t" .. since, ch, to)
      S.Send(S.PREFIX, M.BookHello(since, guid), ch, to)
    end
  end
end
-- (the Revenge Book takes a friend's messages only after a hello with the GUID its friend list knows)
function M.BookHello(since, guid)
  return "1\tH\t" .. since .. "\t0" .. (guid and guid:find("^Player%-%d+%-%x+$") and "\t" .. guid or "")
end

M._reset = function() friends, friendsAt, greeted, hellos = {}, nil, {}, 0; for _, t in pairs(peers) do for k in pairs(t) do t[k] = nil end end end

local ev, due = CreateFrame("Frame"), false
local function later(s)
  if due then return end
  due = true
  C_Timer.After(s, function() due = false; friendsAt = nil; FLT.SafeCall("pvp friends", M.Greet) end)
end
for _, e in ipairs({ "PLAYER_LOGIN", "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_INFO_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e)
  if e ~= "PLAYER_LOGIN" then later(25); return end -- (after the friend's own login)
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, M.PREFIX) end
  FLT.SafeCall("pvp mates", function()
    M.Clean()
  end)
  if C_FriendList then Call(C_FriendList.ShowFriends) end -- (asks the game for the list)
  later(25)
end)
