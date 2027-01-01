-- Essential: auction prices without Auctionator. Every full scan (Essential's "Cheap Upgrade Scan" button or any
-- other addon's) and every search on the auction house's Browse page is read into EssAuctionDB: the cheapest unit
-- buyout per item ID, with one low per day for the price history. Feeds the tooltip line, the Auction tab and,
-- through FLT.Ess.AuctionAPI (same call shape OneForAll uses for Auctionator), Skill-Up, Favor Calculator and
-- the disenchant values. Shopping lists from Skill-Up land here too and are searched from the Auction tab.
local _, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local A = {}
FLT.Ess.Auction = A

local DAY, KEEP_DAYS, BATCH = 86400, 14, 1000
local DEFAULTS = { tip = true }

function A.Settings() return FLT.Ess.Sub("auction", DEFAULTS) end

local function realmKey()
  local r = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
  return (r ~= "" and r or "?") .. "-" .. ((UnitFactionGroup and UnitFactionGroup("player")) or "?")
end
A.RealmKey = realmKey

-- EssAuctionDB = { v = 1, items = { [realm-faction] = { [itemID] = "p\tq\tt\tr\tlv\til\ta\tname\tday:low,day:low" } },
-- lastScan = { [realm-faction] = time }, lists = { [name] = { { name, n }, ... } } }
-- An item read out (A.Get): { p = copper, q = quantity, t = time, r = rarity, lv = required level, il = item level, a = auctions,
-- n = name, h = { [day] = low } }. A copy: A.Put(id, e) writes a changed one back.
-- (2026-12-24) one text per item: as two tables each, a big auction house took 8 MB and 0.1 s of every login. What was saved
-- before (db.realms, one table per item) is taken over by convert(); an item that does not fit the text (a field we do not know,
-- an odd value) stays a table, and everything here reads both. db.items is a new name on purpose: an older Essential does not
-- see these prices, but does not trip over them either, and what it saves to db.realms meanwhile is added at the next login.
-- (r / lv / il, 2026-12-20: the Auction tab browses by type, level and rarity like the auction house - kept with the price, so the
-- filters work without asking the server for thousands of items)
local FIELDS = { "p", "q", "t", "r", "lv", "il", "a" } -- the numbers, in the text's order
local KNOWN = { n = true, h = true }
for _, k in ipairs(FIELDS) do KNOWN[k] = true end
local LINE = "^" .. ("([^\t]*)\t"):rep(#FIELDS) .. "([^\t]*)\t([^\t]*)$"
local function plain(v) return type(v) == "number" and tonumber(tostring(v)) == v end -- a number its text gives back exactly

-- the text of an entry; nil when it does not fit into one
local function pack(e)
  for k in pairs(e) do if not KNOWN[k] then return nil end end
  local out = {}
  for i, k in ipairs(FIELDS) do
    local v = e[k]
    if v ~= nil and not plain(v) then return nil end
    out[i] = v or ""
  end
  local n, h = e.n, ""
  if n ~= nil and (type(n) ~= "string" or n == "" or n:find("[\t\r\n]")) then return nil end
  if e.h ~= nil then
    if type(e.h) ~= "table" then return nil end
    local days = {}
    for day, low in pairs(e.h) do
      if not plain(day) or not plain(low) then return nil end
      days[#days + 1] = day
    end
    table.sort(days)
    for i, day in ipairs(days) do days[i] = day .. ":" .. e.h[day] end
    h = #days > 0 and table.concat(days, ",") or "-" -- ("-": an empty history)
  end
  out[#FIELDS + 1], out[#FIELDS + 2] = n or "", h
  return table.concat(out, "\t")
end
-- the entry of a text (a table is one already); noHistory: without h, for the walks through all of them
local function unpackEntry(s, noHistory)
  if type(s) == "table" then return s end
  if type(s) ~= "string" then return nil end
  local p, q, t, r, lv, il, a, n, h = s:match(LINE)
  if not p then return nil end
  local e = { p = tonumber(p), q = tonumber(q), t = tonumber(t), r = tonumber(r), lv = tonumber(lv), il = tonumber(il), a = tonumber(a),
    n = n ~= "" and n or nil }
  if not noHistory and h ~= "" then
    e.h = {}
    for day, low in h:gmatch("([^:,]+):([^,]+)") do e.h[tonumber(day)] = tonumber(low) end
  end
  return e
end
local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
A._pack, A._unpack = pack, unpackEntry -- (tests)

-- two records of the same item (the old and the new format both had one): the newer one, with the days of both
local function merge(a, b)
  if type(a.t) ~= "number" or type(b.t) == "number" and b.t > a.t then a, b = b, a end
  for k, v in pairs(b) do if a[k] == nil then a[k] = v end end
  if type(a.h) == "table" and type(b.h) == "table" and a.h ~= b.h then
    for day, low in pairs(b.h) do
      local have = a.h[day]
      if have == nil or type(have) == "number" and type(low) == "number" and low < have then a.h[day] = low end
    end
  end
  return a
end

-- db.realms (one table per item, before 2026-12-24) into db.items. An item leaves the old place only after it is in the new one,
-- so a conversion that stopped half way goes on at the next login; what is no item stays where it is.
local converted
local function convert(db)
  converted = db
  if type(db.realms) ~= "table" then return end
  for realm, old in pairs(db.realms) do
    if type(old) == "table" then
      local new = db.items[realm]
      if type(new) ~= "table" then new = {}; db.items[realm] = new end
      for id, e in pairs(old) do
        if type(e) == "table" then
          local have = unpackEntry(new[id])
          if have then e = merge(e, have) end
          local s = pack(e)
          new[id] = s and same(unpackEntry(s), e) and s or e
          old[id] = nil
        end
      end
      if next(old) == nil then db.realms[realm] = nil end
    end
  end
  if next(db.realms) == nil then db.realms = nil end
end

function A.DB()
  if type(EssAuctionDB) ~= "table" then EssAuctionDB = {} end
  local db = EssAuctionDB
  db.v = db.v or 1
  db.items = type(db.items) == "table" and db.items or {}
  if converted ~= db then convert(db) end
  db.lastScan = type(db.lastScan) == "table" and db.lastScan or {}
  db.lists = type(db.lists) == "table" and db.lists or {}
  return db
end
-- [itemID] = its text, of this auction house: to count them. The rest reads through the functions below.
function A.Prices()
  local db, k = A.DB(), realmKey()
  db.items[k] = type(db.items[k]) == "table" and db.items[k] or {}
  return db.items[k]
end
function A.Get(id) return id and unpackEntry(A.Prices()[id]) or nil end
function A.Put(id, e) A.Prices()[id] = pack(e) or e end
function A.Price(id)
  local s = id and A.Prices()[id]
  if type(s) == "string" then return tonumber(s:match("^[^\t]*")) end
  return type(s) == "table" and s.p or nil
end
-- for id, e in A.Each(): every item, without the history (A.Get has it). The entries are kept as long as someone shows them.
local light, lightOf = setmetatable({}, { __mode = "v" }), setmetatable({}, { __mode = "k" }) -- (the text an entry was made from)
function A.Each()
  local prices, id, s = A.Prices(), nil, nil
  return function()
    repeat
      id, s = next(prices, id)
      if id == nil then return nil end
      local e = light[id]
      if not e or lightOf[e] ~= s then
        e = unpackEntry(s, true)
        light[id] = e
        if e then lightOf[e] = s end
      end
      if e then return id, e end
    until false
  end
end
-- the item ID of a name (as the auction house writes it)
function A.IdOf(name)
  if type(name) ~= "string" or name == "" then return nil end
  local find = "\t" .. name .. "\t"
  for id, s in pairs(A.Prices()) do
    if type(s) == "string" and s:find(find, 1, true) or type(s) == "table" and s.n == name then return id end
  end
end
function A.AgeDays(id) local e = A.Get(id); return e and e.t and math.floor((time() - e.t) / DAY) or nil end
function A.LastScan() return A.DB().lastScan[realmKey()] end

-- what the game knows of an item right now: rarity, required level, item level (nil when it is not loaded yet)
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local function itemLevels(id)
  if not GetItemInfo then return nil end
  local ok, name, _, q, il, lv = pcall(GetItemInfo, id)
  if ok and name then return q, lv, il end
end

-- type and subtype of an item (no server question): { cls, sub, clsName, subName, icon }, kept for the session
local Instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local kinds = {}
function A.Kind(id)
  local k = kinds[id]
  if k then return k end
  if not Instant then return nil end
  local ok, _, clsName, subName, _, icon, cls, sub = pcall(Instant, id)
  if not ok or not cls then return nil end
  k = { cls = cls, sub = sub, clsName = clsName, subName = subName, icon = icon }
  kinds[id] = k
  return k
end
-- an entry's rarity and levels, filled from the game when the scan did not have them (true = something new was filled)
function A.Fill(id, e)
  e = e or A.Get(id)
  -- (2026-12-21) the scan's rarity is -1 for items the game had not loaded yet (every name showed white): -1 counts as unknown
  if e and e.r and e.r < 0 then e.r = nil end
  if not e or (e.r and e.lv) then return false end
  local q, lv, il = itemLevels(id)
  if q == nil or q < 0 then return false end
  e.r, e.lv, e.il = e.r or q, e.lv or lv or 0, e.il or il
  local kept = A.Get(id) -- (e can be one of A.Each, without the history)
  if kept then kept.r, kept.lv, kept.il = e.r, e.lv, e.il; A.Put(id, kept) end
  return true
end

local listeners = {}
function A.OnUpdate(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do FLT.SafeCall("Auction", fn) end end
A.Changed = changed

-- one batch of prices seen at the same moment: { [itemID] = { p, q, n } }
-- shared: from a guild member's scan (Ess/AuctionShare.lua): only prices older than now are replaced, and the caller tells the change
function A.Record(seen, now, shared)
  now = now or time()
  local prices, d, cut = A.Prices(), math.floor(now / DAY), math.floor(now / DAY) - KEEP_DAYS
  local n = 0
  for id, s in pairs(seen) do
    local e = unpackEntry(prices[id]) or {}
    if shared and type(e.t) == "number" and e.t >= now then e = nil end
    if e then
      e.p, e.q, e.t = s[1], s[2], now
      if s[3] then e.n = s[3] end
      if s[4] and s[4] >= 0 then e.r = s[4] elseif e.r and e.r < 0 then e.r = nil end
      if s[5] then e.a = s[5] end
      if not e.lv then local _, lv, il = itemLevels(id); if lv then e.lv, e.il = lv, il end end
      if type(e.h) ~= "table" then e.h = {} end
      if not e.h[d] or s[1] < e.h[d] then e.h[d] = s[1] end
      for day in pairs(e.h) do if type(day) == "number" and day < cut then e.h[day] = nil end end
      prices[id] = pack(e) or e
      n = n + 1
    end
  end
  if n > 0 and not shared then changed() end
  return n
end

-- s = { cheapest unit price, quantity, name, rarity, auctions }
local function add(seen, id, unit, qty, name, quality, auctions)
  local s = seen[id]
  if quality and quality < 0 then quality = nil end -- -1: the game has not loaded the item yet
  if not s then seen[id] = { unit, qty, name, quality, auctions }; return end
  if unit < s[1] then s[1] = unit end
  s[2] = s[2] + qty
  if name and not s[3] then s[3] = name end
  if quality and not s[4] then s[4] = quality end
  if auctions then s[5] = (s[5] or 0) + auctions end
end

-- full scan (C_AuctionHouse.ReplicateItems): read in parts so the frame rate holds -------------------------------
local reading, lastRead, token = false, -100, 0
function A.ReadReplicate(done)
  local AH = C_AuctionHouse
  if reading or not (AH and AH.GetNumReplicateItems and AH.GetReplicateItemInfo) then return false end
  local total = AH.GetNumReplicateItems() or 0
  if total == 0 then return false end
  reading, token = true, token + 1
  local my, seen = token, {}
  local function part(first)
    if my ~= token then reading = false; return end
    local last = math.min(first + BATCH, total) - 1
    for i = first, last do
      local name, _, count, quality, _, _, _, _, _, buyout, _, _, _, _, _, _, id = AH.GetReplicateItemInfo(i)
      if id and buyout and buyout > 0 then
        local n = math.max(1, count or 1)
        add(seen, id, math.ceil(buyout / n), n, name ~= "" and name or nil, type(quality) == "number" and quality or nil, 1)
      end
    end
    if last + 1 < total then C_Timer.After(0, function() part(last + 1) end); return end
    local now = time()
    local n = A.Record(seen, now)
    A.DB().lastScan[realmKey()] = now
    if A.OnScan then FLT.SafeCall("Auction", A.OnScan, now) end
    reading, lastRead = false, GetTime()
    if FLT.Msg then FLT.Msg(string.format(L["Essentials Forever: auction prices updated for %d items."], n)) end
    if done then done(n) end
  end
  part(0)
  return true
end
function A.StopReading() token = token + 1; reading = false end

-- Browse page results: the cheapest listing of every item on the page
function A.ReadBrowse()
  local AH = C_AuctionHouse
  if not (AH and AH.GetBrowseResults) then return 0 end
  local ok, results = pcall(AH.GetBrowseResults)
  if not ok or type(results) ~= "table" then return 0 end
  local seen = {}
  for _, r in ipairs(results) do
    local id = r.itemKey and r.itemKey.itemID
    if id and r.minPrice and r.minPrice > 0 then
      local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
      add(seen, id, r.minPrice, r.totalQuantity or 0, name)
    end
  end
  return A.Record(seen)
end

-- Starts a full scan through Essential's own scanner (it owns the 15 minute cooldown and the button)
-- "Sync prices" under the auction house window (every tab): a full scan into Essential's prices
function A.SyncButton()
  local ah = AuctionHouseFrame
  if A._sync or type(ah) ~= "table" then return A._sync end
  local b = CreateFrame("Button", nil, ah, "UIPanelButtonTemplate")
  b:SetSize(150, 22)
  b:SetPoint("TOPRIGHT", ah, "BOTTOMRIGHT", -6, -2)
  b:SetText(L["Sync prices"])
  b:SetScript("OnClick", function()
    local ok, why = A.Scan()
    if FLT.Msg then FLT.Msg(ok and L["Syncing auction prices..."] or why) end
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
    GameTooltip:AddLine(L["Sync prices"])
    GameTooltip:AddLine(L["Reads the whole auction house into Essentials Forever: tooltips, Gathering and Mobs use these prices. Blizzard allows one full scan every 15 minutes."], 1, 1, 1, true)
    local last = A.LastScan()
    GameTooltip:AddLine(last and string.format(L["Last sync: %s"], date("%d.%m. %H:%M", last)) or L["Never synced on this realm."], 0.7, 0.7, 0.7)
    local S = FLT.AHScan
    local left = S and S.CooldownLeft and S.CooldownLeft() or 0
    if left > 0 then GameTooltip:AddLine(string.format(L["Ready in %d min."], math.ceil(left / 60)), 1, 0.5, 0.3) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- (2026-12-31, user: "should have a loader or something so the user knows is syncing"): the scan's step on the button
  local S = FLT.AHScan
  local function show()
    local label = S and S.Label and S.Label()
    b:SetText(label or L["Sync prices"])
    b:SetEnabled(not label)
  end
  if S and S.Watch then S.Watch(show) end
  show()
  A._sync = b
  return b
end

function A.Scan()
  local S = FLT.AHScan
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return false, L["Open the auction house first."] end
  if not (S and S.Start) then return false, L["The scanner is not available."] end
  local left = S.CooldownLeft and S.CooldownLeft() or 0
  if left > 0 then return false, string.format(L["Blizzard allows a full scan every 15 minutes. Ready in %d min."], math.ceil(left / 60)) end
  S.Start()
  return true
end

-- Auctionator-shaped API for OneForAll's price code (SkillUp.lua picks it when Auctionator is not loaded) -------
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local dbListeners = {}
A.OnUpdate(function() for _, fn in ipairs(dbListeners) do FLT.SafeCall("Auction", fn) end end)
FLT.Ess.AuctionAPI = {
  GetAuctionPriceByItemID = function(_, id) return A.Price(id) end,
  GetAuctionPriceByItemLink = function(_, link) return A.Price(idOf(link)) end,
  GetAuctionAgeByItemID = function(_, id) return A.AgeDays(id) end,
  RegisterForDBUpdate = function(_, fn) if type(fn) == "function" then dbListeners[#dbListeners + 1] = fn end end,
  ConvertToSearchString = function(_, term)
    if type(term) ~= "table" or type(term.searchString) ~= "string" then return nil end
    return { term.searchString, tonumber(term.quantity) or 0 }
  end,
  CreateShoppingList = function(_, name, terms)
    if type(name) ~= "string" or type(terms) ~= "table" then error("bad shopping list") end
    -- (2026-12-22) each entry also keeps its item ID and how many were in the bags, so the Shopping list panel beside the auction
    -- house (Ess/ShopPanel.lua) ticks off what you buy: { name, amount, itemID, bag count, bought }
    local list = {}
    for _, t in ipairs(terms) do
      if type(t) == "table" and t[1] then
        local e = { t[1], t[2] or 0 }
        local SP = FLT.Ess.ShopPanel
        local id = SP and SP.ItemID(e)
        if id then e[4] = SP._bagCount(id) end
        list[#list + 1] = e
      end
    end
    A.DB().lists[name] = list
    A.Settings().shopList, A.Settings().shopPanel = name, true -- the new list is the one shown at the auction house
    if FLT.Msg then FLT.Msg(string.format(L["Essentials Forever: shopping list \"%s\" saved - it shows beside the auction house."], name)) end
    changed()
    if FLT.Ess.ShopPanel then FLT.Ess.ShopPanel.Update() end
  end,
}

-- tooltip line ----------------------------------------------------------------------------------------------------
local function money(c) return FLT.QoL and FLT.QoL.Money and FLT.QoL.Money(c) or (GetMoneyString and GetMoneyString(c)) or tostring(c) end
A.Money = money
function A.TipLine(id)
  local e = A.Get(id)
  if not e then return nil end
  local age = math.floor((time() - (e.t or 0)) / DAY)
  local when = age <= 0 and L["today"] or age == 1 and L["yesterday"] or string.format(L["%d days ago"], age)
  return L["Auction"] .. " |cff9a968c(" .. when .. ")|r", money(e.p)
end
local function onItemTooltip(tt)
  if not A.Settings().tip or not tt or not tt.GetItem then return end
  if type(Auctionator) == "table" then return end -- Auctionator writes its own line
  local _, link = tt:GetItem()
  link = FLT.Str and FLT.Str(link) or (type(link) == "string" and link or nil)
  local left, right = A.TipLine(idOf(link))
  if left then tt:AddDoubleLine(left, right, 1, 0.82, 0, 1, 1, 1) end
end
A.OnItemTooltip = onItemTooltip

-- bag slot -> { id, n, link } (nil when empty)
local function slotItem(bag, slot)
  local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
  if type(info) ~= "table" or not info.itemID then return nil end
  return { id = info.itemID, n = info.stackCount or 1, link = info.hyperlink, bound = info.isBound }
end
-- a stack in the bags: its whole value under the price line (every bag addon shows bag items with SetBagItem)
function A.OnBagItem(tt, bag, slot)
  if not A.Settings().tip or type(Auctionator) == "table" then return end
  local it = slotItem(bag, slot)
  local p = it and it.n > 1 and A.Price(it.id)
  if not p then return end
  tt:AddDoubleLine(string.format(L["Stack (x%d)"], it.n), money(p * it.n), 1, 0.82, 0, 1, 1, 1)
  tt:Show()
end

-- events: only while the auction house is open ----------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:RegisterEvent("PLAYER_LOGIN")
local AH_EVENTS = { "REPLICATE_ITEM_LIST_UPDATE", "BROWSE_RESULTS_UPDATED", "BROWSE_RESULTS_ADDED" }
ev:SetScript("OnEvent", function(self, e)
  if e == "PLAYER_LOGIN" then
    A.DB()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
      TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
        if tt == GameTooltip or tt == ItemRefTooltip then onItemTooltip(tt) end
      end)
    end
    if hooksecurefunc and GameTooltip and GameTooltip.SetBagItem then hooksecurefunc(GameTooltip, "SetBagItem", A.OnBagItem) end
  elseif e == "AUCTION_HOUSE_SHOW" then
    pcall(A.SyncButton)
    -- (pcall: the Forever client has no BROWSE_RESULTS_* events; registering an unknown event errors)
    for _, x in ipairs(AH_EVENTS) do pcall(self.RegisterEvent, self, x) end
  elseif e == "AUCTION_HOUSE_CLOSED" then
    for _, x in ipairs(AH_EVENTS) do pcall(self.UnregisterEvent, self, x) end
    A.StopReading()
  elseif e == "REPLICATE_ITEM_LIST_UPDATE" then
    -- comes more than once per scan; ours or another addon's scan, read once
    if GetTime() - lastRead > 10 then A.ReadReplicate() end
  else
    A.ReadBrowse()
  end
end)


