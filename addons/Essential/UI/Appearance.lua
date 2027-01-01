-- Essential: Settings > Appearance (user 2026-12-25): the look, its colours, the window's transparency and shadow, with a sample that shows
-- every change at once. Look, side and colours come with a /reload (UI/Looks.lua); transparency and shadow at once, the same for every look.
local _, FLT = ...
local UI, Looks = FLT.UI, FLT.Looks
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local WHITE = Looks.WHITE

local A = {}
UI.Appearance = A

local SLOT_TEXT = {
  accent = { L["Accent"], L["Chosen entries, bars and icons."] },
  back = { L["Background"], L["The window and its boxes. It stays dark, so the texts are easy to read."] },
  ink = { L["Headings"], L["Titles and headings."] },
  white = { L["Text"], L["The normal text. Item, class and status colours stay."] },
  rule = { L["Lines"], L["Frames and lines."] },
  button = { L["Buttons"], L["The buttons' own colour."] },
}
local function tip(f, title, text)
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(title, 1, 0.82, 0)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function flat(owner, layer, sub) local t = owner:CreateTexture(nil, layer, nil, sub); t:SetTexture(WHITE); return t end

-- the sample: a small window in the look, made once per look and painted again when a colour changes -------------------------------
local function buildSample(host, key)
  local look = Looks.Draft(key)
  local s = CreateFrame("Frame", nil, host); s:SetSize(388, 268); s:SetPoint("CENTER")
  local paints = {}
  local function paint(fn) paints[#paints + 1] = fn; fn() end
  local function text(parent, template, str, size, title)
    local t = FLT.NewFS(parent, nil, "OVERLAY", template)
    local _, _, flags = t:GetFont()
    local face = title and look.titleFace or look.face or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    paint(function() if not pcall(t.SetFont, t, face, size + (look.faceSize or 0), flags or "") then t:SetFont("Fonts\\FRIZQT__.TTF", size, "") end; t:SetText(str) end)
    return t
  end
  Looks.With(look, function()
    local bg = look.art and UI.Stone(s, -6, 0) or UI.RoundRect(s, s, "BACKGROUND", -6, 8, 1, 0.065, 0.058, 0.048, 0.97)
    UI.MarkBG(bg, "base")
    paint(function() if look.art then bg.Paint() else bg:SetColor(0.065, 0.058, 0.048, 0.97) end end)
    local deco = CreateFrame("Frame", nil, s); deco:SetAllPoints(); deco:SetFrameLevel(s:GetFrameLevel() + 6)
    paints[#paints + 1] = UI.WindowFrame(deco, s).Paint
    -- the head
    local name = text(s, "GameFontNormalLarge", UI.DISPLAY_NAME, 17, true)
    local line = flat(s, "BORDER", 5); line:SetHeight(1)
    paint(function() name:SetTextColor(1, 0.93, 0.80); line:SetVertexColor(look.rule[1], look.rule[2], look.rule[3], 0.8) end)
    -- the menu where this look has it
    local menu = CreateFrame("Frame", nil, s)
    local L0, R0, T0 = 12, -12, -46 -- the page's edges
    local rows = { L["Quests"], L["Dungeons"], L["Bank"], L["Calendar"] }
    local nav, right = look.nav, look.side == "right"
    if nav == "card" then
      local side, x = right and "RIGHT" or "LEFT", right and -8 or 8
      menu:SetPoint("TOP" .. side, x, -38); menu:SetPoint("BOTTOM" .. side, x, 10); menu:SetWidth(96); T0 = -42
      if right then R0 = -114 else L0 = 114 end
      name:SetPoint("TOPLEFT", 16, -14); line:SetAlpha(0)
      local card = UI.Card(menu, menu, 8, { 0.28, 0.25, 0.20, 0.90 }, { 0.050, 0.050, 0.054, 0.95 }, "BACKGROUND", 0)
      paint(function() card:SetBorder(0.28, 0.25, 0.20, 0.90); card:SetFill(0.050, 0.050, 0.054, 0.95) end)
    else
      local w = nav == "rail" and 34 or 96
      local rail = nav == "rail" and not right -- (the menu beside the head, else under it)
      if right then
        menu:SetPoint("TOPRIGHT", -1, -40); menu:SetPoint("BOTTOMRIGHT", -1, 8); R0 = -w - 13
      else
        menu:SetPoint("TOPLEFT", 1, rail and -8 or -40); menu:SetPoint("BOTTOMLEFT", 1, 8); L0 = w + 13
      end
      menu:SetWidth(w)
      name:SetPoint("TOPLEFT", rail and w + 13 or 14, -13)
      line:SetPoint("TOPLEFT", rail and w + 1 or 1, -38); line:SetPoint("TOPRIGHT", -1, -38)
      local strip = flat(menu, "BACKGROUND", 0); strip:SetAllPoints(); UI.MarkBG(strip)
      strip:SetVertexColor(0, 0, 0, 0.45)
    end
    for i, word in ipairs(rows) do
      local b = CreateFrame("Frame", nil, menu)
      local sel = flat(b, "BACKGROUND", 2)
      local bar = flat(b, "ARTWORK", 1)
      local dot = flat(b, "ARTWORK", 0); dot:SetSize(9, 9)
      local t = text(b, "GameFontNormal", word, 10)
      b:SetHeight(22); b:SetPoint("TOPLEFT", 0, -8 - (i - 1) * 24); b:SetPoint("TOPRIGHT", 0, -8 - (i - 1) * 24)
      sel:SetAllPoints(); sel:SetShown(i == 1)
      bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT"); bar:SetWidth(3); bar:SetShown(i == 1 and not look.art and nav ~= "card")
      if nav == "rail" then dot:SetSize(12, 12); dot:SetPoint("CENTER"); t:Hide() else dot:SetPoint("LEFT", 11, 0); t:SetPoint("LEFT", dot, "RIGHT", 7, 0) end
      paint(function()
        local a, w, on = look.accent, look.white, look.buttonOn
        bar:SetVertexColor(a[1], a[2], a[3], 1)
        t:SetTextColor(1, 1, 1, i == 1 and 1 or 0.6); dot:SetVertexColor(1, 1, 1, i == 1 and 0.9 or 0.5)
        if look.art then
          if i > 1 then t:SetTextColor(1, 0.82, 0, 1) end
          sel:SetTexture(UI.ART.bar); sel:SetBlendMode("ADD"); sel:SetVertexColor(a[1], a[2], a[3], 0.75)
          local c = i == 1 and w or a; dot:SetVertexColor(c[1], c[2], c[3], 0.9)
        elseif nav == "card" then sel:SetVertexColor(on[1], on[2], on[3], 0.95); if i == 1 then t:SetTextColor(1, 0.82, 0.2) end
        elseif sel then sel:SetVertexColor(1, 1, 1, 0.06) end
      end)
    end
    -- the page: a box with a heading, three rows, two buttons
    local page = CreateFrame("Frame", nil, s); page:SetPoint("TOPLEFT", L0, T0); page:SetPoint("BOTTOMRIGHT", R0, 14)
    local box = CreateFrame("Frame", nil, page); box:SetPoint("TOPLEFT"); box:SetPoint("BOTTOMRIGHT", 0, 34)
    local card = UI.Card(box, box, 8, { 0.50, 0.42, 0.30, 0.85 }, { 0.045, 0.045, 0.055, 0.96 }, "BACKGROUND", 0)
    paint(function() card:SetBorder(0.50, 0.42, 0.30, 0.85); card:SetFill(0.045, 0.045, 0.055, 0.96) end)
    local head = text(box, "GameFontNormal", L["The Defias Brotherhood"], 12); head:SetPoint("TOPLEFT", 12, -11)
    local body = text(box, "GameFontHighlightSmall", L["Speak with Gryan Stoutmantle."], 10); body:SetPoint("TOPLEFT", 12, -29)
    local small = text(box, "GameFontDisableSmall", L["Westfall, level 18"], 10); small:SetPoint("TOPLEFT", 12, -44)
    paint(function() head:SetTextColor(1, 0.82, 0.2); body:SetTextColor(1, 1, 1); small:SetTextColor(0.6, 0.6, 0.6) end)
    for i, item in ipairs({ { L["Rare item"], 0, 0.44, 0.87 }, { L["Uncommon item"], 0.12, 1, 0 }, { L["Common item"], 1, 1, 1 } }) do
      local row = CreateFrame("Frame", nil, box); row:SetHeight(20); row:SetPoint("TOPLEFT", 8, -62 - (i - 1) * 21); row:SetPoint("TOPRIGHT", -8, -62 - (i - 1) * 21)
      local bg2, under = flat(row, "BACKGROUND", 2), flat(row, "BACKGROUND", 3)
      bg2:SetAllPoints(); under:SetPoint("BOTTOMLEFT"); under:SetPoint("BOTTOMRIGHT"); under:SetHeight(1)
      local t = text(row, "GameFontHighlightSmall", item[1], 10); t:SetPoint("LEFT", 6, 0)
      paint(function()
        local p, r = look.picked, look.rule
        bg2:SetVertexColor(p[1], p[2], p[3], i == 1 and 0.95 or 0); under:SetVertexColor(r[1], r[2], r[3], 0.35)
        t:SetTextColor(item[2], item[3], item[4])
      end)
    end
    local prev
    for i, word in ipairs({ L["Track"], L["Chosen"] }) do
      local b = CreateFrame("Frame", nil, page); b:SetSize(84, 24)
      if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("BOTTOMLEFT", 0, 0) end
      prev = b
      local plate = UI.Plate(b, 24); if i == 2 then plate:SetActive(true) end
      local t = text(b, "GameFontNormal", word, 11); t:SetPoint("CENTER")
      paint(function() plate.Paint(); t:SetTextColor(0.95, 0.82, 0.50) end)
    end
  end)
  s.look = look
  function s:Paint() Looks.With(Looks.Draft(key), function() for _, fn in ipairs(paints) do fn() end end) end
  return s
end

-- the page itself: sheet = the Settings' two columns of sections (UI/Settings.lua) ------------------------------------------------
function A.Create(sheet)
  local page, refreshers = sheet.page, sheet.refreshers
  local picked = Looks.Saved()
  local samples, tiles, chips, swatches = {}, {}, {}, {}
  local refresh

  -- the look
  local sec = sheet.section(1, L["Look"], "Interface\\Icons\\INV_Misc_Spyglass_03")
  local TW, GAP = 88, 6
  for i, key in ipairs(Looks.ORDER) do
    local b = CreateFrame("Button", nil, sec.box); b:SetSize(TW, 74); b:SetPoint("TOPLEFT", 12 + (i - 1) * (TW + GAP), sec.y)
    local ring = flat(b, "BACKGROUND", 0); ring:SetAllPoints()
    local face = flat(b, "BACKGROUND", 1); face:SetPoint("TOPLEFT", 2, -2); face:SetPoint("BOTTOMRIGHT", -2, 2)
    local menu, head, btn = flat(b, "BORDER", 0), flat(b, "BORDER", 1), flat(b, "BORDER", 2)
    head:SetSize(28, 4); btn:SetSize(18, 8)
    local function place(look) -- the menu where the look has it
      local nav, right, x = look.nav, look.side == "right", 8
      menu:ClearAllPoints()
      if nav == "top" then menu:SetPoint("TOPLEFT", 8, -16); menu:SetSize(TW - 16, 6)
      else
        local off, w = nav == "card" and 8 or 2, nav == "card" and 20 or nav == "rail" and 9 or 22
        menu:SetPoint(right and "TOPRIGHT" or "TOPLEFT", right and -off or off, -off); menu:SetSize(w, nav == "card" and 40 or 50)
        if not right then x = off + w + 6 end
      end
      head:SetPoint("TOPLEFT", x, -8); btn:SetPoint("TOPLEFT", x, -34)
    end
    local name = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); name:SetPoint("BOTTOM", 0, 6); name:SetText(Looks.NAMES[key])
    local hov = flat(b, "HIGHLIGHT", 0); hov:SetAllPoints(); hov:SetVertexColor(1, 1, 1, 0.08)
    b:SetScript("OnClick", function() picked = key; refresh() end)
    function b.Paint()
      local look = Looks.Draft(key)
      local a, on = look.accent, key == picked
      place(look)
      local br, bg, bb = Looks.ColorOf(look, "back")
      face:SetVertexColor(br, bg, bb, 1)
      menu:SetVertexColor(math.min(1, br * 2.2 + 0.03), math.min(1, bg * 2.2 + 0.03), math.min(1, bb * 2.2 + 0.03), 1)
      head:SetVertexColor(a[1], a[2], a[3], 1)
      local c = look.button; if look.square then c = look.rule end
      btn:SetVertexColor(c[1], c[2], c[3], 1)
      if on then ring:SetVertexColor(a[1], a[2], a[3], 1) else ring:SetVertexColor(0.3, 0.3, 0.3, 0.8) end
      name:SetTextColor(1, 1, 1, on and 1 or 0.7)
    end
    tiles[key] = b
  end
  sec.rowMax = sec.y - 80; sec:nextRow()
  -- the side of its menu, where the look leaves it open
  local sideText = FLT.NewFS(sec.box, nil, "OVERLAY", "GameFontHighlight"); sideText:SetPoint("TOPLEFT", 14, sec.y - 8)
  local sides = {}
  for i, s in ipairs({ { "left", L["Left"] }, { "right", L["Right"] } }) do
    local b = UI.GoldButton(sec.box, s[2], 90, 24, nil, 12); b:SetPoint("TOPLEFT", 190 + (i - 1) * 96, sec.y - 2)
    b:SetScript("OnClick", function() Looks.SetSide(picked, s[1]); refresh() end)
    function b.Paint()
      local free = Looks.list[picked].sides
      b:SetShown(free and true or false); b:SetActive(Looks.Side(picked) == s[1])
      sideText:SetText(free and L["Side panel"] or "")
    end
    sides[s[1]] = b
  end
  sec.rowMax = sec.y - 34; sec:finish()

  -- the colours of the look chosen above
  local col = sheet.section(1, L["Colours"], "Interface\\Icons\\INV_Inscription_InkSilver01")
  for i = 1, 5 do
    local b = CreateFrame("Button", nil, col.box); b:SetSize(TW, 40); b:SetPoint("TOPLEFT", 12 + (i - 1) * (TW + GAP), col.y)
    local ring = flat(b, "BACKGROUND", 0); ring:SetAllPoints()
    local face = flat(b, "BACKGROUND", 1); face:SetPoint("TOPLEFT", 2, -2); face:SetPoint("BOTTOMRIGHT", -2, 2)
    local dabs = {}
    for k = 1, 3 do dabs[k] = flat(b, "BORDER", 0); dabs[k]:SetSize(20, 9); dabs[k]:SetPoint("TOPLEFT", 10 + (k - 1) * 24, -8) end
    local name = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); name:SetPoint("BOTTOM", 0, 6)
    local hov = flat(b, "HIGHLIGHT", 0); hov:SetAllPoints(); hov:SetVertexColor(1, 1, 1, 0.08)
    b:SetScript("OnClick", function() Looks.UsePalette(picked, Looks.PALETTES[picked][i]); refresh() end)
    function b.Paint()
      local p, look = Looks.PALETTES[picked][i], Looks.Preview(picked, i)
      local a, on = look.accent, Looks.HasPalette(picked, p)
      face:SetVertexColor(Looks.ColorOf(look, "back"))
      dabs[1]:SetVertexColor(a[1], a[2], a[3]); dabs[2]:SetVertexColor(look.button[1], look.button[2], look.button[3]); dabs[3]:SetVertexColor(look.rule[1], look.rule[2], look.rule[3])
      if on then ring:SetVertexColor(a[1], a[2], a[3], 1) else ring:SetVertexColor(0.3, 0.3, 0.3, 0.8) end
      name:SetText(L[p[1]]); name:SetTextColor(1, 1, 1, on and 1 or 0.7)
    end
    chips[i] = b
  end
  col.rowMax = col.y - 48; col:nextRow()
  for i, slot in ipairs(Looks.SLOTS) do
    local x = (i - 1) % 2 * 236
    local l = FLT.NewFS(col.box, nil, "OVERLAY", "GameFontHighlight"); l:SetPoint("TOPLEFT", 14 + x, col.y - 6); l:SetText(SLOT_TEXT[slot][1])
    local b = UI.GoldButton(col.box, "", 60, 22, nil, 11); b:SetPoint("TOPLEFT", 150 + x, col.y - 2)
    local rim = flat(b, "OVERLAY", 0); rim:SetSize(44, 12); rim:SetPoint("CENTER"); rim:SetVertexColor(0.55, 0.55, 0.55, 0.7)
    local chip = flat(b, "OVERLAY", 1); chip:SetSize(42, 10); chip:SetPoint("CENTER")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button)
      if button == "RightButton" then Looks.SetColor(picked, slot); refresh(); return end
      local key = picked
      local had = Looks.Colors(key)[slot]
      local first = { Looks.ColorOf(Looks.Draft(key), slot) }
      UI.PickColor(first, function(r, g, bl, cancelled)
        if cancelled then Looks.SetColor(key, slot, had and had[1], had and had[2], had and had[3]) else Looks.SetColor(key, slot, r, g, bl) end
        refresh()
      end)
    end)
    tip(b, SLOT_TEXT[slot][1], SLOT_TEXT[slot][2] .. "\n" .. L["Click: choose a colour. Right click: back to the look's own."])
    function b.Paint() chip:SetVertexColor(Looks.ColorOf(Looks.Draft(picked), slot)) end
    swatches[i] = b
    if i % 2 == 0 then col.rowMax = col.y - 30; col:nextRow() end
  end
  col:finish()

  -- transparency and shadow: at once, for every look
  local win = sheet.section(1, L["Window"], "Interface\\Icons\\INV_Misc_Spyglass_02")
  win:slider(L["Transparency"], L["Lets the world shine through the window's backgrounds. Text and pictures stay solid. Mouse wheel or drag."], 0, 60, 5, " %",
    function() return (1 - UI.GetWindowAlpha()) * 100 end, function(v) UI.SetWindowAlpha(1 - v / 100) end)
  win:slider(L["Shadow"], L["How dark the shadow round the windows is. 0 = none."], 0, 100, 5, " %",
    function() return UI.GetShadow() * 100 end, function(v) UI.SaveShadow(v / 100, select(2, UI.GetShadow())) end)
  win:slider(L["Shadow size"], L["How far the shadow reaches."], 10, 40, 2, "",
    function() return (select(2, UI.GetShadow())) end, function(v) UI.SaveShadow((UI.GetShadow()), v) end)
  win:finish()

  -- the sample, before a bright picture, so the transparency and the shadow can be seen
  local sam = sheet.section(2, L["Sample"], "Interface\\Icons\\INV_Misc_Eye_01")
  local host = CreateFrame("Frame", nil, sam.box); host:SetPoint("TOPLEFT", 12, sam.y); host:SetPoint("TOPRIGHT", -12, sam.y); host:SetHeight(346)
  local function sky(c1, c2, y1, y2)
    local t = host:CreateTexture(nil, "BACKGROUND", nil, 1); t:SetPoint("TOPLEFT", 0, y1); t:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, y2)
    t:SetColorTexture(1, 1, 1, 1)
    if not (t.SetGradient and CreateColor and pcall(t.SetGradient, t, "VERTICAL", CreateColor(c1[1], c1[2], c1[3], 1), CreateColor(c2[1], c2[2], c2[3], 1))) then
      t:SetColorTexture(c1[1], c1[2], c1[3], 1)
    end
  end
  sky({ 0.72, 0.78, 0.74 }, { 0.30, 0.48, 0.68 }, 0, -210); sky({ 0.20, 0.34, 0.14 }, { 0.42, 0.52, 0.26 }, -210, -346)
  sam.rowMax = sam.y - 354; sam:nextRow()
  -- "Use this look" below it (user 2026-12-28: on top it was "mixed with the image ... place it under the preview"): a plain button of
  -- its own without the look's artwork, filled with the colour of the look while there is something to take over
  local use = CreateFrame("Button", nil, sam.box); use:SetHeight(36); use:SetPoint("TOPLEFT", 12, sam.y - 2); use:SetPoint("TOPRIGHT", -12, sam.y - 2)
  local rim = flat(use, "BACKGROUND", 0); rim:SetAllPoints(); rim:SetVertexColor(0, 0, 0, 1)
  local fill = flat(use, "BACKGROUND", 1); fill:SetPoint("TOPLEFT", 2, -2); fill:SetPoint("BOTTOMRIGHT", -2, 2)
  local over = flat(use, "HIGHLIGHT", 0); over:SetAllPoints(fill); over:SetVertexColor(1, 1, 1, 0.15)
  local useText = FLT.NewFS(use, nil, "OVERLAY", "GameFontNormalLarge"); useText:SetPoint("CENTER")
  use:SetScript("OnClick", function() if Looks.Changed(picked) then Looks.Choose(picked) end end)
  local note = FLT.NewFS(sam.box, nil, "OVERLAY", "GameFontHighlightSmall"); note:SetPoint("TOPLEFT", 14, sam.y - 46); note:SetPoint("RIGHT", -14, 0); note:SetJustifyH("LEFT")
  sam.rowMax = sam.y - 74; sam:nextRow()
  sam:finish()

  function refresh()
    for key, b in pairs(tiles) do b.Paint() end
    for _, b in ipairs(chips) do b.Paint() end
    for _, b in ipairs(swatches) do b.Paint() end
    for _, b in pairs(sides) do b.Paint() end
    local id = picked .. Looks.Side(picked)
    for key, s in pairs(samples) do if key ~= id then s:Hide() end end
    if not samples[id] then samples[id] = buildSample(host, picked) end
    samples[id]:Show(); samples[id]:Paint()
    local changed = Looks.Changed(picked)
    local r, g, b = Looks.ColorOf(Looks.Draft(picked), "accent")
    if changed then fill:SetVertexColor(r, g, b, 1) else fill:SetVertexColor(0.16, 0.16, 0.16, 1) end
    useText:SetText(changed and L["Use this look"] or L["In use"])
    -- dark letters on a bright colour, white ones on a dark one
    if not changed then useText:SetTextColor(0.6, 0.6, 0.6)
    elseif r * 0.3 + g * 0.59 + b * 0.11 > 0.5 then useText:SetTextColor(0.05, 0.05, 0.05) else useText:SetTextColor(1, 1, 1) end
    A.use, A.useText = use, useText
    note:SetText(changed and L["The sample shows it already. The windows take it over with a reload."] or L["This is how the windows look now."])
  end
  A.Refresh, A.swatches, A.sides = refresh, swatches, sides
  function A.Pick(key) picked = key; refresh() end
  refreshers[#refreshers + 1] = function() picked = Looks.Saved(); refresh() end
end
