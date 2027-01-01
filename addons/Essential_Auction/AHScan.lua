local _, FLT = ..., Essential

-- "Cheap Upgrade Scan" (6.2.13-beta19, user 21.11.2026): a button in the auction house that reads Blizzard's full scan
-- (C_AuctionHouse.ReplicateItems - allowed once every 15 minutes, for all addons together) and keeps the cheapest
-- buyout of every Bind on Equip piece of gear of Data/BoeItems.lua - items with a random bonus ("of the Eagle") once
-- per bonus, which Auctionator cannot (it keeps one price per item ID, tested at the AH 21.11.). Used by Armory > Gear
-- Planner > Cheap Upgrades. A full scan another addon started (Auctionator's "Full Scan") is read along.
-- QoL "ahScan" (on, user 21.11.): off = no button and nothing read. Lean: nothing runs outside the auction house; the
-- scan is read in parts of 1000 auctions per frame. Saved per auction house: OneForAllDB.ahScan[realm-faction] =
-- { t = time, fixed = { [item ID] = copper }, vars = { [item ID] = "...bonus=copper;...bonus=copper" }, fav = { [item ID] = { unit price,
-- count, unit price, count, ... } } } - fav (6.2.18-beta16): the Waylaid Crates and their bundle materials (Data/FavorCrates.lua),
-- the cheapest listings with their stack size, for Professions > Merchant's Favor > Calculator (FavorCalc.lua)

local AS = {}
FLT.AHScan = AS
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local COOLDOWN, BATCH = 900, 1000
AS.gen = 0 -- grows with every finished scan (the Armory rebuilds its list)

local function on() return not (FLT.QoL and FLT.QoL.Get) or FLT.QoL.Get("ahScan") ~= false end
local function realmKey()
  local r = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
  return (r ~= "" and r or "?") .. "-" .. ((UnitFactionGroup and UnitFactionGroup("player")) or "?")
end
local function store(create)
  if type(OneForAllDB) ~= "table" then return nil end
  if create then OneForAllDB.ahScan = OneForAllDB.ahScan or {} end
  return type(OneForAllDB.ahScan) == "table" and OneForAllDB.ahScan[realmKey()] or nil
end
function AS.Data() return store() end

-- the random bonuses (2026-12-24): one text per item, "what follows item:ID in the key=copper;..." - 34,000 keys of 60 letters each
-- were the biggest part of the saved data. A key that does not fit stays in d.var ({ ["item:ID:...bonus"] = copper }, the old form),
-- which is read too. An older Essential finds no bonus prices in d.vars until its next scan.
local function packVars(d, var)
  local parts, left = {}, nil
  for key, p in pairs(var) do
    local id, rest = nil, nil
    if type(key) == "string" then id, rest = key:match("^item:(%d+)([%-%d:]*)$") end
    local n = tonumber(id)
    if n and tostring(n) == id and type(p) == "number" and tonumber(tostring(p)) == p then
      local t = parts[n]; if not t then t = {}; parts[n] = t end
      t[#t + 1] = rest .. "=" .. p
    else left = left or {}; left[key] = p end
  end
  if type(d.vars) ~= "table" then d.vars = {} end
  for id, t in pairs(parts) do
    table.sort(t)
    d.vars[id] = table.concat(t, ";")
  end
  d.var = left
end
-- the bonuses saved in the old form, of every auction house (at the login). An old and a new form of the same scan (a conversion that
-- was cut off): both together, an old Essential's own scan replaced the whole record anyway.
function AS.Convert()
  local all = type(OneForAllDB) == "table" and OneForAllDB.ahScan
  if type(all) ~= "table" then return end
  for _, d in pairs(all) do
    if type(d) == "table" and type(d.var) == "table" then
      local var = d.var
      for id, s in pairs(type(d.vars) == "table" and d.vars or {}) do
        for rest, p in tostring(s):gmatch("([^=;]*)=([^;]+)") do
          local key = "item:" .. id .. rest
          if var[key] == nil then var[key] = tonumber(p) end
        end
      end
      packVars(d, var)
    end
  end
end

-- the BoE item IDs (fixed stats / random bonus), built once when first needed
local fixedSet, randSet, favSet
local FAV_KEEP = 40 -- listings kept per crate / material (the cheapest)
local function sets()
  if fixedSet then return end
  fixedSet, randSet, favSet = {}, {}, {}
  for _, c in ipairs(FLT.FAVOR_CRATES or {}) do
    favSet[c.id] = true
    for _, b in ipairs(c.bundles or {}) do favSet[b[1]] = true end
  end
  local t = FLT.BOE_ITEMS or {}
  for i = 1, #t - 1, 2 do fixedSet[t[i]] = true end
  t = FLT.BOE_RANDOM or {}
  for i = 1, #t - 1, 2 do randSet[t[i]] = true end
end

-- one key per bonus: the item string without enchant, gems, unique ID, level and spec, and without what follows the
-- bonus IDs (the level it dropped at ...): "item:15373::::::0:::::0:2:1234:5678"
function AS.Variant(link)
  local s = type(link) == "string" and link:match("item:[%-%d:]+")
  if not s then return nil end
  local f, n = {}, 0
  for v in (s .. ":"):gmatch("([^:]*):") do n = n + 1; f[n] = v end
  local id = tonumber(f[2])
  if not id then return nil end
  local nb = tonumber(f[14]) or 0
  local out = { "item", f[2], "", "", "", "", "", f[8] or "", "", "", "", f[12] or "", f[13] or "", tostring(nb) }
  for i = 1, nb do out[#out + 1] = f[14 + i] or "" end
  return table.concat(out, ":"), id
end

-- prices of the last scan here: fixed[id] and the bonus variants of an item ID
function AS.Price(id) local d = store(); return d and d.fixed and d.fixed[id] or nil end
function AS.Variants(id)
  local d = store()
  if not d then return nil end
  local out, s = {}, type(d.vars) == "table" and d.vars[id]
  if type(s) == "string" then
    for rest, p in s:gmatch("([^=;]*)=([^;]+)") do out[#out + 1] = { link = "item:" .. id .. rest, p = tonumber(p) } end
  end
  if type(d.var) == "table" then
    for key, p in pairs(d.var) do
      if type(key) == "string" and tonumber(key:match("^item:(%d+)")) == id then out[#out + 1] = { link = key, p = p } end
    end
  end
  return #out > 0 and out or nil
end
function AS.HasVariants(id)
  local d = store()
  if not d then return false end
  return type(d.vars) == "table" and d.vars[id] ~= nil or type(d.var) == "table" and AS.Variants(id) ~= nil
end
function AS.Age() local d = store(); return d and d.t and (time() - d.t) or nil end
-- the cheapest listings of a crate / bundle material: { unit price, count, unit price, count, ... } or nil
function AS.Listings(id) local d = store(); return d and d.fav and d.fav[id] or nil end
function AS.CooldownLeft()
  local last = type(OneForAllDB) == "table" and OneForAllDB.ahScanLast or 0
  return math.max(0, COOLDOWN - (time() - last))
end

-- reading the scan --------------------------------------------------------------------------------------------------
local btn, state, token, progress, lastDone = nil, "idle", 0, 0, -100
-- the three steps the button shows (6.2.14-beta3, user 21.11.: "da passiert 10 sekunden lang gar nichts ... dann bleibt es wieder
-- 5 sekunden stehen"): "waiting" = the server puts the list together (the game tells no progress), "reading" = % of the
-- auctions read, "loading" = items with a random bonus whose link the client still has to load (count left). The loading step
-- ends as soon as the game has sent them all (GET_ITEM_INFO_RECEIVED, only registered then), at the latest after 5 s.
local itemEv = CreateFrame("Frame")
local LOAD_MAX = 5
local updateButton
local function readScan()
  local A = C_AuctionHouse
  if not (A and A.GetNumReplicateItems and A.GetReplicateItemInfo) then return end
  sets()
  token = token + 1
  local my, total, fixed, var, pending, fav = token, A.GetNumReplicateItems() or 0, {}, {}, {}, {}
  local me = UnitName and UnitName("player")
  state, progress = "reading", 0; updateButton()
  if AS.onStart then FLT.SafeCall("AHScan", AS.onStart) end -- (also another addon's scan)
  local function add(t, key, p) if not t[key] or p < t[key] then t[key] = p end end
  local function finish()
    if my ~= token then return end
    -- an empty list (the auction house closed, or nothing came) keeps the old prices
    if total > 0 and type(OneForAllDB) == "table" then
      -- the crates / materials: cheapest listings first, flat { price, count, ... }
      local favOut = {}
      for id, list in pairs(fav) do
        table.sort(list, function(a, b) return a[1] < b[1] end)
        local t = {}
        for k = 1, math.min(#list, FAV_KEEP) do t[#t + 1] = list[k][1]; t[#t + 1] = list[k][2] end
        favOut[id] = t
      end
      OneForAllDB.ahScan = OneForAllDB.ahScan or {}
      local d = { t = time(), fixed = fixed, fav = favOut }
      packVars(d, var)
      OneForAllDB.ahScan[realmKey()] = d
      AS.gen = AS.gen + 1
      -- a short line in the chat when it is done (user 21.11.)
      if FLT.Msg then FLT.Msg(string.format(L["Auction scan complete: %d items scanned."], total)) end
    end
    state, lastDone = "idle", GetTime(); updateButton()
    if AS.onDone then FLT.SafeCall("AHScan", AS.onDone) end -- (the OFA tab shows the new prices)
  end
  local deadline, queued
  -- (6.12.0-beta12: a scan only takes its OWN handler off - an old scan's late timer must not stop a newer scan's loading)
  local handler
  local function stopLoading()
    if itemEv:GetScript("OnEvent") ~= handler then return end
    itemEv:UnregisterEvent("GET_ITEM_INFO_RECEIVED"); itemEv:SetScript("OnEvent", nil)
  end
  local function resolve()
    if my ~= token then stopLoading(); return end
    if state ~= "loading" then return end
    local left = {}
    for _, p in ipairs(pending) do
      local link = A.GetReplicateItemLink and A.GetReplicateItemLink(p[1])
      local key = link and AS.Variant(link)
      if key then add(var, key, p[2]) else left[#left + 1] = p end
    end
    pending = left
    progress = #pending
    if #pending == 0 or GetTime() >= deadline then stopLoading(); finish() else updateButton() end
  end
  local function startLoading()
    state, progress, deadline = "loading", #pending, GetTime() + LOAD_MAX
    updateButton()
    itemEv:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    handler = function() -- comes in bursts: one look at most every 0.2 s
      if queued then return end
      queued = true
      C_Timer.After(0.2, function() queued = false; resolve() end)
    end
    itemEv:SetScript("OnEvent", handler)
    C_Timer.After(0.5, resolve)
    C_Timer.After(LOAD_MAX + 0.05, resolve)
  end
  local function part(first)
    if my ~= token then return end
    local last = math.min(first + BATCH, total) - 1
    for i = first, last do
      -- name, texture, count, quality, usable, level, levelType, minBid, minIncrement, buyout, bid, highBidder,
      -- bidder, owner, ownerFull, saleStatus, itemID, hasAllInfo
      local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, id, hasAll = A.GetReplicateItemInfo(i)
      if id and favSet[id] and buyout and buyout > 0 and owner ~= me then
        local n = math.max(1, count or 1)
        local list = fav[id]; if not list then list = {}; fav[id] = list end
        list[#list + 1] = { math.ceil(buyout / n), n }
      end
      if id and buyout and buyout > 0 and (count or 1) <= 1 and owner ~= me then
        if fixedSet[id] then add(fixed, id, buyout)
        elseif randSet[id] then
          local link = hasAll and A.GetReplicateItemLink and A.GetReplicateItemLink(i)
          local key = link and AS.Variant(link)
          if key then add(var, key, buyout)
          else
            pending[#pending + 1] = { i, buyout }
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
          end
        end
      end
    end
    progress = total > 0 and math.floor((last + 1) / total * 100) or 100; updateButton()
    if last + 1 < total and C_Timer then C_Timer.After(0, function() part(last + 1) end)
    elseif #pending > 0 and C_Timer then startLoading()
    else finish() end
  end
  part(0)
end

local ev = CreateFrame("Frame")
AS.WAIT = 60
local function start()
  if state ~= "idle" or not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then return end
  if type(OneForAllDB) == "table" then OneForAllDB.ahScanLast = time() end
  state = "waiting"; updateButton()
  if AS.onStart then FLT.SafeCall("AHScan", AS.onStart) end -- (the OFA tab hides its list until the scan is done)
  C_AuctionHouse.ReplicateItems()
  -- no answer (another addon's scan is less than 15 minutes old): read what the client has, if anything. 60 s (6.2.14, user 22.11.:
  -- right after logging in on a new day the message came - the server took longer than the 15 s waited before; a late answer
  -- is still read by the event below)
  local my = token
  if C_Timer then C_Timer.After(AS.WAIT, function()
    if state ~= "waiting" or my ~= token then return end
    if (C_AuctionHouse.GetNumReplicateItems() or 0) > 0 then readScan()
    else
      state = "idle"; updateButton(); if FLT.Msg then FLT.Msg(L["The auction house did not answer - another addon may have scanned in the last 15 minutes. Try again later."]) end
      if AS.onDone then FLT.SafeCall("AHScan", AS.onDone) end -- (the OFA tab shows its list again)
    end
  end) end
end
AS.Start = start
-- a scan is under way (6.9.0-beta4, user 03.12.: "beim scan flackert die anzeige ... erst wenn alles fertig geladen ist, die items anzeigen")
function AS.Busy() return state ~= "idle" end

-- the button: left of the favorites star in the search bar ---------------------------------------------------------
-- "12 Min." / "3 Hr." in the client's language (the game's own SecondsToTime)
local function fmtAge(s)
  s = math.max(60, s)
  local t = SecondsToTime and SecondsToTime(s, true, false, 1)
  if type(t) == "string" and t ~= "" then return t end
  return string.format("%d min", math.floor(s / 60))
end
AS.FormatAge = fmtAge
-- what a scan button says while a scan runs; nil when none does
function AS.Label()
  if state == "reading" then return string.format(L["Reading %d%%"], progress)
  elseif state == "loading" then return string.format(L["Loading items (%d)"], progress)
  elseif state == "waiting" then return (L["Waiting for server..."]:gsub("%.+$", ""):gsub("…$", "")) .. string.rep(".", AS.dots or 3) end
end
-- other buttons that show the scan (Ess/Auction.lua's "Sync prices", 2026-12-31): fn() on every change
local watchers = {}
function AS.Watch(fn) watchers[#watchers + 1] = fn end
updateButton = function()
  if state == "waiting" and not AS.dotTicker and C_Timer and C_Timer.NewTicker then -- running dots, so the player sees something is going on (6.7.0-beta16, user 01.12.)
    AS.dotTicker = C_Timer.NewTicker(0.4, function()
      if state ~= "waiting" then AS.dotTicker:Cancel(); AS.dotTicker, AS.dots = nil, nil; return end
      AS.dots = (AS.dots or 0) % 3 + 1; updateButton()
    end)
  end
  for _, fn in ipairs(watchers) do FLT.SafeCall("AHScan", fn) end
  if not btn then return end
  btn._label:SetText(AS.Label() or L["Scan auction"])
  if btn.SetLook then btn:SetLook(state == "idle" and AS.CooldownLeft() == 0) end
end
local function tooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
  GameTooltip:AddLine(L["Scan auction"])
  GameTooltip:AddLine(L["Reads the whole auction house into Essentials Forever: tooltips, Gathering, Mobs, Cheap Upgrades and the Merchant's Favor calculator use these prices."], 1, 1, 1, true)
  GameTooltip:AddLine(L["Blizzard allows a full scan only once every 15 minutes, for all addons together. A full scan of another addon is read along."], 0.7, 0.7, 0.7, true)
  local age = AS.Age()
  GameTooltip:AddLine(age and string.format(L["Last scan here: %s ago"], fmtAge(age)) or L["No scan here yet."], 1, 0.82, 0)
  local left = AS.CooldownLeft()
  if left > 0 then GameTooltip:AddLine(string.format(L["Ready again in about %s."], fmtAge(left)), 1, 0.5, 0.3) end
  GameTooltip:AddLine(L["Can be switched off: Quality of Life > Loot & Vendors."], 0.5, 0.5, 0.5, true)
  GameTooltip:Show()
end
-- 6.7.0-beta11 (user 01.12.: "soll weg und in den Essential tab rein"): the button is made by the auction house's OFA tab (UI/AHTab.lua)
-- in its header; before it stood on the search bar of the Buy page
function AS.MakeButton(parent, blizz)
  if btn then return btn end
  if blizz then -- the game's red auction house button (the OFA tab in the auction house's own look, 6.7.0-beta12)
    btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate"); btn:SetSize(150, 22)
    btn._label = { SetText = function(_, t) btn:SetText(t) end }
    function btn:SetLook(ready) self:SetAlpha(ready and 1 or 0.6) end
  elseif FLT.UI and FLT.UI.GoldButton then btn = FLT.UI.GoldButton(parent, L["Scan auction"], 130, 22, nil, 10)
  else return nil end
  btn:SetScript("OnClick", function(self) if AS.CooldownLeft() == 0 then start() end; tooltip(self) end)
  btn:SetScript("OnEnter", tooltip)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  updateButton()
  return btn
end

ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then FLT.SafeCall("AHScan", AS.Convert)
  elseif e == "AUCTION_HOUSE_SHOW" then
    if not on() then return end
    updateButton()
    ev:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
  elseif e == "AUCTION_HOUSE_CLOSED" then
    ev:UnregisterEvent("REPLICATE_ITEM_LIST_UPDATE")
    if state ~= "idle" then token = token + 1; state = "idle"; updateButton() end
  elseif e == "REPLICATE_ITEM_LIST_UPDATE" then
    -- ours or another addon's full scan: read once (the event can come more than once), the 15 minutes start now
    if state == "reading" or state == "loading" or (state == "idle" and GetTime() - lastDone < 10) then return end
    if state == "idle" and type(OneForAllDB) == "table" then OneForAllDB.ahScanLast = time() end
    FLT.SafeCall("AHScan", readScan)
  end
end)
