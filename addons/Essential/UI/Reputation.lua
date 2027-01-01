local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local unpack = unpack or table.unpack

-- Reputation tab (Character group; 2026-12-23, user: "remove from armory ... Reputation and move it as standalone tab in character"):
-- the factions with your standing, their vendors and the rewards of every rank. Data: Data/Armory.lua (FLT.ARMORY_REPUTATION) and
-- Pix Xizzix's rewards (Reals.lua). Rows, item names and tooltips are the Armory's (UI.ArmoryKit).
local K = UI.ArmoryKit
local GOLD, TEXT, DIM = K.GOLD, K.TEXT, K.DIM
local prefs, SW, itemName, setItemIcon, qualityColor = K.prefs, K.slotWord, K.itemName, K.setItemIcon, K.qualityColor
local ownedWhere, sideOK, newText, setFontSize = K.ownedWhere, K.sideOK, K.newText, K.setFontSize
local itemTooltip, itemClick, scrollList = K.itemTooltip, K.itemClick, K.scrollList
local NOT_YET = {0.62, 0.50, 0.46} -- a faction that is not in Forever yet
local RANK_LABEL = { [3] = N"Neutral", [4] = N"Friendly", [5] = N"Honored", [6] = N"Revered", [7] = N"Exalted" }
local RANK_COLOR = { [3] = {0.85, 0.85, 0.85}, [4] = {0.30, 0.85, 0.30}, [5] = {0.30, 0.85, 0.55}, [6] = {0.30, 0.75, 0.85}, [7] = {0.75, 0.55, 1.00} }
local KINDS = { { key = "all", label = N"All" }, { key = "gear", label = N"Gear" }, { key = "recipe", label = N"Recipes" }, { key = "other", label = N"Other" } }

-- Reputation standing of the player: standingID (1-8), value in rank, rank size.
local function standing(fid)
  -- Essential: another of your characters picked in the header - his reputation from his last login (false = not met)
  local W = FLT.Who
  local st, v, m, n
  if W and W.Standing then st, v, m, n = W.Standing(fid) end -- (not "W and W.Standing(fid)": that keeps only the first value)
  if st ~= nil then if st then return st, v, m, n end return nil end
  if type(C_Reputation) == "table" and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, fid)
    if ok and type(d) == "table" and d.name then
      local lo, hi = d.currentReactionThreshold or 0, d.nextReactionThreshold or 0
      return d.reaction, (d.currentStanding or 0) - lo, hi - lo, d.name
    end
  end
  if GetFactionInfoByID then
    local ok, name, _, st, bmin, bmax, val = pcall(GetFactionInfoByID, fid)
    if ok and name and st then return st, (val or 0) - (bmin or 0), (bmax or 0) - (bmin or 0), name end
  end
  return nil
end
local function standingLabel(st)
  if not st then return L["Not met yet"] end
  return _G["FACTION_STANDING_LABEL" .. st] or (RANK_LABEL[st - 1] and L[RANK_LABEL[st - 1]]) or tostring(st)
end
-- shown faction name: the client's (localized) one when ClientTexts, else ours
local function factionName(f, clientName) return (clientName and FLT.ClientTexts and FLT.ClientTexts()) and clientName or f.n end

-- item ranks use 0-7 (4 = Friendly); the client's standingID is 1-8
local function rankReached(rank, st) return st and (st - 1) >= rank end

-- the groups of the game's own reputation window (2026-12-23, user: "split factions by categories ... as it is in the reputation
-- tab of the wow"), in its order; a faction not named here takes the group the game lists it under, else "Other"
local GROUPS = { { "home" }, { "forces" }, { "cartel", N"Steamwheedle Cartel" }, { "other", N"Other" }, { "tokens", N"Tokens" },
  { "later", N"Not in Forever yet" } }
local GROUP_OF = { [21] = "cartel", [369] = "cartel", [470] = "cartel", [577] = "cartel", [2827] = "cartel" }
for _, id in ipairs({ 47, 54, 69, 72, 68, 76, 81, 530 }) do GROUP_OF[id] = "home" end
for _, id in ipairs({ 509, 730, 890, 2799, 510, 729, 889, 2798 }) do GROUP_OF[id] = "forces" end

local function createReputationPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local P = prefs()
  local text, foundFolded, refreshRep = "", {}, nil -- the search box: factions by name or by a reward
  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Search..."],
    onSearch = function(s) text = (s or ""):lower(); foundFolded = {}; if refreshRep then refreshRep() end end })
  local function matches(f, name)
    if text == "" or (f.n or ""):lower():find(text, 1, true) or (name or ""):lower():find(text, 1, true) then return true end
    for _, it in ipairs(f.i) do if (it[2] or ""):lower():find(text, 1, true) then return true end end
    return false
  end
  head:Set("Interface\\Icons\\INV_Misc_Note_02", L["Reputation"],
    L["Your standing with every faction, where its vendor is and what each rank lets you buy."])
  local LIST_W, DW = 300, 580

  local repView = CreateFrame("Frame", nil, panel); repView:SetPoint("TOPLEFT", 8, -62); repView:SetPoint("BOTTOMRIGHT", -8, 4)
  local rleft = CreateFrame("Frame", nil, repView); rleft:SetPoint("TOPLEFT"); rleft:SetPoint("BOTTOMLEFT"); rleft:SetWidth(338)
  UI.Column(rleft, 4)
  local listBar = FLT.Ess.FoldBar(rleft, LIST_W); listBar:SetPoint("TOPLEFT", 10, -8)
  local rsf = scrollList(rleft, LIST_W); rsf:SetPoint("TOPLEFT", 10, -36)
  local rright = CreateFrame("Frame", nil, repView); rright:SetPoint("TOPLEFT", 346, 0); rright:SetPoint("BOTTOMRIGHT")
  local isf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, rright, "UIPanelScrollFrameTemplate"))
  isf:SetPoint("TOPLEFT", 14, -12); isf:SetPoint("BOTTOMRIGHT", -28, 10)
  local rdetail = CreateFrame("Frame", nil, isf); rdetail:SetSize(DW, 1); isf:SetScrollChild(rdetail)
  UI.AutoHideScrollBar(isf)

  local none = newText(rleft, "GameFontDisable", LIST_W - 10); none:SetPoint("TOPLEFT", 16, -46); none:SetWordWrap(true)
  none:SetText(L["No faction or reward matches."]); none:Hide()

  local selectedFaction
  local renderFaction -- forward
  -- the list: boxes under headings that fold (Ess/Pane.lua, as in the Quests and Mobs tabs)
  local F
  F = FLT.Ess.FoldList({ sf = rsf, child = rsf.child, empty = none, w = LIST_W,
    onClick = function(r) if r.f then selectedFaction = r.f.id; F.draw(true); renderFaction(r.f) end end,
    clear = function(r) r.f = nil end,
    mark = function()
      for _, r in ipairs(F and F.rows or {}) do if r.card and r.card.SetSelected then r.card:SetSelected(r.f ~= nil and r.f.id == selectedFaction) end end
      for _, h in ipairs(F and F.heads or {}) do -- a folded heading stands for the picked faction under it
        local on = false
        for _, id in ipairs(h.has or {}) do if id == selectedFaction then on = true end end
        if h.card and h.card.SetSelected then h.card:SetSelected(on) end
      end
    end })
  -- every group is open until it is folded by hand; while searching all are open again
  local folded = {}
  local function hand() return text ~= "" and foundFolded or folded end

  -- { { key, label, list = { { f = faction, name, st, v, m } } } }: ours with rewards and the ones the character has met without any
  local function groups()
    local by, headOf, out = {}, {}, {}
    local function add(key, e) by[key] = by[key] or {}; table.insert(by[key], e) end
    local saved, have = FLT.Who and FLT.Who.RepList and FLT.Who.RepList() or {}, {}
    local groupByHead = {}
    for _, r in ipairs(saved) do
      local g = r.id and GROUP_OF[r.id]
      if g and r.h then groupByHead[r.h] = g; headOf[g] = headOf[g] or r.h end
    end
    local function groupOf(id, head) return GROUP_OF[id] or head and groupByHead[head] or "other" end
    local savedHead = {}
    for _, r in ipairs(saved) do if r.id then savedHead[r.id] = r.h end end
    if FLT.Reals then
      local f = FLT.Reals.Faction()
      local name = itemName(FLT.Reals.ITEM, "Tarnished Undermine Real")
      if matches(f, name) then add("tokens", { f = f, name = name }) end
    end
    for _, f in ipairs(FLT.ARMORY_REPUTATION or {}) do
      have[f.id] = true
      if sideOK(f) then
        local st, v, m, cname = standing(f.id)
        if matches(f, cname) then
          add(f.st == 0 and "later" or groupOf(f.id, savedHead[f.id]), { f = f, name = factionName(f, cname), st = st, v = v, m = m })
        end
      end
    end
    for _, r in ipairs(saved) do
      if r.id and r.n and not have[r.id] then
        have[r.id] = true
        local f = { id = r.id, n = r.n, st = 1, i = {}, plain = true }
        if matches(f) then
          local st, v, m = standing(r.id)
          add(groupOf(r.id, r.h), { f = f, name = r.n, st = st or r.st, v = v or r.v, m = m or r.m })
        end
      end
    end
    local fac = UnitFactionGroup and UnitFactionGroup("player")
    local mine = fac == "Alliance" and "Alliance" or "Horde"
    for _, g in ipairs(GROUPS) do
      local list = by[g[1]]
      if list then
        table.sort(list, function(a, b) return a.name < b.name end)
        local label = headOf[g[1]] or g[2] and L[g[2]] or g[1] == "home" and L[mine] or L[mine == "Alliance" and N"Alliance Forces" or N"Horde Forces"]
        out[#out + 1] = { key = g[1], label = label, list = list }
      end
    end
    return out
  end
  panel._groups = groups -- (tests)

  local function factionRow(e)
    F.add(FLT.Ess.FOLD_ROW, function(r)
      local f = e.f
      r.f = f
      local dim = f.st == 0
      r.name:SetText(e.name); r.name:SetTextColor(FLT.TextC(unpack(dim and DIM or TEXT)))
      local sub = {}
      if f.reals then sub[1] = string.format(L["You have %d"], FLT.Reals.Count())
      elseif e.st and (e.m or 0) > 0 then sub[1] = string.format("%d / %d", e.v or 0, e.m) end
      if #f.i > 0 then sub[#sub + 1] = string.format(L["%d rewards"], #f.i) end
      r.sub:SetText(table.concat(sub, "  " .. FLT.DOT .. "  ")); r.sub:SetTextColor(FLT.TextC(unpack(DIM)))
      local c = e.st and (e.st <= 3 and { 0.90, 0.36, 0.26 } or RANK_COLOR[math.min(7, e.st - 1)])
      r.tag:Set(nil)
      r.state:Set(not f.reals and not dim and standingLabel(e.st) or nil, c or DIM, 0.22)
      if c then r.bar:SetColorTexture(FLT.SkinC(c[1], c[2], c[3], 1)) end
      r.bar:SetShown(c ~= nil)
      r:Indent(14)
    end, 14)
  end

  -- keepScroll: something changed (a standing, a fold); else the list starts at its top again
  refreshRep = function(keepScroll)
    local gs = groups()
    local sel, first, anyOpen
    F.clear()
    for _, g in ipairs(gs) do
      local open = not hand()[g.key]
      anyOpen = anyOpen or open
      local ids = {}
      for i, e in ipairs(g.list) do
        ids[i] = e.f.id
        first = first or e.f
        if e.f.id == selectedFaction then sel = e.f end
      end
      F.addHead(g.label, open, nil, nil, function() hand()[g.key] = open or nil; refreshRep(true) end, ids, tostring(#g.list))
      if open then for _, e in ipairs(g.list) do factionRow(e) end end
    end
    sel = sel or first
    if sel then selectedFaction = sel.id end
    local n = 0
    for _, g in ipairs(gs) do n = n + #g.list end
    listBar.text:SetText(string.format(L["%d factions"], n))
    listBar.all:SetLabel(anyOpen and L["Collapse all"] or L["Expand all"]); listBar.all:SetShown(sel ~= nil)
    listBar.all:SetScript("OnClick", function()
      for _, g in ipairs(gs) do hand()[g.key] = anyOpen or nil end
      refreshRep(true)
    end)
    if not keepScroll then rsf:SetVerticalScroll(0) end
    F.show()
    isf:SetShown(sel ~= nil)
    if sel then renderFaction(sel) end
  end

  local fTitle = newText(rdetail, "GameFontNormalLarge", DW - 10, GOLD); fTitle:SetPoint("TOPLEFT", 2, -2); setFontSize(fTitle, 17)
  local fStanding = newText(rdetail, "GameFontHighlightSmall", DW - 10, TEXT); fStanding:SetPoint("TOPLEFT", 2, -26)
  -- standing bar: thin gold rim, dark inside, warm gold fill (same look as the button collector)
  local BAR_W = 300
  local barBg = CreateFrame("Frame", nil, rdetail); barBg:SetPoint("TOPLEFT", 2, -44); barBg:SetSize(BAR_W, 12)
  UI.RoundRect(barBg, barBg, "BACKGROUND", 0, 6, 0, 0.95, 0.76, 0.32, 1)
  UI.RoundRect(barBg, barBg, "BACKGROUND", 1, 5, 1.5, 0.06, 0.05, 0.04, 0.96)
  local bar = CreateFrame("Frame", nil, barBg); bar:SetPoint("TOPLEFT", 2, -2); bar:SetPoint("BOTTOMLEFT", 2, 2); bar:SetWidth(BAR_W - 4)
  UI.RoundRect(bar, bar, "ARTWORK", 0, 4, 0, 0.86, 0.62, 0.20, 1)
  local vendorTitle = UI.SectionTitle(rdetail, L["Vendor"], 2, -64, -6)
  local vendorRows = {}
  local function vendorRow(i)
    local r = vendorRows[i]; if r then return r end
    r = CreateFrame("Frame", nil, rdetail); r:SetSize(DW - 4, 26)
    r.text = newText(r, "GameFontHighlight", DW - 100, TEXT); r.text:SetPoint("LEFT", 6, 0)
    r.map = UI.GoldButton(r, L["Map"], 64, 20, UI.ASSET_ROOT .. "icon_map", 11); r.map:SetPoint("RIGHT", -4, 0)
    vendorRows[i] = r
    return r
  end
  local itemsTitle = UI.SectionTitle(rdetail, L["Rewards"], 2, -120, -6)
  local kindButtons = {}
  for i, k in ipairs(KINDS) do
    local b = UI.GoldButton(rdetail, L[k.label], 70, 20, nil, 11); b.key = k.key
    b:SetScript("OnClick", function() P.kind = k.key; refreshRep(true) end)
    kindButtons[i] = b
  end
  local repItemRows = {}
  local function repItemRow(i)
    local r = repItemRows[i]; if r then return r end
    r = CreateFrame("Button", nil, rdetail); r:SetSize(DW - 4, 34)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.card = UI.CardRow(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(26, 26); r.icon:SetPoint("LEFT", 5, 0)
    r.name = newText(r, "GameFontHighlight", DW - 180); r.name:SetPoint("TOPLEFT", 38, -3)
    r.sub = newText(r, "GameFontHighlightSmall", DW - 180, DIM); r.sub:SetPoint("TOPLEFT", 38, -19)
    r.check = r:CreateTexture(nil, "OVERLAY"); r.check:SetSize(16, 16); r.check:SetPoint("RIGHT", -40, 0)
    r.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    r.star = UI.WishStar(r); r.star:SetPoint("RIGHT", -10, 0) -- wishlist star far right (user 22.10.)
    r:SetHitRectInsets(0, 36, 0, 0) -- no item tooltip over the star
    r:SetScript("OnEnter", function(self) itemTooltip(self, self.it[1], self.itName, self.it[3], self.it[4]) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self, button) itemClick(self.it[1], self.itName, self.it[3], self.it[4], button) end)
    repItemRows[i] = r
    return r
  end
  local repNote = newText(rdetail, "GameFontDisableSmall", DW - 10); repNote:SetWordWrap(true)

  -- standing band above the rewards of each rank (like the trainer's level bands)
  -- click a band to fold its rewards in and out (user 16.10.: the chevron promised it); per session
  local repBands, repFolded, lastFaction = {}, {}, nil
  local function repBand(i)
    local h = repBands[i]; if h then return h end
    h = CreateFrame("Button", nil, rdetail); h:SetSize(DW - 4, 28)
    h:SetScript("OnClick", function(self)
      repFolded[self.key] = not repFolded[self.key]
      if lastFaction then renderFaction(lastFaction) end
    end)
    local base = h:CreateTexture(nil, "BACKGROUND"); base:SetPoint("TOPLEFT", 1, -1); base:SetPoint("BOTTOMRIGHT", -1, 1)
    base:SetColorTexture(1, 1, 1, 1)
    local r1, g1, b1 = FLT.SkinC(0.20, 0.15, 0.07)
    local r2, g2, b2 = FLT.SkinC(0.10, 0.08, 0.04)
    if base.SetGradient and CreateColor then
      pcall(base.SetGradient, base, "VERTICAL", CreateColor(r2, g2, b2, 0.92), CreateColor(r1, g1, b1, 0.92))
    else
      base:SetColorTexture(r1, g1, b1, 0.92)
    end
    for _, tx in ipairs(UI.OrnateFrame(h, h, 8, 1, "OVERLAY", 1) or {}) do tx:SetVertexColor(FLT.SkinC(0.70, 0.56, 0.32, 0.85)) end
    local ch = h:CreateTexture(nil, "ARTWORK"); ch:SetSize(14, 14); ch:SetPoint("LEFT", 10, 0)
    FLT.SetTex(ch, UI.ASSET_ROOT .. "chevron"); ch:SetTexCoord(0, 0.5, 0, 1); h.ch = ch
    local hl = UI.makeTexture(h, "HIGHLIGHT", 1, 0.82, 0.3, 0.08); hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1)
    h.text = FLT.NewFS(h, nil, "OVERLAY", "GameFontNormalLarge"); h.text:SetPoint("LEFT", 30, 0)
    setFontSize(h.text, 15)
    h.right = FLT.NewFS(h, nil, "OVERLAY", "GameFontHighlightSmall"); h.right:SetPoint("RIGHT", -12, 0)
    repBands[i] = h
    return h
  end
  local KIND_ORDER = { gear = 0, other = 1, recipe = 2 }

  renderFaction = function(f)
    lastFaction = f
    -- a token vendor (Tarnished Undermine Reals, 6.11.0): how many you have in the place of the standing, the prices in the place of
    -- the ranks (0 = not read at the merchant yet)
    local reals = f.reals and FLT.Reals
    local have = reals and reals.Count() or 0
    local stid, val, max, cname
    if not reals then stid, val, max, cname = standing(f.id) end
    fTitle:SetText(reals and itemName(reals.ITEM, "Tarnished Undermine Real") or factionName(f, cname))
    if reals then
      fStanding:SetText(string.format(L["You have %d (bags and bank)"], have) .. "  " .. FLT.DOT .. "  " .. string.format(L["%d looted today"], reals.Today()))
      fStanding:SetTextColor(FLT.TextC(unpack(TEXT)))
    elseif f.st == 0 then
      fStanding:SetText(L["Not in Forever yet: the content of this faction is not part of WoW Forever yet."])
      fStanding:SetTextColor(FLT.TextC(unpack(NOT_YET)))
    else
      local txt = string.format(L["Your standing: %s"], standingLabel(stid))
      if stid and max and max > 0 then txt = txt .. string.format("  (%d / %d)", val or 0, max) end
      fStanding:SetText(txt); fStanding:SetTextColor(FLT.TextC(unpack(TEXT)))
    end
    local frac = (stid and max and max > 0) and math.max(0, math.min(1, (val or 0) / max)) or 0
    barBg:SetShown(stid ~= nil and f.st ~= 0); bar:SetShown(stid ~= nil and f.st ~= 0 and frac > 0.02)
    bar:SetWidth(math.max(8, (BAR_W - 4) * frac))

    -- a faction of the game's list without rewards: its standing is all there is
    local rewards = not f.plain
    for _, w in ipairs({ vendorTitle, itemsTitle }) do w:SetShown(rewards); if w.divider then w.divider:SetShown(rewards) end end
    for _, b in ipairs(kindButtons) do b:SetShown(rewards) end
    if not rewards then
      for _, pool in ipairs({ vendorRows, repItemRows, repBands }) do for _, r in ipairs(pool) do r:Hide() end end
      repNote:ClearAllPoints(); repNote:SetPoint("TOPLEFT", 2, -70); repNote:SetText(L["No rewards are known for this faction."])
      rdetail:SetHeight(100)
      return
    end

    local y = -64
    vendorTitle:ClearAllPoints(); vendorTitle:SetPoint("TOPLEFT", 2, y); y = y - 26
    for _, r in ipairs(vendorRows) do r:Hide() end
    local nv = 0
    for _, v in ipairs(f.v or {}) do
      nv = nv + 1
      local r = vendorRow(nv); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show(); y = y - 28
      local zone = v[6]
      if v[3] and FLT.ClientTexts and FLT.ClientTexts() and type(C_Map) == "table" and type(C_Map.GetMapInfo) == "function" then
        local mi = C_Map.GetMapInfo(v[3]); if type(mi) == "table" and mi.name then zone = mi.name end
      end
      local where = zone and zone ~= "" and ("  |cff9d9d9d" .. zone .. (v[4] and string.format(" (%.1f, %.1f)", v[4], v[5]) or "") .. "|r") or ""
      r.text:SetText((FLT.Name and FLT.Name(v[2]) or v[2]) .. where)
      if v[3] and v[4] then
        r.map:Show(); r.map:SetScript("OnClick", function() FLT:ShowOnMap({ mapID = v[3], x = v[4], y = v[5], zone = v[6], name = FLT.Name and FLT.Name(v[2]) or v[2] }) end)
      else r.map:Hide() end
    end
    if nv == 0 then
      nv = 1; local r = vendorRow(1); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show(); y = y - 28
      r.text:SetText("|cff9d9d9d" .. L["Not known yet"] .. "|r"); r.map:Hide()
    end
    y = y - 6
    itemsTitle:ClearAllPoints(); itemsTitle:SetPoint("TOPLEFT", 2, y)
    local kind = P.kind or "all"
    local kx = DW - 4
    for i = #kindButtons, 1, -1 do
      -- a longer (translated) label makes its button wider: place by the real width (beta13)
      local b = kindButtons[i]; b:ClearAllPoints(); kx = kx - (b:GetWidth() or 70) - 2; b:SetPoint("TOPLEFT", kx, y + 2); b:SetActive(b.key == kind)
    end
    -- the title's line ends before the buttons (it ran through them with the wider German labels, user 07.11.)
    local dv = itemsTitle.divider
    if dv then dv:ClearAllPoints(); dv:SetPoint("LEFT", itemsTitle, "RIGHT", 12, -1); dv:SetPoint("RIGHT", kindButtons[1], "LEFT", -10, 0) end
    y = y - 28
    for _, r in ipairs(repItemRows) do r:Hide() end
    for _, h in ipairs(repBands) do h:Hide() end
    local list = {}
    for i, it in ipairs(f.i) do if kind == "all" or it[7] == kind then list[#list + 1] = { it = it, i = i } end end
    table.sort(list, function(a, b)
      if a.it[6] ~= b.it[6] then return a.it[6] < b.it[6] end
      local ka, kb = KIND_ORDER[a.it[7]] or 9, KIND_ORDER[b.it[7]] or 9
      if ka ~= kb then return ka < kb end
      return a.i < b.i
    end)
    local n, nb, lastRank, folded = 0, 0, nil, false
    for _, e in ipairs(list) do
      local it = e.it
      if it[6] ~= lastRank then
        lastRank = it[6]
        nb = nb + 1
        local h = repBand(nb); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y - (nb > 1 and 6 or 0)); h:Show()
        h.key = f.n .. ":" .. it[6]; folded = repFolded[h.key] or false
        if folded then h.ch:SetTexCoord(0.5, 1, 0, 1) else h.ch:SetTexCoord(0, 0.5, 0, 1) end
        y = y - 32 - (nb > 1 and 6 or 0)
        local rc = RANK_COLOR[it[6]] or TEXT
        h.text:SetText(RANK_LABEL[it[6]] and L[RANK_LABEL[it[6]]] or "?"); h.text:SetTextColor(rc[1], rc[2], rc[3])
        if reals then
          h.text:SetText(it[6] > 0 and string.format(L["%d Reals"], it[6]) or L["Price not read yet"]); h.text:SetTextColor(1, 0.82, 0.25)
          if it[6] == 0 then h.right:SetText("|cff9d9d9d" .. L["Open Pix Xizzix's window once"] .. "|r")
          elseif have >= it[6] then h.right:SetText("|cff66dd66" .. L["You can buy these"] .. "|r")
          else h.right:SetText("|cff9d9d9d" .. string.format(L["%d more"], it[6] - have) .. "|r") end
        elseif f.st == 0 then h.right:SetText("")
        elseif rankReached(it[6], stid) then h.right:SetText("|cff66dd66" .. L["Reached - you can buy these"] .. "|r")
        else h.right:SetText("|cff9d9d9d" .. L["Not reached yet"] .. "|r") end
      end
      if not folded then
        n = n + 1
        local r = repItemRow(n); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show(); y = y - 37
        r.it = it; r.itName = itemName(it[1], it[2])
        setItemIcon(r.icon, it[1], it[5])
        r.name:SetText(r.itName); r.name:SetTextColor(qualityColor(it[4]))
        local kindText = it[7] == "recipe" and L["Recipe"] or it[3] and SW(it[3]) or L[it[7] == "gear" and N"Gear" or N"Item"]
        if it[9] and #it[9] > 0 then kindText = kindText .. "  " .. FLT.DOT .. "  " .. string.format(L["%d variants"], #it[9] + 1) end
        r.sub:SetText(kindText)
        local reached = rankReached(it[6], stid)
        if reals then reached = it[6] == 0 or have >= it[6] end
        FLT.Desat(r.icon, not reached); r.icon:SetAlpha(reached and 1 or 0.6)
        r.star:SetItem(it[1])
        local own = ownedWhere(it[1])
        for _, alt in ipairs(it[9] or {}) do own = own or ownedWhere(alt) end
        r.check:SetShown(own ~= nil)
      end
    end
    if n == 0 then y = y - 4 end
    repNote:ClearAllPoints(); repNote:SetPoint("TOPLEFT", 2, y - 4)
    repNote:SetText(reals and L["The prices come from a players' guide until you open Pix Xizzix's window - then his own prices count. Rewards you cannot pay yet are greyed out. A green check marks items you own."]
      or L["Rewards of the ranks you have not reached yet are greyed out. A green check marks items you own."])
    y = y - 40
    rdetail:SetHeight(-y)
  end

  -- a Real looted or spent, a price read at the merchant: the open list follows
  if FLT.Reals then FLT.Reals.On(function() if repView:IsVisible() then refreshRep(true) end end) end

  -- item names, bags and standings arrive later: redraw (throttled) while visible
  local pending, last = false, 0
  local function redraw()
    pending, last = false, GetTime and GetTime() or 0
    if panel:IsVisible() then refreshRep(true) end
  end
  local ev = CreateFrame("Frame", nil, panel)
  for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "UPDATE_FACTION" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnEvent", function(_, event, id, success)
    -- (a failed load: no redraw, it would ask again)
    if (event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED") and success == false then return end
    if pending or not panel:IsVisible() then return end
    pending = true
    local wait = math.max(0.4, 1.5 - ((GetTime and GetTime() or 0) - last))
    if C_Timer and C_Timer.After then C_Timer.After(wait, function() FLT.SafeCall("Reputation", redraw) end) else redraw() end
  end)
  -- another of your characters picked in the header: his standings
  if FLT.Ess and FLT.Ess.OnView then FLT.Ess.OnView(function() if panel:IsVisible() then refreshRep(true) end end) end

  -- the info bar's Reals element: Pix Xizzix's rewards
  function panel.Select(id) selectedFaction = id; folded.tokens = nil; if panel:IsVisible() then refreshRep() end end
  function panel:Refresh() if self:IsVisible() then refreshRep(true) end end
  panel:SetScript("OnShow", function() refreshRep(true) end)
  UI._reputation = panel
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essrep", glyph = "Interface\\Icons\\INV_Misc_Note_02", label = N"Reputation", order = 5, tabWidth = 110, create = createReputationPanel })

function UI.OpenReals()
  FLT:OpenPanel("essrep")
  if UI._reputation then UI._reputation.Select("reals") end
end
