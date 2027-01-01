local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local makeTexture = UI.makeTexture

-- Settings page (the gear button in the title bar since 6.10.0-beta5; before: the gear tab). Collects all options of the addon.
-- Layout: two columns of sections. Every section has a header band with an
-- icon; options show a short grey description under their label. Sections
-- size themselves to their content, so the columns stay tidy.

local GOLD = {1, 0.82, 0.20}
local COL_W = 488
local COL_X = {8, 508}

local function db()
  if type(OneForAllDB) ~= "table" then return {} end
  return OneForAllDB
end

-- A scrolling page of sections in two columns (General and Appearance). listed: the search knows its
-- sections by name. Returns { frame, page, refreshers, section, finish }.
local function newSheet(panel, listed)
  -- scrollable page below the title band (at the normal window height not everything fits)
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 0, -108); sf:SetPoint("BOTTOMRIGHT", -8, 4)
  local page = CreateFrame("Frame", nil, sf); page:SetSize(COL_X[2] + COL_W + 4, 10); sf:SetScrollChild(page)
  UI.PlaceScrollBar(sf)

  -- Yellow "!" (New) behind section titles, kept for the whole 5.6.x line, emptied when
  -- 5.7.0 starts (TODO.md "Neu-Markierungen"). 5.6.1: skins and window opacity.
  local NEW_SECTIONS = {} -- empty since 5.7.0; no marks in 6.0.0 (user 27.10.)
  local refreshers = {}
  local colY = { -4, -4 }

  -- A section in column col (1 = left, 2 = right). Returns an object with
  -- :check(label, hint, get, set[, x, compact]), :button(...), :text(...), :finish().
  local function section(col, label, icon)
    if listed then UI.settingsSections[#UI.settingsSections + 1] = label end
    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("TOPLEFT", COL_X[col], colY[col]); box:SetWidth(COL_W)
    UI.FramedPanel(box)
    local band = makeTexture(box, "BORDER", 0.09, 0.075, 0.05, 0.85); band:SetPoint("TOPLEFT", 3, -3); band:SetPoint("TOPRIGHT", -3, -3); band:SetHeight(28)
    local dv = box:CreateTexture(nil, "ARTWORK"); FLT.SetTex(dv, UI.ASSET_ROOT .. "divider_ornate"); dv:SetHeight(12); dv:SetPoint("TOPLEFT", 4, -25); dv:SetPoint("TOPRIGHT", -4, -25)
    local ic = box:CreateTexture(nil, "OVERLAY"); ic:SetSize(20, 20); ic:SetPoint("TOPLEFT", 10, -6); FLT.SetTex(ic, icon); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if ic.AddMaskTexture and box.CreateMaskTexture then
      local m = box:CreateMaskTexture(); FLT.SetTex(m, UI.ASSET_ROOT .. "talent_icon_mask2", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE"); m:SetAllPoints(ic); ic:AddMaskTexture(m)
    end
    local t = FLT.NewFS(box, nil, "OVERLAY", "GameFontNormal"); t:SetPoint("LEFT", ic, "RIGHT", 8, 0); t:SetText(label); t:SetTextColor(FLT.TextC(unpack(GOLD)))
    -- yellow "!" for sections that are new since the last live release (NEW_SECTIONS)
    if NEW_SECTIONS[label] then local m = UI.NewMark(box, "New in Essential 5.6.1."); m:SetPoint("LEFT", t, "RIGHT", 5, 0) end

    local s = { y = -40, rowMax = -40, box = box }
    function s:check(text, hint, get, set, x, compact)
      local cx = 12 + (x or 0)
      local cb = FLT.SkinBlizz(CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate"))
      cb:SetSize(24, 24); cb:SetPoint("TOPLEFT", cx, self.y)
      local l = FLT.NewFS(box, nil, "OVERLAY", "GameFontHighlight")
      l:SetPoint("TOPLEFT", cb, "TOPRIGHT", 4, -5); l:SetText(text)
      cb:SetScript("OnClick", function(btn) set(btn:GetChecked() and true or false) end)
      local h = 30
      if hint and not compact then
        local d = FLT.NewFS(box, nil, "OVERLAY", "GameFontDisableSmall")
        d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3); d:SetWidth(COL_W - cx - 44); d:SetJustifyH("LEFT"); d:SetText(hint)
        h = 26 + math.max(12, d:GetStringHeight() or 12) + 4
      end
      if hint then
        cb:SetScript("OnEnter", function(btn)
          GameTooltip:SetOwner(btn, "ANCHOR_RIGHT"); GameTooltip:AddLine(text, 1, 0.82, 0)
          GameTooltip:AddLine(hint, 1, 1, 1, true); GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
      refreshers[#refreshers + 1] = function() cb:SetChecked(get()) end
      self.rowMax = math.min(self.rowMax, self.y - h)
      return cb
    end
    function s:nextRow() self.y = self.rowMax end
    function s:button(text, w, onClick, x)
      local b = UI.GoldButton(box, text, w, 24, nil, 12); b:SetPoint("TOPLEFT", 12 + (x or 0), self.y - 2)
      b:SetScript("OnClick", onClick)
      self.rowMax = math.min(self.rowMax, self.y - 34)
      return b
    end
    -- a slider under a label; get / set in the shown unit; it takes effect while it is dragged
    function s:slider(label, hint, minV, maxV, step, unit, get, set)
      local l = FLT.NewFS(box, nil, "OVERLAY", "GameFontHighlight"); l:SetPoint("TOPLEFT", 14, self.y - 6); l:SetText(label)
      local val = FLT.NewFS(box, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
      local loading
      local sl = UI.Slider(box, 200, minV, maxV, step, function(v) val:SetText(v .. unit); if not loading then set(v) end end)
      sl:SetPoint("TOPLEFT", 190, self.y - 5); val:SetPoint("LEFT", sl, "RIGHT", 12, 0)
      sl:SetScript("OnEnter", function(sld)
        GameTooltip:SetOwner(sld, "ANCHOR_RIGHT"); GameTooltip:AddLine(label, 1, 0.82, 0)
        GameTooltip:AddLine(hint, 1, 1, 1, true); GameTooltip:Show()
      end)
      sl:SetScript("OnLeave", function() GameTooltip:Hide() end)
      refreshers[#refreshers + 1] = function()
        local v = math.floor(get() + 0.5)
        loading = true; sl:SetValue(v); loading = nil; val:SetText(v .. unit)
      end
      self.rowMax = math.min(self.rowMax, self.y - 30); self:nextRow()
      return sl
    end
    function s:text(str)
      local d = FLT.NewFS(box, nil, "OVERLAY", "GameFontDisableSmall")
      d:SetPoint("TOPLEFT", 14, self.y - 2); d:SetWidth(COL_W - 28); d:SetJustifyH("LEFT"); d:SetText(str)
      self.rowMax = math.min(self.rowMax, self.y - math.max(14, d:GetStringHeight() or 14) - 10)
      self:nextRow()
    end
    function s:finish()
      self:nextRow()
      local height = -self.y + 6
      box:SetHeight(height)
      colY[col] = colY[col] - height - 12
    end
    return s
  end

  local sheet = { frame = sf, page = page, refreshers = refreshers, section = section, colY = colY }
  function sheet.Refresh() for _, f in ipairs(refreshers) do f() end end
  sf:HookScript("OnShow", sheet.Refresh)
  return sheet
end

local function createSettingsPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  UI.TitleBand(panel)
  UI.settingsSections = {} -- the sections' names, for the addon's search (UI/Search.lua)
  local sheet = newSheet(panel, true)
  local sf, page, refreshers, section, colY = sheet.frame, sheet.page, sheet.refreshers, sheet.section, sheet.colY

  -- LEFT COLUMN ----------------------------------------------------------------
  local gen = section(1, L["General"], "Interface\\Icons\\INV_Misc_Gear_01")
  -- "Share recipes with other Essential users" moved to Quality of Life > Social (6.1.0, user 03.11.)
  -- the language (6.2.0, user 07.11.: a drop-down with every language, in every client, default English; a change
  -- offers a reload in a popup)
  if FLT.LANGUAGES then
    local box = gen.box
    local ll = FLT.NewFS(box, nil, "OVERLAY", "GameFontHighlight"); ll:SetPoint("TOPLEFT", 14, gen.y - 6); ll:SetText(L["Language"])
    local pick = UI.GoldButton(box, "", 200, 24, nil, 12); pick:SetPoint("TOPLEFT", 190, gen.y - 2)
    local function current() return FLT.Language() end
    local function refresh()
      local cur = current()
      for _, l in ipairs(FLT.LANGUAGES) do if l.key == cur then pick:SetLabel(l.label .. "  |cff9d9d9dv|r") end end
    end
    pick:SetScript("OnClick", function(btn)
      UI.OpenDropDown(btn, FLT.LANGUAGES, current(), function(key)
        if key == current() then return end
        db().language = key; refresh()
        UI.Confirm(L["The language changes after a reload of the interface."], nil, L["Reload"], "/reload")
      end)
    end)
    pick:SetScript("OnEnter", function(btn)
      GameTooltip:SetOwner(btn, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Language"], 1, 0.82, 0)
      GameTooltip:AddLine(L["The language of Essentials Forever's texts. Names of items, spells and zones come from your game client."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    pick:SetScript("OnLeave", function() GameTooltip:Hide() end)
    refreshers[#refreshers + 1] = refresh
    refresh()
    gen.rowMax = math.min(gen.rowMax, gen.y - 34); gen:nextRow()
  end
  gen:finish()

  -- "Popups & alerts" moved to Quality of Life (5.6.8, user 22.10.)

  -- (look, colours, transparency and shadow: the Appearance page, UI/Appearance.lua)
  local win = section(1, L["Window"], "Interface\\Icons\\INV_Misc_Spyglass_02")
  local rb = win:button(L["Reset size & position"], 180, function() if UI.ResetWindow then UI.ResetWindow() end end)
  -- the grip hint lives in the tooltip to keep the page compact
  rb:SetScript("OnEnter", function(btn)
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Window size"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Bottom-right grip: scale the window (60-140 %). Bottom-middle grip: change its height."], 1, 1, 1, true); GameTooltip:Show()
  end)
  rb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- next to it by the real width (GoldButton grows with its text: German ran into it, user 07.11.)
  win:button(L["Noteworthy changes"], 160, function() if FLT.ShowNews then FLT.ShowNews() end end, (rb:GetWidth() or 180) + 12)
  -- 6.12.0-beta1 (user 08.12.2026: "kann man die noteworthy changes abschalten? ... einen schalter dafuer neben dem button"): off =
  -- the window no longer opens by itself after an update; the button and /ess news still show it. On by default.
  win:nextRow()
  -- the welcome setup again (5.7.3, user 27.10.)
  win:button(L["Welcome setup"], 180, function() if FLT.ShowWelcome then FLT.ShowWelcome() end end)
  win:check(L["Show after updates"], L["Opens the Noteworthy changes once by itself when a new version brings news. Off: only this button and /ess news open them."],
    function() return db().newsPopup ~= false end,
    function(v) db().newsPopup = v end, (rb:GetWidth() or 180) + 12, true) -- (under its button: beside it, it ran out of the box)
  win:nextRow()
  win:finish()

  -- RIGHT COLUMN ---------------------------------------------------------------
  -- Profiles (6.0.1, user 31.10.): Settings + Quality of Life options, chosen per character (UI/Profiles.lua)
  local PR = FLT.Profiles
  if PR then
    local pro = section(2, L["Profiles"], "Interface\\Icons\\INV_Misc_Note_01")
    local l = FLT.NewFS(pro.box, nil, "OVERLAY", "GameFontHighlight"); l:SetPoint("TOPLEFT", 14, pro.y - 6); l:SetText(L["This character uses"])
    local pick = UI.GoldButton(pro.box, "", 200, 24, nil, 12); pick:SetPoint("TOPLEFT", 190, pro.y - 2)
    local function pname(n) return n == "Default" and L["Default"] or n end
    local function refresh() pick:SetLabel(pname(PR.Active()) .. "  |cff9d9d9dv|r") end
    pick:SetScript("OnClick", function(btn)
      local opts = {}
      for _, name in ipairs(PR.Names()) do opts[#opts + 1] = { key = name, label = pname(name) } end
      UI.OpenDropDown(btn, opts, PR.Active(), PR.Switch)
    end)
    pro.rowMax = math.min(pro.rowMax, pro.y - 34); pro:nextRow()
    local function btn(label, x, fn, tip)
      local b = pro:button(label, 108, fn, x)
      b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine(tip, 1, 1, 1, true); GameTooltip:Show() end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    btn(L["New"], 0, PR.New, L["A new profile with the default options."])
    btn(L["Copy"], 116, PR.Copy, L["A new profile with the options of the current one."])
    btn(L["Rename"], 232, PR.Rename, L["Renames the current profile (not Default)."])
    btn(L["Delete"], 348, PR.Delete, L["Deletes the current profile (not Default). Its characters go back to Default."])
    pro:nextRow()
    btn(L["Export"], 0, PR.Export, L["The current profile as text to copy."])
    btn(L["Import"], 116, PR.Import, L["Paste a profile text; it is saved as a new profile."])
    btn(L["Send"], 232, PR.SendDialog, L["Sends the current profile to a player. They are asked first."])
    -- receiving shared profiles: off by default, so nobody can spam you with them (user 31.10.)
    local rcv = FLT.SkinBlizz(CreateFrame("CheckButton", nil, pro.box, "UICheckButtonTemplate"))
    rcv:SetSize(24, 24); rcv:SetPoint("TOPLEFT", 360, pro.y)
    local rl = FLT.NewFS(pro.box, nil, "OVERLAY", "GameFontHighlight"); rl:SetPoint("LEFT", rcv, "RIGHT", 4, 0); rl:SetText(L["Receive"])
    rcv:SetScript("OnClick", function(b) PR.SetReceive(b:GetChecked()) end)
    rcv:SetScript("OnEnter", function(b)
      GameTooltip:SetOwner(b, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Receive shared profiles"], 1, 0.82, 0)
      GameTooltip:AddLine(L["Other players may send you their profile. You are always asked before it is saved. When off, they get a note that you turned it off."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    rcv:SetScript("OnLeave", function() GameTooltip:Hide() end)
    refreshers[#refreshers + 1] = function() rcv:SetChecked(PR.ReceiveEnabled()) end
    pro:nextRow()
    pro:text(L["A profile holds the Settings and Quality of Life options. Window size and position, lists and collected data are not part of it. Switching reloads the interface."])
    refreshers[#refreshers + 1] = refresh
    PR.onChange = refresh
    pro:finish()
  end

  local bottom = math.min(colY[1], colY[2])
  local footer = FLT.NewFS(page, nil, "OVERLAY", "GameFontDisableSmall")
  footer:SetPoint("TOPLEFT", 14, bottom - 2); footer:SetWidth(COL_X[2] + COL_W - 24); footer:SetJustifyH("LEFT") -- wraps (German was cut off)
  footer:SetText(L["Like Essentials Forever or have an idea? Post on our Discord (bug button in the title bar) - feedback and suggestions are always welcome."])
  page:SetHeight(-bottom + 12 + math.max(12, footer:GetStringHeight() or 12))

  -- three pages: General (the options above), Appearance (UI/Appearance.lua; 2026-12-25) and Modules (Ess/ModuleManager.lua;
  -- 2026-12-23, user: no longer in the side menu). Built when they are first opened.
  local MM = FLT.Ess and FLT.Ess.ModuleManager
  local host = CreateFrame("Frame", nil, panel); host:SetPoint("TOPLEFT", 0, -104); host:SetPoint("BOTTOMRIGHT", 0, 4)
  local pages, tabs = { general = sf }, {}
  local build = {
    appearance = UI.Appearance and function()
      local s = newSheet(panel); UI.Appearance.Create(s)
      s.page:SetHeight(-math.min(s.colY[1], s.colY[2]) + 8); s.Refresh()
      return s.frame
    end or nil,
    modules = MM and function() return MM.CreatePage(host) end or nil,
  }
  function UI.ShowSettingsPage(which)
    if not pages[which] and not build[which] then which = "general" end
    pages[which] = pages[which] or build[which]()
    for key, f in pairs(pages) do f:SetShown(key == which) end
    for key, b in pairs(tabs) do b:SetActive(key == which) end
  end
  local names = UI.settingsSections
  UI.settingsPageOf = {} -- a section's page, when it is not General
  local last
  for _, t in ipairs({ { "general", L["General"] }, { "appearance", L["Appearance"], { L["Look"], L["Colours"], L["Shadow"], L["Transparency"] } }, { "modules", L["Modules"] } }) do
    local key, label = t[1], t[2]
    if pages[key] or build[key] then
      local b = UI.GoldButton(panel, label, 110, 24, key == "appearance" and UI.ASSET_ROOT .. "icon_look" or nil, 12)
      if b.icon then b.icon:SetVertexColor(FLT.SkinC(1, 0.80, 0.30)) end
      if last then b:SetPoint("LEFT", last, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 10, -76) end
      last = b; tabs[key] = b
      b:SetScript("OnClick", function() UI.ShowSettingsPage(key) end)
      if key ~= "general" then names[#names + 1] = label; UI.settingsPageOf[label] = key end
      for _, word in ipairs(t[3] or {}) do names[#names + 1] = word; UI.settingsPageOf[word] = key end
    end
  end
  UI.ShowSettingsPage("general")

  panel:Hide()
  return panel
end

UI.RegisterPanel({ key="settings", label=N"Settings", order=0, tabWidth=27, icon="Interface\\Icons\\INV_Misc_Gear_01", create=createSettingsPanel, combatLock=true })
