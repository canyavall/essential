local _, FLT = ...
FLT.DOT = FLT.DOT or "·" -- separator dot (Locales/Locale.lua; another one on Russian clients)
-- a readable text from the game or nil (FLT.Str in Core.lua; the same here for the mock tests, no extra local)
FLT.Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local UI = FLT.UI
local unpack = unpack or table.unpack
local makeTexture = UI.makeTexture
local H = UI.DungeonHelpers or {}

-- Armory tab: item sets (raid, dungeon, PvP, crafted, world) with what the
-- character already owns. Data: Data\Armory.lua (FLT.ARMORY_SETS). The reputation rewards are their own tab (UI/Reputation.lua,
-- 2026-12-23, user), the special quests are in the Quests tab (type "Special reward").

local GOLD = UI.GOLD
local TEXT = {0.92, 0.90, 0.84}
local DIM = {0.62, 0.60, 0.56}

local CLASSES = {
  { id = 1, token = "WARRIOR", name = "Warrior" }, { id = 2, token = "PALADIN", name = "Paladin" },
  { id = 3, token = "HUNTER", name = "Hunter" },   { id = 4, token = "ROGUE", name = "Rogue" },
  { id = 5, token = "PRIEST", name = "Priest" },   { id = 7, token = "SHAMAN", name = "Shaman" },
  { id = 8, token = "MAGE", name = "Mage" },       { id = 9, token = "WARLOCK", name = "Warlock" },
  { id = 11, token = "DRUID", name = "Druid" },
}
local CLASS_NAME = {}
-- shown names: the client's own (localized) class names, English as a fallback
local function className(token) return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[token]) or CLASS_NAME[token] or token end
for _, c in ipairs(CLASSES) do CLASS_NAME[c.token] = c.name end

local GROUPS = {
  { key = "raid", label = N"Raid Sets", icon = "Interface\\Icons\\INV_Helmet_08" },
  { key = "dungeon", label = N"Dungeon Sets", icon = "Interface\\Icons\\INV_Chest_Cloth_05" },
  { key = "pvp", label = N"PvP Sets", icon = "Interface\\Icons\\INV_BannerPVP_02" },
  { key = "crafted", label = N"Crafted Sets", icon = "Interface\\Icons\\Trade_BlackSmithing" },
  { key = "world", label = N"World Sets", icon = "Interface\\Icons\\INV_Misc_Map_01" },
}
local GROUP_LABEL = {}
for _, g in ipairs(GROUPS) do GROUP_LABEL[g.key] = g.label end

-- Buttons for the main sets of a group (user 22.10.): { label, sub names }; everything else of the group
-- goes into the "Other Sets" drop-down. Groups without an entry (World Sets) keep the plain list.
local TABS = {
  raid = { { N"Forever T1", { N"Forever Tier 1" } }, { N"Tier 1", { N"Tier 1 - Molten Core" } },
           { N"Tier 2", { N"Tier 2 - Blackwing Lair" } }, { N"Tier 3", { N"Tier 3 - Naxxramas" } } },
  dungeon = { { N"Dungeon 1", { N"Dungeon Set 1" } }, { N"Dungeon 2", { N"Dungeon Set 2" } } },
  pvp = { { N"Rare (Rank 7-10)", { N"Rank 7-10 (rare)" } }, { N"Epic (Rank 12-13)", { N"Rank 12-13 (epic)" } },
          { N"Rank 14", { N"Rank 14 weapons" } } }, -- Arathi Basin under "Other Sets" (user 22.10.)
  crafted = { { "Leatherworking", { "Leatherworking" } }, { "Blacksmithing", { "Blacksmithing" } }, { "Tailoring", { "Tailoring" } } },
}
for _, list in pairs(TABS) do
  for _, t in ipairs(list) do t.set = {}; for _, sub in ipairs(t[2]) do t.set[sub] = true end end
end

-- st: 1 obtainable, 2 made for Forever but no source known yet, 0 not in Forever yet
local STATUS = {
  -- sets marked "not in Forever yet" show no note any more (6.2.14-beta4, user 21.11.: "den Hinweis Not in forever yet ...
  -- bitte entfernen")
  [0] = { c = {0.62, 0.50, 0.46} },
  -- the "Source not known yet" note of Forever sets is gone too (6.14.0-beta27, user 10.12.2026: "source not known yet.. entfernen")
  [2] = { c = {0.95, 0.70, 0.28} },
}
-- words from Data/Armory.lua that are shown with L[...] (armor and weapon types, slots, kinds; extract.py counts them here)
local function _words() return N"Cloth", N"Leather", N"Mail", N"Plate", N"Sword", N"Mace", N"Fist Weapon", N"Dagger", N"Axe", N"Shield",
  N"Polearm", N"Staff", N"Bow", N"Crossbow", N"Gun", N"Head", N"Neck", N"Shoulder", N"Back", N"Chest", N"Wrist", N"Hands", N"Waist",
  N"Legs", N"Feet", N"Finger", N"Trinket", N"Main Hand", N"One-Hand", N"Two-Hand", N"Off Hand", N"Ranged", N"Tabard",
  N"Held In Off-hand", N"Recipe", N"Item", N"Back (slot)",
  -- the versions of Dungeon Set 2 (6.7.0-beta22)
  N"Balance", N"Restoration", N"Feral DPS", N"Feral Tank", N"Melee DPS", N"Protection", N"Retribution", N"Holy", N"Healer",
  N"Shadow", N"Elemental", N"Enhancement DPS" end

-- Saved choices (per character): class filter, hide unreleased sets, item kind.
local function prefs()
  if type(OneForAllCharDB) ~= "table" then return {} end
  OneForAllCharDB.armory = OneForAllCharDB.armory or {}
  return OneForAllCharDB.armory
end
local function playerClass()
  if FLT.ViewClass then return FLT.ViewClass() end -- Essential: the class picked in the header
  local _, token = UnitClass("player")
  return token
end

-- Item helpers ------------------------------------------------------------
local GetItemCount = GetItemCount or (C_Item and C_Item.GetItemCount)
local IsEquippedItem = IsEquippedItem or (C_Item and C_Item.IsEquippedItem)

local SW = FLT.SlotWord or function(w) return w and L[w] end -- slot / item words ("Back" is not the button "Back")
local function itemName(id, fallback)
  -- German client + German chosen: the client's item name first (beta12); else our English name from the data
  if fallback and not (FLT.ClientTexts and FLT.ClientTexts()) then return fallback end
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not n and GetItemInfo then n = GetItemInfo(id) end
  if not n and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  return n or fallback or (L["Item"] .. " " .. id)
end
local function setItemIcon(tex, id, icon)
  if type(icon) == "number" and icon > 0 then tex:SetTexture(icon)
  elseif type(icon) == "string" then tex:SetTexture("Interface\\Icons\\" .. icon)
  else
    local fid = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    tex:SetTexture(fid or "Interface\\Icons\\INV_Misc_QuestionMark")
  end
end
local function qualityColor(q) return UI.QualityColor(q, TEXT) end

-- "equipped", "bags", "bank" or nil
local function ownedWhere(id)
  if not id then return nil end
  -- (6.15.0-beta5: the Forever client has no global IsEquippedItem / GetItemCount - worn items counted as not owned)
  if FLT.IsWorn and FLT.IsWorn(id) then return "equipped" end
  if FLT.bagItems and FLT.bagItems[id] then return "bags" end
  if FLT.bankItems and FLT.bankItems[id] then return "bank" end
  if FLT.ItemCount and FLT.ItemCount(id, true) > 0 then return "bags" end
  return nil
end
local function setProgress(set)
  local owned, equipped = 0, 0
  for _, it in ipairs(set.i) do
    local w = ownedWhere(it[1])
    if w then owned = owned + 1 end
    if w == "equipped" then equipped = equipped + 1 end
  end
  return owned, equipped, #set.i
end

-- Faction sets / factions of the other side are not shown.
local function sideOK(x)
  if not x.side then return true end
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  return not fac or (x.side == "A") == (fac == "Alliance")
end

local function setForClass(set, token)
  if not sideOK(set) then return false end
  if not token then return true end
  if not set.cls or #set.cls == 0 then return true end
  for _, c in ipairs(set.cls) do if c == token then return true end end
  return false
end

local function setIcon(set)
  for _, it in ipairs(set.i) do if it[3] == "Chest" then return it end end
  return set.i[1]
end

-- Set name and bonuses in the client's language (beta12): read once from the tooltip of the set's first piece
-- ("Name (0/6)", "(2) Set: ...", worn bonuses as "Set: ..."); nil until the item is loaded or when ClientTexts is off
local setLoc = {}
-- a client format ("%s (%d/%d)", German "%1$s (%2$d/%3$d)") as a match pattern; nil when it cannot be one
local function fmtPat(fmt)
  local p = "^" .. fmt:gsub("%%%d%$", "%%"):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%d", "(%%d+)"):gsub("%%s", "(.+)") .. "$"
  return pcall(string.find, "", p) and p or nil
end
-- the text captures of a match (positional formats can put the number first)
local function textOf(a, b, c) if a and not tonumber(a) then return a end if b and not tonumber(b) then return b end return c end
local pats -- { name, gray bonus, active bonus }, made once
local function clientSet(s)
  if not (FLT.ClientTexts and FLT.ClientTexts()) then return nil end
  local c = setLoc[s.id]; if c then return c end
  local TI = type(C_TooltipInfo) == "table" and C_TooltipInfo.GetItemByID
  if type(TI) ~= "function" or type(ITEM_SET_NAME) ~= "string" or not s.i[1] then return nil end
  pats = pats or { fmtPat(ITEM_SET_NAME), type(ITEM_SET_BONUS_GRAY) == "string" and fmtPat(ITEM_SET_BONUS_GRAY),
    type(ITEM_SET_BONUS) == "string" and fmtPat(ITEM_SET_BONUS) }
  local pn, pg, pa = pats[1], pats[2], pats[3]
  if not pn then return nil end
  local ok, data = pcall(TI, s.i[1][1])
  if not (ok and type(data) == "table" and type(data.lines) == "table") then return nil end
  local name, b = nil, {}
  for _, line in ipairs(data.lines) do
    local t = (FLT.Str(line.leftText) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    if not name then name = textOf(t:match(pn)) end
    local x = pg and textOf(t:match(pg))
    if not x and pa then x = textOf(t:match(pa)) end
    if x then b[#b + 1] = x end
  end
  if not name then -- not loaded yet: ask for it, the Armory redraws when it arrives
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, s.i[1][1]) end
    return nil
  end
  c = { n = name, b = (#b == #(s.b or {})) and b or nil }
  setLoc[s.id] = c
  return c
end
-- a set with versions (Dungeon Set 2 has one per spec in WoW Forever, 6.7.0-beta22) carries its version behind the name
local function setName(s)
  local c = clientSet(s); local n = c and c.n or s.n
  return s.var and (n .. " (" .. L[s.var] .. ")") or n
end
-- source texts from the data: "Crafted: Tailoring" / "Quest: ..." translated, "Dungeon - Boss" as it is (for now)
local function sourceText(src)
  local prof = src:match("^Crafted: (.+)$")
  if prof then return string.format(L["Crafted: %s"], L[prof]) end
  local pvp = src:match("^PvP: (.+)$") -- (6.7.0-beta22: the PvP sets are in WoW Forever; the tab's label)
  if pvp then return string.format(L["PvP: %s"], L[pvp]) end
  local q = src:match("^Quest: (.+)$")
  return q and string.format(L["Quest: %s"], q) or src
end
-- Source text -> action (open the dungeon / the Professions tab).
local function findDungeon(name)
  for _, d in ipairs(FLT.DUNGEONS or {}) do if d.name == name then return d end end
end
local function sourceAction(src)
  if type(src) ~= "string" then return nil end
  if src:find("^Crafted:") then
    return function() if FLT.OpenPanel then FLT:OpenPanel("professions") end end, L["Professions"]
  end
  local dname, boss = src:match("^(.-) %- (.+)$")
  if src:find("^Quest:") then dname = src:match("%(([^%)]+)%)$") end
  local d = dname and findDungeon(dname)
  if not d then return nil end
  return function()
    if FLT.OpenPanel then FLT:OpenPanel("dungeons") end
    if UI.OpenDungeon then UI.OpenDungeon(d, (not src:find("^Quest:")) and boss or nil) end
  end, d.name
end

local newText = UI.NewLine
local function setFontSize(fs, size)
  local font, _, flags = fs:GetFont(); if font then fs:SetFont(font, size, flags) end
end

local function itemTooltip(owner, id, name, slot, q)
  -- (6.16.0-beta2, Discord itsjustlukey 12.12.2026: next to the item name the tooltip covered the row's Chain button, source link and
  -- star - it hangs at the mouse now, like the boss loot)
  if type(owner) == "table" then rawset(owner, "_ofaTipFollow", true) end
  if H.tryShowItemTooltip and H.tryShowItemTooltip(owner, { id = id, name = name, slot = slot, quality = q }) then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if not pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id) then GameTooltip:AddLine(name or (L["Item"] .. " " .. id)) end
  GameTooltip:Show()
end
local function itemClick(id, name, slot, q, button)
  if H.handleDungeonItemClick then H.handleDungeonItemClick({ id = id, name = name, slot = slot, quality = q }, button) end
end

-- Scroll list with a row pool: list:SetRows(entries, build) where
-- build(row, entry) fills a recycled row; rows have a fixed height per kind.
local function scrollList(parent, width)
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 10, -10); sf:SetPoint("BOTTOMRIGHT", -28, 8)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(width, 1); sf:SetScrollChild(child)
  UI.AutoHideScrollBar(sf)
  sf.child = child
  return sf
end

-- the same rows, item names and tooltips on the Reputation tab (UI/Reputation.lua)
UI.ArmoryKit = { GOLD = GOLD, TEXT = TEXT, DIM = DIM, prefs = prefs, slotWord = SW, itemName = itemName, setItemIcon = setItemIcon,
  qualityColor = qualityColor, ownedWhere = ownedWhere, sideOK = sideOK, newText = newText, setFontSize = setFontSize,
  itemTooltip = itemTooltip, itemClick = itemClick, scrollList = scrollList }

local function createArmoryPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local P = prefs()
  -- the class filter always starts on the character's own class
  P.class = playerClass()
  if FLT.Ess and FLT.Ess.OnView then FLT.Ess.OnView(function() P.class = playerClass(); if refreshSets then pcall(refreshSets) end end) end -- Essential

  UI.TitleBand(panel)

  -- user 2026-12-31: no list on the left - the views are tabs across the top, the Gear Planner gets the whole width
  local nav, navTop = UI.TabStrip(panel, -74, 8, UI.PAGE_X + UI.PAGE_W - 16), 0
  local body = UI.NavBody(panel, nav)

  local views = {}
  local navButtons = {}
  local current -- "gear" or a group key
  local show -- forward

  local function hideViews() for _, v in pairs(views) do v:Hide() end end
  local function setNav(key) for k, b in pairs(navButtons) do b:SetActive(k == key) end end

  -- Class filter bar (shared by the set views) ----------------------------
  local filterBar = CreateFrame("Frame", nil, body); filterBar:SetPoint("TOPLEFT", 0, 0); filterBar:SetPoint("TOPRIGHT", 0, 0); filterBar:SetHeight(30)
  local classButtons = {}
  local refreshSets -- forward
  local function paintClassButtons()
    for _, b in ipairs(classButtons) do
      local on = (b.token or false) == (P.class or false)
      if b.ring then
        b.icon:SetAlpha(on and 1 or 0.6); FLT.Desat(b.icon, not on)
        if on then b.ring:SetVertexColor(FLT.SkinC(1, 0.84, 0.36, 1)) else b.ring:SetVertexColor(FLT.SkinC(0.55, 0.42, 0.22, 1)) end
      else
        b:SetActive(on)
      end
    end
  end
  do
    local allB = UI.GoldButton(filterBar, L["All classes"], 92, 26); allB:SetPoint("LEFT", 0, 0)
    allB.token = nil
    allB:SetScript("OnClick", function() P.class = false; paintClassButtons(); if refreshSets then refreshSets() end end)
    classButtons[#classButtons + 1] = allB
    local x = math.floor((allB:GetWidth() or 92) + 6) -- the button grows with a longer name (French / Spanish, beta42)
    for _, c in ipairs(CLASSES) do
      local b = CreateFrame("Button", nil, filterBar); b:SetSize(30, 30); b:SetPoint("LEFT", x, 0); x = x + 34
      local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetPoint("TOPLEFT", 3, -3); ic:SetPoint("BOTTOMRIGHT", -3, 3)
      ic:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
      local tc = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[c.token]
      if tc then
        local dx, dy = (tc[2] - tc[1]) * 0.06, (tc[4] - tc[3]) * 0.06
        ic:SetTexCoord(tc[1] + dx, tc[2] - dx, tc[3] + dy, tc[4] - dy)
      end
      local ring = b:CreateTexture(nil, "OVERLAY"); ring:SetAllPoints(); FLT.SetTex(ring, UI.ASSET_ROOT .. "talent_frame")
      local hl = b:CreateTexture(nil, "HIGHLIGHT"); FLT.SetTex(hl, UI.ASSET_ROOT .. "talent_frame"); hl:SetAllPoints(); hl:SetBlendMode("ADD")
      hl:SetVertexColor(FLT.SkinC(1, 0.86, 0.40, 0.85))
      b.icon, b.ring, b.token = ic, ring, c.token
      b:SetScript("OnClick", function() P.class = c.token; paintClassButtons(); if refreshSets then refreshSets() end end)
      b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(className(c.token)); GameTooltip:Show() end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      classButtons[#classButtons + 1] = b
    end
    -- (the switch "Hide sets not in Forever yet" went with the note, 6.2.14-beta4)
  end
  paintClassButtons()

  -- Set buttons of the group (TABS) + "Other Sets" drop-down -------------------
  -- tabPick[group] = index of a button, or the sub name picked under "Other Sets"; starts on the first button
  local tabBar = CreateFrame("Frame", nil, body); tabBar:SetPoint("TOPLEFT", 0, -36); tabBar:SetPoint("TOPRIGHT", 0, -36); tabBar:SetHeight(26); tabBar:Hide()
  local tabButtons, tabPick = {}, {}
  local otherB = UI.GoldButton(tabBar, L["Other Sets"], 170, 24, nil, 12)
  -- a long source name ends with "..." on the button, the whole name is in its tooltip (user 22.10.)
  otherB._label:SetWidth(170 - 40); otherB._label:SetWordWrap(false)
  otherB:SetScript("OnEnter", function(self)
    local pick = tabPick[current]
    if type(pick) ~= "string" then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(L[pick]); GameTooltip:Show()
  end)
  otherB:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local otherArrow = otherB:CreateTexture(nil, "OVERLAY"); otherArrow:SetSize(12, 12); otherArrow:SetPoint("RIGHT", -8, 0)
  FLT.SetTex(otherArrow, UI.ASSET_ROOT .. "chevron"); otherArrow:SetTexCoord(0, 0.5, 0, 1)
  -- the subs of a group that have no button, in data order
  local function otherSubs(group)
    local out, seen, tabs = {}, {}, TABS[group] or {}
    for _, st in ipairs(FLT.ARMORY_SETS or {}) do
      local sub = st.sub
      if st.g == group and sub and not seen[sub] then
        local inTab = false
        for _, t in ipairs(tabs) do if t.set[sub] then inTab = true end end
        if not inTab then seen[sub] = true; out[#out + 1] = sub end
      end
    end
    return out
  end
  local function paintTabs()
    local tabs = TABS[current]
    if tabs and tabPick[current] == nil then -- the first button (user 22.10.) that has sets for the class filter
      tabPick[current] = 1
      for i = #tabs, 1, -1 do
        for _, st in ipairs(FLT.ARMORY_SETS or {}) do
          if st.g == current and tabs[i].set[st.sub or ""] and setForClass(st, P.class or nil) then tabPick[current] = i; break end
        end
      end
    end
    for i, b in ipairs(tabButtons) do
      local t = tabs and tabs[i]
      b:SetShown(t ~= nil)
      if t then
        b:SetLabel(L[t[1]]); b:SetActive(tabPick[current] == i)
      end
    end
    local pick = tabPick[current]
    local isOther = type(pick) == "string"
    otherB:SetLabel(isOther and L[pick] or L["Other Sets"]); otherB:SetActive(isOther)
    otherB:SetShown(tabs ~= nil and #otherSubs(current) > 0)
    otherB:ClearAllPoints(); otherB:SetPoint("LEFT", tabButtons[tabs and #tabs or 1], "RIGHT", 10, 0)
  end
  for i = 1, 4 do
    local b = UI.GoldButton(tabBar, "", 126, 24, nil, 12)
    if i == 1 then b:SetPoint("LEFT", 0, 0) else b:SetPoint("LEFT", tabButtons[i - 1], "RIGHT", 6, 0) end
    b:SetScript("OnClick", function() tabPick[current] = i; paintTabs(); if refreshSets then refreshSets() end end)
    tabButtons[i] = b
  end
  otherB:SetScript("OnClick", function(self)
    local opts, longest = {}, 0
    for _, sub in ipairs(otherSubs(current)) do
      opts[#opts + 1] = { key = sub, label = L[sub] }
      longest = math.max(longest, #L[sub])
    end
    -- wide enough for the longest name (the list was narrower than its text, user 22.10.)
    UI.OpenDropDown(self, opts, tabPick[current], function(k)
      tabPick[current] = k
      paintTabs(); if refreshSets then refreshSets() end
    end,
      math.max(220, math.floor(longest * 7.6 + 44)))
  end)

  -- SET VIEW (one for all groups) ----------------------------------------
  local setView = CreateFrame("Frame", nil, body); setView:SetPoint("TOPLEFT", 0, -36); setView:SetPoint("BOTTOMRIGHT", 0, 0); setView:Hide()
  views.sets = setView
  local LIST_W, ROW_W = 262, 258
  local left = CreateFrame("Frame", nil, setView); left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(300)
  UI.Column(left, 4)
  local lsf = scrollList(left, LIST_W)
  local right = CreateFrame("Frame", nil, setView); right:SetPoint("TOPLEFT", 308, 0); right:SetPoint("BOTTOMRIGHT")
  local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate"))
  dsf:SetPoint("TOPLEFT", 14, -12); dsf:SetPoint("BOTTOMRIGHT", -28, 10)
  local DW = 452
  local detail = CreateFrame("Frame", nil, dsf); detail:SetSize(DW, 1); dsf:SetScrollChild(detail)
  UI.AutoHideScrollBar(dsf)
  local emptyText = newText(right, "GameFontDisable", 400); emptyText:SetPoint("CENTER"); emptyText:SetJustifyH("CENTER"); emptyText:SetText(L["No sets for this filter."])

  local selectedSet = {} -- group -> set id
  local setRows, headRows = {}, {}
  local renderDetail -- forward

  local function setRow(i)
    local r = setRows[i]; if r then return r end
    r = CreateFrame("Button", nil, lsf.child); r:SetSize(ROW_W, 38)
    r.card = UI.CardRow(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 6, 0)
    r.name = newText(r, "GameFontHighlight", 190); r.name:SetPoint("TOPLEFT", 42, -5)
    r.sub = newText(r, "GameFontHighlightSmall", 200, DIM); r.sub:SetPoint("TOPLEFT", 42, -21)
    r:SetScript("OnClick", function(self) selectedSet[current] = self.set.id; refreshSets(true) end)
    r:SetScript("OnEnter", function(self)
      local st = STATUS[self.set.st]
      if not (st and st.text) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(self.set.n, 1, 0.82, 0)
      GameTooltip:AddLine(L[st.text], unpack(st.c)); GameTooltip:AddLine(L[st.tip], 1, 1, 1, true); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    setRows[i] = r
    return r
  end
  local function headRow(i)
    local h = headRows[i]; if h then return h end
    h = CreateFrame("Frame", nil, lsf.child); h:SetSize(ROW_W, 22)
    h.text = newText(h, "GameFontNormalSmall", ROW_W - 8, UI.HEAD_GOLD); h.text:SetPoint("LEFT", 4, -2)
    local line = makeTexture(h, "ARTWORK", 0.72, 0.50, 0.12, 0.45); line:SetPoint("BOTTOMLEFT", 2, 0); line:SetPoint("BOTTOMRIGHT", -2, 0); line:SetHeight(1)
    headRows[i] = h
    return h
  end

  local function filteredSets(group)
    local out = {}
    for _, s in ipairs(FLT.ARMORY_SETS or {}) do
      if s.g == group and setForClass(s, P.class or nil) then
        local tabs, pick = TABS[group], tabPick[group]
        local ok = true
        if tabs then
          if type(pick) == "string" then ok = s.sub == pick
          else ok = (tabs[pick or 1] or tabs[1]).set[s.sub or ""] or false end
        end
        if ok then out[#out + 1] = s end
      end
    end
    -- highest level first (user 22.10.) within each source (headings stay together), otherwise the data order
    local pos, subPos = {}, {}
    for i, st in ipairs(out) do pos[st] = i; local k = st.sub or ""; subPos[k] = subPos[k] or i end
    table.sort(out, function(a, b)
      local sa, sb = subPos[a.sub or ""], subPos[b.sub or ""]
      if sa ~= sb then return sa < sb end
      local la, lb = a.lv or 0, b.lv or 0
      if la ~= lb then return la > lb end
      return pos[a] < pos[b]
    end)
    return out
  end

  refreshSets = function(keepScroll)
    if current == "gear" then return end
    if not views.sets:IsShown() then return end
    local list = filteredSets(current)
    for _, r in ipairs(setRows) do r:Hide() end
    for _, h in ipairs(headRows) do h:Hide() end
    local y, nr, nh, lastSub = -2, 0, 0, false
    local sel
    for _, s in ipairs(list) do
      if s.id == selectedSet[current] then sel = s end
    end
    sel = sel or list[1]
    if sel then selectedSet[current] = sel.id end
    for _, s in ipairs(list) do
      local raw = s.sub or GROUP_LABEL[s.g]
      local d = findDungeon(raw)
      local sub = L[raw]
      if d and d.level then sub = sub .. "  |cff9d9d9d" .. FLT.DOT .. "  " .. d.level .. "|r" end
      if sub ~= lastSub then
        nh = nh + 1; local h = headRow(nh); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); h:Show(); y = y - 24
        h.text:SetText(sub); lastSub = sub
      end
      nr = nr + 1
      local r = setRow(nr); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show(); y = y - 41
      r.set = s
      local first = setIcon(s)
      setItemIcon(r.icon, first[1], first[5]); FLT.Desat(r.icon, false); r.icon:SetAlpha(1)
      r.name:SetText(setName(s))
      local owned, _, total = setProgress(s)
      r.name:SetTextColor(qualityColor(first[4]))
      local info = string.format(L["%d / %d owned"], owned, total)
      if s.arm then info = info .. "  " .. FLT.DOT .. "  " .. L[s.arm] end
      if s.lv then info = info .. "  " .. FLT.DOT .. "  " .. string.format(L["Lvl %d"], s.lv) end
      r.sub:SetText(info)
      r.card:SetSelected(s == sel)
    end
    lsf.child:SetHeight(math.max(1, -y))
    if not keepScroll then lsf:SetVerticalScroll(0) end
    emptyText:SetShown(sel == nil); dsf:SetShown(sel ~= nil)
    if sel then renderDetail(sel) end
  end

  -- detail pane: header, pieces, bonuses (pooled widgets)
  local dTitle = newText(detail, "GameFontNormalLarge", DW - 10, GOLD); dTitle:SetPoint("TOPLEFT", 2, -2); setFontSize(dTitle, 17)
  local dSub = newText(detail, "GameFontHighlightSmall", DW - 10, DIM); dSub:SetPoint("TOPLEFT", 2, -26)
  local dStatus = newText(detail, "GameFontHighlightSmall", DW - 10); dStatus:SetPoint("TOPLEFT", 2, -42); dStatus:SetWordWrap(true)
  local dProgress = newText(detail, "GameFontNormal", DW - 10, TEXT); dProgress:SetPoint("TOPLEFT", 2, -60)
  local piecesTitle = UI.SectionTitle(detail, L["Pieces"], 2, -84, -6)
  local pieceRows = {}
  local function pieceRow(i)
    local r = pieceRows[i]; if r then return r end
    r = CreateFrame("Button", nil, detail); r:SetSize(DW - 4, 36)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.card = UI.CardRow(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 5, 0)
    r.name = newText(r, "GameFontHighlight", 215); r.name:SetPoint("TOPLEFT", 40, -4)
    r.src = newText(r, "GameFontHighlightSmall", 215, DIM); r.src:SetPoint("TOPLEFT", 40, -20)
    r.own = newText(r, "GameFontHighlightSmall", 66); r.own:SetPoint("RIGHT", -96, 0); r.own:SetJustifyH("RIGHT"); r.own._ofaNoAnchor = true
    r.check = r:CreateTexture(nil, "OVERLAY"); r.check:SetSize(16, 16); r.check:SetPoint("RIGHT", -166, 0)
    r.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    -- star far right like everywhere else, "Show" left of it (user 22.10.)
    r.star = UI.WishStar(r); r.star:SetPoint("RIGHT", -10, 0)
    r.go = UI.GoldButton(r, L["Show"], 54, 20, nil, 11); r.go:SetPoint("RIGHT", -38, 0)
    r:SetHitRectInsets(0, 96, 0, 0) -- no item tooltip over "Show" and the star (like the gear planner)
    r:SetScript("OnEnter", function(self) itemTooltip(self, self.it[1], self.itName, self.it[3], self.it[4]) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self, button) itemClick(self.it[1], self.itName, self.it[3], self.it[4], button) end)
    pieceRows[i] = r
    return r
  end
  local bonusTitle = UI.SectionTitle(detail, L["Set bonuses"], 2, -300, -6)
  local bonusLines = {}
  local function bonusLine(i)
    local b = bonusLines[i]; if b then return b end
    b = FLT.NewFS(detail, nil, "OVERLAY", "GameFontHighlightSmall"); b:SetWidth(DW - 16); b:SetJustifyH("LEFT")
    bonusLines[i] = b
    return b
  end
  local dNote = newText(detail, "GameFontDisableSmall", DW - 10); dNote:SetWordWrap(true)

  renderDetail = function(s)
    dTitle:SetText(setName(s))
    local cls = {}
    for _, c in ipairs(s.cls or {}) do cls[#cls + 1] = className(c) end
    local parts = { L[s.sub or GROUP_LABEL[s.g]] }
    if s.arm then parts[#parts + 1] = L[s.arm] end
    if s.lv then parts[#parts + 1] = string.format(L["Requires level %d"], s.lv) end
    if #cls > 0 and #cls < 9 then parts[#parts + 1] = table.concat(cls, ", ") end
    dSub:SetText(table.concat(parts, "  " .. FLT.DOT .. "  "))
    local st = STATUS[s.st]
    if s.st == 0 or s.st == 2 then dStatus:SetText("") -- no note any more (6.2.14-beta4 / 6.14.0-beta27), and no "obtainable" claim either
    elseif st then dStatus:SetText(L[st.text] .. ": " .. L[st.tip]); dStatus:SetTextColor(FLT.TextC(unpack(st.c)))
    else dStatus:SetText(L["Obtainable in WoW Forever"]); dStatus:SetTextColor(0.35, 0.85, 0.35) end
    local owned, equipped, total = setProgress(s)
    dProgress:SetText(string.format(L["Owned %d / %d"], owned, total) .. (equipped > 0 and ("   " .. string.format(L["(%d equipped)"], equipped)) or ""))
    local y = -42 - math.max(14, dStatus:GetStringHeight() or 14) - 6
    dProgress:ClearAllPoints(); dProgress:SetPoint("TOPLEFT", 2, y); y = y - 26
    piecesTitle:ClearAllPoints(); piecesTitle:SetPoint("TOPLEFT", 2, y)
    y = y - 26
    for _, r in ipairs(pieceRows) do r:Hide() end
    for i, it in ipairs(s.i) do
      local r = pieceRow(i); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show(); y = y - 39
      r.it = it; r.itName = itemName(it[1], it[2])
      setItemIcon(r.icon, it[1], it[5])
      r.name:SetText(r.itName); r.name:SetTextColor(qualityColor(it[4]))
      local src = it[6] and it[6][1]
      local srcText = (it[3] and SW(it[3]) or "") .. (it[7] and (", " .. L[it[7]]) or "")
      if src then srcText = srcText .. "  " .. FLT.DOT .. "  " .. sourceText(src)
      elseif s.st == 1 then srcText = srcText .. "  " .. FLT.DOT .. "  " .. L["source not known yet"] end
      if it[6] and #it[6] > 1 then srcText = srcText .. string.format("  (+%d)", #it[6] - 1) end
      r.src:SetText(srcText)
      r.star:SetItem(it[1])
      local w = ownedWhere(it[1])
      r.check:SetShown(w ~= nil)
      r.own:SetText(w and L[w == "equipped" and N"Equipped" or (w == "bank" and N"Bank" or N"Bags")] or "")
      r.own:SetTextColor(0.40, 0.85, 0.40)
      local action, target = sourceAction(src)
      if action then
        r.go:Show(); r.go:SetScript("OnClick", action)
        r.go:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(string.format(L["Open %s"], target), 1, 0.82, 0); GameTooltip:Show() end)
        r.go:SetScript("OnLeave", function() GameTooltip:Hide() end)
      else
        r.go:Hide()
      end
    end
    y = y - 8
    bonusTitle:ClearAllPoints(); bonusTitle:SetPoint("TOPLEFT", 2, y); y = y - 28
    for _, b in ipairs(bonusLines) do b:Hide() end
    if #(s.b or {}) == 0 then
      local b = bonusLine(1); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y); b:Show()
      b:SetText(L["Set bonuses are not known yet."]); b:SetTextColor(FLT.TextC(unpack(DIM))); y = y - 18
    end
    local cs = clientSet(s)
    for i, bonus in ipairs(s.b or {}) do
      local b = bonusLine(i); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 8, y); b:Show()
      b:SetText(string.format(L["(%d) Set: %s"], bonus[1], cs and cs.b and cs.b[i] or bonus[2]))
      if equipped >= bonus[1] then b:SetTextColor(0.35, 0.90, 0.35) else b:SetTextColor(FLT.TextC(unpack(DIM))) end
      y = y - (b:GetStringHeight() or 14) - 6
    end
    y = y - 6
    dNote:ClearAllPoints(); dNote:SetPoint("TOPLEFT", 2, y)
    dNote:SetText(L["Bonuses light up for the pieces you wear. Hover a piece for its tooltip, Shift-click to link it."])
    y = y - 30
    detail:SetHeight(-y)
  end

  -- GEAR PLANNER (UI/GearPlanner.lua) -----------------------------------------
  local gear = UI.CreateGearPlanner(body)
  views.gear = gear
  -- Essential: Gear Planner > Cheap Upgrades (the link on the auction house's Essential tab, UI/AHTab.lua)
  UI.ArmoryCheapUpgrades = function() show("gear"); if gear.SelectTab then gear.SelectTab("cheap") end end

  -- NAVIGATION ---------------------------------------------------------------
  -- Raid Sets > Forever T1 for one of the given classes (yours when it is among them) - the tier tokens of the raids (6.14.0-beta8)
  UI.ArmoryShowTier = function(classes)
    local mine = playerClass()
    local pick = classes and classes[1] or mine
    for _, c in ipairs(classes or {}) do if c == mine then pick = mine end end
    P.class = pick; paintClassButtons()
    tabPick.raid = 1; selectedSet.raid = nil
    show("raid")
  end
  show = function(key)
    current = key
    hideViews(); setNav(key)
    local own = key == "gear" -- views without the class / set bars
    filterBar:SetShown(false) -- Essential: the class is picked in the window's header (own = 'views without the bar')
    if key == "gear" then gear:Show(); gear:Refresh()
    else
      local tabs = TABS[key] ~= nil
      tabBar:SetShown(tabs)
      if tabs then paintTabs() end
      setView:ClearAllPoints(); setView:SetPoint("TOPLEFT", 0, tabs and -68 or -36); setView:SetPoint("BOTTOMRIGHT", 0, 0)
      setView:Show(); refreshSets()
    end
    if own then tabBar:Hide() end
  end
  local navY = navTop
  local function navButton(key, label, icon)
    local b; b, navY = UI.NavEntry(nav, navY, label, icon)
    b:SetScript("OnClick", function() show(key) end)
    navButtons[key] = b
    return b
  end
  local function divider() navY = UI.NavSeparator(nav, navY) end
  navButton("gear", L["Gear Planner"], "Interface\\Icons\\INV_Misc_Note_05")
  divider()
  for _, g in ipairs(GROUPS) do navButton(g.key, L[g.label], g.icon) end

  -- Item names and ownership arrive later: redraw (throttled) while visible.
  local pending, gearChanged, lastRedraw, otherEvent = false, false, 0, false
  local function redraw()
    pending = false
    lastRedraw = GetTime and GetTime() or 0
    local changed, itemsOnly = gearChanged, not otherEvent; gearChanged, otherEvent = false, false
    if not panel:IsVisible() then return end
    if current == "gear" then gear:Refresh(changed, itemsOnly) elseif current then refreshSets(true) end
  end
  local ev = CreateFrame("Frame", nil, panel)
  ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  pcall(ev.RegisterEvent, ev, "ITEM_DATA_LOAD_RESULT") -- C_Item.RequestLoadItemDataByID answers with this one (names in German)
  ev:RegisterEvent("BAG_UPDATE_DELAYED")
  ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  ev:RegisterEvent("UPDATE_FACTION")
  ev:RegisterEvent("QUEST_TURNED_IN")
  ev:RegisterEvent("QUEST_ACCEPTED") -- quest rewards in the Gear Planner (debounced, only while the panel is shown)
  pcall(ev.RegisterEvent, ev, "QUEST_REMOVED")
  ev:SetScript("OnEvent", function(_, event, id, success)
    if event == "PLAYER_EQUIPMENT_CHANGED" then gearChanged = true end
    -- 6.2.14: bags, reputation, quests can change what the Gear Planner lists - a full pass; item data alone does not
    if event ~= "GET_ITEM_INFO_RECEIVED" and event ~= "ITEM_DATA_LOAD_RESULT" and panel:IsVisible() then otherEvent = true end
    -- a failed load: no redraw (it would ask again). 6.2.10 (user 15.11., video: "All slots" lagged without end): the
    -- same for GET_ITEM_INFO_RECEIVED - items the server does not know failed, the redraw asked for them again, and so
    -- on forever. The Gear Planner leaves those items out (FLT.ItemLoadFailed).
    if (event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED") and success == false then
      if id then FLT.ItemLoadFailed = FLT.ItemLoadFailed or {}; FLT.ItemLoadFailed[id] = true end
      return
    end
    if pending or not panel:IsVisible() then return end
    -- 6.2.14 (user 22.11., video: the Gear Planner froze every 1.5 s in Orgrimmar): item data for items the planner does not
    -- wait for (other players' gear, chat links) is no reason to go through its whole list again
    if current == "gear" and (event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT") and FLT.GearPlannerWants
      and not FLT.GearPlannerWants(id) then return end
    pending = true
    -- while many items arrive the redraws come at most every 1.5 s (each one goes through the whole list)
    local now = GetTime and GetTime() or 0
    local wait = math.max(0.4, 1.5 - (now - lastRedraw))
    if C_Timer and C_Timer.After then C_Timer.After(wait, function() FLT.SafeCall("Armory", redraw) end) else redraw() end
  end)
  panel.Refresh = function() if panel:IsVisible() and current then show(current) end end

  show("gear")
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "armory", label = N"Armory", order = 1, tabWidth = 96, create = createArmoryPanel })
