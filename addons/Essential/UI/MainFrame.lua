local ADDON_NAME, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local unpack = unpack or table.unpack
local UI = FLT.UI

-- Main window: title bar, tab bar and the registered panels (see Widgets.lua).
local frame
local panels = {}      -- key -> panel frame
local tabButtons = {}  -- key -> tab button
local activeTab = nil
local defaultTab -- defined below (last used tab, else the first shown tab)

-- Panels are built the first time their tab is opened (saves memory for tabs
-- that are never used in a session).
local function ensurePanel(key)
  if panels[key] then return panels[key] end
  if not frame then return nil end
  for _, spec in ipairs(UI.panels) do
    if spec.key == key then
      -- 6.2.12-beta6 (Discord 18.11., "everything seems to overlap each other"): when the game stops a page half way (in
      -- combat it ends a script that runs too long), the half built page must not stay on screen over the others - its
      -- frames are hidden and it is built again next time
      local before = {}
      for _, c in ipairs({ frame:GetChildren() }) do before[c] = true end
      local ok, panel = pcall(spec.create, frame)
      if not ok then
        for _, c in ipairs({ frame:GetChildren() }) do if not before[c] then c:Hide() end end
        error(panel, 0)
      end
      if panel then
        panels[key] = panel; panel:Hide()
        if spec.combatLock and UI.CombatLock then UI.CombatLock(panel) end -- settings pages: locked in combat
        -- the window's refresh ran before this tab existed: catch up now
        if panel.Refresh then panel:Refresh() end
      end
      return panel
    end
  end
end
function UI.EnsurePanel(key) return ensurePanel(key) end
-- the tab a frame sits in (its key), nil when it is not part of a built tab (UI/Search.lua)
function UI.PanelKeyOf(f)
  local guard = 0
  while f and guard < 40 do
    for k, p in pairs(panels) do if p == f then return k end end
    f = f.GetParent and f:GetParent() or nil
    guard = guard + 1
  end
end

-- public API events PANEL_OPENED / PANEL_CLOSED (UI/Plugins.lua, 6.10.0): which tab the player sees - told when the window opens or
-- closes and when the tab changes
local toldTab, telling -- (telling: not while the window is being built - it is shown for a moment then)
local function tellTab()
  if not telling then return end
  local now = frame and frame:IsShown() and activeTab or nil
  if now == toldTab then return end
  local old = toldTab; toldTab = now
  if not FLT.Tell then return end
  if old then FLT.Tell("PANEL_CLOSED", old) end
  if now then FLT.Tell("PANEL_OPENED", now) end
end
-- the pages you came from (2026-12-17, user: "a go back arrow ... like breadcrumbs, when we move from a raid or dungeon to
-- quests"): every page change remembers the page left; the head's back button (decorateWindow) returns to it. A page keeps
-- what it showed (a dungeon, a quest), so going back lands where you were.
local history, goingBack = {}, false
UI.HISTORY_MAX = 20
function UI.PanelLabel(key)
  if key == "settings" then return L["Settings"] end
  for _, spec in ipairs(UI.panels or {}) do if spec.key == key then return L[spec.label] or key end end
  return key
end
local function paintBack() if UI.backButton then UI.backButton.paint(history) end end
local function setPanelTab(tab)
  local prev = activeTab
  activeTab = tab or defaultTab()
  if prev and prev ~= activeTab and not goingBack then
    history[#history + 1] = prev
    if #history > UI.HISTORY_MAX then table.remove(history, 1) end
  end
  paintBack()
  ensurePanel(activeTab)
  -- remember the tab per character: the window opens on it next time
  if activeTab ~= "settings" and type(OneForAllCharDB) == "table" then OneForAllCharDB.lastTab = activeTab end
  for key, panel in pairs(panels) do
    if key == activeTab then
      panel:Show()
      -- bag/bank changes while this tab was hidden: catch up now
      if panel.ofaStale then panel.ofaStale = nil; if panel.Refresh then panel:Refresh() end end
    else panel:Hide() end
  end
  for key, b in pairs(tabButtons) do
    if b.SetActive then b:SetActive(key == activeTab)
    elseif key == activeTab then b:LockHighlight() else b:UnlockHighlight() end
  end
  if UI.settingsButton then UI.settingsButton:SetActive(activeTab == "settings") end -- (title bar, 6.10.0-beta5)
  tellTab()
end

-- Window scaling: the layout is built for 1040x650 and scaled as a whole
-- (SetScale), so every tab keeps its proportions. Scale and position are
-- saved account-wide in OneForAllDB.window.
local BASE_W, BASE_H -- the look's (buildUI)
local MIN_SCALE, MAX_SCALE = 0.6, 1.4
-- The height can additionally be stretched (bottom-edge grip) so lists show
-- more rows; stored in OneForAllDB.window.height.

local applyHeight -- defined below; used by the scale grip as well

local function windowDB()
  if type(OneForAllDB) ~= "table" then return {} end
  OneForAllDB.window = OneForAllDB.window or {}
  return OneForAllDB.window
end

local function clampScale(s)
  s = tonumber(s) or 1
  if s < MIN_SCALE then s = MIN_SCALE elseif s > MAX_SCALE then s = MAX_SCALE end
  return math.floor(s * 100 + 0.5) / 100
end

-- Puts the window's top-left corner exactly on a screen pixel. Otherwise every
-- frame edge inside sits between two pixels and the game's pixel snapping makes
-- thin gold lines jump or change their brightness when the window moves or grows.
local function snapToPixels()
  local left, top = frame:GetLeft(), frame:GetTop()
  local s = frame:GetEffectiveScale()
  if not left or not top or not s or s <= 0 then return end
  local pl, pt = math.floor(left * s + 0.5) / s, math.floor(top * s + 0.5) / s
  if math.abs(pl - left) > 0.001 or math.abs(pt - top) > 0.001 then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pl, pt)
  end
end

local function savePosition()
  snapToPixels()
  local left, top = frame:GetLeft(), frame:GetTop()
  if not left or not top then return end
  local db = windowDB()
  db.left, db.top = left, top
end

-- Keeps the top-left corner in place on screen while the scale changes.
local function applyScale(newScale)
  newScale = clampScale(newScale)
  local oldScale = frame:GetScale() or 1
  local left, top = frame:GetLeft(), frame:GetTop()
  frame:SetScale(newScale)
  if left and top then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * oldScale / newScale, top * oldScale / newScale)
    savePosition()
  end
  windowDB().scale = newScale
  return newScale
end

local function createResizeGrip()
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -9, 9)
  grip:SetFrameLevel(frame:GetFrameLevel() + 20)
  local GRIP = UI.ASSET_ROOT .. "grip_resize"
  grip:SetNormalTexture(GRIP)
  grip:SetHighlightTexture(GRIP)
  local ht = grip:GetHighlightTexture(); if ht and ht.SetBlendMode then ht:SetBlendMode("ADD") end
  grip:SetPushedTexture(GRIP)
  FLT.SkinArtTex(grip:GetNormalTexture()); FLT.SkinArtTex(grip:GetHighlightTexture()); FLT.SkinArtTex(grip:GetPushedTexture())
  local pt = grip:GetPushedTexture(); if pt and pt.SetVertexColor then pt:SetVertexColor(FLT.SkinC(0.7, 0.6, 0.4)) end

  local dragging
  grip:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    dragging = true
    self:SetScript("OnUpdate", function()
      if not dragging then return end
      local cx = GetCursorPosition()                       -- screen pixels
      local parentScale = UIParent:GetEffectiveScale()
      local left = frame:GetLeft() * frame:GetEffectiveScale() -- screen pixels
      local width = cx - left
      if width > 0 then
        local s = clampScale(width / (BASE_W * parentScale))
        if math.abs(s - (frame:GetScale() or 1)) >= 0.01 then applyScale(s) end
      end
    end)
  end)
  local function stop(self)
    dragging = false
    self:SetScript("OnUpdate", nil)
    savePosition()
  end
  grip:SetScript("OnMouseUp", function(self) stop(self); applyHeight(frame:GetHeight()) end)
  grip:SetScript("OnHide", stop)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L["Resize window"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Drag to scale the whole window. /ess scale resets it."], 1, 1, 1, true)
    GameTooltip:AddLine(string.format(L["Current size: %d%%"], math.floor((frame:GetScale() or 1) * 100 + 0.5)), 0.72, 0.72, 0.72)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Largest height that still fits on screen at the current scale.
local function maxHeight()
  local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale()
  return math.max(BASE_H, math.floor(screenH / frame:GetEffectiveScale()) - 20)
end

local function clampHeight(h)
  h = tonumber(h) or BASE_H
  if h < BASE_H then h = BASE_H end
  if frame then local m = maxHeight(); if h > m then h = m end end
  return math.floor(h + 0.5)
end

applyHeight = function(h)
  h = clampHeight(h)
  frame:SetHeight(h)
  windowDB().height = (h > BASE_H) and h or nil
  return h
end

local function createHeightGrip()
  local grip = CreateFrame("Button", nil, frame)
  grip:SetSize(140, 16)
  grip:SetPoint("CENTER", frame, "BOTTOM", 0, 1) -- on the window's bottom line (user 27.10.)
  grip:SetFrameLevel(frame:GetFrameLevel() + 20)
  local bar = grip:CreateTexture(nil, "ARTWORK")
  bar:SetSize(64, 16); bar:SetPoint("CENTER")
  FLT.SetTex(bar, UI.ASSET_ROOT .. "grip_height"); bar:SetAlpha(0.8)
  local hi = grip:CreateTexture(nil, "HIGHLIGHT")
  hi:SetSize(64, 16); hi:SetPoint("CENTER")
  FLT.SetTex(hi, UI.ASSET_ROOT .. "grip_height"); hi:SetBlendMode("ADD")

  local dragging
  grip:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    dragging = true
    self:SetScript("OnUpdate", function()
      if not dragging then return end
      local _, cy = GetCursorPosition()                      -- screen pixels
      local eff = frame:GetEffectiveScale()
      local top = frame:GetTop() * eff                        -- screen pixels
      local h = (top - cy) / eff
      if math.abs(h - frame:GetHeight()) >= 1 then applyHeight(h) end
    end)
  end)
  local function stop(self)
    dragging = false
    self:SetScript("OnUpdate", nil)
  end
  grip:SetScript("OnMouseUp", stop)
  grip:SetScript("OnHide", stop)
  grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Window height"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Drag up or down to make the window taller and show more rows. /ess scale resets it."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Every page is in the side menu, unless its panel spec lists the classes it is meant for (spec.classes: Hunter Pets).
local function playerClass()
  if not UnitClass then return nil end
  local _, token = UnitClass("player")
  return token
end

function UI.IsTabVisible(key)
  for _, spec in ipairs(UI.panels) do
    if spec.key == key and spec.classes then
      local cls = playerClass()
      for _, c in ipairs(spec.classes) do if c == cls then return true end end
      return false
    end
  end
  return true
end

local NO_TAB = { settings = true } -- the gear button in the title bar

-- Start tab: the last used tab of this character, else the first shown tab.
function defaultTab()
  local last = type(OneForAllCharDB) == "table" and OneForAllCharDB.lastTab
  if type(last) == "string" and last ~= "settings" then
    for _, spec in ipairs(UI.panels) do if spec.key == last then return last end end
  end
  for _, spec in ipairs(UI.panels) do
    if not NO_TAB[spec.key] and UI.IsTabVisible(spec.key) then return spec.key end
  end
  return "settings"
end

-- Essential (merge plan v3, PLAN-merge.md): a side menu in EllesmereUI's style instead of the tab bar. Rows in groups, each
-- group in the panels' order; tabs no group names go under "More". Then the link groups (UI.NAV_LINKS): rows that open
-- something else (the bundled modules, Ess/Modules.lua). EllesmereUI's own modules are set up in EllesmereUI's options, not
-- listed here (user 17.12.2026). The menu scrolls when it is taller than the window.
local NAV = { head = 22, gap = 8, x = 18 } -- (its place, width and rows: FLT.Look)
local NAV_GROUPS = {
  -- (2026-12-22, user: "class and talents in Character should be from the selected character"): Character > Talents = his own
  -- talents, and the planner (one page since 2026-12-25); Inspect and Quality of Life are under More (user)
  { "Character", { armory = true, talents = true, essstats = true, essrep = true, esscal = true, essbank = true, pets = true } },
  { "Adventure", { essquests = true, dungeons = true, essmobs = true, essdrops = true, books = true } },
  { "Economy", { essauction = true, essgather = true, professions = true } },
  { "More" }, -- the rest: Guild, PvP, Inspect, Quality of Life; the modules are in the Settings (gear button)
}
local navNamed = {} -- the tabs a group names: not under "More"
for _, g in ipairs(NAV_GROUPS) do for key in pairs(g[2] or {}) do navNamed[key] = true end end
local navHeads, linkRows = {}, {}
local makeNavItem -- defined below
local navScroll, navChild
-- the rows' parent: the scroll child of the menu's scroll frame (its bar shows only while the menu does not fit)
local function navParent()
  if not navChild then
    navScroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    local look = FLT.Look
    local side, x = "LEFT", look.nav == "card" and 13 or 1 -- (in its card, lookHead)
    if look.side == "right" then side, x = "RIGHT", -x end
    navScroll:SetPoint("TOP" .. side, x, -look.menuTop); navScroll:SetPoint("BOTTOM" .. side, x, look.menuLow); navScroll:SetWidth(UI.MENU_W - 2)
    navChild = CreateFrame("Frame", nil, navScroll); navChild:SetSize(UI.MENU_W - 2, 1)
    navScroll:SetScrollChild(navChild)
    local bar = navScroll.ScrollBar
    if bar and bar.ClearAllPoints then
      bar:ClearAllPoints(); bar:SetPoint("TOPRIGHT", navScroll, "TOPRIGHT", -2, -16); bar:SetPoint("BOTTOMRIGHT", navScroll, "BOTTOMRIGHT", -2, 16)
    end
    UI.AutoHideScrollBar(navScroll)
    UI.WheelStep(navScroll, look.row * 2)
  end
  return navChild
end
local function navHead(i, text)
  local h = navHeads[i]
  if FLT.Look.nav == "rail" then -- no room for words: a short line between the groups
    if not h then
      h = navParent():CreateTexture(nil, "ARTWORK"); navHeads[i] = h
      h:SetColorTexture(1, 1, 1, 0.16); h:SetSize(24, 1)
    end
    return h
  end
  if not h then
    h = FLT.NewFS(navParent(), nil, "OVERLAY", "GameFontNormalSmall"); navHeads[i] = h
    do local font, _, flags = h:GetFont(); if font then h:SetFont(font, 10, flags) end end
    h:SetTextColor(1, 1, 1, 0.41)
  end
  h:SetText(string.upper(L[text]))
  return h
end
-- link groups: { title, rows = { { label, onClick, shown (function, optional), glyph (optional) } } }
UI.NAV_LINKS = {}

function UI.OpenTab(key) setPanelTab(key) end

function UI.LayoutTabs()
  if not frame then return end
  local look = FLT.Look
  local rail = look.nav == "rail"
  local y, used, w, host = 0, {}, UI.MENU_W - 2, navParent()
  local function put(b)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -y); b:SetWidth(w); b:Show()
    y = y + look.row
  end
  local function group(i, title, rows)
    if #rows == 0 then if navHeads[i] then navHeads[i]:Hide() end; return end
    local h = navHead(i, title); h:ClearAllPoints(); h:SetPoint("TOPLEFT", host, "TOPLEFT", rail and (w - 24) / 2 or NAV.x - 1, -(y + (rail and 4 or 8)))
    h:SetShown(not rail or y > 0)
    y = y + (not rail and NAV.head or y > 0 and 9 or 0)
    for _, b in ipairs(rows) do put(b) end
    if not rail then y = y + NAV.gap end
  end
  for gi, g in ipairs(NAV_GROUPS) do
    local rows = {}
    for _, spec in ipairs(UI.panels) do
      local b = tabButtons[spec.key]
      if b and not used[spec.key] and (g[2] and g[2][spec.key] or not g[2] and not navNamed[spec.key]) and UI.IsTabVisible(spec.key) then
        used[spec.key] = true; rows[#rows + 1] = b
      end
    end
    group(gi, g[1], rows)
  end
  for key, b in pairs(tabButtons) do if not used[key] then b:Hide() end end
  for li, lg in ipairs(UI.NAV_LINKS) do
    local rows = {}
    for ri, r in ipairs(lg.rows) do
      local id = li .. ":" .. ri
      local b = linkRows[id]
      if not r.shown or r.shown() then
        if not b then
          b = makeNavItem(host, L[r.label], nil, r.glyph or (UI.ASSET_ROOT .. "icon_plugin")); linkRows[id] = b
          b:SetScript("OnClick", function() FLT.SafeCall("Nav", r.onClick) end)
        end
        rows[#rows + 1] = b
      elseif b then b:Hide() end
    end
    group(#NAV_GROUPS + li, lg.title, rows)
  end
  host:SetHeight(math.max(1, y))
end

-- Tab button: same plate skin as the gold buttons; the active tab glows.
-- header test: a small glyph in front of each tab name (Assets/tab_icons, 4x2 atlas, own art: tools/art/tab_icons.py)
local TAB_GLYPH = { settings = 7, armory = 0, dungeons = 1, professions = 2, qol = 3, talents = 4, books = 5, pets = 6 }
-- a page's tab: the name over a line (look.tabs = "line") or a button. b:SetActive(on), b:SetLabel(text)
function UI.TabButton(parent, text, w, h)
  local look = FLT.Look
  local b = CreateFrame("Button", nil, parent); b:SetSize(w, h)
  local label = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormal"); label:SetText(text); label:SetPoint("CENTER", 0, look.tabs and 1 or 0)
  do local font, _, flags = label:GetFont(); if font then label:SetFont(font, 13, flags) end end
  local plate = not look.tabs and UI.Plate(b, h) or nil
  local line = look.tabs and UI.GlowLine(b, "BOTTOM", 1) or nil
  local shine = look.tabs and b:CreateTexture(nil, "BACKGROUND") or nil
  if shine then
    shine:SetPoint("BOTTOMLEFT"); shine:SetPoint("BOTTOMRIGHT"); shine:SetHeight(math.floor(h * 0.7)); shine:SetColorTexture(1, 1, 1, 1)
    local a = look.accent
    if not (shine.SetGradient and CreateColor and pcall(shine.SetGradient, shine, "VERTICAL", CreateColor(a[1], a[2], a[3], 0.16), CreateColor(a[1], a[2], a[3], 0))) then shine:Hide(); shine = nil end
  end
  local on, over = false, false
  local function paint()
    if plate then plate:SetActive(on) end
    if line then line:SetShown(on) end
    if shine then shine:SetShown(on) end
    label:SetAlpha(on and 1 or over and 0.86 or 0.58)
  end
  label:SetTextColor(1, 1, 1)
  b._label = label
  function b:ContentWidth() return math.ceil(label:GetStringWidth() or 60) end
  function b:SetActive(v) on = v and true or false; paint() end
  function b:SetLabel(t)
    label:SetText(t or "")
    local need = b:ContentWidth() + 22
    if need > (b:GetWidth() or 0) then b:SetWidth(need) end
  end
  b:HookScript("OnEnter", function() over = true; paint() end)
  b:HookScript("OnLeave", function() over = false; paint() end)
  paint()
  return b
end
-- Essential: a side menu row (UI.LayoutTabs): glyph + name, white text at 60 % (86 % hovered); the open page at 100 % with
-- the accent bar on its left and a light plate. In a rail only the glyph (the name in the tooltip), in a card a round plate.
function makeNavItem(parent, text, key, glyph)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(UI.MENU_W - 2, FLT.Look.row)
  local sel = b:CreateTexture(nil, "BACKGROUND", nil, 2); sel:SetAllPoints(); sel:SetColorTexture(1, 1, 1, 0.05)
  local bar = b:CreateTexture(nil, "ARTWORK"); bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT"); bar:SetWidth(3)
  bar:SetColorTexture(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 1)
  local hov = b:CreateTexture(nil, "HIGHLIGHT"); hov:SetAllPoints(); hov:SetColorTexture(1, 1, 1, 0.03)
  local label = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormal")
  do local font, _, flags = label:GetFont(); if font then label:SetFont(font, 13, flags) end end
  label:SetText(text); label:SetJustifyH("LEFT")
  local gi = key and TAB_GLYPH[key]
  local ic = b:CreateTexture(nil, "OVERLAY"); ic:SetSize(16, 16); ic:SetPoint("LEFT", NAV.x - 1, 0)
  if gi then
    local x, y = (gi % 4) * 0.25, math.floor(gi / 4) * 0.5
    FLT.SetTex(ic, UI.ASSET_ROOT .. "tab_icons"); ic:SetTexCoord(x, x + 0.25, y, y + 0.5); ic:SetDesaturated(true)
  elseif glyph then
    FLT.SetTex(ic, glyph); ic:SetDesaturated(true)
    if glyph:find("^Interface\\Icons\\") then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
  else ic:Hide() end
  label:SetPoint("LEFT", ic, "RIGHT", 9, 0); label:SetPoint("RIGHT", -8, 0)
  b._label, b.glyph = label, ic
  local on, over = false, false
  local paint = function()
    label:SetTextColor(1, 1, 1, on and 1 or (over and 0.86 or 0.60))
    ic:SetVertexColor(1, 1, 1, on and 1 or (over and 0.80 or 0.55))
    sel:SetShown(on); bar:SetShown(on)
  end
  local nav = FLT.Look.nav
  if FLT.Look.art then -- like the game's lists: gold names, the open one white on a light bar
    local a, w = FLT.Look.accent, FLT.Look.white
    for _, t in ipairs({ sel, hov }) do t:SetTexture(UI.ART.bar); t:SetBlendMode("ADD"); t:SetVertexColor(a[1], a[2], a[3], t == sel and 0.75 or 0.35) end
    bar:SetAlpha(0)
    function paint()
      local c = (on or over) and w or a
      label:SetTextColor(c[1], c[2], c[3], 1); ic:SetVertexColor(c[1], c[2], c[3], on and 1 or 0.85); sel:SetShown(on)
    end
  elseif nav == "rail" then
    label:Hide(); ic:Show(); ic:SetSize(20, 20); ic:ClearAllPoints(); ic:SetPoint("CENTER")
    b:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, FLT.Look.side == "right" and "ANCHOR_LEFT" or "ANCHOR_RIGHT"); GameTooltip:SetText(text); GameTooltip:Show() end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  elseif nav == "card" then
    local a, p = FLT.Look.buttonOn, FLT.Look.accent
    local inner = CreateFrame("Frame", nil, b); inner:SetPoint("TOPLEFT", 8, 0); inner:SetPoint("BOTTOMRIGHT", -8, 0)
    local round = UI.RoundRect(b, inner, "BACKGROUND", 1, 6, 0, 1, 1, 1, 1); round:SetPlain(a[1], a[2], a[3], 0.95)
    sel:SetAlpha(0); bar:SetAlpha(0); hov:SetAlpha(0)
    local draw = paint
    function paint() draw(); round:SetShown(on); if on then label:SetTextColor(p[1], p[2], p[3]) end end
  end
  b:HookScript("OnEnter", function() over = true; paint() end)
  b:HookScript("OnLeave", function() over = false; paint() end)
  function b:SetActive(v) on = v and true or false; paint() end
  function b:ContentWidth() return 25 + math.ceil(label:GetStringWidth() or 60) end
  paint()
  return b
end

-- what the look draws in the window itself: ember a low head with a light under it, a line beside the menu and light along the bottom;
-- grove light from above, the menu's card and a treeline; onyx the
-- black rail, a thin line under the head and a short crimson bar over the name
local function lookHead(look)
  local W, H = frame:GetWidth(), look.headH
  local function plain(sub, r, g, b, a) local t = frame:CreateTexture(nil, "BORDER", nil, sub); t:SetColorTexture(r, g, b, a); return t end
  local function fade(sub, dir, c1, a1, c2, a2)
    local t = plain(sub, 1, 1, 1, 1)
    if not (t.SetGradient and CreateColor and pcall(t.SetGradient, t, dir, CreateColor(c1[1], c1[2], c1[3], a1), CreateColor(c2[1], c2[2], c2[3], a2))) then t:Hide() end
    return t
  end
  local g, rule = look.glow, look.rule
  -- the menu's side: SIDE of the window, s = 1 into it from the left, -1 from the right. On the right the menu starts under the head
  -- (the buttons are there), so the head goes across the whole window: x0 = where it starts
  local right = look.side == "right"
  local SIDE, s, x0 = right and "RIGHT" or "LEFT", right and -1 or 1, right and 1 or UI.MENU_W
  local function strip(t, top, low) t:SetPoint("TOP" .. SIDE, s, -top); t:SetPoint("BOTTOM" .. SIDE, s, low); t:SetWidth(UI.MENU_W - 1) end
  local function beside(t, top) t:SetPoint("TOP" .. SIDE, s * UI.MENU_W, -top); t:SetPoint("BOTTOM" .. SIDE, s * UI.MENU_W, 1); t:SetWidth(1) end
  if look.nav == "card" then
    UI.GlowBar(frame, "BORDER", 6, g, g, 0.13):SetPoints("TOPLEFT", frame, "TOPLEFT", 18, -2, "TOPRIGHT", frame, "TOPRIGHT", -18, -2, 70)
    local card = CreateFrame("Frame", nil, frame); card:SetWidth(UI.MENU_W + 2)
    card:SetPoint("TOP" .. SIDE, s * 12, -look.menuTop + 8); card:SetPoint("BOTTOM" .. SIDE, s * 12, look.menuLow - 10)
    UI.Card(card, card, 8, { 0.28, 0.25, 0.20, 0.90 }, { 0.050, 0.050, 0.054, 0.95 }, "BACKGROUND", 0)
    for i = 0, 1 do -- (the picture twice; its ends fit together)
      local t = plain(6, 1, 1, 1, 1); t:SetTexture(UI.ASSET_ROOT .. "look_trees"); t:SetVertexColor(rule[1] * 0.55, rule[2] * 0.55, rule[3] * 0.55, 0.55)
      t:SetSize((W - 28) / 2, 58); t:SetPoint("BOTTOMLEFT", 14 + i * (W - 28) / 2, 1)
    end
  elseif look.nav == "rail" then
    local a = look.accent
    local rail = plain(4, 0, 0, 0, 0.75); UI.MarkBG(rail, "base"); strip(rail, right and 73 or 9, 9)
    beside(plain(7, 1, 1, 1, 0.12), right and 73 or 1)
    local line = plain(7, 1, 1, 1, 0.12); line:SetPoint("TOPLEFT", x0, -72); line:SetPoint("TOPRIGHT", -1, -72); line:SetHeight(1)
    local bar = plain(7, a[1], a[2], a[3], 1); bar:SetPoint("TOPLEFT", look.left + UI.PANEL_INSET, -72); bar:SetSize(96, 3)
    local glow = fade(6, "VERTICAL", g, 0, g, 0.10); glow:SetPoint("TOPLEFT", x0 + 1, -1); glow:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -9, -72)
  elseif look.art then -- a darker menu and engraved lines: a dark one beside a light one
    local x, H2 = UI.MENU_W, H - 6
    local strip = plain(4, 0, 0, 0, 0.42); UI.MarkBG(strip, "base"); strip:SetPoint("TOPLEFT", 1, -1); strip:SetPoint("BOTTOMLEFT", 1, 1); strip:SetWidth(x - 1)
    local top = plain(4, 0, 0, 0, 0.30); UI.MarkBG(top, "base"); top:SetPoint("TOPLEFT", x, -1); top:SetPoint("TOPRIGHT", -1, -1); top:SetHeight(H2)
    for i = 0, 1 do
      local r, gr, b, a = 0, 0, 0, 0.9; if i == 1 then r, gr, b, a = rule[1], rule[2], rule[3], 0.55 end
      local side = plain(7, r, gr, b, a); side:SetPoint("TOPLEFT", x + i, -1); side:SetPoint("BOTTOMLEFT", x + i, 1); side:SetWidth(1)
      local line = plain(7, r, gr, b, a); line:SetPoint("TOPLEFT", 1, -H2 - i); line:SetPoint("TOPRIGHT", -1, -H2 - i); line:SetHeight(1)
    end
  elseif look.nav == "left" then
    local x, top = x0, right and H + 1 or 1
    local menu = frame:CreateTexture(nil, "BORDER", nil, 4); UI.MarkBG(menu, "base") -- the menu's own darker strip
    strip(menu, top, 1); menu:SetColorTexture(FLT.SkinC(0.048, 0.040, 0.032, 1))
    local head = fade(6, "VERTICAL", g, 0.16, g, 0); head:SetPoint("TOPLEFT", x + 1, -H + 46); head:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -1, -H)
    local line = plain(7, rule[1], rule[2], rule[3], 1); line:SetPoint("TOPLEFT", x, -H); line:SetPoint("TOPRIGHT", -1, -H); line:SetHeight(1)
    UI.GlowBar(frame, "BORDER", 7, g, { 0.45, 0.85, 0.95 }, 0.95):SetPoints("TOPLEFT", frame, "TOPLEFT", x + 160, -H + 1, "TOPRIGHT", frame, "TOPRIGHT", -40, -H + 1, 2)
    beside(plain(7, rule[1], rule[2], rule[3], 0.8), top)
    local low = fade(6, "VERTICAL", { g[1] * 0.7, g[2] * 0.7, g[3] }, 0.12, g, 0); low:SetHeight(80)
    low:SetPoint("BOTTOMLEFT", 1, 1); low:SetPoint("BOTTOMRIGHT", -1, 1)
  else
    local a = look.accent
    local l = fade(6, "HORIZONTAL", a, 0.10, g, 0.04); l:SetPoint("TOPLEFT", 2, -2); l:SetSize(W / 2 - 2, 64)
    local r = fade(6, "HORIZONTAL", g, 0.04, g, 0.16); r:SetPoint("TOPRIGHT", -2, -2); r:SetSize(W / 2 - 2, 64)
    local line = plain(6, rule[1], rule[2], rule[3], 0.55); line:SetPoint("TOPLEFT", UI.PANEL_INSET, -98); line:SetPoint("TOPRIGHT", -UI.PANEL_INSET, -98); line:SetHeight(1)
  end
end
-- The window's own background, line and head over the template's; the template's parts are hidden.
local function decorateWindow()
  -- the template's backgrounds have square corners that stick out of the
  -- rounded line, so they are hidden and replaced by an own rounded background
  for _, r in ipairs({ frame:GetRegions() }) do
    if r.GetObjectType and r:GetObjectType() == "Texture" then r:SetAlpha(0) end
  end
  if type(frame.Inset) == "table" and type(frame.Inset.NineSlice) == "table" then frame.Inset.NineSlice:SetAlpha(0) end
  if FLT.Look.art then UI.MarkBG(UI.Stone(frame, -7, 0), "base")
  else UI.MarkBG(UI.RoundRect(frame, frame, "BACKGROUND", -7, 8, 1, 0.065, 0.058, 0.048, 0.97), "base") end
  if type(frame.Inset) == "table" and type(frame.Inset.Bg) == "table" then UI.MarkBG(frame.Inset.Bg, "base") end
  if type(frame.NineSlice) == "table" then frame.NineSlice:SetAlpha(0) end
  for _, k in ipairs({ "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner", "TopBorder", "BottomBorder", "LeftBorder", "RightBorder" }) do
    if type(frame[k]) == "table" and frame[k].SetAlpha then frame[k]:SetAlpha(0) end
  end
  if type(frame.TitleBg) == "table" and frame.TitleBg.SetAlpha then frame.TitleBg:SetAlpha(0) end
  local deco = CreateFrame("Frame", nil, frame)
  deco:SetAllPoints()
  deco:SetFrameLevel(frame:GetFrameLevel() + 18)
  UI.WindowFrame(deco, frame) -- shared with the popups (UI/Widgets.lua)
  lookHead(FLT.Look)
  -- the gold top edge covers the template's title position: move the title down
  if type(frame.TitleText) == "table" and frame.TitleText.ClearAllPoints then
    frame.TitleText:ClearAllPoints(); frame.TitleText:SetPoint("TOP", frame, "TOP", 0, -10)
  end
  -- own close button in the gold plate style, centred in the title bar left
  -- of the ornate corner (the template's red button is hidden)
  if type(frame.CloseButton) == "table" and frame.CloseButton.Hide then frame.CloseButton:Hide() end
  local close = UI.GoldButton(frame, "", 30, 26, UI.ASSET_ROOT .. "icon_close", 11)
  -- header test: boxed buttons at the banner's top right
  close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -12)
  close:SetFrameLevel(frame:GetFrameLevel() + 25)
  if close.icon then close.icon:ClearAllPoints(); close.icon:SetSize(14, 14); close.icon:SetPoint("CENTER", 0, 0) end
  close:SetScript("OnMouseDown", nil); close:SetScript("OnMouseUp", nil)
  close:SetScript("OnClick", function() frame:Hide() end)
  close:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(CLOSE or "Close"); GameTooltip:Show() end)
  close:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- bug report button left of the close button (the skin button is gone since 5.7.3, user 27.10.)
  local bugBtn = UI.GoldButton(frame, "", 30, 26, UI.ASSET_ROOT .. "icon_bug", 11)
  bugBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
  bugBtn:SetFrameLevel(frame:GetFrameLevel() + 25)
  if bugBtn.icon then
    bugBtn.icon:ClearAllPoints(); bugBtn.icon:SetSize(14, 14); bugBtn.icon:SetPoint("CENTER", 0, 0)
    bugBtn.icon:SetVertexColor(FLT.SkinC(1, 0.80, 0.30))
  end
  bugBtn:SetScript("OnMouseDown", nil); bugBtn:SetScript("OnMouseUp", nil)
  bugBtn:SetScript("OnClick", function() UI.ShowBugReport() end)
  bugBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Report a bug"])
    GameTooltip:AddLine(L["Where to report bugs and ideas (our Discord), with your last errors to copy."], 1, 1, 1)
    GameTooltip:Show()
  end)
  bugBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- Discord left of the bug button (5.7.3, user 24.10.): opens the links to copy. beta25 (user 07.12.2026: "das icon aendern in ein
  -- Herz, als tooltip 'Support the project and join the community' ... kofi link und discord link sollen da drin sein"): a heart
  local dcBtn = UI.GoldButton(frame, "", 30, 26, UI.ASSET_ROOT .. "icon_heart", 11)
  dcBtn:SetPoint("RIGHT", bugBtn, "LEFT", -6, 0)
  dcBtn:SetFrameLevel(frame:GetFrameLevel() + 25)
  if dcBtn.icon then
    dcBtn.icon:ClearAllPoints(); dcBtn.icon:SetSize(14, 14); dcBtn.icon:SetPoint("CENTER", 0, 0)
    dcBtn.icon:SetVertexColor(FLT.SkinC(1, 0.80, 0.30))
  end
  dcBtn:SetScript("OnMouseDown", nil); dcBtn:SetScript("OnMouseUp", nil)
  dcBtn:SetScript("OnClick", function() GameTooltip:Hide(); UI.ShowDiscord() end)
  dcBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(L["Community and support"])
    GameTooltip:Show()
  end)
  dcBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- the bug report and community buttons are hidden for now (user 21.12.2026: "remove the community button and the bug report
  -- for now"): UI.SHOW_COMMUNITY = true brings them back
  bugBtn:SetShown(UI.SHOW_COMMUNITY == true); dcBtn:SetShown(UI.SHOW_COMMUNITY == true)

  -- Settings left of Discord (6.10.0-beta5, user 05.12.2026): the gear that was the last tab; a second click goes back to the
  -- tab you came from. Lit while the Settings page is open. Next to the close button while the two above are hidden.
  local setBtn = UI.GoldButton(frame, "", 30, 26, UI.ASSET_ROOT .. "tab_icons", 11)
  if UI.SHOW_COMMUNITY then setBtn:SetPoint("RIGHT", dcBtn, "LEFT", -6, 0) else setBtn:SetPoint("RIGHT", close, "LEFT", -6, 0) end
  setBtn:SetFrameLevel(frame:GetFrameLevel() + 25)
  if setBtn.icon then
    setBtn.icon:ClearAllPoints(); setBtn.icon:SetSize(14, 14); setBtn.icon:SetPoint("CENTER", 0, 0)
    setBtn.icon:SetTexCoord(0.75, 1, 0.5, 1) -- the gear of the tab glyphs (tools/art/tab_icons.py)
    setBtn.icon:SetVertexColor(FLT.SkinC(1, 0.80, 0.30))
  end
  setBtn:SetScript("OnMouseDown", nil); setBtn:SetScript("OnMouseUp", nil)
  setBtn:SetScript("OnClick", function()
    if PlaySound and type(SOUNDKIT) == "table" and SOUNDKIT.IG_CHARACTER_INFO_TAB then pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
    if activeTab == "settings" then setPanelTab(defaultTab()) else setPanelTab("settings") end
  end)
  setBtn:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Settings"]); GameTooltip:Show() end)
  setBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.settingsButton = setBtn
  -- back to the page before (setPanelTab's history): "< Dungeons & Raids" over the page's top left; the tooltip shows the trail
  if FLT.Look.backX then
    local back = UI.GoldButton(frame, "", 190, 24, nil, 11)
    if FLT.Look.nav == "top" then back:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -UI.PANEL_INSET, -70)
    else back:SetPoint("TOPLEFT", frame, "TOPLEFT", FLT.Look.backX, -26) end
    back:SetFrameLevel(frame:GetFrameLevel() + 25)
    back:SetScript("OnClick", function() UI.GoBack() end)
    back:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
      GameTooltip:SetText(L["Back"])
      local trail = {}
      for i = math.max(1, #history - 4), #history do trail[#trail + 1] = UI.PanelLabel(history[i]) end
      trail[#trail + 1] = "|cffffffff" .. UI.PanelLabel(activeTab) .. "|r"
      GameTooltip:AddLine(table.concat(trail, "  >  "), 0.75, 0.75, 0.75, true)
      GameTooltip:Show()
    end)
    back:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function back.paint(h)
      back:SetShown(#h > 0)
      if #h > 0 then back:SetLabel("<  " .. UI.PanelLabel(h[#h])) end
    end
    back.paint(history)
    UI.backButton = back
  end
  -- the search over the whole addon, left of Settings (6.13.0-beta11, UI/Search.lua)
  if UI.AttachSearch then FLT.SafeCall("Search", UI.AttachSearch, frame, setBtn) end
end

local function buildUI()
  local look = FLT.Look
  BASE_W, BASE_H = look.baseW, look.baseH
  frame = CreateFrame("Frame", "OneForAllFrame", UIParent, "BasicFrameTemplateWithInset")
  UI.mainWindow = frame -- backgrounds inside it follow the window opacity (UI.MarkBG)
  frame:SetSize(BASE_W, BASE_H)
  UI.SetShadow(UI.GetShadow())
  frame:SetMovable(true); frame:EnableMouse(true)
  -- 6.16.0-beta16 (user 13.12.2026: "bei blizzard fenstern ist immer das aktive im vordergrund. bei uns ist das addon fenster immer im
  -- vordergrund"): the strata of the game's windows (character, bags, spellbook ...), so the one clicked last comes to the front - ours
  -- with SetToplevel like theirs, and to the front when it opens. (Before: DIALOG, above everything; the world map still covers it.)
  frame:SetFrameStrata("MEDIUM"); frame:SetToplevel(true)
  frame:HookScript("OnShow", function(self) self:Raise() end)
  frame:SetClampedToScreen(true)
  -- moved from the first pixel like the game's windows (6.16.0-beta17, user 13.12.2026: "die maus laeuft dann erst ca 5mm ... und dann
  -- kommt erst das fenster mit" - a drag starts only after the game's drag threshold)
  frame:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then self:StartMoving(); self._ofaMoving = true end end)
  frame:SetScript("OnMouseUp", function(self)
    if not self._ofaMoving then return end
    self._ofaMoving = nil; self:StopMovingOrSizing(); savePosition()
  end)
  frame:HookScript("OnHide", function(self) if self._ofaMoving then self._ofaMoving = nil; self:StopMovingOrSizing(); savePosition() end end)

  local db = windowDB()
  frame:SetScale(clampScale(db.scale or 1))
  db.moveAlpha = nil -- "opacity while moving" (5.6.1-beta3) was removed again
  frame:HookScript("OnShow", function() UI.ApplyWindowAlpha(true) end)
  if db.left and db.top then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", db.left, db.top)
  else
    frame:SetPoint("CENTER")
  end
  frame:HookScript("OnShow", function() snapToPixels() end)
  decorateWindow()
  createResizeGrip()
  createHeightGrip()
  applyHeight(db.height or BASE_H)
  frame.TitleText:SetText(UI.DISPLAY_NAME)
  frame.TitleText:SetTextColor(FLT.TextC(1, 0.82, 0))
  -- header test: the logo with the name on the banner's dark left side
  -- (instead of the title line)
  frame.TitleText:Hide()
  do
    local logo = frame:CreateTexture(nil, "ARTWORK"); logo:SetSize(look.logo, look.logo); logo:SetPoint("LEFT", frame, "TOPLEFT", 16, look.nav == "left" and look.logo < 48 and -look.headH / 2 or -38)
    local inRail = look.nav == "rail" and look.side == "left"
    if inRail then logo:SetSize(40, 40); logo:ClearAllPoints(); logo:SetPoint("CENTER", frame, "TOPLEFT", UI.MENU_W / 2, -38) end
    FLT.SetTex(logo, FLT.LogoTexture and FLT.LogoTexture("round") or (UI.ASSET_ROOT .. "minimap_icon"))
    if look.art then -- the round portrait of the game's windows
      local border = frame:CreateTexture(nil, "OVERLAY"); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
      border:SetSize(122, 122); border:SetPoint("TOPLEFT", logo, "TOPLEFT", -14, 13)
    end
    if FLT.TintLogo then FLT.TintLogo(logo) end -- in the colour picked under Quality of Life > Minimap (2026-12-23; was always bronze)
    UI.brandLogo = logo
    local name = FLT.NewFS(frame, nil, "OVERLAY", "GameFontNormalHuge"); name:SetPoint("LEFT", logo, "RIGHT", inRail and 27 or 12, 0)
    do local font, _, flags = name:GetFont(); if font then name:SetFont(font, look.name, flags) end end
    name:SetText(UI.DISPLAY_NAME); name:SetTextColor(FLT.TextC(1, 0.93, 0.80))
    if FLT.Ess and FLT.Ess.ViewSelector then FLT.SafeCall("View", FLT.Ess.ViewSelector, frame, name) end -- Essential: class + archetype
    -- the addon version at the bottom right, left of the resize grip (user 05.11.)
    local ver = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("Essential", "Version"))
      or (GetAddOnMetadata and GetAddOnMetadata("Essential", "Version"))
    if ver then
      local vfs = FLT.NewFS(frame, nil, "OVERLAY", "GameFontDisableSmall"); vfs:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", look.side == "right" and look.nav ~= "card" and -look.right - 12 or -40, 4)
      vfs:SetText(L["Version"] .. " " .. ver)
    end
  end

  if frame.Inset and frame.Inset.Bg then frame.Inset.Bg:SetVertexColor(FLT.SkinC(0.11, 0.085, 0.055, 0.98)) end
  if frame.Inset and frame.Inset.Bg then frame.Inset.Bg:SetAlpha(0) end -- header test: the banner shows through

  -- Close with Escape.
  if UISpecialFrames then
    local found = false
    for _, name in ipairs(UISpecialFrames) do
      if name == frame:GetName() then found = true; break end
    end
    if not found then table.insert(UISpecialFrames, frame:GetName()) end
  end

  -- Tabs sit directly below the title bar, in the order given by each
  -- panel's "order" value.
  for _, spec in ipairs(UI.panels) do if not NO_TAB[spec.key] then
    local key = spec.key
    local b = makeNavItem(navParent(), L[spec.label], key, spec.glyph or spec.icon) -- (Essential: side menu row, UI.LayoutTabs)
    b:SetScript("OnClick", function()
      -- same small click sound as the Dungeons | Raids switch (only when the tab changes)
      if key ~= activeTab and PlaySound and type(SOUNDKIT) == "table" and SOUNDKIT.IG_CHARACTER_INFO_TAB then
        pcall(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB)
      end
      setPanelTab(key)
    end)
    tabButtons[key] = b
  end end
  UI.LayoutTabs()

  setPanelTab(defaultTab())
  frame:SetScript("OnShow", function() FLT:Refresh() end)
  frame:HookScript("OnShow", tellTab); frame:HookScript("OnHide", tellTab)
  frame:Hide()
  telling = true
end
-- 6.2.12-beta6: stopped half way (see ensurePanel) -> hide that window and build it again next time
local function createUI()
  local ok, err = pcall(buildUI)
  if not ok then
    if frame then frame:Hide() end
    frame = nil; panels, tabButtons, activeTab = {}, {}, nil
    history = {}; UI.backButton = nil
    error(err, 0)
  end
end

function FLT:UIRefresh()
  -- Bag/bank events fire often; there is nothing to update while the window
  -- is closed. The frame's OnShow handler refreshes it when it is opened.
  -- Only the shown tab is redrawn; hidden tabs are marked and redraw when opened.
  if not frame or not frame:IsShown() then return end
  for _, panel in pairs(panels) do
    if panel:IsShown() then
      if panel.Refresh then panel:Refresh() end
    else panel.ofaStale = true end
  end
end

-- /ess scale [value]: without a value resets to 100 %; accepts 0.6-1.4 or 60-140.
function UI.ResetWindow() FLT:SetWindowScale(nil) end

-- Window opacity (Settings > Appearance): only the backgrounds (UI.MarkBG), text and pictures stay solid.
-- 40-100 %, saved account-wide in OneForAllDB.window.alpha; not set yet = 95 % (user 15.10.).
local MIN_ALPHA, DEFAULT_ALPHA = 0.4, 0.95
function UI.GetWindowAlpha()
  return math.max(MIN_ALPHA, math.min(1, tonumber(windowDB().alpha) or DEFAULT_ALPHA))
end
function UI.ApplyWindowAlpha(force)
  if UI.SetBackgroundAlpha then UI.SetBackgroundAlpha(UI.GetWindowAlpha(), force) end
end
-- the shadow round the windows (Settings > Appearance): OneForAllDB.window.shadow (0 - 1) and .shadowSize (pixels)
function UI.GetShadow()
  local w = windowDB()
  return math.max(0, math.min(1, tonumber(w.shadow) or 0.5)), math.max(10, math.min(40, tonumber(w.shadowSize) or 18))
end
function UI.SaveShadow(strength, size)
  local w = windowDB(); w.shadow, w.shadowSize = strength, size
  UI.SetShadow(UI.GetShadow())
end
function UI.SetWindowAlpha(a)
  a = math.max(MIN_ALPHA, math.min(1, tonumber(a) or 1))
  if a > 0.985 then a = 1 end
  windowDB().alpha = a
  UI.ApplyWindowAlpha()
end

function FLT:SetWindowScale(value)
  local s = tonumber(value) or 1
  if s > 5 then s = s / 100 end
  if not frame then createUI() end
  local applied = applyScale(s)
  if not value then
    applyHeight(BASE_H)
    frame:ClearAllPoints(); frame:SetPoint("CENTER"); savePosition()
  else
    applyHeight(frame:GetHeight()) -- keep it on screen at the new scale
  end
  return applied
end

-- Opens the window on a given tab (e.g. "professions", "hunterpets").
function FLT:OpenPanel(key)
  local MM = FLT.Ess and FLT.Ess.ModuleManager
  if key and MM and MM.MissingPage(key) then return end -- its module is off: a message, not whatever tab was open last
  if not frame then createUI() end
  if key and ensurePanel(key) then
    setPanelTab(key)
  end
  frame:Show()
end

function UI.IsWindowShown() return frame ~= nil and frame:IsShown() end
-- 6.2.12-beta6 (Discord 18.11.: "script ran too long" when M opened the dungeon map in a dungeon, then the pages lay over
-- each other): the first open of the window and a page is a lot of work for one key press, and in combat the game stops
-- a script that runs too long. The window, the page and what follows are built one frame after the other, each with its
-- own time. done() runs at once when both are built already.
function UI.PrepareWindow(key, done)
  if frame and (not key or panels[key]) then return done() end
  if not (C_Timer and C_Timer.After) then
    if not frame then createUI() end
    if key then ensurePanel(key) end
    return done()
  end
  C_Timer.After(0, function()
    if not FLT.SafeCall("Window", function() if not frame then createUI() end end) then return end
    C_Timer.After(0, function()
      if key and not FLT.SafeCall("Window", ensurePanel, key) then return end
      C_Timer.After(0, done)
    end)
  end)
end
function UI.ActiveTab() return activeTab end
function UI.History() return history end
function UI.GoBack()
  local key = table.remove(history)
  if not key then return false end
  goingBack = true
  FLT.SafeCall("Back", setPanelTab, key)
  goingBack = false
  return true
end

-- the dungeon the window was opened on by itself since the last loading screen (6.16.0-beta11, user 13.12.2026: "das soll nur einmal
-- passieren am anfang, also beim ersten oeffnen des addon innerhalb eines dungeon. dann nicht mehr, dann wie gehabt die letzte seite")
local autoOpened
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_ENTERING_WORLD") -- (entering or leaving an instance: the next open inside one jumps to it again)
  ev:SetScript("OnEvent", function(_, _, isLogin, isReload)
    autoOpened = nil
    -- 2026-12-21 (/ess perf: the first open of the window froze the game for 219 ms): on login and /reload it is built here,
    -- still behind the loading screen, hidden - the first M press only shows it. Not in combat (a /reload in a fight).
    if (isLogin or isReload) and not frame and not (InCombatLockdown and InCombatLockdown()) then
      FLT.SafeCall("Window", createUI)
    end
  end)
end
function FLT:ToggleUI(prepared)
  if frame and frame:IsShown() then frame:Hide(); return end
  -- Inside a dungeon: open straight on that dungeon's bosses & loot - the first time only, later the last page stays
  local d = FLT.DungeonToOpen and FLT.DungeonToOpen()
  if d and autoOpened == d.key then d = nil end
  if not prepared and UI.PrepareWindow then -- built step by step the first time (see UI.PrepareWindow)
    local key = d and "dungeons" or nil
    if not frame or (key and not panels[key]) then
      UI.PrepareWindow(key, function() FLT.SafeCall("Window", FLT.ToggleUI, FLT, true) end)
      return
    end
  end
  if not frame then createUI() end
  if d and ensurePanel("dungeons") and UI.OpenDungeon then
    setPanelTab("dungeons")
    UI.OpenDungeon(d)
    autoOpened = d.key
  end
  frame:Show()
end
