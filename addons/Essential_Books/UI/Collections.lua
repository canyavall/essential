-- Collections (2026-12-26, user: "the library books, lets rename it to collections, and there a tab for library books, one for writs
-- delivered, as now only one can be delivered, one for pets and one for mounts"): one page with four tabs. Library Books: UI/Books.lua.
-- Writs: the 150 Craftsman's Writs (Data/Writs.lua), each can be delivered once; for the character picked in the header.
-- Pets and mounts: the game's own journals (names, pictures, what you have), of the character you play. Read only: the journals' filters
-- are never changed. The pet journal misses many pets and tells no place: Data/Pets.lua adds the items that teach them (also those sold at
-- the auction house), where they come from and the last auction price (2026-12-26, user: "we are missing a lot of them").
local _, FLT = ..., Essential
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local UI = FLT.UI
local CO = { tab = "books" }
FLT.Ess.Collections = CO

local STATE = {
  done = { N"Delivered", { 0.45, 0.85, 0.45 }, "check" },
  have = { N"Collected", { 0.45, 0.85, 0.45 }, "check" },
  ready = { N"Ready to deliver", { 0.92, 0.78, 0.35 }, "bang" },
  log = { N"In quest log", { 0.50, 0.78, 1.00 }, "bang" },
  bag = { N"Writ in your bags", { 0.92, 0.78, 0.35 }, "bag" },
  missing = { N"Missing", { 0.55, 0.53, 0.50 }, "ring" },
}
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local function plain(v) if type(v) ~= "string" or v == "" or (FLT.IsSecret and FLT.IsSecret(v)) then return nil end return v end
local function byName(a, b) return a.name < b.name end

-- Writs ------------------------------------------------------------------------------------------------------------------
local writs
local function readWrits()
  if writs then return writs end
  writs = {}
  for line in (FLT.WRITS or ""):gmatch("[^\n]+") do
    local q, writ, item, prof, req, name, npc, map, x, y = line:match("^(%d+)|(%d+)|(%d+)|([^|]*)|(%d+)|([^|]*)|([^|]*)|(%d+)|([%d.]+)|([%d.]+)$")
    if q then
      writs[#writs + 1] = { quest = tonumber(q), writ = tonumber(writ), item = tonumber(item), prof = prof, req = tonumber(req), en = name,
        npc = npc, map = tonumber(map), x = tonumber(x), y = tonumber(y) }
    end
  end
  FLT.WRITS = nil
  return writs
end
function CO.Writs()
  local W = FLT.Who
  local log = W and W.QuestLog and W.QuestLog()
  if not log then log = {}; FLT.EachLogQuest(function(id, _, ready) if id then log[id] = ready and true or false end end) end
  local out = {}
  for i, w in ipairs(readWrits()) do
    local state = "missing"
    if FLT:IsQuestDone(w.quest) then state = "done"
    elseif log[w.quest] ~= nil then state = log[w.quest] and "ready" or "log"
    elseif W and W.ItemCount and (W.ItemCount(w.writ) or 0) > 0 then state = "bag" end
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(w.map)
    out[i] = { w = w, state = state, got = state == "done", group = L[w.prof], icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(w.item),
      name = FLT.ItemName and FLT.ItemName(w.item, w.en) or w.en, npc = FLT.Name and FLT.Name(w.npc) or w.npc, zone = info and info.name or "?" }
    out[i].where = out[i].npc .. "  |cff9d9480" .. out[i].zone .. string.format("  %.1f, %.1f|r", w.x, w.y)
  end
  table.sort(out, function(a, b) if a.w.req ~= b.w.req then return a.w.req < b.w.req end return a.name < b.name end)
  return out
end

-- Pets and mounts ----------------------------------------------------------------------------------------------------------
-- the journal's "|cFFFFD200Vendor:|r Name|n|cFFFFD200Zone:|r Place|n...": the first heading (its group) and all of it on one line
function CO.Source(text)
  text = plain(text)
  if not text then return L["Other"], "" end
  local t = text:gsub("|[cC]%x%x%x%x%x%x%x%x", ""):gsub("|[rR]", ""):gsub("|n", "\n"):gsub("\r", "")
  local group = t:match("^%s*([^:\n]+):") or t:match("^%s*([^\n]+)") or L["Other"]
  local line = t:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s*\n%s*", "  \194\183  ")
  return (group:gsub("%s+$", "")), line
end
function CO.Mounts()
  local J, out = C_MountJournal, {}
  local ok, ids = pcall(J and J.GetMountIDs or error)
  if not ok or type(ids) ~= "table" then return out end
  for _, id in ipairs(ids) do
    local name, spell, icon, _, _, _, _, _, _, hidden, got = J.GetMountInfoByID(id)
    if plain(name) and (got or not hidden) then -- (hidden: not for this character, as in the game's journal)
      local _, text, source = nil, nil, nil
      if J.GetMountInfoExtraByID then _, text, source = J.GetMountInfoExtraByID(id) end
      local group, where = CO.Source(source)
      out[#out + 1] = { id = id, spell = spell, name = name, icon = icon, got = got and true or false, state = got and "have" or "missing",
        group = group, where = where, text = plain(text) }
    end
  end
  table.sort(out, byName)
  return out
end
-- Data/Pets.lua, read once: [species] = { kind, item, en = the item's name, src = { { t = kind, name, area, map, x, y / item } } }
local petItems
local function readPets()
  if petItems then return petItems end
  petItems = {}
  for line in (FLT.PET_ITEMS or ""):gmatch("[^\n]+") do
    local kind, item, name, rest = line:match("^(%d+)|(%d+)|([^|]*)|(.*)$")
    if kind then
      local p = { kind = tonumber(kind), item = tonumber(item), en = name, src = {} }
      for s in rest:gmatch("[^;]+") do
        local f = {}
        for v in (s .. "~"):gmatch("([^~]*)~") do f[#f + 1] = v end
        local e = { t = f[1], name = f[2] }
        if e.t == "c" then e.skill = tonumber(f[3]) elseif e.t == "i" then e.item = tonumber(f[3])
        elseif e.t ~= "e" then e.area, e.map, e.x, e.y = tonumber(f[3]), tonumber(f[4]), tonumber(f[5]), tonumber(f[6]) end
        p.src[#p.src + 1] = e
      end
      petItems[p.kind] = p
    end
  end
  FLT.PET_ITEMS = nil
  return petItems
end
CO._pets = readPets -- (tests)
local SOURCE = { v = N"Vendor", d = N"Drop", o = N"Found in the world", q = N"Quest", c = N"Crafted", i = N"In an item", e = N"Event" }
-- a source's texts: who or what, and the place (a zone; a dungeon has no spot on a map)
local function sourceText(s)
  if s.t == "c" then return L[s.name], s.skill and string.format(L["skill %d"], s.skill) or "" end
  if s.t == "i" then return FLT.ItemName and FLT.ItemName(s.item, s.name) or s.name, "" end
  if s.t == "e" then return L[s.name], "" end
  local zone
  if s.map then
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(s.map)
    zone = info and info.name
  elseif (s.area or 0) > 0 and C_Map and C_Map.GetAreaInfo then
    local ok, name = pcall(C_Map.GetAreaInfo, s.area)
    zone = ok and plain(name)
  end
  return s.t ~= "q" and FLT.Name and FLT.Name(s.name) or s.name, zone or ""
end
local function auctionPrice(item) local A = FLT.Ess.Auction; return item and A and A.Price and A.Price(item) or nil end
-- group, line and map spot of a pet from Data/Pets.lua (nil: nothing is known of it)
local function describe(e, p)
  local s = p and p.src[1]
  if not s then return end
  local who, zone = sourceText(s)
  e.src, e.group = p.src, L[SOURCE[s.t]]
  e.where = who .. (zone ~= "" and ("  |cff9d9480" .. zone .. "|r") or "")
  for _, x in ipairs(p.src) do
    if x.map then e.spot = x; break end
  end
end

-- The pet journal only tells what its filters let through. While they are at their defaults all kinds are read and kept; else the kept
-- ones and those you own are shown. Then the pets it leaves out: those with a known source or seen at the auction house.
-- Second return: true while the list may miss some.
function CO.Pets()
  local J, out = C_PetJournal, {}
  if not (J and J.GetPetInfoBySpeciesID) then return out end
  local kept = FLT.Ess.Sub("collections", {})
  local open = J.GetNumPets and J.GetPetInfoByIndex and (not J.IsUsingDefaultFilters or J.IsUsingDefaultFilters())
    and (not J.GetSearchFilter or (J.GetSearchFilter() or "") == "")
  local kinds, owned = {}, {}
  if open then
    for i = 1, J.GetNumPets() or 0 do
      local _, kind = J.GetPetInfoByIndex(i)
      if type(kind) == "number" then kinds[kind] = true end
    end
    if next(kinds) then kept.pets = {}; for kind in pairs(kinds) do kept.pets[#kept.pets + 1] = kind end; table.sort(kept.pets) end
  end
  for _, kind in ipairs(kept.pets or {}) do kinds[kind] = true end
  local ok, mine = pcall(J.GetOwnedPetIDs or error)
  for _, guid in ipairs(ok and type(mine) == "table" and mine or {}) do
    local info = J.GetPetInfoTableByPetID and J.GetPetInfoTableByPetID(guid)
    if info and info.speciesID then kinds[info.speciesID], owned[info.speciesID] = true, true end
  end
  local items, taken = readPets(), {}
  local function add(kind)
    local p = items[kind]
    local name, icon, _, _, source, text = J.GetPetInfoBySpeciesID(kind)
    name = plain(name) or p and (FLT.ItemName and FLT.ItemName(p.item, p.en) or p.en)
    if not name then return end
    local got = owned[kind] or J.GetNumCollectedInfo and (J.GetNumCollectedInfo(kind) or 0) > 0 or false
    local group, where = CO.Source(source)
    local e = { id = kind, name = name, icon = icon or p and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(p.item), got = got,
      state = got and "have" or "missing", group = group, where = where, text = plain(text), item = p and p.item, itemName = p and p.en,
      price = auctionPrice(p and p.item) }
    describe(e, p)
    if e.price and e.where == "" then e.group, e.where = L["Auction house"], L["Seen at the auction house"] end
    if p then taken[p.item] = true end
    out[#out + 1] = e
  end
  for kind in pairs(kinds) do add(kind) end
  local more = {}
  for kind, p in pairs(items) do
    if not kinds[kind] and (p.src[1] or auctionPrice(p.item)) then more[#more + 1] = kind end
  end
  table.sort(more)
  for _, kind in ipairs(more) do
    if not taken[items[kind].item] then add(kind) end -- (one item, two kinds: one pet)
  end
  table.sort(out, byName)
  return out, not open and not kept.pets
end

-- One list view (writs, pets, mounts) -----------------------------------------------------------------------------------------
local ROW_H, LEFT, NAV_ROWS = 34, 182, 13
local X = { state = 14, name = 150, level = 420, where = 480, action = 712, petWhere = 372, price = 616 }
local VIEWS = {
  { key = "books", label = N"Library Books" },
  { key = "writs", label = N"Writs", emblem = "emblem_professions", read = CO.Writs, got = N"Delivered",
    none = N"The list of writs could not be read." },
  { key = "pets", label = N"Pets", emblem = "emblem_pets", read = CO.Pets, got = N"Collected", none = N"The game has no list of pets here yet." },
  { key = "mounts", label = N"Mounts", emblem = "emblem_armory", read = CO.Mounts, got = N"Collected", none = N"The game has no list of mounts here yet." },
}
CO.VIEWS = VIEWS
local VIEW_ICON = { books = "Interface\\Icons\\INV_Misc_Book_11", writs = "Interface\\Icons\\INV_Scroll_05",
  pets = "Interface\\Icons\\INV_Box_PetCarrier_01", mounts = "Interface\\Icons\\Ability_Mount_RidingHorse" }
-- the four views at the top of every view's side list (2026-12-31, user: "go back to sidebar for ... collections"); returns the next y
CO.viewButtons = {}
function CO.ViewEntries(nav, y)
  for _, view in ipairs(VIEWS) do
    local b; b, y = UI.NavEntry(nav, y, L[view.label], VIEW_ICON[view.key], 24)
    b._noSearch, b.view = true, view.key
    b:SetScript("OnClick", function() CO.Show(view.key) end)
    CO.viewButtons[#CO.viewButtons + 1] = b
    if CO._page then CO._page.tabs[view.key] = b end
  end
  return UI.NavSeparator(nav, y)
end
local COUNT = { books = function() local done = FLT:GetCounts(); return done, #FLT.BOOKS end }

local function rowTip(self)
  local e = self.e
  if not e then return end
  local w = e.w
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if w then
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(w.item) else GameTooltip:AddLine(e.name, 1, 0.82, 0.2) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(string.format(L["Craftsman's Writ, from level %d"], w.req), 1, 0.82, 0.2)
    GameTooltip:AddLine(string.format(L["Bring it with its writ to %s, %s"], e.npc, e.zone), 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine(L["Each writ can be delivered only once."], 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(L["Click: open the recipe"], 0.4, 0.8, 1)
  else
    GameTooltip:AddLine(e.name, 1, 0.82, 0.2)
    if e.itemName then GameTooltip:AddLine(FLT.ItemName and FLT.ItemName(e.item, e.itemName) or e.itemName, 0.9, 0.9, 0.9) end
    for _, s in ipairs(e.src or {}) do
      local who, zone = sourceText(s)
      GameTooltip:AddDoubleLine(L[SOURCE[s.t]] .. ": " .. who, zone, 0.9, 0.9, 0.9, 0.7, 0.7, 0.7)
    end
    if not e.src and e.where ~= "" then GameTooltip:AddLine((e.where:gsub("  \194\183  ", "\n")), 0.9, 0.9, 0.9, true) end
    if e.price then
      local left, right = FLT.Ess.Auction.TipLine(e.item)
      if left then GameTooltip:AddDoubleLine(left, right, 1, 0.82, 0.2, 1, 1, 1) end
    end
    if e.text then GameTooltip:AddLine(e.text, 0.7, 0.66, 0.55, true) end
  end
  GameTooltip:Show()
end
local function rowClick(self)
  local w = self.e and self.e.w
  if not w then return end
  for _, r in ipairs(FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[w.prof] or {}) do
    if r.i == w.item then
      UI.PrepareWindow("professions", function()
        FLT:OpenPanel("professions"); UI.EnsurePanel("professions")
        if FLT.ShowRecipeInProfessions then FLT.ShowRecipeInProfessions(w.prof, r.s) end
      end)
      return
    end
  end
end

local function createList(page, view)
  local isWrit, isPet = view.key == "writs", view.key == "pets"
  local f = CreateFrame("Frame", nil, page); f:SetPoint("TOPLEFT", 0, -40); f:SetPoint("BOTTOMRIGHT")
  local W = UI.CONTENT_W - 174
  local st = { show = "all", group = nil, text = "" }
  f.state = st
  local nav, ny = UI.SideNav(f, 0)
  ny = CO.ViewEntries(nav, ny)
  local entries = {}
  local function entry(i, y)
    local b = entries[i]
    if not b then
      b = UI.NavButton(nav, "", UI.NAV.entryW, 25)
      b.count = FLT.NewFS(b, nil, "OVERLAY", "GameFontDisableSmall"); b.count:SetPoint("RIGHT", -5, 0)
      b._label:SetPoint("RIGHT", b.count, "LEFT", -4, 0); b._label:SetWordWrap(false)
      b:SetScript("OnClick", function(self)
        if self.show then st.show = self.show else st.group = st.group ~= self.group and self.group or nil end
        f.sf:SetVerticalScroll(0); f:Draw()
      end)
      entries[i] = b
    end
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", UI.NAV.entryX, y); b:Show()
    return b
  end
  UI.NavSeparator(nav, ny - (isPet and 4 or 3) * 27)

  local cols = { { x = X.state - 6, w = 110, text = L["Status"] }, { x = X.name - 4, w = 260, text = L[isWrit and N"Item to deliver" or N"Name"] } }
  if isWrit then
    cols[3] = { x = X.level, w = 50, text = L["Level"] }; cols[4] = { x = X.where, w = 220, text = L["Deliver to"] }
    cols[5] = { x = X.action, w = 92, text = L["Actions"], justify = "CENTER" }
  elseif isPet then
    cols[2].w = X.petWhere - X.name; cols[3] = { x = X.petWhere, w = X.price - X.petWhere, text = L["Where from"] }
    cols[4] = { x = X.price, w = X.action - X.price, text = L["Auction"] }; cols[5] = { x = X.action, w = 92, text = L["Actions"], justify = "CENTER" }
  else cols[3] = { x = X.level, w = 380, text = L["Where from"] } end
  local head = UI.ColumnHeader(f, cols, W, 0); head:ClearAllPoints(); head:SetPoint("TOPLEFT", LEFT, 0)
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", LEFT, -30); sf:SetPoint("BOTTOMRIGHT", -8, 4); UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, ROW_H * 3) end
  f.sf = sf
  local child = CreateFrame("Frame", nil, sf); child:SetSize(W, 1); sf:SetScrollChild(child)
  local empty = UI.NewText(f, "GameFontDisable", 560); empty:SetPoint("TOPLEFT", LEFT + 16, -46)

  local rows, list, all, partly = {}, {}, {}, false
  f.rows = rows
  local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, child); r:SetSize(W, ROW_H); UI.QuietRow(r)
    r.mark = UI.Mark(r, 14, "ring"); r.mark:SetPoint("LEFT", X.state - 1, 0)
    r.status = UI.NewLine(r, "GameFontNormalSmall", 112); r.status:SetPoint("LEFT", X.state + 18, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", X.name, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = UI.NewLine(r, "GameFontHighlight", isPet and 186 or 232, { 0.95, 0.93, 0.88 }); r.name:SetPoint("LEFT", X.name + 32, 0)
    r.where = UI.NewLine(r, "GameFontHighlightSmall", isWrit and 224 or isPet and X.price - X.petWhere - 12 or 380, { 0.90, 0.88, 0.84 })
    r.where:SetPoint("LEFT", (isWrit and X.where or isPet and X.petWhere or X.level) + 10, 0)
    if isPet then r.price = UI.NewLine(r, "GameFontHighlightSmall", X.action - X.price - 12, { 0.90, 0.88, 0.84 }); r.price:SetPoint("LEFT", X.price + 10, 0) end
    if isWrit then
      r.level = UI.NewLine(r, "GameFontHighlightSmall", 40, { 0.90, 0.88, 0.84 }); r.level:SetPoint("LEFT", X.level + 10, 0)
      r:SetScript("OnClick", rowClick)
    end
    if isWrit or isPet then
      r.map = UI.GoldButton(r, L["Map"], 74, 22, UI.ASSET_ROOT .. "icon_map", 12); r.map:SetPoint("CENTER", r, "LEFT", X.action + 46, 0)
      r.map:SetScript("OnClick", function()
        local e = r.e
        local s, who, zone = e.w or e.spot, e.npc, e.zone
        if e.spot then who, zone = sourceText(s) end
        FLT:ShowOnMap({ mapID = s.map, zone = zone, x = s.x, y = s.y, name = who })
      end)
    end
    r:SetScript("OnEnter", rowTip); r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
  end
  -- only the rows in view are frames
  local function drawRows()
    local first = math.max(0, math.floor((sf:GetVerticalScroll() or 0) / ROW_H))
    local n = math.ceil(math.max(200, sf:GetHeight() or 0) / ROW_H) + 1
    for i = 1, math.max(n, #rows) do
      local e = i <= n and list[first + i]
      if e then
        local r, s = row(i), STATE[e.state]
        r.e = e
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(first + i - 1) * ROW_H)
        r.mark:SetKind(s[3]); r.mark:SetColor(unpack(s[2]))
        r.status:SetText(L[s[1]]); r.status:SetTextColor(FLT.TextC(unpack(s[2])))
        r.icon:SetTexture(e.icon or QUESTION); r.icon:SetDesaturated(not isWrit and not e.got)
        r.name:SetText(e.name); r.where:SetText(e.where)
        if r.level then r.level:SetText(e.w.req) end
        if r.price then r.price:SetText(e.price and FLT.Ess.Auction.Money(e.price) or ""); r.map:SetShown(e.spot ~= nil) end
        r:Show()
      elseif rows[i] then rows[i]:Hide(); rows[i].e = nil end
    end
  end
  sf:HookScript("OnVerticalScroll", drawRows); sf:HookScript("OnSizeChanged", drawRows)

  function f:Draw()
    local groups, names, got, sold = {}, {}, 0, 0
    for _, e in ipairs(all) do
      if e.price then sold = sold + 1 end
      local g = groups[e.group]
      if not g then g = { 0, 0 }; groups[e.group] = g; names[#names + 1] = e.group end
      g[2] = g[2] + 1
      if e.got then g[1] = g[1] + 1; got = got + 1 end
    end
    if st.group and not groups[st.group] then st.group = nil end
    -- by name; more groups than there is room for: the largest ones
    if #names > NAV_ROWS then
      table.sort(names, function(a, b) if groups[a][2] ~= groups[b][2] then return groups[a][2] > groups[b][2] end return a < b end)
      for i = #names, NAV_ROWS + 1, -1 do names[i] = nil end
    end
    table.sort(names)
    local n, y = 0, ny
    for _, s in ipairs({ { "all", L["All"], #all }, { "got", L[view.got], got }, { "missing", L["Missing"], #all - got },
      isPet and { "sold", L["Auction price"], sold } or nil }) do
      n = n + 1
      local b = entry(n, y); b.show, b.group = s[1], nil; b._label:SetText(s[2]); b.count:SetText(s[3]); b:SetActive(st.show == s[1]); y = y - 27
    end
    y = y - 11
    for _, name in ipairs(names) do
      n = n + 1
      local g = groups[name]
      local b = entry(n, y); b.show, b.group = nil, name; b._label:SetText(name); b.count:SetText(g[1] .. "/" .. g[2]); b:SetActive(st.group == name); y = y - 27
    end
    for i = n + 1, #entries do entries[i]:Hide() end
    list = {}
    for _, e in ipairs(all) do
      if (st.show == "all" or st.show == "sold" and e.price or st.show ~= "sold" and (st.show == "got") == e.got) and (not st.group or e.group == st.group)
        and (st.text == "" or (e.name .. " " .. e.where .. " " .. e.group .. " " .. (e.itemName or "")):lower():find(st.text, 1, true)) then list[#list + 1] = e end
    end
    f.list = list
    child:SetHeight(math.max(1, #list * ROW_H))
    local most = math.max(0, #list * ROW_H - (sf:GetHeight() or 0))
    if (sf:GetVerticalScroll() or 0) > most then sf:SetVerticalScroll(most) end
    empty:SetShown(#list == 0)
    empty:SetText(#all == 0 and L[view.none] or L["Nothing matches the search."])
    f.note:SetShown(partly)
    drawRows()
  end
  f.note = UI.NewLine(f, "GameFontHighlightSmall", nil, { 0.92, 0.58, 0.28 }); f.note:SetPoint("BOTTOMLEFT", LEFT + 4, 4)
  f.note:SetText(L["The game's pet journal is filtered: a few pets may be missing here. Clear its filters once to see them all."])
  function f:Refresh()
    all, partly = view.read(); partly = partly and #all > 0 or false
    f.all = all
    f:Draw()
  end
  f:Hide()
  return f
end

-- The page -------------------------------------------------------------------------------------------------------------------
local function createPanel(parent)
  local page = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(page, parent)
  page.views, page.tabs = {}, {}
  CO._page = page
  local box = FLT.SkinBlizz(CreateFrame("EditBox", nil, page, "InputBoxTemplate"))
  box:SetSize(190, 20); box:SetPoint("TOPRIGHT", -46, -10); box:SetAutoFocus(false)
  local hint = FLT.NewFS(box, nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("LEFT", 4, 0); hint:SetText(L["Search..."])
  box:SetScript("OnTextChanged", function(self)
    local t = (self:GetText() or ""):lower(); hint:SetShown(t == "")
    local v = page.views[CO.tab]
    if v and v.state and v.state.text ~= t then v.state.text = t; v.sf:SetVerticalScroll(0); v:Draw() end
  end)
  box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  page.box = box

  local function get(view)
    local v = page.views[view.key]
    if v then return v end
    if view.key == "books" then
      v = CO.CreateBooks(page)
      v:ClearAllPoints(); v:SetPoint("TOPLEFT", 0, 34); v:SetPoint("BOTTOMRIGHT") -- (its own content starts 74 lower)
    else v = createList(page, view) end
    page.views[view.key] = v
    return v
  end
  -- have / all in the views' names (every side list has them); a view not opened yet is counted too
  local function paintTabs()
    local text = {}
    for _, view in ipairs(VIEWS) do
      local v, got, n = page.views[view.key], 0, 0
      if COUNT[view.key] then got, n = COUNT[view.key]()
      else
        local list = v and v.all or view.read()
        n = #list
        for _, e in ipairs(list) do if e.got then got = got + 1 end end
      end
      text[view.key] = L[view.label] .. (n > 0 and ("  " .. got .. "/" .. n) or "")
    end
    for _, b in ipairs(CO.viewButtons) do b._label:SetText(text[b.view]); b:SetActive(b.view == CO.tab) end
  end
  function page:Refresh()
    for _, view in ipairs(VIEWS) do
      if view.key == CO.tab then
        local v = get(view)
        v:Refresh(); v:Show()
        box:SetShown(v.state ~= nil)
        if v.state and (box:GetText() or ""):lower() ~= v.state.text then box:SetText(v.state.text) end
      elseif page.views[view.key] then page.views[view.key]:Hide() end
    end
    paintTabs()
  end
  local due = false
  local function changed()
    if due or not page:IsVisible() then return end
    due = true
    C_Timer.After(0.5, function() due = false; if page:IsVisible() then FLT.SafeCall("Collections", page.Refresh, page) end end)
  end
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "NEW_PET_ADDED", "PET_JOURNAL_LIST_UPDATE", "NEW_MOUNT_ADDED", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "BAG_UPDATE_DELAYED" }) do pcall(ev.RegisterEvent, ev, e) end
  ev:SetScript("OnEvent", changed)
  if FLT.Who and FLT.Who.OnChange then FLT.Who.OnChange(changed) end
  if FLT.Ess.Auction and FLT.Ess.Auction.OnUpdate then FLT.Ess.Auction.OnUpdate(changed) end
  CO._page = page
  page:Hide()
  return page
end
-- a tab of the page (books, writs, pets, mounts); the page is open or opens next
function CO.Show(key)
  CO.tab = key
  if CO._page then CO._page:Refresh() end
end
-- from the world map and the search: the book in its tab (the page is open)
function UI.ShowBook(book) CO.Show("books"); if CO.ShowBook then CO.ShowBook(book) end end

UI.RegisterPanel({ key = "books", label = N"Collections", order = 6, tabWidth = 132, create = createPanel })
