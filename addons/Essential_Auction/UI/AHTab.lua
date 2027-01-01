local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)

-- Essential (user 20.12.2026: "remove the different classes and chars and everything, I just want a button to sync with AH ...
-- maybe links which then let you open the Essential addon in the place the user could want"): the auction house's "Essential"
-- tab is only the scan now - the "Scan auction" button (AHScan.lua, which Essential's auction prices read along, Ess/Auction.lua),
-- when the last scan was, and links into Essential's window: the Auction tab and Armory > Gear Planner > Cheap Upgrades.
-- The OneForAll page before (characters, views, slot / level / price filters, the item list and buying in the tab) is gone.
-- QoL "ahScan" switches the tab on and off. Lean: built at the first AUCTION_HOUSE_SHOW, nothing runs while the auction house is closed.

local AT = {}
FLT.AHTab = AT

local tab, content, status, scanBtn

-- the game's auction house look where its atlases exist, else plain colours
local function atlas(tex, name, r, g, b, a)
  local ok, res = false, nil
  if tex.SetAtlas then ok, res = pcall(tex.SetAtlas, tex, name) end
  if not ok or res == false then tex:SetColorTexture(r or 1, g or 1, b or 1, a or 0.06) end
end
-- the inset frame of the game's Browse page
local function inset(f, bgAtlas)
  local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetPoint("TOPLEFT", 3, -3); bg:SetPoint("BOTTOMRIGHT", -3, 3)
  atlas(bg, bgAtlas, 0, 0, 0, 0.45)
  local ok, ns = pcall(CreateFrame, "Frame", nil, f, "NineSlicePanelTemplate")
  if ok and ns then
    ns:SetAllPoints()
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then pcall(NineSliceUtil.ApplyLayoutByName, ns, "InsetFrameTemplate") end
  end
end
local function on() return not (FLT.QoL and FLT.QoL.Get) or FLT.QoL.Get("ahScan") ~= false end

local function txt(parent, template, color)
  local fs = FLT.NewFS(parent, nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH("CENTER")
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  return fs
end

local function paintStatus()
  if not status then return end
  local AS, A = FLT.AHScan, FLT.Ess and FLT.Ess.Auction
  local age = AS and AS.Age and AS.Age()
  local last = (not age) and A and A.LastScan and A.LastScan()
  if not age and last then age = time() - last end
  local s = age and string.format(L["Last scan here: %s ago"], AS and AS.FormatAge and AS.FormatAge(age) or tostring(math.floor(age / 60))) or L["No scan here yet."]
  local left = AS and AS.CooldownLeft and AS.CooldownLeft() or 0
  if left > 0 and not (AS.Busy and AS.Busy()) then
    s = s .. "\n" .. string.format(L["Ready again in about %s."], AS.FormatAge and AS.FormatAge(left) or tostring(math.ceil(left / 60)))
  end
  status:SetText(s)
end

-- a link into Essential's window: closes nothing, the window opens over the auction house
local function link(parent, label, desc, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate"); b:SetSize(260, 26)
  b:SetText(L[label])
  b:SetScript("OnClick", function() FLT.SafeCall("AHTab", onClick) end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L[label], 1, 0.82, 0)
    GameTooltip:AddLine(L[desc], 1, 1, 1, true); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
local function openAuction() if FLT.Ess and FLT.Ess.AuctionUI then FLT.Ess.AuctionUI.Open() end end
local function openCheap()
  local function go() FLT:OpenPanel("armory"); if UI.ArmoryCheapUpgrades then UI.ArmoryCheapUpgrades() end end
  if UI.PrepareWindow then UI.PrepareWindow("armory", go) else go() end
end

-- building the page ---------------------------------------------------------------------------------------------------
local function build()
  local ah = AuctionHouseFrame
  if content or type(ah) ~= "table" then return end
  content = CreateFrame("Frame", nil, ah); content:Hide()
  content:SetPoint("TOPLEFT", ah, "TOPLEFT", 4, -24); content:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -4, 4)
  content:SetFrameLevel((ah:GetFrameLevel() or 1) + 20)
  content:EnableMouse(true)
  local bg = content:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints()
  bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
  if bg.SetHorizTile then bg:SetHorizTile(true); bg:SetVertTile(true) end
  if not bg:GetTexture() then bg:SetColorTexture(FLT.SkinC(0.16, 0.15, 0.14, 1)) end
  local box = CreateFrame("Frame", nil, content); box:SetSize(440, 362); box:SetPoint("CENTER", 0, 10)
  inset(box, "auctionhouse-background-index")

  local title = txt(box, "GameFontNormalHuge"); title:SetPoint("TOP", 0, -24); title:SetText(FLT.DISPLAY_NAME)
  local sub = txt(box, "GameFontHighlight"); sub:SetPoint("TOP", title, "BOTTOM", 0, -10); sub:SetWidth(380); sub:SetWordWrap(true)
  sub:SetText(L["Reads the whole auction house into Essentials Forever: tooltips, Gathering, Mobs, Cheap Upgrades and the Merchant's Favor calculator use these prices."])

  local AS = FLT.AHScan
  scanBtn = AS and AS.MakeButton and AS.MakeButton(box, true)
  if scanBtn then scanBtn:ClearAllPoints(); scanBtn:SetSize(220, 32); scanBtn:SetPoint("TOP", sub, "BOTTOM", 0, -18) end
  status = txt(box, "GameFontHighlightSmall", { 0.8, 0.8, 0.8 }); status:SetWordWrap(true); status:SetWidth(380)
  status:SetPoint("TOP", scanBtn or sub, "BOTTOM", 0, -8)

  local head = txt(box, "GameFontNormal"); head:SetPoint("TOP", status, "BOTTOM", 0, -24); head:SetText(L["Open in Essentials Forever"])
  local a = link(box, N"Auction prices", N"Essentials Forever's Auction tab: the prices of every item, their history and your shopping lists.", openAuction)
  a:SetPoint("TOP", head, "BOTTOM", 0, -8)
  local c = link(box, N"Armory: Cheap Upgrades", N"Gear on sale that is an upgrade for you, cheapest first (Armory > Gear Planner > Cheap Upgrades).", openCheap)
  c:SetPoint("TOP", a, "BOTTOM", 0, -6)
  local s = link(box, N"Shopping list", N"Your shopping list beside the auction house: click an item to open it with the amount filled in, Buy next for the next one.",
    function() if FLT.Ess.ShopPanel then FLT.Ess.ShopPanel.Open() end end)
  s:SetPoint("TOP", c, "BOTTOM", 0, -6)

  content:SetScript("OnShow", function() FLT.SafeCall("AHTab", paintStatus) end)
  if AS then AS.onDone = function() paintStatus() end; AS.onStart = function() paintStatus() end end
end

-- the tab: into the auction house's tab list, behind the last one (so the game shows it selected like its own)
-- the tab (beta14, user 01.12.: "immer noch nicht sichtbar. vielleicht schaust du mal bei auctionator rein"): Auctionator and TSM put
-- their tabs up with the library LibAHTab (its public calls: CreateTab, GetButton, SetSelected) - when it is loaded, ours goes through it
-- too, so all those tabs select and deselect each other and sit in one row behind the game's tabs (nothing of it is shipped with
-- OneForAll). Without it, an own tab the same way: behind the game's last tab, the game's page emptied (SetDisplayMode with no
-- frames), the game's tabs deselected, ours selected.
local own -- the own tab when there is no LibAHTab
-- the tab's width again (6.9.0-beta5, Discord hibiscus69_ / archdruidbris 03./04.12.: a tab thousands of pixels wide - while TSM's own
-- window shows, it shrinks the auction house to scale 0.001, and a tab made then measures its text at that scale): fitted again
-- whenever the auction house is at a normal scale - after its SetScale, when it or the tab is shown
local function fitTab()
  local ah = AuctionHouseFrame
  if not (tab and PanelTemplates_TabResize and type(ah) == "table") then return end
  local sc = ah.GetScale and ah:GetScale() or 1
  if sc and sc >= 0.5 then pcall(PanelTemplates_TabResize, tab, 20, nil, 70) end
end
local fitHooked
local function hookFit()
  local ah = AuctionHouseFrame
  if fitHooked or not (tab and type(ah) == "table" and hooksecurefunc) then return end
  fitHooked = true
  pcall(hooksecurefunc, ah, "SetScale", fitTab)
  if ah.HookScript then pcall(ah.HookScript, ah, "OnShow", fitTab) end
  if tab.HookScript then pcall(tab.HookScript, tab, "OnShow", fitTab) end
  fitTab()
end
local function makeTab()
  local ah = AuctionHouseFrame
  if tab then hookFit(); return end
  if not (content and type(ah) == "table") then return end
  local lib = LibStub and LibStub("LibAHTab-1-0", true)
  if lib and lib.CreateTab then
    local ok = pcall(function()
      if not lib:DoesIDExist("OneForAll") then lib:CreateTab("OneForAll", content, "Essential", "Essential") end
      tab = lib:GetButton("OneForAll")
    end)
    if ok and tab then hookFit(); return end
    tab = nil
  end
  local tabs = type(ah.Tabs) == "table" and ah.Tabs or {}
  local ok, b = pcall(CreateFrame, "Button", "OneForAllAHTab", ah, "AuctionHouseFrameDisplayModeTabTemplate")
  if not (ok and b) then return end
  tab, own = b, true
  tab:SetText(FLT.DISPLAY_NAME)
  if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 20, nil, 70) end
  -- the last tab that is not ours: the template's OnLoad puts the new tab into ah.Tabs itself (6.7.1, "Cannot anchor to itself" -
  -- no OFA tab for players without Auctionator / TSM)
  local last
  for n = #tabs, 1, -1 do if tabs[n] ~= tab then last = tabs[n]; break end end
  -- the gap of LibAHTab: 3, -14 only on the old Classic clients - WoW Forever is WOW_PROJECT_CAMELOT (6.7.1, user 01.12.: "da stimmt das
  -- spacing nicht", the tab ran 14 px into "Auctions")
  local offset = 3
  if WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then offset = -14 end
  if last then tab:SetPoint("TOPLEFT", last, "TOPRIGHT", offset, 0) else tab:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 20, 2) end
  if PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, tab) end
  tab:SetScript("OnClick", function(self)
    if ah.SetDisplayMode then pcall(ah.SetDisplayMode, ah, {}) end -- (the game's page frames hidden)
    for _, t in ipairs(tabs) do if PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, t) end end
    if PanelTemplates_SelectTab then pcall(PanelTemplates_SelectTab, self) end
    if ah.SetTitle then pcall(ah.SetTitle, ah, FLT.DISPLAY_NAME) end
    content:Show()
  end)
  -- one of the game's tabs: ours deselected, its page back
  if ah.SetDisplayMode then
    hooksecurefunc(ah, "SetDisplayMode", function(_, mode)
      if type(mode) == "table" and #mode > 0 then
        content:Hide()
        if PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, tab) end
      end
    end)
  end
  hookFit()
end

function AT.Show()
  if not content then return end
  local lib = not own and LibStub and LibStub("LibAHTab-1-0", true)
  if lib and tab then pcall(lib.SetSelected, lib, "OneForAll") elseif tab and tab:GetScript("OnClick") then tab:GetScript("OnClick")(tab) else content:Show() end
end
function AT.Hide() if content then content:Hide() end end

-- events --------------------------------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:SetScript("OnEvent", function(_, e)
  if e == "AUCTION_HOUSE_SHOW" then
    if not on() then if tab then tab:Hide() end return end
    FLT.SafeCall("AHTab", build)
    -- the tab one frame later, after Auctionator / TSM added theirs on this same event (so ours is the last)
    if C_Timer then C_Timer.After(0, function() FLT.SafeCall("AHTab", makeTab); if tab then tab:Show() end end) else makeTab() end
    if tab then tab:Show() end
    paintStatus()
  elseif e == "AUCTION_HOUSE_CLOSED" then
    if content and content:IsShown() then AT.Hide() end
  end
end)
