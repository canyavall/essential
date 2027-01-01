-- MapBar.lua
-- A bar under the world map (Quality of Life > World Map, "mapBar"; user 2026-12-24: "an option on the bottom part of the map, but after
-- it, not inside the map, where I can activate / deactivate nodes ... so I can focus only on some nodes or only on rares"): one button
-- for each kind of icon. Click: on / off. Right click: only this one, again: all as before. The arrow at herbs, ore and fishing: a list of
-- the nodes known on this map, each on / off. The switches are the same ones as in Quality of Life; the minimap is not changed.
-- The full screen map (and one pushed to the bottom of the screen) has no room under it: there the bar lies on the map's lower edge.
-- Lean: built on the first map open; a look four times a second only while the map is open.
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local MB = { H = 32, GAP = 3, EVERY = 0.25 }
FLT.MapBar = MB

local bar
local function Q() return FLT.QoL end
local function pins() return FLT.Ess and FLT.Ess.GatherPins end -- (the module Gathering may be off)

local function qol(key, redraw)
  return { get = function() return Q().Get(key) and true or false end, set = function(v) Q().Set(key, v) end, redraw = redraw }
end
local function node(kind)
  return { kind = kind, there = function() local P = pins(); return P ~= nil and P.CanShow() end,
    get = function() return pins().KindShown(kind) end, set = function(v) pins().ShowKind(kind, v) end, redraw = function() pins().RefreshWorld() end }
end
local ICONS = "Interface\\Icons\\"
MB.ITEMS = {
  { key = "herb", label = N"Herbs", icon = ICONS .. "INV_Misc_Flower_02", sw = node("herb") },
  { key = "mine", label = N"Ore", icon = ICONS .. "INV_Ore_Copper_01", sw = node("mine") },
  { key = "fish", label = N"Fishing", icon = ICONS .. "INV_Misc_Fish_02", sw = node("fish") },
  { key = "rares", label = N"Rares", icon = ICONS .. "INV_Misc_Bone_HumanSkull_01", sw = qol("mapRares", function() FLT.MapRares.Apply() end) },
  { key = "quests", label = N"Quests", icon = ICONS .. "INV_Misc_Note_01", sw = qol("mapQuests", function() if FLT.MapQuests then FLT.MapQuests.Apply() end end),
    opts = { -- the arrow: which quests (2026-12-26, user: "let user decide to see the ones he can take and the ones he cant take")
      { "mapQuestGivers", N"Quests you can take", "|cffffff00!|r" }, { "mapQuestsLocked", N"Quests you cannot take yet", "|cffff5242!|r" },
      { "mapQuestsGrey", N"Low level quests", "|cffbbbbbb!|r" }, { "mapQuestTurnins", N"Quests to turn in", "|cffffff00?|r" } } },
  { key = "places", label = N"Landmarks", icon = ICONS .. "INV_Misc_Map_01", sw = qol("mapLandmarks", function() if FLT.MapLandmarks then FLT.MapLandmarks.Apply() end end) },
}
local function there(it) return not it.sw.there or it.sw.there() end
local function store() return FLT.Ess.Sub("mapBar", {}) end

local function set(it, v)
  if it.sw.get() == v then return end
  it.sw.set(v)
  FLT.SafeCall("MapBar", it.sw.redraw)
end
function MB.Toggle(it) store().before = nil; set(it, not it.sw.get()); MB.Paint() end
-- only this kind; when it is the only one already: back to what was on before (nothing known: everything)
function MB.Only(it)
  local d, alone, was = store(), it.sw.get(), {}
  for _, o in ipairs(MB.ITEMS) do
    if there(o) then
      was[o.key] = o.sw.get()
      if o ~= it and was[o.key] then alone = false end
    end
  end
  local before = d.before
  if not alone then d.before = was else d.before = nil end
  for _, o in ipairs(MB.ITEMS) do
    if there(o) then
      if alone then set(o, not before or before[o.key] ~= false) else set(o, o == it) end
    end
  end
  MB.Paint()
end

-- the nodes of this kind on the map shown
local function openList(owner, it)
  if it.opts then
    FLT.UI.OpenCascadeMenu(owner, function()
      local out = {}
      for i, o in ipairs(it.opts) do out[i] = { key = o[1], label = o[3] .. "  " .. L[o[2]], checked = Q().Get(o[1]) and true or false } end
      return out
    end, function(key)
      Q().Set(key, not Q().Get(key)) -- (MapQuests draws again by itself)
      if not it.sw.get() then set(it, true) end
      MB.Paint()
    end, 210)
    return
  end
  local P = pins()
  local map = WorldMapFrame:GetMapID()
  if #P.NodesOn(map, it.key) == 0 then return end
  FLT.UI.OpenCascadeMenu(owner, function()
    local out = { { key = "\1all", label = L["All"], checked = not P.AnyHidden(map, it.key) } }
    for _, n in ipairs(P.NodesOn(map, it.key)) do out[#out + 1] = { key = n.name, label = n.name .. "  |cff999999" .. n.count .. "|r", checked = not n.hidden } end
    return out
  end, function(key)
    if key == "\1all" then
      local show = P.AnyHidden(map, it.key)
      for _, n in ipairs(P.NodesOn(map, it.key)) do P.ShowNode(n.name, show) end
    else P.ShowNode(key, P.NodeHidden(key)) end
    if not it.sw.get() then it.sw.set(true) end -- (picked from the list: they want to see it)
    P.RefreshWorld(); MB.Paint()
  end, 170)
end

local function tip(self)
  local it = self.it
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:AddLine(L[it.label], 1, 0.82, 0)
  GameTooltip:AddLine(L["Click: show or hide on the map."], 1, 1, 1)
  GameTooltip:AddLine(L["Right click: only this. Again: as before."], 1, 1, 1)
  if it.sw.kind then GameTooltip:AddLine(L["The arrow: pick single nodes of this map."], 0.7, 0.7, 0.7)
  elseif it.opts then GameTooltip:AddLine(L["The arrow: which quests."], 0.7, 0.7, 0.7) end
  GameTooltip:Show()
end
local function hideTip() GameTooltip:Hide() end

local function create()
  bar = CreateFrame("Frame", "EssentialMapBar", WorldMapFrame)
  bar:SetFrameStrata("HIGH"); bar:SetFrameLevel(505); bar:SetHeight(MB.H); bar:EnableMouse(true)
  FLT.UI.FramedPanel(bar)
  bar.chips = {}
  for i, it in ipairs(MB.ITEMS) do
    local b = FLT.UI.GoldButton(bar, L[it.label], 78, 22, it.icon, 11)
    b.it = it
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, how) if how == "RightButton" then MB.Only(it) else MB.Toggle(it) end end)
    b:HookScript("OnEnter", tip); b:HookScript("OnLeave", hideTip)
    if it.sw.kind or it.opts then
      local a = FLT.UI.GoldButton(bar, "", 18, 22, nil, 11)
      a.arrow = a:CreateTexture(nil, "OVERLAY"); a.arrow:SetSize(10, 10); a.arrow:SetPoint("CENTER")
      FLT.SetTex(a.arrow, FLT.UI.ASSET_ROOT .. "chevron"); a.arrow:SetTexCoord(0, 0.5, 0, 1) -- (as the folding lists' headings)
      a:SetPoint("LEFT", b, "RIGHT", 1, 0)
      a:SetScript("OnClick", function(self) openList(self, it) end)
      a:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(it.opts and L["Which quests to show"] or L["Pick single nodes of this map"], 1, 0.82, 0); GameTooltip:Show()
      end)
      a:HookScript("OnLeave", hideTip)
      b.list = a
    end
    bar.chips[i] = b
  end
  local wait = 0
  bar:SetScript("OnUpdate", function(_, dt)
    wait = wait - dt
    if wait > 0 then return end
    wait = MB.EVERY
    MB.Place(); MB.Paint()
  end)
end

-- under the map; on its lower edge when there is no room
function MB.Place()
  local bottom = WorldMapFrame:GetBottom()
  local full = WorldMapFrame.IsMaximized and WorldMapFrame:IsMaximized()
  local inside = full or (bottom and bottom < MB.H + MB.GAP) or false
  if bar.inside == inside then return end
  bar.inside = inside
  bar:ClearAllPoints()
  if inside then bar:SetPoint("BOTTOM", WorldMapFrame.ScrollContainer or WorldMapFrame, "BOTTOM", 0, 4)
  else bar:SetPoint("TOPLEFT", WorldMapFrame, "BOTTOMLEFT", 0, -MB.GAP) end
end

function MB.Paint()
  if not bar then return end
  local x, map = 6, WorldMapFrame:GetMapID()
  for _, b in ipairs(bar.chips) do
    local it, show = b.it, there(b.it)
    if b.there ~= show then b.there = show; b:SetShown(show); if b.list then b.list:SetShown(show) end end
    if show then
      local on = it.sw.get()
      if b.on ~= on then
        b.on = on
        if on then b:SetLook(true); b:SetActive(true) else b:SetActive(false); b:SetLook(false) end
      end
      if b.x ~= x then b.x = x; b:ClearAllPoints(); b:SetPoint("LEFT", bar, "LEFT", x, 0) end
      x = x + b:GetWidth()
      if b.list then
        -- the arrow: gold while some nodes of this map are hidden, faint when this map has none
        local P = it.sw.kind and pins()
        if P and (b.map ~= map or b.rev ~= P.rev) then
          b.map, b.rev = map, P.rev
          local n = #P.NodesOn(map, it.key)
          b.list:SetAlpha(n > 0 and 1 or 0.35)
          if P.AnyHidden(map, it.key) then b.list.arrow:SetVertexColor(FLT.SkinC(1, 0.55, 0.1)) else b.list.arrow:SetVertexColor(1, 1, 1) end
        end
        x = x + 1 + b.list:GetWidth()
      end
      x = x + 5
    end
  end
  if bar.w ~= x then bar.w = x; bar:SetWidth(x + 1) end
end

function MB.Refresh()
  if not WorldMapFrame then return end
  if not (Q() and Q().Get("mapBar")) then if bar then bar:Hide() end; return end
  if not WorldMapFrame:IsShown() then return end
  if not bar then create() end
  bar:Show(); MB.Place(); MB.Paint()
end
function MB._bar() return bar end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  if not (WorldMapFrame and WorldMapFrame.HookScript) then return end
  FLT.OnMapShown(function() FLT.SafeCall("MapBar", MB.Refresh) end) -- (MapWatch.lua: no hook on the map with the Gamepad UI)
  FLT.OnMapHidden(function() if FLT.UI.CloseCascadeMenu then FLT.UI.CloseCascadeMenu() end end)
  if Q() and Q().On then Q().On("mapBar", MB.Refresh) end
end)
