-- Essential: PvP warnings. You point at, target or focus a player from your book, in the open world or in a battleground: a line in the
-- upper middle of the screen and a sound. One per player every A.GAP seconds, and none while you keep looking at the same one.
-- The line is a plain frame of its own (nothing protected, no mouse), so it may come and go in combat.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local B = FLT.Ess.PvP

local A = { GAP = 300, AWAY = 60, HOLD = 6 }
B.Alerts = A

-- the line on the screen ---------------------------------------------------------------------------------------------------------
local frame, shownFor
local function build()
  local f = CreateFrame("Frame", "EssentialPvPAlert", UIParent)
  f:SetSize(460, 50); f:SetPoint("TOP", UIParent, "TOP", 0, -170); f:SetFrameStrata("HIGH")
  if f.EnableMouse then f:EnableMouse(false) end
  f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints(); f.bg:SetColorTexture(FLT.SkinC(0.03, 0.03, 0.04, 0.80))
  f.edge = f:CreateTexture(nil, "BORDER"); f.edge:SetPoint("TOPLEFT"); f.edge:SetPoint("BOTTOMLEFT"); f.edge:SetWidth(4)
  f.name = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); f.name:SetPoint("TOP", 0, -7)
  f.line = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); f.line:SetPoint("TOP", 0, -28)
  f:Hide()
  frame = f
  A._frame = f
end
function A.Show(name, line, red)
  if not frame then build() end
  frame.name:SetText(name); frame.line:SetText(line)
  if red then frame.line:SetTextColor(1, 0.30, 0.25) else frame.line:SetTextColor(0.92, 0.90, 0.86) end
  if red then frame.edge:SetColorTexture(FLT.SkinC(0.95, 0.15, 0.10, 1)) else frame.edge:SetColorTexture(FLT.SkinC(0.95, 0.70, 0.15, 1)) end
  frame:SetWidth(math.max(300, (frame.name:GetStringWidth() or 0) + 40, (frame.line:GetStringWidth() or 0) + 40))
  frame:Show()
  local mine = {}
  shownFor = mine
  C_Timer.After(A.HOLD, function() if shownFor == mine then frame:Hide() end end)
end
function A.Sound(red)
  if not B.Settings().sound or not PlaySound or not SOUNDKIT then return end
  local kit = red and SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK or SOUNDKIT.RAID_WARNING
  if kit then pcall(PlaySound, kit, "Master") end
end

-- name, class and level; the score; red when he is ganking you
function A.Text(p, level)
  local lv = level or p.lv
  local head = B.Label(p) .. "  |cffd8d0c0" .. (lv and string.format(L["Level %d"], lv) or L["Level ??"])
    .. (p.c and (" " .. FLT.Ess.ClassName(p.c)) or "") .. "|r"
  local line = B.Score(p) .. (p.last and (", " .. string.format(L["last %s"], FLT.Ess.Ago(p.last))) or "")
  local red = B.Ganking(p)
  if red then line = L["GANKING YOU"] .. ": " .. line end
  return head, line, red
end

-- a unit you look at -------------------------------------------------------------------------------------------------------------
local warned, seen = {}, {} -- id -> GetTime() of the last warning / of the last look
function A.Quiet(place)
  local s = B.Settings()
  return not s.alert or (place == "bg" and not s.bg)
end
function A.Seen(unit)
  -- (every player you point at comes by here: as little as possible before the look into the book)
  local ok = UnitIsPlayer(unit)
  if FLT.IsSecret(ok) or not ok then return end
  local guid = UnitGUID(unit)
  if FLT.IsSecret(guid) or not B.IsPlayerGUID(guid) then return end
  local place = B.Place()
  if not place then return end
  local D = B.Detect
  local p, id = B.DB().people[guid], guid
  if not p then
    if place == "world" then D.Note(unit, guid) end
    if not B.HasNameless() then return end
    local who = D.ReadUnit(unit)
    if not who then return end
    p, id = B.Get(guid, who.name, who.class)
    if not p then return end
  end
  if (p.lost or 0) + (p.won or 0) == 0 then return end
  local who = D.ReadUnit(unit)
  if who then
    if who.name and not B.Whole(p.name) then p.name = who.name end
    p.lv, p.c, p.gu = who.level or p.lv, p.c or who.class, who.guild or p.gu
  end
  if place == "bg" and B.Lineup then B.Lineup.Saw(id, p) end
  if A.Quiet(place) then return end
  local now = GetTime()
  local away = not seen[id] or now - seen[id] >= A.AWAY
  seen[id] = now
  if not away or (warned[id] and now - warned[id] < A.GAP) then return end
  warned[id] = now
  local head, line, red = A.Text(p, who and who.level)
  A.Show(head, line, red)
  A.Sound(red)
  return true
end

-- he just killed you: a chat line; the kill that makes him a ganker also on the screen, in red (the killer's card says it itself)
function A.Killed(p, id)
  if FLT.Msg then FLT.Msg(string.format(L["PvP: %s killed you (%s)."], B.Label(p), B.Score(p))) end
  if not B.Ganking(p) then return end
  warned[id], seen[id] = GetTime(), GetTime()
  if A.Quiet("world") then return end
  if not (B.Killer and B.Killer.On()) then A.Show(B.Label(p), string.format(L["GANKING YOU: %d kills or more within 10 minutes"], B.GANK_KILLS), true) end
  A.Sound(true)
end

A._reset = function() warned, seen = {}, {} end

local UNIT = { UPDATE_MOUSEOVER_UNIT = "mouseover", PLAYER_TARGET_CHANGED = "target", PLAYER_FOCUS_CHANGED = "focus" }
local ev = CreateFrame("Frame")
for e in pairs(UNIT) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e) FLT.SafeCall("pvp look", A.Seen, UNIT[e]) end)
