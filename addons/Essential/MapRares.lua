-- MapRares.lua
-- Rare creatures on the world map (Quality of Life > World Map, "mapRares"; user 2026-12-24: "mark in the map the rares spawns and
-- name, for the worldmap, and this should be in qol options"): a small skull at every place a rare can appear at, its name under the
-- most used one. Silver = rare, gold = rare elite. Under the mouse all places of that rare light up. Places and levels:
-- Data/RareSpawns.lua (QuestieDB Forever). Rares that are friendly to your side only are left out.
-- Lean: nothing runs with the map closed; the text is only read for the map shown.
local ADDON, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local MR = { SIZE = 14, NEAR = 26 } -- NEAR: names closer than this (screen units) to another one are left to the tooltip
FLT.MapRares = MR

local ICON = (FLT.ASSET_ROOT or ("Interface\\AddOns\\" .. ADDON .. "\\Assets\\")) .. "landmark_rare"
local COLOR = { rare = { 0.86, 0.90, 0.96 }, elite = { 1, 0.80, 0.30 } }

local function on() return FLT.QoL and FLT.QoL.Get("mapRares") end

-- the rares of a map: { { npc, name, low, high, elite, side, pts = { x, y, ... } } }
local maps = {}
function MR.On(mapID)
  local list = maps[mapID]
  if list then return list end
  list = {}
  for npc, name, low, high, elite, side, pts in ("\n" .. (FLT.RARE_SPAWNS or "")):gmatch("%f[^\n]" .. mapID .. "|(%d+)|([^|\n]*)|(%d+)|(%d+)|(e?)|([AH]*)|([^\n]*)") do
    local r = { npc = tonumber(npc), name = name, low = tonumber(low), high = tonumber(high), elite = elite == "e", side = side, pts = {} }
    for x, y in pts:gmatch("([%d.]+),([%d.]+)") do r.pts[#r.pts + 1] = tonumber(x); r.pts[#r.pts + 1] = tonumber(y) end
    list[#list + 1] = r
  end
  maps[mapID] = list
  return list
end

local pool, used = {}, 0
local function light(r, lit)
  for i = 1, used do
    local p = pool[i]
    if p.rare == r then p.glow:SetShown(lit) end
  end
end
local told = {}
local function tipLines(r)
  local c = r.elite and COLOR.elite or COLOR.rare
  GameTooltip:AddLine(FLT.Name and FLT.Name(r.name) or r.name, c[1], c[2], c[3])
  local level = r.low == r.high and tostring(r.low) or (r.low .. "-" .. r.high)
  GameTooltip:AddLine(string.format(r.elite and L["Rare elite, level %s"] or L["Rare, level %s"], level), 0.85, 0.85, 0.85)
  local n = #r.pts / 2
  if n > 1 then GameTooltip:AddLine(string.format(L["Can appear at %d places on this map."], n), 0.65, 0.65, 0.65, true) end
end
local function onEnter(p)
  local r = p.rare
  if not r then return end
  light(r, true)
  GameTooltip:SetOwner(p, "ANCHOR_RIGHT")
  tipLines(r)
  -- others at the same spot (their skulls lie over each other)
  wipe(told); told[r] = true
  for i = 1, used do
    local o = pool[i]
    if not told[o.rare] and math.abs(o.x - p.x) < MR.SIZE * 0.8 and math.abs(o.y - p.y) < MR.SIZE * 0.8 then
      told[o.rare] = true
      GameTooltip:AddLine(" "); tipLines(o.rare)
    end
  end
  GameTooltip:Show()
end
local function onLeave(p) if p.rare then light(p.rare, false) end; GameTooltip:Hide() end

local function acquire(parent)
  used = used + 1
  local p = pool[used]
  if not p then
    p = CreateFrame("Frame", nil, parent)
    p.glow = p:CreateTexture(nil, "ARTWORK"); p.glow:SetPoint("CENTER"); p.glow:SetSize(26, 26)
    p.glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square"); p.glow:SetBlendMode("ADD")
    p.tex = p:CreateTexture(nil, "OVERLAY"); p.tex:SetAllPoints(); p.tex:SetTexture(ICON, nil, nil, "LINEAR")
    p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); p.text:SetPoint("TOP", p, "BOTTOM", 0, 0)
    local font, size = p.text:GetFont()
    if font then p.text:SetFont(font, math.max(9, (size or 10) - 1), "OUTLINE") end
    p:EnableMouse(true); p:SetScript("OnEnter", onEnter); p:SetScript("OnLeave", onLeave)
    if p.SetMouseClickEnabled then p:SetMouseClickEnabled(false) end -- a click goes through to the map
    pool[used] = p
  end
  p.glow:Hide()
  return p
end
local function hideAll()
  for i = 1, used do pool[i]:Hide(); pool[i].rare = nil end
  used = 0
end

local named = {} -- x, y of the names on the map shown
function MR.Refresh()
  if not WorldMapFrame then return end
  hideAll()
  if not on() or not WorldMapFrame:IsShown() then return end
  local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  local list = mapID and MR.On(mapID) or {}
  if #list == 0 then return end
  local LM = FLT.MapLandmarks
  local child, w, h, scale, level
  if LM then child, w, h, scale, level = LM.Canvas() end
  if not child then return end
  local mine = (UnitFactionGroup and UnitFactionGroup("player") or ""):sub(1, 1)
  wipe(named)
  for _, r in ipairs(list) do
    if r.side ~= mine then
      local c = r.elite and COLOR.elite or COLOR.rare
      for i = 1, #r.pts, 2 do
        local p = acquire(child)
        local x, y = r.pts[i] / 100 * w / scale, -r.pts[i + 1] / 100 * h / scale
        p.rare, p.x, p.y = r, x, y
        p.tex:SetVertexColor(c[1], c[2], c[3])
        p:SetSize(MR.SIZE, MR.SIZE); p:SetScale(scale); p:SetFrameLevel(level + 2); p:SetAlpha(i == 1 and 1 or 0.75)
        p:ClearAllPoints(); p:SetPoint("CENTER", child, "TOPLEFT", x, y)
        local free = i == 1
        for k = 1, free and #named or 0, 2 do
          if math.abs(named[k + 1] - y) < 10 and math.abs(named[k] - x) < MR.NEAR * 2.5 then free = false; break end
        end
        if free then named[#named + 1] = x; named[#named + 1] = y end
        p.text:SetText(free and (FLT.Name and FLT.Name(r.name) or r.name) or "")
        p.text:SetTextColor(c[1], c[2], c[3])
        p:Show()
      end
    end
  end
end

local hooked
function MR.Apply()
  if on() and not hooked and WorldMapFrame then
    hooked = true
    FLT.OnMapShown(MR.Refresh); FLT.OnMapHidden(hideAll) -- (MapWatch.lua: no hook on the map with the Gamepad UI)
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", MR.Refresh) end
    if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", MR.Refresh) end
  end
  MR.Refresh()
end
function MR._pins() local t = {}; for i = 1, used do t[i] = pool[i] end return t end -- (tests)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  if FLT.QoL and FLT.QoL.On then FLT.QoL.On("mapRares", MR.Apply) end
  FLT.SafeCall("MapRares", MR.Apply)
end)
