local _, FLT = ...
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
-- 6.2.0: the builders below (category, group, row, check, check2, choice, button, hint) get the ENGLISH texts (N"...")
-- and translate them where they are shown; the search finds both the English and the translated words
local UI = FLT.UI

-- Quality of Life tab: one switch per feature (defaults in QoL.lua DEFAULTS).
-- Logic lives in QoL.lua (FLT.QoL).

local unpack = unpack or table.unpack
local openDropDown -- below

-- Yellow "!" (tooltip "New") next to options added since the last live release.
-- Kept for all versions of a minor line (5.7.0 ... 5.7.x); emptied when the next minor line
-- (5.8.0) starts (TODO.md "Neu-Markierungen").
local NEW_TAGS = { -- option key = version; since 6.3.0 (user 27.11.2026) a mark lives for one version (and its hotfixes) only
  dungeonPos = "6.17.0", -- your position on the dungeon map, back from bearings (6.17.0-beta2)
}
-- placed left of the checkbox (or of the label when there is none), user 16.10.
local function newTag(parent, anchor, key, dx)
  if not NEW_TAGS[key] then return end
  local m = UI.NewMark(parent, string.format(L["New in Essentials Forever %s."], NEW_TAGS[key]))
  m:SetPoint("RIGHT", anchor, "LEFT", dx or -2, 0)
  return m
end

-- Shared drop-down list (UI.OpenDropDown in Widgets.lua)
openDropDown = function(...) return UI.OpenDropDown(...) end


-- Preview popup: a framed picture that shows what a feature looks like in game.
-- previews[key] = { tex, width, height (shown size), texcoord bottom }
local PREVIEWS = {
  bagsFull = { title = N"Bags full helper", tex = "preview_bagsfull", w = 560, h = 183, t = 167 / 256 },
  questXP = { title = N"Quest XP on the experience bar", tex = "preview_questxp", w = 640, h = 119, t = 190 / 256 },
  -- the user's screenshots of 01.11.2026 (tools/art/proc_qol_previews.py, source_images/qol_previews)
  bossDrops = { title = N"Boss drops", tex = "preview_bossdrops", w = 462, h = 285, r = 462/512, t = 285/512 },
  buffIconOnly = { title = N"Buff reminder - icon only", tex = "preview_bufficononly", w = 158, h = 178, r = 99/128, t = 111/128 },
  buffReminder = { title = N"Buff reminder", tex = "preview_buffreminder", w = 451, h = 124, r = 451/512, t = 124/128 },
  gearValue = { title = N"Gear Value", tex = "preview_gearvalue", w = 352, h = 237, r = 352/512, t = 237/256 },
  mapButton = { title = N"Essentials Forever button on the map", tex = "preview_mapbutton", w = 312, h = 322, r = 312/512, t = 322/512 },
  mapZoneLevel = { title = N"Zone level range", tex = "preview_mapzonelevel", w = 442, h = 82, r = 442/512, t = 82/128 },
  mmCollect = { title = N"Collect minimap buttons", tex = "preview_collector", w = 276, h = 97, r = 276/512, t = 97/128 },
  shortStats = { title = N"Short green stats", tex = "preview_shortstats", w = 465, h = 402, r = 465/512, t = 402/512 },
}
local previewFrame
local function showPreview(key)
  local pv = PREVIEWS[key]; if not pv then return end
  if not previewFrame then
    local f = CreateFrame("Frame", "OneForAllPreviewFrame", UIParent)
    f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
    UI.Draggable(f)
    UI.FramedPanel(f)
    f.title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 16, -12); f.title:SetTextColor(FLT.TextC(1, 0.82, 0.20))
    local close = UI.CloseButton(f); close:SetPoint("TOPRIGHT", -10, -10)
    f.pic = f:CreateTexture(nil, "ARTWORK"); f.pic:SetPoint("TOPLEFT", 16, -40)
    f.picFrame = CreateFrame("Frame", nil, f); f.picFrame:SetAllPoints(f.pic)
    UI.OrnateFrame(f.picFrame, f.picFrame, 10, 2, "OVERLAY", 1)
    f.note = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); f.note:SetPoint("BOTTOMLEFT", 16, 10)
    f.note:SetText(L["Example from the game. Click and drag to move, Escape to close."])
    if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllPreviewFrame") end
    previewFrame = f
  end
  local f = previewFrame
  f.title:SetText(L[pv.title])
  FLT.SetTex(f.pic, UI.ASSET_ROOT .. pv.tex); f.pic:SetTexCoord(0, pv.r or 1, 0, pv.t)
  f.pic:SetSize(pv.w, pv.h)
  f:SetSize(math.max(pv.w + 32, 360), pv.h + 74)
  f:ClearAllPoints(); f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  f:Show(); f:Raise()
end

-- "Never suggested" list of the bags full helper: one row per item with an X to
-- take it off the list again, plus "Remove all". Opens below its button.
local neverMenu
local NEVER_ROWS = 10
local function itemLook(id)
  local name, quality, icon
  pcall(function()
    local info = { (C_Item and C_Item.GetItemInfo or GetItemInfo)(id) }
    name, quality, icon = info[1], info[3], info[10]
  end)
  if not icon then pcall(function() icon = (C_Item and C_Item.GetItemIconByID or GetItemIcon)(id) end) end
  if not name then pcall(function() if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end end) end
  return name, quality, icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- src (optional): another list in the same menu - { get, remove, clear, title, empty, removeTip, confirm }
-- (the own junk list, 5.7.3)
local function showNeverList(owner, onChange, src)
  local Q = FLT.QoL
  if not neverMenu then
    local catcher = CreateFrame("Button", nil, UIParent); catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG"); catcher:SetFrameLevel(1); catcher:RegisterForClicks("AnyUp"); catcher:Hide()
    local m = CreateFrame("Frame", nil, UIParent); m:SetFrameStrata("FULLSCREEN_DIALOG"); m:SetFrameLevel(20)
    m:EnableMouse(true); m:EnableMouseWheel(true); m:Hide(); m:SetWidth(300)
    UI.FramedPanel(m)
    catcher:SetScript("OnClick", function() m:Hide() end)
    m:SetScript("OnHide", function() catcher:Hide() end)
    m.catcher, m.rows, m.offset = catcher, {}, 0
    m.title = FLT.NewFS(m, nil, "OVERLAY", "GameFontNormal"); m.title:SetPoint("TOPLEFT", 12, -10); m.title:SetTextColor(FLT.TextC(1, 0.82, 0.20))
    m.empty = FLT.NewFS(m, nil, "OVERLAY", "GameFontDisableSmall"); m.empty:SetPoint("TOPLEFT", 12, -32); m.empty:SetWidth(276); m.empty:SetJustifyH("LEFT")
    m.empty:SetText(L["Nothing on the list. In the bags full helper, the X button puts an item here so it is never suggested again."])
    m.more = FLT.NewFS(m, nil, "OVERLAY", "GameFontDisableSmall")
    m.clear = UI.GoldButton(m, L["Remove all"], 110, 22, nil, 11); m.clear:SetPoint("BOTTOMRIGHT", -10, 10)
    m.more:SetPoint("BOTTOMLEFT", 12, 16)
    for i = 1, NEVER_ROWS do
      local r = CreateFrame("Frame", nil, m); r:SetSize(280, 22); r:SetPoint("TOPLEFT", 10, -30 - (i - 1) * 24)
      r:EnableMouse(true)
      local hi = r:CreateTexture(nil, "BACKGROUND"); hi:SetAllPoints(); hi:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.12)); hi:Hide()
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 2, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.text:SetPoint("LEFT", 26, 0); r.text:SetWidth(222); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
      r.x = CreateFrame("Button", nil, r); r.x:SetSize(16, 16); r.x:SetPoint("RIGHT", -4, 0)
      r.x:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up"); r.x:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
      r.x:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["Remove from the list"]); GameTooltip:AddLine(L[neverMenu.src.removeTip], 1, 1, 1, true); GameTooltip:Show() end)
      r.x:SetScript("OnLeave", function() GameTooltip:Hide() end)
      r:SetScript("OnEnter", function(self)
        hi:Show()
        if self.id then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, self.id); GameTooltip:Show() end
      end)
      r:SetScript("OnLeave", function() hi:Hide(); GameTooltip:Hide() end)
      m.rows[i] = r
    end
    m:SetScript("OnMouseWheel", function(self, delta)
      local n = #(self.ids or {})
      self.offset = math.max(0, math.min(math.max(0, n - NEVER_ROWS), self.offset - delta))
      self.fill()
    end)
    neverMenu = m
  end
  local m = neverMenu
  if m:IsShown() and m.owner == owner then m:Hide(); return end
  src = src or { get = Q.GetNeverItems, remove = Q.RemoveNever, clear = Q.ClearNever, title = N"Never suggested",
    empty = N"Nothing on the list. In the bags full helper, the X button puts an item here so it is never suggested again.",
    removeTip = N"The bags full helper may suggest this item again.", confirm = N"Remove all items from the\n\"never suggest\" list?" }
  m.src = src
  m.empty:SetText(L[src.empty])
  local retried = false
  m.fill = function()
    local ids = src.get(); m.ids = ids
    m.offset = math.max(0, math.min(m.offset, #ids - NEVER_ROWS))
    m.title:SetText(L[src.title] .. "  |  " .. (#ids == 1 and L["1 item"] or string.format(L["%d items"], #ids)))
    m.empty:SetShown(#ids == 0)
    local missing = false
    for i, r in ipairs(m.rows) do
      local id = ids[i + m.offset]
      if id then
        local name, quality, icon = itemLook(id)
        if not name then missing = true end
        r.id = id
        r.icon:SetTexture(icon)
        r.text:SetText((name or (L["Item"] .. " " .. id)) .. (src.label and ("  |cffb8b0a0" .. src.label(id) .. "|r") or ""))
        local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if c then r.text:SetTextColor(c.r, c.g, c.b) else r.text:SetTextColor(0.92, 0.90, 0.84) end
        -- an editable amount (6.5.0-beta5, user 29.11.: "wo trage ich nun dort meine menge ein?" - the Restock list)
        if src.amount then
          if not r.num then
            local e = FLT.SkinBlizz(CreateFrame("EditBox", nil, r, "InputBoxTemplate")); r.num = e
            e:SetSize(46, 18); e:SetPoint("RIGHT", r.x, "LEFT", -8, 0); e:SetAutoFocus(false); e:SetNumeric(true); e:SetMaxLetters(4); e:SetJustifyH("CENTER")
            local function save(self)
              local v = tonumber(self:GetText())
              if self.id and v and v > 0 and neverMenu.src.amount then neverMenu.src.amount(self.id, v) end
              if self.id and neverMenu.src.amount then self:SetText(tostring(neverMenu.src.amount(self.id) or "")) end
            end
            e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
            e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            e:SetScript("OnEditFocusLost", save)
            e:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["How many to keep"]); GameTooltip:AddLine(L["Type the amount and press Enter."], 1, 1, 1, true); GameTooltip:Show() end)
            e:SetScript("OnLeave", function() GameTooltip:Hide() end)
          end
          r.num.id = id; r.num:SetText(tostring(src.amount(id) or "")); r.num:Show(); r.text:SetWidth(170)
        elseif r.num then r.num.id = nil; r.num:Hide(); r.text:SetWidth(222)
        else r.text:SetWidth(222) end
        r.x:SetScript("OnClick", function()
          if src.hideOnRemove then m:Hide(); src.remove(id); return end -- (asks first: the dialog must not sit under this list)
          src.remove(id); m.fill(); if onChange then onChange() end
        end)
        r:Show()
      else
        r.id = nil; r:Hide()
      end
    end
    local shown = math.min(#ids, NEVER_ROWS)
    if #ids > NEVER_ROWS then m.more:SetText(L["Scroll for more"]); m.more:Show() else m.more:Hide() end
    m.clear:SetEnabled(#ids > 0); m.clear:SetLook(#ids > 0)
    m:SetHeight(#ids == 0 and 110 or (30 + shown * 24 + 40))
    if missing and not retried and C_Timer and C_Timer.After then
      retried = true
      C_Timer.After(0.6, function() if m:IsShown() then m.fill() end end)
    end
  end
  m.clear:SetScript("OnClick", function()
    m:Hide()
    UI.Confirm(L[src.confirm], function() src.clear(); if onChange then onChange() end end, L["Remove all"])
  end)
  m.offset = 0
  m.fill()
  m:ClearAllPoints(); m:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
  m.owner = owner
  m.catcher:Show(); m:Show()
end

-- Layout (user 22.10.): a fixed list of groups on the left like Armory and Professions, the options
-- of one group on the right (one per row: switch, name, short description, controls on the right),
-- a search over all options. Opens on Interface.
local function createQoLPanel(parent)
  local CHILD_W = 770 + UI.PAGE_MORE -- scroll child inside the page (its width - margins - scroll bar; ht6: +16)
  local ROW_W = CHILD_W - 8
  local Q = FLT.QoL
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  UI.TitleBand(panel)

  local nav, navTop = UI.PageNav(panel, -74, "emblem_qol", L["Quality of Life"])
  local body = UI.NavBody(panel, nav)

  -- header of the right side: icon, group name, one line about it, search (UI.PageHeader, shared with Dungeons / Hunter Pets)
  local onSearch -- below
  local head = UI.PageHeader(body, { placeholder = L["Search all settings..."], onSearch = function(t) if onSearch then onSearch(t) end end })
  local hIcon, hTitle, hSub = head.icon, head.title, head.sub
  -- ht7 (user 30.10.): no line under the group header any more

  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, body, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 10, -60); sf:SetPoint("BOTTOMRIGHT", -28, 8)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(CHILD_W, 10); sf:SetScrollChild(child)
  UI.PlaceScrollBar(sf)
  local empty = FLT.NewFS(child, nil, "OVERLAY", "GameFontDisable"); empty:SetPoint("TOPLEFT", 12, -12); empty:SetText(L["No setting matches your search."]); empty:Hide()

  local refreshers, cats, current, search = {}, {}, nil, ""
  local layout, updateCounts -- below

  -- at: the option name of a row: the tooltip then sits in a fixed column of that row (user 01.11.; was right of the
  -- name, user 24.10.)
  local function hint(widget, title, text, at)
    local function show(self)
      if at then
        -- under the row, left-aligned with the name (user 03.11.: right of the text it covered the boxes and
        -- buttons; 01.11.: a fixed place, not next to the name where it jumped with every row)
        GameTooltip:SetOwner(self, "ANCHOR_NONE"); GameTooltip:ClearAllPoints()
        GameTooltip:SetPoint("TOPLEFT", at:GetParent() or at, "BOTTOMLEFT", 56, 2)
      else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      end
      GameTooltip:AddLine(L[title], FLT.SkinC(1, 0.82, 0))
      if text then GameTooltip:AddLine(L[text], 1, 1, 1, true) end
      GameTooltip:Show()
    end
    if not at then
      widget:HookScript("OnEnter", show)
      widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
      return
    end
    -- rows: only over the name and the description, not over the controls on the right (user 03.11.: the big
    -- tooltip covered the boxes); followed while the mouse is on the row only
    local row = at:GetParent() or at
    local shown = false
    local function over(self)
      local x = GetCursorPosition and GetCursorPosition()
      local sc = self:GetEffectiveScale() or 1
      local right = math.max(at:GetRight() or 0, (row.desc and row.desc:GetRight()) or 0) + 12
      local inside = not x or (x / sc) <= right
      if inside and not shown then shown = true; show(self)
      elseif not inside and shown then shown = false; GameTooltip:Hide() end
    end
    widget:HookScript("OnEnter", function(self) shown = false; over(self); self:SetScript("OnUpdate", over) end)
    widget:HookScript("OnLeave", function(self) self:SetScript("OnUpdate", nil); shown = false; GameTooltip:Hide() end)
  end

  -- nav = shorter name for the button on the left (when the full one touches the count)
  local function category(key, label, icon, desc, nav)
    local c = { key = key, label = label, icon = icon, desc = desc, nav = nav, groups = {}, checks = {} }
    c.title = UI.SectionTitle(child, L[label], 8, 0, -8); c.title:Hide(); c.title.divider:Hide() -- heading in search results
    cats[#cats + 1] = c
    return c
  end
  -- the bigger helpers with settings of their own (info bar, dungeon tracker ...) are modules (Settings > Modules, Ess/ModuleManager.lua;
  -- 2026-12-26, user: "we can add them as modules ... remove this page from qol"): their options are made here like all others, on a frame
  -- of their own (host) that the Modules page shows; here only the search does
  local tools = {}
  local function tool(key)
    local m = FLT.Ess.ModuleManager.byKey[key]
    local t = { key = key, label = m.label, groups = {}, checks = {}, host = CreateFrame("Frame", nil, child) }
    t.host:SetSize(CHILD_W, 10); t.host:SetPoint("TOPLEFT"); t.host:Hide()
    t.title = UI.SectionTitle(t.host, L[t.label], 8, 0, -8); t.title:Hide(); t.title.divider:Hide()
    tools[#tools + 1] = t
    return t
  end
  local function group(cat, title)
    for _, x in ipairs(cat.groups) do if x.name == title then return x end end -- (the files of a module share one heading)
    local g = { cat = cat, rows = {} }
    g.title = UI.SectionTitle(cat.host or child, L[title], 8, 0, -8); g.title:Hide(); g.title.divider:Hide()
    g.name = title
    cat.groups[#cat.groups + 1] = g
    return g
  end

  -- search text of a row: the English and the shown (translated) words
  local function findText(...)
    local t = {}
    for i = 1, select("#", ...) do local v = select(i, ...); if v then t[#t + 1] = v; if L[v] ~= v then t[#t + 1] = L[v] end end end
    return table.concat(t, " "):lower()
  end
  -- one option row: name and a short grey line below; tip = the longer text in the tooltip
  local function row(g, label, desc, tip, indent)
    local r = CreateFrame("Button", nil, g.cat.host or child); r:SetSize(ROW_W, 34); r:Hide() -- 40 -> 34 (user 01.11.: tighter)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.06))
    r.indent = indent or 0
    r.label = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.label:SetPoint("TOPLEFT", 60 + r.indent, -3); r.label:SetText(L[label]) -- 12 pt, rows closer (user 01.11.); room for the switch (was 42)
    r.desc = FLT.NewFS(r, nil, "OVERLAY", "GameFontDisableSmall"); r.desc:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -3)
    r.desc:SetJustifyH("LEFT"); r.desc:SetWordWrap(false); r.desc:SetText(desc and L[desc] or "")
    r.rightW = 0
    r.find = findText(label, desc, tip, g.name, g.cat.label)
    if tip then hint(r, label, tip, r.label) end
    r.name, r.tip = label, tip
    g.rows[#g.rows + 1] = r
    return r
  end
  -- controls sit on the right of the row, right to left
  local function place(r, w, gap)
    w:ClearAllPoints(); w:SetPoint("RIGHT", r, "RIGHT", -10 - r.rightW, 0)
    r.rightW = r.rightW + w:GetWidth() + (gap or 6)
  end
  local function button(r, text, w, tip, onClick)
    local b = UI.GoldButton(r, L[text], w, 22, nil, 11); place(r, b)
    b:SetScript("OnClick", onClick)
    if tip then hint(b, text, tip) end
    return b
  end
  local function dropButton(r, w)
    local b = UI.GoldButton(r, "", w or 128, 22, nil, 11); place(r, b)
    local arrow = b:CreateTexture(nil, "OVERLAY"); arrow:SetSize(12, 12); arrow:SetPoint("RIGHT", -8, 0)
    FLT.SetTex(arrow, UI.ASSET_ROOT .. "chevron"); arrow:SetTexCoord(0, 0.5, 0, 1)
    -- the arrow counts as the button's icon behind the text, so a long choice widens the button instead of running into it
    -- (6.7.0-beta21, user 01.12.: "Auto (the fresher price)" ran into the arrow)
    b.icon, b.iconRight, b.iconGap = arrow, true, 8
    return b, arrow
  end

  -- switch in front of the row; get/set default to Q.Get/Q.Set(key); clicking the row toggles it too
  local function switch(r, g, key, get, set, onChange)
    local cb = FLT.SkinBlizz(CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate"))
    cb:SetSize(24, 24); cb:SetPoint("LEFT", 8 + r.indent, 0)
    get = get or function() return Q.Get(key) and true or false end
    set = set or function(v) Q.Set(key, v) end
    cb:SetScript("OnClick", function(b) set(b:GetChecked() and true or false); if onChange then onChange() end; updateCounts() end)
    r:SetScript("OnClick", function() cb:Click() end)
    refreshers[#refreshers + 1] = function() cb:SetChecked(get()) end
    if r.tip then hint(cb, r.name, r.tip, r.label) end
    g.cat.checks[#g.cat.checks + 1] = get
    if key then
      if newTag(r, cb, key, 4) then g.cat.new = true end
      if PREVIEWS[key] then -- small preview button behind the name for features with a picture
        local pb = CreateFrame("Button", nil, r); pb:SetSize(18, 18); pb:SetPoint("LEFT", r.label, "RIGHT", 6, 0)
        local pic = pb:CreateTexture(nil, "ARTWORK"); pic:SetAllPoints(); FLT.SetTex(pic, "Interface\\Icons\\INV_Misc_Spyglass_02"); pic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pb:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        pb:SetScript("OnClick", function() showPreview(key) end)
        hint(pb, N"Show preview", N"A picture of how it looks in the game.")
      end
    end
    r.cb = cb
    return cb
  end
  local function check(g, label, desc, tip, key, indent, get, set)
    local r = row(g, label, desc, tip, indent)
    switch(r, g, key, get, set)
    return r
  end
  -- two switches in one row (user 05.11.: the sub-options took too much room): a = left, b = right half;
  -- each { label, desc, tip, key }
  local function check2(g, a, b, indent)
    local r = check(g, a[1], a[2], a[3], a[4], indent)
    local half = math.floor((ROW_W - (indent or 0)) / 2)
    r.rightW = ROW_W - half - (indent or 0) -- the left text ends at the middle
    local h = CreateFrame("Button", nil, r); h:SetSize(ROW_W - half - (indent or 0), 34); h:SetPoint("TOPLEFT", half + (indent or 0), 0)
    h.indent = 0
    h.label = FLT.NewFS(h, nil, "OVERLAY", "GameFontHighlight"); h.label:SetPoint("TOPLEFT", 60, -3); h.label:SetText(L[b[1]])
    h.desc = FLT.NewFS(h, nil, "OVERLAY", "GameFontDisableSmall"); h.desc:SetPoint("TOPLEFT", h.label, "BOTTOMLEFT", 0, -3)
    h.desc:SetJustifyH("LEFT"); h.desc:SetWordWrap(false); h.desc:SetText(b[2] and L[b[2]] or ""); h.desc:SetWidth(h:GetWidth() - 76)
    h.name, h.tip = b[1], b[3]
    if b[3] then hint(h, b[1], b[3], h.label) end
    r.find = r.find .. " " .. findText(b[1], b[2], b[3])
    switch(h, g, b[4])
    return r
  end
  -- drop-down on the right; onKey: optional switch in front, the drop-down is greyed out while it is off
  local function choice(g, label, desc, tip, key, options, onKey, indent)
    local r = row(g, label, desc, tip, indent)
    local b, arrow = dropButton(r)
    local function show()
      local cur, text = Q.Get(key), options[1].label
      for _, o in ipairs(options) do if o.key == cur then text = o.label end end
      b:SetLabel(L[text])
      if onKey then
        local on = Q.Get(onKey) and true or false
        b:SetLook(on); b:SetEnabled(on); arrow:SetAlpha(on and 1 or 0.35)
      end
    end
    b:SetScript("OnClick", function(self)
      local shown = {} -- the option labels in the chosen language (the tables keep the English ones)
      for i, o in ipairs(options) do shown[i] = { key = o.key, label = L[o.label] } end
      openDropDown(self, shown, Q.Get(key), function(v) Q.Set(key, v); show() end)
    end)
    if tip then hint(b, label, tip) end
    if onKey then switch(r, g, onKey, nil, nil, show) else newTag(r, r.label, key) end
    refreshers[#refreshers + 1] = show
    return r
  end

  ---------------------------------------------------------------------------------------------------
  -- INTERFACE (first, the tab opens here; user 22.10.)
  local c = category("iface", N"Interface", "Interface\\Icons\\INV_Misc_Gear_01", N"Bags, windows and other helpers for the game's interface.")
  local g = group(c, N"General")
  check(g, N"Free bag slots on the backpack", N"Shows the number of free slots on your backpack.", N"Counts all normal bags (quivers, ammo and profession bags are not counted).", "bagSlots")
  check(g, N"All ammo on the quiver", N"Your quiver or ammo pouch shows all arrows / bullets in your bags.", N"Instead of only what it holds; the game shows \"*\" for more than 999. On by default for hunters.", "quiverAmmo")
  if FLT.Ess and FLT.Ess.EUI and C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI") then
    check(g, N"Let Essentials Forever manage EllesmereUI", N"Turns off EllesmereUI's parts that Essentials Forever also has, and its unused modules.", N"At every login: EllesmereUI's loot feed, zone levels, quick loot and tooltip ID lines off, its buff reminder, data bars, quickdraw and group finder modules disabled; where both have a feature, EllesmereUI's is the main one. Off: Essentials Forever never changes EllesmereUI. A change counts after /reload.", "euiManage")
  end
  local T_INFO = tool("infobar")
  g = group(T_INFO, N"Info bar")
  check(g, N"Info bar", N"A band at the top of the screen with the information you choose.", N"Starts empty: right-click the band to add elements (gold, bags, durability, experience, location, clock, FPS, new trainer spells, Library Books, hearthstone, class reagent, guild, friends, mail, Value spec, the tabs of the Essentials Forever window, the Data Broker elements of your other addons) or to pin it. Pinned it stays open; else it folds up to a small tab 3 seconds after the mouse left it and opens while the mouse is on it. Click an element to open what belongs to it.", "infoBar")
  do -- size of the info bar (user 08.11.)
    local r = row(g, N"Size", N"How large the info bar is.", nil, 24)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val, 10)
    local sl = UI.Slider(r, 130, 50, 150, 5, function(v)
      val:SetText(v .. " %")
      if Q.Get("infoBarScale") ~= v then Q.Set("infoBarScale", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Size", N"50 - 150 %. Mouse wheel or drag.")
    refreshers[#refreshers + 1] = function() local v = Q.Get("infoBarScale") or 100; sl:SetValue(v); val:SetText(v .. " %") end
  end
  do -- how long the bar stays open after the mouse left it (user 09.11.)
    local r = row(g, N"Stay open", N"Only when not pinned.", nil, 24)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val, 10)
    local sl = UI.Slider(r, 130, 1, 10, 1, function(v)
      val:SetText(v .. " s")
      if Q.Get("infoBarDelay") ~= v then Q.Set("infoBarDelay", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Stay open", N"1 - 10 seconds after the mouse left the bar. Mouse wheel or drag.")
    refreshers[#refreshers + 1] = function() local v = Q.Get("infoBarDelay") or 3; sl:SetValue(v); val:SetText(v .. " s") end
  end
  do -- background colour, opacity and back to the defaults (6.2.2-beta43, user 09.11.)
    local r = row(g, N"Background colour", N"The colour of the bar's background; the gold line stays.", nil, 24)
    local sw = UI.GoldButton(r, "", 50, 22, nil, 11); place(r, sw)
    local chip = sw:CreateTexture(nil, "OVERLAY"); chip:SetSize(30, 12); chip:SetPoint("CENTER")
    local function show() local c = Q.Get("infoBarColor"); local d = FLT.InfoBar and FLT.InfoBar.DEFAULT_COLOR or { 0, 0, 0 }
      if type(c) ~= "table" then c = d end; chip:SetColorTexture(c[1], c[2], c[3], 1) end
    local function setColor(cr, cg, cb) Q.Set("infoBarColor", { cr, cg, cb }); show() end
    sw:SetScript("OnClick", function()
      local c = Q.Get("infoBarColor")
      UI.PickColor(type(c) == "table" and c or FLT.InfoBar and FLT.InfoBar.DEFAULT_COLOR or { 0, 0, 0 }, setColor)
    end)
    hint(sw, N"Background colour", N"Click to choose a colour.")
    refreshers[#refreshers + 1] = show
  end
  do
    local r = row(g, N"Opacity", N"How visible the whole bar is.", nil, 24)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val, 10)
    local sl = UI.Slider(r, 130, 10, 100, 5, function(v)
      val:SetText(v .. " %")
      if Q.Get("infoBarAlpha") ~= v then Q.Set("infoBarAlpha", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Opacity", N"10 - 100 %. Mouse wheel or drag.")
    refreshers[#refreshers + 1] = function() local v = Q.Get("infoBarAlpha") or 100; sl:SetValue(v); val:SetText(v .. " %") end
  end
  do
    local r = row(g, N"Default look", N"Size, stay open, colour and opacity back to the default values.", nil, 24)
    button(r, N"Default", 70, N"Your elements stay as they are.", function()
      Q.Set("infoBarScale", nil); Q.Set("infoBarDelay", nil); Q.Set("infoBarColor", nil); Q.Set("infoBarAlpha", nil)
      for _, fn in ipairs(refreshers) do pcall(fn) end
    end)
  end
  do -- 6.2.5 (user 11.11.): the bar can be moved (Shift-drag) - this puts it back when it got lost somewhere
    local r = row(g, N"Bar position", N"Back to the top middle of the screen.", nil, 24)
    button(r, N"Reset", 60, N"For when the bar was moved somewhere you can't reach it.", function()
      if FLT.InfoBar and FLT.InfoBar.ResetPosition then FLT.InfoBar.ResetPosition() end
    end)
  end
  g = group(c, N"Windows")
  do
    local r = check(g, N"Move Blizzard windows", N"Drag windows like the character or quest log window anywhere.", N"Drag windows such as the character, merchant or quest log window with the left mouse button. Positions are remembered.", "moveWindows")
    button(r, N"Reset", 60, N"Moved Blizzard windows go back to their default place.", function() Q.ResetWindowPositions() end)
  end
  do
    local r = check(g, N"Resize Blizzard windows", N"Hold Ctrl and drag a window with the right mouse button to change its size.", N"Hold Ctrl and the right mouse button on a window like the character or quest log window and drag: right or down makes it larger, left or up smaller (50 - 150 %). The size shows at the cursor and is remembered.", "resizeWindows")
    button(r, N"Reset", 60, N"Resized Blizzard windows go back to their normal size.", function() Q.ResetWindowSizes() end)
  end
  -- the dungeon tracker (6.2.14): here with the other windows of OneForAll, not under World Map (user 23.11.)
  g = group(tool("tracker"), N"Dungeon tracker")
  do
    local r = check(g, N"Dungeon tracker", N"A small window in dungeons and raids: time, bosses, XP, quests.", N"Shows the run as a list of its bosses: the next boss on top with a gold bar, the bosses killed folded into one line (with their kill times when unfolded), the rest under \"N more\"; a green triangle when a boss drops an upgrade for you, a star for your wishlist, \"!\" when a quest in your log needs it. The first line counts the bosses killed (3 / 8 defeated), the head holds map, quests and settings; below the time (with your best time), the mobs' XP and the gold. Left-click a boss: target it (a rare also gets a skull) and pick a raid mark in the dropdown, Shift-click: Essentials Forever on that boss, right-click: its loot (both close by themselves after 5 s). Drag to move, the corner to resize, /ess tracker hides or shows it. Every run is kept in Dungeons & Raids > History, also with the tracker off.", "runTracker")
    -- test button: the same as /ess tracker test (user 23.11.)
    button(r, N"Test", 60, N"Shows a test tracker with made-up values; each click shows the next of five dungeons, after the fifth it closes.", function() if FLT.RunTracker then FLT.RunTracker.Test() end end)
    -- 6.9.0-beta3 (user 03.12.: "beim tracker bitte noch einen setup button ... in die settings vom dungeon tracker")
    button(r, N"Settings", 90, N"Opens the dungeon tracker's settings window (the same as the cog on the tracker).", function() if FLT.RunTracker and FLT.RunTracker.OpenSettings then FLT.RunTracker.OpenSettings() end end)
  end
  if FLT.Ess and FLT.Ess.BattleTracker then -- Ess/BattleTracker.lua
    local B = FLT.Ess.BattleTracker
    check(g, N"Battleground honor and reputation", N"The battleground window also shows honor, kills and reputation gained.", N"In the same window as the timers: honorable kills, honor, honor per hour and every reputation you gained. It stays 3 minutes after you leave, with the result.",
      nil, nil, function() return B.Settings().enabled end, function(v) B.Settings().enabled = v; B.Update() end)
  end
  if FLT.Ess and FLT.Ess.BattleTimers then -- Ess/BattleTimers.lua
    local T = FLT.Ess.BattleTimers
    local r = check(g, N"Battleground timers", N"A small window in battlegrounds: bases being taken, flags, gates and when it ends.", N"Counts down until a base changes hands, a flag is back or the gates open, and shows the score with the time until somebody wins if the bases stay as they are. A base already under attack when you come in shows a question mark. Drag to move it.",
      nil, nil, function() return T.Settings().enabled end, function(v) T.Settings().enabled = v; T.Update() end)
    button(r, N"Test", 60, N"Shows the window with made-up values; click again to close it.", function() T.Test() end)
    check(g, N"Battleground queue time", N"The timers window also shows how long you have been in the queue.", N"While you wait for a battleground: the time waited, what the game expects, and how long you can still enter once it is ready.",
      nil, nil, function() return T.Settings().queue end, function(v) T.Settings().queue = v; T.Update() end)
  end
  do -- 6.13.0-beta7 (user 09.12.2026: "in den qol eine einstellung machen fuer liste oder nur portraits")
    local r = row(g, N"Layout", N"The bosses as a list, or only their portraits side by side.", N"List: one row per boss with its name, the killed ones folded. Portraits only: every boss as a square picture, five in a row - gold edge = the next boss, blue = a rare, a green check = killed. Clicks and tooltips work the same in both.", 24)
    local b = dropButton(r, 150)
    local function isGrid() local RT = FLT.RunTracker; return RT and RT.Cfg and RT.Cfg().grid and true or false end
    local function show() b:SetLabel(isGrid() and L["Portraits only"] or L["List"]) end
    b:SetScript("OnClick", function(self)
      openDropDown(self, { { key = "list", label = L["List"] }, { key = "grid", label = L["Portraits only"] } }, isGrid() and "grid" or "list", function(k)
        local RT = FLT.RunTracker
        if RT and RT.Cfg then RT.Cfg().grid = (k == "grid") or nil; if RT.Layout then RT.Layout() end end
        show()
      end)
    end)
    refreshers[#refreshers + 1] = show
  end
  -- MINIMAP: its own entry in the list, under World Map (6.9.0-beta9, user 04.12.: "die optionen zu 'Minimap' links als separaten
  -- eintrag in der Liste fuehren unter World Map"; moved there in the list once all categories exist)
  local iface = c
  c = category("minimap", N"Minimap", "Interface\\Icons\\INV_Misc_Spyglass_02", N"The Essentials Forever button and the bar for other addons' minimap buttons.")
  g = group(c, N"Minimap")
  do -- the logo colours as small logos to click (like the welcome setup; user 31.10.: no drop-down)
    local r = row(g, N"Logo color", N"The color of the Essentials Forever minimap button.", N"Also the button of the minimap button collector.")
    local marks = {}
    for i = #Q.LOGO_COLORS, 1, -1 do
      local o = Q.LOGO_COLORS[i]
      local b = CreateFrame("Button", nil, r); b:SetSize(26, 26); place(r, b, 8)
      local t = b:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); t:SetTexture(UI.ASSET_ROOT .. "logo_round_" .. (o.key == "bronze" and "teal" or o.key))
      if FLT.TintLogo then FLT.TintLogo(t, o.key) end
      local sel = b:CreateTexture(nil, "OVERLAY"); sel:SetPoint("TOPLEFT", -4, 4); sel:SetPoint("BOTTOMRIGHT", 4, -4)
      sel:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"); sel:SetBlendMode("ADD")
      b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
      b:SetScript("OnClick", function() Q.Set("logoColor", o.key); for k, m in pairs(marks) do m:SetShown(k == o.key) end end)
      b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L[o.label]); GameTooltip:Show() end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      marks[o.key] = sel
    end
    refreshers[#refreshers + 1] = function() local cur = Q.Get("logoColor") for k, m in pairs(marks) do m:SetShown(k == cur) end end
  end
  do -- size of the logo button (6.2.11, user 17.11.): the minimap button and the collector button
    local r = row(g, N"Logo size", N"How large the Essentials Forever minimap button is.", N"Also the button of the minimap button collector.", 24)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val, 10)
    local sl = UI.Slider(r, 130, 60, 150, 5, function(v)
      val:SetText(v .. " %")
      if Q.Get("logoSize") ~= v then Q.Set("logoSize", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Logo size", N"60 - 150 %. Mouse wheel or drag.")
    if newTag(r, r.label, "logoSize", -4) then g.cat.new = true end
    refreshers[#refreshers + 1] = function() local v = Q.Get("logoSize") or 100; sl:SetValue(v); val:SetText(v .. " %") end
  end
  -- "Collect minimap buttons" and "Hide the Essential button" exclude each other: the one that is on greys out
  -- the other (user 24.10.; the bar needs its button)
  local collectRow, hideRow
  local function paintMinimap()
    if not (collectRow and hideRow) then return end
    if Q.Get("mmCollect") and Q.Get("mmHide") then Q.Set("mmHide", false) end -- both on (beta1): the collector wins
    local function look(r, on) r.cb:SetEnabled(on); r:SetEnabled(on); r.label:SetAlpha(on and 1 or 0.45); r.desc:SetAlpha(on and 1 or 0.45) end
    look(hideRow, not Q.Get("mmCollect")); look(collectRow, not Q.Get("mmHide"))
  end
  do
    collectRow = row(g, N"Collect minimap buttons", N"Puts the minimap buttons of other addons into one bar.", N"The bar opens from a bigger Essentials Forever button that you can drag anywhere (it is not tied to the minimap). Right-click that button to open Essentials Forever. Switching this off puts all buttons back on the minimap. Not together with \"Hide the Essentials Forever button\".")
    switch(collectRow, g, "mmCollect", nil, nil, paintMinimap)
    button(collectRow, N"Reset", 60, N"Puts the minimap button collector back to its default place next to the minimap.", function() if FLT.ResetMinimapCollector then FLT.ResetMinimapCollector() end end)
  end
  do -- 6.9.0-beta5: buttons dropped out of the bar (Shift + drag) stay on the minimap; a click here brings one back
    local r = row(g, N"Kept on the minimap", N"Buttons you dragged out of the bar (Shift + Alt + drag).", N"They stay on the minimap. Pick one to put it back into the bar.", 24)
    local b = dropButton(r, 110)
    local function show()
      local n = FLT.MinimapCollectorKept and #FLT.MinimapCollectorKept() or 0
      b:SetLabel(n == 0 and L["None"] or n == 1 and L["1 button"] or string.format(L["%d buttons"], n)); b:SetEnabled(n > 0)
    end
    b:SetScript("OnClick", function(self)
      local opts = { { key = 0, label = L["Click: back into the bar"], header = true } }
      for _, name in ipairs(FLT.MinimapCollectorKept and FLT.MinimapCollectorKept() or {}) do
        opts[#opts + 1] = { key = name, label = FLT.MinimapCollectorName and FLT.MinimapCollectorName(name) or name }
      end
      UI.OpenDropDown(self, opts, nil, function(k) if k ~= 0 and FLT.MinimapCollectorUnkeep then FLT.MinimapCollectorUnkeep(k) end; show() end, 220)
    end)
    refreshers[#refreshers + 1] = show
  end
  choice(g, N"Bar opens", N"Where the bar opens next to the Essentials Forever button.", N"Automatic: towards the middle of the screen.", "mmDir", Q.MM_DIR_OPTIONS, nil, 24)
  -- 6.5.0 (Discord, two posts): the bar closes after a few seconds without the mouse on it
  choice(g, N"Bar closes after", N"The bar closes by itself when the mouse is not on it.", N"Counts while the mouse is neither on the bar nor on the Essentials Forever button. Never: the bar stays open until you click the button again.", "mmAutoClose", Q.MM_CLOSE_OPTIONS, nil, 24)
  hideRow = row(g, N"Hide the Essentials Forever button", N"No Essentials Forever button at the minimap.", N"Open Essentials Forever from the game's AddOns list at the minimap or with /ess. Not together with \"Collect minimap buttons\": the bar needs its button.")
  switch(hideRow, g, "mmHide", nil, nil, paintMinimap)
  refreshers[#refreshers + 1] = paintMinimap
  c = iface

  ---------------------------------------------------------------------------------------------------
  -- LOOT & VENDORS
  c = category("loot", N"Loot & Vendors", "Interface\\Icons\\INV_Misc_Bag_10", N"Looting, merchants and auction prices.")
  g = group(c, N"Looting")
  check(g, N"Auto loot", N"The game's own Auto Loot setting.", N"Same as Options > Controls > Auto Loot.", nil, nil,
    function() return Q.GetCVarSwitch("autoLoot") end, function(v) Q.SetCVarSwitch("autoLoot", v) end)
  check(g, N"Quicker loot", N"Takes everything at once when the game auto loots.", N"Instead of item by item.", "quickLoot")
  if FLT.Ess and FLT.Ess.QoLRows then FLT.Ess.QoLRows(c, group, check) end -- Essential: loot sparkles
  g = group(c, N"Merchants")
  check(g, N"Auto repair", N"Repairs all gear at merchants that can repair.", nil, "autoRepair")
  check(g, N"Sell junk", N"Sells all grey items when you open a merchant.", N"Also the items on your own junk list: click an item in your bags with the junk list key (default Alt + right-click) to put it on the list or take it off. Hold Shift at the merchant to skip.", "sellJunk")
  -- the click for the junk list (6.2.12-beta3, user 18.11.: other addons use Alt + right-click too)
  choice(g, N"Junk list key", N"The click that puts an item in your bags on the junk list.", N"Choose another one when an addon of yours uses Alt + right-click on bag items. Clicking again takes the item off the list.", "junkKey", Q.JUNK_KEY_OPTIONS, nil, 24)
  do -- own junk list (5.7.3, GitHub #22)
    local r = row(g, N"Junk list", N"Items you added with the junk list key in your bags.", N"This character's list. Sell junk sells these items too.", 24)
    local b = dropButton(r, 110)
    local function show() local n = #Q.GetJunkItems(); b:SetLabel(n == 1 and L["1 item"] or string.format(L["%d items"], n)) end
    local JUNK = { get = Q.GetJunkItems, remove = Q.RemoveJunk, clear = Q.ClearJunk, title = N"Junk list",
      empty = N"Nothing on the list. Click an item in your bags with the junk list key (default Alt + right-click) to add it - Sell junk then sells it at merchants.",
      removeTip = N"Sell junk will not sell this item any more.", confirm = N"Remove all items from your junk list?" }
    b:SetScript("OnClick", function(self) showNeverList(self, show, JUNK) end)
    refreshers[#refreshers + 1] = show
    newTag(r, r.label, "junkList")
  end
  -- 6.4.0-beta1 (user 27.11.: TSM as well as Auctionator, "Auto/TSM/Auctionator")
  choice(g, N"Auction prices from", N"Where Essentials Forever takes auction house prices from: its own scans, Auctionator or TradeSkillMaster.", N"Without Auctionator, Essentials Forever's own scans (the Auction module) stand in for it. Used by the Skill-Up Helper, Profit, the Crafting List, Farming, Mobs, Bank, the Disenchant value, the loot value of the dungeon tracker, Cheap Upgrades and the Favor calculator. Auto: the fresher price - Auctionator's when you scanned with it within the last hour, else TSM's (its desktop app brings new prices about every hour). TSM / Auctionator: that one first, the other when it has no price. Shopping lists go to Auctionator, or as a search to paste into TSM's Browse tab.", "ahSource", Q.AH_SOURCE_OPTIONS)
  -- 6.2.13-beta19 (user 21.11.: on by default; off = only the button in the auction house is gone)
  -- 6.7.0-beta21 (user 01.12.: "das hier muessen wir anders nennen, da es jetzt ja einen separaten reiter gibt"): the option is the OFA tab now
  if FLT.Ess.Auction then -- (the tab is the Auction module's)
  check(g, N"Essentials Forever tab in the auction house", N"Cheap Upgrades, Suggested items and the wishlist of each of your characters, with the auction scan - and buy them there.", N"An \"Essentials Forever\" tab at the bottom of the auction house, next to the game's tabs (and Auctionator's / TSM's). Left your characters on this server and faction and the lists; on top the slot, level range and filter; a click on an item shows its listings to buy one. The auction scan reads the whole auction house (Blizzard's full scan, once every 15 minutes) and keeps the cheapest price of every Bind on Equip piece of gear, items with a random bonus (\"of the Eagle\") each with their own price - Auctionator has only one price per item. Off: no tab, nothing is read; the Cheap Upgrades then use Auctionator's prices.", "ahScan")
  end
  g = group(tool("bagsfull"), N"Full bags")
  check(g, N"Bags full helper", N"When loot does not fit, offers to destroy the cheapest item.", N"Suggests the cheapest item in your bags (value x stack), destroys it and loots with one click. Quest items, library books, recipes, set pieces, profession tools and items without value are never suggested. Items better than grey need a second click. /ess cheapest shows it any time.", "bagsFull")
  check(g, N"Only grey and white items", N"The helper only suggests poor and common items.", nil, "bagsLowOnly", 24)
  -- 6.5.0 (Discord, 16 votes): items worth more at the auction house are not suggested before cheaper ones
  check(g, N"Value by auction price", N"Counts an item's auction price when it is higher than its sell price.", N"With auction house prices (Loot & Vendors > Auction prices from): an item that sells well at the auction house is no longer the first to go just because a merchant pays little for it.", "bagsAH", 24)
  do -- items the player put on the "never suggest" list
    local r = row(g, N"Never suggested", N"Items you blocked with the X button in the helper.", N"Open the list to allow single items again, or remove all.", 24)
    local b = dropButton(r, 110)
    local function show() local n = #Q.GetNeverItems(); b:SetLabel(n == 1 and L["1 item"] or string.format(L["%d items"], n)) end
    b:SetScript("OnClick", function(self) showNeverList(self, show) end)
    refreshers[#refreshers + 1] = show
  end
  do -- 6.2.17-beta2 (Discord .vgd 24.11., user 24.11.): loot that never opens the helper, filled by hand
    local r = row(g, N"Never opens for", N"Loot on this list never opens the helper.", N"Pick up an item in your bags and drop it on \"Add item\" - for example a Soul Shard: then the shards from Drain Soul never open the helper either.", 24)
    local b = dropButton(r, 110)
    local function show() local n = #Q.GetIgnoreItems(); b:SetLabel(n == 1 and L["1 item"] or string.format(L["%d items"], n)) end
    local IGN = { get = Q.GetIgnoreItems, remove = Q.RemoveIgnore, clear = Q.ClearIgnore, title = N"Never opens for",
      empty = N"Nothing on the list. Pick up an item in your bags and drop it on \"Add item\".",
      removeTip = N"This loot opens the bags full helper again.", confirm = N"Remove all items from the\n\"never opens for\" list?" }
    b:SetScript("OnClick", function(self) showNeverList(self, show, IGN) end)
    local function take()
      local t, id; if GetCursorInfo then t, id = GetCursorInfo() end -- (not "and": that keeps only the first value)
      if t == "item" and id then Q.AddIgnore(id); if ClearCursor then ClearCursor() end; show() end
    end
    local add = button(r, N"Add item", 90, N"Pick up an item in your bags and drop it here.", take)
    add:SetScript("OnReceiveDrag", take)
    refreshers[#refreshers + 1] = show
  end
  do -- 6.5.0 (Discord dopeone, 12 votes): leftover quest items in the bags
    local r = row(g, N"Leftover quest items", N"Quest items in your bags whose quests are all done.", N"Items that mobs drop for a quest (quest data of QuestieDB): when every such quest is done and none is in your quest log, they are listed here, and their tooltip says so. The X deletes all of that item from your bags (asked first). Items that start a quest are never listed.", 24)
    local QI = { title = N"Leftover quest items", empty = N"No leftover quest items in your bags.",
      removeTip = N"Deletes all of this item from your bags.", confirm = N"Delete all leftover quest items from your bags?", hideOnRemove = true,
      get = function() local out = {}; for id in pairs(Q.LeftoverQuestItems()) do out[#out + 1] = id end; table.sort(out); return out end,
      label = function(id) local e = Q.LeftoverQuestItems()[id]; return e and ("x" .. e.count) or "" end }
    QI.remove = function(id)
      local e = Q.LeftoverQuestItems()[id]
      if e then UI.Confirm(string.format(L["Delete %s from your bags?"], e.link or ("item " .. id)), function() Q.DeleteLeftover(id) end, L["Delete"]) end
    end
    QI.clear = function() for id in pairs(Q.LeftoverQuestItems()) do Q.DeleteLeftover(id) end end
    local scan = button(r, N"Scan bags", 100, N"Lists the leftover quest items in your bags.", nil)
    scan:SetScript("OnClick", function(self) showNeverList(self, nil, QI) end)
    newTag(r, r.label, "questLeftovers")
  end
  g = group(tool("lootfeed"), N"Loot feed")
  check(g, N"Show loot feed", N"Looted items and money float up next to your character.", N"Like scrolling combat text.", "lootFeed")
  choice(g, N"Minimum quality", N"Items below this quality are not shown.", nil, "lootFeedQuality", Q.QUALITY_OPTIONS, nil, 24)
  check(g, N"Show money", N"Also shows looted money.", nil, "lootFeedMoney", 24)
  check(g, N"Show weapon skill-ups", N"Weapon and Defense skill increases.", nil, "lootFeedSkillWeapon", 24)
  check(g, N"Show profession skill-ups", N"Skill increases of your professions, also Cooking, First Aid and Fishing.", nil, "lootFeedSkillProf", 24)
  do -- 6.9.0-beta20 (Discord Czar 05.12.): the size of the feed
    local r = row(g, N"Size", N"How big the loot feed is.", nil, 24)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(46); val:SetJustifyH("RIGHT"); place(r, val)
    local sl = UI.Slider(r, 130, 60, 200, 10, function(v)
      val:SetText(v .. " %")
      if Q.Get("lootFeedScale") ~= v then Q.Set("lootFeedScale", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Size", N"From 60 % to 200 %. Mouse wheel or drag; the Test button below shows sample entries.")
    refreshers[#refreshers + 1] = function() local v = Q.Get("lootFeedScale") or 100; sl:SetValue(v); val:SetText(v .. " %") end
  end
  do
    local r = row(g, N"Position", N"Move the feed, show sample entries or put it back.", nil, 24)
    button(r, N"Reset", 70, N"Puts the loot feed back to its default place right of your character.", function() Q.ResetLootFeed() end)
    button(r, N"Test", 70, N"Shows a few sample entries.", function() Q.TestLootFeed() end)
    local move = button(r, N"Move", 70, N"Shows the loot feed area. Drag it where you want it, then click Lock.", nil)
    local function show() move:SetLabel(Q.IsLootFeedUnlocked() and L["Lock"] or L["Move"]); move:SetActive(Q.IsLootFeedUnlocked()) end
    move:SetScript("OnClick", function() Q.SetLootFeedUnlocked(not Q.IsLootFeedUnlocked()); show() end)
    refreshers[#refreshers + 1] = show
  end

  -- QUESTS
  c = category("quests", N"Quests", "Interface\\Icons\\INV_Misc_Note_01", N"Quest givers and quest items in the world.")
  g = group(c, N"Quest givers")
  check(g, N"Accept quests automatically", N"Accepts quests when you talk to a quest giver. Hold Shift to do it by hand.", nil, "autoAccept")
  check(g, N"Turn in quests automatically", N"Turns in finished quests. Hold Shift to do it by hand.", N"If you can choose between rewards, you still pick yourself.", "autoTurnIn")
  -- 6.9.0-beta7 (Discord appleberries, 5 votes): the other way round - by hand unless Shift is held
  check(g, N"Only while holding Shift", N"Accepts and turns in on its own only while you hold Shift.", N"Turns the Shift rule around: without Shift you read and handle quests yourself, with Shift held the two switches above do it for you.", "questShiftOnly", 24)
  g = group(c, N"Experience")
  check(g, N"Quest XP on the experience bar", N"Shows the XP of your finished quests on the experience bar.", N"Marks on the experience bar how much XP your finished quests give when you turn them in. The amount is also shown in the bar's tooltip.", "questXP")
  check(g, N"Only tracked quests", N"Counts only the finished quests you track.", N"Quests you do not track (e.g. ones for later or in a dungeon) are left out.", "questXPTracked", 24)
  g = group(c, N"In the world")
  check(g, N"Best sell price on rewards", N"A gold coin on the quest reward choice that sells for the most.", N"In the quest log and when you turn in a quest with two or more rewards to choose from: the one with the highest vendor price (times the count) gets a gold coin at its top right. The green upgrade arrow stays at the top left, so an item can have both.", "questSellCoin")
  -- TOOLTIPS
  c = category("tips", N"Tooltips", "Interface\\Icons\\INV_Misc_Spyglass_03", N"The look of tooltips and extra lines in them.")
  if FLT.Ess.PrettyTips then -- (module Tooltips on)
    g = group(c, N"Look")
    check(g, N"Pretty tooltips", N"Item, spell and player tooltips as clear, coloured panels.", N"Framed panels in the colour of the item's quality or the spell's school, with icon, name and short stats. Lines of other addons are kept at the bottom. Hold Alt for the game's own tooltip.", "prettyTips")
    -- opacity, padding, shadow (user 2026-12-24: "some minor configs ... these are enough")
    local function slider(label, desc, tip, key, lo, hi, step, unit)
      local r = row(g, label, desc, nil, 24)
      local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
      val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val, 10)
      local sl = UI.Slider(r, 130, lo, hi, step, function(v)
        val:SetText(v .. unit)
        if Q.Get(key) ~= v then Q.Set(key, v) end
      end)
      place(r, sl, 10)
      hint(sl, label, tip)
      refreshers[#refreshers + 1] = function() local v = Q.Get(key); sl:SetValue(v); val:SetText(v .. unit) end
    end
    slider(N"Opacity", N"How solid the background is.", N"0 - 100 %, default 90 %. Lower is more transparent; text and border stay solid. Mouse wheel or drag.", "prettyOpacity", 0, 100, 5, " %")
    slider(N"Padding", N"The space between the content and the border.", N"8 - 30, default 19. Mouse wheel or drag.", "prettyPadding", 8, 30, 1, "")
    slider(N"Border shadow", N"The coloured shadow around the border.", N"0 - 150 %, default 100 %; 0 % is none. Mouse wheel or drag.", "prettyShadow", 0, 150, 10, " %")
  end
  g = group(c, N"Items")
  check(g, N"Boss drops", N"Shows which dungeon boss drops an item.", nil, "bossDrops")
  check(g, N"BiS lists", N"Shows for which classes and specs an item is BiS.", N"Every class and spec whose BiS list (chosen below) has the item among its first five: BiS, 2nd BiS ... 5th BiS, your class first. The lists are the ones of Armory > Gear Planner > BiS List.", "bisTip")
  choice(g, N"BiS list", N"Which BiS list the tooltips show.", N"\"Pre Raid\": before raids. \"T1\": with the first raid tier.", "bisTipList", Q.BIS_TIP_LISTS, "bisTip", 24)
  -- 6.11.0-beta3 (user 06.12.2026: "show only my class / show only my spec - nur eins der beiden kann aktiv sein. beide aus standard"):
  -- Q.Set switches the other one off, the row here shows it at once
  do
    local rc, rs
    rc = check(g, N"Only my class", N"The BiS lines show only your own class.", N"Items that are in none of your class's lists get no BiS lines. Only one of \"Only my class\" and \"Only my spec\" can be on.", "bisTipClass", 24, nil,
      function(v) Q.Set("bisTipClass", v); if rs then rs.cb:SetChecked(Q.Get("bisTipSpec") and true or false) end end)
    rs = check(g, N"Only my spec", N"The BiS lines show only your own spec.", N"Your spec is the talent tree with the most points, as for the Gear Value. A feral druid sees Feral DPS and Feral Tank, a Survival hunter both Survival lists, a Holy paladin Holy and Shockadin. Only one of \"Only my class\" and \"Only my spec\" can be on.", "bisTipSpec", 24, nil,
      function(v) Q.Set("bisTipSpec", v); rc.cb:SetChecked(Q.Get("bisTipClass") and true or false) end)
  end
  -- 6.11.0-beta12 (user 06.12.2026: "den ganzen block rund um gearplaner zu 'Tools' rein machen. das wird immer groesser"): the Gear
  -- Value and its sub-options are a tool with a tile of its own; the Tooltips page goes on below with the other item lines
  local gItems = g
  g = group(tool("gearvalue"), N"Gear Value")
  check(g, N"Gear Value", N"Upgrade or downgrade in % against what you wear.", N"On gear you can use: how much better (green) or worse (red) it is than what you wear, weighted for your talent spec like Armory > Gear Planner. Also a green arrow on upgrades in your bags, the loot roll window and quest rewards, and a gold star for wishlist items (/ess rolltest shows an example).", "gearValue")
  choice(g, N"Gear Value shows", N"Which change in % the tooltip line shows.", N"Whole gear: how much the item changes all the gear you wear. Item against item: against the item it replaces (bigger numbers). Both: \"65% (overall 6%)\". The arrows stay the same.", "gvMode", Q.GV_MODE_OPTIONS, nil, 24)
  -- more specs / own weight profiles as extra lines (6.5.0-beta19, user 29.11.: "show other specs als dropdown ... standard ist immer der
  -- aktive ... nicht veraenderbar ... dann alle zur auswahl die angelegt sind"), per character (the specs are the class's)
  -- "Show other specs" and "Gear sets" exclude each other (6.11.0-beta10, user 06.12.2026: "man sollte dann die jeweils andere funktion
  -- ausgrauen wenn man sich fuer eine entscheidet"): with a spec on a gear set the sets' lines are drawn and "Show other specs" is
  -- greyed; with other specs picked (and no set) "Gear sets" is greyed - empty the one in use to get the other back
  local specRows = {}
  function specRows.sync()
    local GV = FLT.GearValue
    local nSets = GV and GV.SetPairs and #GV.SetPairs() or 0
    local function look(t, on)
      if not t then return end
      t.b:SetEnabled(on); if t.b.SetLook then t.b:SetLook(on) else t.b:SetAlpha(on and 1 or 0.45) end
      t.r.label:SetAlpha(on and 1 or 0.45); t.r.desc:SetAlpha(on and 1 or 0.45)
    end
    look(specRows.other, nSets == 0) -- (the Gear sets row only opens the page: it is never greyed)
  end
  do
    local r = row(g, N"Show other specs", N"More specs or own weight profiles as extra lines in the tooltip.", N"The line of your active spec (the one the Gear Planner uses) is always there. Pick more specs or own weight profiles (character menu at the top > Edit custom weights) here: each gets its own line below it. For this character.", 24)
    local b = dropButton(r, 140)
    local function chosen()
      if type(OneForAllCharDB) ~= "table" then return {} end
      if type(OneForAllCharDB.gvOther) ~= "table" then OneForAllCharDB.gvOther = {} end
      return OneForAllCharDB.gvOther
    end
    local function show()
      local GV, n = FLT.GearValue, 0
      if GV and GV.OtherSpecs then
        local active, t = GV.ActiveKey(), chosen()
        for _, o in ipairs(GV.OtherSpecs()) do if t[o.key] and o.key ~= active then n = n + 1 end end
      end
      b:SetLabel(n == 0 and L["None"] or string.format(L["%d more"], n))
      specRows.sync()
      return n
    end
    specRows.other = { r = r, b = b }
    local function open(self)
      local GV = FLT.GearValue; if not (GV and GV.OtherSpecs) then return end
      local active, t = GV.ActiveKey(), chosen()
      local opts = { { key = "#", label = L["Your active spec is always shown."], header = true } }
      for _, o in ipairs(GV.OtherSpecs()) do
        if o.key ~= active then opts[#opts + 1] = { key = o.key, label = o.pawn and ("Pawn: " .. o.label) or o.label, checked = t[o.key] and true or false } end
      end
      UI.OpenDropDown(self, opts, nil, function(k)
        if k == "#" then return end
        t[k] = not t[k] or nil; show(); open(self) -- several at once: the list opens again
      end, 220)
    end
    b:SetScript("OnClick", open)
    refreshers[#refreshers + 1] = show
  end
  check(g, N"Arrow color by armor type", N"Yellow arrow for upgrades in a lighter armor type.", N"The green arrow stays for upgrades in the best armor type of your class. Upgrades in a lighter type get a yellow arrow: warriors and paladins wear plate from level 40 (mail before), hunters and shamans mail from 40 (leather before), rogues and druids leather. Cloaks, jewelry, shields and weapons are not affected. Needs \"Gear Value\".", "arrowTiers", 24)
  g = gItems
  check(g, N"Short green stats", N"Long \"Equip:\" lines as short stats, e.g. \"+1% Hit\".", N"\"Equip: Improves your chance to hit by 1%.\" becomes \"+1% Hit\", spell damage and healing get a line each, and \"Enchanted:\" lines put the number first. Lines it does not know stay as they are. Hover the item again after switching.", "shortStats")
  check(g, N"Hide \"appearance not collected\"", N"No more blue \"You haven't collected this appearance\" line on items.", N"Also hides \"You've collected this appearance, but not from this item\". Hover the item again after switching.", "hideAppearance")
  -- off until the user decides (CLAUDE.md "Fixed rules"), 6.2.6-beta33
  check(g, N"Disenchant value", N"What an item is worth disenchanted, at auction house prices.", N"Needs auction house prices (the Auction module, Auctionator or TSM); without them the line stays away. Green, blue and purple weapons and armor: the dust, essences and shards it usually gives, from the known disenchant chances by quality and item level - an estimate.", "deValue")
  -- 6.9.0-beta9 (Discord theb00gieman, 10 votes)
  check(g, N"Disenchant materials", N"Which dust, essences and shards an item can give when disenchanted.", N"Lists the materials with their chance and amount in the tooltip of green, blue and purple weapons and armor. An estimate from the classic disenchant rules; needs no auction addon.", "deMats")
  -- 6.9.0-beta9 (Discord leahuk, 7 votes)
  check(g, N"Skill needed on herbs and ore", N"The Herbalism / Mining skill a herb or ore vein needs, in its tooltip.", N"When you point at a herb or an ore vein in the world, its tooltip shows the skill it needs and your own skill - red while yours is too low. Not on the minimap: the game does not let addons read that tooltip.", "nodeSkillTip")
  check(g, N"Recipes: who knows it", N"Whether you, an alt or a guild member knows a recipe.", nil, "recipeTip")
  check(g, N"Disable automatic compare tooltip", N"Hold Shift to see your equipped item next to the tooltip.", N"Item tooltips no longer show your equipped item next to them automatically.", nil, nil,
    function() return Q.GetCompareShift() end, function(v) Q.SetCompareShift(v) end)
  g = group(c, N"Units")
  check(g, N"Target of players", N"Shows who a player or NPC under your mouse is targeting.", N"\"You\" when it is you.", "unitTarget")
  check(g, N"Quests on NPCs", N"Quests you can take (!) or turn in (?) at the NPC under your mouse.", N"The same quests as the quest icons on the world map: for your level, side, race and class, pre-quests done. Off while Questie is loaded (it shows its own).", "npcQuestTip")

  -- SOCIAL
  c = category("social", N"Social", "Interface\\Icons\\INV_Letter_15", N"Thanks for buffs and recipe sharing.")
  -- moved here from Miscellaneous (6.2.17-beta30, user 25.11.: "das hier bitte nach social verschieben")
  g = group(c, N"Thanks")
  check(g, N"Thank players who buff you", N"Sends a /thank to players outside your group who buff you.", N"For buffs that last longer than 2 minutes. It comes 1 second later, not in combat, at most once every 5 minutes per player. Your target is not changed. /ess thanks shows the last buffs.", "thanksBuff")
  do -- the emote it sends (6.2.17-beta28, user 25.11.): /thank when empty, another emote or an own text
    local r = row(g, N"Thank emote", N"Empty = /thank. Or another emote: /hello, /bow, /cheer ...", N"The emote is done at the player. Your own text (/emote ...) can not be sent: the game lets addons write in the chat only on a key press or click, so /thank is used instead.", 24)
    local eb = FLT.SkinBlizz(CreateFrame("EditBox", nil, r, "InputBoxTemplate"))
    eb:SetSize(200, 20); eb:SetAutoFocus(false); eb:SetMaxLetters(120); place(r, eb)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(Q.Get("thanksText") or ""); self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", function(self)
      local t = self:GetText() or ""
      local kind = Q.ThankAction and Q.ThankAction(t)
      if Q.ThankAction and not kind then
        if FLT.Msg then FLT.Msg(string.format(L["Unknown emote: %s - /thank is used instead."], t)) end
      elseif kind == "text" and FLT.Msg then
        FLT.Msg(L["Own text can not be sent by an addon without a key press - /thank is used instead."])
      end
      Q.Set("thanksText", t)
    end)
    r:SetScript("OnClick", function() eb:SetFocus() end)
    refreshers[#refreshers + 1] = function() if not eb:HasFocus() then eb:SetText(Q.Get("thanksText") or "") end end
  end

  -- WORLD MAP
  c = category("map", N"World Map", "Interface\\Icons\\INV_Misc_Map_01", N"Icons on the world map.")
  g = group(c, N"Map Landmarks")
  check(g, N"Map Landmarks", N"Dungeon entrances, flight masters, ships, the tram and Library Books on the map.", N"Your faction and neutral ones. Click an entrance to open that dungeon in Essentials Forever. Zeppelins, ships, the tram and flight masters show where they go.", "mapLandmarks")
  check2(g, { N"Dungeon & raid entrances", N"Click to open the dungeon in Essentials Forever.", nil, "lmDungeons" },
    { N"Flight masters", N"Shows where they fly to.", nil, "lmFlight" }, 24)
  check(g, N"Flight masters on the continent map", N"Also shows the flight masters when the map is zoomed out to a continent.", N"Smaller icons, with the zone in the tooltip. Flight masters you have not learned yet are red there too.", "lmFlightCont", 24)
  check(g, N"Flight master reminder", N"A chat line when you enter a zone whose flight master you have not learned yet.", N"Once per zone and session. Flight masters you lack are also red on the map and say so in their tooltip. Essentials Forever learns what you know whenever you open a flight map - until then nothing is marked for that continent.", "flightRemind", 24)
  check2(g, { N"Zeppelins, ships & tram", N"Shows where they go.", nil, "lmTransport" },
    { N"Zone transitions", N"A signpost where a road leads into the next zone.", N"The tooltip names the other zone; a click shows it on the map. Places from the addon Carbonite (GPL).", "lmTransitions" }, 24)
  local BOOKS = { N"Library Books", N"A book icon where each Library Book you still need lies.", N"Books in your bags or bank, turned in or marked by you are not shown. Click a book to see it in the Library Books tab.", "mapBooks" }
  local SKY = { N"Skyborne: Ley Lines & Convergences", N"For Skyborne: where to charge your racial for an hour.", N"High Order (Alliance) see the Ley Lines for Read Leyline (Attuned: 100% regeneration for 1 hour), Windshapers (Horde) the Elemental Convergences for Skysight (Charged: 30% movement speed for 1 hour). On by default for Skyborne; other races see the spots of their faction when they switch it on. Locations from the addon \"Skyborne Leyline & Convergence Marker\" by tr0tsky.", "lmSkyborne" }
  if FLT.Ess.HasPage("books") then check2(g, BOOKS, SKY, 24) else check(g, SKY[1], SKY[2], SKY[3], SKY[4], 24) end -- (its module may be off)
  g = group(c, N"Rare creatures")
  check(g, N"Rare creatures", N"A skull with the name where a rare can appear.", N"Silver: rare, gold: rare elite. Hover one to see its level and light up all its places on this map. Places from QuestieDB (GPL); a rare is not always there.", "mapRares")
  g = group(c, N"Quests")
  check(g, N"Quest icons", N"A yellow ! at quest givers with quests for your level, a ? where you turn in finished quests.", N"Only quests you can take now: your level (no grey ones, none too high), your side and class, pre-quests done. Hover an icon for the quests and their levels. Hidden while Questie is loaded, it shows its own. Quest data from QuestieDB (GPL); the new Forever zones are not in it yet.", "mapQuests")
  -- 6.1.9 (user 07.11.: our ? lay over the game's own one): the ! and the ? each on their own
  check2(g, { N"Quest givers (!)", N"A yellow ! where you can take a quest.", nil, "mapQuestGivers" },
    { N"Turn-ins (?)", N"A yellow ? where you turn in a finished quest.", N"Switch it off when the game's own ? already shows on the map.", "mapQuestTurnins" }, 24)
  check(g, N"Also on the continent map", N"The quest icons also when you zoom out of a zone.", N"All zones of the continent at once, a little smaller, without the routes of walking quest givers. Needs \"Quest icons\".", "mapQuestsContinent", 24)
  check(g, N"Quests you cannot take yet (red !)", N"Also a red ! for quests you are too low for or that need another quest first.", N"Up to 5 levels above you. Hover an icon to see what is missing. When a quest giver does not offer a quest we expected, it counts as not yet too, until your next level or for a week. Needs \"Quest icons\".", "mapQuestsLocked", 24)
  check(g, N"Low level quests (grey)", N"Also a grey ! for quests that are grey for you.", N"They give little or no experience. Needs \"Quest icons\".", "mapQuestsGrey", 24)
  check(g, N"Hide walking routes", N"No yellow lines where quest givers walk around.", N"The icon of a walking quest giver stays; it shows where the giver is in the quest data. Needs \"Quest icons\".", "mapQuestNoRoutes", 24)
  g = group(c, N"Guild") -- (was a category of its own with this one option; 2026-12-23, user)
  check(g, N"Guild members on the map", N"Guild members with Essentials Forever as dots in their class colour - and you on their map.", N"Only guild members who also use Essentials Forever and have this switched on. Switched off, your position is not sent any more and you see nobody else either. Inside a dungeon or raid only which one is sent: a green guild flag on its entrance, the names in its tooltip. Members in your group are left out, the game shows them already. Also on the continent map, a little smaller. Guild members who share their position with the addon OpenMap are shown too.", "guildMap")
  g = group(c, N"Map button")
  check(g, N"Buttons under the map", N"Herbs, ore, fishing, rares, quests and landmarks on and off, right under the world map.", N"Click a button to show or hide its icons, right click to see only that kind. The arrow next to herbs, ore and fishing picks single nodes. On the full screen map the buttons lie on its lower edge.", "mapBar")
  check(g, N"Essentials Forever button on the map", N"A logo at the top left of the world map with all these switches.", N"Click it for a quick list: Map Landmarks and its parts, Remove Fog and the dungeon map. It sits below other addons' buttons there (RareScanner ...).", "mapButton")
  g = group(c, N"Exploration")
  do -- with a slider for how visible the unexplored parts are (user 01.11.)
    local r = check(g, N"Remove Fog", N"Shows the parts of a zone you have not explored yet.", N"The world map normally hides the areas you have not visited. With this the whole zone map is shown. The slider sets how visible the unexplored parts are (0 % hidden, 100 % fully shown).", "mapFog")
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val)
    local sl = UI.Slider(r, 130, 0, 100, 5, function(v)
      val:SetText(v .. " %")
      if Q.Get("mapFogAlpha") ~= v then Q.Set("mapFogAlpha", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Unexplored areas", N"How visible the parts you have not explored yet are: 0 % hidden, 100 % fully shown. Mouse wheel or drag.")
    local function show()
      local v = Q.Get("mapFogAlpha") or 100; sl:SetValue(v); val:SetText(v .. " %")
      local on = Q.Get("mapFog") and true or false; sl:SetAlpha(on and 1 or 0.4); sl:EnableMouse(on); sl:EnableMouseWheel(on)
    end
    refreshers[#refreshers + 1] = show
    r.cb:HookScript("OnClick", show) -- greyed out while Remove Fog is off
  end
  check(g, N"Zone level range", N"The zone's level range at the top right of the world map and when you hover a zone.", N"At the top right of a zone map, and behind the zone name when you hover a zone on the continent map. Gold: your level, red: still too low, grey: you are above it.", "mapZoneLevel")
  g = group(c, N"Dungeons")
  -- moved from Settings (5.6.8, user 22.10.); on by default: only an explicit "off" turns it off
  check(g, N"Dungeon map on M", N"Inside a dungeon, M opens Essentials Forever's dungeon map.", N"Inside a dungeon that has a map, the world map key (M) opens Essentials Forever's dungeon map instead of the world map. Press it again to close. Takes effect outside combat.", nil, nil,
    function() return type(OneForAllDB) == "table" and OneForAllDB.dungeonMapKey ~= false end,
    function(v) if type(OneForAllDB) == "table" then OneForAllDB.dungeonMapKey = v and true or false end; if FLT.ApplyDungeonMapKey then FLT.ApplyDungeonMapKey() end end)
  -- 6.4.0-beta10 (user 28.11.: "smaller Dungeon Map"): only the map in its own small window on M
  check(g, N"Smaller dungeon map", N"M in a dungeon opens only the map, in its own small window.", N"Instead of Essentials Forever's window, M opens just the dungeon map in a small window: drag it by its title, size it at the bottom right corner (both are kept). It stays open while you play until you close it or leave the dungeon. Clicking a boss opens its loot in Essentials Forever.", "miniDungeonMap")
  -- (its opacity slider of 6.4.0-beta11 was removed again in beta12, user 28.11.)
  -- Your position on the dungeon map (6.4.0 - 6.9.0 from distances; Blizzard's game update of 05.12.2026 ended that, taken out in
  -- 6.10.0-beta17). Back in 6.17.0-beta2 from BEARINGS (DungeonLocator.lua; user 14.12.2026: "so und nun bauen wir wieder die dungeon
  -- positionen"), on by default (user 14.12.2026: "An")
  check(g, N"Your position on the dungeon map", N"An arrow shows where you are on Essentials Forever's dungeon map.",
    N"Inside a dungeon an arrow on its map shows where you are and where you look, and the floor you are on stays bright. Stand still for a moment: the position is found from where the game's navigation marker of several flight masters appears on your screen - turning the camera or walking starts the search again. While the map is open, the game's navigation arrow cannot show your quest or waypoint - it comes back when you close the map. Also on the map itself: \"Show own position\".",
    "dungeonPos")
  -- 6.6.0-beta5 (user 30.11.: Forever Dungeon Routes' paths, "standardmaessig an")
  check(g, N"Path on the dungeon map (beta)", N"The usual way through the dungeon on Essentials Forever's dungeon map.", N"A gold line shows the main way from the entrance past the bosses, thinner lines the side ways. Known for most dungeons, approximate for the new WoW Forever dungeons. Also on the map itself (cog): \"Show path (beta)\". Paths: Forever Dungeon Routes by Checkov23.", "dungeonPath")

  -- POPUPS & ALERTS (moved from Settings, 5.6.8, user 22.10.)
  c = category("alerts", N"Popups & Alerts", "Interface\\Icons\\INV_Misc_Bell_01", N"Popups that come up on their own while you play.")
  g = group(tool("buffs"), N"Buff reminder")
  check(g, N"Buff reminder", N"A small popup when one of your buffs runs out.", N"Add your own buffs below (e.g. Demon Skin) with the time in seconds. When the buff has less time left, or has run out, a small popup says so; click its icon to cast the buff again (not in combat - there it only shows). It goes away by itself once you renew the buff. Drag the popup to move it.", "buffReminder")
  check2(g, { N"Sleep in cities", N"No buff reminder in the capitals.", N"Stormwind, Ironforge, Darnassus, Orgrimmar, Thunder Bluff and Undercity. Buffs that ran out there are shown once you leave.", "buffSleepCities" },
    { N"Show icon only", N"Only the icon with the time left on it.", N"The time bar under it is as wide as the icon. Several icons sit next to each other.", "buffIconOnly" }, 24)
  check2(g, { N"Flash cards", N"The cards glow so you notice them.", N"Only while a card is shown.", "buffFlash" },
    { N"Snooze button (Zz)", N"On each card: quiet until you cast it again.", N"Right-click on a card snoozes it too.", "buffSnoozeBtn" }, 24)
  do -- size slider and Test (user 01.11.): Test shows the reminder for 10 seconds to set its size and drag it
    local r = row(g, N"Size", N"How large the reminder is. Test shows it for 10 seconds.", nil, 24)
    button(r, N"Test", 50, N"Shows the reminder for 10 seconds, so you can see its size and drag it where you want it.", function() Q.BuffTest() end)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    val:SetWidth(40); val:SetJustifyH("RIGHT"); place(r, val, 10)
    local sl = UI.Slider(r, 130, 50, 150, 5, function(v)
      val:SetText(v .. " %")
      if Q.Get("buffScale") ~= v then Q.Set("buffScale", v) end
    end)
    place(r, sl, 10)
    hint(sl, N"Size", N"50 - 150 %. Mouse wheel or drag.")
    refreshers[#refreshers + 1] = function() local v = Q.Get("buffScale") or 100; sl:SetValue(v); val:SetText(v .. " %") end
  end
  do
    local r = row(g, N"Add a buff", N"Spell name and seconds left when you want the reminder.", N"Any buff name works, also without a suggestion - the list only helps. The name as in your spellbook, e.g. \"Demon Skin\". Flasks and elixirs: the name of their buff (e.g. \"Supreme Power\"). Weapon oils, sharpening stones and poisons: type their name (\"sh\" shows the sharpening stones) and pick \"(main hand)\", or add \"(off hand)\" for the other weapon; a click on the reminder uses it on that weapon when it is in your bags. Seconds: 5 - 3600.", 24)
    local list -- the list button, below
    local nameBox, secBox
    local function add()
      local n = Q.AddBuffReminder(nameBox:GetText(), secBox:GetText())
      if n then nameBox:SetText(""); nameBox:ClearFocus(); secBox:ClearFocus(); if list then list.show() end end
    end
    button(r, N"Add", 50, nil, add)
    secBox = FLT.SkinBlizz(CreateFrame("EditBox", nil, r, "InputBoxTemplate"))
    -- "sec" behind the box (user 03.11.: not clear that 30 are seconds)
    local secLabel = FLT.NewFS(r, nil, "OVERLAY", "GameFontDisableSmall"); secLabel:SetText(L["sec"])
    secLabel:SetPoint("RIGHT", r, "RIGHT", -10 - r.rightW, 0); r.rightW = r.rightW + (secLabel:GetStringWidth() or 18) + 6
    secBox:SetSize(40, 20); secBox:SetAutoFocus(false); secBox:SetMaxLetters(4); secBox:SetNumeric(true); secBox:SetText("30"); place(r, secBox, 10)
    nameBox = FLT.SkinBlizz(CreateFrame("EditBox", nil, r, "InputBoxTemplate"))
    nameBox:SetSize(150, 20); nameBox:SetAutoFocus(false); nameBox:SetMaxLetters(40); place(r, nameBox, 12)
    for _, eb in ipairs({ nameBox, secBox }) do
      eb:SetScript("OnEnterPressed", add)
      eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    end
    -- suggestions while typing (and the class's usual buffs on an empty box): click one to take it
    local function suggest(self)
      UI.CloseDropDown()
      if not self:HasFocus() then return end
      local opts = {}
      for _, e in ipairs(Q.BuffSuggestions(self:GetText())) do
        opts[#opts + 1] = { key = e.label or e.name, label = "|T" .. Q.BuffIcon(e.name) .. ":14:14|t " .. (e.label or e.name) .. (e.active and "  |cff9d9d9d(" .. L["active now"] .. ")|r" or (e.preset and "  |cff9d9d9d(" .. L["class buff"] .. ")|r" or (e.notInBags and "  |cff9d9d9d(" .. L["none in bags"] .. ")|r" or ""))) }
      end
      -- no suggestion: say that any name works (user 03.11.: players thought they could only pick from the list)
      if #opts == 0 and self:GetText() ~= "" then
        opts[1] = { key = "__any", label = "|cff9d9d9d" .. L["No suggestion - any buff name works: press Enter or Add"] .. "|r" }
      end
      if #opts > 0 then openDropDown(self, opts, nil, function(k)
        if k == "__any" then self:SetFocus(); return end
        nameBox:SetText(k); secBox:SetFocus(); secBox:HighlightText()
      end, 340) end -- 260 was too narrow for "... (main hand)" (user 01.11.)
    end
    -- grey example while empty: any name can be typed, the list only helps (hooked after SetScript - beta13 set it
    -- before, the SetScript calls replaced the hooks and the example stayed under the typed text)
    local hint = FLT.NewFS(nameBox, nil, "ARTWORK", "GameFontDisableSmall"); hint:SetPoint("LEFT", 6, 0); hint:SetPoint("RIGHT", -4, 0)
    hint:SetJustifyH("LEFT"); hint:SetText(L["any buff, e.g. Demon Skin"]); if hint.SetWordWrap then hint:SetWordWrap(false) end
    local function paintHint() hint:SetShown(nameBox:GetText() == "" and not nameBox:HasFocus()) end
    nameBox:SetScript("OnTextChanged", function(self, user) paintHint(); if user then suggest(self) end end)
    nameBox:SetScript("OnEditFocusGained", function(self) paintHint(); if self:GetText() == "" then suggest(self) end end)
    nameBox:SetScript("OnEditFocusLost", paintHint)
    paintHint()
    r:SetScript("OnClick", function() nameBox:SetFocus() end)
    -- the watched buffs: a small window with one row per buff - where it reminds you (6.10.0-beta15, user 06.12.2026: "pro buff vier
    -- schalter": world / dungeon / raid / PvP) and an X to remove it. Before: a list where a click removed the buff.
    local lr = row(g, N"Watched buffs", N"Open the list: remove a buff or choose where it reminds you.", nil, 24)
    local b = button(lr, N"None yet", 200, nil, function() end)
    local win
    local PLACES = { { 1, N"World" }, { 2, N"Dungeon" }, { 4, N"Raid" }, { 8, N"PvP" } }
    local MAXROWS = 18
    local function show()
      local n = #Q.GetBuffReminders()
      b:SetLabel(n == 0 and L["None yet"] or (n == 1 and L["1 buff"] or string.format(L["%d buffs"], n)))
      if win and win:IsShown() then win.fill() end
    end
    local function buildWin()
      win = CreateFrame("Frame", "OneForAllBuffList", UIParent); win:SetSize(740, 120); win:SetPoint("CENTER", 0, 60)
      win:SetFrameStrata("DIALOG"); win:SetToplevel(true)
      UI.Draggable(win)
      UI.PopupPanel(win)
      local x = UI.CloseButton(win, function() win:Hide() end); x:SetPoint("TOPRIGHT", -8, -8)
      local head = FLT.NewFS(win, nil, "OVERLAY", "GameFontNormalLarge"); head:SetPoint("TOPLEFT", 18, -14); head:SetText(L["Watched buffs"])
      head:SetTextColor(FLT.TextC(1, 0.82, 0.2))
      local note = FLT.NewFS(win, nil, "OVERLAY", "GameFontDisableSmall"); note:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
      note:SetWidth(540); note:SetJustifyH("LEFT")
      note:SetText(L["Where each buff reminds you: in the open world, in dungeons, in raids, in battlegrounds. One place always stays on."])
      win.empty = FLT.NewFS(win, nil, "OVERLAY", "GameFontDisable"); win.empty:SetPoint("TOPLEFT", 18, -72); win.empty:SetText(L["No buffs yet"])
      win.all = UI.GoldButton(win, L["Remove all"], 110, 22, nil, 11); win.all:SetPoint("BOTTOMRIGHT", -16, 14)
      win.all:SetScript("OnClick", function() Q.ClearBuffReminders(); show() end)
      win.rows = {}
      local function newRow(i)
        local r = CreateFrame("Frame", nil, win); r:SetSize(704, 24); r:SetPoint("TOPLEFT", 18, -66 - (i - 1) * 26)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 0, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.name:SetPoint("LEFT", 26, 0); r.name:SetWidth(190); r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.sec = FLT.NewFS(r, nil, "OVERLAY", "GameFontDisableSmall"); r.sec:SetPoint("LEFT", 208, 0); r.sec:SetWidth(44); r.sec:SetJustifyH("RIGHT")
        r.del = UI.GoldButton(r, "X", 20, 20, nil, 10); r.del:SetPoint("RIGHT", 0, 0)
        r.del:SetScript("OnClick", function() if r.key then Q.RemoveBuffReminder(r.key); show() end end)
        r.chips = {}
        local prev
        for k = #PLACES, 1, -1 do -- right to left, in front of the X
          local bit = PLACES[k][1]
          local c = UI.GoldButton(r, L[PLACES[k][2]], 60, 20, nil, 10)
          if prev then c:SetPoint("RIGHT", prev, "LEFT", -6, 0) else c:SetPoint("RIGHT", r.del, "LEFT", -12, 0) end
          c:SetScript("OnClick", function()
            if r.key then Q.SetBuffWhere(r.key, bit, math.floor(Q.BuffWhere(r.key) / bit) % 2 == 0); win.fill() end
          end)
          r.chips[bit] = c; prev = c
        end
        -- "Spec" (6.13.0-beta2 / beta3, user 08.12.2026: "ein dropdown mit multi auswahl"): All specs, or one or more specs of your
        -- class - the buff then only reminds while one of them is the spec chosen in the Gear Planner. The list stays open while
        -- you tick (it is opened again after each pick).
        r.spec = UI.GoldButton(r, L["All specs"], 130, 20, nil, 10); r.spec:SetPoint("RIGHT", prev, "LEFT", -12, 0)
        local function openSpecs()
          if not r.key then return end
          local GV = FLT.GearValue
          local specs = GV and GV.Specs and GV.Specs() or {}
          local mask = Q.BuffSpecs(r.key)
          local opts = { { key = 0, label = L["All specs"], checked = mask == nil } }
          for k, sp in ipairs(specs) do opts[#opts + 1] = { key = k, label = L[sp.name], checked = mask ~= nil and math.floor(mask / 2 ^ (k - 1)) % 2 == 1 } end
          openDropDown(r.spec, opts, nil, function(k)
            local m = Q.BuffSpecs(r.key) or 0
            if k == 0 then m = nil
            else
              local bit = 2 ^ (k - 1)
              m = math.floor(m / bit) % 2 == 1 and m - bit or m + bit
            end
            Q.SetBuffSpecs(r.key, m, #specs); win.fill()
            if k ~= 0 then openSpecs() end
          end, 150)
        end
        r.spec:SetScript("OnClick", openSpecs)
        r.spec:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Spec"], 1, 0.82, 0.2)
          GameTooltip:AddLine(L["All specs: the buff always reminds you. One or more specs: only while one of them is the spec chosen in the character menu at the top (or, with \"Active spec\" there, the one your talents make)."], 0.9, 0.9, 0.9, true)
          GameTooltip:Show()
        end)
        r.spec:SetScript("OnLeave", function() GameTooltip:Hide() end)
        win.rows[i] = r
        return r
      end
      function win.fill()
        local listed = Q.GetBuffReminders()
        local n = math.min(#listed, MAXROWS)
        for i = 1, n do
          local e, r = listed[i], win.rows[i] or newRow(i)
          r.key = e.name
          FLT.SetTex(r.icon, Q.BuffIcon(e.name)); r.name:SetText(e.label or e.name); r.sec:SetText(e.sec .. " s")
          local m = Q.BuffWhere(e.name)
          for bit, c in pairs(r.chips) do
            local on = math.floor(m / bit) % 2 == 1
            c:SetActive(on); c:SetAlpha(on and 1 or 0.45)
          end
          local GV = FLT.GearValue
          local specs = GV and GV.Specs and GV.Specs() or {}
          local mask, names = Q.BuffSpecs(e.name), {}
          for k, sp in ipairs(specs) do if mask and math.floor(mask / 2 ^ (k - 1)) % 2 == 1 then names[#names + 1] = L[sp.name] end end
          -- (one name, or how many: two names do not fit the button)
          r.spec:SetLabel(#names == 0 and L["All specs"] or (#names == 1 and names[1] or string.format(L["%d specs"], #names)))
          r.spec:SetActive(#names > 0); r.spec:SetShown(#specs > 0)
          r:Show()
        end
        for i = n + 1, #win.rows do win.rows[i]:Hide(); win.rows[i].key = nil end
        win.empty:SetShown(n == 0); win.all:SetShown(n > 0)
        win:SetHeight(66 + math.max(1, n) * 26 + 44)
      end
      if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllBuffList") end
    end
    b:SetScript("OnClick", function()
      if win and win:IsShown() then win:Hide(); return end
      if not win then buildWin() end
      win.fill(); win:Show()
      -- above OneForAll's window (same layer, and the click on the button had just raised that one: the list opened behind it and
      -- it took several clicks to see it - 6.12.0, user 08.12.2026)
      if win.Raise then win:Raise() end
    end)
    b.show = show; list = b
    refreshers[#refreshers + 1] = show
  end
  g = group(c, N"Popups")
  check(g, N"Durability warning", N"Warns when your gear drops to 20% durability.", nil, "durability")
  -- 6.9.0-beta7 (Discord _emmie / tarballqc, 16 votes)
  do
    local r = check(g, N"Profession cooldown alert", N"Tells you when a profession cooldown of one of your characters is ready.", N"A chat line and a message in the middle of the screen, once per cooldown: when it gets ready while you play, and after login for the ones that got ready while you were away (transmutes, Mooncloth, Salt Shaker ...). The cooldowns are noted when a character crafts one or logs in.", "profCdAlert")
    -- which cooldowns count (user 04.12.2026: the one-hour transmutes alerted all the time); also a click on the info bar element
    button(r, N"Choose...", 90, N"Which cooldowns are tracked: untick the ones you do not care about (the one-hour transmutes, for example). They are left out of the alert, the info bar and Characters, for all characters.", function(self) if FLT.CraftCdMenu then FLT.CraftCdMenu(self) end end)
  end
  -- 6.9.0-beta7 (Discord deaders, 5 votes)
  check(g, N"Time left while crafting", N"Shows how many crafts are left and how long they take, above the cast bar.", N"When you craft several items in a row (Create All, a number in the box): \"12 left - 0:36\" above your cast bar, worked out again with every craft. An open Skill-Up guide shows it at its current step too.", "craftTimeLeft")
  if FLT.Ess.HasPage("books") then -- (its module may be off)
  check(g, N"Nearby Library Book alerts", N"A chat line when you are close to a missing library book.", nil, nil, nil,
    function() return FLT.IsNearbyAlertsEnabled and FLT:IsNearbyAlertsEnabled() and true or false end,
    function(v) if FLT.SetNearbyAlertsEnabled then FLT:SetNearbyAlertsEnabled(v) end end)
  -- 6.2.7 (user 13.11.: "damit man es ausschalten kann waehrend man fliegt")
  check(g, N"Not while flying", N"No book alert while you are on a flight path or flying mount.", nil, "bookAlertNoFlying", 24)
  end
  check(g, N"Boat and zeppelin timer", N"A small window with the times while you stand at a ship dock or zeppelin tower.", N"Shows when the boat, zeppelin or airship of that dock arrives and leaves, counting down. It appears by itself near the dock and goes when you walk away; drag it where you like. The times are estimates from the server clock.", "dockTimer")
  check(g, N"Pet ability alerts (Hunter)", N"Popup when a beast nearby teaches a higher ability rank your pets can learn.", nil, nil, nil,
    function() return FLT.IsPetTeachAlertsEnabled and FLT:IsPetTeachAlertsEnabled() and true or false end,
    function(v) if FLT.SetPetTeachAlertsEnabled then FLT:SetPetTeachAlertsEnabled(v) end end)
  -- 6.2.11 (user 17.11.: "schalter fuer popup bei niedrigeren raengen, standard aus")
  check(g, N"Also lower ranks", N"Also a popup for a lower rank you have not learned yet (for lower level pets).", nil, "petAlertLower", 24)
  check(g, N"Quest share popup in dungeons", N"Opens when a group member can still accept one of your dungeon quests.", nil, nil, nil,
    function() return not (type(OneForAllDB) == "table" and type(OneForAllDB.questShare) == "table" and OneForAllDB.questShare.popup == false) end,
    function(v) if type(OneForAllDB) == "table" then OneForAllDB.questShare = OneForAllDB.questShare or {}; OneForAllDB.questShare.popup = v and true or false end end)
  ---------------------------------------------------------------------------------------------------
  -- MISCELLANEOUS (6.2.13-beta11, user 20.11.: the NPC shortcuts, the chat options (the Chat entry is gone), camera zoom,
  -- error messages, flight times and thanking for buffs in one place)
  c = category("misc", N"Miscellaneous", "Interface\\Icons\\INV_Misc_Rune_01", N"NPC shortcuts, the chat and other small helpers.")
  g = group(c, N"NPCs")
  do -- skip the talk at service NPCs (6.2.13, user 20.11.: a drop-down with each service, all off at first start)
    local r = row(g, N"Skip the talk at service NPCs", N"Opens the vendor, bank, trainer ... window at once.",
      N"Only when the NPC has no quests for you and offers just this one service. Hold Shift to talk normally. Tick the services in the list.")
    r.find = r.find .. " gossip" -- found by "gossip" too (6.2.13-beta13, user 20.11.)
    local b, arrow = dropButton(r, 150)
    local NAMES = { gossipVendor = N"Vendors", gossipBank = N"Bank", gossipTrainer = N"Trainers",
      gossipAuction = N"Auction House", gossipStable = N"Stable Master", gossipGuildBank = N"Guild Bank", gossipTabard = N"Guild Tabard",
      gossipBattle = N"Battlemaster" }
    -- the flight master ("Open flight map at once", flightMapNow - its own key, QoL.lua taxiOption) first in the list
    -- (6.2.13-beta11, user 20.11.: "den flightmaster sollte man eigentlich in dieses drop down menue packen")
    NAMES.flightMapNow = N"Flight master"
    local KEYS = { "flightMapNow" }
    for _, sv in ipairs(Q.GOSSIP_SERVICES) do KEYS[#KEYS + 1] = sv[1] end
    local function show()
      local on, last, n = 0, nil, #KEYS
      for _, k in ipairs(KEYS) do if Q.Get(k) then on = on + 1; last = k end end
      b:SetLabel(on == 0 and L["None"] or on == 1 and L[NAMES[last]] or string.format(L["%d of %d"], on, n))
    end
    local function open(self)
      -- "All" on top (6.2.13-beta10, user 20.11.): ticks every service at once; when all are ticked it clears them
      local all = true
      for _, k in ipairs(KEYS) do if not Q.Get(k) then all = false end end
      local opts = { { key = "*", label = L["All"], checked = all } }
      for _, k in ipairs(KEYS) do opts[#opts + 1] = { key = k, label = L[NAMES[k]], checked = Q.Get(k) and true or false } end
      openDropDown(self, opts, nil, function(k)
        if k == "*" then for _, key in ipairs(KEYS) do Q.Set(key, not all) end else Q.Set(k, not Q.Get(k)) end
        show(); open(self)
      end, 190) -- stays open for the next tick
    end
    b:SetScript("OnClick", open)
    hint(b, N"Skip the talk at service NPCs", N"Tick the services in the list.")
    newTag(r, r.label, "gossipSkip")
    refreshers[#refreshers + 1] = show
  end
  g = group(c, N"General")
  check(g, N"Farther camera zoom", N"Lets you zoom the camera out further.", nil, "cameraZoom")
  check(g, N"Hide error messages", N"Hides the red messages in the middle of the screen.", N"Messages like \"Out of range\" or \"Not enough rage\" are no longer shown. Still shown: inventory or bags full, quest log full, not enough money, carrying too many of an item.", "hideErrors")
  check(g, N"Flight times", N"A bar with the time left while you fly.", N"The time also shows in the tooltip of the destinations on the flight map. Essentials Forever measures your flights; routes you never flew are estimated (\"about\").", "flightTimes")
  g = group(c, N"Chat windows")
  do -- chat font size: -, value, +
    local r = row(g, N"Chat font size", N"The same font size for every chat window.", N"Go below 10 to switch it off (then the game's own setting is kept).")
    local function step(d)
      local v = tonumber(Q.Get("chatFont"))
      if not v then v = 14 else v = v + d end
      if v < 10 then v = nil elseif v > 24 then v = 24 end
      Q.Set("chatFont", v); r.show()
    end
    button(r, "+", 26, nil, function() step(1) end)
    local val = FLT.NewFS(r, nil, "OVERLAY", "GameFontNormal"); val:SetWidth(46); val:SetJustifyH("CENTER"); val:SetHeight(20); place(r, val, 4)
    button(r, "-", 26, nil, function() step(-1) end)
    r.show = function() local v = tonumber(Q.Get("chatFont")); val:SetText(v and tostring(v) or L["Off"]) end
    refreshers[#refreshers + 1] = r.show
  end
  check(g, N"Copy chat button", N"Adds a button to every chat window to copy its text.", N"A small button at the top right of every chat window. It opens the chat text so you can select and copy it (Ctrl+C).", "copyChat")
  check(g, N"Hide chat button", N"A button next to the chat hides and shows it.", N"It sits above the chat menu button. Also as a key: Key Bindings > Essentials Forever > Hide / show chat. Pressing Enter to type brings the chat back.", "chatHide")
  choice(g, N"Hide chat after", N"Hides the chat after that long without a new message.", N"A new message or typing shows it again. Not while the mouse is on the chat.", "chatAutoHide", Q.CHAT_HIDE_OPTIONS)
  g = group(c, N"Typing")
  check(g, N"Message history", N"Arrow up / down in the chat box brings back your last 5 messages.", N"Type, send, open the chat again and press arrow up: the message is there again, Enter sends it. While typing, the arrow keys no longer turn your character.", "chatHistory")

  ---------------------------------------------------------------------------------------------------
  do -- Minimap under World Map in the list (beta9)
    local mm, at
    for i, x in ipairs(cats) do if x.key == "minimap" then mm = table.remove(cats, i); break end end
    for i, x in ipairs(cats) do if x.key == "map" then at = i + 1; break end end
    if mm then table.insert(cats, at or #cats + 1, mm) end
  end
  -- left: one button per group with "on / switches"
  local navButtons = {}
  local function selectCat(key)
    current = key
    for _, b in ipairs(navButtons) do b:SetActive(b.key == key) end
    layout()
  end
  local searchBox
  for i, cat in ipairs(cats) do
    local b = UI.NavEntry(nav, navTop - (i - 1) * UI.NAV.step, L[cat.nav or cat.label], cat.icon)
    b.key = cat.key
    if not nav.tabs then UI.NavCount(b) end -- (no room for them in a row of tabs)

    -- left of the button, outside its gold bar (6.2.13-beta23, user 21.11.: "links vor das icon ... schaut dann besser aus")
    if cat.new then local m = UI.NewMark(b, L["New options in this group."]); m:SetPoint("RIGHT", b, "LEFT", -1, 0) end
    b:SetScript("OnClick", function() if search ~= "" then searchBox:SetText("") end; selectCat(cat.key) end)
    cat.nav = b
    navButtons[i] = b
  end
  updateCounts = function()
    if nav.tabs then return end
    for _, cat in ipairs(cats) do
      local on = 0
      for _, get in ipairs(cat.checks) do if get() then on = on + 1 end end
      cat.nav.count:SetText(on .. "/" .. #cat.checks)
      -- a long name (German "Popups & Hinweise") ran into the count: a smaller font, then cut with "..." (beta7)
      local lb = cat.nav._label
      local room = lb and ((cat.nav:GetWidth() or 0) - 29 - (cat.nav.count:GetStringWidth() or 20) - 8)
      if lb and not cat.fitted and room > 0 and (lb:GetStringWidth() or 0) > room then
        cat.fitted = true
        local font, _, flags = lb:GetFont(); if font then lb:SetFont(font, 11, flags) end
        if (lb:GetStringWidth() or 0) > room then lb:SetWidth(room); if lb.SetWordWrap then lb:SetWordWrap(false) end end
      end
    end
  end

  -- search over all groups (name, description and tooltip text)
  onSearch = function(t)
    search = t
    for _, b in ipairs(navButtons) do b:SetActive(search == "" and b.key == current) end
    layout()
  end
  searchBox = head.box

  local function heading(t, y)
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", 8, y); t:Show(); t.divider:Show()
    return y - 30
  end
  local function put(r, y)
    if not r.fitted then -- the grey line ends before the controls on the right
      r.desc:SetWidth(ROW_W - 60 - r.indent - r.rightW - 16); r.fitted = true
    end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, y); r:Show()
    return y - (r:GetHeight() + 2) -- 34 + 2; taller rows (the quest mark sample) take their height
  end
  local function hide(cat)
    cat.title:Hide(); cat.title.divider:Hide()
    for _, gr in ipairs(cat.groups) do gr.title:Hide(); gr.title.divider:Hide(); for _, r in ipairs(gr.rows) do r:Hide() end end
  end
  -- all options of a group, one below the other
  local function drawAll(cat, y)
    for _, gr in ipairs(cat.groups) do
      y = heading(gr.title, y)
      for _, r in ipairs(gr.rows) do y = put(r, y) end
      y = y - 10
    end
    return y
  end
  layout = function()
    for _, cat in ipairs(cats) do hide(cat) end
    for _, t in ipairs(tools) do
      -- (the Modules page may have it: only the search takes it back)
      if search ~= "" and t.host:GetParent() ~= child then t.host:SetParent(child); t.host:ClearAllPoints(); t.host:SetPoint("TOPLEFT") end
      if t.host:GetParent() == child then hide(t); t.host:SetShown(search ~= "") end
    end
    local y = -6
    if search == "" then
      local cat
      for _, x in ipairs(cats) do if x.key == current then cat = x end end
      FLT.SetTex(hIcon, cat.icon); hTitle:SetText(L[cat.label]); hSub:SetText(L[cat.desc])
      y = drawAll(cat, y)
      empty:Hide()
    else
      local n = 0
      local all = {}
      for _, x in ipairs(cats) do all[#all + 1] = x end
      for _, x in ipairs(tools) do all[#all + 1] = x end -- the modules' options are found too
      for _, cat in ipairs(all) do
        local first = true
        for _, gr in ipairs(cat.groups) do
          for _, r in ipairs(gr.rows) do
            if r.find:find(search, 1, true) then
              if first then y = heading(cat.title, y); first = false end
              y = put(r, y); n = n + 1
            end
          end
        end
        if not first then y = y - 10 end
      end
      FLT.SetTex(hIcon, "Interface\\Icons\\INV_Misc_Spyglass_02"); hTitle:SetText(L["Search"])
      hSub:SetText(n == 1 and L["1 setting found in all groups."] or string.format(L["%d settings found in all groups."], n))
      empty:SetShown(n == 0)
    end
    child:SetHeight(-y + 8)
    if sf.SetVerticalScroll then sf:SetVerticalScroll(0) end
  end
  selectCat("iface")
  -- open one group from elsewhere (the Noteworthy changes buttons, 6.2.2)
  UI.QoLSelect = function(key)
    for _, t in ipairs(tools) do if t.key == key then FLT.Ess.ModuleManager.OpenOptions(key); return end end
    if search ~= "" then searchBox:SetText("") end
    selectCat(key)
  end
  -- the options of a module, y below the top of the Modules page's scroll child: how far down they go
  UI.QoLModuleOptions = function(key, parent, y)
    for _, t in ipairs(tools) do
      if t.key == key then
        hide(t); t.host:SetParent(parent); t.host:ClearAllPoints(); t.host:SetPoint("TOPLEFT", 0, y); t.host:Show()
        for _, fn in ipairs(refreshers) do fn() end
        return y + drawAll(t, 0)
      end
    end
    return y
  end
  UI.QoLHideModule = function(key, parent)
    for _, t in ipairs(tools) do if t.key == key and t.host:GetParent() == parent then t.host:Hide() end end
    UI.CloseDropDown(); if neverMenu then neverMenu:Hide() end
  end

  -- the addon's search (UI/Search.lua) hands its text to the settings' own search
  UI.QoLSearch = function(t) searchBox:SetText(t or "") end
  -- ... and lists every option (6.13.0-beta12, user 09.12.2026: "das sollte auch fuer qol moeglich sein"): its name (the English
  -- key), its shown text and its group; UI.QoLShow(name) opens the option's group, scrolls to it and lights it for a moment
  UI.QoLOptions = function()
    local out = {}
    for _, list in ipairs({ cats, tools }) do
      for _, cat in ipairs(list) do
        for _, gr in ipairs(cat.groups) do
          for _, r in ipairs(gr.rows) do out[#out + 1] = { name = r.name, label = L[r.name], cat = L[cat.label], find = r.find, module = list == tools } end
        end
      end
    end
    return out
  end
  UI.QoLShow = function(name)
    for _, list in ipairs({ cats, tools }) do
      for _, cat in ipairs(list) do
        for _, gr in ipairs(cat.groups) do
          for _, r in ipairs(gr.rows) do
            if r.name == name then
              UI.QoLSelect(cat.key)
              if not r.flash then
                r.flash = r:CreateTexture(nil, "BACKGROUND"); r.flash:SetAllPoints(); r.flash:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.28))
              end
              r.flash:Show()
              if C_Timer and C_Timer.After then
                local page = list == tools and FLT.Ess.ModuleManager._panel
                local child, sf = page and page.child or child, page and page.sf or sf
                C_Timer.After(0, function() -- positions are known one frame later
                  local top, rt = child:GetTop(), r:GetTop()
                  if top and rt and sf.SetVerticalScroll then
                    local range = sf:GetVerticalScrollRange() or 0
                    sf:SetVerticalScroll(math.max(0, math.min(range, top - rt - 60)))
                  end
                end)
                C_Timer.After(2.5, function() r.flash:Hide() end)
              end
              return true
            end
          end
        end
      end
    end
    return false
  end

  panel:SetScript("OnShow", function() for _, f in ipairs(refreshers) do f() end; updateCounts() end)
  panel:SetScript("OnHide", function() UI.CloseDropDown(); if neverMenu then neverMenu:Hide() end end)
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key="qol", label=N"Quality of Life", order=4, tabWidth=140, create=createQoLPanel, combatLock=true })
