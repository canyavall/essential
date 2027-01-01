-- Essential: every Lua error (any addon) saved with its stack into OneForAllDB.ess.debug.errors, so they can be read
-- from the SavedVariables file after a /reload or logout. The game's own handler still runs after ours.
-- /ess errors: how many and the newest; /ess errors clear.
local _, FLT = ...

local D = {}
FLT.Ess.Debug = D
D.MAX = 50

if FLT.LoadTimes then FLT.LoadTimes.Store = function() return FLT.Ess.Sub("debug") end end

function D.Log() return FLT.Ess.Sub("debug", {}).errors end

-- one error: same message + first stack line counts up instead of a new entry (newest first)
function D.Add(err, stack)
  local dbg = FLT.Ess.Sub("debug", {})
  dbg.errors = dbg.errors or {}
  local list = dbg.errors
  err = tostring(err)
  stack = tostring(stack or ""):sub(1, 1500)
  local now = date and date("%Y-%m-%d %H:%M:%S") or ""
  for i, e in ipairs(list) do
    if e.msg == err then
      e.n, e.last = e.n + 1, now
      table.remove(list, i); table.insert(list, 1, e)
      return e
    end
  end
  local e = { msg = err, stack = stack, n = 1, first = now, last = now }
  table.insert(list, 1, e)
  while #list > D.MAX do table.remove(list) end
  return e
end

local busy
local function handler(prev)
  return function(err, ...)
    if not busy then
      busy = true
      pcall(D.Add, err, debugstack and debugstack(3, 12, 0))
      busy = false
    end
    if prev then return prev(err, ...) end
  end
end

function D.Install()
  if D.installed or not (seterrorhandler and geterrorhandler) then return end
  D.installed = true
  seterrorhandler(handler(geterrorhandler()))
end

function D.Slash(rest)
  local dbg = FLT.Ess.Sub("debug", {})
  local say = FLT.Msg or print
  if rest == "clear" then dbg.errors = {}; say("Errors cleared."); return end
  local list = dbg.errors or {}
  if #list == 0 then say("No Lua errors saved."); return end
  say(string.format("%d different Lua errors saved. Newest (%dx, %s):", #list, list[1].n, list[1].last))
  say(list[1].msg)
end

D.Install()

-- "... has been blocked from an action only available to the Blizzard UI": no Lua error, so the handler never sees it (2026-12-24)
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("ADDON_ACTION_BLOCKED"); ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
  ev:SetScript("OnEvent", function(_, e, addon, func)
    pcall(D.Add, string.format("%s: %s called %s%s", e, tostring(addon), tostring(func),
      InCombatLockdown and InCombatLockdown() and " (in combat)" or ""), debugstack and debugstack(3, 12, 0))
  end)
end

-- Esc blocked (2027-01-01, taint log: "(for generator)" in Blizzard_GameMenuEsc's TryHandleGameMenuEsc): its list of handlers is
-- tainted when a Blizzard window that registers one (Professions, Calendar, TimeManager ...) loads while addon code runs. Every
-- registration after the login is kept with its stack, so the path that loaded it shows in /ess errors and the SavedVariables.
-- (hooked when Essential loads, not at the login: 2027-01-01 the list was already tainted before it - a window loaded while the
-- addons themselves were loading)
local early = {}
if type(RegisterGameMenuEscHandler) == "function" and hooksecurefunc then
  hooksecurefunc("RegisterGameMenuEscHandler", function()
    local stack = debugstack and debugstack(2, 30, 0) or ""
    local who
    for a in stack:gmatch("AddOns/(Blizzard_[%w_]+)/") do if a ~= "Blizzard_GameMenuEsc" then who = a; break end end
    local msg = "Esc handler registered after Essential loaded by " .. tostring(who or "?")
      .. (stack:find("AddOns/Essential") and " (Essential in the stack)" or "") .. (IsLoggedIn and IsLoggedIn() and "" or " (before login)")
    if early then early[#early + 1] = { msg, stack } else pcall(D.Add, msg, stack) end
  end)
  -- (before the saved data is loaded, D.Add would write into a table the game replaces: kept until the login)
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function()
    local list = early
    early = nil
    for _, e in ipairs(list or {}) do pcall(D.Add, e[1], e[2]) end
  end)
end

-- The game's globals that Essential wrote (issecurevariable), leaving out our own names: a Blizzard window loaded from our code
-- leaves its globals marked as ours (2027-01-01, Esc still blocked, no late Esc registration seen). Saved in ess.debug.taint,
-- 10 s after the login and whenever an action is forbidden.
local OWN = { "^OneForAll", "^Essential", "^Ess", "^FLT", "^BINDING_", "^SLASH_", "^OFA", "^Forever", "^StaticPopupDialogs$" }
function D.TaintScan(why)
  if not issecurevariable then return end
  local out = {}
  for k in pairs(_G) do
    if type(k) == "string" then
      local ok, secure, by = pcall(issecurevariable, k)
      if ok and not secure and by == "Essential" then
        local own = false
        for _, p in ipairs(OWN) do own = own or k:find(p) ~= nil end
        if not own then out[#out + 1] = k end
      end
    end
  end
  table.sort(out)
  while #out > 400 do table.remove(out) end
  FLT.Ess.Sub("debug", {}).taint = { at = date and date("%Y-%m-%d %H:%M:%S") or "", why = why, n = #out, names = out }
  return out
end
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
  ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then
      if C_Timer and C_Timer.After then C_Timer.After(10, function() pcall(D.TaintScan, "login") end) end
    else pcall(D.TaintScan, "forbidden") end
  end)
end

-- Performance log (2026-12-21, user: "set logs to investigate if there are performance issues or bottlenecks"). /ess perf on:
-- every FLT.SafeCall (the event handlers, timers and ticks of the core and the modules, ~140 places) is timed per tag; a call over
-- Perf.SLOW ms goes into a list with the time and whether you were in combat. On stays on over /reload, so the login is measured
-- too. /ess perf: the report in the chat, also saved in OneForAllDB.ess.debug.perf (readable in the SavedVariables file after a
-- /reload or logout, like the errors). /ess perf reset, /ess perf off. Off it costs one check per call.
local Perf = { on = false, stats = {}, SLOW = 20, MAX_SLOW = 100 }
FLT.Perf = Perf
local since = time and time() or 0
local PERF_DEFAULTS = { on = false }
local function settings() return FLT.Ess.Sub("perf", PERF_DEFAULTS) end
function Perf.Add(tag, ms)
  tag = tostring(tag)
  local s = Perf.stats[tag]
  if not s then s = { n = 0, ms = 0, max = 0 }; Perf.stats[tag] = s end
  s.n, s.ms = s.n + 1, s.ms + ms
  if ms > s.max then s.max = ms end
  if ms >= Perf.SLOW then
    local dbg = FLT.Ess.Sub("debug")
    dbg.slow = dbg.slow or {}
    table.insert(dbg.slow, 1, { tag = tag, ms = math.floor(ms + 0.5), at = date and date("%Y-%m-%d %H:%M:%S") or "",
      combat = (InCombatLockdown and InCombatLockdown()) and true or nil })
    while #dbg.slow > Perf.MAX_SLOW do table.remove(dbg.slow) end
  end
end
function Perf.Reset()
  Perf.stats = {}; since = time and time() or 0
  FLT.Ess.Sub("debug").slow = nil
end
function Perf.Set(on)
  -- (2026-12-21: off kept nothing of the session - the report is saved first)
  if Perf.on and not on then pcall(Perf.Report) end
  Perf.on = on and true or false
  settings().on = Perf.on
  if Perf.on then Perf.Reset() end
end
-- memory of Essential and every module that is loaded, KB, most first
local function memory()
  local out = {}
  if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return out end
  pcall(UpdateAddOnMemoryUsage)
  local num = (C_AddOns and C_AddOns.GetNumAddOns or GetNumAddOns or function() return 0 end)()
  for i = 1, num do
    local name = (C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo)(i)
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(i)) or (IsAddOnLoaded and IsAddOnLoaded(i))
    if type(name) == "string" and name:find("^Essential") and loaded then
      local ok, kb = pcall(GetAddOnMemoryUsage, name)
      if ok and kb then out[#out + 1] = { name = name, kb = math.floor(kb) } end
    end
  end
  table.sort(out, function(a, b) return a.kb > b.kb end)
  return out
end
-- the report, also saved: { since, seconds, rows = { "tag calls total avg max" }, slow = n, memory = { "name KB" } }
function Perf.Report()
  local rows = {}
  for tag, s in pairs(Perf.stats) do rows[#rows + 1] = { tag = tag, n = s.n, ms = s.ms, max = s.max } end
  table.sort(rows, function(a, b) return a.ms > b.ms end)
  local now = time and time() or 0
  local r = { since = date and date("%Y-%m-%d %H:%M:%S", since) or "", seconds = now - since, rows = {}, memory = {} }
  for i = 1, math.min(25, #rows) do
    local e = rows[i]
    r.rows[i] = string.format("%-24s %6d calls  %8.1f ms  avg %6.2f  max %6.1f", e.tag, e.n, e.ms, e.ms / e.n, e.max)
  end
  for _, m in ipairs(memory()) do r.memory[#r.memory + 1] = string.format("%s %d KB", m.name, m.kb) end
  local dbg = FLT.Ess.Sub("debug")
  r.slow = dbg.slow and #dbg.slow or 0
  dbg.perf = r
  return r
end
-- /ess perf mem (2026-12-21): the game counts garbage not collected yet as the addon's memory, so "Essential 104 MB" says
-- little. Memory before and after a full collect: what stays is what the addon really keeps. (The collect itself takes a
-- moment - only on this command.) Saved in ess.debug.mem.
function Perf.Memory()
  local before = {}
  for _, m in ipairs(memory()) do before[m.name] = m.kb end
  local t0 = debugprofilestop and debugprofilestop()
  collectgarbage("collect")
  local ms = t0 and (debugprofilestop() - t0) or 0
  local r = { at = date and date("%Y-%m-%d %H:%M:%S") or "", collectMs = math.floor(ms + 0.5), rows = {} }
  for _, m in ipairs(memory()) do
    local b = before[m.name] or m.kb
    r.rows[#r.rows + 1] = string.format("%-24s %8d KB counted  %8d KB kept  (%d KB garbage)", m.name, b, m.kb, math.max(0, b - m.kb))
  end
  FLT.Ess.Sub("debug").mem = r
  return r
end
function Perf.Slash(rest)
  local say = FLT.Msg or print
  if rest == "mem" then
    local r = Perf.Memory()
    say(string.format("Memory before / after a full garbage collect (took %d ms):", r.collectMs))
    for _, line in ipairs(r.rows) do say("  " .. line) end
    return
  end
  if rest == "on" then Perf.Set(true); say("Performance log on: Essential times its event handlers and timers. /ess perf shows the report."); return end
  if rest == "off" then Perf.Set(false); say("Performance log off."); return end
  if rest == "reset" then Perf.Reset(); say("Performance log reset."); return end
  if not Perf.on then say("Performance log is off. /ess perf on starts it (it stays on over /reload).") end
  local r = Perf.Report()
  say(string.format("Performance since %s (%d s), most time first:", r.since, r.seconds))
  for i = 1, math.min(10, #r.rows) do say("  " .. r.rows[i]) end
  if #r.rows == 0 then say("  nothing measured yet") end
  say(string.format("Calls over %d ms: %d (saved with the time and combat state).", Perf.SLOW, r.slow))
  if #r.memory > 0 then say("Memory: " .. table.concat(r.memory, ", ")) end
  if FLT.Profiler and FLT.Profiler.on then say("The game's script profiling is on: /ess cpu lists the functions too.") end
  say("/ess perf mem: memory kept vs. garbage. Offline (no game): python tools/bench.py")
  say("All of it is saved in the SavedVariables (Essential.lua, ess.debug.perf) after a /reload or logout.")
end
do -- on again after a /reload when it was on; the report saved at logout
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("PLAYER_LOGOUT")
  ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then
      if settings().on then Perf.on = true end
    elseif Perf.on then pcall(Perf.Report) end
  end)
end
