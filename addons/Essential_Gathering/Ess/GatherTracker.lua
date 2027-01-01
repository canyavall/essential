-- Essential: the farming tracker (2026-12-22 as gathering tracker, user: "the same window we have for instances ... to see the herbs
-- gathered, amount, and gold x hour and value"; since 2026-12-23 for kills and their loot too: "without blowing an insane amount of
-- items in the dialog"). The shared tracker window (Ess/TrackerWindow.lua of the core): it shows while a session runs (Ess/Gather.lua,
-- Ess/Farm.lua) - head with the zone, one row per category, the best items of the unfolded ones below, foot with the session's time,
-- its value and gold per hour. It hides when the session ends (G.IDLE without a kill or gather, or Stop) and in instances; X hides it
-- until the next session. Switch: Quality of Life > Gathering nodes. The clock ticks once a second only while it is shown.
local _, FLT = ..., Essential
local TW = FLT.Ess.TrackerWindow
local G, F = FLT.Ess.Gather, FLT.Ess.Farm
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local T = {}
FLT.Ess.GatherTracker = T
T.MAX_ITEMS = 3   -- items under an unfolded category
T.TIP_ITEMS = 15
local KIND_ICON = { herb = "Interface\\Icons\\INV_Misc_Flower_02", mine = "Interface\\Icons\\INV_Pick_02",
  fish = "Interface\\Icons\\INV_Fishingpole_02" }
local KILL_ICON = "Interface\\Icons\\INV_Sword_04"
-- folds = it can be unfolded; the others stay one line
T.CAT = {
  gathered = { label = "Ores & herbs", icon = "Interface\\Icons\\INV_Misc_Flower_02", folds = true },
  materials = { label = "Cloth & materials", icon = "Interface\\Icons\\INV_Fabric_Linen_01", folds = true },
  valuable = { label = "Valuable", icon = "Interface\\Icons\\INV_Misc_Gem_01", folds = true },
  other = { label = "Other items", icon = "Interface\\Icons\\INV_Misc_Bag_08" },
  trash = { label = "Trash", icon = "Interface\\Icons\\INV_Misc_Bone_01" },
}

local DEFAULTS = { enabled = true }
function T.Settings()
  local s = FLT.Ess.Sub("gatherTracker", DEFAULTS)
  s.shut = s.shut or {} -- { [category] = true } folded
  return s
end

-- what the window shows for session s at time now: F.Session's sums and
--   { secs, perHour, n, kills, kind, zone, nodes = { { name, n } } }
-- secs: from the first kill or gather to now while it runs (to the last one once it ended), at least a minute
function T.Summary(s, now)
  now = now or time()
  local running = not s.closed and now - (s.last or 0) <= G.IDLE
  local r = F.Session(s, true)
  r.secs = math.max(60, (running and now or s.last or now) - (s.start or now))
  r.perHour, r.n, r.kills = r.value * 3600 / r.secs, s.n or 0, s.kills or 0
  r.nodes = {}
  for name, n in pairs(s.nodes or {}) do r.nodes[#r.nodes + 1] = { name = name, n = n } end
  table.sort(r.nodes, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
  local kn
  for k, c in pairs(s.kinds or {}) do if not kn or c > kn then r.kind, kn = k, c end end
  r.zone = s.zone or "?"
  return r
end

T.Clock = TW.Clock
-- the two largest coins (no silver from 1000 gold on: a small column, like the dungeon tracker's)
function T.ShortMoney(c)
  c = (tonumber(c) or 0) + 0.5
  return FLT.Ess.ShortMoney(c, c >= 1000 * 10000)
end

local function itemName(id)
  local it = G.DB().items[id]
  return (it and it.name) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
end
local function itemIcon(id)
  return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function qualityHex(id)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[F.Item(id).q]
  return c and c.hex or "|cffffffff"
end
local NO_PRICE = "|cff7f7f7f-|r"

-- the rows for sum (T.Summary), per = nodes an item came from (G.NodeCounts):
-- { { cat, c } a category, { item, nodes } an item of the one above, { text } "+5 more", { coin } }
function T.Rows(sum, per)
  local out, shut = {}, T.Settings().shut
  if sum.coin > 0 then out[1] = { coin = sum.coin } end
  for _, cat in ipairs(F.CATS) do
    local c = sum.cats[cat]
    if c then
      out[#out + 1] = { cat = cat, c = c }
      if T.CAT[cat].folds and not shut[cat] then
        for i = 1, math.min(#c.items, T.MAX_ITEMS) do out[#out + 1] = { item = c.items[i], nodes = per and per[c.items[i].id] } end
        if #c.items > T.MAX_ITEMS then out[#out + 1] = { text = string.format(L["+%d more"], #c.items - T.MAX_ITEMS), cat = cat, c = c } end
      end
    end
  end
  return out
end

-- the window -------------------------------------------------------------------------------------------------------------
local frame, holder, dismissed = nil, {}, nil -- dismissed: the session whose tracker was closed with X
local function goldLine(left, v) GameTooltip:AddDoubleLine(left, T.ShortMoney(v), 0.85, 0.85, 0.85, 1, 1, 1) end
local function rowTip(r)
  local d = r.d
  if not d or d.coin then return false end
  if d.item then
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(d.item.id) end
    if d.nodes then GameTooltip:AddLine(d.nodes == 1 and L["From 1 node"] or string.format(L["From %d nodes"], d.nodes), 0.78, 0.70, 0.48) end
    return
  end
  GameTooltip:AddLine(L[T.CAT[d.cat].label], 1, 0.82, 0.2)
  for i = 1, math.min(#d.c.items, T.TIP_ITEMS) do
    local it = d.c.items[i]
    GameTooltip:AddDoubleLine(it.q .. " x " .. qualityHex(it.id) .. itemName(it.id) .. "|r", it.v and T.ShortMoney(it.v) or NO_PRICE, 0.85, 0.85, 0.85, 1, 1, 1)
  end
  if #d.c.items > T.TIP_ITEMS then GameTooltip:AddLine(string.format(L["+%d more"], #d.c.items - T.TIP_ITEMS), 0.6, 0.6, 0.6) end
  if T.CAT[d.cat].folds then GameTooltip:AddLine(L["Click: fold or unfold"], 0.6, 0.6, 0.6) end
end

local function build()
  frame = TW.New({ name = "EssentialGatherTracker", place = { -500, -220 }, settings = T.Settings, foot = { "Time", "Value", "Per hour" },
    onClose = function() dismissed = G.Running(); T.Update() end,
    closeTip = L["Hide until the next session"], closeNote = L["Switch it off in Quality of Life > Gathering nodes."],
    stop = { tip = L["Stop session"], fn = function() G.EndSession(); T.Update() end, note = string.format(
      L["Ends the running session now; your next gather or your next kills start a new one. Sessions also end by themselves after %d minutes without either."], G.IDLE / 60) },
    onHead = function() if FLT.Ess.GatherUI and FLT.Ess.GatherUI.Open then FLT.Ess.GatherUI.Open("sessions") end end,
    headTip = function() -- the creatures and nodes of this session
      local s = G.Running()
      if not s then return false end
      GameTooltip:AddLine(s.zone or "?", 1, 0.82, 0.2)
      local ids = {}
      for id in pairs(s.mobs or {}) do ids[#ids + 1] = id end
      table.sort(ids, function(a, b) if s.mobs[a] ~= s.mobs[b] then return s.mobs[a] > s.mobs[b] end return a < b end)
      for i = 1, math.min(#ids, T.TIP_ITEMS) do GameTooltip:AddDoubleLine(F.MobName(ids[i]), s.mobs[ids[i]], 0.85, 0.85, 0.85, 1, 1, 1) end
      for _, nd in ipairs(T.Summary(s).nodes) do GameTooltip:AddDoubleLine(nd.name, nd.n, 0.78, 0.70, 0.48, 1, 1, 1) end
      GameTooltip:AddLine(L["Click: the Farming tab"], 0.6, 0.6, 0.6)
    end,
    footTip = function()
      local s = G.Running()
      if not s then return false end
      local sum = T.Summary(s)
      GameTooltip:AddLine(L["Value"], 1, 0.82, 0.2)
      goldLine(L["Coin"], sum.coin)
      goldLine(L["Vendor"], sum.sure)
      goldLine(L["Sure"], sum.coin + sum.sure)
      goldLine(L["Auction house, if it sells"], sum.hoped)
      if sum.missing > 0 then
        GameTooltip:AddLine(string.format(L["%d items without a price (not counted)."], sum.missing), 0.6, 0.6, 0.6, true)
      end
    end,
    rowTip = rowTip,
    rowClick = function(r)
      local cat = r.d and r.d.cat
      if not (cat and T.CAT[cat].folds) then return end
      local shut = T.Settings().shut
      shut[cat] = not shut[cat] or nil
      GameTooltip:Hide(); T.Update()
    end })
end

-- "84 kills  ·  23 gathers"
local function countText(kills, n)
  local t = {}
  if kills > 0 then t[1] = string.format(kills == 1 and L["%d kill"] or L["%d kills"], kills) end
  if n > 0 then t[#t + 1] = string.format(n == 1 and L["%d gather"] or L["%d gathers"], n) end
  return table.concat(t, "  ·  ")
end
T.CountText = countText

-- paints session s
function T.Paint(s, now)
  if not frame then build() end
  local sum = T.Summary(s, now)
  frame.icon:SetTexture(sum.kills > sum.n and KILL_ICON or KIND_ICON[sum.kind] or KIND_ICON.herb)
  frame.title:SetText(sum.zone)
  frame.sub:SetText(countText(sum.kills, sum.n))
  local rows = T.Rows(sum, (G.NodeCounts(s)))
  for i, d in ipairs(rows) do
    local r = frame.Row(i)
    r.d = d
    r.Indent((d.item or d.text) and 12 or 0)
    r.icon:SetShown(not d.text)
    if d.coin then
      r.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01"); r.name:SetText(L["Coin"]); r.qty:SetText(""); r.val:SetText(T.ShortMoney(d.coin))
    elseif d.item then
      local it = d.item
      r.icon:SetTexture(itemIcon(it.id))
      r.name:SetText(qualityHex(it.id) .. itemName(it.id) .. "|r" .. (d.nodes and (" |cffc8b27a(" .. d.nodes .. ")|r") or ""))
      r.qty:SetText("x" .. it.q); r.val:SetText(it.v and T.ShortMoney(it.v) or NO_PRICE)
    elseif d.text then
      r.name:SetText("|cff8f8a80" .. d.text .. "|r"); r.qty:SetText(""); r.val:SetText("")
    else
      local cat = T.CAT[d.cat]
      -- (fishing is no ore or herb)
      local label = d.cat == "gathered" and s.kinds and s.kinds.fish and "Gathered" or cat.label
      r.icon:SetTexture(cat.icon); r.name:SetText("|cffffd133" .. L[label] .. "|r")
      r.qty:SetText("x" .. d.c.q); r.val:SetText(d.c.v > 0 and T.ShortMoney(d.c.v) or NO_PRICE)
    end
  end
  frame.Finish(#rows, #rows == 0 and L["Nothing looted yet"] or nil)
  frame.cells[1]:SetText(T.Clock(sum.secs))
  frame.cells[2]:SetText(T.ShortMoney(sum.value))
  frame.cells[3]:SetText(T.ShortMoney(sum.perHour))
  return sum
end

-- shown while a session runs (and the switch is on, and it was not closed for this session)
function T.Wanted()
  local s = G.Running()
  if not (s and T.Settings().enabled) or s == dismissed or F.Away() then return nil end
  return s
end
function T.Update()
  local s = T.Wanted()
  if s then T.Paint(s) end
  TW.Run(holder, frame, s ~= nil, "GatherTracker", T.Update)
end
T._frame = function() return frame end -- (tests)
T._reset = function() dismissed = nil; TW.Run(holder, frame, false) end -- (tests)

G.OnUpdate(function() T.Update() end)
-- after a reload a session may still be running
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() FLT.SafeCall("GatherTracker", T.Update) end)

-- the switch: Quality of Life > Gathering nodes
local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local g = group(c, "Gathering nodes")
  check(g, "Farming tracker", "A small window while you farm: kills, loot, its value and gold per hour.",
    "Like the dungeon tracker; it shows with your first herb, vein or catch, or your fifth kill within a few minutes, and hides when the session ends.", nil, nil,
    function() return T.Settings().enabled end, function(v) T.Settings().enabled = v; T.Update() end)
end
