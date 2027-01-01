-- Essential: Inspect - a player like in the Armory (2026-12-23, user: "show it as it is in the armory, with stats at the end"):
-- 2026-12-31 (user: "the armory for a player is amazing, in the guild is quite poor"): the Gear Planner's character panel - his race's
-- picture behind it, his gear in two columns of icons with the weapons below, quality borders, item level on each icon, a small field
-- beside it with the enchant (red: none). 2026-12-31 later (user: "armor items twice, keep only once, on the left side occupying 100%
-- height, and then on the side the stats. Remove the duplicated name and data ... Item level as a box on top of stats"): no list, no
-- head (the sheet above shows name and level); right of the panel his item level in a box, the Armory's box of numbers under it.
-- I.NewDoll(parent):SetRecord(rec, unit) - unit: that player when he is near you (his 3D model; the game has none of a player who is
-- not). The Guild tab and the Inspect tab show it (Ess/Sheet.lua).
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local I = FLT.Ess.Inspect
if not (I and UI) then return end

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local LEFT, RIGHT, WEAPONS = { 1, 2, 3, 15, 5, 4, 19, 9 }, { 10, 6, 7, 8, 11, 12, 13, 14 }, { 16, 17, 18 }
-- the panel as the Gear Planner's without its head (UI/GearPlanner.lua: 350 wide, slots 38 px every 46 px or more)
local PANEL_W, BTN, GAP, TOP, WEAPONS_H = 350, 38, 46, 12, 52
local PANEL_MIN = TOP + 7 * GAP + BTN + WEAPONS_H + TOP -- (436: the columns at the planner's spacing, the weapons below them)
local STATS_W, LV_H = 330, 46 -- the right column: at least the planner's numbers' width; the item level box's height
local EDGE, FILL = { 0.28, 0.25, 0.20, 0.90 }, { 0.05, 0.05, 0.06, 0.95 }
local FOOT = "From items, enchants, set bonuses and talents: without buffs and base stats."

function I.NewDoll(parent)
  local v = CreateFrame("Frame", nil, parent); v:SetAllPoints()
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, v, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 8, -4); sf:SetPoint("BOTTOMRIGHT", -28, 6)
  UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, 72) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(600, 1); sf:SetScrollChild(child)

  -- a slot's item: tooltip, shift-click into the chat, ctrl-click to the dressing room
  local function tip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.link then GameTooltip:SetHyperlink(self.link) else GameTooltip:SetText(I.SlotName(self.slot)) end
    GameTooltip:Show()
  end
  local function hideTip() GameTooltip:Hide() end
  local function click(self)
    if not self.link then return end
    local link = GetItemInfo and select(2, GetItemInfo(self.link)) or self.link
    if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(link)
    elseif IsModifiedClick and IsModifiedClick("DRESSUP") and DressUpItemLink then DressUpItemLink(link) end
  end

  -- THE PANEL ---------------------------------------------------------------------------------------------------------------------
  local panel = CreateFrame("Frame", nil, child); panel:SetSize(PANEL_W, PANEL_MIN); panel:SetPoint("TOPLEFT", 0, 0)
  local back -- his race's picture: made at the first draw, when the panel has its height (the picture takes it once)
  -- the character between the columns (only of a player near you); else a line why
  local model = CreateFrame("DressUpModel", nil, panel); model:SetPoint("TOPLEFT", 58, -TOP); model:SetPoint("BOTTOMRIGHT", -58, 60)
  local resetView = UI.ModelMouse and UI.ModelMouse(model)
  local note = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall"); note:SetPoint("CENTER", 0, 0)
  note:SetWidth(PANEL_W - 2 * (12 + BTN + 30)); note:SetJustifyH("CENTER"); note:SetTextColor(0.75, 0.73, 0.68)

  local buttons = {}
  local function slotButton(slot, x, row, anchor)
    local b = CreateFrame("Button", nil, panel); b:SetSize(BTN, BTN); b.slot, b.x, b.row, b.anchor = slot, x, row, anchor
    b.card = UI.Card(b, b, 4, EDGE, FILL, "BACKGROUND", 0)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square"); hl:SetBlendMode("ADD")
    b.lvl = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); b.lvl:SetPoint("BOTTOMRIGHT", -3, 3); b.lvl:SetJustifyH("RIGHT")
    if b.lvl.SetShadowOffset then b.lvl:SetShadowOffset(1, -1) end
    if slot == 4 or slot == 19 then b:SetAlpha(0.45) end -- shirt and tabard, greyed as in the planner
    b:SetScript("OnEnter", tip); b:SetScript("OnLeave", hideTip); b:SetScript("OnClick", click)
    -- the enchant beside it: its icon, a red "!" when it lacks one it could have
    local e = CreateFrame("Frame", nil, panel); e:SetSize(19, 19); e:Hide()
    if slot >= 16 then e:SetPoint("BOTTOM", b, "TOP", 0, 3)
    elseif anchor == "TOPLEFT" then e:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 3, 0)
    else e:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -3, 0) end
    e.card = UI.Card(e, e, 3, EDGE, FILL, "BACKGROUND", 0)
    e.icon = e:CreateTexture(nil, "ARTWORK"); e.icon:SetPoint("TOPLEFT", 2, -2); e.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    e.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93); e.icon:SetTexture("Interface\\Icons\\Trade_Engraving")
    e.bang = FLT.NewFS(e, nil, "OVERLAY", "GameFontNormalSmall"); e.bang:SetPoint("CENTER", 0, 1); e.bang:SetText("!")
    e.bang:SetTextColor(1, 0.45, 0.30)
    e:EnableMouse(true)
    e:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if self.text then GameTooltip:AddLine(self.text, 0.35, 0.9, 0.45) else GameTooltip:AddLine(L["No enchant"], 1, 0.45, 0.30) end
      GameTooltip:Show()
    end)
    e:SetScript("OnLeave", hideTip)
    b.ench = e
    buttons[#buttons + 1] = b
  end
  for i, s in ipairs(LEFT) do slotButton(s, 12, i - 1, "TOPLEFT") end
  for i, s in ipairs(RIGHT) do slotButton(s, -12, i - 1, "TOPRIGHT") end
  for i, s in ipairs(WEAPONS) do slotButton(s, (i - 2) * GAP, nil, "BOTTOM") end
  -- the columns spread over the panel's height (h: in the panel's own scale)
  local function placeSlots(h)
    local gap = math.max(GAP, math.floor((h - 2 * TOP - BTN - WEAPONS_H) / 7))
    for _, b in ipairs(buttons) do
      b:ClearAllPoints()
      if b.row then b:SetPoint(b.anchor, b.x, -TOP - b.row * gap) else b:SetPoint("BOTTOM", b.x, 14) end
    end
  end
  placeSlots(PANEL_MIN)
  -- all above the picture (it, its shade and its top fade take +1..+3); icons and fields above the model, which reaches under them
  local function layers()
    local lv = (back and back:GetFrameLevel() or panel:GetFrameLevel() or 1) + 4
    for _, c in ipairs({ panel:GetChildren() }) do if c ~= back then c:SetFrameLevel(lv) end end
    for _, b in ipairs(buttons) do b:SetFrameLevel(lv + 5); b.ench:SetFrameLevel(lv + 6) end
  end
  layers()

  -- RIGHT OF IT: his item level in a box like the numbers' (and the slots without an enchant he could have), the numbers under it ---
  local lvBox = CreateFrame("Frame", nil, child); lvBox:SetHeight(LV_H)
  UI.Card(lvBox, lvBox, 4, EDGE, FILL, "BACKGROUND", 0)
  local lvLabel = UI.NewLine(lvBox, "GameFontNormalSmall", nil, UI.GOLD); lvLabel:SetPoint("TOPLEFT", 9, -4); lvLabel:SetText(L["Item level"])
  local lvNum = FLT.NewFS(lvBox, nil, "OVERLAY", "GameFontHighlightHuge"); lvNum:SetPoint("BOTTOMLEFT", 9, 5)
  local lacking = FLT.NewFS(lvBox, nil, "OVERLAY", "GameFontHighlightSmall"); lacking:SetPoint("BOTTOMRIGHT", -9, 8)
  lacking:SetJustifyH("RIGHT"); lacking:SetWordWrap(false); lacking:SetPoint("LEFT", lvNum, "RIGHT", 10, 0)

  -- the Armory's box (UI/GearStats.lua; 2026-12-31, user: "in inspect, make sure stats follow same format than in armory and on hover
  -- show the data"): his numbers from the gear, the difference to yours in green / red, both on hover
  local GS = FLT.GearStats
  local box = UI.GearStatsBox(child, lvBox)
  local function enchants(items)
    local out = {}
    for _, link in pairs(items) do
      local e = type(link) == "string" and tonumber(link:match("item:%d+:(%d+)"))
      local en = e and FLT.ENCHANTS and FLT.ENCHANTS[e]
      if en and type(en[2]) == "table" then out[#out + 1] = { 1, en[2] } end
    end
    return out
  end
  -- the gear's numbers and what the talents of the build add (2027-01-01, user: "stats in guild dont count talents"): -> out, from
  local function totals(items, class, lv, code)
    return GS.AddTalents((GS.Totals(items, nil, class, lv, enchants(items))), class, lv, GS.TalentRanks(code))
  end
  local function myCode(classID)
    if not (FLT.TalentBuildOf and C_ClassTalents and C_ClassTalents.GetActiveConfigID) then return nil end
    local ok, b = pcall(function() return FLT.TalentBuildOf(C_ClassTalents.GetActiveConfigID(), classID) end)
    return ok and b and b.code or nil
  end
  function box.Tip(c)
    GameTooltip:SetOwner(c, "ANCHOR_RIGHT"); GameTooltip:AddLine(GS.Label(c.key), 1, 0.82, 0.2)
    local them, you = GS.Value(box.them or {}, {}, c.key), box.you and GS.Value(box.you, {}, c.key)
    GameTooltip:AddDoubleLine(box.who or "?", GS.Text(c.key, them or 0), 0.9, 0.9, 0.9, 1, 1, 1)
    if you then
      GameTooltip:AddDoubleLine(L["You"], GS.Text(c.key, you), 0.9, 0.9, 0.9, 1, 1, 1)
      local diff, up = GS.DiffText(c.key, you, them or 0)
      if diff then GameTooltip:AddDoubleLine(L["Difference"], diff, 0.9, 0.9, 0.9, up and 0.25 or 1, up and 1 or 0.35, up and 0.25 or 0.35) end
    end
    local got = box.themTal and box.themTal[c.key == "sp" and "sp_arcane" or c.key]
    if got then
      for _, e in ipairs(got) do
        GameTooltip:AddDoubleLine(string.format(L["Talent: %s"], L[e[1]]), (e[2] > 0 and "+" or "-") .. GS.Text(c.key, math.abs(e[2])), 0.6, 0.8, 1, 0.6, 0.8, 1)
      end
    end
    GS.AddEffect(c.key, them, box.class)
    GameTooltip:Show()
  end
  local foot = FLT.NewFS(child, nil, "OVERLAY", "GameFontDisableSmall"); foot:SetJustifyH("LEFT")
  foot:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 2, -6); foot:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", -2, -6)

  -- one slot's icon; returns true when it lacks an enchant it could have
  local function paintSlot(b, link)
    b.link = link
    local e = b.ench
    if not link then
      b.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot"); b.card:SetBorder(EDGE[1], EDGE[2], EDGE[3], EDGE[4])
      b.lvl:SetText(""); e:Hide()
      return false
    end
    local q
    if GetItemInfo then q = select(3, GetItemInfo(link)) end
    local col = type(ITEM_QUALITY_COLORS) == "table" and q and ITEM_QUALITY_COLORS[q]
    b.icon:SetTexture((GetItemInfoInstant and select(5, GetItemInfoInstant(link))) or "Interface\\Icons\\INV_Misc_QuestionMark")
    if col then b.card:SetBorder(col.r, col.g, col.b, 1) else b.card:SetBorder(EDGE[1], EDGE[2], EDGE[3], 1) end
    local lv = I.ItemLevel(link)
    b.lvl:SetText(b.slot ~= 4 and b.slot ~= 19 and lv and tostring(lv) or "")
    local eid, etext = I.Enchant(link)
    local lacks = not eid and I.LacksEnchant(b.slot, link)
    e.text = eid and etext or nil
    e:SetShown(eid ~= nil or lacks and true or false); e.icon:SetShown(eid ~= nil); e.bang:SetShown(eid == nil)
    e.card:SetBorder(eid and 0.35 or 1, eid and 0.9 or 0.45, eid and 0.45 or 0.30, eid and 0.9 or 1)
    return lacks
  end

  local function character(rec, unit)
    local shown = unit and model.SetUnit and pcall(model.SetUnit, model, unit) and true or false
    model:SetAlpha(shown and 1 or 0); model:EnableMouse(shown); note:SetShown(not shown)
    if shown then if resetView then resetView() end return end
    note:SetText(rec.own and L["Gear as of the last login of this character."] or L["The game shows the model only of players near you."])
  end

  local shownKey, shownUnit
  function v:SetRecord(rec, unit)
    local key = rec and (rec.key or rec.name)
    local new = rec and key ~= shownKey
    -- loaded once (it flickers else); once there, his model stays when he walks off
    if new or rec and unit and not shownUnit then
      shownKey, shownUnit = key, unit ~= nil
      character(rec, unit)
    end
    if new then sf:SetVerticalScroll(0) end
    self.rec = rec
    self:Refresh()
  end
  function v:Refresh()
    local rec = self.rec
    if not rec then return end
    local items = rec.items or {}
    local missing = 0
    for _, b in ipairs(buttons) do if paintSlot(b, items[b.slot]) then missing = missing + 1 end end
    local avg = I.AverageLevel(items)
    lvNum:SetText(avg and string.format("%.1f", avg) or "-")
    lacking:SetText(missing > 0 and ("|cffff734d" .. string.format(L["%d slots without an enchant"], missing) .. "|r") or "")
    -- his numbers from the gear; yours (your gear, your class) beside them as the difference
    local them, themTal = totals(items, rec.class, rec.lv, rec.talents and rec.talents.code)
    local you
    if not rec.mine then
      local _, cls, classID = UnitClass("player")
      you = totals(I.MyItems(), cls, UnitLevel("player"), myCode(classID))
    end
    box.them, box.you, box.who, box.class, box.themTal = them, you, rec.name, rec.class, themTal
    local d
    if you then d = {}; for k, n in pairs(them) do d[k] = n - (you[k] or 0) end end
    box:Set({ v = you or them }, false, GS.Role(rec.class, nil, them), nil, d, L["Stats"])
    foot:SetText(L[FOOT] .. (rec.mine and "" or " " .. L["Green / red: more or less than you."]))
    -- 2026-12-31: the panel as high as the page, as wide as leaves the numbers about the planner's width (0.7 .. 1.2 of its size);
    -- its columns spread over the height
    local W, H = child:GetWidth() or 600, math.max(240, sf:GetHeight() or 449)
    local scale = math.max(0.7, math.min(1.2, (W - 16 - STATS_W) / PANEL_W, H / PANEL_MIN))
    panel:SetScale(scale)
    panel:SetHeight(H / scale); placeSlots(H / scale)
    if not back and UI.RaceBackdrop then
      back = UI.RaceBackdrop(panel, 3, -3, -3, 3)
      if UI.FadeBackdropTop then UI.FadeBackdropTop(back) end
      layers()
    end
    if back and back.SetRace then back:SetRace(rec.raceFile) end
    local x = math.floor(PANEL_W * scale) + 16
    local side = W - x >= 200
    local top = side and 0 or H + 10 -- (no room beside it: under it, and the page scrolls)
    if not side then x = 0 end
    lvBox:ClearAllPoints(); lvBox:SetPoint("TOPLEFT", x, -top); lvBox:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -top)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", lvBox, "BOTTOMLEFT", 0, -6); box:SetPoint("TOPRIGHT", lvBox, "BOTTOMRIGHT", 0, -6)
    box:SetWide(side and W - x or W)
    box:Fit(side and H - LV_H - 6 - 34 or 1000)
    local used = top + LV_H + 6 + (box:IsShown() and box:GetHeight() or 0) + 34
    foot:SetShown(box:IsShown() and (not side or used <= H))
    child:SetHeight(math.max(side and H or 0, used))
  end
  sf:SetScript("OnSizeChanged", function(_, w) child:SetWidth(math.max(PANEL_W, w or 600)); if v:IsVisible() then v:Refresh() end end)

  I.RefreshOnItems(v)
  v:HookScript("OnHide", function() shownKey = nil end)
  v._slots, v._stats, v._level = buttons, box, lvNum -- (tests)
  return v
end
