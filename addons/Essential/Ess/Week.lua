-- Essential: what comes back every day and week, and what each of your characters already has of it (2026-12-24, user: "a calendar ...
-- with events and resets and to see if I have already get the coins for booty, or the weekly"). Kept with the character:
-- OneForAllDB.chars[key].week = { turned = { [quest ID] = when }, log = { id, have, need, ready }, logAt, locks = { { name, id, till, done, of, dead } },
-- reals = { n, till }, inHand = Reals he has }. What is older than the last reset does not count any more.
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local W = {}
FLT.Ess.Week = W
local DAY, WEEK = 86400, 7 * 86400

local function num(v) return type(v) == "number" and not FLT.IsSecret(v) and v or nil end
local function ask(fn, ...) if type(fn) ~= "function" then return nil end local ok, v = pcall(fn, ...); return ok and num(v) or nil end

-- the next weekly and daily reset (epoch), nil while the game does not know them yet
function W.Weekly()
  local s = ask(C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset)
  if s and s > 0 and s <= WEEK then W.at = time() + s end -- (kept: a later call can come back empty)
  while W.at and W.at <= time() do W.at = W.at + WEEK end
  return W.at
end
function W.Daily()
  local s = ask(C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset)
  if not s or s <= 0 then s = ask(GetQuestResetTime) end
  return s and s > 0 and s <= DAY and time() + s or nil
end
-- "5 d 3 h", "3 h 12 min", "12 min"
function W.Left(sec)
  sec = math.max(0, math.floor(sec))
  if sec >= DAY then return string.format(L["%d d %d h"], math.floor(sec / DAY), math.floor(sec % DAY / 3600)) end
  if sec >= 3600 then return string.format(L["%d h %d min"], math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
  return string.format(L["%d min"], math.max(1, math.floor(sec / 60)))
end

-- the played character ----------------------------------------------------------------------------------------------------
local listeners = {}
function W.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do FLT.SafeCall("Week", fn) end end
local function mine()
  local t = type(OneForAllDB) == "table" and OneForAllDB.chars
  local d = type(t) == "table" and FLT.CharKey and t[FLT.CharKey()]
  if type(d) ~= "table" then return nil end
  d.week = type(d.week) == "table" and d.week or {}
  local w = d.week
  w.turned = type(w.turned) == "table" and w.turned or {}
  return w
end
W._mine = mine

local isWeekly = {}
for _, q in ipairs(FLT.WEEKLY_QUESTS or {}) do isWeekly[q.id] = q end

local function readLog(w)
  w.log, w.logAt = nil, time()
  FLT.EachLogQuest(function(id, _, ready)
    if not isWeekly[id] then return end
    local have, need = 0, 0
    local ok, list = pcall(C_QuestLog and C_QuestLog.GetQuestObjectives or function() end, id)
    for _, o in ipairs(ok and type(list) == "table" and list or {}) do
      need = need + 1
      if o.finished then have = have + 1 end
    end
    w.log = { id, have, need, ready and true or false }
    return true
  end)
end
local function readLocks(w)
  local n = ask(GetNumSavedInstances)
  if not (n and GetSavedInstanceInfo) then return end
  local locks = {}
  for i = 1, n do
    local ok, name, _, reset, _, locked, _, _, isRaid, _, _, bosses, dead, _, map = pcall(GetSavedInstanceInfo, i)
    name, reset = ok and FLT.Str(name), num(reset)
    if name and isRaid and locked and reset and reset > 0 then
      local k = { name = name, id = num(map), till = time() + reset, of = num(bosses) or 0, done = num(dead) or 0, dead = {} }
      for j = 1, k.of do
        local okB, boss, _, killed = pcall(GetSavedInstanceEncounterInfo, i, j)
        if okB and FLT.Str(boss) and killed then k.dead[#k.dead + 1] = boss end
      end
      locks[#locks + 1] = k
    end
  end
  w.locks = locks
end
local function readReals(w)
  local R, till = FLT.Reals, W.Daily()
  if R and R.Count then w.inHand = R.Count() end
  if R and R.Today and till then w.reals = { n = R.Today() or 0, till = till } end
end
function W.Save()
  local w = mine()
  if not w then return end
  W.Weekly(); readLog(w); readLocks(w); readReals(w)
  changed()
end

-- any of your characters: { quest = "done" / "ready" / "log" / "open", q (the quest), have, need, locks = { [name] = lock }, reals (today), inHand, cds }
function W.Of(key, d)
  local w = type(d.week) == "table" and d.week or {}
  local own = FLT.IsMyChar(key)
  local next = W.Weekly()
  local since = next and next - WEEK or 0
  local out = { quest = "open", locks = {}, cds = {}, low = (d.lv or 1) < 60, known = own or type(d.week) == "table" }
  for id, q in pairs(isWeekly) do
    if (tonumber(w.turned and w.turned[id]) or 0) >= since and since > 0 or own and FLT:IsQuestDoneReal(id) then out.quest, out.q = "done", q end
  end
  local l = w.log
  if out.quest ~= "done" and l and isWeekly[l[1]] and (w.logAt or 0) >= since then
    out.quest, out.q, out.have, out.need = l[4] and "ready" or "log", isWeekly[l[1]], l[2], l[3]
  end
  for _, k in ipairs(w.locks or {}) do if k.till > time() then out.locks[#out.locks + 1] = k end end
  out.reals = w.reals and w.reals.till > time() and w.reals.n or 0
  out.inHand = tonumber(w.inHand) or 0
  out.cds = FLT.CooldownsOf and FLT.CooldownsOf(key) or {}
  return out
end
-- the raids of the game: { { name, id, bosses, icon } }, and a character's lock in one of them
function W.Raids()
  if not W.raids then
    W.raids = {}
    for _, d in ipairs(FLT.DUNGEONS or {}) do
      if d.raid then W.raids[#W.raids + 1] = { name = d.name, id = d.instanceID, bosses = #(d.bosses or {}), icon = d.icon } end
    end
  end
  return W.raids
end
local function plain(s) return (s:lower():gsub("^the ", ""):gsub("[^%w]", "")) end
function W.LockOf(of, raid)
  for _, k in ipairs(of.locks) do if k.id and k.id == raid.id or plain(k.name) == plain(raid.name) then return k end end
end

-- events ----------------------------------------------------------------------------------------------------------------------
local function noon(y, m, d) return time({ year = y, month = m, day = d, hour = 12 }) end
local function fromText(s) local y, m, d = s:match("(%d+)-(%d+)-(%d+)"); return tonumber(y), tonumber(m), tonumber(d) end
local KIND = { HOLIDAY = "holiday", PLAYER = "mine", GUILD_EVENT = "guild", GUILD_ANNOUNCEMENT = "guild", COMMUNITY_EVENT = "guild", SYSTEM = "game" }

-- the game's calendar, a month: { { name, kind, a, b (first and last day, noon), from, to (clock texts), tex, m, d, i } }. Its own window is
-- not turned over while it is open.
local function gameMonth(y, m)
  local C = C_Calendar
  if not (C and C.GetNumDayEvents and C.GetDayEvent) then return {} end
  local off = 0
  if C.GetMonthInfo then
    if C.SetAbsMonth and not (CalendarFrame and CalendarFrame:IsShown()) then pcall(C.SetAbsMonth, m, y) end
    local ok, info = pcall(C.GetMonthInfo, 0)
    if ok and type(info) == "table" and info.year and info.month then off = (y - info.year) * 12 + m - info.month end
  end
  local out, seen = {}, {}
  for day = 1, tonumber(date("%d", noon(y, m + 1, 0))) do
    for i = 1, ask(C.GetNumDayEvents, off, day) or 0 do
      local ok, e = pcall(C.GetDayEvent, off, day, i)
      local kind = ok and type(e) == "table" and KIND[e.calendarType]
      local name = kind and FLT.Str(e.title)
      if name then
        local s, t = e.startTime, e.endTime
        local function at(c) return type(c) == "table" and (c.year or 0) > 2000 and noon(c.year, c.month, c.monthDay) or nil end
        local function clock(c) return type(c) == "table" and c.hour and string.format("%02d:%02d", c.hour, c.minute or 0) or nil end
        local a = at(s) or noon(y, m, day)
        local b = (kind == "holiday" or kind == "game") and at(t) or a
        local id = name .. a
        if seen[id] then seen[id].b = math.max(seen[id].b, b)
        else
          seen[id] = { name = name, kind = kind, a = a, b = math.max(a, b), from = clock(s), to = clock(t), off = off, day = day, i = i }
          out[#out + 1] = seen[id]
        end
      end
    end
  end
  return out
end
-- every event of a month, by its first day; the list of Data/Events.lua fills a month in which the game names no holiday
function W.Events(y, m)
  local first, last = noon(y, m, 1), noon(y, m + 1, 0)
  local out, holiday = gameMonth(y, m), false
  for _, e in ipairs(out) do holiday = holiday or e.kind == "holiday" end
  for _, e in ipairs(holiday and {} or FLT.GAME_EVENTS or {}) do
    local ey, em, ed = fromText(e[2])
    local a, b = noon(ey, em, ed), nil
    if type(e[3]) == "number" then b = noon(ey, em, ed + e[3] - 1) else b = noon(fromText(e[3])) end
    if a <= last and b >= first then
      out[#out + 1] = { name = L[e[1]], kind = e.bg and "bg" or "holiday", a = a, b = b, note = e[4] and L[e[4]], list = true }
    end
  end
  table.sort(out, function(p, q)
    if p.a ~= q.a then return p.a < q.a end
    if p.b ~= q.b then return p.b > q.b end
    return p.name < q.name
  end)
  return out
end
-- the text the game has for a holiday
function W.Describe(e)
  if e.note then return e.note end
  if e.kind ~= "holiday" or not (e.i and C_Calendar and C_Calendar.GetHolidayInfo) then return nil end
  local ok, h = pcall(C_Calendar.GetHolidayInfo, e.off, e.day, e.i)
  return ok and type(h) == "table" and FLT.Str(h.description) or nil
end
-- running now and starting within so many days
function W.Soon(days)
  local t = date("*t")
  local now, out, seen = noon(t.year, t.month, t.day), {}, {}
  for k = 0, math.ceil(days / 30) do
    local first = date("*t", noon(t.year, t.month + k, 1))
    for _, e in ipairs(W.Events(first.year, first.month)) do
      local id = e.name .. e.a
      if not seen[id] and e.b >= now and e.a <= now + days * DAY then
        seen[id] = true
        e.desc = W.Describe(e)
        out[#out + 1] = e
      end
    end
  end
  table.sort(out, function(p, q) if p.a ~= q.a then return p.a < q.a end return p.name < q.name end)
  return out
end

-- watching --------------------------------------------------------------------------------------------------------------------
local due = false
local function soon(sec)
  if due or not (C_Timer and C_Timer.After) then return end
  due = true
  C_Timer.After(sec, function() due = false; FLT.SafeCall("Week", W.Save) end)
end
local function askRaids() if RequestRaidInfo then pcall(RequestRaidInfo) end end
W.AskRaids = askRaids
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "UPDATE_INSTANCE_INFO", "BOSS_KILL" }) do pcall(ev.RegisterEvent, ev, e) end
function W.OnEvent(event, id)
  if event == "PLAYER_LOGIN" then
    -- (after Characters.lua made this character's entry, 3 s after the login)
    if C_Timer and C_Timer.After then C_Timer.After(6, askRaids) end
    soon(8)
  elseif event == "BOSS_KILL" then
    if C_Timer and C_Timer.After then C_Timer.After(3, askRaids) end
  elseif event == "QUEST_TURNED_IN" and isWeekly[num(id) or 0] then
    local w = mine()
    if w then w.turned[id] = time() end
    soon(1)
  elseif event == "UPDATE_INSTANCE_INFO" or isWeekly[num(id) or 0] then soon(1) end
end
ev:SetScript("OnEvent", function(_, event, ...) FLT.SafeCall("Week", W.OnEvent, event, ...) end)
if FLT.Reals and FLT.Reals.On then FLT.Reals.On(function() soon(1) end) end
