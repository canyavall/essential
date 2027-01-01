-- Essential: the Mobs tab. Every mob you killed or looted (Ess/Mobs.lua): times killed, corpses looted, drop rates
-- with their auction value, zones and levels, with its 3D model when the game has it.
-- Search: a name, zone or dropped item; a number filter on kills (">10", "<5"). Sort: kills, name, last kill, value.
local _, FLT = ..., Essential
local UI = FLT.UI
local MB = FLT.Ess.Mobs
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local C = FLT.Ess.COLORS

local MUI = {}
FLT.Ess.MobsUI = MUI

local function money(c) return FLT.Ess.Money(c) end -- (core: also with the Auction module off)
local function itemName(id)
  return MB.DB().names[id] or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
end
local function mobName(id, n) return n.name or string.format(L["NPC %d"], id) end
local function levels(n)
  if not n.lo then return "" end
  return n.lo == n.hi and tostring(n.lo) or (n.lo .. "-" .. n.hi)
end
-- the zone with the most kills
local function mainZone(n)
  local best, bn
  for z, c in pairs(n.zones or {}) do if not bn or c > bn then best, bn = z, c end end
  return best
end
-- what one looted corpse gives on average, worth the same as on the Farming tab (FLT.Ess.LootValue). Farming's own record of the
-- mob is taken when it saw as many corpses (id): it also knows the coin and the stack sizes. Else the drop rates here.
function MUI.PerCorpse(n, id)
  local G, F = FLT.Ess.Gather, FLT.Ess.Farm
  local m = id and G and F and G.DB().mobs[id]
  if m and m.l > 0 and m.l >= (n.l or 0) then return (select(2, F.MobPay(m))) end
  if not n.l or n.l == 0 then return 0 end
  return (select(2, FLT.Ess.LootValue(n.items, 0, n.l)))
end

-- the NPC IDs matching the search text, sorted: list
function MUI.Matches(text, sort)
  text = (text or ""):lower()
  local op, num = text:match("^%s*([<>]=?)%s*(%d+)%s*$")
  num = tonumber(num)
  local out = {}
  for id, n in pairs(MB.DB().npcs) do
    local hit
    if op then
      hit = (op == ">" and n.k > num) or (op == ">=" and n.k >= num) or (op == "<" and n.k < num) or (op == "<=" and n.k <= num)
    elseif text == "" then hit = true
    else
      hit = mobName(id, n):lower():find(text, 1, true) ~= nil or tostring(id) == text
      if not hit then for z in pairs(n.zones or {}) do if z:lower():find(text, 1, true) then hit = true; break end end end
      if not hit then for item in pairs(n.items) do if itemName(item):lower():find(text, 1, true) then hit = true; break end end end
    end
    if hit then out[#out + 1] = id end
  end
  local db = MB.DB().npcs
  local key = {
    kills = function(id) return -db[id].k end,
    recent = function(id) return -(db[id].t or 0) end,
    value = function(id) return -MUI.PerCorpse(db[id], id) end,
  }
  local f = key[sort]
  local names = {}
  for _, id in ipairs(out) do names[id] = mobName(id, db[id]):lower() end
  table.sort(out, function(a, b)
    if f then local x, y = f(a), f(b); if x ~= y then return x < y end end
    if names[a] ~= names[b] then return names[a] < names[b] end
    return a < b
  end)
  return out
end

-- the matches grouped by their main zone, zones by kills (most first), mobs in the order they came:
-- { { zone, kills, ids = { npcID ... } } }
function MUI.ByZone(ids)
  local db, out, by = MB.DB().npcs, {}, {}
  for _, id in ipairs(ids) do
    local z = mainZone(db[id]) or L["Unknown zone"]
    local g = by[z]
    if not g then g = { zone = z, kills = 0, ids = {} }; by[z] = g; out[#out + 1] = g end
    g.ids[#g.ids + 1] = id
    g.kills = g.kills + db[id].k
  end
  table.sort(out, function(a, b) if a.kills ~= b.kills then return a.kills > b.kills end return a.zone < b.zone end)
  return out
end

local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local state = { text = "", sort = "kills", selected = nil, open = {}, found = {} } -- open / found: zones folded or unfolded by hand (found: while searching)

  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Name, zone, drop, or >10 kills..."],
    onSearch = function(t) state.text, state.found = t, {}; if panel.Refresh then panel:Refresh() end end })
  panel.box = head.box
  head:Set("Interface\\Icons\\Ability_Hunter_Pet_Wolf", L["Mobs"],
    L["Mobs you killed and looted: kills, drop rates and what a corpse is worth."])

  local SORTS = { { "kills", N"Most killed" }, { "name", N"Name" }, { "recent", N"Last killed" }, { "value", N"Value" } }
  local sortBtns, prev = {}, nil
  for _, s in ipairs(SORTS) do
    local b = UI.GoldButton(panel, L[s[2]], 100, 22)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 8, -62) end
    b:SetScript("OnClick", function() state.sort = s[1]; panel:Refresh() end)
    sortBtns[s[1]], prev = b, b
  end
  -- group by (2026-12-17, user: "mobs page, can you add by zone?"), apart on the right like the Quests tab; saved in mobsTab.zones
  local grpBtn = {}
  local zoneB = UI.GoldButton(panel, L["Zone"], 64, 22); zoneB:SetPoint("TOPRIGHT", -24, -62)
  local noneB = UI.GoldButton(panel, L["None"], 64, 22); noneB:SetPoint("RIGHT", zoneB, "LEFT", -4, 0)
  local gLabel = FLT.NewFS(panel, nil, "OVERLAY", "GameFontNormalSmall"); gLabel:SetPoint("RIGHT", noneB, "LEFT", -8, 0)
  gLabel:SetText(L["Group by"]); gLabel:SetTextColor(FLT.TextC(C.GREY[1], C.GREY[2], C.GREY[3]))
  grpBtn[true], grpBtn[false] = zoneB, noneB
  for on, b in pairs(grpBtn) do
    b:SetScript("OnClick", function() FLT.Ess.Sub("mobsTab", {}).zones = on or nil; panel:Refresh() end)
  end
  local info = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("LEFT", prev, "RIGHT", 10, 0)
  info:SetTextColor(FLT.TextC(C.GREY[1], C.GREY[2], C.GREY[3]))

  local P
  local model = CreateFrame("PlayerModel", nil, panel)
  model:SetSize(160, 160)
  model:Hide()

  local function render(id)
    P.reset()
    local n = id and MB.DB().npcs[id]
    model:Hide()
    if not n then P.text(L["Select a mob on the left."], nil, C.GREY); P.finish(); return end
    if model.SetCreature and pcall(model.SetCreature, model, id) then
      if model.SetPortraitZoom then pcall(model.SetPortraitZoom, model, 0.6) end
      model:Show()
    end
    local sub = {}
    if n.lo then sub[#sub + 1] = string.format(L["Level %s"], levels(n)) end
    if n.t then sub[#sub + 1] = string.format(L["last killed %s"], FLT.Ess.Ago(n.t)) end
    sub[#sub + 1] = "NPC " .. id
    P.title(mobName(id, n), table.concat(sub, "  ·  "))
    local v = MUI.PerCorpse(n, id)
    local kinds = 0
    for _ in pairs(n.items) do kinds = kinds + 1 end
    P.stats({ { L["Killed"], tostring(n.k) }, { L["Looted"], tostring(n.l) }, { L["Different drops"], tostring(kinds) },
      { L["Per corpse"], v > 0 and money(v) or "-" } })
    if model:IsShown() then
      P.heading(L["Appearance"])
      local parent, _, top = P.slot(170)
      model:SetParent(parent)
      model:ClearAllPoints(); model:SetPoint("TOP", parent, "TOP", 0, top - 4)
      model:SetFrameLevel((parent:GetFrameLevel() or 0) + 3)
    end
    if n.l > 0 then
      P.heading(L["Drops"])
      local ids = {}
      for item in pairs(n.items) do ids[#ids + 1] = item end
      table.sort(ids, function(a, b) if n.items[a] ~= n.items[b] then return n.items[a] > n.items[b] end return a < b end)
      for _, item in ipairs(ids) do
        local p = FLT.Ess.Worth(item)
        P.link(MB.Percent(n.items[item] * 100 / n.l) .. "  " .. itemName(item)
          .. string.format("  |cff9a968c(%d)|r", n.items[item]) .. (p and ("  |cff9a968c" .. money(p) .. "|r") or ""),
          function() FLT.Ess.DropsUI.Open(item) end, -- who else drops it
          function(tt) if tt.SetItemByID then tt:SetItemByID(item) end end)
      end
    end
    local zones = {}
    for z, c in pairs(n.zones or {}) do zones[#zones + 1] = { z, c } end
    if #zones > 0 then
      table.sort(zones, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
      P.heading(L["Zones"])
      for _, z in ipairs(zones) do P.text(z[2] > 0 and (z[2] .. " x " .. z[1]) or z[1]) end
    end
    P.finish()
  end

  P = FLT.Ess.NewPane(panel, { top = -92, fold = true, onRow = function(r)
    state.selected = r.key; P.markSelected(r.key); render(r.key)
  end })

  -- is a zone open? By hand, else: all while searching, else the zone you are in (as in the Quests tab)
  local function hand() return state.text ~= "" and state.found or state.open end
  local function isOpen(z)
    local v = hand()[z]
    if v ~= nil then return v end
    return state.text ~= "" or (GetRealZoneText ~= nil and z == GetRealZoneText())
  end
  local KILL_C, VALUE_C = { 0.79, 0.64, 0.15 }, { 0.92, 0.90, 0.86 }

  -- listOnly: a zone was folded, the detail stays as it is
  function panel:Refresh(listOnly)
    for k, b in pairs(sortBtns) do if b.SetActive then b:SetActive(state.sort == k) end end
    local byZone = FLT.Ess.Sub("mobsTab", {}).zones == true
    for on, b in pairs(grpBtn) do if b.SetActive then b:SetActive(on == byZone) end end
    local ids = MUI.Matches(state.text, state.sort)
    local db, total = MB.DB().npcs, 0
    for _, nn in pairs(db) do total = total + nn.k end
    info:SetText(string.format(L["%d mobs  ·  %d kills"], #ids, total))
    local F = P.fold
    F.clear()
    P.showBar(byZone)
    local function mobRow(id, inZone)
      F.add(FLT.Ess.FOLD_ROW, function(r)
        local m = db[id]
        if not m then return end
        r.key = id
        r.name:SetText(mobName(id, m)); r.name:SetTextColor(FLT.TextC(0.95, 0.93, 0.88))
        r.tag:Set(string.format(L["%d kills"], m.k), KILL_C, 0.22)
        local v = MUI.PerCorpse(m, id)
        r.state:Set(v > 0 and money(v) or nil, VALUE_C, 0.12)
        local sub = {}
        if m.lo then sub[1] = string.format(L["Level %s"], levels(m)) end
        local z = not inZone and mainZone(m)
        if z then sub[#sub + 1] = z end
        if #sub == 0 then sub[1] = "NPC " .. id end
        r.sub:SetText(table.concat(sub, "  ·  ")); r.sub:SetTextColor(FLT.TextC(0.66, 0.64, 0.60))
        r:Indent(14)
      end, inZone and 14 or 0)
    end
    local first
    if byZone then
      local groups, anyOpen = MUI.ByZone(ids), false
      for _, g in ipairs(groups) do
        local open = isOpen(g.zone)
        anyOpen = anyOpen or open
        F.addHead(g.zone, open, nil, nil, function() hand()[g.zone] = not open; panel:Refresh(true) end, g.ids,
          string.format(L["%d mobs  ·  %d kills"], #g.ids, g.kills))
        if open then for _, id in ipairs(g.ids) do mobRow(id, true) end end
      end
      P.bar.text:SetText(string.format(L["%d zones"], #groups))
      P.bar.all:SetLabel(anyOpen and L["Collapse all"] or L["Expand all"])
      P.bar.all:SetScript("OnClick", function()
        for _, g in ipairs(groups) do hand()[g.zone] = not anyOpen end
        panel:Refresh(true)
      end)
      first = groups[1] and groups[1].ids[1]
    else
      for _, id in ipairs(ids) do mobRow(id) end
      first = ids[1]
    end
    P.empty:SetText(state.text ~= "" and L["Nothing matches the search."] or L["No mobs yet. Kill and loot something."])
    local before, valid = state.selected, false
    for _, id in ipairs(ids) do if id == before then valid = true; break end end
    if not valid then state.selected = first end
    P.selected = state.selected
    F.show()
    if not (listOnly and before == state.selected) then render(state.selected) end
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)

  MUI._panel, MUI._state = panel, state
  -- (tests) the list as text, a mob its ID; fold a zone
  MUI._list = function() return P.fold.asText("key") end
  MUI._fold = P.fold.toggle
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essmobs", glyph = "Interface\\Icons\\Ability_Hunter_Pet_Wolf", label = N"Mobs", order = 13, tabWidth = 80, create = createPanel })

function MUI.Open(text)
  FLT:OpenPanel("essmobs")
  if MUI._panel and text then
    if MUI._panel.box then MUI._panel.box:SetText(text) end -- (shows what the list is filtered by)
    MUI._state.text = text; MUI._panel:Refresh()
  end
end
