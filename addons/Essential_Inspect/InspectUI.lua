-- Essential: Inspect - the window. One view (I.NewView) shows a player read by Inspect.lua: name, level, guild, item level,
-- then three pages: Gear (each slot, its item level and enchant, missing enchants marked), Stats (totals from items, enchants
-- and set bonuses next to yours) and Talents (points per tree, every talent with its rank, Open in Talents). It sits
-- next to the game's inspect window while that is open, and in the Inspect tab with everyone you inspected before.
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local I = FLT.Ess.Inspect
if not (I and UI) then return end

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local ROW_H, STAT_H = 34, 18
local SLOT_NAME = { [1] = "HEADSLOT", [2] = "NECKSLOT", [3] = "SHOULDERSLOT", [4] = "SHIRTSLOT", [5] = "CHESTSLOT", [6] = "WAISTSLOT",
  [7] = "LEGSSLOT", [8] = "FEETSLOT", [9] = "WRISTSLOT", [10] = "HANDSSLOT", [11] = "FINGER0SLOT", [12] = "FINGER1SLOT",
  [13] = "TRINKET0SLOT", [14] = "TRINKET1SLOT", [15] = "BACKSLOT", [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT",
  [18] = "RANGEDSLOT", [19] = "TABARDSLOT" }
local function slotName(s) local g = SLOT_NAME[s]; return g and type(_G[g]) == "string" and _G[g] or ("Slot " .. s) end
local function ago(t) return FLT.Ess.Ago and FLT.Ess.Ago(t) or "" end
local function num(v, pct)
  local s = (v == math.floor(v)) and string.format("%d", v) or string.format(pct and "%.2f" or "%.1f", v)
  return pct and (s .. "%") or s
end

I.Num, I.SlotName = num, slotName -- (Doll.lua)
-- a slot most players enchant (an off hand: shields and weapons only)
function I.LacksEnchant(slot, link)
  return I.ENCHANT_EXPECTED[slot] or (slot == 17 and GetItemInfoInstant and ({ INVTYPE_SHIELD = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true })[select(4, GetItemInfoInstant(link)) or ""]) or false
end

local EMPTY = L["Inspect a player (right-click the portrait > Inspect, or target the player and press Inspect target): gear, stats and talents show here and are kept for later."]
-- the name and the two lines under it
local function headTexts(rec)
  local name = FLT.Ess.ClassHex(rec.class) .. rec.name .. "|r" .. ((rec.realm and rec.realm ~= "" and rec.realm ~= (GetRealmName and GetRealmName())) and ("  |cff9d9d9d" .. rec.realm .. "|r") or "")
  local guild = rec.guild and ("  ·  <" .. rec.guild .. ">" .. (rec.guildRank and (" " .. rec.guildRank) or "")) or ""
  local line1 = string.format(L["Level %s %s %s"], rec.lv and rec.lv > 0 and rec.lv or "??", rec.race or "", FLT.Ess.ClassName(rec.class)) .. guild
  local parts = {}
  local avg = I.AverageLevel(rec.items or {})
  if avg then parts[#parts + 1] = string.format(L["Item level %.1f"], avg) end
  if rec.talents then parts[#parts + 1] = string.format("%d / %d / %d", rec.talents.pts[1], rec.talents.pts[2], rec.talents.pts[3]) end
  if rec.pvpName then parts[#parts + 1] = rec.pvpName end
  if rec.t then parts[#parts + 1] = string.format(L["inspected %s"], ago(rec.t)) .. (rec.zone and (" (" .. rec.zone .. ")") or "") end
  return name, line1, table.concat(parts, "  ·  ")
end

-- draws frame v again (v:Refresh) when the game sends item names, icons and stats later, at most every half second
function I.RefreshOnItems(v)
  local due = false
  local ev = CreateFrame("Frame", nil, v)
  ev:SetScript("OnEvent", function()
    if due or not v:IsVisible() then return end
    due = true
    C_Timer.After(0.5, function() due = false; if v:IsVisible() then v:Refresh() end end)
  end)
  v:HookScript("OnShow", function() pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED") end)
  v:HookScript("OnHide", function() ev:UnregisterAllEvents() end)
end

-- THE VIEW (lists: the narrow panel next to the game's inspect window; the tab shows the sheet, Essential/Ess/Sheet.lua) ------------------------------------------------------------------------------------------------------------------
function I.NewView(parent)
  local v = CreateFrame("Frame", nil, parent)
  v:SetAllPoints()
  v.page = "gear"

  local name, line1, line2, empty = FLT.Ess.SheetHead(v)
  empty:SetText(EMPTY)

  local tabs = {}
  local x = 10
  for _, p in ipairs({ { "gear", N"Gear" }, { "stats", N"Stats" }, { "talents", N"Talents" } }) do
    local b = UI.GoldButton(v, L[p[2]], 90, 22, nil, 11); b:SetPoint("TOPLEFT", x, -72); x = x + 96
    b:SetScript("OnClick", function() v.page = p[1]; v.sf:SetVerticalScroll(0); v:Refresh() end)
    tabs[p[1]] = b
  end

  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, v, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 8, -102); sf:SetPoint("BOTTOMRIGHT", -28, 36)
  UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, ROW_H * 3) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(300, 1); sf:SetScrollChild(child)
  sf:SetScript("OnSizeChanged", function(_, w) child:SetWidth(math.max(200, w or 300)) end)
  v.sf = sf

  -- footer: the page's buttons
  local foot1 = UI.GoldButton(v, "", 150, 22, nil, 11); foot1:SetPoint("BOTTOMLEFT", 10, 8)
  local foot2 = UI.GoldButton(v, "", 120, 22, nil, 11); foot2:SetPoint("LEFT", foot1, "RIGHT", 6, 0)
  local footText = FLT.NewFS(v, nil, "OVERLAY", "GameFontHighlightSmall"); footText:SetPoint("BOTTOMLEFT", 12, 14)
  footText:SetPoint("RIGHT", -12, 0); footText:SetJustifyH("LEFT"); footText:SetTextColor(0.6, 0.58, 0.55)

  -- rows (made on demand; every page uses them)
  local rows = {}
  local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, child)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.03)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(1, 0.86, 0.4, 0.08))
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.border = r:CreateTexture(nil, "OVERLAY")
    r.a = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.a:SetJustifyH("LEFT"); r.a:SetWordWrap(false)
    r.b = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.b:SetJustifyH("LEFT"); r.b:SetWordWrap(false)
    r.c = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.c:SetJustifyH("RIGHT")
    r.d = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.d:SetJustifyH("RIGHT")
    r.e = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.e:SetJustifyH("RIGHT")
    r:SetScript("OnEnter", function(self)
      if self.link then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show()
      elseif self.spell then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell) then GameTooltip:SetText(self.label or "") end
        GameTooltip:Show()
      end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self)
      if not self.link then return end
      if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(self.link)
      elseif IsModifiedClick and IsModifiedClick("DRESSUP") and DressUpItemLink then DressUpItemLink(self.link) end
    end)
    rows[i] = r
    return r
  end
  local function layout(r, kind, y, stripe)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", child, "RIGHT", 0, 0)
    r.bg:SetAlpha(stripe and 1 or 0)
    r.link, r.spell, r.label = nil, nil, nil
    for _, fs in ipairs({ r.a, r.b, r.c, r.d, r.e }) do fs:ClearAllPoints(); fs:SetText(""); fs:SetTextColor(1, 1, 1) end
    r.icon:Hide(); r.border:Hide()
    if kind == "item" then
      r:SetHeight(ROW_H)
      r.icon:SetSize(28, 28); r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 4, 0); r.icon:Show()
      r.border:ClearAllPoints(); r.border:SetPoint("TOPLEFT", r.icon, -1, 1); r.border:SetPoint("BOTTOMRIGHT", r.icon, 1, -1)
      r.border:SetDrawLayer("BACKGROUND", 1); r.border:Show()
      r.a:SetPoint("TOPLEFT", 38, -3); r.a:SetPoint("RIGHT", -44, 0)
      r.b:SetPoint("TOPLEFT", 38, -19); r.b:SetPoint("RIGHT", -44, 0)
      r.c:SetPoint("RIGHT", -6, 0)
    elseif kind == "talent" then
      r:SetHeight(22)
      r.icon:SetSize(18, 18); r.icon:ClearAllPoints(); r.icon:SetPoint("LEFT", 6, 0); r.icon:Show()
      r.a:SetPoint("LEFT", 30, 0); r.a:SetPoint("RIGHT", -50, 0)
      r.c:SetPoint("RIGHT", -6, 0)
    elseif kind == "head" then
      r:SetHeight(24)
      r.a:SetPoint("LEFT", 6, 0); r.c:SetPoint("RIGHT", -6, 0)
      r.a:SetTextColor(1, 0.82, 0.2); r.c:SetTextColor(1, 0.82, 0.2)
    else -- stat: label | them | you | difference
      r:SetHeight(STAT_H)
      r.a:SetPoint("LEFT", 6, 0); r.a:SetPoint("RIGHT", -190, 0)
      r.c:SetPoint("RIGHT", -130, 0); r.d:SetPoint("RIGHT", -70, 0); r.e:SetPoint("RIGHT", -6, 0)
    end
    r:Show()
    return r:GetHeight()
  end

  local function gearPage(rec)
    local y, n, missingEnch = 0, 0, 0
    for i, slot in ipairs(I.SLOTS) do
      local link = rec.items and rec.items[slot]
      n = n + 1
      local r = row(n)
      y = y + layout(r, "item", y, i % 2 == 1)
      if link then
        r.link = link
        local nm, _, q = nil, nil, nil
        if GetItemInfo then nm, _, q = GetItemInfo(link) end
        nm = nm or link:match("%[(.-)%]") or "?"
        local col = type(ITEM_QUALITY_COLORS) == "table" and q and ITEM_QUALITY_COLORS[q]
        r.a:SetText(nm); if col then r.a:SetTextColor(col.r, col.g, col.b) end
        r.border:SetColorTexture(col and col.r or 0.3, col and col.g or 0.3, col and col.b or 0.3, 0.9)
        r.icon:SetTexture((GetItemInfoInstant and select(5, GetItemInfoInstant(link))) or "Interface\\Icons\\INV_Misc_QuestionMark")
        local lv = I.ItemLevel(link)
        r.c:SetText(lv and tostring(lv) or "")
        local eid, etext = I.Enchant(link)
        if eid then r.b:SetText(etext); r.b:SetTextColor(0.35, 0.9, 0.45)
        elseif I.LacksEnchant(slot, link) then
          r.b:SetText(L["No enchant"]); r.b:SetTextColor(1, 0.45, 0.3); missingEnch = missingEnch + 1
        else r.b:SetText(slotName(slot)); r.b:SetTextColor(0.55, 0.53, 0.5) end
      else
        r.a:SetText(slotName(slot)); r.a:SetTextColor(0.45, 0.44, 0.42)
        r.b:SetText(L["Empty"]); r.b:SetTextColor(0.45, 0.44, 0.42)
        r.border:SetColorTexture(FLT.SkinC(0.2, 0.2, 0.2, 0.6))
        r.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
      end
    end
    footText:SetText(missingEnch > 0 and string.format(L["%d slots without an enchant"], missingEnch) or L["Shift-click: link in chat. Ctrl-click: try it on."])
    return y, n
  end

  local function statsPage(rec)
    local them = I.Stats(rec.items, rec.lv)
    local you = I.Stats(I.MyItems())
    local list = I.StatRows(them, you)
    local n, y = 1, 0
    local h = row(1)
    y = y + layout(h, "stat", y, false)
    h.a:SetText(L["Stat"]); h.c:SetText(rec.name); h.d:SetText(L["You"]); h.e:SetText(L["Difference"])
    for _, fs in ipairs({ h.a, h.c, h.d, h.e }) do fs:SetTextColor(1, 0.82, 0.2) end
    for i, s in ipairs(list) do
      n = n + 1
      local r = row(n)
      y = y + layout(r, "stat", y, i % 2 == 1)
      r.a:SetText(s.label)
      r.c:SetText(num(s.them, s.pct)); r.d:SetText(num(s.you, s.pct))
      local diff = s.them - s.you
      if diff > 0 then r.e:SetText("+" .. num(diff, s.pct)); r.e:SetTextColor(0.35, 0.9, 0.45)
      elseif diff < 0 then r.e:SetText("-" .. num(-diff, s.pct)); r.e:SetTextColor(1, 0.45, 0.3)
      else r.e:SetText("=") ; r.e:SetTextColor(0.6, 0.6, 0.6) end
    end
    footText:SetText(L["From items, enchants and set bonuses: without talents, buffs and base stats."])
    return y, n
  end

  local function talentsPage(rec)
    local tb = rec.talents
    local y, n = 0, 0
    if not tb then
      footText:SetText("")
      n = 1
      local r = row(1)
      y = y + layout(r, "head", y, false)
      r.a:SetText((rec.lv or 0) < 10 and L["No talents before level 10."] or L["The game did not send talents for this player."])
      r.a:SetTextColor(0.6, 0.6, 0.6)
      return y, n
    end
    local trees = FLT.TalentTreeNames and FLT.TalentTreeNames(rec.classID) or { "1", "2", "3" }
    for t = 1, 3 do
      n = n + 1
      local h = row(n)
      y = y + layout(h, "head", y, false) + 2
      h.a:SetText(trees[t]); h.c:SetText(tostring(tb.pts[t] or 0))
      local stripe = false
      for _, e in ipairs(tb.list or {}) do
        if e.tree == t then
          n = n + 1; stripe = not stripe
          local r = row(n)
          y = y + layout(r, "talent", y, stripe)
          r.spell, r.label = e.spell, e.name
          r.icon:SetTexture(e.icon)
          r.a:SetText(e.name)
          r.c:SetText(e.rank .. "/" .. e.max); if e.rank >= e.max then r.c:SetTextColor(0.35, 0.9, 0.45) end
        end
      end
      y = y + 6
    end
    return y, n
  end

  function v:SetRecord(rec)
    self.rec = rec
    self:Refresh()
  end
  function v:Refresh()
    local rec = self.rec
    for _, w in ipairs({ name, line1, line2, sf }) do w:SetShown(rec ~= nil) end
    for _, b in pairs(tabs) do b:SetShown(rec ~= nil) end
    empty:SetShown(rec == nil)
    foot1:Hide(); foot2:Hide(); footText:SetText("")
    if not rec then for _, r in ipairs(rows) do r:Hide() end return end
    local a, b1, c1 = headTexts(rec)
    name:SetText(a); line1:SetText(b1); line2:SetText(c1)
    for k, b in pairs(tabs) do if b.SetActive then b:SetActive(k == self.page) end end
    local h, n
    if self.page == "stats" then h, n = statsPage(rec)
    elseif self.page == "talents" then
      h, n = talentsPage(rec)
      if rec.talents and rec.talents.code then
        foot1:SetLabel(L["Open in Talents"]); foot1:Show()
        foot1:SetScript("OnClick", function() if FLT.TalentImport then FLT.TalentImport(rec.talents.code) end end)
        foot2:SetLabel(L["Copy build"]); foot2:Show()
        foot2:SetScript("OnClick", function() if FLT.TalentCode and FLT.TalentCode.ShowExport then FLT.TalentCode.ShowExport(rec.talents.code) end end)
      elseif rec.gameCode then
        foot1:SetLabel(L["Copy game build code"]); foot1:Show()
        foot1:SetScript("OnClick", function() if FLT.TalentCode and FLT.TalentCode.ShowExport then FLT.TalentCode.ShowExport(rec.gameCode) end end)
      end
    else h, n = gearPage(rec) end
    for i = n + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(1, h))
  end
  I.RefreshOnItems(v)
  return v
end

-- NEXT TO THE GAME'S INSPECT WINDOW -------------------------------------------------------------------------------------------
local dock, dockBtn
local function dockOn() return not I.DB().noDock end
local function placeDockButton()
  if not dockBtn then return end
  dockBtn:ClearAllPoints()
  if dock and dock:IsShown() then dockBtn:SetPoint("TOPRIGHT", dock, "TOPRIGHT", -8, -8)
  else dockBtn:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", 2, -30) end
  dockBtn:SetLabel(dock and dock:IsShown() and "<" or L["Essentials Forever"])
  dockBtn:SetWidth(dock and dock:IsShown() and 24 or 80)
end
local function buildDock()
  if dock or type(InspectFrame) ~= "table" then return end
  dock = CreateFrame("Frame", "EssentialInspectDock", InspectFrame)
  dock:SetWidth(380); dock:SetPoint("TOPLEFT", InspectFrame, "TOPRIGHT", 2, 0); dock:SetPoint("BOTTOMLEFT", InspectFrame, "BOTTOMRIGHT", 2, 0)
  dock:SetFrameStrata(InspectFrame:GetFrameStrata() or "MEDIUM")
  if UI.FramedPanel then UI.FramedPanel(dock) end
  dock:EnableMouse(true)
  dock.view = I.NewView(dock)
  dock.view:ClearAllPoints(); dock.view:SetPoint("TOPLEFT", 4, -4); dock.view:SetPoint("BOTTOMRIGHT", -4, 4)
  dockBtn = UI.GoldButton(InspectFrame, L["Essentials Forever"], 80, 22, nil, 11)
  dockBtn:SetFrameLevel((dock:GetFrameLevel() or 1) + 10)
  dockBtn:SetScript("OnClick", function()
    I.DB().noDock = dockOn() or nil
    dock:SetShown(dockOn()); placeDockButton()
  end)
  dockBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Essentials Forever: Inspect"], 1, 0.82, 0)
    GameTooltip:AddLine(dock:IsShown() and L["Hides the gear, stats and talents next to the inspect window."] or L["Shows gear, stats and talents next to the inspect window."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  dockBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  InspectFrame:HookScript("OnShow", function() dock:SetShown(dockOn()); placeDockButton() end)
  dock:SetShown(InspectFrame:IsShown() and dockOn()); placeDockButton()
end
I.OnChange(function(rec)
  if rec and dock and dock:IsShown() then dock.view:SetRecord(rec) end
  if rec and I._tab and I._tab:IsVisible() then I._tab.Select(rec.key) end
end)
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function(self)
    if type(InspectFrame) == "table" then FLT.SafeCall("InspectDock", buildDock); self:UnregisterAllEvents() end
  end)
end
I._buildDock = buildDock

-- THE INSPECT TAB: everyone inspected before ---------------------------------------------------------------------------------
local LIST_W = 230
local function createPanel(parent)
  local f = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(f, parent)
  local text = ""
  local head = UI.PageHeader(f, { x = 0, y = 0, right = 46, placeholder = L["Name, guild or class..."],
    onSearch = function(t) text = t or ""; if f.Refresh then f:Refresh() end end })
  head:Set("Interface\\Icons\\INV_Misc_Spyglass_03", L["Inspect"],
    L["Everyone you inspected: gear, stats and talents as they were then."])
  local nav = UI.NAV_TABS and UI.TabStrip(f, -56) or nil -- the player's pages across the top (as on the Guild page)
  local down = nav and 32 or 0
  local go = UI.GoldButton(f, L["Inspect target"], nav and 94 or 130, 22, nil, 11); go:SetPoint("TOPLEFT", 8, -60 - down)
  go:SetScript("OnClick", function()
    local ok, err = I.Inspect("target")
    if not ok and FLT.Msg then FLT.Msg(err) end
  end)
  local forget = UI.GoldButton(f, L["Forget"], nav and 60 or 90, 22, nil, 11); forget:SetPoint("LEFT", go, "RIGHT", 6, 0)
  local count = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); count:SetPoint("LEFT", forget, "RIGHT", 8, 0)
  if nav then count:SetWidth(LIST_W + 26 - 176); count:SetJustifyH("LEFT"); count:SetWordWrap(false) end
  count:SetTextColor(0.72, 0.70, 0.66)

  local host = CreateFrame("Frame", nil, f); host:SetPoint("TOPLEFT", LIST_W + 32, nav and -84 or -86); host:SetPoint("BOTTOMRIGHT", -6, 4)
  local view = FLT.Ess.NewSheet(host, { nav = nav })
  view.empty:SetText(EMPTY)
  function view:Refresh()
    local rec = self.rec
    if not rec then return self:Draw(nil) end
    local a, b, c = headTexts(rec)
    self:Draw({ rec = rec, unit = I.UnitOf(rec.guid), name = a, line1 = b, line2 = c })
  end
  function view:SetRecord(rec) self.rec = rec; self:Refresh() end
  I._view = view -- (tests)

  local selected
  local people = FLT.Ess.PlayerList(f, { top = -92 - down, w = LIST_W, onClick = function(self) f.Select(self.key) end })
  function f:Refresh()
    local list = I.List(text)
    local found
    for i, rec in ipairs(list) do
      local r = people.row(i); r.key = rec.key
      r.name:SetText(FLT.Ess.ClassHex(rec.class) .. rec.name .. "|r  |cff9d9d9d" .. (rec.lv or "?") .. "|r")
      r.sub:SetText((rec.guild and ("<" .. rec.guild .. ">  ") or "") .. ago(rec.t or 0))
      if r.card then r.card:SetSelected(rec.key == selected) end
      if rec.key == selected then found = rec end
    end
    people.done(#list)
    if not found and not selected and list[1] then selected = list[1].key; return self:Refresh() end
    count:SetText(string.format(L["%d players"], #list))
    forget:SetShown(found ~= nil)
    view:SetRecord(found)
  end
  function f.Select(key) selected = key; f:Refresh() end
  forget:SetScript("OnClick", function() if selected then I.Forget(selected); selected = nil; f:Refresh() end end)
  f:SetScript("OnShow", function(self) self:Refresh() end)
  I._tab = f
  f:Hide()
  return f
end
UI.RegisterPanel({ key = "essinspect", glyph = "Interface\\Icons\\INV_Misc_Spyglass_03", label = N"Inspect", order = 14, tabWidth = 90, create = createPanel })

-- /ess inspect [name]: the tab on that player; no name: inspect the target (when it is a player), else the tab
function I.Open(who)
  if not who and UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target") then I.Inspect("target") end
  FLT:OpenPanel("essinspect")
  if who and I._tab then
    for _, r in ipairs(I.List(who)) do I._tab.Select(r.key); break end
  end
end
