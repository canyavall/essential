-- Essential: the Bank tab (2026-12-20, user: "another tab we miss is the bank, I want to be able to see my bank or any of my chars
-- bank on any place"). The bags and bank of every character of yours, read from what Characters.lua saves when he plays
-- (OneForAllDB.chars[key].bags / .bank = { [item ID] = count }, .bankAt = when his bank was last open). Left the characters
-- ("All characters" adds them up), on top Bank / Bags / Both and the search over item names, then the items like bank slots:
-- icon, count, rarity border; the tooltip names who has how many. Worth at the auction prices when the Auction module is on.
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end

local B = {}
FLT.Ess.BankUI = B
local SLOT, GAP = 38, 5

-- data ----------------------------------------------------------------------------------------------------------------------
local function chars() return type(OneForAllDB) == "table" and type(OneForAllDB.chars) == "table" and OneForAllDB.chars or {} end
local function nameOf(key, d) return (FLT.ShowName and FLT.ShowName(key, d)) or d.name or "?" end
-- your characters: the played one first, then this server, then the others; by name
function B.Characters()
  local out = {}
  local myKey = FLT.CharKey and FLT.CharKey()
  local realm = GetRealmName and GetRealmName() or ""
  for key, d in pairs(chars()) do
    if type(d) == "table" and d.name and (d.bags or d.bank) then
      out[#out + 1] = { key = key, d = d, mine = (FLT.IsMyChar and FLT.IsMyChar(key)) or key == myKey, here = d.realm == realm }
    end
  end
  table.sort(out, function(a, b)
    if a.mine ~= b.mine then return a.mine end
    if a.here ~= b.here then return a.here end
    if (a.d.realm or "") ~= (b.d.realm or "") then return (a.d.realm or "") < (b.d.realm or "") end
    return tostring(a.d.name) < tostring(b.d.name)
  end)
  return out
end
-- the items of one character (key) or all (nil): { [id] = count } for where = "bank" | "bags" | "both"
function B.Items(key, where)
  local out = {}
  local function add(src) for id, n in pairs(type(src) == "table" and src or {}) do out[id] = (out[id] or 0) + n end end
  for k, d in pairs(chars()) do
    if type(d) == "table" and (key == nil or k == key) then
      if where ~= "bags" then add(d.bank) end
      if where ~= "bank" then add(d.bags) end
    end
  end
  return out
end
-- who has an item: { { name, class, bank, bags }, ... } most first
function B.Owners(id)
  local out = {}
  for _, c in ipairs(B.Characters()) do
    local bank, bags = type(c.d.bank) == "table" and c.d.bank[id] or 0, type(c.d.bags) == "table" and c.d.bags[id] or 0
    if bank + bags > 0 then out[#out + 1] = { name = nameOf(c.key, c.d), class = c.d.class, bank = bank, bags = bags } end
  end
  table.sort(out, function(a, b) return a.bank + a.bags > b.bank + b.bags end)
  return out
end

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local function itemName(id)
  return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id)) or nil
end
local function quality(id)
  local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
  if q == nil and GetItemInfo then q = select(3, GetItemInfo(id)) end
  return q
end
local function icon(id)
  return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- the item's kind: class ID, subclass ID and the game's name of the class (GetItemInfoInstant needs no server answer)
-- (2026-12-21, user: "order the items in it by type") the kinds in the order of a sorted bank: gear first, then what you use,
-- craft with and quest for. Class IDs: 2 weapon, 4 armor, 0 consumable, 7 trade goods, 5 reagent, 9 recipe, 1 container,
-- 6 projectile, 11 quiver, 3 gem, 12 quest, 13 key, 15 miscellaneous.
B.KIND_ORDER = { 2, 4, 0, 7, 5, 9, 1, 6, 11, 3, 12, 13, 15 }
local kindRank = {}
for i, c in ipairs(B.KIND_ORDER) do kindRank[c] = i end
local KIND_NAME = { [0] = N"Consumables", [1] = N"Containers", [2] = N"Weapons", [3] = N"Gems", [4] = N"Armor", [5] = N"Reagents",
  [6] = N"Projectiles", [7] = N"Trade goods", [9] = N"Recipes", [11] = N"Quivers", [12] = N"Quest items", [13] = N"Keys",
  [15] = N"Miscellaneous" }
function B.Kind(id)
  local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not GetItemInfoInstant then return 15, 0, L["Miscellaneous"] end
  local _, typeName, _, _, _, classID, subID = GetItemInfoInstant(id)
  classID = tonumber(classID) or 15
  return classID, tonumber(subID) or 0, (KIND_NAME[classID] and L[KIND_NAME[classID]]) or typeName or L["Miscellaneous"]
end
B.SORTS = { "type", "rarity", "name" }
B.SORT_LABEL = { type = N"By type", rarity = N"By rarity", name = N"By name" }
-- the rows to show: { { id, n, name, q, kind, sub, kindName }, ... } matching text (lowercase), sorted by
--   "type" (default): kind in KIND_ORDER, subclass, then rarity and name; "rarity": best first, then name; "name"
function B.List(key, where, text, sort)
  local out = {}
  local id0 = tonumber(text or "")
  sort = sort or "type"
  for id, n in pairs(B.Items(key, where)) do
    local name = itemName(id)
    if not text or text == "" or id == id0 or (name and name:lower():find(text, 1, true)) then
      local kind, sub, kindName = B.Kind(id)
      out[#out + 1] = { id = id, n = n, name = name or ("item " .. id), q = quality(id) or 1, kind = kind, sub = sub, kindName = kindName }
    end
  end
  table.sort(out, function(a, b)
    if sort == "type" then
      local ka, kb = kindRank[a.kind] or 99, kindRank[b.kind] or 99
      if ka ~= kb then return ka < kb end
      if a.kind ~= b.kind then return a.kind < b.kind end
      if a.sub ~= b.sub then return a.sub < b.sub end
    end
    if sort ~= "name" and a.q ~= b.q then return a.q > b.q end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  return out
end
local function settings() return FLT.Ess.Sub and FLT.Ess.Sub("bank", { sort = "type" }) or { sort = "type" } end
local function price(id) return FLT.Ess.Price and FLT.Ess.Price(id) or nil end

-- the page -------------------------------------------------------------------------------------------------------------------
local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  -- the character picked on top of the window when it is one of yours, else the played one
  local W = FLT.Who
  local function onTop() return (W and W.key) or (FLT.CharKey and FLT.CharKey()) end
  local state = { key = onTop(), where = "bank", text = "", sort = settings().sort or "type" }
  -- another one picked there: shown here too; one picked in the list on the left stays until then
  local top = state.key
  if FLT.Ess.OnView then
    FLT.Ess.OnView(function() if onTop() ~= top then top = onTop(); state.key = top end end)
  end

  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Item name or ID..."],
    onSearch = function(t) state.text = (t or ""):lower(); if panel.Refresh then panel:Refresh() end end })
  head:Set("Interface\\Icons\\INV_Misc_Bag_10_Blue", L["Bank"],
    L["The bags and bank of every character of yours, as they were at each one's last login (the bank: when it was last open)."])

  local bBank = UI.GoldButton(panel, L["Bank"], 90, 22); bBank:SetPoint("TOPLEFT", 8, -62)
  local bBags = UI.GoldButton(panel, L["Bags"], 90, 22); bBags:SetPoint("LEFT", bBank, "RIGHT", 6, 0)
  local bBoth = UI.GoldButton(panel, L["Bags & bank"], 120, 22); bBoth:SetPoint("LEFT", bBags, "RIGHT", 6, 0)
  local info = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall"); info:SetPoint("LEFT", bBoth, "RIGHT", 12, 0)
  info:SetTextColor(0.72, 0.70, 0.66)
  for b, w in pairs({ [bBank] = "bank", [bBags] = "bags", [bBoth] = "both" }) do
    b:SetScript("OnClick", function() state.where = w; panel:Refresh() end)
  end
  -- the order of the items, kept for next time
  local sortBtns = {}
  local prev
  for i = #B.SORTS, 1, -1 do
    local k = B.SORTS[i]
    local b = UI.GoldButton(panel, L[B.SORT_LABEL[k]], 86, 22, nil, 11)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", -26, -62) end
    b:SetScript("OnClick", function() state.sort = k; settings().sort = k; panel:Refresh() end)
    sortBtns[k], prev = b, b
  end
  info:SetPoint("RIGHT", prev, "LEFT", -8, 0); info:SetJustifyH("LEFT"); info:SetWordWrap(false)

  -- left: the characters
  local LIST_W = 210
  local people = FLT.Ess.PlayerList(panel, { top = -94, w = LIST_W, onClick = function(self) state.key = self.key; panel:Refresh() end })

  -- right: the items like bank slots
  local gsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  gsf:SetPoint("TOPLEFT", LIST_W + 38, -94); gsf:SetPoint("BOTTOMRIGHT", -26, 6)
  UI.PlaceScrollBar(gsf)
  if UI.WheelStep then UI.WheelStep(gsf, (SLOT + GAP) * 3) end
  local grid = CreateFrame("Frame", nil, gsf); grid:SetSize(400, 1); gsf:SetScrollChild(grid)
  local empty = FLT.NewFS(panel, nil, "OVERLAY", "GameFontDisable"); empty:SetPoint("TOPLEFT", gsf, "TOPLEFT", 10, -12)
  empty:SetPoint("RIGHT", gsf, "RIGHT", -10, 0); empty:SetJustifyH("LEFT"); empty:SetWordWrap(true)
  local slots = {}
  -- the kind headers between the slots ("By type")
  local heads = {}
  local function head(i)
    local h = heads[i]
    if h then return h end
    h = FLT.NewFS(grid, nil, "OVERLAY", "GameFontNormal"); h:SetJustifyH("LEFT")
    h.line = grid:CreateTexture(nil, "ARTWORK"); h.line:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); h.line:SetHeight(1)
    h.line:SetPoint("LEFT", h, "RIGHT", 8, 0); h.line:SetPoint("RIGHT", grid, "RIGHT", -4, 0)
    heads[i] = h
    return h
  end
  local HEAD_H = 22
  local function slot(i)
    local s = slots[i]
    if s then return s end
    s = CreateFrame("Button", nil, grid); s:SetSize(SLOT, SLOT)
    local bg = s:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.6)
    s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetPoint("TOPLEFT", 2, -2); s.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.border = {}
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
      local t = s:CreateTexture(nil, "OVERLAY"); t:SetPoint(e[1]); t:SetPoint(e[2]); if e[3] then t:SetHeight(2) else t:SetWidth(2) end
      s.border[#s.border + 1] = t
    end
    s.count = FLT.NewFS(s, nil, "OVERLAY", "NumberFontNormal"); s.count:SetPoint("BOTTOMRIGHT", -3, 3); s.count:SetJustifyH("RIGHT")
    local hl = s:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15)
    s:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) else GameTooltip:AddLine(self.name) end
      GameTooltip:AddLine(" ")
      for _, o in ipairs(B.Owners(self.id)) do
        local parts = {}
        if o.bank > 0 then parts[#parts + 1] = string.format(L["bank %d"], o.bank) end
        if o.bags > 0 then parts[#parts + 1] = string.format(L["bags %d"], o.bags) end
        GameTooltip:AddDoubleLine(FLT.Ess.ClassHex(o.class) .. o.name .. "|r", table.concat(parts, ", "), 1, 1, 1, 1, 1, 1)
      end
      local p = price(self.id)
      if p then GameTooltip:AddDoubleLine(L["Worth"], FLT.Ess.Money(p * self.n), 1, 0.82, 0, 1, 1, 1) end
      GameTooltip:Show()
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    s:SetScript("OnClick", function(self)
      if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink and GetItemInfo then
        local link = select(2, GetItemInfo(self.id))
        if link then ChatEdit_InsertLink(link) end
      end
    end)
    slots[i] = s
    return s
  end

  function panel:Refresh()
    if bBank.SetActive then bBank:SetActive(state.where == "bank"); bBags:SetActive(state.where == "bags"); bBoth:SetActive(state.where == "both") end
    for k, b in pairs(sortBtns) do if b.SetActive then b:SetActive(state.sort == k) end end
    -- the characters
    local list = B.Characters()
    local found = state.key == nil
    for _, c in ipairs(list) do if c.key == state.key then found = true end end
    if not found then state.key = list[1] and list[1].key or nil end
    local all = people.row(1); all.key = nil
    all.name:SetText(L["All characters"]); all.sub:SetText(string.format(L["%d characters"], #list))
    if all.card then all.card:SetSelected(state.key == nil) end
    for i, c in ipairs(list) do
      local r = people.row(i + 1); r.key = c.key
      r.name:SetText(FLT.Ess.ClassHex(c.d.class) .. nameOf(c.key, c.d) .. "|r" .. (c.mine and ("  |cff9a968c" .. L["(you)"] .. "|r") or ""))
      local seen = c.d.bankAt and string.format(L["bank seen %s"], FLT.Ess.Ago(c.d.bankAt)) or L["bank never opened"]
      r.sub:SetText(string.format(L["Level %d"], c.d.lv or 1) .. "  ·  " .. (c.here and "" or ((c.d.realm or "") .. "  ·  ")) .. seen)
      if r.card then r.card:SetSelected(state.key == c.key) end
    end
    people.done(#list + 1)
    -- the items
    local rows = B.List(state.key, state.where, state.text, state.sort)
    local w = gsf:GetWidth() or 400
    grid:SetWidth(math.max(100, w))
    local cols = math.max(1, math.floor((w + GAP) / (SLOT + GAP)))
    local total, kinds, worth, missing = 0, #rows, 0, 0
    -- by type: each kind starts a new line under its header; else one block
    local grouped = state.sort == "type"
    local y, col, nh, lastKind = 0, 0, 0, nil
    for i, it in ipairs(rows) do
      local s = slot(i)
      s.id, s.n, s.name = it.id, it.n, it.name
      s.icon:SetTexture(icon(it.id))
      s.count:SetText(it.n > 1 and tostring(it.n) or "")
      local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[it.q]
      for _, t in ipairs(s.border) do
        if c and it.q >= 2 then t:SetColorTexture(c.r, c.g, c.b, 0.9) else t:SetColorTexture(FLT.SkinC(0.3, 0.3, 0.3, 0.8)) end
      end
      if grouped and it.kind ~= lastKind then
        if col > 0 then y, col = y + SLOT + GAP, 0 end
        nh = nh + 1
        local h = head(nh)
        h:SetText(it.kindName); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 2, -(y + 4)); h:Show(); h.line:Show()
        y, lastKind = y + HEAD_H, it.kind
      elseif col >= cols then y, col = y + SLOT + GAP, 0 end
      s:ClearAllPoints(); s:SetPoint("TOPLEFT", col * (SLOT + GAP), -y); s:Show()
      col = col + 1
      total = total + it.n
      local p = price(it.id)
      if p then worth = worth + p * it.n else missing = missing + 1 end
    end
    for i = #rows + 1, #slots do slots[i]:Hide() end
    for i = nh + 1, #heads do heads[i]:Hide(); heads[i].line:Hide() end
    grid:SetHeight(math.max(1, y + (col > 0 and (SLOT + GAP) or 0)))
    local txt = string.format(L["%d kinds  ·  %d items"], kinds, total)
    if worth > 0 then txt = txt .. "  ·  " .. string.format(L["worth %s"], FLT.Ess.Money(worth)) end
    info:SetText(txt)
    local picked = state.key and chars()[state.key]
    if #rows == 0 then
      if state.text ~= "" then empty:SetText(L["Nothing matches the search."])
      elseif picked and state.where == "bank" and not picked.bankAt then
        empty:SetText(L["Essentials Forever has not seen this character's bank yet: open the bank once on that character."])
      else empty:SetText(L["Nothing here."]) end
    end
    empty:SetShown(#rows == 0)
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)
  panel:SetScript("OnSizeChanged", function(self) if self:IsShown() then self:Refresh() end end)
  -- item names and icons the game sends later, and new bag / bank contents: drawn again a moment later
  local due = false
  local function later()
    if due or not panel:IsShown() then return end
    due = true
    C_Timer.After(1, function() due = false; if panel:IsShown() then panel:Refresh() end end)
  end
  local ev = CreateFrame("Frame", nil, panel)
  ev:SetScript("OnEvent", later)
  panel:HookScript("OnShow", function() pcall(ev.RegisterEvent, ev, "GET_ITEM_INFO_RECEIVED") end)
  panel:HookScript("OnHide", function() ev:UnregisterAllEvents() end)
  if FLT.Chars and FLT.Chars.OnChange then FLT.Chars.OnChange(later) end
  B._panel, B._state = panel, state
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essbank", glyph = "Interface\\Icons\\INV_Misc_Bag_10_Blue", label = N"Bank", order = 11, tabWidth = 80, create = createPanel })

-- open, with a character's name (or part of it) when given
function B.Open(who)
  FLT:OpenPanel("essbank")
  if who and B._panel then
    who = who:lower()
    for _, c in ipairs(B.Characters()) do
      if nameOf(c.key, c.d):lower():find(who, 1, true) then B._state.key = c.key; B._panel:Refresh(); break end
    end
  end
end
