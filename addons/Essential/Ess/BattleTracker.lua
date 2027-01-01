-- Essential: the battleground tracker (2026-12-23, user: "in pvp battlegrounds, I want you to show the dialog we use for gathering
-- and show the reputation and honor gained"). The gathering tracker's window (Ess/TrackerWindow.lua): one row per reputation that
-- changed, foot with time, honor and honor per hour. It opens on entering a battleground and stays STAY seconds after leaving, so the
-- final score can be read. Switch: Settings > Modules > Dungeon tracker.
--   honor: the honor currency now against the one at the start; where the game does not tell it, the honor lines of the chat added up
--   reputation: every faction's standing now against the one at the start
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local TW = FLT.Ess.TrackerWindow

local B = { STAY = 180, RESUME = 600, MAX_ROWS = 6 }
FLT.Ess.BattleTracker = B
local HONOR = 1901 -- the honor currency of the Forever client
-- the battlegrounds' own factions (UI/Reputation.lua "forces"): counted from 0 when you had not met them at the start
local BG_FACTIONS = { 509, 730, 890, 2799, 510, 729, 889, 2798 }

local DEFAULTS = { enabled = true }
function B.Settings() return FLT.Ess.Sub("battleTracker", DEFAULTS) end

local function num(v) if type(v) == "number" and not FLT.IsSecret(v) then return v end end

function B.HonorTotal()
  if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
    local ok, i = pcall(C_CurrencyInfo.GetCurrencyInfo, HONOR)
    local q = ok and type(i) == "table" and num(i.quantity)
    if q then return q end
  end
  local ok, q = pcall(function() return GetHonorCurrency and GetHonorCurrency() end)
  return ok and num(q) or nil
end

-- { [faction id] = { v = standing in points over all ranks, name, st = rank 1-8, at = points in the rank, of = its size } }
function B.Standings()
  local out = {}
  local CR = type(C_Reputation) == "table" and C_Reputation or {}
  local function add(f, id)
    if type(f) ~= "table" then return end
    id = num(f.factionID) or id
    local v, name = num(f.currentStanding), FLT.Str(f.name)
    if not (id and v and name) or id == 0 or (f.isHeader and not f.isHeaderWithRep) then return end
    local lo, hi = num(f.currentReactionThreshold) or 0, num(f.nextReactionThreshold) or 0
    out[id] = { v = v, name = name, st = num(f.reaction), at = v - lo, of = hi - lo }
  end
  if CR.GetFactionDataByIndex and CR.GetNumFactions then
    for i = 1, num(CR.GetNumFactions()) or 0 do add(CR.GetFactionDataByIndex(i)) end
  end
  if CR.GetFactionDataByID then -- (a group folded in the game's window is not in the list)
    for _, id in ipairs(BG_FACTIONS) do if not out[id] then add(CR.GetFactionDataByID(id), id) end end
  end
  return out
end

-- the honor in a line of the chat: "X dies, honorable kill Rank: Y (Estimated Honor Points: 12)", "You have been awarded 198 honor."
-- returns honor, true for a kill
local patterns = {}
local function match(key, text)
  local p = patterns[key]
  if p == nil then
    local fmt = FLT.Str(_G[key])
    if fmt then
      local order = {}
      p = fmt:gsub("%%(%d?)%$?[%d%.]*([sdf])", function(pos, kind) order[#order + 1] = tonumber(pos) or #order + 1; return kind == "s" and "\1" or "\2" end)
      p = p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\1", "(.-)"):gsub("\2", "([%%d%%.,]+)")
      p = { "^" .. p .. "$", order }
    end
    patterns[key] = p or false
  end
  if not p then return nil end
  local got = { text:match(p[1]) }
  if #got == 0 then return nil end
  -- the honor is the last argument, wherever the language puts it
  local best, bi
  for i, pos in ipairs(p[2]) do if not bi or pos > bi then best, bi = got[i], pos end end
  return tonumber(((best or ""):gsub("[,%.]", "")))
end
function B.HonorIn(text)
  text = FLT.Str(text)
  if not text then return nil end
  local n = match("COMBATLOG_HONORGAIN", text)
  if n then return n, true end
  n = match("COMBATLOG_HONORAWARD", text)
  if n then return n, false end
  if text:match("^%s*$") then return nil end
  return tonumber((text:match(".*%f[%d](%d+)"))) or 0, false -- (a line this client words another way: its last number)
end

-- the run -----------------------------------------------------------------------------------------------------------------
-- saved (a /reload in the battleground goes on counting):
-- { map, zone, guid = whose run, start, last, out = time you left, honor0, chat = honor seen in chat, kills, rep0 = { [id] = v }, rep = { [id] = row } }
function B.Current() return B.Settings().run end

local function where()
  if not (IsInInstance and select(2, IsInInstance()) == "pvp") then return nil end
  local name, _, _, _, _, _, _, map = GetInstanceInfo()
  return num(map) or 0, FLT.Str(name) or (GetRealZoneText and FLT.Str(GetRealZoneText())) or "?"
end

function B.Read()
  local r = B.Current()
  if not r or (r.out and time() - r.out > 10) then return end
  local now = B.HonorTotal()
  if now then r.honor0 = r.honor0 or now; r.honor = now - r.honor0 end
  local all = B.Standings()
  if next(all) then
    if not r.rep0 then
      r.rep0 = {}
      for id, f in pairs(all) do r.rep0[id] = f.v end
      for _, id in ipairs(BG_FACTIONS) do r.rep0[id] = r.rep0[id] or 0 end
    end
    for id, f in pairs(all) do
      local from = r.rep0[id]
      if not from then r.rep0[id] = f.v
      elseif f.v ~= from then r.rep[id] = { id = id, name = f.name, gain = f.v - from, st = f.st, at = f.at, of = f.of }
      else r.rep[id] = nil end
    end
  end
  if not r.out then r.last = time() end
end

-- the settings are the account's: a run of another character, or one left open at a logout long ago, is dropped unread (its
-- standings at the start say nothing about now). going: this session has seen the run, however quiet the battleground is
local going
function B.Enter()
  local s, map, zone = B.Settings(), where()
  local guid = UnitGUID and FLT.Str(UnitGUID("player"))
  local r = s.run
  if r and (guid and r.guid ~= guid or not r.out and r ~= going and time() - (r.last or 0) >= B.RESUME) then r, s.run = nil, nil end
  if not map then
    if r and not r.out then B.Read(); r.out = time() end
    return
  end
  if not (r and not r.out and r.map == map and time() - (r.last or 0) < B.RESUME) then
    s.run = { map = map, zone = zone, guid = guid, start = time(), last = time(), chat = 0, kills = 0, rep = {} }
  end
  going = s.run
  B.Read()
end

-- { secs, honor, perHour, kills, rows = { by gain } }
function B.Summary(r, now)
  local secs = math.max(1, (r.out or now or time()) - r.start)
  -- (the currency at its cap, or not told: the chat's sum)
  local honor = (r.honor and r.honor > 0) and r.honor or r.chat or 0
  local rows = {}
  for _, f in pairs(r.rep) do rows[#rows + 1] = f end
  table.sort(rows, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.name < b.name end)
  return { secs = secs, honor = honor, perHour = honor * 3600 / math.max(60, secs), kills = r.kills or 0, rows = rows }
end

-- the window --------------------------------------------------------------------------------------------------------------
local frame, holder = nil, {}
local function big(n) n = math.floor(n + 0.5); return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
local function standing(st) return st and _G["FACTION_STANDING_LABEL" .. st] or "" end

local function build()
  frame = TW.New({ name = "EssentialBattleTracker", place = { -500, -220 }, settings = B.Settings, foot = { "Time", "Honor", "Per hour" },
    onClose = function() local r = B.Current(); if r then r.closed = true end; B.Update() end,
    closeTip = L["Hide until the next battleground"], closeNote = L["Switch it off in Settings > Modules > Dungeon tracker."],
    rowTip = function(r)
      local f = r.f
      if r.obj then
        GameTooltip:AddLine(r.obj[1], 1, 0.82, 0.2)
        GameTooltip:AddLine(L["The reputation these really gave you this battle (the lines that came with them)."], 0.85, 0.85, 0.85, true)
        return
      end
      if not f then return false end
      GameTooltip:AddLine(f.name, 1, 0.82, 0.2)
      GameTooltip:AddLine(standing(f.st) .. (f.of and f.of > 0 and ("  " .. big(f.at) .. " / " .. big(f.of)) or ""), 0.85, 0.85, 0.85)
    end })
end

function B.Paint(r)
  if not frame then build() end
  local sum = B.Summary(r)
  local side = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "Horde" or "Alliance"
  frame.icon:SetTexture("Interface\\Icons\\INV_BannerPVP_0" .. (side == "Horde" and 1 or 2))
  frame.title:SetText(r.zone)
  frame.sub:SetText(string.format(sum.kills == 1 and L["%d honorable kill"] or L["%d honorable kills"], sum.kills)
    .. (r.out and ("  ·  " .. L["finished"]) or ""))
  local shown = math.min(#sum.rows, B.MAX_ROWS)
  for i = 1, shown do
    local f, row = sum.rows[i], frame.Row(i)
    row.f = f
    row.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02")
    row.name:SetText(f.name)
    row.qty:SetText((f.gain > 0 and "+" or "") .. big(f.gain))
    row.val:SetText(standing(f.st))
    row.obj = nil
  end
  -- Alterac Valley: what your side took and what it gave you, recorded (user 2027-01-01: "record what we kill and what we get ...
  -- place this info ... in the other one")
  local BT = FLT.Ess.BattleTimers
  local o = not r.out and BT and BT.Objectives and BT.Objectives()
  local n = shown
  if o then
    for _, p in ipairs({ { L["Towers and bunkers destroyed"], o.tower, 4, "Interface\\Icons\\INV_BannerPVP_0" .. (side == "Horde" and 1 or 2) },
        { L["Graveyards taken"], o.gy, nil, "Interface\\Icons\\Spell_Holy_Resurrection" },
        { L["Mines, captains, kills and more"], o.other, nil, "Interface\\Icons\\Ability_DualWield" } }) do
      n = n + 1
      local row = frame.Row(n)
      row.f, row.obj = nil, p
      row.icon:SetTexture(p[4])
      row.name:SetText(p[1])
      row.qty:SetText(p[2].n and (p[3] and p[2].n .. "/" .. p[3] or tostring(p[2].n)) or "")
      row.val:SetText((p[2].rep > 0 and "|cff66e070+" or "|cff808080+") .. big(p[2].rep) .. "|r")
    end
  end
  frame.Finish(n, n == 0 and L["No reputation gained yet"] or nil)
  frame.cells[1]:SetText(TW.Clock(sum.secs))
  frame.cells[2]:SetText(big(sum.honor))
  frame.cells[3]:SetText(big(sum.perHour))
end

function B.Wanted()
  local r = B.Current()
  if not r or r.closed or not B.Settings().enabled or (r.out and time() - r.out > B.STAY) then return nil end
  return r
end
function B.Update()
  local r = B.Wanted()
  if r then B.Paint(r) end
  TW.Run(holder, frame, r ~= nil, "BattleTracker", B.Update)
end

-- events: the chat and reputation ones only inside a battleground
local ev = CreateFrame("Frame")
local EVENTS = { "CHAT_MSG_COMBAT_HONOR_GAIN", "UPDATE_FACTION", "CURRENCY_DISPLAY_UPDATE" }
local pending
function B.OnEvent(event, ...)
  if event == "PLAYER_ENTERING_WORLD" then
    B.Enter()
    local r = B.Current()
    for _, e in ipairs(EVENTS) do pcall(r and not r.out and ev.RegisterEvent or ev.UnregisterEvent, ev, e) end
    B.Update()
    return
  end
  local r = B.Current()
  if not r or r.out then return end
  if event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
    local n, kill = B.HonorIn((...))
    if n then r.chat = r.chat + n; if kill then r.kills = r.kills + 1 end end
  end
  -- (many come at once: one look at the standings)
  if pending then return end
  pending = true
  local function read() pending = nil; B.Read(); B.Update() end
  if C_Timer and C_Timer.After then C_Timer.After(0.3, function() FLT.SafeCall("BattleTracker", read) end) else read() end
end
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event, ...) FLT.SafeCall("BattleTracker", B.OnEvent, event, ...) end)
B._frame = function() return frame end -- (tests)
