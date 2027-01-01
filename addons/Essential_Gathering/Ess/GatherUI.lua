-- Essential: the Farming tab (until 2026-12-23 Gathering). Sessions (what one farming run of kills and gathers gave and its gold per
-- hour), zones (gold per hour, to pick where to farm, with the known nodes and Forever Fishing's catches as history), creatures
-- (which ones paid best per kill) and totals per herb, vein and fishing. What things are worth: Ess/Farm.lua.
local _, FLT = ..., Essential
local UI = FLT.UI
local G, F = FLT.Ess.Gather, FLT.Ess.Farm
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local C = FLT.Ess.COLORS

local GUI = {}
FLT.Ess.GatherUI = GUI
local KIND_LABEL = { herb = N"Herbs", mine = N"Mining", fish = N"Fishing" }
local KIND_ORDER = { "herb", "mine", "fish" }

local function money(c) return FLT.Ess.Money(c) end -- (core: also with the Auction module off)
local function dur(secs)
  secs = math.floor(secs)
  if secs < 3600 then return string.format(L["%d min"], math.max(1, math.floor(secs / 60))) end
  return string.format(L["%d h %02d min"], math.floor(secs / 3600), math.floor(secs % 3600 / 60))
end
local function itemName(id)
  local it = G.DB().items[id]
  return (it and it.name) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
end
local function sorted(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    if t[a] ~= t[b] then return t[a] > t[b] end
    return tostring(a) < tostring(b)
  end)
  return keys
end
local function kindsText(counts)
  local parts = {}
  for _, k in ipairs(KIND_ORDER) do
    if counts[k] and counts[k] > 0 then parts[#parts + 1] = L[KIND_LABEL[k]] .. " " .. counts[k] end
  end
  return table.concat(parts, "  ·  ")
end
function GUI.PerHour(n, secs) return secs > 0 and n * 3600 / secs or nil end

-- zone rows: { zone, n = gathers, kills, secs, value, kinds = { [kind] = { n, secs } } }. Time and value are those of the kept sessions
function GUI.Zones()
  local out = {}
  local function row(zone)
    local z = out[zone]
    if not z then z = { zone = zone, n = 0, kills = 0, secs = 0, value = 0, kinds = {} }; out[zone] = z end
    return z
  end
  for zone, kinds in pairs(G.DB().zones) do
    local z = row(zone)
    z.kinds = kinds
    for _, k in pairs(kinds) do z.n = z.n + k.n end
  end
  for _, s in ipairs(G.DB().sessions) do
    local v, secs = F.Session(s).value, G.Duration(s)
    if s.zone then
      local z = row(s.zone)
      z.value, z.secs, z.kills = z.value + v, z.secs + secs, z.kills + (s.kills or 0)
    else -- (older sessions could go over several zones: by the gathers in each)
      for zone, n in pairs(s.zones) do
        if s.n > 0 then local z = row(zone); z.value, z.secs = z.value + v * n / s.n, z.secs + secs * n / s.n end
      end
    end
  end
  return out
end
-- a zone's or session's gold per hour as text; a zone with less than MIN_SECS of farming says little and is ranked last
GUI.MIN_SECS, GUI.MIN_KILLS = 10 * 60, 5
local function perHour(z) return z.secs > 0 and z.value * 3600 / z.secs or 0 end

-- an item row: "12 x Peacebloom (5 nodes)  1g 20s"
local function nodesText(n) return n and n > 0 and (" |cffc8b27a(" .. (n == 1 and L["1 node"] or string.format(L["%d nodes"], n)) .. ")|r") or "" end
local function itemLine(P, id, q, nodes)
  local one = F.Worth(id)
  P.link(q .. " x " .. itemName(id) .. nodesText(nodes) .. (one and ("  |cff9a968c" .. money(one * q) .. "|r") or ""), nil,
    function(tt) if tt.SetItemByID then tt:SetItemByID(id) end end)
end
-- the items of sum (F.Sum with its list) under a heading per category
local function categories(P, sum, per)
  for _, cat in ipairs(F.CATS) do
    local c = sum.cats[cat]
    if c then
      P.heading(L[FLT.Ess.GatherTracker.CAT[cat].label] .. "  |cff9a968c" .. money(c.v) .. "|r")
      for _, it in ipairs(c.items) do itemLine(P, it.id, it.q, per and per[it.id]) end
    end
  end
end

local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local state = { mode = "sessions", text = "", selected = nil }

  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Zone, creature, herb or vein..."],
    onSearch = function(t) state.text = t; if panel.Refresh then panel:Refresh() end end })
  head:Set("Interface\\Icons\\INV_Misc_Coin_02", L["Farming"],
    L["What you killed and gathered: per session, per zone and per creature, valued at what it really brings."])

  local bSessions = UI.GoldButton(panel, L["Sessions"], 100, 22); bSessions:SetPoint("TOPLEFT", 8, -62)
  local bZones = UI.GoldButton(panel, L["Zones"], 100, 22); bZones:SetPoint("LEFT", bSessions, "RIGHT", 6, 0)
  local bMobs = UI.GoldButton(panel, L["Creatures"], 100, 22); bMobs:SetPoint("LEFT", bZones, "RIGHT", 6, 0)
  local bTotals = UI.GoldButton(panel, L["Nodes"], 100, 22); bTotals:SetPoint("LEFT", bMobs, "RIGHT", 6, 0)
  -- Stop session: only while one is running (user 21.12.: "give the option to stop the session")
  local bNew = UI.GoldButton(panel, L["Stop session"], 120, 22); bNew:SetPoint("LEFT", bTotals, "RIGHT", 16, 0)
  local running = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall")
  running:SetPoint("LEFT", bNew, "RIGHT", 10, 0); running:SetTextColor(0.4, 1, 0.4)
  local info = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -30, -46)
  info:SetTextColor(FLT.TextC(C.GREY[1], C.GREY[2], C.GREY[3]))
  bNew:SetScript("OnClick", function() G.EndSession(); state.mode, state.selected = "sessions", nil; panel:Refresh() end)
  bNew:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine(L["Stop session"])
    GameTooltip:AddLine(string.format(L["Ends the running session now; your next gather or your next kills start a new one. Sessions also end by themselves after %d minutes without either."], G.IDLE / 60), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  bNew:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- from which price on an item is shown as valuable
  local LIMITS = { 1000, 2500, 5000, 10000, 20000, 50000, 100000 }
  local bLimit = UI.GoldButton(panel, "", 150, 22); bLimit:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -30, -62)
  local function limitText() return string.format(L["Valuable from %s"], money(F.Settings().valuable)) end
  bLimit:SetScript("OnClick", function(self)
    local opts = {}
    for i, c in ipairs(LIMITS) do opts[i] = { key = c, label = money(c) } end
    UI.OpenDropDown(self, opts, F.Settings().valuable, function(c) F.Settings().valuable = c; G.Changed() end, 150)
  end)
  bLimit:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:AddLine(L["Valuable"], 1, 0.82, 0.2)
    GameTooltip:AddLine(L["Items worth at least this much each, and all rare and better ones, are listed as valuable. Grey items never are."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  bLimit:SetScript("OnLeave", function() GameTooltip:Hide() end)

  local P
  local KIND_ICON = { herb = "Interface\\Icons\\INV_Misc_Flower_02", mine = "Interface\\Icons\\INV_Pick_02",
    fish = "Interface\\Icons\\INV_Fishingpole_02" }
  local KILL_ICON = "Interface\\Icons\\INV_Sword_04"
  local function mainKind(counts)
    local best, bn
    for k, c in pairs(counts or {}) do if not bn or c > bn then best, bn = k, c end end
    return best
  end
  -- a session's zone; older sessions (no zone saved): where most of its gathers were
  local function sessionZone(s) return s.zone or mainKind(s.zones) or "?" end
  local function countLines(t)
    for _, k in ipairs(sorted(t)) do P.text(t[k] .. " x " .. k) end
  end
  local function renderSession(i)
    P.reset()
    local s = G.DB().sessions[i]
    if not s then P.text(L["Select a session on the left."], nil, C.GREY); P.finish(); return end
    local secs = G.Duration(s)
    local sum = F.Session(s, true)
    local counts = FLT.Ess.GatherTracker.CountText(s.kills or 0, s.n)
    P.title(sessionZone(s), date("%d.%m. %H:%M", s.start) .. " - " .. date("%H:%M", s.last) .. "  ·  " .. counts,
      (s.kills or 0) > s.n and KILL_ICON or KIND_ICON[mainKind(s.kinds)])
    P.stats({ { L["Duration"], dur(secs) }, { L["Value"], money(sum.value) }, { L["Gold per hour"], money(sum.value * 3600 / secs) },
      { L["Sure"], money(sum.coin + sum.sure) }, { L["If it sells"], money(sum.hoped) } })
    P.text(L["Sure: coin and what a vendor pays. If it sells: auction house prices less its cut."], "GameFontHighlightSmall", C.GREY)
    if sum.missing > 0 then P.text(string.format(L["%d items without a price are not counted in the value."], sum.missing), "GameFontHighlightSmall", C.GREY) end
    if sum.coin > 0 then P.text(L["Coin"] .. ": " .. money(sum.coin)) end
    -- each item with the nodes it came from ("7 x Dreamfoil (3 nodes)"); nodes no item stands for follow
    local per, rest = G.NodeCounts(s)
    categories(P, sum, per)
    if #rest > 0 then
      P.heading(L["Nodes"])
      for _, nd in ipairs(rest) do P.text(nd.name .. nodesText(nd.n), nil, C.GREY) end
    end
    if next(s.mobs or {}) then
      P.heading(L["Creatures"])
      for _, id in ipairs(sorted(s.mobs)) do
        P.link(s.mobs[id] .. " x " .. F.MobName(id), function() state.mode, state.selected = "mobs", id; panel:Refresh() end)
      end
    end
    P.finish()
  end

  local function renderZone(zone)
    P.reset()
    local z = GUI.Zones()[zone]
    local known, fished = G.KnownNodes()[zone], G.FishingHistory()[zone]
    if not (z or known or fished) then P.text(L["Select a zone on the left."], nil, C.GREY); P.finish(); return end
    P.title(zone, z and kindsText((function() local c = {} for k, zk in pairs(z.kinds) do c[k] = zk.n end return c end)()) or L["Not farmed yet"],
      "Interface\\Icons\\INV_Misc_Map_01")
    if z then
      P.stats({ { L["Kills"], tostring(z.kills) }, { L["Gathers"], tostring(z.n) }, { L["Time"], z.secs > 0 and dur(z.secs) or "-" },
        { L["Gold per hour"], z.secs > 0 and money(perHour(z)) or "-" } })
      if z.secs > 0 and z.secs < GUI.MIN_SECS then P.text(L["Farmed too briefly for a reliable rate."], "GameFontHighlightSmall", C.GREY) end
      local mobs = {}
      for id, m in pairs(G.DB().mobs) do if m.zones[zone] then mobs[#mobs + 1] = id end end
      if #mobs > 0 then
        local pay = {}
        for _, id in ipairs(mobs) do local _, each = F.MobPay(G.DB().mobs[id]); pay[id] = each end
        table.sort(mobs, function(a, b) if pay[a] ~= pay[b] then return pay[a] > pay[b] end return a < b end)
        P.heading(L["Creatures"])
        for i = 1, math.min(#mobs, 12) do
          local id = mobs[i]
          P.link(F.MobName(id) .. "  |cff9a968c" .. string.format(L["%s per kill"], money(pay[id])) .. "|r",
            function() state.mode, state.selected = "mobs", id; panel:Refresh() end)
        end
      end
      if next(z.kinds) then P.heading(L["Per profession"]) end
      for _, k in ipairs(KIND_ORDER) do
        local zk = z.kinds[k]
        if zk then
          local ph = GUI.PerHour(zk.n, zk.secs)
          P.text(L[KIND_LABEL[k]] .. ": " .. zk.n .. (ph and string.format(L["  ·  %.0f per hour"], ph) or ""))
        end
      end
      local nodes = {}
      for name, nd in pairs(G.DB().nodes) do if nd.zones[zone] then nodes[name] = nd.zones[zone] end end
      if next(nodes) then P.heading(L["Gathered here"]); countLines(nodes) end
    end
    if known or fished then
      P.heading(L["History"])
      if known then P.text(L["Known nodes: "] .. kindsText(known)) end
      if fished then P.text(string.format(L["Earlier fishing (Forever Fishing): %d catches"], fished)) end
    end
    P.finish()
  end

  local function renderNode(name)
    P.reset()
    local nd = G.DB().nodes[name]
    if not nd then P.text(L["Select a herb, vein or fishing on the left."], nil, C.GREY); P.finish(); return end
    local v = G.Value(nd.items)
    P.title(name, L[KIND_LABEL[nd.kind] or "?"], KIND_ICON[nd.kind])
    P.stats({ { L["Gathered"], tostring(nd.n) }, { L["Value"], money(v) }, { L["Each time"], money(v / math.max(1, nd.n)) } })
    P.heading(L["Items"])
    for _, id in ipairs(sorted(nd.items)) do itemLine(P, id, nd.items[id]) end
    P.heading(L["Zones"])
    countLines(nd.zones)
    P.finish()
  end

  local function renderMob(id)
    P.reset()
    local m = G.DB().mobs[id]
    if not m then P.text(L["Select a creature on the left."], nil, C.GREY); P.finish(); return end
    local v, each = F.MobPay(m)
    P.title(F.MobName(id), string.format(L["%d killed  ·  %d looted"], m.k, m.l), KILL_ICON)
    P.stats({ { L["Per kill"], money(each) }, { L["Value"], money(v) }, { L["Coin"], money(m.c) } })
    categories(P, F.Sum(m.items, m.c, nil, true))
    P.heading(L["Zones"])
    countLines(m.zones)
    P.finish()
  end

  local function render(key)
    if state.mode == "mobs" then renderMob(key); return end
    if state.mode == "zones" then renderZone(key) elseif state.mode == "totals" then renderNode(key) else renderSession(key) end
  end
  P = FLT.Ess.NewPane(panel, { top = -92, onRow = function(r)
    state.selected = r.key; P.markSelected(r.key); render(r.key)
  end })
  local function mode(m) return function() state.mode, state.selected = m, nil; panel:Refresh() end end
  bSessions:SetScript("OnClick", mode("sessions"))
  bZones:SetScript("OnClick", mode("zones"))
  bMobs:SetScript("OnClick", mode("mobs"))
  bTotals:SetScript("OnClick", mode("totals"))

  local function match(s) return state.text == "" or tostring(s):lower():find(state.text, 1, true) end

  function panel:Refresh()
    if bSessions.SetActive then
      bSessions:SetActive(state.mode == "sessions"); bZones:SetActive(state.mode == "zones"); bMobs:SetActive(state.mode == "mobs"); bTotals:SetActive(state.mode == "totals")
    end
    local db, n, keys = G.DB(), 0, {}
    bLimit:SetLabel(limitText())
    info:SetText(string.format(#db.sessions == 1 and L["%d session"] or L["%d sessions"], #db.sessions))
    local run = G.Running()
    bNew:SetShown(run ~= nil); running:SetShown(run ~= nil)
    if run then running:SetText(string.format(L["Running: %s"], dur(time() - run.start))) end
    if state.mode == "zones" then
      local zones, known, fished, score = GUI.Zones(), G.KnownNodes(), G.FishingHistory(), {}
      for zone, z in pairs(zones) do -- farmed long enough to tell: by gold per hour; then the briefly farmed ones, then the only known ones
        score[zone] = z.secs >= GUI.MIN_SECS and 1e12 + perHour(z) or 1e9 + z.secs
      end
      for zone, k in pairs(known) do score[zone] = score[zone] or ((k.herb or 0) + (k.mine or 0) + (k.fish or 0)) end
      for zone, c in pairs(fished) do score[zone] = score[zone] or c end
      for _, zone in ipairs(sorted(score)) do
        if match(zone) then
          n = n + 1
          local r, z = P.row(n), zones[zone]
          r.key = zone
          r.name:SetText(zone)
          if z then
            r.sub:SetText(z.secs > 0 and string.format(L["%s per hour  ·  %s farmed"], money(perHour(z)), dur(z.secs)) or FLT.Ess.GatherTracker.CountText(0, z.n))
          else
            r.sub:SetText("|cff9a968c" .. (known[zone] and (L["known: "] .. kindsText(known[zone])) or string.format(L["%d catches"], fished[zone])) .. "|r")
          end
        end
      end
      P.endRows(n, L["No zones yet. Kill a few creatures, gather a herb, mine a vein or fish."])
    elseif state.mode == "mobs" then
      local score = {}
      for id, m in pairs(db.mobs) do
        if match(F.MobName(id)) then
          local _, each = F.MobPay(m)
          score[id] = math.max(m.k, m.l) >= GUI.MIN_KILLS and 1e12 + each or math.max(m.k, m.l) -- (one lucky kill says little)
        end
      end
      for _, id in ipairs(sorted(score)) do
        n = n + 1
        local r, m = P.row(n), db.mobs[id]
        local _, each = F.MobPay(m)
        r.key = id
        r.name:SetText(F.MobName(id))
        r.sub:SetText(string.format(L["%s per kill"], money(each)) .. "  |cff9a968c" .. string.format(m.k == 1 and L["%d kill"] or L["%d kills"], m.k) .. "|r")
      end
      P.endRows(n, L["No creatures yet. Kill and loot some outside dungeons."])
    elseif state.mode == "totals" then
      local counts = {}
      for name, nd in pairs(db.nodes) do if match(name) then counts[name] = nd.n end end
      for _, name in ipairs(sorted(counts)) do
        n = n + 1
        local r, nd = P.row(n), db.nodes[name]
        r.key = name
        r.name:SetText(name)
        r.sub:SetText(string.format(L["%d times  ·  %s"], nd.n, L[KIND_LABEL[nd.kind] or "?"]) .. "  |cff9a968c" .. money(G.Value(nd.items)) .. "|r")
      end
      P.endRows(n, L["Nothing gathered yet."])
    else
      for i = #db.sessions, 1, -1 do
        local s = db.sessions[i]
        local hit = state.text == ""
        if not hit then for z in pairs(s.zones) do if match(z) then hit = true end end end
        if not hit then for nd in pairs(s.nodes) do if match(nd) then hit = true end end end
        if not hit then for id in pairs(s.mobs or {}) do if match(F.MobName(id)) then hit = true end end end
        if hit then
          n = n + 1
          local r = P.row(n); r.key = i
          local v = F.Session(s).value
          r.name:SetText(sessionZone(s) .. "  ·  " .. date("%d.%m. %H:%M", s.start) .. (s == run and ("  |cff66ff66" .. L["running"] .. "|r") or ""))
          r.sub:SetText(dur(G.Duration(s)) .. "  ·  " .. string.format(L["%s  ·  %s per hour"], money(v), money(v * 3600 / G.Duration(s))))
        end
      end
      P.endRows(n, L["No sessions yet. Gather a herb, mine a vein, fish or kill five creatures: a session starts by itself."])
    end
    local valid = state.selected ~= nil
    if valid then
      valid = false
      for i = 1, n do if P.rows[i].key == state.selected then valid = true end end
    end
    if not valid then state.selected = n > 0 and P.rows[1].key or nil end
    if state.selected ~= nil then render(state.selected) else P.reset(); P.finish() end
    P.markSelected(state.selected)
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)
  -- the running session's time, and its end after the idle time, while the tab is open
  local tick = 0
  panel:SetScript("OnUpdate", function(self, dt) tick = tick + dt; if tick >= 30 then tick = 0; self:Refresh() end end)
  G.OnUpdate(function() if panel:IsShown() then panel:Refresh() end end)

  GUI._panel, GUI._state = panel, state
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essgather", glyph = "Interface\\Icons\\INV_Misc_Coin_02", label = N"Farming", order = 12, tabWidth = 110, create = createPanel })

function GUI.Open(mode)
  FLT:OpenPanel("essgather")
  if GUI._panel and mode then GUI._state.mode, GUI._state.selected = mode, nil; GUI._panel:Refresh() end
end
