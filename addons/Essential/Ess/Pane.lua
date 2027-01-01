-- Essential: the list-left / detail-right layout shared by the Auction and Revenge tabs (same look as Quests).
local _, FLT = ...
local UI = FLT.UI

local GOLD, GREY, WHITE = { 1, 0.82, 0.2 }, { 0.72, 0.70, 0.66 }, { 0.92, 0.90, 0.86 }
FLT.Ess.COLORS = { GOLD = GOLD, GREY = GREY, WHITE = WHITE }

-- money and "x ago" for every module (the Auction module may be turned off: Gathering and Mobs still show their values)
function FLT.Ess.Money(c)
  c = math.floor((c or 0) + 0.5)
  if FLT.QoL and FLT.QoL.Money then return FLT.QoL.Money(c) end
  return (GetMoneyString and GetMoneyString(c)) or tostring(c)
end
-- for a small column: the two largest coins only; one = only the largest
local COIN_G, COIN_S, COIN_C = "|TInterface\\MoneyFrame\\UI-GoldIcon:10:10:1:0|t", "|TInterface\\MoneyFrame\\UI-SilverIcon:10:10:1:0|t",
  "|TInterface\\MoneyFrame\\UI-CopperIcon:10:10:1:0|t"
function FLT.Ess.ShortMoney(c, one)
  c = math.floor(tonumber(c) or 0)
  local g, si, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  if g > 0 then return g .. COIN_G .. (si > 0 and not one and (" " .. si .. COIN_S) or "") end
  if si > 0 then return si .. COIN_S .. (cu > 0 and not one and (" " .. cu .. COIN_C) or "") end
  return cu .. COIN_C
end
-- an item's auction house price for every tab: from where the player wants it (Quality of Life > Auction prices from, SkillUp.lua),
-- which is Essential's own scans without Auctionator and TSM
function FLT.Ess.Price(id)
  local SU, A = FLT.SkillUp, FLT.Ess.Auction
  if SU and SU.AHPrice then return SU.AHPrice(id) end
  return A and A.Price(id) or nil
end

-- WHAT LOOT IS WORTH (Farming and Mobs, each also without the other and without Auction)
-- an item: { q = rarity, sell = vendor price, class, sub, bind }; kept once the game has loaded it
local AH_CUT = 0.05 -- the auction house keeps this
local itemInfo = {}
function FLT.Ess.Item(id)
  local i = itemInfo[id]
  if i then return i end
  local get = C_Item and C_Item.GetItemInfo or GetItemInfo
  local ok, name, _, q, _, _, _, _, _, _, _, sell, class, sub, bind = pcall(get or function() end, id)
  if ok and name then
    i = { q = q or 1, sell = tonumber(sell) or 0, class = class, sub = sub, bind = bind }
    itemInfo[id] = i
    return i
  end
  -- not loaded yet (asking loads it): the class is known at once, the rarity maybe from an auction house scan
  local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local class2, sub2
  if instant then local ok2, _, _, _, _, _, c, s = pcall(instant, id); if ok2 then class2, sub2 = c, s end end
  local e = FLT.Ess.Auction and FLT.Ess.Auction.Get(id)
  return { q = e and e.r or 1, sell = 0, class = class2, sub = sub2 }
end
function FLT.Ess.ResetItems() itemInfo = {} end -- (tests)
-- what one of it brings: copper (nil = nobody knows), true when it is sure (a vendor pays it), false when the auction house has to
function FLT.Ess.Worth(id)
  local i = FLT.Ess.Item(id)
  -- grey items go to the vendor; soulbound ones (bind on pickup, quest) can't be sold to players
  local p = i.q ~= 0 and i.bind ~= 1 and i.bind ~= 4 and FLT.Ess.Price(id)
  p = p and p * (1 - AH_CUT)
  if p and p > i.sell then return p, false end
  if i.sell > 0 then return i.sell, true end
  return nil
end
-- a quest item counts nowhere
function FLT.Ess.IsQuestItem(id) local i = FLT.Ess.Item(id); return i.class == 12 or i.bind == 4 end
-- { [itemID] = quantity } and coin from n corpses: copper in all, copper each
function FLT.Ess.LootValue(items, coin, n)
  local v = coin or 0
  for id, q in pairs(items or {}) do
    if not FLT.Ess.IsQuestItem(id) then v = v + (FLT.Ess.Worth(id) or 0) * q end
  end
  return v, v / math.max(1, n or 1)
end

function FLT.Ess.Ago(t)
  local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
  if not t then return L["never"] end
  local s = time() - t
  if s < 3600 then return string.format(L["%d min ago"], math.max(1, math.floor(s / 60))) end
  if s < 86400 then return string.format(L["%d h ago"], math.floor(s / 3600)) end
  return string.format(L["%d days ago"], math.floor(s / 86400))
end

-- A LIST THAT FOLDS (2026-12-23, first in the Quests tab; user: "same than in quests, collapsible, and follow the same UI/UX"):
-- boxes 44 high, 5 apart, under headings that open and shut; only the rows in view are frames, so a list has no limit.
-- opts: sf, child, empty (scroll frame, its child, the "nothing" text), w, onClick(row), clear(row) before a row is drawn for
-- another item, mark() paints the selection, done = the colour of a heading's done / total. Use: clear, add / addHead ..., show.
local ROW_H, BOX_H, HEAD_H = 49, 44, 30
FLT.Ess.FOLD_ROW = ROW_H
function FLT.Ess.FoldList(opts)
  local F = {}
  local rows, heads = {}, {}
  local lsf, lchild, LIST_W = opts.sf, opts.child, opts.w or 300
  -- a small rounded label: a tinted plate, the text in its colour (as the status label of Dungeons & Raids' quest boxes)
  local function pill(parent)
    local f = CreateFrame("Frame", nil, parent); f:SetHeight(16)
    f.bg = UI.RoundRect and UI.RoundRect(f, f, "ARTWORK", 0, 5, 0, 0.2, 0.2, 0.2, 0.9)
    f.text = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.text:SetPoint("CENTER", 0, 0)
    function f:Set(text, c, plate)
      self.text:SetText(text or ""); self:SetShown(text ~= nil and text ~= "")
      if not text or text == "" then return end
      self.text:SetTextColor(FLT.TextC(c[1], c[2], c[3]))
      local k = plate or 0.26
      if self.bg and self.bg.SetColor then self.bg:SetColor(c[1] * k, c[2] * k, c[3] * k, 0.95) end
      self:SetWidth(math.ceil((self.text:GetStringWidth() or 40) + 12))
    end
    f:Hide()
    return f
  end
  local BOX_EDGE, BOX_FILL = { 0.30, 0.27, 0.22, 0.85 }, { 0.068, 0.070, 0.080, 0.95 }
  local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, lchild); r:SetSize(LIST_W - 4, BOX_H)
    r.card = UI.CardRow and UI.CardRow(r, BOX_FILL, BOX_EDGE)
    r.bar = r:CreateTexture(nil, "OVERLAY", nil, 2); r.bar:SetPoint("TOPLEFT", 0, -1); r.bar:SetPoint("BOTTOMLEFT", 0, 1); r.bar:SetWidth(4)
    r.bar:Hide()
    -- a chain's steps hang on a line under its heading
    r.line = r:CreateTexture(nil, "ARTWORK"); r.line:SetColorTexture(FLT.SkinC(0.79, 0.64, 0.15, 0.55)); r.line:SetWidth(2)
    r.tick = r:CreateTexture(nil, "ARTWORK"); r.tick:SetColorTexture(FLT.SkinC(0.79, 0.64, 0.15, 0.55)); r.tick:SetSize(10, 2)
    r.tick:SetPoint("RIGHT", r, "LEFT", -1, 0)
    function r:SetStep(on, last)
      self.line:SetShown(on or false); self.tick:SetShown(on or false)
      if not on then return end
      self.line:ClearAllPoints(); self.line:SetPoint("TOPLEFT", -12, ROW_H - BOX_H)
      if last then self.line:SetPoint("BOTTOM", self.tick, "BOTTOM") else self.line:SetPoint("BOTTOMLEFT", -12, 0) end
    end
    r:SetStep(false)
    -- line 1: the name, its type (Dungeon, Raid, Class ...) or chain step right; line 2: level and zone, the status right
    r.tag = pill(r); r.tag:SetPoint("TOPRIGHT", -8, -5)
    r.state = pill(r); r.state:SetPoint("BOTTOMRIGHT", -8, 5)
    r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontNormal")
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.sub = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall")
    r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
    -- x: the text's left edge (indented under a chain or zone heading)
    function r:Indent(x)
      x = x or 14
      self.name:ClearAllPoints(); self.name:SetPoint("TOPLEFT", x, -6)
      self.name:SetPoint("RIGHT", self.tag:IsShown() and self.tag or self, self.tag:IsShown() and "LEFT" or "RIGHT", -8, 0)
      self.sub:ClearAllPoints(); self.sub:SetPoint("TOPLEFT", x, -25)
      self.sub:SetPoint("RIGHT", self.state:IsShown() and self.state or self, self.state:IsShown() and "LEFT" or "RIGHT", -8, 0)
    end
    r:Indent()
    r:SetScript("OnClick", function(self) opts.onClick(self) end)
    rows[i] = r
    return r
  end
  -- a heading: lower than a quest's box, warm, the full width; an arrow, the name, how much is done; the box itself fills with green from the left
  -- (user 2026-12-24: the line on its lower edge "looks like an overlay ... maybe the whole background could be already this green")
  local HEAD_FILL, HEAD_EDGE = { 0.150, 0.115, 0.055, 0.97 }, { 0.50, 0.38, 0.19, 0.90 }
  local function headRow(i)
    local r = heads[i]
    if r then return r end
    r = CreateFrame("Button", nil, lchild); r:SetSize(LIST_W - 4, HEAD_H)
    r.card = UI.CardRow and UI.CardRow(r, HEAD_FILL, HEAD_EDGE)
    r.arrow = r:CreateTexture(nil, "OVERLAY"); r.arrow:SetSize(14, 14); r.arrow:SetPoint("LEFT", 8, 0)
    FLT.SetTex(r.arrow, UI.ASSET_ROOT .. "chevron")
    r.num = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.num:SetPoint("RIGHT", -10, 0)
    r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontNormal"); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.name:SetPoint("LEFT", 28, 0); r.name:SetPoint("RIGHT", r.num, "LEFT", -8, 0)
    r.prog = r:CreateTexture(nil, "BORDER"); r.prog:SetPoint("TOPLEFT", 1, -1); r.prog:SetPoint("BOTTOMLEFT", 1, 1)
    -- done, total: nil = a plain heading (nothing to count or fold); text: shown instead of done / total
    function r:Set(name, open, done, all, text)
      self._name = name; self.name:SetText(name); self.name:SetTextColor(FLT.TextC(GOLD[1], GOLD[2], GOLD[3]))
      self.arrow:SetShown((done or text) ~= nil)
      if open then self.arrow:SetTexCoord(0, 0.5, 0, 1) else self.arrow:SetTexCoord(0.5, 1, 0, 1) end
      local c = opts.done or WHITE
      self.num:SetText(text or done and (done .. "/" .. all) or "")
      if done and done >= all then self.num:SetTextColor(FLT.TextC(c[1], c[2], c[3])) else self.num:SetTextColor(FLT.TextC(WHITE[1], WHITE[2], WHITE[3])) end
      self.prog:SetShown((done or 0) > 0)
      if (done or 0) > 0 then
        self.prog:SetColorTexture(FLT.SkinC(c[1] * 0.30, c[2] * 0.30, c[3] * 0.30, 0.90)) -- (dark: the name and number stay readable on it)
        self.prog:SetWidth(math.max(2, (LIST_W - 6) * math.min(1, done / all)))
      end
    end
    r:SetScript("OnClick", function(self) if self.toggle then self.toggle() end end)
    heads[i] = r
    return r
  end
  -- what the list holds, top to bottom: { y, h, x, draw(r), head, has (a folded heading's quests) }
  local items, total, drawnA, drawnB = {}, 0, nil, nil
  function F.clear() items, total = {}, 0; F.items = items end
  function F.add(h, draw, x, head, has)
    items[#items + 1] = { y = total, h = h, x = x or 0, draw = draw, head = head, has = has }
    total = total + h
  end
  function F.addHead(name, open, done, all, toggle, has, text)
    F.add(HEAD_H + 5, function(r) r.toggle = toggle; r:Set(name, open, done, all, text) end, 0, true, not open and has or nil)
  end
  -- the frames for the items in view (again when others come into view)
  function F.draw(force)
    local top, view = lsf:GetVerticalScroll() or 0, math.max(200, lsf:GetHeight() or 0)
    local a, b
    for i, it in ipairs(items) do
      if it.y + it.h > top - ROW_H and it.y < top + view + ROW_H then a = a or i; b = i
      elseif a then break end
    end
    if not force and a == drawnA and b == drawnB then return end
    drawnA, drawnB = a, b
    local nr, nh = 0, 0
    for i = a or 1, b or 0 do
      local it, r = items[i], nil
      if it.head then nh = nh + 1; r = headRow(nh) else
        nr = nr + 1; r = row(nr)
        opts.clear(r)
        r:SetWidth(LIST_W - 4 - it.x); r:SetStep(false)
      end
      r.has = it.has
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", it.x, -it.y)
      it.draw(r)
      r:Show()
    end
    for i = nr + 1, #rows do rows[i]:Hide(); opts.clear(rows[i]) end
    for i = nh + 1, #heads do heads[i]:Hide(); heads[i].toggle, heads[i].has = nil, nil end
    opts.mark()
  end
  -- the list after its items changed; it stays where it was scrolled to as far as it is still that long
  function F.show()
    lchild:SetHeight(math.max(1, total))
    local most = math.max(0, total - (lsf:GetHeight() or 0))
    if (lsf:GetVerticalScroll() or 0) > most then lsf:SetVerticalScroll(most) end
    opts.empty:SetShown(#items == 0)
    F.draw(true)
  end
  lsf:HookScript("OnVerticalScroll", function() F.draw() end)
  lsf:HookScript("OnSizeChanged", function() F.draw() end)
  F.rows, F.heads, F.items = rows, heads, items
  -- (tests) the list as text: "+name" (folded) / "-name" for a heading, field (the row's key) for a row; fold a heading by its name
  function F.asText(field)
    local out = {}
    for _, it in ipairs(items) do
      local r = it.head and headRow(1) or row(1)
      it.draw(r); out[#out + 1] = it.head and ((it.has and "+" or "-") .. r._name) or tostring(r[field])
    end
    F.draw(true)
    return table.concat(out, " ")
  end
  function F.toggle(name)
    for _, it in ipairs(items) do
      local r = it.head and headRow(1)
      if r then it.draw(r); if r._name == name then return r.toggle() end end
    end
    F.draw(true)
  end
  return F
end
-- over a grouped list: how many groups, and all of them open or shut at once
function FLT.Ess.FoldBar(panel, w)
  local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
  local bar = CreateFrame("Frame", nil, panel); bar:SetSize(w - 4, 22)
  bar.text = FLT.NewFS(bar, nil, "OVERLAY", "GameFontNormalSmall"); bar.text:SetPoint("LEFT", 4, 0)
  bar.text:SetTextColor(FLT.TextC(GREY[1], GREY[2], GREY[3]))
  bar.all = UI.GoldButton(bar, L["Expand all"], 100, 20); bar.all:SetPoint("RIGHT", 0, 0)
  return bar
end

-- opts: top (y of list and detail), listW, rowH, onRow(row) when a row is clicked; fold = the list folds (P.fold: FoldList, P.bar: FoldBar,
-- P.showBar(on)); noList = the detail alone, filling the panel
-- (the Auction tab's item detail next to its browse table)
function FLT.Ess.NewPane(panel, opts)
  local P = {}
  local TOP, LIST_W, ROW_H = opts.top or -92, opts.listW or 300, opts.rowH or (opts.fold and ROW_H or 38)
  if opts.noList then
    local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
    dsf:SetPoint("TOPLEFT", 4, TOP); dsf:SetPoint("BOTTOMRIGHT", -22, 6)
    function P.SetShown(on) dsf:SetShown(on) end
    return FLT.Ess.NewDetail(P, dsf)
  end

  local lsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  lsf:SetPoint("TOPLEFT", 8, TOP); lsf:SetPoint("BOTTOMLEFT", 8, 6); lsf:SetWidth(LIST_W)
  UI.PlaceScrollBar(lsf)
  if UI.WheelStep then UI.WheelStep(lsf, ROW_H * 3) end
  local lchild = CreateFrame("Frame", nil, lsf); lchild:SetSize(LIST_W, 1); lsf:SetScrollChild(lchild)
  P.empty = FLT.NewFS(panel, nil, "OVERLAY", "GameFontDisable")
  P.empty:SetPoint("TOPLEFT", 20, TOP - 20); P.empty:SetWidth(LIST_W - 20); P.empty:SetJustifyH("LEFT")
  local vl = panel:CreateTexture(nil, "ARTWORK"); vl:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); vl:SetWidth(1)
  vl:SetPoint("TOPLEFT", LIST_W + 26, TOP); vl:SetPoint("BOTTOMLEFT", LIST_W + 26, 6)

  if opts.fold then
    P.fold = FLT.Ess.FoldList({ sf = lsf, child = lchild, empty = P.empty, w = LIST_W, onClick = opts.onRow,
      clear = function(r) r.key = nil end, mark = function() P.markSelected(P.selected) end })
    P.bar = FLT.Ess.FoldBar(panel, LIST_W); P.bar:SetPoint("TOPLEFT", 8, TOP)
    function P.showBar(on) P.bar:SetShown(on); lsf:SetPoint("TOPLEFT", 8, on and TOP - 27 or TOP) end
  end

  -- left rows ------------------------------------------------------------------------------------------------------
  local rows = {}
  P.rows = rows
  function P.row(i)
    local r = rows[i]
    if not r then
      r = CreateFrame("Button", nil, lchild); r:SetSize(LIST_W - 4, ROW_H - 2)
      r.card = UI.CardRow and UI.CardRow(r)
      r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontNormal")
      r.name:SetPoint("TOPLEFT", 10, -4); r.name:SetPoint("RIGHT", -8, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
      r.sub = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall")
      r.sub:SetPoint("TOPLEFT", 10, -20); r.sub:SetPoint("RIGHT", -8, 0); r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
      r:SetScript("OnClick", function(self) if opts.onRow then opts.onRow(self) end end)
      rows[i] = r
    end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r:Show()
    return r
  end
  -- hide rows after n, size the list, show the empty text when n == 0
  function P.endRows(n, emptyText)
    for i = n + 1, #rows do rows[i]:Hide(); rows[i].key = nil end
    lchild:SetHeight(math.max(1, n * ROW_H))
    P.empty:SetText(emptyText or "")
    P.empty:SetShown(n == 0)
  end
  function P.markSelected(key)
    if P.fold then
      P.selected = key
      for _, r in ipairs(P.fold.rows) do if r.card and r.card.SetSelected then r.card:SetSelected(r.key ~= nil and r.key == key) end end
      for _, h in ipairs(P.fold.heads) do -- a folded heading stands for the picked row under it
        local on = false
        for _, id in ipairs(h.has or {}) do if id == key then on = true; break end end
        if h.card and h.card.SetSelected then h.card:SetSelected(on) end
      end
      return
    end
    for _, r in ipairs(rows) do
      if r.card and r.card.SetSelected then r.card:SetSelected(r.key ~= nil and r.key == key) end
    end
  end

  local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  dsf:SetPoint("TOPLEFT", LIST_W + 36, TOP); dsf:SetPoint("BOTTOMRIGHT", -24, 6)
  -- show / hide the whole pane (the Auction tab's browse view uses the same page)
  function P.SetShown(on) for _, f in ipairs({ lsf, dsf, vl }) do f:SetShown(on) end; if not on then P.empty:Hide() end end
  return FLT.Ess.NewDetail(P, dsf)
end

-- the right detail of a pane, in the scroll frame dsf: P gets reset, title, stats, heading, text, link, slot, finish (the Quests tab
-- has only this part). opts (its looser rows): headGap = above a section's title, linkH = from one row to the next, btnW = a row's button
function FLT.Ess.NewDetail(P, dsf, opts)
  opts = opts or {}
  local HEAD_GAP, LINK_H, BTN_W = opts.headGap or 2, opts.linkH or 22, opts.btnW or 70
  UI.PlaceScrollBar(dsf)
  local dchild = CreateFrame("Frame", nil, dsf); dchild:SetSize(600, 1); dsf:SetScrollChild(dchild)
  dsf:SetScript("OnSizeChanged", function(_, w) dchild:SetWidth(math.max(300, w or 600)) end)

  -- right detail (pooled) ------------------------------------------------------------------------------------------
  -- Layout like the other tabs: a title (icon, name, a grey line), a row of number chips (P.stats), then sections - a gold
  -- title with the ornate divider (UI.SectionTitle) over a dark rounded box (UI.Card) holding the lines and rows.
  local BOX_BORDER, BOX_FILL = { 0.35, 0.30, 0.22, 0.90 }, { 0.050, 0.050, 0.060, 0.92 }
  local fsPool, linkPool, boxPool, headPool, chipPool = {}, {}, {}, {}, {}
  local nfs, nlinks, nbox, nhead, nchip, y = 0, 0, 0, 0, 0, 0
  local box -- the open section's box, nil outside one
  local inset = 6
  local icon = dchild:CreateTexture(nil, "ARTWORK"); icon:SetSize(36, 36); icon:Hide()
  local function closeBox()
    if not box then return end
    box:SetHeight(math.max(10, box.top - y + 6))
    box = nil
    inset = 6
    y = y - 14
  end
  function P.reset()
    -- (the width again: a narrow detail, beside a side list and a list as on PvP, must not keep the 600 it starts with)
    local w = dsf:GetWidth(); if w and w > 0 then dchild:SetWidth(math.max(300, w)) end
    for i = 1, nfs do fsPool[i]:Hide() end
    for i = 1, nlinks do linkPool[i]:Hide() end
    for i = 1, nbox do boxPool[i]:Hide() end
    for i = 1, nhead do headPool[i]:Hide(); if headPool[i].divider then headPool[i].divider:Hide() end end
    for i = 1, nchip do chipPool[i]:Hide() end
    icon:Hide()
    nfs, nlinks, nbox, nhead, nchip, y = 0, 0, 0, 0, 0, -4
    box, inset = nil, 6
  end
  function P.text(text, tmpl, color, gap)
    nfs = nfs + 1
    local fs = fsPool[nfs]
    if not fs then
      fs = FLT.NewFS(dchild, nil, "OVERLAY", "GameFontHighlight"); fs:SetJustifyH("LEFT")
      fsPool[nfs] = fs
    end
    fs:SetFontObject(tmpl or "GameFontHighlight")
    local c = color or WHITE
    fs:SetTextColor(FLT.TextC(c[1], c[2], c[3]))
    y = y - (gap or 0)
    fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", inset, y); fs:SetPoint("RIGHT", dchild, "RIGHT", -inset, 0)
    fs:SetText(text); fs:Show()
    y = y - math.max(14, fs:GetStringHeight() or 14) - 4
    return fs
  end
  -- the detail's head: an icon (texture, optional), the name and a grey line under it
  function P.title(text, sub, tex)
    closeBox()
    local x = 6
    if tex then
      icon:SetTexture(tex); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      icon:ClearAllPoints(); icon:SetPoint("TOPLEFT", 6, y - 2); icon:Show()
      x = 50
    end
    local top = y
    inset = x
    P.text(text, "GameFontNormalLarge", GOLD)
    if sub and sub ~= "" then P.text(sub, "GameFontHighlightSmall", GREY) end
    inset = 6
    if tex then y = math.min(y, top - 42) end
    y = y - 6
  end
  -- a row of number chips: { { label, value }, ... } (value = text); up to 5 per row
  function P.stats(list)
    closeBox()
    local w = math.max(300, dchild:GetWidth() or 600) - 12
    local per = math.min(5, #list)
    local cw = (w - (per - 1) * 6) / math.max(1, per)
    for i, st in ipairs(list) do
      nchip = nchip + 1
      local c = chipPool[nchip]
      if not c then
        c = CreateFrame("Frame", nil, dchild); c:SetHeight(44)
        UI.Card(c, c, 5, BOX_BORDER, { 0.065, 0.060, 0.055, 0.95 }, "BACKGROUND", 0)
        c.label = FLT.NewFS(c, nil, "OVERLAY", "GameFontNormalSmall"); c.label:SetPoint("TOP", 0, -6)
        c.label:SetTextColor(FLT.TextC(GOLD[1], GOLD[2], GOLD[3]))
        c.value = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightLarge"); c.value:SetPoint("TOP", c.label, "BOTTOM", 0, -3)
        c.value:SetWordWrap(false)
        chipPool[nchip] = c
      end
      local col, row = (i - 1) % per, math.floor((i - 1) / per)
      c:ClearAllPoints(); c:SetPoint("TOPLEFT", 6 + col * (cw + 6), y - row * 50); c:SetWidth(cw)
      c.value:SetWidth(cw - 8)
      c.label:SetText(st[1]); c.value:SetText(st[2] or "-")
      c:Show()
    end
    y = y - math.ceil(#list / per) * 50 - 8
  end
  -- a section: gold title with the divider, then a box that holds what follows until the next section / P.finish
  function P.heading(text)
    closeBox()
    nhead = nhead + 1
    local t = headPool[nhead]
    if not t then t = UI.SectionTitle(dchild, "", 6, 0, -6); t:SetWordWrap(false); headPool[nhead] = t end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", 6, y - HEAD_GAP); t:SetText(text); t:Show()
    if t.divider then -- (beside its title: held by the pane's right edge too, it slid to the pane's middle)
      t.divider:ClearAllPoints(); t.divider:SetPoint("LEFT", t, "RIGHT", 12, -1)
      t.divider:SetWidth(math.max(20, (dchild:GetWidth() or 0) - (t:GetStringWidth() or 0) - 30)); t.divider:Show()
    end
    y = y - 22 - HEAD_GAP
    nbox = nbox + 1
    local b = boxPool[nbox]
    if not b then
      b = CreateFrame("Frame", nil, dchild)
      UI.Card(b, b, 6, BOX_BORDER, BOX_FILL, "BACKGROUND", 0)
      boxPool[nbox] = b
    end
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, y); b:SetPoint("RIGHT", dchild, "RIGHT", -4, 0)
    b:SetFrameLevel(dchild:GetFrameLevel() or 0)
    b.top = y
    b:Show()
    box = b
    inset = 14
    y = y - 8
    return t
  end
  -- a row: text, onClick (gold when set), tooltip builder, optional button on the right (label, onClick); indent = pixels further in
  function P.link(text, onClick, tip, btnLabel, btnClick, indent)
    nlinks = nlinks + 1
    local r = linkPool[nlinks]
    if not r then
      r = CreateFrame("Button", nil, dchild); r:SetHeight(22)
      r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight")
      r.text:SetPoint("LEFT", 6, 0); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
      local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 0.08))
      r.btn = UI.GoldButton(r, "", BTN_W, 18); r.btn:SetPoint("RIGHT", -2, 0)
      r:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
      r:SetScript("OnEnter", function(self)
        if not self.tip then return end
        if UI.TipAtMouse then UI.TipAtMouse(self) else GameTooltip:SetOwner(self, "ANCHOR_RIGHT") end
        self.tip(GameTooltip); GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      r.btn:SetScript("OnClick", function(self) local p = self:GetParent(); if p.btnClick then p.btnClick() end end)
      linkPool[nlinks] = r
    end
    r.onClick, r.tip, r.btnClick = onClick, tip, btnClick
    r.text:SetText(text)
    local c = onClick and GOLD or WHITE
    r.text:SetTextColor(FLT.TextC(c[1], c[2], c[3]))
    r.text:SetPoint("RIGHT", r, "RIGHT", btnClick and -(BTN_W + 6) or -4, 0)
    if btnClick then r.btn:SetLabel(btnLabel or "") end
    r.btn:SetShown(btnClick ~= nil)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", inset - 6 + (indent or 0), y); r:SetPoint("RIGHT", dchild, "RIGHT", -(inset - 2), 0)
    r:SetFrameLevel((dchild:GetFrameLevel() or 0) + 2)
    r:Show()
    y = y - LINK_H
    return r
  end
  -- room for a frame of the caller's (a 3D model ...): returns the detail's scroll child and the top left x / y to place it at
  function P.slot(h)
    local x, top = inset, y
    y = y - h
    return dchild, x, top
  end
  function P.finish() closeBox(); dchild:SetHeight(math.max(1, -y + 10)); dsf:SetVerticalScroll(0) end
  return P
end
