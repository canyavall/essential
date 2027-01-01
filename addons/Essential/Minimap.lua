local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

local button

local function getAngle(y, x)
  if math.atan2 then return math.atan2(y, x) end
  if atan2 then return atan2(y, x) end
  if x == 0 then
    if y >= 0 then return math.pi / 2 else return -math.pi / 2 end
  end
  local a = math.atan(y / x)
  if x < 0 then a = a + math.pi end
  return a
end

-- The button sits on the rim of the minimap: half the minimap size plus a small
-- overhang, so it follows a bigger (or scaled) minimap like the buttons of other
-- addons. Square minimaps: the point is pushed out to the square's edge.
local function positionButton(angle)
  if not button or not Minimap then return end
  angle = angle or 225
  local half = (Minimap:GetWidth() or 140) / 2
  local radius = half + 5
  local r = math.rad(angle)
  local x, y = math.cos(r), math.sin(r)
  local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
  if shape == "SQUARE" then
    local m = math.max(math.abs(x), math.abs(y))
    if m > 0 then x, y = x / m, y / m end
    radius = half + 4
  end
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", x * radius, y * radius)
end
-- Placed again later (minimap size, the square option, 3 s after login) - but not when another addon took the button's dragging over:
-- SexyMap replaces OnDragStart / OnDragStop of every minimap button, keeps the place in its own settings and puts the button there
-- at login; our stale angle then moved it away again a moment later (6.9.0-beta21, Discord Aalwein / Ixenbay "Minimap button doesn't
-- stay in place on reload/relog": fine without SexyMap, wrong with it).
local ownDrag
FLT.PositionMinimapButton = function()
  if button and ownDrag and button.GetScript and button:GetScript("OnDragStart") ~= ownDrag then return end
  positionButton(OneForAllDB and OneForAllDB.minimapAngle or 225)
end

local function stopDragging(self)
  self:SetScript("OnUpdate", nil)
  self.dragging = nil
end

local function updateDragging(self)
  local mx, my = Minimap:GetCenter()
  if not mx or not my then return end

  local scale = UIParent:GetEffectiveScale()
  local cx, cy = GetCursorPosition()
  cx, cy = cx / scale, cy / scale

  local angle = math.deg(getAngle(cy - my, cx - mx))
  if angle < 0 then angle = angle + 360 end

  OneForAllDB.minimapAngle = angle
  positionButton(angle)
end

-- the logo in the chosen color: "round" (minimap button) or "card" (collector button)
local LOGO_COLORS = { red = true, blue = true, green = true, teal = true, violet = true, black = true } -- black: 6.2.11, user 17.11.
-- "bronze" (header test, user 31.10.): the logo of the window header - the turquoise file without colour, tinted
-- bronze-gold (FLT.TintLogo on every texture that shows it)
function FLT.LogoTexture(kind)
  local c = FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("logoColor")
  if not LOGO_COLORS[c] then c = "teal" end
  return "Interface\\AddOns\\Essential\\Assets\\logo_" .. kind .. "_" .. c
end
function FLT.TintLogo(tex, color)
  if not tex then return tex end
  local bronze = (color or (FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("logoColor"))) == "bronze"
  if tex.SetDesaturated then tex:SetDesaturated(bronze) end
  if bronze then tex:SetVertexColor(FLT.SkinC(1, 0.80, 0.45)) else tex:SetVertexColor(1, 1, 1) end
  return tex
end
function FLT.ApplyLogoColor()
  if button and button.icon then button.icon:SetTexture(FLT.LogoTexture("round")); FLT.TintLogo(button.icon) end
  local brand = FLT.UI and FLT.UI.brandLogo -- the window's own logo (top left)
  if brand then brand:SetTexture(FLT.LogoTexture("round")); FLT.TintLogo(brand) end
  if FLT.collectorIcon then FLT.collectorIcon:SetTexture(FLT.LogoTexture("card")); FLT.TintLogo(FLT.collectorIcon) end
  if FLT.collectorHi then FLT.collectorHi:SetTexture(FLT.LogoTexture("card")); FLT.TintLogo(FLT.collectorHi) end
  -- the LibDBIcon button that replaces ours with Leatrix Plus (6.2.13-beta23, Discord deyreth_redrock 21.11.: "can't change color
  -- of minimap button" - guessed cause: it always showed its own fixed picture); LibDataBroker passes the new icon on
  if FLT.ldbObj then
    FLT.ldbObj.icon = FLT.LogoTexture("round")
    local b = FLT.ldbIcon and FLT.ldbIcon.GetMinimapButton and FLT.ldbIcon:GetMinimapButton("OneForAll")
    if b and b.icon then FLT.TintLogo(b.icon) end
  end
end
-- QoL "logoSize" (6.2.11, user 17.11.): size of the OneForAll minimap button and of the collector button, 60 - 150 %.
-- Sizes, not SetScale: the minimap button keeps its centre on the ring (positionButton), the collector its corner.
function FLT.ApplyLogoSize()
  local s = (FLT.QoL and FLT.QoL.Get and tonumber(FLT.QoL.Get("logoSize")) or 100) / 100
  if s < 0.6 or s > 1.5 then s = 1 end
  if button then button:SetSize(31 * s, 31 * s); button.icon:SetSize(25 * s, 25 * s); button.hl:SetSize(31 * s, 31 * s) end
  local c = FLT.collectorIcon and FLT.collectorIcon:GetParent()
  if c then c:SetSize(34 * s, 42 * s) end
end

function FLT:CreateMinimapButton()
  if button or not Minimap then return end

  button = CreateFrame("Button", "OneForAllMinimapButton", Minimap)
  FLT.minimapButton = button
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")

  -- Same geometry as LibDBIcon (used by most addons), so the button matches
  -- other minimap buttons and button-collector bars.
  -- MiniMap-TrackingBorder contains transparent padding, so it must be
  -- anchored to the button's TOPLEFT without a manual offset.
  -- the round logo (5.7.3, user 26./27.10.) brings its own gold ring: no Blizzard border / background; about the size
  -- of the rings of other minimap buttons. Its color: QoL "logoColor" (turquoise by default, user 27.10.)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(FLT.LogoTexture("round")); FLT.TintLogo(icon)
  icon:SetSize(25, 25)
  icon:SetPoint("CENTER", 0, 0)
  button.icon = icon

  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  highlight:SetBlendMode("ADD")
  highlight:SetSize(31, 31)
  highlight:SetPoint("CENTER", 0, 0)
  button.hl = highlight
  FLT.ApplyLogoSize()

  -- Shift-right-click: the Crafting List (user 24.10.)
  button:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then
      if IsAltKeyDown and IsAltKeyDown() and FLT.SkillUp and FLT.SkillUp.ToggleLastGuide then FLT.SkillUp.ToggleLastGuide()
      elseif IsShiftKeyDown and IsShiftKeyDown() and FLT.CraftList then FLT.CraftList.Toggle() end
      return
    end
    if FLT.ToggleUI then FLT:ToggleUI() end
  end)

  ownDrag = function(self)
    self.dragging = true
    self:SetScript("OnUpdate", updateDragging)
  end
  button:SetScript("OnDragStart", ownDrag)

  button:SetScript("OnDragStop", stopDragging)
  button:SetScript("OnHide", stopDragging)

  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(FLT.DISPLAY_NAME or "Essential", 1, 0.82, 0)
    GameTooltip:AddLine(L["Left-click: Open / close"], 1, 1, 1)
    GameTooltip:AddLine(L["Shift-right-click: Crafting List"], 1, 1, 1)
    GameTooltip:AddLine(L["Alt-right-click: last Skill-Up guide"], 1, 1, 1)
    GameTooltip:AddLine(L["Drag: Move around the minimap"], 0.75, 0.75, 0.75)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)

  positionButton((OneForAllDB and OneForAllDB.minimapAngle) or 225)
  -- also in the game's AddOns list at the minimap (with ElvUI or a hidden button it is the way in, user 22.10.)
  if type(AddonCompartmentFrame) == "table" and type(AddonCompartmentFrame.RegisterAddon) == "function" and not FLT.compartmentAdded then
    FLT.compartmentAdded = true
    pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
      text = FLT.DISPLAY_NAME or "Essential", icon = FLT.LogoTexture("round"), notCheckable = true,
      func = function() if FLT.ToggleUI then FLT:ToggleUI() end end,
      funcOnEnter = function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT"); GameTooltip:AddLine(FLT.DISPLAY_NAME or "Essential", 1, 0.82, 0)
        GameTooltip:AddLine(L["Click: Open / close"], 1, 1, 1); GameTooltip:Show()
      end,
      funcOnLeave = function() GameTooltip:Hide() end,
    })
  end
  -- minimap size can change after login (other addons, UI scale)
  if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", FLT.PositionMinimapButton) end
  if C_Timer and C_Timer.After then C_Timer.After(3, FLT.PositionMinimapButton) end
  button:Show()
  FLT.RegisterLDBIcon()
  if FLT.MinimapCollectorRefresh then FLT.MinimapCollectorRefresh() end
end

-- Leatrix Plus gathers only LibDBIcon buttons in its button bag (6.2.5, Discord vkinglouie 11.11.: our button stayed at
-- the minimap). With Leatrix Plus loaded and its LibDBIcon / LibDataBroker there, OneForAll registers a LibDBIcon button
-- of the same use and hides its own; MinimapCollectorRefresh shows / hides it like our button.
-- 6.8.0-beta1 (Discord, Dream 02.12.: "I removed Leatrix Plus ... and the Data Broker button vanished ... Data Broker, for bars like
-- Bazooka Titan Panels"): the LibDataBroker launcher is made whenever an addon loaded LibDataBroker (Titan Panel, Bazooka,
-- ChocolateBar ... bring it along); only the LibDBIcon minimap button that replaces ours stays a Leatrix Plus thing.
function FLT.RegisterLDBIcon()
  if FLT.ldbIcon ~= nil then return FLT.ldbIcon end
  FLT.ldbIcon = false
  if type(LibStub) ~= "table" then return false end
  local LDB = LibStub("LibDataBroker-1.1", true)
  if not (LDB and LDB.NewDataObject) then return false end
  local obj = FLT.ldbObj or LDB:GetDataObjectByName("OneForAll") or LDB:NewDataObject("OneForAll", {
    type = "launcher", icon = FLT.LogoTexture("round"), -- in the chosen logo color (6.2.13-beta23)
    OnClick = function(_, mouse)
      if mouse == "RightButton" then
        if IsAltKeyDown and IsAltKeyDown() and FLT.SkillUp and FLT.SkillUp.ToggleLastGuide then FLT.SkillUp.ToggleLastGuide()
        elseif IsShiftKeyDown and IsShiftKeyDown() and FLT.CraftList then FLT.CraftList.Toggle() end
      elseif FLT.ToggleUI then FLT:ToggleUI() end
    end,
    OnTooltipShow = function(tt)
      tt:AddLine(FLT.DISPLAY_NAME or "Essential", 1, 0.82, 0)
      tt:AddLine(L["Left-click: Open / close"], 1, 1, 1)
      tt:AddLine(L["Shift-right-click: Crafting List"], 1, 1, 1)
      tt:AddLine(L["Alt-right-click: last Skill-Up guide"], 1, 1, 1)
    end,
  })
  if not obj then return false end
  FLT.ldbObj = obj
  local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  local LDBI = LibStub("LibDBIcon-1.0", true)
  if not (loaded and loaded("Leatrix_Plus") and LDBI and LDBI.Register) then return false end -- (the launcher alone, our own button stays)
  if type(OneForAllDB) ~= "table" then return false end
  OneForAllDB.ldbIcon = OneForAllDB.ldbIcon or {}
  if not pcall(LDBI.Register, LDBI, "OneForAll", obj, OneForAllDB.ldbIcon) then return false end
  FLT.ldbIcon = LDBI
  local b = LDBI.GetMinimapButton and LDBI:GetMinimapButton("OneForAll")
  if b and b.icon then FLT.TintLogo(b.icon) end -- bronze
  return LDBI
end
-- registered as early as possible (when our saved variables are there), so Leatrix Plus finds the button when it gathers
-- them; Leatrix_Plus loads before OneForAll (alphabetical), its libraries are there by then
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("ADDON_LOADED")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
      if name ~= "OneForAll" then return end
      self:UnregisterEvent("ADDON_LOADED")
      pcall(FLT.RegisterLDBIcon)
      return
    end
    self:UnregisterAllEvents()
    -- every addon is loaded now: a broker bar loading after us (Titan Panel ...) brought LibDataBroker only now (6.8.0-beta1)
    if not FLT.ldbObj then FLT.ldbIcon = nil; pcall(FLT.RegisterLDBIcon) end
  end)
end

-- QoL "mmMove" (Shift-drag moved the MinimapCluster, 5.7.3 - 6.2.0-beta43) is gone (beta44, user 07.11.): the client's
-- Edit Mode moves the minimap, and our SetPoint hook / SetUserPlaced fought it (it jumped back and was locked, taint).
-- The settings row only points to the Edit Mode now; the old saved values are dropped at login.
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if FLT.QoL and FLT.QoL.On then
      FLT.QoL.On("logoColor", FLT.ApplyLogoColor); FLT.QoL.On("logoSize", FLT.ApplyLogoSize)
    end
    local q = type(OneForAllDB) == "table" and OneForAllDB.qol
    if type(q) == "table" then q.mmMove, q.mmPos = nil, nil end
  end)
end
