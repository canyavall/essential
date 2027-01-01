-- Essential: modules the player turns on and off (2026-12-20, user: "make possible for each module to be deactivated ... clear for
-- the user when activating or deactivating, the dependencies between modules. Deactivate a module means it is not loaded in
-- memory"). Every module is its own addon folder (addons/Essential_<Name>, tools/modules/split.py) that depends on Essential:
-- turned off, the game does not load it at all. The change is the game's AddOns list (for all characters) and needs a reload.
-- needs = modules it cannot work without (also its .toc's Dependencies: the game will not load it without them).
-- uses = modules it works better with ({ key, what it adds }); usedBy = parts of the always-on core that use it.
-- setting = not an addon folder but a helper of the core behind that Quality of Life switch: on and off at once; its options are made in
-- UI/QoL.lua and shown on the Modules page (2026-12-26, user: the Tools page of Quality of Life "as modules").
-- Turning one off also offers to turn off what needs it; turning one on also turns on what it needs.
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end

local MM = {}
FLT.Ess.ModuleManager = MM

MM.LIST = {
  { key = "quests", folder = "Essential_Quests", label = N"Quests", icon = "Interface\\Icons\\INV_Misc_Book_08", page = "essquests",
    desc = N"Every quest with chains, items and where to go; quest items in your bags; attunements; quest lines on item tooltips.",
    usedBy = { N"Dungeons & Raids: the Quest details and Go to Attunements buttons" } },
  { key = "auction", folder = "Essential_Auction", label = N"Auction", icon = "Interface\\Icons\\INV_Misc_Coin_02", page = "essauction",
    desc = N"Auction house prices from full scans: the Auction tab, the auction house's Essentials Forever tab and prices on tooltips.",
    usedBy = { N"Armory: Cheap Upgrades", N"Professions: Skill-Up costs and the Favor calculator", N"Dungeons: the value of a run's loot" } },
  { key = "gathering", folder = "Essential_Gathering", label = N"Farming", icon = "Interface\\Icons\\INV_Misc_Flower_02", page = "essgather",
    desc = N"Gold per hour from kills and gathering, herb, ore and fish nodes on the map and minimap, the tracking ring.",
    uses = { { "auction", N"what your loot and zones are worth" } } },
  { key = "mobs", folder = "Essential_Mobs", label = N"Mobs", icon = "Interface\\Icons\\Ability_Hunter_Pet_Wolf", page = "essmobs",
    desc = N"What the mobs you kill drop, how often, and what a kill is worth; the Items page: how to get an item.",
    uses = { { "auction", N"what a kill is worth" } } },
  { key = "bank", folder = "Essential_Bank", label = N"Bank", icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", page = "essbank",
    desc = N"The bags and bank of every character of yours, anywhere, with a search over all of them.",
    uses = { { "auction", N"what the items are worth" } } },
  { key = "inspect", folder = "Essential_Inspect", label = N"Inspect", icon = "Interface\\Icons\\INV_Misc_Spyglass_03", page = "essinspect",
    desc = N"When you inspect a player: gear with enchants, stat totals next to yours and talents (opens in Talents), kept for later." },
  { key = "guild", folder = "Essential_Guild", label = N"Guild", icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01", page = "essguild",
    desc = N"Your guild: who plays what and where, their professions and recipes, and the gear and talents of guild members you inspected.",
    uses = { { "inspect", N"gear and talents of guild members" } } },
  { key = "pvp", folder = "Essential_PvP", label = N"PvP", icon = "Interface\\Icons\\INV_BannerPVP_02", page = "esspvp",
    desc = N"Who killed you and whom you killed in the open world, a warning when you meet them again, and who you know in a battleground." },
  { key = "sparkles", folder = "Essential_Sparkles", label = N"Loot sparkles", icon = "Interface\\Icons\\Spell_Holy_HolyBolt",
    desc = N"Sparkles on quest items, herbs, ore, lootable and skinnable corpses (switches: Quality of Life > Loot & Vendors)." },
  { key = "tooltips", folder = "Essential_Tooltips", label = N"Tooltips", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
    desc = N"Item, spell, player and creature tooltips as clear, coloured panels (switch: Quality of Life > Tooltips)." },
  { key = "fishing", folder = "Essential_Fishing", label = N"Fishing", icon = "Interface\\Icons\\Trade_Fishing",
    desc = N"One-button fishing and the automatic lure." },
  { key = "books", folder = "Essential_Books", label = N"Collections", icon = "Interface\\Icons\\INV_Misc_Book_09", page = "books",
    desc = N"The Collections page: library books, craftsman's writs, pets and mounts, what you have and what is missing.",
    usedBy = { N"World map: the book icons", N"Chat: alerts near a book", N"Search: book results" } },
  { key = "layerswap", folder = "LayerSwap", label = N"Layers", icon = "Interface\\Icons\\Spell_Arcane_PortalDalaran", slash = "/ls",
    desc = N"Shows your layer and swaps layers through other players (minimap icon)." },
  { key = "infobar", setting = "infoBar", label = N"Info bar", icon = "Interface\\Icons\\INV_Misc_PocketWatch_02",
    desc = N"A band at the top of the screen with the information you choose." },
  { key = "tracker", setting = "runTracker", label = N"Dungeon tracker", icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
    desc = N"A small window in dungeons and raids: time, bosses, XP, quests." },
  { key = "bagsfull", setting = "bagsFull", label = N"Bags full helper", icon = "Interface\\Icons\\INV_Misc_Bag_08",
    desc = N"When loot does not fit, offers to destroy the cheapest item." },
  { key = "lootfeed", setting = "lootFeed", label = N"Loot feed", icon = "Interface\\Icons\\INV_Misc_Coin_02",
    desc = N"Looted items and money float up next to your character." },
  { key = "gearvalue", setting = "gearValue", label = N"Gear Value", icon = "Interface\\Icons\\INV_Chest_Plate04",
    desc = N"Upgrade or downgrade in % against what you wear." },
  { key = "buffs", setting = "buffReminder", label = N"Buff reminder", icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
    desc = N"A small popup when one of your buffs runs out." },
}
local byKey = {}
for _, m in ipairs(MM.LIST) do byKey[m.key] = m end
MM.byKey = byKey

-- the game's AddOns list -----------------------------------------------------------------------------------------------
local CA = C_AddOns
local function me() return UnitName and UnitName("player") or nil end
function MM.Installed(m)
  local info = (CA and CA.GetAddOnInfo) or GetAddOnInfo
  if not info then return false end
  local ok, name, _, _, _, reason = pcall(info, m.folder)
  return ok and name ~= nil and reason ~= "MISSING"
end
function MM.Loaded(m)
  if CA and CA.IsAddOnLoaded then return CA.IsAddOnLoaded(m.folder) and true or false end
  return IsAddOnLoaded and IsAddOnLoaded(m.folder) and true or false
end
-- turned on for this character in the AddOns list (what the next reload loads)
function MM.Enabled(m)
  if CA and CA.GetAddOnEnableState then
    local ok, st = pcall(CA.GetAddOnEnableState, m.folder, me())
    if ok and type(st) == "number" then return st > 0 end
  end
  if GetAddOnEnableState then
    local ok, st = pcall(GetAddOnEnableState, me(), m.folder) -- (the old call: character first)
    if ok and type(st) == "number" then return st > 0 end
  end
  return MM.Loaded(m)
end
local function setEnabled(m, on)
  if m.setting then if FLT.QoL then FLT.QoL.Set(m.setting, on) end return end
  local fn = on and ((CA and CA.EnableAddOn) or EnableAddOn) or ((CA and CA.DisableAddOn) or DisableAddOn)
  if fn then pcall(fn, m.folder) end -- (no character: for all of your characters)
end
-- on / off / changes at the next reload / not installed
function MM.State(m)
  if m.setting then return FLT.QoL and FLT.QoL.Get(m.setting) and "on" or "off" end
  if not MM.Installed(m) then return "missing" end
  local loaded, enabled = MM.Loaded(m), MM.Enabled(m)
  if loaded and enabled then return "on" end
  if not loaded and not enabled then return "off" end
  return enabled and "onAfterReload" or "offAfterReload"
end
function MM.Pending()
  for _, m in ipairs(MM.LIST) do local s = MM.State(m); if s == "onAfterReload" or s == "offAfterReload" then return true end end
  return false
end

-- dependencies ------------------------------------------------------------------------------------------------------------
-- the modules that need key (directly or through another)
function MM.NeededBy(key, out, seen)
  out, seen = out or {}, seen or { [key] = true }
  for _, m in ipairs(MM.LIST) do
    for _, n in ipairs(m.needs or {}) do
      if n == key and not seen[m.key] then seen[m.key] = true; out[#out + 1] = m.key; MM.NeededBy(m.key, out, seen) end
    end
  end
  return out
end
-- what key needs (directly or through another)
function MM.Needs(key, out, seen)
  out, seen = out or {}, seen or { [key] = true }
  for _, n in ipairs(byKey[key] and byKey[key].needs or {}) do
    if not seen[n] then seen[n] = true; out[#out + 1] = n; MM.Needs(n, out, seen) end
  end
  return out
end
-- the modules that work better with key: { { module, what it adds }, ... }
function MM.UsedBy(key)
  local out = {}
  for _, m in ipairs(MM.LIST) do
    for _, u in ipairs(m.uses or {}) do if u[1] == key then out[#out + 1] = { m, u[2] } end end
  end
  return out
end
local function isOn(m) local s = MM.State(m); return s == "on" or s == "onAfterReload" end
-- what turning key on / off changes: { keys to switch (key first), soft losses { "Gathering: what nodes ... are worth", ... } }
function MM.Plan(key, on)
  local keys, lost = { key }, {}
  if on then
    for _, n in ipairs(MM.Needs(key)) do if not isOn(byKey[n]) then keys[#keys + 1] = n end end
  else
    for _, n in ipairs(MM.NeededBy(key)) do if isOn(byKey[n]) then keys[#keys + 1] = n end end
    local off = {}
    for _, k in ipairs(keys) do off[k] = true end
    for _, k in ipairs(keys) do
      for _, u in ipairs(MM.UsedBy(k)) do
        if not off[u[1].key] and isOn(u[1]) then lost[#lost + 1] = L[u[1].label] .. ": " .. L[u[2]] end
      end
      for _, txt in ipairs(byKey[k].usedBy or {}) do lost[#lost + 1] = L[txt] end
    end
  end
  return keys, lost
end
local function names(keys, from)
  local out = {}
  for i = from or 1, #keys do out[#out + 1] = L[byKey[keys[i]].label] end
  return table.concat(out, ", ")
end
MM.Names = names

-- switch with the question when more than one module changes or something loses a part; done() after the change
function MM.Toggle(key, on, done)
  local keys, lost = MM.Plan(key, on)
  local function apply()
    for _, k in ipairs(keys) do setEnabled(byKey[k], on) end
    if done then done() end
  end
  if #keys == 1 and #lost == 0 then apply(); return end
  local m = byKey[key]
  local lines = {}
  if on then
    lines[#lines + 1] = string.format(L["%s needs %s. Turn them on too?"], L[m.label], names(keys, 2))
  else
    if #keys > 1 then lines[#lines + 1] = string.format(L["%s needs %s. Turn it off too?"], names(keys, 2), L[m.label]) end
    if #lost > 0 then
      lines[#lines + 1] = L["Without it:"]
      for _, t in ipairs(lost) do lines[#lines + 1] = "  - " .. t end
    end
  end
  local label = on and (#keys > 1 and L["Turn all on"] or L["Turn on"]) or (#keys > 1 and L["Turn all off"] or L["Turn off"])
  if FLT.UI and FLT.UI.Confirm then FLT.UI.Confirm(table.concat(lines, "\n"), apply, label) else apply() end
end

-- is there a tab with this key (its module may be off)? Core parts that lead to it ask before they show
function FLT.Ess.HasPage(page)
  for _, spec in ipairs(FLT.UI and FLT.UI.panels or {}) do if spec.key == page then return true end end
  return false
end
-- the tab of a module that is off was asked for (FLT:OpenPanel): says so; false = no module's tab
function MM.MissingPage(page)
  if FLT.Ess.HasPage(page) then return false end
  for _, m in ipairs(MM.LIST) do if m.page == page then MM.Missing(m.key); return true end end
  return false
end

-- a slash command or link of a module that is off
function MM.Missing(key)
  local m = byKey[key]
  if FLT.Msg and m then FLT.Msg(string.format(L["The %s module is turned off: Settings > Modules."], L[m.label])) end
end

-- THE PAGE: Settings (gear button) > Modules (UI/Settings.lua; 2026-12-23, user) ------------------------------------------------------------------------------------------------------------------
local STATE_TEXT = { on = { N"On", 0.35, 0.9, 0.45 }, off = { N"Off", 0.6, 0.58, 0.55 }, onAfterReload = { N"On after reload", 1, 0.82, 0.2 },
  offAfterReload = { N"Off after reload", 1, 0.55, 0.3 }, missing = { N"Not installed", 0.8, 0.3, 0.3 } }

function MM.CreatePage(parent)
  local UI = FLT.UI
  local panel = CreateFrame("Frame", nil, parent)
  panel:SetAllPoints()
  local head = UI.PageHeader(panel, { x = 0, y = 0, right = 46, placeholder = L["Search..."],
    onSearch = function(t) panel.text = t; panel.view = nil; if panel.Refresh then panel:Refresh() end end })
  local function mainHead() head:Set("Interface\\Icons\\INV_Misc_Gear_02", L["Modules"],
    L["Turn parts of Essentials Forever on or off. Some change at once; the others are not loaded at all while off and need a reload."]) end
  panel.text = ""

  -- the reload bar: only while a change waits for it
  local bar = CreateFrame("Frame", nil, panel); bar:SetHeight(30); bar:SetPoint("TOPLEFT", 8, -60); bar:SetPoint("TOPRIGHT", -30, -60)
  UI.Card(bar, bar, 5, { 0.85, 0.62, 0.20, 0.9 }, { 0.20, 0.14, 0.05, 0.95 }, "BACKGROUND", 0)
  local barText = FLT.NewFS(bar, nil, "OVERLAY", "GameFontNormal"); barText:SetPoint("LEFT", 12, 0)
  barText:SetText(L["Changes take effect after a reload."])
  local reload = UI.GoldButton(bar, L["Reload now"], 110, 22); reload:SetPoint("RIGHT", -6, 0)
  reload:SetScript("OnClick", function() if ReloadUI then ReloadUI() end end)

  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 8, -96); sf:SetPoint("BOTTOMRIGHT", -30, 6)
  UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, 90) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(600, 1); sf:SetScrollChild(child)
  sf:SetScript("OnSizeChanged", function(_, w)
    w = math.max(400, w or 600)
    if math.abs(w - child:GetWidth()) > 0.5 then child:SetWidth(w); if panel:IsShown() then panel:Refresh() end end
  end)

  -- small boxes, three in a row (2026-12-25, user); how a module is tied to the others is in the box's tooltip
  local COLS, GAP, LOW = 3, 8, 40 -- (LOW: the room of the buttons at the bottom)
  local cards = {}
  local function card(i)
    local c = cards[i]
    if c then return c end
    c = CreateFrame("Frame", nil, child)
    UI.Card(c, c, 6, { 0.35, 0.30, 0.22, 0.9 }, { 0.060, 0.058, 0.065, 0.95 }, "BACKGROUND", 0)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(32, 32); c.icon:SetPoint("TOPLEFT", 10, -10); c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = FLT.NewFS(c, nil, "OVERLAY", "GameFontNormal"); c.name:SetPoint("TOPLEFT", 50, -11); c.name:SetPoint("RIGHT", -10, 0)
    c.name:SetJustifyH("LEFT"); c.name:SetWordWrap(false)
    c.state = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.state:SetPoint("TOPLEFT", 50, -28)
    c.desc = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.desc:SetPoint("TOPLEFT", 10, -50); c.desc:SetJustifyH("LEFT"); c.desc:SetWordWrap(true)
    c.deps = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.deps:SetPoint("TOPLEFT", c.desc, "BOTTOMLEFT", 0, -6)
    c.deps:SetJustifyH("LEFT"); c.deps:SetWordWrap(true)
    c.toggle = UI.GoldButton(c, "", 100, 22, nil, 11); c.toggle:SetPoint("BOTTOMLEFT", 10, 10)
    c.open = UI.GoldButton(c, L["Open"], 80, 22, nil, 11); c.open:SetPoint("BOTTOMRIGHT", -10, 10)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self)
      if not self.ties or #self.ties == 0 then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(self.name:GetText(), 1, 0.82, 0)
      for _, t in ipairs(self.ties) do GameTooltip:AddLine(t, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cards[i] = c
    return c
  end

  panel.cards, panel.sf, panel.child = cards, sf, child
  -- one module's options alone (panel.view = its key), with the way back above them
  local back = UI.GoldButton(child, L["Modules"], 100, 24, nil, 11); back:SetArrow("prev"); back:SetPoint("TOPLEFT", 4, -4); back:Hide()
  local function show(view) panel.view = view; sf:SetVerticalScroll(0); panel:Refresh() end
  back:SetScript("OnClick", function() show(nil) end)
  panel.back, panel.ShowOptions = back, show
  local drawn -- the module whose options are on the page
  function panel:Refresh()
    bar:SetShown(MM.Pending())
    if drawn and drawn ~= self.view then UI.QoLHideModule(drawn, child); drawn = nil end
    back:SetShown(self.view ~= nil)
    if self.view then
      if not UI.QoLModuleOptions and UI.EnsurePanel then UI.EnsurePanel("qol") end -- (the options are made there)
      local m = byKey[self.view]
      head:Set(m.icon, L[m.label], L[m.desc])
      for _, c in ipairs(cards) do c:Hide() end
      drawn = self.view
      child:SetHeight(8 - UI.QoLModuleOptions(drawn, child, -40))
      return
    end
    mainHead()
    local n, w = 0, math.floor((child:GetWidth() - 4 - (COLS - 1) * GAP) / COLS)
    local text = (self.text or ""):lower()
    for _, m in ipairs(MM.LIST) do
      local label = L[m.label]
      if text == "" or label:lower():find(text, 1, true) or L[m.desc]:lower():find(text, 1, true) then
        n = n + 1
        local c, st = card(n), MM.State(m)
        c.icon:SetTexture(m.icon)
        c.name:SetText(label)
        local s = STATE_TEXT[st]
        c.state:SetText(L[s[1]]); c.state:SetTextColor(s[2], s[3], s[4])
        c.desc:SetWidth(w - 20); c.desc:SetText(L[m.desc])
        -- dependencies, in plain words
        local lines = {}
        local needs = m.needs or {}
        if #needs > 0 then lines[#lines + 1] = "|cffffd100" .. L["Needs:"] .. "|r " .. names(needs) end
        local nb = MM.NeededBy(m.key)
        if #nb > 0 then lines[#lines + 1] = "|cffffd100" .. L["Needed by:"] .. "|r " .. names(nb) end
        for _, u in ipairs(m.uses or {}) do
          lines[#lines + 1] = "|cff9a968c" .. string.format(L["With %s: %s"], L[byKey[u[1]].label], L[u[2]]) .. "|r"
        end
        local ub = {}
        for _, u in ipairs(MM.UsedBy(m.key)) do ub[#ub + 1] = L[u[1].label] .. " (" .. L[u[2]] .. ")" end
        for _, t in ipairs(m.usedBy or {}) do ub[#ub + 1] = L[t] end
        if #ub > 0 then lines[#lines + 1] = "|cff9a968c" .. L["Adds to:"] .. " " .. table.concat(ub, "; ") .. "|r" end
        c.ties = lines
        c.deps:SetWidth(w - 20); c.deps:SetText(#needs > 0 and lines[1] or ""); c.deps:SetShown(#needs > 0)
        local on = st == "on" or st == "onAfterReload"
        c.toggle:SetLabel(on and L["Turn off"] or L["Turn on"])
        c.toggle:SetShown(st ~= "missing")
        c.toggle:SetScript("OnClick", function() MM.Toggle(m.key, not on, function() panel:Refresh() end) end)
        c.toggle:SetScript("OnEnter", function(self)
          local keys, lost = MM.Plan(m.key, not on)
          GameTooltip:SetOwner(self, "ANCHOR_LEFT")
          GameTooltip:AddLine(on and L["Turn off"] or L["Turn on"], 1, 0.82, 0)
          if #keys > 1 then GameTooltip:AddLine(string.format(on and L["Also turns off: %s"] or L["Also turns on: %s"], names(keys, 2)), 1, 1, 1, true) end
          for _, t in ipairs(lost) do GameTooltip:AddLine(string.format(L["Loses: %s"], t), 1, 0.6, 0.3, true) end
          GameTooltip:AddLine(m.setting and L["At once, for all your characters."] or L["For all your characters, after a reload."], 0.6, 0.6, 0.6, true)
          GameTooltip:Show()
        end)
        c.toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local canOpen = m.setting or st == "on" and (m.page or m.slash)
        c.open:SetLabel(m.setting and L["Options"] or L["Open"])
        c.open:SetShown(canOpen and true or false)
        c.open:SetScript("OnClick", function()
          if m.setting then show(m.key) elseif m.page then FLT:OpenPanel(m.page) elseif m.slash and FLT.Ess.Modules then FLT.Ess.Modules.RunSlash(m.slash) end
        end)
        c.need = 50 + (c.desc:GetStringHeight() or 12) + (#needs > 0 and (c.deps:GetStringHeight() or 12) + 6 or 0) + 8 + LOW
        c:SetWidth(w); c:Show()
      end
    end
    -- the boxes of a row are as high as the one with the longest text
    local y = 0
    for i = 1, n, COLS do
      local h, last = 0, math.min(n, i + COLS - 1)
      for k = i, last do h = math.max(h, cards[k].need) end
      for k = i, last do
        cards[k]:SetHeight(h); cards[k]:ClearAllPoints(); cards[k]:SetPoint("TOPLEFT", (k - i) * (w + GAP), -y)
      end
      y = y + h + GAP
    end
    for i = n + 1, #cards do cards[i]:Hide() end
    child:SetHeight(math.max(1, y))
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)
  panel:SetScript("OnHide", function(self) if drawn then UI.QoLHideModule(drawn, child) end; self.view, drawn = nil, nil end)
  panel:Hide()
  MM._panel = panel
  return panel
end

function MM.Open()
  FLT:OpenPanel("settings")
  if FLT.UI.ShowSettingsPage then FLT.UI.ShowSettingsPage("modules") end
end
-- the options of a module that has some (setting)
function MM.OpenOptions(key)
  MM.Open()
  if MM._panel and byKey[key] and byKey[key].setting then MM._panel.ShowOptions(key) end
end
