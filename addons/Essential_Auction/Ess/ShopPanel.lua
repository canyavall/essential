-- Essential: the shopping list beside the auction house (2026-12-22, user: "check if we can add a tab in the auction with the
-- shopping list items and help to buy them fast"). Skill-Up, Profit, the Crafting List and the Favor calculator send their
-- shopping lists here when Auctionator is not installed (SkillUp.lua SU.SendShopping -> FLT.Ess.AuctionAPI.CreateShoppingList).
-- The panel docks to the right of the auction house so it stays in view on the Buy page (a tab of its own would hide the page you
-- buy on): one row per item with what is still to buy and its price; a click opens that item's buy page with the amount filled in,
-- "Buy next" goes to the next item not bought yet. What you buy is counted (the auction house's purchase calls, and the bags), so
-- the list ticks itself off; right-click a row ticks it by hand. X hides it; the "Shopping list" button under the auction house
-- brings it back. Lean: built at the first AUCTION_HOUSE_SHOW, its events only while the auction house is open.
local _, FLT = ..., Essential
local UI = FLT.UI
local A = FLT.Ess.Auction
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local S = {}
FLT.Ess.ShopPanel = S
local W, ROW_H, HEAD_H, FOOT_H = 270, 22, 58, 62

-- a list entry: { name, amount, itemID, bag count when the list was made, bought here }
local function bagCount(id)
  local GetCount = GetItemCount or (C_Item and C_Item.GetItemCount) -- (looked up each time: other addons wrap it)
  if not (id and GetCount) then return 0 end
  local ok, n = pcall(GetCount, id, false)
  return ok and tonumber(n) or 0
end
S._bagCount = bagCount

-- the item ID of an entry: kept, else from the prices (by name), else from the game's item cache
function S.ItemID(t)
  if t[3] then return t[3] end
  t[3] = A.IdOf(t[1])
  if t[3] then return t[3] end
  local GII = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if GII then
    local ok, _, link = pcall(GII, t[1])
    local id = ok and type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if id then t[3] = id; return id end
  end
  return nil
end

-- how many of entry t you have got since the list was made, how many are still to buy (0 = done)
function S.Progress(t)
  local need = math.max(1, tonumber(t[2]) or 0)
  local id = S.ItemID(t)
  local got = (t[5] or 0)
  if id and t[4] then got = math.max(got, bagCount(id) - t[4]) end
  return got, math.max(0, need - got), need
end

-- the list's names, sorted; the shown list (kept in the settings)
function S.Names()
  local out = {}
  for name in pairs(A.DB().lists) do out[#out + 1] = name end
  table.sort(out)
  return out
end
function S.Current()
  local names, cur = S.Names(), A.Settings().shopList
  for _, n in ipairs(names) do if n == cur then return cur, A.DB().lists[cur] end end
  local first = names[1]
  return first, first and A.DB().lists[first] or nil
end

-- the first entry still to buy after index i (wraps round), nil when all are bought
function S.Next(list, i)
  local n = #(list or {})
  for k = 1, n do
    local j = ((i or 0) + k - 1) % n + 1
    local _, left = S.Progress(list[j])
    if left > 0 then return j end
  end
  return nil
end

-- what was bought (the auction house's purchase calls): counted on the entries of the shown list first, then any list
function S.Bought(id, qty)
  if not (id and qty and qty > 0) then return end
  local _, cur = S.Current()
  local lists = { cur }
  for _, l in pairs(A.DB().lists) do if l ~= cur then lists[#lists + 1] = l end end
  for _, list in ipairs(lists) do
    for _, t in ipairs(list) do
      if S.ItemID(t) == id then
        local _, left = S.Progress(t)
        if left > 0 then t[5] = (t[5] or 0) + qty; if S.Paint then S.Paint() end return end
      end
    end
  end
end

-- opens entry t's buy page in the auction house: the item itself (its commodity / item page with the amount), else a name search
local current -- the index of the item opened last
function S.Buy(i)
  local _, list = S.Current()
  local t = list and list[i]
  if not t then return false end
  current = i
  local f, AH = AuctionHouseFrame, C_AuctionHouse
  if not (f and f:IsShown()) then if FLT.Msg then FLT.Msg(L["Open the auction house first."]) end return false end
  local id = S.ItemID(t)
  local _, left = S.Progress(t)
  local ok = false
  if id and AH and AH.MakeItemKey and f.SelectBrowseResult then
    ok = pcall(function()
      if f.SetDisplayMode and AuctionHouseFrameDisplayMode then f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
      if f.SearchBar and f.SearchBar.SearchBox then f.SearchBar.SearchBox:SetText(t[1]) end
      f:SelectBrowseResult({ itemKey = AH.MakeItemKey(id) })
    end)
    -- the amount into the commodity page once it has its results
    if ok and left > 1 and C_Timer then
      C_Timer.After(0.4, function()
        local bd = f.CommoditiesBuyFrame and f.CommoditiesBuyFrame.BuyDisplay
        if not bd then return end
        if bd.SetQuantitySelected then pcall(bd.SetQuantitySelected, bd, left)
        elseif bd.QuantityInput and bd.QuantityInput.SetQuantity then pcall(bd.QuantityInput.SetQuantity, bd.QuantityInput, left) end
      end)
    end
  end
  if not ok then
    local AUI = FLT.Ess.AuctionUI
    ok = AUI and AUI.SearchAH and AUI.SearchAH(t[1]) or false
  end
  if S.Paint then S.Paint() end
  return ok
end
function S.BuyNext()
  local _, list = S.Current()
  local j = S.Next(list, current)
  if j then return S.Buy(j) end
  if FLT.Msg then FLT.Msg(L["Everything on this list is bought."]) end
  return false
end

-- the panel ---------------------------------------------------------------------------------------------------------------
local frame, toggle
local function shown() return A.Settings().shopPanel ~= false end
local function money(c) return A.Money(c) end
local function itemIcon(id)
  return id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
    or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"

local function row(i)
  local r = frame.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, frame.body); r:SetHeight(ROW_H)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r.sel = r:CreateTexture(nil, "BACKGROUND"); r.sel:SetAllPoints(); r.sel:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 0.10)); r.sel:Hide()
  local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 0.07))
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 2, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.check = r:CreateTexture(nil, "OVERLAY"); r.check:SetSize(14, 14); r.check:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 4, -3)
  r.check:SetTexture(CHECK)
  r.price = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.price:SetPoint("RIGHT", -2, 0); r.price:SetJustifyH("RIGHT")
  r.qty = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.qty:SetPoint("RIGHT", r, "RIGHT", -78, 0); r.qty:SetJustifyH("RIGHT")
  r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  r.name:SetPoint("RIGHT", r.qty, "LEFT", -4, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  r:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      local _, list = S.Current()
      local t = list and list[self.i]
      if t then
        local _, left = S.Progress(t)
        t[5] = left > 0 and ((t[5] or 0) + left) or 0
        if left == 0 and t[4] and t[3] then t[4] = bagCount(t[3]) end -- (undone: counted again from now)
        S.Paint()
      end
    else S.Buy(self.i) end
  end)
  r:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.id and GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.id) else GameTooltip:AddLine(self.label or "") end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click: open it in the auction house with the amount filled in."], 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine(L["Right-click: tick it off (or back on)."], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame.rows[i] = r
  return r
end

local function build()
  local ah = AuctionHouseFrame
  if frame or type(ah) ~= "table" then return end
  frame = CreateFrame("Frame", "EssentialShopPanel", ah)
  frame:SetWidth(W); frame:SetPoint("TOPLEFT", ah, "TOPRIGHT", 2, 0); frame:SetPoint("BOTTOMLEFT", ah, "BOTTOMRIGHT", 2, 0)
  frame:EnableMouse(true)
  frame._ofaNoBG = true
  frame.bg = UI.UnmarkBG(UI.FramedPanel(frame))
  if frame.bg and frame.bg.SetColor then frame.bg:SetColor(0.045, 0.045, 0.055, 0.95) end
  local deco = CreateFrame("Frame", nil, frame); deco:SetAllPoints(frame); deco:SetFrameLevel((frame:GetFrameLevel() or 0) + 15)
  UI.WindowFrame(deco, frame, true)

  local icon = frame:CreateTexture(nil, "ARTWORK"); icon:SetSize(16, 16); icon:SetPoint("TOPLEFT", 10, -9)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02"); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local title = FLT.NewFS(frame, nil, "OVERLAY", "GameFontNormal"); title:SetPoint("LEFT", icon, "RIGHT", 5, 0)
  title:SetText(L["Shopping list"]); title:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  local close = UI.CloseButton(frame, function() A.Settings().shopPanel = false; S.Update() end)
  close:SetSize(18, 16); close:SetPoint("TOPRIGHT", -6, -8)

  -- the list: < name >
  local prev = UI.GoldButton(frame, "<", 22, 20, nil, 11); prev:SetPoint("TOPLEFT", 8, -32)
  local nxt = UI.GoldButton(frame, ">", 22, 20, nil, 11); nxt:SetPoint("TOPRIGHT", -8, -32)
  frame.listName = FLT.NewFS(frame, nil, "OVERLAY", "GameFontHighlight"); frame.listName:SetPoint("LEFT", prev, "RIGHT", 6, 0)
  frame.listName:SetPoint("RIGHT", nxt, "LEFT", -6, 0); frame.listName:SetJustifyH("CENTER"); frame.listName:SetWordWrap(false)
  local function step(d)
    local names, cur = S.Names(), S.Current()
    if #names < 2 then return end
    local at = 1
    for i, n in ipairs(names) do if n == cur then at = i end end
    A.Settings().shopList = names[(at - 1 + d) % #names + 1]
    current = nil
    S.Paint()
  end
  prev:SetScript("OnClick", function() step(-1) end)
  nxt:SetScript("OnClick", function() step(1) end)
  frame.prev, frame.next = prev, nxt

  frame.body = CreateFrame("Frame", nil, frame)
  frame.body:SetPoint("TOPLEFT", 8, -HEAD_H); frame.body:SetPoint("BOTTOMRIGHT", -8, FOOT_H)
  frame.rows = {}
  frame.empty = FLT.NewFS(frame.body, nil, "OVERLAY", "GameFontDisableSmall"); frame.empty:SetPoint("TOPLEFT", 4, -6)
  frame.empty:SetPoint("RIGHT", -4, 0); frame.empty:SetJustifyH("LEFT"); frame.empty:SetWordWrap(true)
  frame.empty:SetText(L["No shopping list yet. Skill-Up, Profit, the Crafting List and the Favor calculator send their lists here (\"Add to shopping list\")."])
  frame.more = FLT.NewFS(frame.body, nil, "OVERLAY", "GameFontDisableSmall"); frame.more:SetJustifyH("LEFT")

  local line = frame:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT", 6, FOOT_H - 2); line:SetPoint("BOTTOMRIGHT", -6, FOOT_H - 2)
  frame.sum = FLT.NewFS(frame, nil, "OVERLAY", "GameFontHighlightSmall"); frame.sum:SetPoint("BOTTOMLEFT", 10, FOOT_H - 18)
  frame.sum:SetPoint("RIGHT", -10, 0); frame.sum:SetJustifyH("LEFT")
  frame.buy = UI.GoldButton(frame, L["Buy next"], W - 20, 26, nil, 13); frame.buy:SetPoint("BOTTOM", 0, 10)
  frame.buy:SetScript("OnClick", function() S.BuyNext() end)
  frame:SetScript("OnShow", function() S.Paint() end)
end

function S.Paint()
  if not (frame and frame:IsShown()) then return end
  local name, list = S.Current()
  local names = S.Names()
  frame.listName:SetText(name or L["No list"])
  frame.prev:SetShown(#names > 1); frame.next:SetShown(#names > 1)
  list = list or {}
  frame.empty:SetShown(#list == 0)
  local maxRows = math.max(1, math.floor(((frame.body:GetHeight() or 300) - 18) / ROW_H))
  local left, cost, unknown = 0, 0, 0
  local y = 0
  for i, t in ipairs(list) do
    local id = S.ItemID(t)
    local got, rest, need = S.Progress(t)
    local p = id and A.Price(id)
    if rest > 0 then
      left = left + 1
      if p then cost = cost + p * rest else unknown = unknown + 1 end
    end
    if i <= maxRows then
      local r = row(i)
      r.i, r.id, r.label = i, id, t[1]
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetPoint("RIGHT", frame.body, "RIGHT", 0, 0)
      r.icon:SetTexture(itemIcon(id)); r.icon:SetDesaturated(rest == 0)
      r.check:SetShown(rest == 0)
      r.name:SetText(t[1]); r.name:SetTextColor(FLT.TextC(rest == 0 and 0.55 or 0.95, rest == 0 and 0.55 or 0.93, rest == 0 and 0.52 or 0.88))
      r.qty:SetText(rest == 0 and ("|cff40ff40" .. need .. "/" .. need .. "|r") or ("|cffffd133" .. got .. "/" .. need .. "|r"))
      r.price:SetText(p and money(p) or "|cff7f7f7f-|r")
      r.sel:SetShown(i == current)
      r:Show()
      y = y - ROW_H
    end
  end
  for i = math.min(#list, maxRows) + 1, #frame.rows do frame.rows[i]:Hide() end
  if #list > maxRows then
    frame.more:SetText(string.format(L["%d more items"], #list - maxRows)); frame.more:ClearAllPoints()
    frame.more:SetPoint("TOPLEFT", 4, y - 2); frame.more:Show()
  else frame.more:Hide() end
  if #list == 0 then frame.sum:SetText("")
  elseif left == 0 then frame.sum:SetText("|cff40ff40" .. L["Everything on this list is bought."] .. "|r")
  else
    frame.sum:SetText(string.format(L["%d of %d to buy  ·  about %s"], left, #list, money(cost))
      .. (unknown > 0 and ("  |cff9a968c(" .. string.format(L["%d without a price"], unknown) .. ")|r") or ""))
  end
  frame.buy:SetEnabled(left > 0)
end

-- the button under the auction house (left of "Sync prices"): shows / hides the panel
local function makeToggle()
  local ah = AuctionHouseFrame
  if toggle or type(ah) ~= "table" then return end
  toggle = CreateFrame("Button", nil, ah, "UIPanelButtonTemplate")
  toggle:SetSize(130, 22)
  local sync = A._sync
  if sync then toggle:SetPoint("RIGHT", sync, "LEFT", -4, 0) else toggle:SetPoint("TOPRIGHT", ah, "BOTTOMRIGHT", -160, -2) end
  toggle:SetText(L["Shopping list"])
  toggle:SetScript("OnClick", function() A.Settings().shopPanel = not shown(); S.Update() end)
end

function S.Update()
  local ah = AuctionHouseFrame
  if not (ah and ah:IsShown()) then return end
  build(); makeToggle()
  if not frame then return end
  frame:SetShown(shown())
  S.Paint()
end
function S.Open()
  A.Settings().shopPanel = true
  S.Update()
end
S._frame = function() return frame end -- (tests)

-- what the auction house sells you: counted on the list
local hooked
local function hookPurchases()
  local AH = C_AuctionHouse
  if hooked or not (AH and hooksecurefunc) then return end
  hooked = true
  if AH.ConfirmCommoditiesPurchase then
    pcall(hooksecurefunc, AH, "ConfirmCommoditiesPurchase", function(id, qty) FLT.SafeCall("ShopPanel", S.Bought, id, qty) end)
  end
  if AH.PlaceBid then
    -- an item (not a commodity): its auction in the item's search results gives the amount
    pcall(hooksecurefunc, AH, "PlaceBid", function(auctionID)
      FLT.SafeCall("ShopPanel", function()
        local _, list = S.Current()
        local t = list and current and list[current]
        local id = t and S.ItemID(t)
        if not (id and AH.MakeItemKey and AH.GetNumItemSearchResults and AH.GetItemSearchResultInfo) then return end
        local key = AH.MakeItemKey(id)
        for i = 1, AH.GetNumItemSearchResults(key) or 0 do
          local r = AH.GetItemSearchResultInfo(key, i)
          if r and r.auctionID == auctionID then S.Bought(id, r.quantity or 1); return end
        end
      end)
    end)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:SetScript("OnEvent", function(self, e)
  if e == "AUCTION_HOUSE_SHOW" then
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    hookPurchases()
    -- a frame later: after "Sync prices" is put up (Ess/Auction.lua), so the button sits left of it
    if C_Timer then C_Timer.After(0, function() FLT.SafeCall("ShopPanel", S.Update) end) else S.Update() end
  elseif e == "AUCTION_HOUSE_CLOSED" then
    self:UnregisterEvent("BAG_UPDATE_DELAYED")
    current = nil
  else
    FLT.SafeCall("ShopPanel", S.Paint)
  end
end)
A.OnUpdate(function() if frame and frame:IsShown() then S.Paint() end end)
