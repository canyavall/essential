-- Essential: PvP, the battleground line-up: which enemies are in your book and which teammates you know from the Roster (Dungeons &
-- Raids > Roster: a note or runs together). A small window, only there when there is somebody to show.
-- The enemies come from the game's score list (asked for every S seconds) and from those you point at, target or see as a nameplate.
-- A score row without a GUID counts only with its full name, and only when a single player of your book has that name.
-- Nothing of a battleground is written down.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local B = FLT.Ess.PvP
local Str, Call = B.Str, B.Call

local U = { EVERY = 20, MAX_ROWS = 12 }
B.Lineup = U

local TW = FLT.Ess.TrackerWindow
local enemies, mates, names = {}, {}, nil
local on, closed, ticker, frame = false, false, nil, nil
U._state = function() return enemies, mates, on end

local function shown()
  local out = {}
  for id, p in pairs(enemies) do out[#out + 1] = { id = id, p = p } end
  table.sort(out, function(a, b)
    if (a.p.lost or 0) ~= (b.p.lost or 0) then return (a.p.lost or 0) > (b.p.lost or 0) end
    if (a.p.won or 0) ~= (b.p.won or 0) then return (a.p.won or 0) > (b.p.won or 0) end
    return a.id < b.id
  end)
  local n = #out
  local m = {}
  for key, x in pairs(mates) do m[#m + 1] = { mate = key, m = x.m, person = x.person } end
  table.sort(m, function(a, b)
    local ra, rb = #(a.person.runs or {}), #(b.person.runs or {})
    if ra ~= rb then return ra > rb end
    return a.mate < b.mate
  end)
  for _, x in ipairs(m) do out[#out + 1] = x end
  return out, n, #m
end
U.Rows = shown

local function build()
  frame = TW.New({ name = "EssentialPvPLineup", place = { -500, -420 }, settings = function() return FLT.Ess.Sub("pvpLineup") end,
    foot = { "Enemies", "Teammates", "Your book" },
    onClose = function() closed = true; U.Draw() end,
    closeTip = L["Hide until the next battleground"], closeNote = L["Switch it off in the PvP tab > Settings."],
    onHead = function() B.Open() end,
    rowClick = function(r) if r.id then B.Open(r.id) elseif r.mate and FLT.Ess.Roster.Open then FLT.Ess.Roster.Open(r.mate) end end,
    rowTip = function(r)
      if r.id then
        local p = B.DB().people[r.id]
        if not p then return false end
        GameTooltip:AddLine(B.Label(p)); GameTooltip:AddLine(B.Score(p), 0.9, 0.9, 0.9)
        if p.last then GameTooltip:AddLine(string.format(L["last %s"], FLT.Ess.Ago(p.last)), 0.6, 0.6, 0.6) end
      elseif r.person then
        GameTooltip:AddLine(r.mate, 1, 0.82, 0.2)
        if r.person.note then GameTooltip:AddLine(r.person.note, 0.9, 0.9, 0.9, true) end
      else return false end
    end })
end
function U.Draw()
  local rows, ne, nm = shown()
  if not on or closed or #rows == 0 or not B.Settings().lineup then
    if frame then frame:Hide() end
    return
  end
  if not frame then build() end
  frame.icon:SetTexture("Interface\\Icons\\INV_BannerPVP_02")
  frame.title:SetText(L["Line-up"]); frame.sub:SetText(L["Players you know here"])
  local n = math.min(#rows, U.MAX_ROWS)
  for i = 1, n do
    local x, r = rows[i], frame.Row(i)
    r.id, r.mate, r.person = x.id, x.mate, x.person
    if x.p then
      r.icon:SetTexture("Interface\\Icons\\Ability_DualWield")
      r.name:SetText(B.Label(x.p)); r.qty:SetText("")
      r.val:SetText("|cffff5040" .. (x.p.lost or 0) .. "|r : |cff60d060" .. (x.p.won or 0) .. "|r")
    else
      r.icon:SetTexture("Interface\\Icons\\INV_Misc_GroupLooking")
      r.name:SetText(FLT.Ess.ClassHex(x.m.class) .. x.mate .. "|r"); r.qty:SetText("")
      local runs = #(x.person.runs or {})
      r.val:SetText(runs > 0 and string.format(runs == 1 and L["%d run"] or L["%d runs"], runs) or L["note"])
    end
  end
  frame.Finish(n, #rows > n and string.format(L["and %d more"], #rows - n) or nil)
  frame.cells[1]:SetText(ne); frame.cells[2]:SetText(nm); frame.cells[3]:SetText(B.Count())
  frame:Show()
end

function U.Saw(id, p)
  if not on or enemies[id] then return end
  enemies[id] = p
  U.Draw()
end

-- full name -> id, false when two players of the book share it
local function byName()
  if names then return names end
  names = {}
  for id, p in pairs(B.DB().people) do
    if B.Whole(p.name) then
      local n = p.name:lower()
      if names[n] == nil then names[n] = id else names[n] = false end
    end
  end
  return names
end
function U.ReadScores()
  local n = B.Num(Call(GetNumBattlefieldScores)) or 0
  local people, new = B.DB().people, false
  for i = 1, n do
    local info = C_PvP and C_PvP.GetScoreInfo and Call(C_PvP.GetScoreInfo, i)
    local guid, name
    if type(info) == "table" and not (issecrettable and issecrettable(info)) then guid, name = Str(info.guid), Str(info.name)
    else name = Str((Call(GetBattlefieldScore, i))) end
    local id
    if guid and people[guid] then id = guid
    elseif not guid or B.HasNameless() then
      name = B.Full(name)
      id = B.Whole(name) and byName()[name:lower()] or nil
      if id and guid and id:sub(1, 2) ~= "n:" then id = nil end -- (that name's GUID is another one)
    end
    if id and people[id] and not enemies[id] then enemies[id] = people[id]; new = true end
  end
  if new then U.Draw() end
end
function U.ReadTeam()
  local R = FLT.Ess.Roster
  if not R then return end
  mates = {}
  for _, m in ipairs(R.Group()) do
    local p = R.Person(m.key)
    if p and (p.note or #p.runs > 0) and not (p.guid and m.guid and p.guid ~= m.guid) then mates[m.key] = { m = m, person = p } end
  end
  U.Draw()
end

local ev = CreateFrame("Frame")
local WHILE = { "UPDATE_BATTLEFIELD_SCORE", "GROUP_ROSTER_UPDATE", "NAME_PLATE_UNIT_ADDED" }
local function ask() if RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end end
function U.Check()
  local want = B.Place() == "bg" and B.Settings().lineup and true or false
  if want == on then return end
  on, closed, enemies, mates, names = want, false, {}, {}, nil
  for _, e in ipairs(WHILE) do if want then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end end
  if ticker then ticker:Cancel(); ticker = nil end
  if want then
    ticker = C_Timer.NewTicker and C_Timer.NewTicker(U.EVERY, ask)
    ask(); U.ReadTeam()
  else U.Draw() end
end
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
function U.OnEvent(e, unit)
  if e == "PLAYER_ENTERING_WORLD" then U.Check()
  elseif e == "UPDATE_BATTLEFIELD_SCORE" then U.ReadScores()
  elseif e == "GROUP_ROSTER_UPDATE" then U.ReadTeam()
  elseif e == "NAME_PLATE_UNIT_ADDED" then
    local guid = Str(Call(UnitGUID, unit))
    local p = guid and B.DB().people[guid]
    if p then U.Saw(guid, p) end
  end
end
ev:SetScript("OnEvent", function(_, e, unit) FLT.SafeCall("pvp line-up", U.OnEvent, e, unit) end)
