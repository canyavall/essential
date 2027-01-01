-- Essential: the Items page: search an item, see how to get it: crafted, quest, reputation, vendor ... (Ess/ItemSources.lua) and the
-- mobs that drop it, best chance first, with a Map button (Ess/Drops.lua).
local _, FLT = ..., Essential
local UI = FLT.UI
local DR, IS = FLT.Ess.Drops, FLT.Ess.ItemSources

local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local C = FLT.Ess.COLORS
local ICON = "Interface\\Icons\\INV_Misc_Bag_07"

local DUI = {}
FLT.Ess.DropsUI = DUI

-- (rank as the game data has it: 1 elite, 2 rare elite, 3 boss, 4 rare)
local RANK = { N"Elite", N"Rare elite", N"Boss", N"Rare" }
local function itemName(id, fallback)
  return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or fallback or ("item " .. id)
end
local function itemIcon(id)
  local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  local ok, tex = pcall(f or error, id)
  return ok and tex or nil
end

-- one mob's row text
function DUI.MobText(m)
  local pct = m.chance and DR.Percent(m.chance) or "?"
  local t = string.format("|cffffd100%s|r  %s", pct, m.name or string.format(L["NPC %d"], m.id or 0))
  local info = {}
  if m.lo and m.lo > 0 then info[#info + 1] = m.lo == m.hi and tostring(m.lo) or (m.lo .. "-" .. m.hi) end
  if m.rank and RANK[m.rank] then info[#info + 1] = L[RANK[m.rank]] end
  info[#info + 1] = DR.ZoneName(m)
  if #info > 0 then t = t .. "  |cff9a968c" .. table.concat(info, "  ·  ") .. "|r" end
  if m.mine then t = t .. "  |cff20ff20" .. string.format(L["you: %d of %d"], m.mine[1], m.mine[2]) .. "|r" end
  return t
end

local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local state = { text = "", selected = nil }
  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Item name, ID or shift-click..."],
    onSearch = function(t) state.text = t; if panel.Refresh then panel:Refresh() end end })
  head:Set(ICON, L["Items"], L["Search an item to see how to get it: drops, crafting, quests, reputations and vendors."])
  panel.box = head.box
  local info = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 12, -66); info:SetTextColor(FLT.TextC(C.GREY[1], C.GREY[2], C.GREY[3]))

  local P
  local function render(hit)
    P.reset()
    if not hit then P.text(L["Search an item at the top right."], nil, C.GREY); P.finish(); return end
    local id = hit.id
    local list, total, quest = DR.Who(id)
    local ways = IS.Get(id, #list)
    local A, SU = FLT.Ess.Auction, FLT.SkillUp
    local price = A and A.Price and A.Price(id) or SU and SU.AHPrice and SU.AHPrice(id)
    P.title(itemName(id, hit.name), (total > 0 and (string.format(L["Dropped by %d mobs"], total) .. "  ·  ") or "") .. L["Item"] .. " " .. id
      .. (price and ("  ·  " .. L["Auction house"] .. ": " .. FLT.Ess.Money(price)) or ""), itemIcon(id))
    if quest then P.text(L["Quest item: drops only while you are on its quest."], "GameFontHighlightSmall", C.GOLD) end
    if #list < total then P.text(string.format(L["The best %d are listed (without mobs friendly to you)."], #list), "GameFontHighlightSmall", C.GREY) end
    if #list == 0 and total > 0 then P.text(L["No mob you can attack drops it."], nil, C.GREY)
    elseif #list == 0 and #ways == 0 then P.text(L["We don't know yet how to get this item."], nil, C.GREY) end
    if state.noDrops then P.text(state.noDrops, "GameFontHighlightSmall", C.GREY) end
    for _, s in ipairs(ways) do
      P.heading(s.title)
      for _, r in ipairs(s.rows) do
        if r.wrap then P.text(r.text)
        else P.link(r.text, nil, nil, r.btn or L["Map"], r.click or r.loc and function() FLT:ShowOnMap(r.loc) end or nil) end
      end
    end
    local function row(m)
      local loc = m.map and { mapID = m.map, x = m.x, y = m.y, name = m.name, label = m.name } or nil
      P.link(DUI.MobText(m), nil, function(tt)
        tt:AddLine(m.name or "?", 1, 0.82, 0)
        if not m.chance then tt:AddLine(L["The chance is not known, or this mob is not among the best ones."], 1, 1, 1, true)
        elseif m.forever then tt:AddLine(L["Chance measured in WoW Forever."], 1, 1, 1, true)
        else tt:AddLine(L["Classic drop chance - Forever can differ."], 1, 1, 1, true) end
        if m.mine then
          tt:AddLine(string.format(L["You: %d of %d corpses (%s)"], m.mine[1], m.mine[2], DR.Percent(m.mine[1] * 100 / m.mine[2])), 0.13, 1, 0.13, true)
        end
      end, L["Map"], loc and function() FLT:ShowOnMap(loc) end or nil)
    end
    for _, s in ipairs({ { false, L["Mobs"] }, { true, L["Bosses, rares and single mobs"] } }) do
      local open
      for _, m in ipairs(list) do
        if (m.single or false) == s[1] then
          if not open then P.heading(s[2]); open = true end
          row(m)
        end
      end
    end
    P.finish()
  end

  P = FLT.Ess.NewPane(panel, { top = -92, onRow = function(r)
    state.selected = r.key; P.markSelected(r.key); render(r.hit)
  end })

  function panel:Refresh()
    local hits, total, empty = {}, 0, L["Type at least 2 letters of an item's name."]
    if #state.text:gsub("%s", "") >= 2 then
      local ok, why = DR.Load() -- (the first search reads the list from disk)
      hits, total = DR.Search(state.text)
      state.noDrops = not ok and string.format(L["The drop list could not be loaded (%s). Turn on \"Essentials Forever: Drop data\" in the AddOns list."], tostring(why or "?")) or nil
      empty = state.noDrops or L["No item with that name."]
    end
    info:SetText(total > #hits and string.format(L["%d items, the first %d shown"], total, #hits) or total > 0 and string.format(L["%d items"], total) or "")
    local sel
    for i, h in ipairs(hits) do
      local r = P.row(i); r.key, r.hit = h.id, h
      r.name:SetText(itemName(h.id, h.name))
      local tag = IS.Tag(h.id)
      r.sub:SetText(L["Item"] .. " " .. h.id .. (tag and ("  ·  " .. tag) or ""))
      if h.id == state.selected then sel = h end
    end
    P.endRows(#hits, empty)
    sel = sel or hits[1]
    state.selected = sel and sel.id
    render(sel)
    P.markSelected(state.selected)
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)

  -- shift-click an item while the search box has the cursor
  if hooksecurefunc then
    local function insert(link)
      if type(link) ~= "string" or not (head.box.HasFocus and head.box:HasFocus()) then return end
      local id = link:match("item:(%d+)")
      if id then head.box:SetText(id) end
    end
    if type(ChatFrameUtil) == "table" and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", insert)
    elseif ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insert) end
  end

  DUI._panel, DUI._state = panel, state
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essdrops", glyph = ICON, label = N"Items", order = 13, tabWidth = 80, create = createPanel })

-- open the page, on an item's name, ID or link when given
function DUI.Open(text)
  FLT:OpenPanel("essdrops")
  if DUI._panel and text then DUI._panel.box:SetText(tostring(text)) end
end
