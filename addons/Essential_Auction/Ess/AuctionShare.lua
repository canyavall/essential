-- Essential: auction prices shared with the guild (2026-12-31, user: "so the player can have always latest data without having to go
-- to the auction"). The game only answers price questions at an auctioneer, so whoever scans tells the guild members with Essential.
-- One switch, on by default (Quality of Life > Auction prices): it sends and it takes.
--   * after your own full scan, its prices go out to the guild
--   * at login (prices older than an hour) and every 6 hours of play (prices older than 6 hours) you ask; the member with the newest
--     scan answers, everybody listening takes what is newer than their own
-- Only item ID, cheapest price and quantity go out. What comes in only replaces a price older than that scan.
-- Messages (tab separated, prefix "EssPrice", guild only, up to 255 bytes; id = a random word per login; numbers in base 36):
--   1 Q id newest                       who has prices newer than my newest scan?
--   1 H id scan count                   I send the prices of the scan at time scan (count items)
--   1 D id scan item.price.qty,...      a part of them
local _, FLT = ..., Essential
local A = FLT.Ess.Auction
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local S = { PREFIX = "EssPrice", MAX_MSG = 255, GAP = 1.2, HOLD = 10, BACKOFF = 5, TRIES = 3, NEWER = 600, STALE = 3600,
  FRESH = 6 * 3600, ASK_AGAIN = 3600, CHECK = 1800, OLDEST = 14 * 86400, MAX_ITEMS = 50000, FLOOD = 100, FLOOD_SPAN = 60,
  SENDERS = 100, QUIET = 3 }
FLT.Ess.AuctionShare = S

local DEFAULTS = { on = true }
function S.Settings() return FLT.Ess.Sub("auctionShare", DEFAULTS) end
function S.On() return S.Settings().on == true end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if not ok or secret(a) or secret(b) then return nil end
  return a, b
end
local function clock() return GetTime and GetTime() or time() end
local function later(secs, fn) C_Timer.After(secs, function() FLT.SafeCall("AuctionShare", fn) end) end

-- numbers in base 36 (tonumber(s, 36) reads them back)
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
function S.B36(n)
  local s = ""
  repeat
    local d = n % 36
    s = DIGITS:sub(d + 1, d + 1) .. s
    n = (n - d) / 36
  until n == 0
  return s
end
local function num(s, max)
  local n = type(s) == "string" and #s > 0 and #s <= 8 and s:find("^[0-9a-z]+$") and tonumber(s, 36)
  return n and n <= max and n or nil
end

-- the newest scan I have prices of: my own, or one the guild sent me (db.heard[realm] = { t, who })
local function heardDB()
  local db = A.DB()
  db.heard = type(db.heard) == "table" and db.heard or {}
  return db.heard
end
function S.Newest()
  local own, h = A.LastScan(), heardDB()[A.RealmKey()]
  local got = type(h) == "table" and tonumber(h.t)
  if got and (not own or got > own) then return got, h.who end
  return own
end

local me
local function id()
  if not me then
    me = ""
    for _ = 1, 6 do local i = math.random(36); me = me .. DIGITS:sub(i, i) end
  end
  return me
end

-- sending: control messages first, then the parts of the stream, with a pause between two ---------------------------------------------
local ctrl, stream, busy = {}, nil, false -- stream = { t, ids, pos, left }: left items still to send, from pos on (wrapping)
local function held() return call(InCombatLockdown) or (C_ChatInfo and call(C_ChatInfo.InChatMessagingLockdown)) or call(IsInInstance) or false end
local function nextPart()
  local s = stream
  if not s or s.left <= 0 or #s.ids == 0 then stream = nil; return nil end
  local head = table.concat({ "1", "D", id(), S.B36(s.t), "" }, "\t")
  local out, size = {}, #head
  while s.left > 0 do
    local itemID = s.ids[s.pos]
    local e = A.Get(itemID)
    local txt = e and e.p and e.p > 0 and (S.B36(itemID) .. "." .. S.B36(math.floor(e.p)) .. "." .. S.B36(math.floor(e.q or 0)))
    if txt and size + #txt + (#out > 0 and 1 or 0) > S.MAX_MSG then break end
    if txt then out[#out + 1] = txt; size = size + #txt + (#out > 1 and 1 or 0) end
    s.pos, s.left = s.pos % #s.ids + 1, s.left - 1
  end
  if #out == 0 then stream = nil; return nil end
  return head .. table.concat(out, ",")
end
local tries = 0
local function pump()
  if busy then return end
  local wait = S.GAP
  if not S.On() or not call(IsInGuild) then
    for i = #ctrl, 1, -1 do ctrl[i] = nil end
    stream = nil
    return
  elseif held() then wait = S.HOLD
  else
    local text = ctrl[1] or nextPart()
    if not text then return end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, S.PREFIX, text, "GUILD")
    if secret(res) then res = nil end
    if ok and (res == nil or res == true or res == 0) then
      tries = 0
      if ctrl[1] == text then table.remove(ctrl, 1) end
    else
      tries = tries + 1
      wait = S.BACKOFF * tries
      if tries >= S.TRIES then tries = 0; if ctrl[1] == text then table.remove(ctrl, 1) else stream = nil end end
    end
  end
  if ctrl[1] or stream then
    busy = true
    C_Timer.After(wait, function() busy = false; FLT.SafeCall("AuctionShare", pump) end)
  end
end
local function say(...)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) or #ctrl >= 10 then return end
  ctrl[#ctrl + 1] = table.concat({ "1", ... }, "\t")
  pump()
end

-- sends the prices of the scan at time t (every item seen at t or later); again from the start when it runs already
function S.Send(t)
  if not (S.On() and t and call(IsInGuild)) then return end
  if stream and stream.t == t then stream.left = #stream.ids
  else
    local ids = {}
    for itemID, e in A.Each() do if e.t and e.t >= t and e.p and e.p > 0 then ids[#ids + 1] = itemID end end
    if #ids == 0 then return end
    stream = { t = t, ids = ids, pos = 1, left = #ids }
  end
  say("H", id(), S.B36(t), S.B36(#stream.ids))
end

local asked = -1e9
function S.Ask(force)
  if not (S.On() and call(IsInGuild)) then return end
  if not force and clock() - asked < S.ASK_AGAIN then return end
  asked = clock()
  say("Q", id(), S.B36(S.Newest() or 0))
end

-- receiving ------------------------------------------------------------------------------------------------------------------------------
local flood, senders = {}, 0
local function flooded(who)
  local now, f = clock(), flood[who]
  if not f then
    if senders >= S.SENDERS then flood, senders = {}, 0 end
    f = { at = now, n = 0 }; flood[who] = f; senders = senders + 1
  end
  if now - f.at > S.FLOOD_SPAN then f.at, f.n = now, 0 end
  f.n = f.n + 1
  return f.n > S.FLOOD
end

local rx, rxN = {}, 0 -- [who .. scan] = { t, who, count, got = { [itemID] = true }, n } of a stream coming in
local otherH          -- { t, at } the newest stream somebody else started
local pending         -- my answer waiting for its turn
local dirty = false
local function settle()
  if dirty then return end
  dirty = true
  later(S.QUIET, function() dirty = false; A.Changed() end)
end
local function done(r)
  local h = heardDB()
  local key = A.RealmKey()
  local cur = type(h[key]) == "table" and tonumber(h[key].t)
  if not cur or r.t > cur then h[key] = { t = r.t, who = r.who } end
  r.finished = true
  if FLT.Msg and r.taken > 0 then
    FLT.Msg(string.format(L["Essentials Forever: auction prices from %s (scan of %s): %d items updated."], r.who, date("%d.%m. %H:%M", r.t), r.taken))
  end
end
local function stream_of(who, t)
  local key = who .. t
  local r = rx[key]
  if not r then
    rxN = rxN + 1
    if rxN > 20 then rx, rxN = {}, 1 end
    r = { t = t, who = who, got = {}, n = 0, taken = 0 }
    rx[key] = r
  end
  return r
end

-- text -> { what, id, ... } or nil. Never raises, whatever comes in
function S.Decode(text)
  if type(text) ~= "string" or secret(text) or #text > S.MAX_MSG then return nil end
  local f = {}
  for v in (text .. "\t"):gmatch("([^\t]*)\t") do
    f[#f + 1] = v
    if #f > 5 then return nil end
  end
  if f[1] ~= "1" or not (f[3] or ""):find("^[0-9a-z]+$") or #f[3] > 12 then return nil end
  local t = num(f[4], 2 ^ 40)
  if not t then return nil end
  if f[2] == "Q" and #f == 4 then return { what = "Q", id = f[3], newest = t } end
  if t > time() + 300 or t < time() - S.OLDEST then return nil end
  if f[2] == "H" and #f == 5 then
    local n = num(f[5], S.MAX_ITEMS)
    return n and { what = "H", id = f[3], t = t, count = n } or nil
  end
  if f[2] ~= "D" or #f ~= 5 then return nil end
  local items = {}
  for part in (f[5] .. ","):gmatch("([^,]*),") do
    local a, b, c = part:match("^([^.]+)%.([^.]+)%.([^.]+)$")
    local itemID, p, q = num(a, 10000000), num(b, 1e11), num(c, 1e7)
    if not (itemID and p and q and itemID > 0 and p > 0) then return nil end
    items[#items + 1] = { itemID, p, q }
  end
  return #items > 0 and { what = "D", id = f[3], t = t, items = items } or nil
end

function S.OnMessage(prefix, text, channel, sender)
  if secret(prefix) or prefix ~= S.PREFIX or not S.On() then return end
  if secret(channel) or channel ~= "GUILD" or secret(sender) or type(sender) ~= "string" or #sender > 80 then return end
  local who = sender:match("^([^%-|%c]+)")
  if not who or flooded(who) then return end
  local m = S.Decode(text)
  if not m or m.id == id() then return end -- (my own echo)
  local mine = S.Newest()
  if m.what == "Q" then
    if not mine or mine <= m.newest + S.NEWER then return end
    if stream and stream.t == mine then S.Send(mine); return end -- (already sending: once more from the start for the asker)
    if pending then return end
    -- (everybody with this scan would answer: a random wait, and who hears somebody else start first stays quiet)
    pending = true
    later(2 + math.random() * 10, function()
      pending = nil
      local now = S.Newest()
      if not now or (otherH and otherH.t >= now and clock() - otherH.at < 120) then return end
      S.Send(now)
    end)
  elseif m.what == "H" then
    if not otherH or m.t >= otherH.t or clock() - otherH.at > 120 then otherH = { t = m.t, at = clock() } end
    -- (somebody sends a scan as new as mine: one stream is enough; on the same scan the smaller id goes on)
    if stream and (m.t > stream.t or (m.t == stream.t and m.id < id())) then stream = nil end
    local r = stream_of(who, m.t)
    r.count = m.count
    if not r.finished and r.n >= r.count then done(r) end
  else
    local seen, r = {}, stream_of(who, m.t)
    for _, it in ipairs(m.items) do
      seen[it[1]] = { it[2], it[3] }
      if not r.got[it[1]] then r.got[it[1]] = true; r.n = r.n + 1 end
    end
    local n = A.Record(seen, m.t, true)
    r.taken = r.taken + n
    if n > 0 then settle() end
    if not r.finished and r.count and r.n >= r.count then done(r) end
  end
end

-- the switch and the timers ---------------------------------------------------------------------------------------------------------------
function S.Set(on)
  S.Settings().on = on and true or false
  if on then S.Ask(true) else for i = #ctrl, 1, -1 do ctrl[i] = nil end; stream = nil end
end
-- every CHECK seconds: asks when the newest prices are older than FRESH (at login: older than STALE)
function S.Check(stale)
  local newest = S.Newest()
  if not newest or time() - newest > (stale or S.FRESH) then S.Ask() end
end
A.OnScan = function(t) later(5, function() S.Send(t) end) end

local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  check(group(c, "Auction prices"), "Share prices with the guild", "After your full scan, guild members with Essential get its prices, and you get theirs without going to the auction house.",
    "Asks at login and every 6 hours. Only item, price and quantity are sent. A price only replaces one older than that scan.", nil, nil, S.On, S.Set)
end

S._reset = function() -- (tests)
  for i = #ctrl, 1, -1 do ctrl[i] = nil end
  stream, busy, me, asked, rx, rxN, otherH, pending, dirty, tries, flood, senders = nil, false, nil, -1e9, {}, 0, nil, nil, false, 0, {}, 0
end
S._stream = function() return stream end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "CHAT_MSG_ADDON" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...)
  if e == "CHAT_MSG_ADDON" then
    if (...) == S.PREFIX then FLT.SafeCall("AuctionShare", S.OnMessage, ...) end
    return
  end
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, S.PREFIX) end
  -- (the guild is known a little after the login)
  later(20 + math.random() * 10, function() S.Check(S.STALE) end)
  if C_Timer.NewTicker then C_Timer.NewTicker(S.CHECK, function() FLT.SafeCall("AuctionShare", S.Check) end) end
end)
