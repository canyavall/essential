-- Essential: the group's damage, healing and deaths of a dungeon / raid run (2026-12-17, user: "store in the history of raids the
-- damage and healing of the party, the times death too"). The game's damage meter (C_DamageMeter) keeps one session per fight;
-- after each fight inside a run (UI/RunTracker.lua) that fight's numbers per player are added to the run:
--   c.meter = { dmg = { [name] = n }, heal = { [name] = n }, deaths = { [name] = n }, class = { [name] = "MAGE" }, secs = fight seconds,
--               last = the newest session counted }
-- The first fight a run sees counts only itself (older sessions are from before the run). Secret values (the game hides them in some
-- places) are left out. Shown in Dungeons & Raids > History (UI/RunHistory.lua).
-- 2026-12-22 (user: "distinguish boss damage and trash damage as 2 separates and the total damage"): a fight with a boss in it
-- (ENCOUNTER_START, a boss frame unit, or a boss of the run killed during it) also goes into c.meter.boss = { dmg, heal, secs };
-- trash = total - boss.
local _, FLT = ...

local M = {}
FLT.Ess.RunMeter = M
M.DELAY = 2 -- seconds after the fight, so the session is complete

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end

-- one session's numbers: { dmg, heal, deaths, class, secs } or nil without the API
function M.Read(id)
  local DM, E = _G.C_DamageMeter, _G.Enum
  if not (DM and DM.GetCombatSessionFromID and E and E.DamageMeterType) then return nil end
  local T = E.DamageMeterType
  local out = { dmg = {}, heal = {}, deaths = {}, class = {}, secs = 0 }
  for key, kind in pairs({ dmg = T.DamageDone, heal = T.HealingDone, deaths = T.Deaths }) do
    local ok, s = pcall(DM.GetCombatSessionFromID, id, kind)
    s = ok and plain(s)
    if type(s) == "table" then
      local d = plain(s.durationSeconds)
      if type(d) == "number" and d > out.secs then out.secs = d end
      local list = plain(s.combatSources)
      for _, src in ipairs(type(list) == "table" and list or {}) do
        local name, n = plain(src.name), plain(src.totalAmount)
        if key == "deaths" and type(n) ~= "number" then n = 1 end
        if type(name) == "string" and name ~= "" and type(n) == "number" and n > 0 then
          out[key][name] = (out[key][name] or 0) + n
          local cls = plain(src.classFilename)
          if type(cls) == "string" and cls ~= "" then out.class[name] = cls end
        end
      end
    end
  end
  return out
end

-- adds one session's numbers to run c (boss: it was a boss fight)
function M.Add(c, data, id, boss)
  local m = c.meter or { dmg = {}, heal = {}, deaths = {}, class = {}, secs = 0 }
  c.meter = m
  for _, key in ipairs({ "dmg", "heal", "deaths" }) do
    for name, n in pairs(data[key]) do m[key][name] = (m[key][name] or 0) + n end
  end
  if boss then
    local b = m.boss or { dmg = {}, heal = {}, secs = 0 }
    m.boss = b
    for _, key in ipairs({ "dmg", "heal" }) do
      for name, n in pairs(data[key]) do b[key][name] = (b[key][name] or 0) + n end
    end
    b.secs = (b.secs or 0) + (data.secs or 0)
  end
  for name, cls in pairs(data.class) do m.class[name] = cls end
  m.secs = (m.secs or 0) + (data.secs or 0)
  if id then m.last = id end -- (they come oldest first; after a reset of the meter the numbers start low again)
end

-- the sessions not counted yet for run c (the newest one only when it has none), oldest first
function M.NewSessions(c, sessions)
  local ids, hidden = {}, false
  for _, s in ipairs(type(sessions) == "table" and sessions or {}) do
    local id = plain(s.sessionID)
    if type(id) == "number" then ids[#ids + 1] = id else hidden = true end
  end
  table.sort(ids)
  local last = c.meter and c.meter.last
  if hidden and last and (ids[#ids] or 0) < last then return {} end -- (the newest ones have no readable number: that is no reset)
  -- (newest under the last counted: the meter was reset, its numbers start again)
  if not last or (ids[#ids] and ids[#ids] < last) then return ids[#ids] and { ids[#ids] } or {} end
  local out = {}
  for _, id in ipairs(ids) do if id > last then out[#out + 1] = id end end
  return out
end

-- boss: the fight that just ended had a boss (only the newest session gets it; older ones missed are trash); or a list, oldest first,
-- of the fights that ended since the last look, matched to the sessions from the newest back
function M.Collect(boss)
  local RT, DM = FLT.RunTracker, _G.C_DamageMeter
  local c = RT and RT.Current and RT.Current()
  if not (c and RT.active and DM and DM.GetAvailableCombatSessions) then return end
  local ok, sessions = pcall(DM.GetAvailableCombatSessions)
  if not ok then return end
  local ids = M.NewSessions(c, plain(sessions))
  local fights = type(boss) == "table" and boss or { boss }
  local older = #fights - #ids
  for i, id in ipairs(ids) do
    local data = M.Read(id)
    local hadBoss = fights[older + i]
    if i == 1 then for k = 1, older do hadBoss = hadBoss or fights[k] end end -- (fewer sessions than fights: joined in the first)
    if data then M.Add(c, data, id, hadBoss) end
  end
  -- the players' damage / healing of this run into the Roster (Ess/RunRoster.lua)
  local R = FLT.Ess.Roster
  if R then R.Scan(); R.Sync(c) end
end

-- a player's boss damage and trash damage of run c (trash = total - boss)
function M.Split(c, name)
  local m = c and c.meter
  if not m then return 0, 0 end
  local total = m.dmg[name] or 0
  local boss = m.boss and m.boss.dmg[name] or 0
  return boss, math.max(0, total - boss)
end
-- the rows for the History: { { name, class, dmg, bdmg, tdmg, heal, deaths } } by damage, then healing
function M.Rows(c)
  local m, out = c and c.meter, {}
  if not m then return out end
  local names = {}
  for _, key in ipairs({ "dmg", "heal", "deaths" }) do for name in pairs(m[key]) do names[name] = true end end
  for name in pairs(names) do
    local bd, td = M.Split(c, name)
    out[#out + 1] = { name = name, class = m.class[name], dmg = m.dmg[name] or 0, bdmg = bd, tdmg = td, heal = m.heal[name] or 0, deaths = m.deaths[name] or 0 }
  end
  table.sort(out, function(a, b)
    if a.dmg ~= b.dmg then return a.dmg > b.dmg end
    if a.heal ~= b.heal then return a.heal > b.heal end
    return a.name < b.name
  end)
  return out
end
-- 1234 -> "1.2k", 2500000 -> "2.5M"
function M.Short(n)
  if n >= 1e6 then return string.format("%.1fM", n / 1e6) end
  if n >= 1e3 then return string.format("%.1fk", n / 1e3) end
  return tostring(math.floor(n + 0.5))
end

-- is the fight going on a boss fight? Set by ENCOUNTER_START / a boss frame unit; at its end also when a boss of the run died
local bossFight, killsAtPull = false, 0
local function kills()
  local RT = FLT.RunTracker
  local c = RT and RT.Current and RT.Current()
  local n = 0
  for _ in pairs(c and c.kills or {}) do n = n + 1 end
  return n
end
local function bossUnit()
  if not UnitExists then return false end
  for i = 1, 5 do
    local ok, e = pcall(UnitExists, "boss" .. i)
    if ok and plain(e) then return true end
  end
  return false
end
-- the fight ended: collect its numbers once the session is complete. Pulled again before that: nothing is read while a session may
-- still be running, the end of the last fight collects them all
local fighting, ended, serial = false, {}, 0
local function collect()
  local list = ended
  ended = {}
  M.Collect(list)
end
function M.FightEnded()
  local boss = bossFight or kills() > killsAtPull
  bossFight, fighting = false, false
  ended[#ended + 1], serial = boss, serial + 1
  local mine = serial
  if C_Timer and C_Timer.After then
    C_Timer.After(M.DELAY, function() if not fighting and mine == serial then FLT.SafeCall("RunMeter", collect) end end)
  else collect() end
end
function M.FightStarted() fighting, bossFight, killsAtPull = true, bossUnit(), kills() end
function M.BossSeen() bossFight = true end

if CreateFrame then
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }) do
    pcall(f.RegisterEvent, f, e)
  end
  f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then M.FightStarted()
    elseif event == "ENCOUNTER_START" then M.BossSeen()
    elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then if bossUnit() then M.BossSeen() end
    else M.FightEnded() end
  end)
end
