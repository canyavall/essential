-- Essential: the Auction tab. Browse every price seen at the auction house like the auction house itself: by item type and
-- subtype (the list on the left), rarity and required level, sorted by name, level, amount or price (2026-12-20, user: "change
-- the auction tab to be able to look by type of item, by level, rarity ... like the AH but even better, what is needed").
-- A click shows the item on the right (price, amount, 14 day lows, search in the open auction house); a double click searches it
-- there at once, Shift+click links it in chat. Also the shopping lists sent by Skill-Up / Profit / Crafting List / Favor Calculator.
local _, FLT = ..., Essential
local UI = FLT.UI
local A = FLT.Ess.Auction
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local C = FLT.Ess.COLORS

local AUI = {}
FLT.Ess.AuctionUI = AUI
local DAY = 86400
local MAX_ROWS = 500 -- rows drawn in the browse table (more: narrow the search)
local ROW_H, CAT_W, DETAIL_W = 20, 180, 280

local function itemName(id, e)
  e = e or A.Get(id)
  return (e and e.n) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
end
local ago = FLT.Ess.Ago
AUI.Ago = ago

-- rarity: the game's colours and names
local RARITY = { N"Poor", N"Common", N"Uncommon", N"Rare", N"Epic", N"Legendary" }
local RARITY_HEX = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80" }
local function rarityHex(q)
  local c = q and type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
  if c and c.hex then return c.hex end
  return "|cff" .. (RARITY_HEX[q or 1] or "ffffff")
end
local function rarityName(q) return (q and _G["ITEM_QUALITY" .. q .. "_DESC"]) or (q and RARITY[q + 1] and L[RARITY[q + 1]]) or "" end

-- the auction house's order of the item types (classID); types not listed follow by number
local CLASS_ORDER = { 2, 4, 1, 3, 8, 0, 16, 7, 9, 17, 12, 15 }
local classRank = {}
for i, c in ipairs(CLASS_ORDER) do classRank[c] = i end

-- the item search in the open auction house (Buy page)
function AUI.SearchAH(name)
  local f = AuctionHouseFrame
  if not (f and f:IsShown()) then
    if FLT.Msg then FLT.Msg(L["Open the auction house first."]) end
    return false
  end
  pcall(function()
    if f.SetDisplayMode and AuctionHouseFrameDisplayMode then f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
    f.SearchBar.SearchBox:SetText(name)
    f.SearchBar:StartSearch()
  end)
  return true
end

-- rows for a name / ID search (lowercase text), sorted by name
function AUI.Matches(text)
  local out = {}
  local id = tonumber(text or "")
  for itemID, e in A.Each() do
    if text == "" or itemID == id or itemName(itemID, e):lower():find(text, 1, true) then out[#out + 1] = itemID end
  end
  local names = {}
  for _, i in ipairs(out) do names[i] = itemName(i):lower() end
  table.sort(out, function(a, b) if names[a] ~= names[b] then return names[a] < names[b] end return a < b end)
  return out
end

-- the day lows of an item, newest first: { { day, copper }, ... }
function AUI.History(e)
  local h = {}
  for day, p in pairs(e and e.h or {}) do h[#h + 1] = { day, p } end
  table.sort(h, function(a, b) return a[1] > b[1] end)
  return h
end

-- BROWSE: the prices through the filters. f = { text (lowercase), rarity (lowest, nil = any), minLv, maxLv, cls, sub,
-- sort = "name" | "lv" | "q" | "p", desc }. Returns the sorted rows { id, e, k, name } of the picked type, the counts per
-- type and subtype of everything else that passes ({ [cls] = { n, name, subs = { [sub] = { n, name } } } }) and the total.
local tried = {} -- items asked from the game once this session (their rarity / level)
function AUI.Browse(f)
  local rows, cats, total = {}, {}, 0
  local id0 = tonumber(f.text or "")
  local levels = f.minLv or f.maxLv
  for id, e in A.Each() do
    -- asked again on later draws (the game answers with GET_ITEM_INFO_RECEIVED), a few times at most
    if (not e.r or e.r < 0 or not e.lv) and (tried[id] or 0) < 3 then tried[id] = (tried[id] or 0) + 1; A.Fill(id, e) end
    local name = itemName(id, e)
    local ok = f.text == nil or f.text == "" or id == id0 or name:lower():find(f.text, 1, true)
    if ok and f.rarity then ok = e.r ~= nil and e.r >= f.rarity end
    if ok and levels then
      local lv = e.lv
      ok = lv ~= nil and (not f.minLv or lv >= f.minLv) and (not f.maxLv or lv <= f.maxLv)
    end
    if ok then
      total = total + 1
      local k = A.Kind(id)
      local cls, sub = k and k.cls or -1, k and k.sub or -1
      local c = cats[cls]
      if not c then c = { n = 0, name = k and k.clsName or L["Other"], subs = {} }; cats[cls] = c end
      c.n = c.n + 1
      local s = c.subs[sub]
      if not s then s = { n = 0, name = k and k.subName or L["Other"] }; c.subs[sub] = s end
      s.n = s.n + 1
      if (f.cls == nil or f.cls == cls) and (f.sub == nil or f.sub == sub) then
        rows[#rows + 1] = { id = id, e = e, k = k, name = name, lname = name:lower() }
      end
    end
  end
  local key, desc = f.sort or "name", f.desc
  local function val(r)
    if key == "lv" then return r.e.lv or -1 elseif key == "q" then return r.e.q or 0 elseif key == "p" then return r.e.p or 0 end
  end
  table.sort(rows, function(a, b)
    if key ~= "name" then
      local va, vb = val(a), val(b)
      if va ~= vb then if desc then return va > vb end return va < vb end
    elseif a.lname ~= b.lname then
      if desc then return a.lname > b.lname end
      return a.lname < b.lname
    end
    if a.lname ~= b.lname then return a.lname < b.lname end
    return a.id < b.id
  end)
  return rows, cats, total
end
-- the types in the auction house's order, each with its subtypes by name: { { cls, c, subs = { { sub, s }, ... } }, ... }
function AUI.CatList(cats)
  local out = {}
  for cls, c in pairs(cats) do
    local subs = {}
    for sub, s in pairs(c.subs) do subs[#subs + 1] = { sub, s } end
    table.sort(subs, function(a, b) return tostring(a[2].name) < tostring(b[2].name) end)
    out[#out + 1] = { cls, c, subs = subs }
  end
  table.sort(out, function(a, b)
    local ra, rb = classRank[a[1]] or (100 + a[1]), classRank[b[1]] or (100 + b[1])
    return ra < rb
  end)
  return out
end

-- the item detail (right side) into pane P
local function icon(id)
  local k = A.Kind(id)
  return (k and k.icon) or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or nil
end
local function renderItem(P, id, bag)
  P.reset()
  local e = A.Get(id)
  if not e and bag then
    P.title(itemName(id), L["No auction price yet"], icon(id))
    P.stats({ { L["In your bags"], tostring(bag.n) }, { L["Price"], "-" } })
    P.heading(L["Actions"])
    P.text(L["Search it in the auction house or sync the prices."], nil, C.GREY)
    P.link(L["Search it in the auction house"], function() AUI.SearchAH(itemName(id)) end)
    P.finish(); return
  end
  if not e then P.text(L["Select an item."], nil, C.GREY); P.finish(); return end
  A.Fill(id, e)
  local name = itemName(id, e)
  local k = A.Kind(id)
  local sub = {}
  if k and k.clsName then sub[#sub + 1] = k.subName and k.subName ~= k.clsName and (k.clsName .. " - " .. k.subName) or k.clsName end
  if e.r then sub[#sub + 1] = rarityHex(e.r) .. rarityName(e.r) .. "|r" end
  if e.lv and e.lv > 1 then sub[#sub + 1] = string.format(L["Requires level %d"], e.lv) end
  if e.il and e.il > 1 and k and (k.cls == 2 or k.cls == 4) then sub[#sub + 1] = string.format(L["Item level %d"], e.il) end
  P.title(rarityHex(e.r) .. name .. "|r", table.concat(sub, "  ·  "), icon(id))
  local chips = { { L["Cheapest"], A.Money(e.p) }, { L["Available"], tostring(e.q or 0) }, { L["Seen"], ago(e.t) } }
  if bag then
    chips = { { L["Cheapest"], A.Money(e.p) }, { L["In your bags"], tostring(bag.n) }, { L["Worth"], A.Money(e.p * bag.n) } }
  end
  P.stats(chips)
  P.heading(L["Actions"])
  P.link(L["Search it in the auction house"], function() AUI.SearchAH(name) end, function(tt)
    if tt.SetItemByID then tt:SetItemByID(id) end
  end)
  local h = AUI.History(e)
  if #h > 0 then
    P.heading(L["Lowest price per day"])
    local now = math.floor(time() / DAY)
    local low
    for _, d in ipairs(h) do if not low or d[2] < low then low = d[2] end end
    for _, d in ipairs(h) do
      local label = d[1] == now and L["today"] or d[1] == now - 1 and L["yesterday"] or date("%d.%m.", d[1] * DAY)
      P.text(label .. "   " .. A.Money(d[2]) .. (d[2] == low and #h > 1 and ("  |cff1eff00" .. L["(lowest)"] .. "|r") or ""))
    end
  end
  P.finish()
end

-- BROWSE VIEW ---------------------------------------------------------------------------------------------------------
local function text(parent, tmpl, color)
  local fs = FLT.NewFS(parent, nil, "OVERLAY", tmpl or "GameFontHighlightSmall")
  fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
  if color then fs:SetTextColor(FLT.TextC(color[1], color[2], color[3])) end
  return fs
end
local function scroller(parent)
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate"))
  UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, ROW_H * 4) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(200, 1); sf:SetScrollChild(child)
  sf:SetScript("OnSizeChanged", function(_, w) child:SetWidth(math.max(100, w or 200)) end)
  return sf, child
end

local COLS = { { "name", N"Item", 0 }, { "lv", N"Level", 50 }, { "q", N"Available", 74 }, { "p", N"Price", 120 } }

local function createBrowse(panel, state, onPick)
  local bv = CreateFrame("Frame", nil, panel)
  bv:SetPoint("TOPLEFT", 0, -92); bv:SetPoint("BOTTOMRIGHT", 0, 0)
  local f = state.browse

  -- filter row: rarity, level range, reset; the count on the right
  local rarityBtn = UI.GoldButton(bv, L["Any rarity"], 140, 22); rarityBtn:SetPoint("TOPLEFT", 8, 0)
  local lvLabel = text(bv, "GameFontNormalSmall", C.GOLD); lvLabel:SetPoint("LEFT", rarityBtn, "RIGHT", 14, 0); lvLabel:SetText(L["Level"])
  local function levelBox()
    local b = FLT.SkinBlizz(CreateFrame("EditBox", nil, bv, "InputBoxTemplate"))
    b:SetSize(30, 20); b:SetAutoFocus(false); b:SetNumeric(true); b:SetMaxLetters(2); b:SetJustifyH("CENTER")
    return b
  end
  local minBox = levelBox(); minBox:SetPoint("LEFT", lvLabel, "RIGHT", 10, 0)
  local dash = text(bv); dash:SetPoint("LEFT", minBox, "RIGHT", 6, 0); dash:SetText("-")
  local maxBox = levelBox(); maxBox:SetPoint("LEFT", dash, "RIGHT", 10, 0)
  local mineBtn = UI.GoldButton(bv, L["My level"], 74, 22, nil, 11); mineBtn:SetPoint("LEFT", maxBox, "RIGHT", 8, 0)
  local resetBtn = UI.GoldButton(bv, L["Reset"], 64, 22, nil, 11); resetBtn:SetPoint("LEFT", mineBtn, "RIGHT", 6, 0)
  local count = text(bv, "GameFontHighlightSmall", C.GREY); count:SetPoint("TOPRIGHT", -12, -5); count:SetJustifyH("RIGHT")

  -- left: types and subtypes
  local catSF, catChild = scroller(bv)
  catSF:SetPoint("TOPLEFT", 8, -32); catSF:SetPoint("BOTTOMLEFT", 8, 6); catSF:SetWidth(CAT_W)
  local catRows = {}
  local function catRow(i)
    local r = catRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, catChild); r:SetHeight(ROW_H)
    r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.22)); r.sel:Hide()
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.10))
    r.label = text(r, "GameFontHighlight"); r.label:SetPoint("LEFT", 6, 0); r.label:SetPoint("RIGHT", -34, 0)
    r.n = text(r, "GameFontDisableSmall"); r.n:SetPoint("RIGHT", -4, 0); r.n:SetJustifyH("RIGHT")
    r:SetScript("OnClick", function(self)
      if self.cls == nil then f.cls, f.sub = nil, nil
      elseif self.sub == nil then
        if f.cls == self.cls and f.sub == nil then f.cls = nil else f.cls = self.cls end -- (a second click closes the type)
        f.sub = nil
      else f.cls, f.sub = self.cls, self.sub end
      state.selected = nil
      panel:Refresh()
    end)
    catRows[i] = r
    return r
  end

  -- middle: the table
  local DETAIL_X = -(DETAIL_W + 14)
  local head = CreateFrame("Frame", nil, bv); head:SetHeight(22)
  head:SetPoint("TOPLEFT", CAT_W + 36, -32); head:SetPoint("TOPRIGHT", DETAIL_X - 26, -32)
  local hbg = head:CreateTexture(nil, "BACKGROUND"); hbg:SetAllPoints(); hbg:SetColorTexture(FLT.SkinC(0.10, 0.09, 0.08, 0.95))
  local heads = {}
  local x = 0
  for c = #COLS, 1, -1 do
    local col = COLS[c]
    local b = CreateFrame("Button", nil, head)
    if col[3] > 0 then b:SetPoint("TOPRIGHT", x, 0); b:SetSize(col[3], 22); x = x - col[3]
    else b:SetPoint("TOPLEFT", 0, 0); b:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", x, 0) end
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.12))
    b.label = text(b, "GameFontNormalSmall", C.GOLD)
    if col[3] > 0 then b.label:SetPoint("RIGHT", -8, 0); b.label:SetJustifyH("RIGHT") else b.label:SetPoint("LEFT", 30, 0) end
    b.key, b.title = col[1], L[col[2]]
    b:SetScript("OnClick", function(self)
      if f.sort == self.key then f.desc = not f.desc else f.sort, f.desc = self.key, self.key ~= "name" and self.key ~= "lv" end
      panel:Refresh()
    end)
    heads[#heads + 1] = b
  end
  local listSF, listChild = scroller(bv)
  listSF:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2); listSF:SetPoint("BOTTOMRIGHT", bv, "BOTTOMRIGHT", DETAIL_X - 26, 6)
  local empty = text(bv, "GameFontDisable"); empty:SetPoint("TOPLEFT", listSF, "TOPLEFT", 10, -12); empty:SetPoint("RIGHT", listSF, "RIGHT", -10, 0)
  empty:SetWordWrap(true)
  local rows = {}
  local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, listChild); r:SetHeight(ROW_H)
    r:RegisterForClicks("LeftButtonUp")
    r.stripe = r:CreateTexture(nil, "BACKGROUND"); r.stripe:SetAllPoints()
    r.sel = r:CreateTexture(nil, "BORDER"); r.sel:SetAllPoints(); r.sel:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.25)); r.sel:Hide()
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.10))
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(ROW_H - 4, ROW_H - 4); r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.cells = {}
    local cx = 0
    for c = #COLS, 2, -1 do
      local fs = text(r, "GameFontHighlightSmall"); fs:SetPoint("RIGHT", cx - 8, 0); fs:SetWidth(COLS[c][3] - 10); fs:SetJustifyH("RIGHT")
      r.cells[COLS[c][1]] = fs; cx = cx - COLS[c][3]
    end
    r.cells.name = text(r, "GameFontHighlight"); r.cells.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0); r.cells.name:SetPoint("RIGHT", cx - 6, 0)
    r:SetScript("OnClick", function(self)
      if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
        local gii = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local link = gii and select(2, gii(self.id))
        if link and ChatEdit_InsertLink(link) then return end
      end
      state.selected = self.id; onPick(self.id)
    end)
    r:SetScript("OnDoubleClick", function(self) AUI.SearchAH(self.name) end)
    r:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) else GameTooltip:AddLine(self.name) end
      GameTooltip:AddLine(L["Click: details  ·  Double-click: search in the auction house"], 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
  end

  -- right: the picked item
  local host = CreateFrame("Frame", nil, bv)
  host:SetPoint("TOPRIGHT", -4, -32); host:SetPoint("BOTTOMRIGHT", -4, 0); host:SetWidth(DETAIL_W)
  local sep = bv:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); sep:SetWidth(1)
  sep:SetPoint("TOPRIGHT", host, "TOPLEFT", -6, 0); sep:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", -6, 6)
  bv.detail = FLT.Ess.NewPane(host, { noList = true, top = 0 })

  -- filters ---------------------------------------------------------------------------------------------------------
  local function paintFilters()
    rarityBtn:SetLabel(f.rarity and (rarityHex(f.rarity) .. rarityName(f.rarity) .. "|r+") or L["Any rarity"])
    minBox:SetText(f.minLv and tostring(f.minLv) or ""); maxBox:SetText(f.maxLv and tostring(f.maxLv) or "")
    for _, b in ipairs(heads) do
      b.label:SetText(b.title .. (f.sort == b.key and (f.desc and " v" or " ^") or ""))
    end
  end
  rarityBtn:SetScript("OnClick", function(self)
    local opts = { { key = -1, label = L["Any rarity"] } }
    for q = 0, 5 do opts[#opts + 1] = { key = q, label = rarityHex(q) .. rarityName(q) .. "|r" .. (q > 0 and (" " .. L["or better"]) or "") } end
    UI.OpenDropDown(self, opts, f.rarity or -1, function(k) f.rarity = k >= 0 and k or nil; state.selected = nil; panel:Refresh() end, 190)
  end)
  local function readBoxes()
    local lo, hi = tonumber(minBox:GetText() or ""), tonumber(maxBox:GetText() or "")
    if lo and hi and lo > hi then lo, hi = hi, lo end
    if lo == f.minLv and hi == f.maxLv then return end
    f.minLv, f.maxLv = lo, hi
    panel:Refresh()
  end
  for _, b in ipairs({ minBox, maxBox }) do
    b:SetScript("OnEnterPressed", function(self) self:ClearFocus(); readBoxes() end)
    b:SetScript("OnEditFocusLost", readBoxes)
    b:SetScript("OnEscapePressed", function(self) self:ClearFocus(); paintFilters() end)
  end
  mineBtn:SetScript("OnClick", function()
    local W = FLT.Who
    local lv = (W and W.UnitLevel and W.UnitLevel("player")) or (UnitLevel and UnitLevel("player")) or 60
    f.minLv, f.maxLv = nil, lv
    panel:Refresh()
  end)
  mineBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine(L["Items you can use now: required level up to yours."], 1, 1, 1, true); GameTooltip:Show()
  end)
  mineBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  resetBtn:SetScript("OnClick", function()
    f.rarity, f.minLv, f.maxLv, f.cls, f.sub = nil, nil, nil, nil, nil
    state.selected = nil
    panel:Refresh()
  end)

  -- drawing ---------------------------------------------------------------------------------------------------------
  function bv.Paint()
    paintFilters()
    f.text = state.text
    local list, cats, total = AUI.Browse(f)
    -- the types
    local n = 1
    local all = catRow(1); all.cls, all.sub = nil, nil
    all.label:SetText(L["All items"]); all.n:SetText(tostring(total)); all.sel:SetShown(f.cls == nil)
    all:ClearAllPoints(); all:SetPoint("TOPLEFT", 0, 0); all:SetPoint("RIGHT", catChild, "RIGHT", 0, 0); all:Show()
    for _, c in ipairs(AUI.CatList(cats)) do
      n = n + 1
      local r = catRow(n); r.cls, r.sub = c[1], nil
      local open = f.cls == c[1]
      r.label:SetText((open and "- " or "+ ") .. (c[2].name or "?")); r.label:SetFontObject("GameFontHighlight")
      r.label:ClearAllPoints(); r.label:SetPoint("LEFT", 6, 0); r.label:SetPoint("RIGHT", -34, 0)
      r.n:SetText(tostring(c[2].n)); r.sel:SetShown(open and f.sub == nil)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H); r:SetPoint("RIGHT", catChild, "RIGHT", 0, 0); r:Show()
      if open and #c.subs > 1 then
        for _, s in ipairs(c.subs) do
          n = n + 1
          local sr = catRow(n); sr.cls, sr.sub = c[1], s[1]
          sr.label:SetText(s[2].name or "?"); sr.label:SetFontObject("GameFontHighlightSmall")
          sr.label:ClearAllPoints(); sr.label:SetPoint("LEFT", 22, 0); sr.label:SetPoint("RIGHT", -34, 0)
          sr.n:SetText(tostring(s[2].n)); sr.sel:SetShown(f.sub == s[1])
          sr:ClearAllPoints(); sr:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H); sr:SetPoint("RIGHT", catChild, "RIGHT", 0, 0); sr:Show()
        end
      end
    end
    for i = n + 1, #catRows do catRows[i]:Hide() end
    catChild:SetHeight(n * ROW_H)
    -- the table
    local shown = math.min(#list, MAX_ROWS)
    for i = 1, shown do
      local it, r = list[i], row(i)
      r.id, r.name = it.id, it.name
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H); r:SetPoint("RIGHT", listChild, "RIGHT", 0, 0); r:Show()
      r.stripe:SetColorTexture(1, 1, 1, i % 2 == 1 and 0.03 or 0)
      r.sel:SetShown(state.selected == it.id)
      r.icon:SetTexture(icon(it.id))
      r.cells.name:SetText(rarityHex(it.e.r) .. it.name .. "|r")
      r.cells.lv:SetText(it.e.lv and it.e.lv > 1 and tostring(it.e.lv) or "")
      r.cells.q:SetText(tostring(it.e.q or 0))
      r.cells.p:SetText(A.Money(it.e.p))
    end
    for i = shown + 1, #rows do rows[i]:Hide() end
    listChild:SetHeight(math.max(1, shown * ROW_H))
    if #list > MAX_ROWS then
      count:SetText(string.format(L["%d of %d shown - search or filter to narrow it"], MAX_ROWS, #list))
    else count:SetText(string.format(L["%d items"], #list)) end
    local anyPrices = next(A.Prices()) ~= nil
    empty:SetText(anyPrices and L["Nothing matches these filters."] or L["No prices yet. Open the auction house and run a full scan, or search on its Browse page."])
    empty:SetShown(#list == 0)
    -- the detail: the picked item, else the first row
    if not (state.selected and A.Get(state.selected)) then state.selected = list[1] and list[1].id or nil end
    if state.selected then
      for i = 1, shown do rows[i].sel:SetShown(rows[i].id == state.selected) end
      renderItem(bv.detail, state.selected)
    else bv.detail.reset(); bv.detail.finish() end
  end
  function bv.Select(id)
    for _, r in ipairs(rows) do if r:IsShown() then r.sel:SetShown(r.id == id) end end
    renderItem(bv.detail, id)
  end
  return bv
end

local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local state = { mode = "prices", text = "", selected = nil, browse = { sort = "name" } }

  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Item name or ID..."],
    onSearch = function(t) state.text = t; if panel.Refresh then panel:Refresh() end end })
  head:Set("Interface\\Icons\\INV_Misc_Coin_02", L["Auction"],
    L["Every price seen at the auction house: browse by type, rarity and level, with a 14 day history. Also your shopping lists."])

  local bPrices = UI.GoldButton(panel, L["Browse"], 110, 22); bPrices:SetPoint("TOPLEFT", 8, -62)
  local bLists = UI.GoldButton(panel, L["Shopping lists"], 130, 22); bLists:SetPoint("LEFT", bPrices, "RIGHT", 6, 0)
  -- (2026-12-22, user: "In auction, remove my bags": the bag value view is gone)
  -- (2026-12-31, user: "remove the sync button from the auction page": the scan is started at the auction house)
  local info = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("LEFT", bLists, "RIGHT", 10, 0)
  info:SetTextColor(FLT.TextC(C.GREY[1], C.GREY[2], C.GREY[3]))

  local P, BV
  local function renderList(name)
    P.reset()
    local list = A.DB().lists[name]
    if not list then P.text(L["Select a list on the left."], nil, C.GREY); P.finish(); return end
    local total, missing, rows = 0, 0, {}
    for _, t in ipairs(list) do
      local item, qty = t[1], t[2] or 0
      local id = A.IdOf(item)
      local p = id and A.Price(id)
      if p then total = total + p * math.max(1, qty) else missing = missing + 1 end
      rows[#rows + 1] = { item, qty, p }
    end
    P.title(name, L["Shopping list"], "Interface\\Icons\\INV_Misc_Note_02")
    P.stats({ { L["Items"], tostring(#list) }, { L["Total"], A.Money(total) }, { L["Without a price"], tostring(missing) } })
    P.heading(L["Items"])
    for _, r in ipairs(rows) do
      local item, qty, p = r[1], r[2], r[3]
      P.link((qty > 0 and (qty .. " x ") or "") .. item .. (p and ("  |cff9a968c" .. A.Money(p) .. "|r") or ""),
        nil, nil, L["Search"], function() AUI.SearchAH(item) end)
    end
    P.heading(L["Actions"])
    P.link(L["Buy it at the auction house"], function()
      A.Settings().shopList = name
      if FLT.Ess.ShopPanel then FLT.Ess.ShopPanel.Open() end
      if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) and FLT.Msg then
        FLT.Msg(L["Open the auction house: the list shows beside it."])
      end
    end)
    P.link(L["Delete this list"], function()
      A.DB().lists[name] = nil; state.selected = nil; panel:Refresh()
    end)
    P.finish()
  end

  P = FLT.Ess.NewPane(panel, { top = -92, onRow = function(r)
    state.selected = r.key; P.markSelected(r.key)
    if state.mode == "lists" then renderList(r.key) else renderItem(P, r.key) end
  end })
  BV = createBrowse(panel, state, function(id) BV.Select(id) end)

  local function setMode(m) state.mode, state.selected = m, nil; panel:Refresh() end
  bPrices:SetScript("OnClick", function() setMode("prices") end)
  bLists:SetScript("OnClick", function() setMode("lists") end)

  function panel:Refresh()
    if bPrices.SetActive then
      bPrices:SetActive(state.mode == "prices"); bLists:SetActive(state.mode == "lists")
    end
    local browse = state.mode == "prices"
    BV:SetShown(browse); P.SetShown(not browse)
    local last = A.LastScan()
    local nPrices = 0
    for _ in pairs(A.Prices()) do nPrices = nPrices + 1 end
    info:SetText(string.format(L["%d prices  ·  last full scan: %s"], nPrices, ago(last)))
    if browse then BV.Paint(); return end
    local n = 0
    do
      local names = {}
      for name in pairs(A.DB().lists) do
        if state.text == "" or name:lower():find(state.text, 1, true) then names[#names + 1] = name end
      end
      table.sort(names)
      for _, name in ipairs(names) do
        n = n + 1
        local r = P.row(n); r.key = name
        r.name:SetText(name)
        r.sub:SetText(string.format(L["%d items"], #A.DB().lists[name]))
      end
      P.endRows(n, L["No shopping lists. Skill-Up, Profit, the Crafting List and the Favor Calculator send them here."])
      if state.selected then renderList(state.selected) elseif n > 0 then state.selected = P.rows[1].key; renderList(state.selected)
      else P.reset(); P.finish() end
    end
    P.markSelected(state.selected)
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)
  A.OnUpdate(function() if panel:IsShown() then panel:Refresh() end end)
  -- items the game sends later (their rarity / level): drawn again once, a moment after the last one, while the tab is open
  local later = CreateFrame("Frame", panel)
  local due = false
  later:SetScript("OnEvent", function()
    if due or not panel:IsShown() or state.mode ~= "prices" then return end
    due = true
    C_Timer.After(1, function() due = false; if panel:IsShown() then panel:Refresh() end end)
  end)
  panel:HookScript("OnShow", function() pcall(later.RegisterEvent, later, "GET_ITEM_INFO_RECEIVED") end)
  panel:HookScript("OnHide", function() later:UnregisterAllEvents() end)

  AUI._panel, AUI._state = panel, state
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essauction", glyph = "Interface\\Icons\\INV_Misc_Coin_02", label = N"Auction", order = 10, tabWidth = 100, create = createPanel })

function AUI.Open(mode)
  FLT:OpenPanel("essauction")
  if AUI._panel and mode then AUI._state.mode, AUI._state.selected = mode, nil; AUI._panel:Refresh() end
end
