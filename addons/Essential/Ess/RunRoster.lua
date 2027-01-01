-- Essential: the people of your dungeon and raid runs (2026-12-22, user: "remove the find instance ... What we will keep is scoring
-- people ... store the people on each raid, in our raid/dungeon module, so on each run, store who joined and we should be able to see
-- the people, the role, if we can, damage and healing ... a roster category in the dungeon-raid.
-- If any member is from guild ... a button in the guild name for each person where we can see the runs we did together").
-- Own code. The star ratings are gone (2026-12-25, user: "remove the rating and the whole system rating from the addon").
--   * per run (OneForAllCharDB.runs, UI/RunTracker.lua): c.roster = { [key] = { class, role, lvl, guid, guild = true } } - everyone
--     who was in your group inside the run (looked at when you come in, when the group changes and after each fight);
--   * account wide: OneForAllDB.people = { [key] = { class, guid, lvl, guild, note, last,
--       runs = { { t = run start, key = dungeon, by = your character, role, dmg, heal, deaths, done }, ... newest first } } }
--     so the runs together count over all your characters. Damage / healing / deaths from the run's meter (Ess/RunMeter.lua).
-- A key is "Firstname Surname" (Forever's player names, no realm; the link form "Firstname-Surname" is folded into it), like the
-- damage meter's names. Role: the one the group gave (UnitGroupRolesAssigned), else a guess from the meter
-- (healing above damage = healer).
local _, FLT = ...

local R = {}
FLT.Ess.Roster = R
R.MAX_RUNS = 60     -- run entries kept per person

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function now() return time() end

-- "Firstname Surname" from any form of a name, nil when it cannot be read
function R.Key(name)
  name = plain(name)
  if type(name) ~= "string" then return nil end
  name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if name == "" then return nil end
  if not name:find(" ", 1, true) then
    local first, surname = name:match("^([^%-]+)%-([^%-]+)$")
    if first then return first .. " " .. surname end
  end
  return name
end

function R.DB()
  if type(OneForAllDB) ~= "table" then OneForAllDB = {} end
  if type(OneForAllDB.people) ~= "table" then OneForAllDB.people = {} end
  return OneForAllDB.people
end
local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  for _, fn in ipairs(listeners) do FLT.SafeCall("RunRoster", fn) end
end
function R.Person(key, make)
  local db = R.DB()
  local p = key and db[key]
  if not p and make and key then p = { runs = {} }; db[key] = p end
  if p and type(p.runs) ~= "table" then p.runs = {} end
  return p
end

-- a group unit: { key, class, lvl, guid, role, guild } or nil while its name is not known
function R.ReadUnit(unit)
  local first, surname
  if UnitNameUnmodified then first, surname = UnitNameUnmodified(unit) else first, surname = UnitName(unit) end
  first, surname = plain(first), plain(surname)
  if type(first) ~= "string" or first == "" or first == UNKNOWNOBJECT then return nil end
  local key = R.Key((type(surname) == "string" and surname ~= "") and (first .. " " .. surname) or first)
  if not key then return nil end
  local _, class = UnitClass(unit)
  local lvl = plain(UnitLevel and UnitLevel(unit))
  local role = UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned(unit))
  local guild = UnitIsInMyGuild and plain(UnitIsInMyGuild(unit))
  return { key = key, class = plain(class), lvl = (type(lvl) == "number" and lvl > 0) and lvl or nil,
    guid = plain(UnitGUID and UnitGUID(unit)), role = (role == "TANK" or role == "HEALER" or role == "DAMAGER") and role or nil,
    guild = guild and true or nil }
end
function R.MyKey() local m = R.ReadUnit("player"); return m and m.key end
-- the other players of your group now
function R.Group()
  local out, raid = {}, IsInRaid and IsInRaid()
  local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  if n == 0 then return out end
  local me = R.MyKey()
  for i = 1, raid and n or n - 1 do
    local m = R.ReadUnit((raid and "raid" or "party") .. i)
    if m and m.key ~= me then out[#out + 1] = m end
  end
  return out
end

-- notes ----------------------------------------------------------------------------------------------------------------------
function R.SetNote(key, text)
  if not key then return end
  local p = R.Person(key, true)
  text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", "") or ""
  p.note = text ~= "" and text:sub(1, 200) or nil
  changed()
end
-- the ratings kept before 2026-12-25 go, and with them the players who were there only for one (no runs together, no note)
function R.DropRatings()
  OneForAllDB.peopleLFG = nil
  for key, p in pairs(R.DB()) do
    if type(p) == "table" and (p.rating or p.rt) then
      p.rating, p.rt = nil, nil
      if not p.note and #(type(p.runs) == "table" and p.runs or {}) == 0 then R.DB()[key] = nil end
    end
  end
end

-- runs -------------------------------------------------------------------------------------------------------------------------
-- a run's role of a player: the one the group gave, else a guess from the meter
function R.Role(c, key)
  local e = c and c.roster and c.roster[key]
  if e and e.role then return e.role, false end
  local m = c and c.meter
  local dmg, heal = m and m.dmg[key] or 0, m and m.heal[key] or 0
  if heal > 0 and heal > dmg then return "HEALER", true end
  if dmg > 0 then return "DAMAGER", true end
  return nil
end
-- the run's players: roster and the meter's players (a class known), you left out unless withMe (then your row has me = true)
-- { { key, class, role, guessed, dmg, bdmg, tdmg, heal, deaths, guild, me } } by damage, then healing (bdmg / tdmg: boss / trash damage)
function R.Rows(c, me, withMe)
  local out, seen = {}, {}
  if not c then return out end
  me = me or R.MyKey()
  local m = c.meter
  local function add(key, class)
    if not key or seen[key] or (key == me and not withMe) then return end
    seen[key] = true
    local e = c.roster and c.roster[key]
    local role, guessed = R.Role(c, key)
    local RM = FLT.Ess.RunMeter
    local bd, td = 0, m and m.dmg[key] or 0
    if RM and RM.Split then bd, td = RM.Split(c, key) end
    out[#out + 1] = { key = key, class = (e and e.class) or class, role = role, guessed = guessed, guild = e and e.guild,
      dmg = m and m.dmg[key] or 0, bdmg = bd, tdmg = td, heal = m and m.heal[key] or 0, deaths = m and m.deaths[key] or 0, me = key == me or nil }
  end
  for key, e in pairs(c.roster or {}) do add(key, e.class) end
  -- from the meter only real players: a creature that fought with you (Balnazzar's charmed adds) has no class
  for key, cls in pairs(m and m.class or {}) do if type(cls) == "string" and cls ~= "" then add(key, cls) end end
  table.sort(out, function(a, b)
    if a.dmg ~= b.dmg then return a.dmg > b.dmg end
    if a.heal ~= b.heal then return a.heal > b.heal end
    return a.key < b.key
  end)
  return out
end

local function myChar() return plain(UnitName and UnitName("player")) or "?" end
-- writes run c into the people it had (their entry of this run made or brought up to date)
function R.Sync(c, by)
  if not (c and c.t0) or c == (FLT.RunTracker and FLT.RunTracker.testRun) then return end
  by = by or myChar()
  local any = false
  for _, row in ipairs(R.Rows(c)) do
    local p = R.Person(row.key, true)
    local e = c.roster and c.roster[row.key]
    if row.class then p.class = row.class end
    if e then
      if e.guid then p.guid = e.guid end
      if e.lvl then p.lvl = e.lvl end
      if e.guild then p.guild = true end
    end
    local entry
    for _, r in ipairs(p.runs) do if r.t == c.t0 and r.by == by then entry = r; break end end
    if not entry then
      entry = { t = c.t0, by = by }
      table.insert(p.runs, 1, entry)
      table.sort(p.runs, function(a, b) return (a.t or 0) > (b.t or 0) end)
      for i = #p.runs, R.MAX_RUNS + 1, -1 do p.runs[i] = nil end
    end
    entry.key, entry.role, entry.guessed = c.key, row.role, row.guessed or nil
    entry.dmg, entry.heal, entry.deaths = row.dmg, row.heal, row.deaths
    entry.bdmg = (c.meter and c.meter.boss) and row.bdmg or nil -- boss damage, only from runs that know it
    entry.done = c.done and true or nil
    entry.secs = c.meter and c.meter.secs or nil
    p.last = math.max(p.last or 0, c.last or c.t0)
    any = true
  end
  if any then changed() end
end
-- a run deleted in History: its entries go too
function R.Forget(c, by)
  if not (c and c.t0) then return end
  by = by or myChar()
  for _, p in pairs(R.DB()) do
    if type(p) == "table" and type(p.runs) == "table" then
      for i = #p.runs, 1, -1 do if p.runs[i].t == c.t0 and p.runs[i].by == by then table.remove(p.runs, i) end end
    end
  end
  changed()
end

-- the runs from before the Roster (their meter names the players): into the people once per character
function R.Backfill()
  local RT = FLT.RunTracker
  if type(OneForAllCharDB) ~= "table" or OneForAllCharDB.rosterFilled or not (RT and RT.Runs) then return 0 end
  local n = 0
  for _, c in ipairs(RT.Runs() or {}) do
    if c.meter or c.roster then R.Sync(c); n = n + 1 end
  end
  OneForAllCharDB.rosterFilled = true
  return n
end

-- the group now goes into the open run (only inside it)
function R.Scan()
  local RT = FLT.RunTracker
  local c = RT and RT.active and RT.Current and RT.Current()
  if not c or c == RT.testRun then return end
  c.roster = type(c.roster) == "table" and c.roster or {}
  for _, m in ipairs(R.Group()) do
    local e = c.roster[m.key]
    if not e then e = { t = now() }; c.roster[m.key] = e end
    e.class, e.guid = m.class or e.class, m.guid or e.guid
    e.lvl, e.role, e.guild = m.lvl or e.lvl, m.role or e.role, m.guild or e.guild
  end
  if next(c.roster) then R.Sync(c) end
end

-- the list for the Roster: { { key, p, n = runs together, last } } (filter: text in the name / class / note; only = "guild")
function R.List(text, only)
  local out = {}
  text = type(text) == "string" and text:lower() or ""
  for key, p in pairs(R.DB()) do
    if type(p) == "table" and type(key) == "string" then
      local ok = only ~= "guild" or p.guild
      if ok and text ~= "" then
        ok = key:lower():find(text, 1, true) or (p.class and p.class:lower():find(text, 1, true))
          or (p.note and p.note:lower():find(text, 1, true))
      end
      if ok and (#(p.runs or {}) > 0 or p.note) then
        out[#out + 1] = { key = key, p = p, n = #(p.runs or {}), last = p.last or 0 }
      end
    end
  end
  table.sort(out, function(a, b) if a.last ~= b.last then return a.last > b.last end return a.key < b.key end)
  return out
end
-- opens Dungeons & Raids > Roster on that player
function R.Open(key)
  if FLT.OpenPanel then FLT:OpenPanel("dungeons") end
  if R.ShowRoster then R.ShowRoster(key) end
end

-- events: the group (and the run) after a change, a fight, a zone change; a little later so names and roles are known
if CreateFrame then
  local due = false
  local function later()
    if due then return end
    due = true
    local function go() due = false; FLT.SafeCall("Roster", R.Scan) end
    if C_Timer and C_Timer.After then C_Timer.After(1, go) else go() end
  end
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_ROLES_ASSIGNED" }) do
    pcall(f.RegisterEvent, f, e)
  end
  pcall(f.RegisterEvent, f, "PLAYER_LOGIN")
  f:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_LOGIN" then FLT.SafeCall("Roster", R.DropRatings); FLT.SafeCall("Roster", R.Backfill) end
    later()
  end)
end
