-- Essential: the Quests tab. Searchable list on the left, quest detail on the right with links:
-- chain steps, prerequisites, dungeons / keys, objectives with map spots, and a bag view of quest items.
-- Attunements (UI/Attunements.lua, moved here from Dungeons & Raids 2026-12-17): the keys and attunements in the list, the flow chart
-- of the picked one on the right; a step opens its quest here, a quest of a key links back to its chart.
local _, FLT = ..., Essential
local UI = FLT.UI
local Q = FLT.Ess.Quests
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end

local QUI = {}
FLT.Ess.QuestsUI = QUI

-- 2026-12-22 (user: "improve the quests screen, I like how quests are shown in the raid group, these boxes are more easy to
-- follow, I want the same"): every row a box like the quest list of Dungeons & Raids (UI/Dungeons.lua) - 44 high, 5 apart
-- 2026-12-23 (user: "I should be able to collapse the zones ... difficult to see the chains as all of them have the same width"):
-- zones and chains are headings that fold (HEAD_H, their quests narrower under them); only the rows in view are frames, so the
-- list has no limit any more
local LIST_W, ROW_H = 300, FLT.Ess.FOLD_ROW
local INSET = { chains = 24, zones = 14, solo = 14 } -- how far the quests stand in under their heading
local GOLD, GREY, WHITE = FLT.Ess.COLORS.GOLD, FLT.Ess.COLORS.GREY, FLT.Ess.COLORS.WHITE

local STATUS_FILTERS = {
  { key = "mine", label = N"For this character" },
  { key = "all", label = N"All quests" },
  { key = "avail", label = N"Available now" },
  { key = "log", label = N"In quest log" },
  { key = "done", label = N"Done" },
  { key = "open", label = N"Not done yet" },
}
local TAG_FILTERS = {
  { key = "any", label = N"Any type" }, { key = "D", label = N"Dungeon" }, { key = "RA", label = N"Raid" },
  { key = "K", label = N"Dungeon key" }, { key = "AT", label = N"Raid attunement" }, { key = "T", label = N"Tier set reward" },
  { key = "S", label = N"Special reward" }, { key = "C", label = N"Class" }, { key = "P", label = N"Profession" }, { key = "M", label = N"Missable" },
  { key = "E", label = N"Event" }, { key = "R", label = N"Repeatable" },
}
-- key -> min, max level (nil = no limit); "near" = your level -3 .. +3
local LEVEL_FILTERS = { { key = "any", label = N"Any level" }, { key = "near", label = N"Around my level" } }
for lo = 1, 51, 10 do LEVEL_FILTERS[#LEVEL_FILTERS + 1] = { key = lo, label = lo .. "-" .. (lo + 9) } end
function QUI.LevelRange(key, myLevel)
  if key == "near" then return math.max(1, myLevel - 3), myLevel + 3 end
  if type(key) == "number" then return key, key + 9 end
  return nil, nil
end
local STATUS_SETS = {
  avail = { avail = true }, log = { log = true, complete = true }, done = { done = true },
  open = { avail = true, low = true, locked = true, log = true, complete = true },
}

local function labelOf(list, key)
  for _, e in ipairs(list) do if e.key == key then return L[e.label] end end
  return key
end

local function statusText(st) return Q.STATUS_TEXT[st] or "" end

-- "12 done · 30 not done", done in the done colour (the list's count line)
function QUI.DoneText(done, notDone)
  return Q.Hex(Q.STATUS_COLOR.done) .. string.format(L["%d done"], done) .. "|r  ·  " .. string.format(L["%d not done"], notDone)
end

local function itemName(id)
  local n = GetItemInfo and GetItemInfo(id)
  if n then return n end
  n = Q.Ent("i", id)
  return n or (Q.ITEM_NAMES and Q.ITEM_NAMES[id]) or (FLT.ItemName and FLT.ItemName(id)) or ("item " .. id)
end

local function entityLine(kind, id)
  local name, map, area, x, y = Q.Ent(kind, id)
  if not name then return (kind == "n" and "NPC " or "Object ") .. id, nil end
  local zone = area and Q.ZoneName(area)
  local text = name
  if zone then text = text .. "  |cff9a968c" .. zone .. (x and string.format(" (%.1f, %.1f)", x, y) or "") .. "|r" end
  local loc = (map and map > 0 and x) and { mapID = map, x = x, y = y, label = name } or nil
  return text, loc
end

local function showOnMap(loc)
  if loc and FLT.ShowOnMap then FLT:ShowOnMap(loc) end
end

------------------------------------------------------------------------------------------------
-- where a quest sits in its chain: chain (list of quest IDs), step index; cached, the quest data never changes
local chainCache = {}
function QUI.ChainOf(qid)
  local c = chainCache[qid]
  if not c then
    local chain = Q.Chain(qid)
    local idx = 1
    for i, id in ipairs(chain) do if id == qid then idx = i end end
    c = { chain = chain, i = idx }
    chainCache[qid] = c
  end
  return c.chain, c.i
end
-- the search results grouped by chain, in the order they came: { { head = first step, chain, members = { qid ... } }
-- (members by step) or { qid = id } for a quest without a chain }
function QUI.Group(ids)
  local out, byHead = {}, {}
  for _, qid in ipairs(ids) do
    local chain = QUI.ChainOf(qid)
    if #chain > 1 then
      local g = byHead[chain[1]]
      if not g then g = { head = chain[1], chain = chain, members = {} }; byHead[chain[1]] = g; out[#out + 1] = g end
      g.members[#g.members + 1] = qid
    else
      out[#out + 1] = { qid = qid }
    end
  end
  for _, g in ipairs(out) do
    if g.members then
      local pos = {}
      for i, id in ipairs(g.chain) do pos[id] = i end
      table.sort(g.members, function(a, b) return (pos[a] or select(2, QUI.ChainOf(a))) < (pos[b] or select(2, QUI.ChainOf(b))) end)
    end
  end
  return out
end
-- the search results grouped by zone, zones by name, quests in the order they came: { { zone, ids = { qid ... } } }
function QUI.ByZone(ids)
  local out, by = {}, {}
  for _, qid in ipairs(ids) do
    local q = Q.Get(qid)
    local z = q and Q.ZoneName(q.z) or L["Unknown zone"]
    local g = by[z]
    if not g then g = { zone = z, ids = {} }; by[z] = g; out[#out + 1] = g end
    g.ids[#g.ids + 1] = qid
  end
  table.sort(out, function(a, b) return a.zone < b.zone end)
  return out
end

local function createQuestsPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local state = { filter = "mine", tag = "any", level = "any", text = "", mode = "quests", selected = nil, item = nil, back = {},
    open = { chains = {}, zones = {} }, found = {} } -- open / found: headings folded or unfolded by hand (found: while searching)

  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Quest name or ID..."],
    onSearch = function(t) state.text, state.found = t, {}; if panel.Refresh then panel:Refresh() end end })
  head:Set("Interface\\Icons\\INV_Misc_Book_08", L["Quests"],
    L["Every quest of WoW Forever: objectives, chains, dungeons, keys and the quest items in your bags."])

  -- 2026-12-17 (user: "filtering and categorization are together ... split them"): what you browse is a row of tabs (Quests,
  -- Attunements, Quest items); under Quests a "Filter" row (which quests) and, apart on the right, "Group by" (how the list is ordered)
  local fBack = UI.GoldButton(panel, L["Back"], 70, 22)
  fBack:SetPoint("TOPRIGHT", -24, -62)
  local count = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall")
  count:SetPoint("RIGHT", panel, "TOPRIGHT", -104, -73)
  count:SetTextColor(FLT.TextC(GREY[1], GREY[2], GREY[3]))
  local SECTIONS = { { "quests", N"Quests", 110 }, { "attune", N"Attunements", 130 }, { "bags", N"Quest items in bags", 170 } }
  local secBtn, sx = {}, 8
  for _, s in ipairs(SECTIONS) do
    local b = UI.TabButton(panel, L[s[2]], s[3], 27)
    b:SetPoint("TOPLEFT", sx, -58); sx = sx + s[3] + 4
    b:SetScript("OnClick", function() state.mode = s[1]; panel:Refresh() end)
    secBtn[s[1]] = b
  end
  local tabLine = panel:CreateTexture(nil, "ARTWORK"); tabLine:SetColorTexture(FLT.SkinC(0.36, 0.28, 0.16, 1)); tabLine:SetHeight(1)
  tabLine:SetPoint("TOPLEFT", 0, -86); tabLine:SetPoint("TOPRIGHT", -24, -86)

  local filterRow = CreateFrame("Frame", nil, panel)
  filterRow:SetPoint("TOPLEFT", 0, -94); filterRow:SetPoint("TOPRIGHT", -24, -94); filterRow:SetHeight(24)
  local function rowLabel(text)
    local fs = FLT.NewFS(filterRow, nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetText(text); fs:SetTextColor(FLT.TextC(GREY[1], GREY[2], GREY[3]))
    return fs
  end
  local fLabel = rowLabel(L["Filter"]); fLabel:SetPoint("LEFT", 8, 0)
  local fStatus = UI.GoldButton(filterRow, "", 170, 22)
  fStatus:SetPoint("LEFT", fLabel, "RIGHT", 8, 0)
  local fTag = UI.GoldButton(filterRow, "", 150, 22)
  fTag:SetPoint("LEFT", fStatus, "RIGHT", 6, 0)
  local fLevel = UI.GoldButton(filterRow, "", 120, 22)
  fLevel:SetPoint("LEFT", fTag, "RIGHT", 6, 0)
  local fReset = UI.GoldButton(filterRow, L["Reset"], 70, 22)
  fReset:SetPoint("LEFT", fLevel, "RIGHT", 6, 0)
  fReset:SetScript("OnClick", function() state.filter, state.tag, state.level = "mine", "any", "any"; panel:Refresh() end)
  -- group by: none / chain / zone (saved as questsTab.chains / .zones)
  local GROUPS = { { nil, N"None", 64 }, { "chains", N"Chain", 70 }, { "zones", N"Zone", 64 } }
  local grpBtn, gx = {}, 0
  for i = #GROUPS, 1, -1 do
    local g = GROUPS[i]
    local b = UI.GoldButton(filterRow, L[g[2]], g[3], 22)
    b:SetPoint("RIGHT", -gx, 0); gx = gx + g[3] + 4
    b:SetScript("OnClick", function()
      local s = FLT.Ess.Sub("questsTab", {})
      s.chains, s.zones = g[1] == "chains" or nil, g[1] == "zones" or nil
      panel:Refresh()
    end)
    if g[1] == "chains" then
      b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine(L["Group chains"])
        GameTooltip:AddLine(L["Quests of the same chain under one heading, in the order of the chain. Click a chain to fold it open or shut."], 1, 1, 1, true)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    grpBtn[i] = b
  end
  local gLabel = rowLabel(L["Group by"]); gLabel:SetPoint("RIGHT", grpBtn[1], "LEFT", -8, 0)

  local function groupBy()
    local s = FLT.Ess.Sub("questsTab", {})
    return s.chains and "chains" or (s.zones and "zones" or nil)
  end
  local function syncFilterLabels()
    fStatus:SetLabel(labelOf(STATUS_FILTERS, state.filter))
    fTag:SetLabel(labelOf(TAG_FILTERS, state.tag))
    fLevel:SetLabel(labelOf(LEVEL_FILTERS, state.level))
    for k, b in pairs(secBtn) do b:SetActive(state.mode == k) end
    local gb = groupBy()
    for i, b in ipairs(grpBtn) do if b.SetActive then b:SetActive(GROUPS[i][1] == gb) end end
    fReset:SetShown(state.filter ~= "mine" or state.tag ~= "any" or state.level ~= "any")
    filterRow:SetShown(state.mode == "quests")
    fBack:SetShown(#state.back > 0)
  end

  local function dropdown(owner, list, current, onPick)
    local opts = {}
    for _, e in ipairs(list) do opts[#opts + 1] = { key = e.key, label = L[e.label] } end
    UI.OpenDropDown(owner, opts, current, onPick, 190)
  end
  fStatus:SetScript("OnClick", function(self)
    dropdown(self, STATUS_FILTERS, state.filter, function(k) state.filter = k; panel:Refresh() end)
  end)
  fTag:SetScript("OnClick", function(self)
    dropdown(self, TAG_FILTERS, state.tag, function(k) state.tag = k; panel:Refresh() end)
  end)
  fLevel:SetScript("OnClick", function(self)
    dropdown(self, LEVEL_FILTERS, state.level, function(k) state.level = k; panel:Refresh() end)
  end)

  -- left list
  local TOP = -124 -- (-94 without the filter row: placeLists)
  local lsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  lsf:SetPoint("TOPLEFT", 8, TOP); lsf:SetPoint("BOTTOMLEFT", 8, 6); lsf:SetWidth(LIST_W)
  UI.PlaceScrollBar(lsf)
  if UI.WheelStep then UI.WheelStep(lsf, ROW_H * 3) end
  local lchild = CreateFrame("Frame", nil, lsf); lchild:SetSize(LIST_W, 1); lsf:SetScrollChild(lchild)
  local empty = FLT.NewFS(panel, nil, "OVERLAY", "GameFontDisable")
  empty:SetPoint("TOPLEFT", 20, TOP - 20); empty:SetWidth(LIST_W - 20); empty:SetJustifyH("LEFT")
  -- over a grouped list: how many zones / chains, and all of them open or shut at once
  local listBar = FLT.Ess.FoldBar(panel, LIST_W); listBar:SetPoint("TOPLEFT", 8, TOP)
  local vl = panel:CreateTexture(nil, "ARTWORK"); vl:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); vl:SetWidth(1)
  vl:SetPoint("TOPLEFT", LIST_W + 26, TOP); vl:SetPoint("BOTTOMLEFT", LIST_W + 26, 6)

  -- right detail
  local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  dsf:SetPoint("TOPLEFT", LIST_W + 36, TOP); dsf:SetPoint("BOTTOMRIGHT", -24, 6)
  local D = FLT.Ess.NewDetail({}, dsf, { headGap = 4, linkH = 24, btnW = 50 }) -- (Ess/Pane.lua)
  local resetDetail, addText, addHeading, finishDetail = D.reset, D.text, D.heading, D.finish
  -- a clickable row: text, onClick, optional tooltip builder and map location (adds a "Map" button)
  local function addLink(text, onClick, tip, loc, indent)
    return D.link(text, onClick, tip, L["Map"], loc and function() showOnMap(loc) end or nil, indent and 18 or 0)
  end
  -- the attunement chart in place of the detail (built the first time)
  local attPane
  local markSelection
  local function attunePane()
    if not attPane and UI.CreateAttunements and FLT.Attune then
      attPane = UI.CreateAttunements(panel)
      attPane:SetPoint("TOPLEFT", LIST_W + 28, TOP + 10); attPane:SetPoint("BOTTOMRIGHT", 0, 0)
      attPane.onSelect = function(e) state.att = e; if markSelection then markSelection() end end
    end
    return attPane
  end

  local function placeLists()
    local top = state.mode == "quests" and TOP or TOP + 30
    local grouped = state.mode == "quests" and groupBy() ~= nil
    listBar:SetShown(grouped)
    lsf:SetPoint("TOPLEFT", 8, grouped and top - 27 or top); empty:SetPoint("TOPLEFT", 20, top - 20)
    vl:SetPoint("TOPLEFT", LIST_W + 26, top); dsf:SetPoint("TOPLEFT", LIST_W + 36, top)
    if attPane then attPane:SetPoint("TOPLEFT", LIST_W + 28, top + 10) end
  end

  local selectQuest, selectItem

  local function questLink(qid, prefix, indent)
    local name = Q.Name(qid) or ("Quest " .. qid)
    local q = Q.Get(qid)
    local st = Q.Status(qid)
    local shown = st == "done" and (Q.Hex(Q.STATUS_COLOR.done) .. name .. "|r") or name
    local text = (prefix or "") .. shown .. "  |cff9a968c[" .. (q and q.lv or "?") .. "]|r  " .. statusText(st)
    return addLink(text, function() selectQuest(qid, true) end, function(tt)
      tt:AddLine(name, GOLD[1], GOLD[2], GOLD[3])
      if q and q.txt then tt:AddLine(q.txt, WHITE[1], WHITE[2], WHITE[3], true) end
      tt:AddLine(L["Click: show this quest"], 0.6, 0.6, 0.6)
    end, nil, indent)
  end

  local function itemTip(id)
    return function(tt)
      if tt.SetItemByID then tt:SetItemByID(id) else tt:SetHyperlink("item:" .. id) end
    end
  end

  ----------------------------------------------------------------------------------------------
  local function renderQuest(qid)
    resetDetail()
    local q = Q.Get(qid)
    if not q then addText(L["Select a quest on the left."], nil, GREY); finishDetail(); return end
    addText(q.n, "GameFontNormalLarge", GOLD)
    local side = q.side == "A" and L["Alliance"] or q.side == "H" and L["Horde"] or L["Both factions"]
    local zone = Q.ZoneName(q.z)
    addText(string.format(L["Level %d  ·  requires %d  ·  %s%s  ·  ID %d"], q.lv or 0, q.rl or 0, side,
      zone and ("  ·  " .. zone) or "", qid), "GameFontHighlightSmall", GREY)
    addText(statusText(Q.Status(qid)), "GameFontHighlight")
    do
      local chain, i = QUI.ChainOf(qid)
      if #chain > 1 then
        addText("|cffc9a227" .. string.format(L["Step %d of %d in the chain \"%s\""], i, #chain, Q.Name(chain[1]) or chain[1]) .. "|r", "GameFontHighlight")
      end
    end
    local tags = {}
    for _, t in ipairs(Q.Tags(qid)) do tags[#tags + 1] = L[Q.TAG_TEXT[t] or t] end
    if #tags > 0 then addText("|cffffd100" .. table.concat(tags, "  ·  ") .. "|r", "GameFontHighlightSmall") end

    local log = Q.QuestLog()[qid]
    if log and FLT.OpenQuestInLog then
      addLink(L["Open in the quest log"], function() FLT.OpenQuestInLog(qid, q.n) end)
    end

    if q.txt then addHeading(L["Objective"]); addText(q.txt) end
    if log and C_QuestLog and C_QuestLog.GetQuestObjectives then
      local ok, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
      if ok and type(objs) == "table" and #objs > 0 then
        addHeading(L["Your progress"])
        for _, o in ipairs(objs) do
          addText((o.finished and "|cff20ff20" or "|cffffffff") .. (o.text or "?") .. "|r")
        end
      end
    end

    local obs = Q.reflist(q.ob)
    if #obs > 0 then
      addHeading(L["What you need"])
      for _, r in ipairs(obs) do
        if r.kind == "i" then
          local have = GetItemCount and GetItemCount(r.id) or 0
          local _, drops = Q.Ent("i", r.id)
          addLink(L["Item: "] .. itemName(r.id) .. (have > 0 and ("  |cff20ff20(" .. have .. " " .. L["in bags"] .. ")|r") or ""),
            function() selectItem(r.id, true) end, itemTip(r.id))
          for _, npc in ipairs(Q.idlist(drops)) do
            local text, loc = entityLine("n", npc)
            addLink(L["drops from "] .. text, nil, nil, loc, true)
          end
        else
          local text, loc = entityLine(r.kind, r.id)
          addLink((r.kind == "n" and L["Creature: "] or L["Object: "]) .. text, nil, nil, loc)
        end
      end
    end
    local function giverRows(list, label)
      local refs = Q.reflist(list)
      if #refs == 0 then return end
      addHeading(label)
      for _, r in ipairs(refs) do
        if r.kind == "i" then
          addLink(L["Item: "] .. itemName(r.id), function() selectItem(r.id, true) end, itemTip(r.id))
        else
          local text, loc = entityLine(r.kind, r.id)
          addLink(text, nil, nil, loc)
        end
      end
    end
    giverRows(q.st, L["Quest giver"])
    giverRows(q.fi, L["Turn in"])

    -- rewards: what the game showed (saved), else the gear rewards of the quest data
    -- (read from the log once: selecting a log entry fires QUEST_LOG_UPDATE, which redraws this tab)
    if log and Q.CaptureLogRewards and not Q.SeenRewards(qid) then pcall(Q.CaptureLogRewards, qid) end
    local rw = Q.Rewards and Q.Rewards(qid)
    local function itemRow(id, n, indent)
      local qual = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
      local c = qual and type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[qual]
      local hex = c and c.hex or "|cffffffff"
      local r = addLink(hex .. itemName(id) .. "|r" .. ((n or 1) > 1 and ("  |cff9a968cx" .. n .. "|r") or ""),
        function() selectItem(id, true) end, itemTip(id), nil, indent)
      r.text:SetTextColor(1, 1, 1)
    end
    -- the unusual reward the whole chain leads to
    local special = Q.SpecialRewards(qid)
    if #special > 0 then
      addHeading(L["Special reward of the chain"])
      for _, id in ipairs(special) do itemRow(id) end
    end
    if rw and (rw.seen or #rw.gear > 0) then
      addHeading(L["Rewards"])
      local e = rw.seen
      if e then
        if e.r then addText(L["You receive:"], "GameFontNormalSmall", GOLD); for _, it in ipairs(e.r) do itemRow(it[1], it[2], true) end end
        if e.c then addText(L["Choose one of:"], "GameFontNormalSmall", GOLD); for _, it in ipairs(e.c) do itemRow(it[1], it[2], true) end end
        if e.m then addText(L["Money: "] .. (FLT.Ess.Money and FLT.Ess.Money(e.m) or (GetCoinTextureString and GetCoinTextureString(e.m)) or tostring(e.m))) end
        if e.xp then addText(string.format(L["Experience: %d (seen at level %d)"], e.xp, e.lv or 0)) end
      end
      if #rw.gear > 0 then
        if e then addText(L["Also gear:"], "GameFontNormalSmall", GOLD)
        else addText(L["Gear (choose one when there are several):"], "GameFontNormalSmall", GOLD) end
        for _, id in ipairs(rw.gear) do itemRow(id, 1, true) end
      end
      if not e then
        addText(L["Money and experience show once you have seen this quest's rewards in game (an NPC offering it, the turn-in, or your quest log)."], "GameFontHighlightSmall", GREY)
      end
    end

    local chain = Q.Chain(qid)
    if #chain > 1 then
      addHeading(string.format(L["Quest chain (%d steps)"], #chain))
      for i, c in ipairs(chain) do
        if c == qid then
          addText("|cffffd100" .. i .. ".  " .. (Q.Name(c) or c) .. "  " .. L["(this quest)"] .. "|r", "GameFontHighlight", nil, 0)
        else
          questLink(c, i .. ".  ")
        end
      end
    end
    local prev, nxt = Q.Prev(qid), Q.Next(qid)
    if #prev > 1 or (q.preg and q.preg ~= "") then
      addHeading(q.preg and L["Requires all of"] or L["Requires one of"])
      for _, p in ipairs(prev) do questLink(p) end
    end
    if #nxt > 1 then
      addHeading(L["Leads to"])
      for _, n in ipairs(nxt) do questLink(n) end
    end
    local ex = Q.idlist(q.ex)
    if #ex > 0 then
      addHeading(L["Cannot be done together with"])
      for _, e in ipairs(ex) do questLink(e) end
    end
    if q.bc then addHeading(L["Breadcrumb for"]); questLink(q.bc) end

    local ds, keys = Q.Dungeons(qid), Q.Keys(qid)
    if #ds > 0 or #keys > 0 then
      addHeading(L["Dungeons & raids"])
      for _, d in ipairs(ds) do
        addLink((d.raid and L["Raid: "] or L["Dungeon: "]) .. (FLT.DungeonName and FLT.DungeonName(d.name) or d.name),
          function() QUI.OpenDungeonQuest(d, qid) end, function(tt)
            tt:AddLine(L["Click: open it in Dungeons & Raids"], 0.8, 0.8, 0.8)
          end)
      end
      local atts = QUI.AttuneOf(qid)
      for _, e in ipairs(atts) do
        addLink(L["Step of: "] .. (FLT.Name and FLT.Name(e.name) or e.name), function() QUI._attune(e, true) end, function(tt)
          tt:AddLine(L["Click: show its steps (Attunements)"], 0.8, 0.8, 0.8)
        end)
      end
      if #atts == 0 then for _, k in ipairs(keys) do addText(L["Step of: "] .. k, "GameFontHighlightSmall", GREY) end end
    end
    finishDetail()
  end

  local function renderItem(itemID)
    resetDetail()
    addText(itemName(itemID), "GameFontNormalLarge", GOLD)
    local have = GetItemCount and GetItemCount(itemID) or 0
    addText(string.format(L["%d in your bags"], have), "GameFontHighlightSmall", GREY)
    local list, verdict = Q.ItemVerdict(itemID)
    if verdict then addText(Q.VERDICT_TEXT[verdict]) end
    if not list then addText(L["No quest uses this item."], nil, GREY); finishDetail(); return end
    addHeading(L["Quests that use it"])
    local ROLE = { objective = L["needs it"], starts = L["starts from it"], provided = L["you get it during the quest"] }
    for _, e in ipairs(list) do questLink(e.qid, nil).text:SetText(
      (Q.Name(e.qid) or e.qid) .. "  |cff9a968c(" .. (ROLE[e.role] or e.role) .. ")|r  " .. statusText(e.status)) end
    local _, drops = Q.Ent("i", itemID)
    local ids = Q.idlist(drops)
    if #ids > 0 then
      addHeading(L["Drops from"])
      for _, npc in ipairs(ids) do local text, loc = entityLine("n", npc); addLink(text, nil, nil, loc) end
    end
    finishDetail()
  end

  ----------------------------------------------------------------------------------------------
  -- the list: boxes under headings that fold (Ess/Pane.lua, shared with the Mobs tab)
  local rowStatus
  local F = FLT.Ess.FoldList({ sf = lsf, child = lchild, empty = empty, w = LIST_W, done = Q.STATUS_COLOR.done,
    onClick = function(r)
      if r.qid then selectQuest(r.qid, true) elseif r.itemID then selectItem(r.itemID, true)
      elseif r.att and attPane then attPane.Show1(r.att) end
    end,
    clear = function(r) r.qid, r.itemID, r.att = nil, nil, nil end,
    mark = function() markSelection() end })
  local rows, heads = F.rows, F.heads
  local clearItems, addItem, addHead, showList = F.clear, F.add, F.addHead, F.show

  -- is a zone / chain heading open? By hand, else: all while searching, else the zone you are in
  local function isOpen(kind, key)
    local searching = state.text ~= ""
    local v = (searching and state.found or state.open[kind])[key]
    if v ~= nil then return v end
    return searching or (kind == "zones" and GetRealZoneText ~= nil and key == GetRealZoneText())
  end
  local function setOpen(kind, key, on) (state.text ~= "" and state.found or state.open[kind])[key] = on end

  -- the row's look by status, like Dungeons & Raids: a coloured bar on the left, done rows a light green tint
  -- (also resets the box: no labels, the name light, not indented - a quest row sets them after)
  function rowStatus(r, st)
    local c = st and Q.STATUS_COLOR[st]
    if c then r.bar:SetColorTexture(FLT.SkinC(c[1], c[2], c[3], (st == "locked" or st == "na") and 0.55 or 1)) end
    r.bar:SetShown(c ~= nil)
    r.fill = st == "done" and { 0.10 * 0.42 + 0.06, 0.26 * 0.42 + 0.06, 0.12 * 0.42 + 0.07, 0.97 } or nil
    local dim = st == "locked" or st == "na"
    r.name:SetTextColor(FLT.TextC(dim and 0.58 or 0.95, dim and 0.56 or 0.93, dim and 0.52 or 0.88))
    r.sub:SetTextColor(FLT.TextC(dim and 0.48 or 0.66, dim and 0.46 or 0.64, dim and 0.43 or 0.60))
    r.tag:Set(nil); r.state:Set(nil)
    r:Indent()
  end
  local STATUS_LABEL = { done = N"Done", complete = N"Ready to turn in", log = N"In quest log", avail = N"Available",
    low = N"Level too low", locked = N"Needs earlier quest", na = N"Not for this character" }
  -- the type label: the quest's most telling tag
  local TAG_ORDER = { "S", "RA", "AT", "D", "K", "T", "C", "P", "E", "M", "R", "B" }
  local function typeLabel(qid)
    local have = {}
    for _, t in ipairs(Q.Tags(qid)) do have[t] = true end
    for _, t in ipairs(TAG_ORDER) do if have[t] then return L[Q.TAG_TEXT[t] or t] end end
  end
  function markSelection()
    for _, r in ipairs(rows) do
      if r.card and r.card.SetSelected then
        r.card:SetSelected((r.qid and r.qid == state.selected) or (r.itemID and r.itemID == state.item)
          or (r.att ~= nil and r.att == state.att), r.fill)
      end
    end
    -- a folded heading stands for the picked quest under it
    for _, h in ipairs(heads) do
      local on = false
      for _, id in ipairs(h.has or {}) do if id == state.selected then on = true end end
      if h.card and h.card.SetSelected then h.card:SetSelected(on) end
    end
  end

  local function pushBack()
    state.back[#state.back + 1] = { mode = state.mode, qid = state.selected, item = state.item, att = state.mode == "attune" and state.att or nil }
    if #state.back > 30 then table.remove(state.back, 1) end
  end
  selectQuest = function(qid, remember)
    if remember and (state.selected or state.item or state.mode == "attune") then pushBack() end
    state.selected, state.item = qid, nil
    if state.mode == "attune" then state.mode = "quests"; panel:Refresh(); return end
    markSelection(); syncFilterLabels(); renderQuest(qid)
  end
  selectItem = function(itemID, remember)
    if remember and (state.selected or state.item or state.mode == "attune") then pushBack() end
    state.item, state.selected = itemID, nil
    if state.mode == "attune" then state.mode = "quests"; panel:Refresh(); return end
    markSelection(); syncFilterLabels(); renderItem(itemID)
  end
  fBack:SetScript("OnClick", function()
    local b = table.remove(state.back)
    if not b then return end
    if b.att then state.mode, state.att = "attune", b.att; panel:Refresh()
    elseif b.item then selectItem(b.item) elseif b.qid then selectQuest(b.qid) end
    syncFilterLabels()
  end)

  function panel:Refresh()
    syncFilterLabels()
    placeLists()
    clearItems()
    local first -- picked when nothing is
    local att = state.mode == "attune" and attunePane() or nil
    local want = state.att
    -- (its OnShow draws what it has selected: the wanted one, not its first)
    if att and want and not att:IsShown() then att.selected = want end
    dsf:SetShown(att == nil)
    if attPane then attPane:SetShown(att ~= nil) end
    if att then
      -- the keys and attunements, raids first (Attune.List's order), each with your progress
      local lastRaid
      for _, e in ipairs(FLT.Attune.List()) do
        local label = att.NavLabel(e)
        if state.text == "" or label:lower():find(state.text, 1, true) or e.name:lower():find(state.text, 1, true) then
          if e.raid ~= lastRaid then
            lastRaid = e.raid
            addHead(e.raid and L["Raid attunements"] or L["Dungeon keys"])
          end
          addItem(ROW_H, function(r)
            r.att = e
            local p = att.Progress(e)
            rowStatus(r, p.attuned and "done" or (p.count > 0 and "log" or nil))
            r.name:SetText(label)
            r.sub:SetText((FLT.Name and FLT.Name(e.name) or e.name) .. "  ·  " .. att.NavCount(e))
          end)
        end
      end
      empty:SetText(L["No attunement matches."]); showList()
      count:SetText("")
      if want and att.selected ~= want and att:IsShown() then att.Show1(want) end
      markSelection()
      return
    end
    if state.mode == "bags" then
      local list = Q.ScanBags()
      local V = { needed = L["needed"], future = L["for a later quest"], leftover = L["leftover - safe to sell"] }
      for _, e in ipairs(list) do
        if state.text == "" or itemName(e.itemID):lower():find(state.text, 1, true) then
          first = first or { itemID = e.itemID }
          addItem(ROW_H, function(r)
            r.itemID = e.itemID
            rowStatus(r, nil)
            r.name:SetText(itemName(e.itemID))
            r.sub:SetText((e.verdict == "leftover" and "|cffff6060" or e.verdict == "needed" and "|cff20ff20" or "|cff40c0ff")
              .. V[e.verdict] .. "|r  ·  " .. (Q.Name(e.quests[1].qid) or ""))
          end)
        end
      end
      empty:SetText(L["No quest items in your bags."])
      count:SetText(string.format(L["%d quest items"], #F.items))
    else
      local f = { text = state.text, searchText = true }
      if state.filter == "mine" then f.mine = true
      elseif STATUS_SETS[state.filter] then f.mine = true; f.status = STATUS_SETS[state.filter] end
      if state.tag ~= "any" then f.tag = state.tag end
      f.minLevel, f.maxLevel = QUI.LevelRange(state.level, UnitLevel and UnitLevel("player") or 1)
      local ids = Q.Search(f)
      local by = groupBy()
      -- under: "chains" / "zones" / "solo" (no chain) = under such a heading; last: the chain's last step shown
      local function questRow(qid, under, last)
        addItem(ROW_H, function(r)
          local q, st = Q.Get(qid), Q.Status(qid)
          r.qid = qid
          rowStatus(r, st)
          -- right of the name: the chain step (outside a chain heading), else the quest's type
          local chain, ci = QUI.ChainOf(qid)
          local step = under ~= "chains" and #chain > 1
          r.name:SetText(under == "chains" and (ci .. ".  " .. q.n) or q.n)
          r.tag:Set(step and string.format(L["Chain %d/%d"], ci, #chain) or typeLabel(qid), step and { 0.79, 0.64, 0.15 } or { 0.70, 0.68, 0.62 }, 0.22)
          r.state:Set(STATUS_LABEL[st] and L[STATUS_LABEL[st]] or nil, Q.STATUS_COLOR[st] or Q.STATUS_COLOR.avail)
          local zone = under ~= "zones" and Q.ZoneName(q.z)
          r.sub:SetText(string.format(L["Level %s"], tostring(q.lv or "?")) .. (zone and ("  ·  " .. zone) or ""))
          r:Indent(14)
          r:SetStep(under == "chains", last)
        end, INSET[under])
      end
      -- the headings: { key, name, ids (shown), all (counted) }
      local groups, solo = {}, {}
      if by == "chains" then
        for _, g in ipairs(QUI.Group(ids)) do
          if g.members then groups[#groups + 1] = { key = g.head, name = Q.Name(g.head) or tostring(g.head), ids = g.members, all = g.chain }
          else solo[#solo + 1] = g.qid end
        end
        listBar.text:SetText(string.format(L["%d chains"], #groups))
        -- the quests of no chain together at the end, not between the chains
        if #solo > 0 then groups[#groups + 1] = { key = "solo", name = L["Not part of a chain"], ids = solo, all = solo, solo = true } end
      elseif by == "zones" then
        for _, g in ipairs(QUI.ByZone(ids)) do groups[#groups + 1] = { key = g.zone, name = g.zone, ids = g.ids, all = g.ids } end
        listBar.text:SetText(string.format(L["%d zones"], #groups))
      end
      if by then
        local anyOpen = false
        for _, g in ipairs(groups) do
          local open, done = isOpen(by, g.key), 0
          anyOpen = anyOpen or open
          for _, id in ipairs(g.all) do if Q.IsDone(id) then done = done + 1 end end
          addHead(g.name, open, done, #g.all, function() setOpen(by, g.key, not open); panel:Refresh() end, g.ids)
          if open then
            for i, qid in ipairs(g.ids) do questRow(qid, g.solo and "solo" or by, i == #g.ids) end
          end
        end
        listBar.all:SetLabel(anyOpen and L["Collapse all"] or L["Expand all"])
        listBar.all:SetScript("OnClick", function()
          for _, g in ipairs(groups) do setOpen(by, g.key, not anyOpen) end
          panel:Refresh()
        end)
        first = groups[1] and { qid = groups[1].ids[1] }
      else
        for _, qid in ipairs(ids) do questRow(qid) end
        first = ids[1] and { qid = ids[1] }
      end
      empty:SetText(L["No quest matches."])
      -- 2026-12-22 (user: "in quests, total quests accomplished and not accomplished"): of the whole filtered list, not only the rows shown
      local done = 0
      for _, qid in ipairs(ids) do if Q.IsDone(qid) then done = done + 1 end end
      count:SetText(string.format(L["%d quests"], #ids) .. "  ·  " .. QUI.DoneText(done, #ids - done))
    end
    showList()
    if state.item then selectItem(state.item)
    elseif state.selected then selectQuest(state.selected)
    elseif first then
      if first.qid then selectQuest(first.qid) else selectItem(first.itemID) end
    else resetDetail(); finishDetail() end
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)

  QUI._panel, QUI._state = panel, state
  -- (tests) the list as text, a quest its ID; fold a heading
  QUI._list = function() return F.asText("qid") end
  QUI._fold = F.toggle
  QUI._selectQuest = function(qid) selectQuest(qid, true) end
  QUI._selectItem = function(id) selectItem(id, true) end
  QUI._search = function(t) state.mode = "quests"; if head.box then head.box:SetText(t or "") else state.text = t or "" end end
  QUI._bags = function() state.mode = "bags"; panel:Refresh() end
  QUI._attune = function(e, remember)
    if remember and (state.selected or state.item) then pushBack() end
    state.mode = "attune"; state.att = e or state.att; panel:Refresh()
  end
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essquests", glyph = "Interface\\Icons\\INV_Misc_Book_08", label = N"Quests", order = 9, tabWidth = 110, create = createQuestsPanel })

------------------------------------------------------------------------------------------------
-- Public entry points (slash, tooltips, other tabs)
------------------------------------------------------------------------------------------------
local function openTab(after)
  FLT:OpenPanel("essquests")
  if QUI._panel and after then after() end
end
function QUI.OpenQuest(qid) openTab(function() QUI._selectQuest(qid) end) end
function QUI.OpenItem(itemID) openTab(function() QUI._selectItem(itemID) end) end
function QUI.OpenBags() openTab(function() QUI._bags() end) end
-- Quests > Attunements, at one key (an FLT.Attune.List() entry) or the last one shown
function QUI.OpenAttune(e) openTab(function() QUI._attune(e) end) end
FLT.ShowAttunements = QUI.OpenAttune -- (the news window's button, Dungeons & Raids' "Go to Attunements")
-- the keys / attunements (FLT.Attune.List() entries) a quest is a step of
local attuneOf
function QUI.AttuneOf(qid)
  if not attuneOf then
    attuneOf = {}
    for _, e in ipairs(FLT.Attune and FLT.Attune.List() or {}) do
      for _, s in ipairs(e.key.steps or {}) do
        if s.quest then
          local l = attuneOf[s.quest] or {}
          attuneOf[s.quest] = l
          if l[#l] ~= e then l[#l + 1] = e end
        end
      end
    end
  end
  return attuneOf[qid] or {}
end
function QUI.Open(text)
  local id = tonumber(text or "")
  if id and Q.Get(id) then return QUI.OpenQuest(id) end
  openTab(function() if text and text ~= "" then QUI._search(text:lower()) end end)
end

function QUI.OpenDungeonQuest(d, qid)
  FLT:OpenPanel("dungeons")
  if UI.OpenDungeon then UI.OpenDungeon(d, nil, "quests", qid) end
end

-- Called by UI/Dungeons.lua when a dungeon quest is selected: one button that opens it here.
function FLT.Ess.OnDungeonQuest(right, quest)
  if not right or not quest or not quest.id then return end
  local b = right.essQuestButton
  if not b then
    b = UI.GoldButton(right, L["Quest details"], 120, 20)
    b:SetPoint("TOPRIGHT", -14, -14)
    b:SetFrameLevel((right:GetFrameLevel() or 1) + 20)
    b:SetScript("OnClick", function(self) if self.qid then QUI.OpenQuest(self.qid) end end)
    right.essQuestButton = b
  end
  b.qid = quest.id
  b:SetShown(Q.Get(quest.id) ~= nil)
end

-- Armory > Gear Planner "Chain" popup (UI/GearPlanner.lua FLT.ShowQuestChain): every step opens in the Quests tab.
-- The step shown is picked like the popup does: the done one, else the one in your log, else the first.
function QUI.ChainStepQuest(ids)
  local show
  for _, id in ipairs(ids) do
    local st = Q.Status(id)
    if st == "done" then return id end
    if not show and (st == "log" or st == "complete") then show = id end
  end
  return show or ids[1]
end
function QUI.HookChainPopup()
  if not (hooksecurefunc and FLT.ShowQuestChain and FLT.QuestChain) then return false end
  hooksecurefunc(FLT, "ShowQuestChain", function(qid)
    local p = _G.OneForAllQuestChain
    if not (p and p.rows) then return end
    for i, ids in ipairs(FLT.QuestChain(qid) or {}) do
      local r = p.rows[i]
      if r then
        r.essQid = QUI.ChainStepQuest(ids)
        if not r.essHooked then
          r.essHooked = true
          r:EnableMouse(true)
          r:SetScript("OnMouseUp", function(self)
            if self.essQid and Q.Get(self.essQid) then p:Hide(); QUI.OpenQuest(self.essQid) end
          end)
          r:SetScript("OnEnter", function(self)
            if not (self.essQid and Q.Get(self.essQid)) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(L["Click: open in Essentials Forever > Quests"], 0.8, 0.8, 0.8)
            GameTooltip:Show()
          end)
          r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
      end
    end
  end)
  return true
end
QUI.HookChainPopup()
