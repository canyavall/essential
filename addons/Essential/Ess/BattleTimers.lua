-- Essential: battleground timers (2026-12-24, user: "I like the battleground timers, this one is good"): bases being taken, flags on
-- their way back, the gates, the spirit healer, the score and when it ends; outside, how long you have been in the queue and how long
-- you can still enter. The game tells no capture time: it is counted from the moment a base changes its picture on the map.
-- Chat between players is blocked in battlegrounds, so a base already under attack when you come in has no known time ("?").
-- Numbers (client data 1.60.1 and measurements published by players, 2026-12-24): base 61 s in Arathi Basin, 60 s in the Darkspear
-- Islands, 301 s in Alterac Valley. The flag's return in Warsong Gulch is told differently everywhere: T.Learn measures it.
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local TW = FLT.Ess.TrackerWindow
local T = { MAX_ROWS = 10 }
FLT.Ess.BattleTimers = T

local DEFAULTS = { enabled = true, queue = true }
function T.Settings() return FLT.Ess.Sub("battleTimers", DEFAULTS) end

local function num(v) if type(v) == "number" and not FLT.IsSecret(v) then return v end end
local function call(fn, ...) if type(fn) ~= "function" then return nil end local ok, a, b = pcall(fn, ...); if ok then return a, b end end

-- picture number -> { base, side, state }; side: A / H, nil = nobody; taking: under attack by that side
local BASES = { N"Gold Mine", N"Lumber Mill", N"Blacksmith", N"Farm", N"Stables" }
local function set(t, first, name)
  t[first] = { name }; t[first + 1] = { name, "A", true }; t[first + 2] = { name, "A" }; t[first + 3] = { name, "H", true }; t[first + 4] = { name, "H" }
end
local AB = {}
for i, name in ipairs(BASES) do set(AB, 11 + i * 5, name) end -- 16, 21, 26, 31, 36
local DS = {}
set(DS, 31, N"Camp")
for name, p in pairs({ [N"Ruins"] = { 217, 218, 215, 219, 216 }, [N"Abandoned Tower"] = { 150, 152, 151, 154, 153 }, [N"Shipwreck Cove"] = { 145, 147, 146, 149, 148 } }) do
  DS[p[1]] = { name }; DS[p[2]] = { name, "A", true }; DS[p[3]] = { name, "A" }; DS[p[4]] = { name, "H", true }; DS[p[5]] = { name, "H" }
end
-- Alterac Valley by the point's own ID: { taken by the Alliance, by the Horde, destroyed }
local AV = {}
for name, p in pairs({
  [N"Dun Baldar North Bunker"] = { 1353, 1354 }, [N"Dun Baldar South Bunker"] = { 1356, 1357 }, [N"Icewing Bunker"] = { 1381, 1382 },
  [N"Stonehearth Bunker"] = { 1390, 1391 }, [N"Iceblood Tower"] = { 1379, 1378 }, [N"Tower Point"] = { 1407, 1406 },
  [N"West Frostwolf Tower"] = { 1530, 1529 }, [N"East Frostwolf Tower"] = { 1363, 1364 }, [N"Stormpike Aid Station"] = { 1396, 1397 },
  [N"Stormpike Graveyard"] = { 1399, 1400 }, [N"Stonehearth Graveyard"] = { 1393, 1394 }, [N"Snowfall Graveyard"] = { 1388, 1387 },
  [N"Iceblood Graveyard"] = { 1375, 1376 }, [N"Frostwolf Graveyard"] = { 1369, 1370 }, [N"Frostwolf Relief Hut"] = { 1373, 1372 },
}) do AV[p[1]] = { name, "A", true }; AV[p[2]] = { name, "H", true } end
local TOWER = { ["Dun Baldar North Bunker"] = true, ["Dun Baldar South Bunker"] = true, ["Icewing Bunker"] = true, ["Stonehearth Bunker"] = true,
  ["Iceblood Tower"] = true, ["Tower Point"] = true, ["West Frostwolf Tower"] = true, ["East Frostwolf Tower"] = true }
-- Alterac Valley's reputation (Stormpike Guard / Frostwolf Clan) for each objective on WoW Forever (2027-01-01, user: "the repu each
-- thing gives"; Icy Veins' WoW Forever AV reputation guide: towers, graveyards and mines raised, the General cut in patch 71139).
-- What you really got is counted from the game's reputation lines (cur.earned). { name, rep each, key, how many there are for
-- your side (4 enemy towers, 2 mines, 1 captain, 1 general; graveyards change hands again and again) } (user: "set the number")
local AV_REP = { { N"Tower or bunker destroyed", 100, "tower", 4 }, { N"Graveyard taken", 100, "gy" }, { N"Mine taken", 100, "mine", 2 },
  { N"Captain killed", 125, "captain", 1 }, { N"General killed", 389, "general", 1 }, { N"Commander or lieutenant killed", 12, "cmd" } }
T.AV_REP = AV_REP
local REP_ICON = { A = "Interface\\Icons\\INV_Jewelry_StormPikeInsignia_01", H = "Interface\\Icons\\INV_Jewelry_FrostwolfTrinket_01" }

-- instance ID -> its rules; rate[n] = points a second with n bases
local RULES = {
  [529] = { map = 1461, take = 61, pictures = AB, score = 7467, rate = { 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 } },
  [2997] = { map = 2524, take = 60, pictures = DS, score = 7467, rate = { 1, 1.5, 2, 25 }, jump = 70, flag = 23 },
  [30] = { map = 1459, take = 301, ids = AV, rep = 100 }, -- rep: what a base taken by your side gives
  [489] = { map = 1460, flags = { A = 1891, H = 1892 }, flag = 12, drop = 12 },
}
T.RULES = RULES

local cur -- the battleground we are in: { rules, zone, timers = { [key] = { name, side, icon, till } }, bases, score, seen }
function T.Current() return cur end
local queue = {}
local SIDE = { A = "|cff4da6ff", H = "|cffff5040" }
local BAR = { A = { 0.15, 0.42, 0.85 }, H = { 0.80, 0.18, 0.14 }, none = { 0.62, 0.48, 0.20 } } -- the bar behind a timer
local FLAG, HOURGLASS, SWORDS, GHOST = "Interface\\Icons\\INV_BannerPVP_02", "Interface\\Icons\\INV_Misc_PocketWatch_01",
  "Interface\\Icons\\Ability_DualWield", "Interface\\Icons\\Spell_Holy_Resurrection"
local BANNER = { A = "Interface\\Icons\\INV_BannerPVP_02", H = "Interface\\Icons\\INV_BannerPVP_01" }

-- total: how long it takes from its beginning (sec, unless it is already on its way)
local function start(key, name, side, icon, sec, total)
  cur.timers[key] = { name = name, side = side, icon = icon, till = sec and GetTime() + sec or nil, total = total or sec }
end
local function mine()
  local f = UnitFactionGroup and FLT.Str(call(UnitFactionGroup, "player"))
  return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-- a base's timer is gone: one of ours that ran out (give or take the map's lag) was taken / destroyed - counted for the list
local function finish(key)
  local t = cur.timers[key]
  cur.timers[key] = nil
  if t then cur.lastBase = { name = t.name, side = t.side, at = GetTime(), early = t.till and math.floor(t.till - GetTime()) or "?" } end
  if t and t.rep and t.till and t.till - GetTime() <= 15 then
    cur.done = cur.done or {}
    cur.done[t.kind] = (cur.done[t.kind] or 0) + 1
    -- the reputation lines a few seconds around it belong to it (the line can come just before the map changes)
    local o, now = T.Objectives(), GetTime()
    cur.claim = { kind = t.kind, at = now, sum = 0 }
    for _, g in ipairs(cur.pending or {}) do
      if now - g.at <= T.CLAIM then
        o.other.rep, cur.un[g.kind] = o.other.rep - g.gain, cur.un[g.kind] - 1
        T.Claim(g.gain)
      end
    end
    cur.pending = {}
  end
end
T.CLAIM = 10
-- what your side got in Alterac Valley, recorded: { tower = { n, rep }, gy = { n, rep }, other = { rep } } (user 2027-01-01: "record
-- what we kill and what we get"); shown in the honor window (Ess/BattleTracker.lua)
function T.Objectives()
  if not (cur and cur.rules.rep) then return nil end
  cur.obj = cur.obj or { tower = { n = 0, rep = 0 }, gy = { n = 0, rep = 0 }, other = { rep = 0 } }
  local d = cur.done or {}
  cur.obj.tower.n, cur.obj.gy.n = d.tower or 0, d.gy or 0
  return cur.obj
end
-- a gain that belongs to the base just taken; what it gave in all is kept as that kind's value (the timer rows show it)
function T.Claim(gain)
  local c, o = cur.claim, T.Objectives()
  o[c.kind].rep = o[c.kind].rep + gain
  c.sum = c.sum + gain
  local s = T.Settings()
  s.learned = s.learned or {}
  s.learned[c.kind] = c.sum
end
-- the reputation a tower / graveyard gives: what it really gave last time, else the guides' number
function T.RepFor(kind, guide)
  local l = T.Settings().learned
  return l and l[kind] or guide
end
-- how many of each objective your side got: towers and graveyards from the timers, the rest from the size of each reputation
-- gain (the +100s no tower or graveyard explains are the mines)
function T.RepCounts()
  local d, g = cur and cur.done or {}, cur and cur.un or {} -- (un: the gains no tower or graveyard took)
  local tw, gy = d.tower or 0, d.gy or 0
  return { tower = tw, gy = gy, mine = g.mine or 0, captain = g.captain or 0, general = g.general or 0, cmd = g.cmd or 0 }
end

-- Alterac Valley's faction of your side; a change of its standing is a gain (2027-01-01: the chat lines were never read - "we killed
-- captains and destroyed towers and still we show 0" - the standing itself works in every language and with every bonus)
local AV_FACTION = { A = 730, H = 729 }
function T.ReadRep()
  if not (cur and cur.rules.rep and C_Reputation and C_Reputation.GetFactionDataByID) then return false end
  local id = AV_FACTION[mine() or ""]
  local f = id and call(C_Reputation.GetFactionDataByID, id)
  local v = type(f) == "table" and num(f.currentStanding)
  if not v then return false end
  local was = cur.standing
  cur.standing = v
  if not was or v <= was then return false end
  T.AddGain(v - was)
  return true
end
-- the objective a gain not taken by a tower / graveyard was, by its size (give or take 12 %: racial and other bonuses)
local function kindOf(gain)
  for _, p in ipairs(AV_REP) do
    if p[3] ~= "tower" and p[3] ~= "gy" and math.abs(gain - p[2]) <= p[2] * 0.12 then return p[3] end
  end
  return "rest"
end
function T.AddGain(gain)
  cur.earned = (cur.earned or 0) + gain
  local o, now = T.Objectives(), GetTime()
  cur.un = cur.un or {}
  if cur.claim and now - cur.claim.at <= T.CLAIM then T.Claim(gain)
  else
    local k = kindOf(gain)
    o.other.rep = o.other.rep + gain
    cur.un[k] = (cur.un[k] or 0) + 1
    cur.pending = cur.pending or {}
    table.insert(cur.pending, { gain = gain, at = now, kind = k })
  end
  -- (2027-01-01, user: "we got 275 when picking the first fort" - the guides' numbers are wrong: every gain is kept with what
  -- happened just before it, so the real values can be read from the SavedVariables, ess.battleTimers.repLog)
  local s, lb, bg = T.Settings(), cur.lastBase, cur.lastMsg
  s.repLog = s.repLog or {}
  table.insert(s.repLog, 1, { at = date and date("%Y-%m-%d %H:%M:%S") or "", gain = gain, line = cur.repLine,
    base = lb and string.format("%s (%s) %ds ago, timer left %s", tostring(lb.name), tostring(lb.side), math.floor(now - lb.at), tostring(lb.early)) or nil,
    msg = bg and string.format("%s %ds ago", bg.text, math.floor(now - bg.at)) or nil })
  while #s.repLog > 60 do table.remove(s.repLog) end
end

-- the bases -------------------------------------------------------------------------------------------------------------------
function T.ReadBases()
  local R = cur and cur.rules
  if not (R and (R.pictures or R.ids) and C_AreaPoiInfo) then return end
  local list = call(C_AreaPoiInfo.GetAreaPOIForMap, R.map)
  if type(list) ~= "table" or #list == 0 then return end
  local now = {}
  for _, id in ipairs(list) do
    local b = R.ids and R.ids[id]
    if R.pictures then
      local info = call(C_AreaPoiInfo.GetAreaPOIInfo, R.map, id)
      b = type(info) == "table" and R.pictures[num(info.textureIndex) or -1]
    end
    if b then now[b[1]] = b end
  end
  for name, b in pairs(now) do
    local was = cur.bases[name]
    if b[3] and not (was and was[3] and was[2] == b[2]) then
      -- (seen before this change: the time is known; the first look after coming in: under attack since who knows when)
      start("base:" .. name, L[name], b[2], BANNER[b[2]], cur.seen and R.take or nil)
      if R.rep and b[2] == mine() then
        local kind = TOWER[name] and "tower" or "gy"
        cur.timers["base:" .. name].rep, cur.timers["base:" .. name].kind = T.RepFor(kind, R.rep), kind
      end
    end
  end
  for key in pairs(cur.timers) do
    local name = key:match("^base:(.+)")
    if name then
      local still = false
      for n, b in pairs(now) do still = still or n == name and b[3] and true end
      if not still then finish(key) end
    end
  end
  cur.bases, cur.seen = now, true
end
function T.Held()
  local a, h = 0, 0
  for _, b in pairs(cur and cur.bases or {}) do
    if b[2] == "A" and not b[3] then a = a + 1 elseif b[2] == "H" and not b[3] then h = h + 1 end
  end
  return a, h
end

-- score and flags -------------------------------------------------------------------------------------------------------------
-- the flag's way back, measured: from the capture to "The flags are now placed at their bases."
function T.Learn(sec)
  if sec < 5 or sec > 40 then return end
  T.Settings().flagWait = math.floor(sec + 0.5)
end
local function flagBack(sec, name, side) start("flag" .. (side or ""), name, side, FLAG, sec) end
function T.ReadScore()
  local R = cur and cur.rules
  local U = C_UIWidgetManager
  if not (R and U) then return end
  if R.score then
    local w = call(U.GetDoubleStatusBarWidgetVisualizationInfo, R.score)
    if type(w) ~= "table" then return end
    local a, h, max = num(w.leftBarValue), num(w.rightBarValue), num(w.leftBarMax)
    if not (a and h) then return end
    local was, na, nh = cur.score, T.Held()
    if was and R.jump then
      -- a flag brought in: more points at once than the bases give
      if a - was.A >= R.jump and na < 4 or h - was.H >= R.jump and nh < 4 then flagBack(R.flag, L["Flag is back"]) end
    end
    cur.score = { A = a, H = h, max = max and max > 0 and max or 2000 }
  elseif R.flags then
    local new, was = {}, cur.score
    for side, id in pairs(R.flags) do
      local w = call(U.GetIconAndTextWidgetVisualizationInfo, id)
      local text = type(w) == "table" and FLT.Str(w.text)
      new[side] = text and tonumber(text:match("(%d+)%s*/")) or was and was[side] or 0
      new["carry" .. side] = type(w) == "table" and num(w.state) == 2
    end
    cur.score = new
    if not was then return end
    if new.A > was.A or new.H > was.H then
      cur.captured = GetTime()
      cur.timers.flagA, cur.timers.flagH = nil, nil
      flagBack(T.Settings().flagWait or R.flag, L["Flags are back"])
    else
      for _, side in ipairs({ "A", "H" }) do
        -- (the widget of a side shows that it carries the other one's flag)
        local other = side == "A" and "H" or "A"
        if was["carry" .. side] and not new["carry" .. side] then
          flagBack(R.drop, other == "A" and L["Alliance flag dropped"] or L["Horde flag dropped"], other)
        elseif new["carry" .. side] then cur.timers["flag" .. other] = nil end
      end
    end
  end
end
-- seconds until somebody has all points, and who, if the bases stay as they are
function T.Ends()
  local s, R = cur and cur.score, cur and cur.rules
  if not (s and s.max and R.rate) then return nil end
  local a, h = T.Held()
  local ta, th = a > 0 and (s.max - s.A) / R.rate[a], h > 0 and (s.max - s.H) / R.rate[h]
  if ta and (not th or ta <= th) then return math.max(0, ta), "A" end
  if th then return math.max(0, th), "H" end
end

-- the queue -------------------------------------------------------------------------------------------------------------------
function T.ReadQueue()
  queue = {}
  for i = 1, num(call(GetMaxBattlefieldID)) or 0 do
    local status, map = call(GetBattlefieldStatus, i)
    status, map = FLT.Str(status), FLT.Str(map)
    if status == "queued" or status == "confirm" then queue[#queue + 1] = { i = i, status = status, map = map or "?" } end
  end
  return queue
end

-- the window ------------------------------------------------------------------------------------------------------------------
local frame, holder, closed, test = nil, {}, false, nil
-- { { name, side, icon, qty, val, part } } in the order they end; part = how much of its time is over (0..1, nil = no bar)
function T.Rows()
  local out = {}
  if test or cur then
    for key, t in pairs(cur and cur.timers or {}) do
      local left = t.till and t.till - GetTime()
      if left and left <= 0 then finish(key)
      else out[#out + 1] = { name = t.name, side = t.side, icon = t.icon, rep = t.rep, left = left, val = left and TW.Clock(math.ceil(left)) or "?",
        part = left and math.max(0, math.min(1, 1 - left / t.total)) or 0 } end
    end
    local heal = num(call(GetAreaSpiritHealerTime))
    if heal and heal > 0 and UnitIsDeadOrGhost and call(UnitIsDeadOrGhost, "player") then
      out[#out + 1] = { name = L["Spirit healer"], icon = GHOST, left = heal, val = TW.Clock(heal) }
    end
    table.sort(out, function(a, b)
      local x, y = a.left or 9999, b.left or 9999
      if x ~= y then return x < y end
      return a.name < b.name
    end)
  elseif T.Settings().queue then
    for _, q in ipairs(queue) do
      if q.status == "confirm" then
        local left = num(call(GetBattlefieldPortExpiration, q.i)) or 0
        out[#out + 1] = { name = q.map, icon = SWORDS, val = "|cff66e070" .. L["Enter"] .. " " .. TW.Clock(math.max(0, left)) .. "|r" }
      else
        local waited, about = num(call(GetBattlefieldTimeWaited, q.i)) or 0, num(call(GetBattlefieldEstimatedWaitTime, q.i)) or 0
        out[#out + 1] = { name = q.map, icon = HOURGLASS, val = TW.Clock(waited / 1000), about = about > 0 and "~" .. TW.Clock(about / 1000) or nil }
      end
    end
  end
  return out
end

-- "Leave" (user 2026-12-31: "can you add there the button to quit?"): at once when the battle is over, else after a question (Deserter)
StaticPopupDialogs = StaticPopupDialogs or {}
StaticPopupDialogs.ESSENTIAL_LEAVE_BG = { text = L["Leave the battleground? You get Deserter and can not queue again for a while."],
  button1 = L["Leave"], button2 = CANCEL or "Cancel", OnAccept = function() if LeaveBattlefield then LeaveBattlefield() end end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3 }
function T.Leave()
  if test or not cur then return end
  local over = num(call(GetBattlefieldWinner)) ~= nil
  if over then if LeaveBattlefield then LeaveBattlefield() end
  elseif StaticPopup_Show then StaticPopup_Show("ESSENTIAL_LEAVE_BG") end
end

local function build()
  frame = TW.New({ name = "EssentialBattleTimers", place = { -760, -220 }, settings = T.Settings, foot = { "Alliance", "Horde", "Ends in" },
    stop = { label = L["Leave"], fn = function() T.Leave() end, tip = L["Leave the battleground"],
      note = L["Asks first while the battle goes on (Deserter)."] },
    onClose = function()
      if test then return T.Test() end
      closed = true
      local run = FLT.Ess.BattleTracker and FLT.Ess.BattleTracker.Current()
      if run then run.closed = true end
      T.Update()
    end,
    closeTip = L["Hide until the next battleground"], closeNote = L["Switch it off in Settings > Modules > Dungeon tracker."],
    rowTip = function(r)
      if not r.e then return false end
      if r.e.faction then
        local f = r.e.faction
        GameTooltip:AddLine(f.name, 1, 0.82, 0.2)
        GameTooltip:AddLine((f.st and _G["FACTION_STANDING_LABEL" .. f.st] or "") .. (f.of and f.of > 0 and ("  " .. f.at .. " / " .. f.of) or ""), 0.85, 0.85, 0.85)
        return
      end
      if r.e.repRow then
        GameTooltip:AddLine(r.e.name, 1, 0.82, 0.2)
        GameTooltip:AddLine(string.format(L["+%d reputation each"], r.e.each) .. (r.e.max and "  " .. string.format(L["(%d there, %d in all)"], r.e.max, r.e.max * r.e.each) or ""), 0.4, 0.88, 0.44)
        GameTooltip:AddLine(L["Towers and graveyards: what the last one really gave you. The others: values from WoW Forever guides. The line at the top counts what you really got this battle."], 0.85, 0.85, 0.85, true)
        return
      end
      GameTooltip:AddLine(r.e.name, 1, 0.82, 0.2)
      if r.e.val == "?" then GameTooltip:AddLine(L["It was already under attack when you came in: its time is not known."], 0.85, 0.85, 0.85, true)
      elseif r.e.side then
        GameTooltip:AddLine(r.e.side == "A" and L["Alliance"] or L["Horde"], 0.85, 0.85, 0.85)
        if r.e.rep then GameTooltip:AddLine(string.format(L["+%d reputation when it falls to your side"], r.e.rep), 0.4, 0.88, 0.44) end
      elseif r.e.about then GameTooltip:AddLine(string.format(L["The game expects about %s."], r.e.about:sub(2)), 0.85, 0.85, 0.85) end
    end })
end
-- one window for all of it (2027-01-01, user: "merge the 2 dialogs in one dialog ... repu, honor, timer, all together"): the queue,
-- then in the battleground its timers, the reputation of each objective, the factions you gained with, kills and honor (the numbers
-- are kept by Ess/BattleTracker.lua, which has no window of its own any more), and a while after it the result
local function run()
  local B = FLT.Ess.BattleTracker
  local r = not test and B and B.Wanted and B.Wanted()
  return r, r and B.Summary(r)
end
function T.Wanted()
  if test then return true end
  local s = T.Settings()
  if closed or not s.enabled then return false end
  return cur ~= nil or (s.queue and #queue > 0) or run() ~= nil
end
local function big(n) n = math.floor(n + 0.5); return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
local FOOT_SCORE, FOOT_HONOR = { "Alliance", "Horde", "Ends in" }, { "Time", "Honor", "Per hour" }
function T.Update()
  local on = T.Wanted()
  if on then
    if not frame then build() end
    local rows = T.Rows()
    local r0, sum = run()
    local side = mine()
    frame.icon:SetTexture((cur or not r0) and HOURGLASS or BANNER[side or "A"])
    frame.stop:SetShown(cur ~= nil) -- (in a battleground; not for the queue alone)
    frame.title:SetText(cur and cur.zone or r0 and r0.zone or L["Battleground queue"])
    local a, h = T.Held()
    local repList = cur and not test and cur.rules.rep and AV_REP or {}
    local score = cur and cur.score
    local parts = {}
    if cur and cur.rules.rate then parts[#parts + 1] = string.format(L["Bases: %s%d|r to %s%d|r"], SIDE.A, a, SIDE.H, h) end
    if sum and score then parts[#parts + 1] = big(sum.honor) .. " " .. L["honor"] end -- (the foot shows the score then)
    if r0 and r0.out then parts[#parts + 1] = L["finished"] end
    frame.sub:SetText(#parts > 0 and table.concat(parts, "  ·  ") or cur and L["Timers"] or L["Time waited"])
    local n = math.min(#rows, T.MAX_ROWS)
    for i = 1, n do
      local r, e = frame.Row(i), rows[i]
      r.e = e
      r.icon:SetTexture(e.icon)
      local c = BAR[e.side or "none"]
      r.Bar(e.part, c[1], c[2], c[3])
      r.name:SetText("|cffffffff" .. e.name .. "|r") -- (the bar and the banner tell the side)
      r.qty:SetText(e.about or (e.rep and "+" .. e.rep .. " " .. L["rep"]) or ""); r.val:SetText(e.val)
    end
    -- then kills and the reputation of this battle, a row each (user: "honorable kills in one row, reputation in this battle in another")
    local repNow = cur and cur.rules.rep and cur.earned
    if not repNow and sum then
      repNow = 0
      for _, f in ipairs(sum.rows) do if f.gain > 0 then repNow = repNow + f.gain end end
    end
    local extra = {}
    if sum then extra[#extra + 1] = { L["Honorable kills"], tostring(sum.kills), SWORDS } end
    if sum or repNow then extra[#extra + 1] = { L["Reputation this battle"], "|cff66e070+" .. big(repNow or 0) .. "|r", REP_ICON[side or "A"] } end
    for _, x in ipairs(extra) do
      n = n + 1
      local r = frame.Row(n)
      r.e = nil
      r.icon:SetTexture(x[3]); r.Bar(nil)
      r.name:SetText("|cffffd100" .. x[1] .. "|r"); r.qty:SetText(""); r.val:SetText(x[2])
    end
    -- below: what each objective gives (Alterac Valley)
    local got = T.RepCounts()
    for i, p in ipairs(repList) do
      local r, k, each = frame.Row(n + i), got[p[3]], T.RepFor(p[3], p[2])
      r.e = { name = L[p[1]], repRow = true, each = each, max = p[4] }
      r.icon:SetTexture(REP_ICON[side or "A"]); r.Bar(nil)
      r.name:SetText("|cffd8c8a0" .. L[p[1]] .. "|r"); r.qty:SetText(p[4] and k .. "/" .. p[4] or tostring(k))
      r.val:SetText((k > 0 and "|cff66e070" or "|cff808080") .. "+" .. k * each .. "|r")
    end
    n = n + #repList
    -- then the factions you gained with
    for i = 1, sum and math.min(#sum.rows, 6) or 0 do
      local f, r = sum.rows[i], frame.Row(n + 1)
      n = n + 1
      r.e = { name = f.name, faction = f }
      r.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02"); r.Bar(nil)
      r.name:SetText(f.name)
      r.qty:SetText((f.gain > 0 and "+" or "") .. big(f.gain))
      r.val:SetText(f.st and _G["FACTION_STANDING_LABEL" .. f.st] or "")
    end
    frame.Finish(n, n == 0 and cur and L["Nothing is being taken"] or nil, not (score or sum))
    local foot = score and FOOT_SCORE or FOOT_HONOR
    for i, l in ipairs(frame.labels or {}) do l:SetText(L[foot[i]]) end
    if score then
      frame.cells[1]:SetText(SIDE.A .. score.A .. "|r"); frame.cells[2]:SetText(SIDE.H .. score.H .. "|r")
      local sec, who = T.Ends()
      frame.cells[3]:SetText(sec and (SIDE[who] .. TW.Clock(sec) .. "|r") or "-")
    elseif sum then
      frame.cells[1]:SetText(TW.Clock(sum.secs)); frame.cells[2]:SetText(big(sum.honor)); frame.cells[3]:SetText(big(sum.perHour))
    end
  end
  TW.Run(holder, frame, on, "BattleTimers", T.Update)
end

-- made-up values, outside a battleground (Settings > Modules > Dungeon tracker > Test)
function T.Test()
  if test then test, cur = nil, nil
  elseif not cur then
    test = true
    cur = { rules = RULES[529], zone = L["Arathi Basin"], timers = {}, seen = true, score = { A = 860, H = 1120, max = 2000 },
      bases = { Farm = AB[35], Blacksmith = AB[29], Stables = AB[38], ["Lumber Mill"] = AB[25], ["Gold Mine"] = AB[17] } }
    start("base:Blacksmith", L["Blacksmith"], "H", BANNER.H, 42, 61); start("base:Gold Mine", L["Gold Mine"], "A", BANNER.A, 17, 61)
  end
  T.Update()
end

-- events ----------------------------------------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local INSIDE = { "AREA_POIS_UPDATED", "UPDATE_UI_WIDGET", "START_TIMER", "CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE",
  "CHAT_MSG_COMBAT_FACTION_CHANGE", "UPDATE_FACTION" }
function T.Enter()
  test = nil
  local inside = IsInInstance and select(2, IsInInstance()) == "pvp"
  local name, map
  if inside then name, map = (GetInstanceInfo()), (select(8, GetInstanceInfo())) end
  local rules = RULES[num(map) or 0]
  if rules and cur and cur.rules == rules then -- (a loading screen inside: keep what is running)
  else
    closed = false
    cur = rules and { rules = rules, zone = FLT.Str(name) or "?", timers = {}, bases = {} } or nil
  end
  for _, e in ipairs(INSIDE) do pcall(cur and ev.RegisterEvent or ev.UnregisterEvent, ev, e) end
  if cur then T.ReadBases(); T.ReadScore(); T.ReadRep() end
  T.ReadQueue(); T.Update()
end
function T.OnEvent(event, a, b)
  if event == "PLAYER_ENTERING_WORLD" then return T.Enter() end
  if event == "UPDATE_BATTLEFIELD_STATUS" then
    local n = #queue
    T.ReadQueue()
    if #queue > n then closed = false end -- (a new queue: the window is back)
    return T.Update()
  end
  if not cur or test then return end
  if event == "AREA_POIS_UPDATED" then T.ReadBases()
  elseif event == "UPDATE_UI_WIDGET" then
    local id, R = type(a) == "table" and num(a.widgetID), cur.rules
    if not id or not (id == R.score or R.flags and (id == R.flags.A or id == R.flags.H)) then return end
    T.ReadScore()
  elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
    cur.repLine = FLT.Str(a) -- (only for the log: its wording differs, with bonuses "(+27.5 bonus)")
    return
  elseif event == "UPDATE_FACTION" then
    if not T.ReadRep() then return end
  elseif event == "START_TIMER" then
    b = num(b)
    if num(a) ~= 0 or not b or b <= 0 then return end -- (0: the start of a battleground)
    start("gates", L["Gates open"], nil, HOURGLASS, b)
  else
    -- the flag lines (English client; elsewhere the timers just run out)
    local text = FLT.Str(a)
    if text then cur.lastMsg = { text = text, at = GetTime() } end -- (for the reputation log)
    text = text and text:lower() or ""
    if text:find("flags are now placed", 1, true) then
      if cur.captured then T.Learn(GetTime() - cur.captured); cur.captured = nil end
      cur.timers.flag = nil
    elseif text:find("returned to its base", 1, true) then cur.timers[text:find("alliance", 1, true) and "flagA" or "flagH"] = nil
    else return end
  end
  T.Update()
end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_BATTLEFIELD_STATUS" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, ...) FLT.SafeCall("BattleTimers", T.OnEvent, event, ...) end)
T._frame = function() return frame end -- (tests)
