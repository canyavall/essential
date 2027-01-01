-- Essential: how long the game takes to load, saved for every login and /reload (2026-12-23, user: "it requires a good amount of
-- time to open the game ... find out ways to measure performance degradation over testing"). The first file of the addon: its
-- start is the first clock reading. Saved in OneForAllDB.ess.debug.logins (newest first, LoadTimes.MAX), each with the installed
-- build (tools/deploy.py writes ## X-Build). /ess load: the last one in the chat; python tools/login_times.py compares the builds.
--   total   (/reload only) from leaving the old session to the end of the loading screen: every addon and the game itself
--   before  (/reload only) from there to this file: the game and the addons loaded before Essential
--   files / saved   Essential's own files / its SavedVariables
--   others  the addons loaded after Essential (its modules too), up to PLAYER_LOGIN;  slow = the ones over 10 ms
--   world   PLAYER_LOGIN to the end of the loading screen (every addon's login work and the game's)
--   hitch   frames over 50 ms in the first WATCH seconds after it, added up;  worst = the longest frame (none when you left sooner)
--   tags    Essential's own calls (FLT.SafeCall) in that time, most first;  peak = longest frame per addon (the game's profiler)
local _, FLT = ...
local clock = GetTimePreciseSec or GetTime or function() return 0 end
local start = clock()

local T = { MAX = 40, WATCH = 15 }
FLT.LoadTimes = T
local r, last = { slow = {} }, start
local perfMine, done
local function ms(a, b) return math.floor((b - a) * 1000 + 0.5) end
local function dbg() return T.Store and T.Store() or {} end -- (OneForAllDB.ess.debug: Ess/Debug.lua sets it)

function T.FilesDone() last = clock(); r.files = ms(start, last) end -- (Ess/LoadDone.lua, the last file)

local function top(list, n, fmt)
  table.sort(list, function(a, b) return a.ms > b.ms end)
  local out = {}
  for i = 1, math.min(n, #list) do out[i] = string.format(fmt or "%s %d ms", list[i].name, math.floor(list[i].ms + 0.5)) end
  return out
end
-- the longest frame each addon caused so far, when the game measures it
local function peaks()
  local P, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
  if not (P and P.GetAddOnMetric and E and E.PeakTime and C_AddOns and C_AddOns.GetNumAddOns) then return nil end
  local list = {}
  for i = 1, C_AddOns.GetNumAddOns() do
    local name = C_AddOns.GetAddOnInfo(i)
    if C_AddOns.IsAddOnLoaded(i) then
      local ok, v = pcall(P.GetAddOnMetric, name, E.PeakTime)
      if ok and type(v) == "number" and v >= 5 then list[#list + 1] = { name = name, ms = v } end
    end
  end
  return top(list, 10)
end

local f = CreateFrame("Frame")
local function finish(short)
  done = true
  f:SetScript("OnUpdate", nil)
  local P, tags = FLT.Perf, {}
  for tag, s in pairs(P and P.stats or {}) do if s.ms >= 1 then tags[#tags + 1] = { name = tag, ms = s.ms } end end
  r.tags, r.peak = top(tags, 8), peaks()
  if perfMine then P.on = false; P.stats = {} end
  if short then r.hitch, r.worst = nil, nil -- (left before WATCH seconds were over: not comparable)
  else r.hitch, r.worst = math.floor(r.hitch + 0.5), math.floor(r.worst + 0.5) end
  local d = dbg()
  d.logins = d.logins or {}
  table.insert(d.logins, 1, r)
  while #d.logins > T.MAX do table.remove(d.logins) end
end
local function watch()
  if r.hitch then return end
  local now = clock()
  r.world = r.login and ms(r.login, now); r.login = nil
  if r.kind == "reload" and T.left then r.total = ms(T.left, now) end
  r.hitch, r.worst = 0, 0
  local t, skip = 0, true
  f:SetScript("OnUpdate", function(_, e)
    if skip then skip = false; return end -- (the first frame still counts the loading screen)
    t = t + e
    if e > 0.05 then r.hitch = r.hitch + e * 1000 end
    if e * 1000 > r.worst then r.worst = e * 1000 end
    if t >= T.WATCH then finish() end
  end)
end

for _, ev in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "LOADING_SCREEN_DISABLED", "PLAYER_LOGOUT" }) do pcall(f.RegisterEvent, f, ev) end
f:SetScript("OnEvent", function(_, ev, a, b)
  local now = clock()
  if ev == "ADDON_LOADED" then
    if done or r.others then return end
    if a == "Essential" then
      r.saved = ms(last, now); T.loaded = now
      local d = dbg()
      T.left = d.leftAt; d.leftAt = nil
      -- Essential's own calls are timed until the login is over
      if FLT.Perf and not FLT.Perf.on then FLT.Perf.on = true; perfMine = true end
    elseif T.loaded and now - last >= 0.010 then r.slow[#r.slow + 1] = { name = a, ms = (now - last) * 1000 } end
    last = clock()
  elseif ev == "PLAYER_LOGIN" then
    r.others = T.loaded and ms(T.loaded, now) or 0
    r.slow = top(r.slow, 10)
    r.login = now
    r.at = date and date("%Y-%m-%d %H:%M:%S") or ""
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    r.build = meta and meta("Essential", "X-Build") or "?"
  elseif ev == "PLAYER_ENTERING_WORLD" then
    if r.kind then return end
    r.kind = b and "reload" or "login"
    -- (the clock runs on over a /reload; a reading that does not fit is left out)
    if r.kind == "reload" and T.left and start >= T.left and start - T.left < 600 then r.before = ms(T.left, start) else T.left = nil end
    if C_Timer and C_Timer.After then C_Timer.After(20, function() watch() end) end -- (no LOADING_SCREEN_DISABLED: later)
  elseif ev == "LOADING_SCREEN_DISABLED" then
    if r.kind then watch() end
  elseif ev == "PLAYER_LOGOUT" then
    dbg().leftAt = now
    -- a /reload within the first WATCH seconds: the load times count all the same (2026-12-23: three quick ones were lost)
    if not done and r.hitch then finish(true) end
    -- what was only switched on for the login does not stay in the performance report
    if not done and perfMine and FLT.Perf then FLT.Perf.on = false end
  end
end)

function T.Slash()
  local say, list = FLT.Msg or print, dbg().logins or {}
  local e = list[1]
  if not e then say(string.format("No login measured yet (ready %d s after the loading screen).", T.WATCH)); return end
  say(string.format("Last %s (%s, build %s):", e.kind, e.at, e.build)
    .. (e.total and string.format(" %.1f s in all, %.1f s of it before Essential,", e.total / 1000, (e.before or 0) / 1000) or ""))
  say(string.format("  Essential: files %d ms, saved data %d ms. Addons after it: %d ms. Login to the world: %d ms.", e.files or 0, e.saved or 0,
    e.others or 0, e.world or 0))
  say(string.format("  First %d s in the world: %d ms in slow frames, the longest %d ms.", T.WATCH, e.hitch or 0, e.worst or 0))
  if e.slow and #e.slow > 0 then say("  Slow to load: " .. table.concat(e.slow, ", ")) end
  if e.tags and #e.tags > 0 then say("  Essential's own work: " .. table.concat(e.tags, ", ")) end
  if e.peak and #e.peak > 0 then say("  Longest frame per addon: " .. table.concat(e.peak, ", ")) end
  say(string.format("  %d logins saved. A /reload is measured in full; compare builds with tools/login_times.py.", #list))
end
