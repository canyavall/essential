-- Essential: the Statistics tab (Character group): the character window's numbers in tabs, skills, and the lifetime statistics.
local _, FLT = ...
local UI, S = FLT.UI, FLT.Ess.CharStats
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local ICON = "Interface\\Icons\\INV_Scroll_03"
local GOLD, TEXT, DIM, GREEN = { 1, 0.82, 0.20 }, { 0.92, 0.90, 0.85 }, { 0.62, 0.60, 0.55 }, { 0.40, 0.88, 0.45 }
local ROW_H, HEAD_H, GAP, TOP = 24, 30, 14, -134 -- (below the head beside the side list, like Quality of Life)
local state = { tab = "general", text = "" }
S._state = state

local TABS = {}
for _, s in ipairs(S.SHEETS) do TABS[#TABS + 1] = { s.key, s.label, sheet = s } end
TABS[#TABS + 1] = { "skills", N"Skills" }
TABS[#TABS + 1] = { "life", N"Lifetime" }
local TAB_ICON = { general = "Interface\\Icons\\INV_Misc_Book_09", melee = "Interface\\Icons\\INV_Sword_04", ranged = "Interface\\Icons\\INV_Weapon_Bow_07",
  spells = "Interface\\Icons\\Spell_Holy_MagicalSentry", defense = "Interface\\Icons\\INV_Shield_06", skills = "Interface\\Icons\\INV_Misc_Note_01",
  life = "Interface\\Icons\\INV_Misc_PocketWatch_01" }

-- a colour per kind of number (user 2026-12-26: "add some colours there so we can distinguish it better"): the magic schools in the
-- colours of the game, and the same kind of number in the same colour on every tab. No gold and nothing pale:
-- the looks turn those into their own colours (UI/Looks.lua), so critical strike and holy are a clear yellow
local COLORS = {
  { { 1.00, 0.44, 0.40 }, "stat1 ap rap" },                          -- strength, attack power
  { { 0.62, 0.90, 0.36 }, "stat2 dodge" },                           -- agility
  { { 1.00, 0.68, 0.40 }, "stat3 mlo mhi olo ohi rlo rhi" },         -- stamina, weapon damage
  { { 0.44, 0.70, 1.00 }, "stat4 mana mp5 mp5a mp5b" },              -- intellect, mana
  { { 0.50, 0.90, 0.88 }, "stat5 mhit ohit rhit shit" },             -- spirit, hit
  { { 0.36, 0.90, 0.52 }, "health hp5 heal" },                       -- health and healing
  { { 1.00, 0.97, 0.34 }, "mcrit rcrit scrit mdps rdps ilvl" },      -- critical strike, damage per second
  { { 0.80, 0.66, 1.00 }, "mhaste rhaste shaste mspeed ospeed rspeed speed" }, -- everything about speed
  { { 0.70, 0.80, 0.94 }, "armor reduce defense parry block blockv" }, -- armor, weapon and shield
  { { 0.97, 0.97, 0.64 }, "sp_holy" }, { { 1.00, 0.52, 0.26 }, "sp_fire res_fire" }, { { 0.42, 0.86, 0.34 }, "sp_nature res_nature" },
  { { 0.50, 0.82, 1.00 }, "sp_frost res_frost" }, { { 0.72, 0.52, 1.00 }, "sp_shadow res_shadow" },
  { { 1.00, 0.56, 0.90 }, "sp_arcane res_arcane spen" },
}
local COLOR_OF = {}
for _, c in ipairs(COLORS) do for key in c[2]:gmatch("%S+") do COLOR_OF[key] = c[1] end end
S.COLOR_OF = COLOR_OF -- (tests)

-- the boxes of a tab: { { title, rows = { { label, value, tip, bar (0-1), good, color } } } }
function S.Boxes(tab, kept, own)
  local out = {}
  if tab.sheet then
    for _, g in ipairs(tab.sheet.groups) do
      local rows = {}
      for _, r in ipairs(g[2]) do
        local v = kept.v[r[1]]
        rows[#rows + 1] = { L[r[2]], S.Text(r[3], v), r[5] and L[r[5]], stat = own and r.stat, none = v == nil or v == 0, color = COLOR_OF[r[1]] }
      end
      local any = false
      for _, r in ipairs(g[2]) do any = any or kept.v[r[1]] ~= nil end
      if any then out[#out + 1] = { title = L[g[1]], rows = rows } end
    end
  elseif tab[1] == "skills" then
    for _, g in ipairs(kept.skills or {}) do
      local rows = {}
      for _, r in ipairs(g.rows) do
        local full = r[3] > 0 and r[2] >= r[3]
        rows[#rows + 1] = { r[1], (r[3] > 1 and (r[2] .. " / " .. r[3]) or "") .. (r[4] ~= 0 and string.format("  |cff66e070%+d|r", r[4]) or ""), nil,
          bar = r[3] > 1 and math.min(1, r[2] / r[3]) or nil, good = full }
      end
      out[#out + 1] = { title = g.name ~= "" and g.name or L["Skills"], rows = rows }
    end
  elseif own then
    local honor = S.Honor()
    for _, r in ipairs(honor) do r[1] = L[r[1]] end
    if #honor > 0 then out[1] = { title = L["Player versus player"], rows = honor } end
    for _, c in ipairs(S.Lifetime()) do out[#out + 1] = { title = c.name, rows = c.rows } end
  end
  return out
end
-- only the rows with this text (or whole boxes whose title has it)
local function search(boxes, text)
  if text == "" then return boxes end
  local out = {}
  for _, b in ipairs(boxes) do
    local all, rows = b.title:lower():find(text, 1, true), {}
    for _, r in ipairs(b.rows) do if all or r[1]:lower():find(text, 1, true) then rows[#rows + 1] = r end end
    if #rows > 0 then out[#out + 1] = { title = b.title, rows = rows } end
  end
  return out
end

local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  -- the side list from the top and the head beside it, as on Quality of Life (2026-12-31 spacing pass: the head over the whole
  -- width said "Statistics" a second time above the list's own title)
  UI.TitleBand(panel)
  -- the pages in the side list, with icons (2026-12-31, user: "go back to sidebar for ... statistics ... add icons")
  local nav, ny = UI.SideNav(panel, -74, "emblem_armory", L["Statistics"])
  local head = UI.PageHeader(UI.NavBody(panel, nav), { placeholder = L["Search..."], onSearch = function(s)
    if s == state.text then return end
    state.text = s; if panel.Refresh then panel:Refresh() end
  end })
  local tabs = {}
  for _, t in ipairs(TABS) do
    local b; b, ny = UI.NavEntry(nav, ny, L[t[2]], TAB_ICON[t[1]])
    b:SetScript("OnClick", function() state.tab = t[1]; panel.sf:SetVerticalScroll(0); panel:Refresh() end)
    tabs[t[1]] = b
  end
  local note = UI.NewLine(panel, "GameFontHighlightSmall", nil, DIM); note:SetPoint("BOTTOMLEFT", UI.PAGE_X + 4, 2); note:SetPoint("RIGHT", -14, 0)
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", UI.PAGE_X, TOP); sf:SetPoint("BOTTOMRIGHT", -24, 20); UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, ROW_H * 3) end
  panel.sf = sf
  local child = CreateFrame("Frame", nil, sf); child:SetSize(940, 1); sf:SetScrollChild(child)
  local empty = UI.NewText(panel, "GameFontDisable", 600); empty:SetPoint("TOPLEFT", UI.PAGE_X + 10, TOP - 16)

  local boxes, rows = {}, {}
  local function box(i)
    local b = boxes[i]
    if b then return b end
    b = CreateFrame("Frame", nil, child)
    UI.Card(b, b, 6, { 0.35, 0.30, 0.22, 0.90 }, { 0.050, 0.050, 0.060, 0.92 }, "BACKGROUND", 0)
    b.title = UI.NewLine(b, "GameFontNormal", nil, GOLD); b.title:SetPoint("TOPLEFT", 14, -10); b.title:SetPoint("RIGHT", -14, 0)
    boxes[i] = b
    return b
  end
  local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, child); r:SetHeight(ROW_H); r:EnableMouse(true)
    r.stripe = r:CreateTexture(nil, "BACKGROUND"); r.stripe:SetAllPoints(); r.stripe:SetColorTexture(1, 1, 1, 0.030)
    r.bar = r:CreateTexture(nil, "ARTWORK"); r.bar:SetPoint("BOTTOMLEFT", 6, 1); r.bar:SetHeight(2)
    r.mark = r:CreateTexture(nil, "ARTWORK"); r.mark:SetPoint("LEFT", 3, 0); r.mark:SetSize(3, ROW_H - 10)
    r.value = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.value:SetPoint("RIGHT", -10, 0); r.value:SetJustifyH("RIGHT")
    r.label = UI.NewLine(r, "GameFontHighlight", nil, TEXT); r.label:SetPoint("LEFT", 12, 0); r.label:SetPoint("RIGHT", r.value, "LEFT", -10, 0)
    r:SetScript("OnEnter", function(self)
      local e = self.e
      if not (e and (e[3] or e.stat)) then return end
      -- (the game's own text for the attributes; it fails while their values are hidden)
      if e.stat and UI.AttributeTip(self, e[1], e.stat) then return end
      if not e[3] then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(e[1], 1, 0.82, 0.2); GameTooltip:AddLine(e[3], 0.9, 0.9, 0.9, true); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
  end

  function panel:Refresh()
    local kept, own, hidden = S.Get()
    local tab = TABS[1]
    for _, t in ipairs(TABS) do tabs[t[1]]:SetActive(t[1] == state.tab); if t[1] == state.tab then tab = t end end
    -- the open page in the head, as Quality of Life shows its group (the list's title says "Statistics")
    head:Set(TAB_ICON[tab[1]] or ICON, L[tab[2]], L["The numbers of your character window, your skills and what the game has counted so far."])
    local list = kept and search(S.Boxes(tab, kept, own), state.text) or {}
    local cols = tab.sheet and 3 or 2
    local width = math.max(600, sf:GetWidth() or 940)
    child:SetWidth(width)
    local cw = math.floor((width - (cols - 1) * GAP - 4) / cols)
    local bottom, n = {}, 0
    for c = 1, cols do bottom[c] = 0 end
    for i, b in ipairs(list) do
      local c = 1
      for k = 2, cols do if bottom[k] < bottom[c] then c = k end end
      local f = box(i)
      f:ClearAllPoints(); f:SetPoint("TOPLEFT", (c - 1) * (cw + GAP), -bottom[c]); f:SetSize(cw, HEAD_H + #b.rows * ROW_H + 10)
      f.title:SetText(b.title); f:Show()
      for k, e in ipairs(b.rows) do
        n = n + 1
        local r = row(n)
        r.e = e
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -HEAD_H - (k - 1) * ROW_H); r:SetWidth(cw - 12)
        r:SetFrameLevel((f:GetFrameLevel() or 1) + 2)
        r.stripe:SetShown(k % 2 == 1)
        r.label:SetText(e[1]); r.value:SetText(e[2])
        local color = e.none and DIM or e.color or e.good and GREEN or { 1, 1, 1 }
        r.value:SetTextColor(FLT.TextC(color[1], color[2], color[3]))
        -- the line at the left has the colour too, faint while the number is 0 or missing
        r.mark:SetShown(e.color ~= nil)
        if e.color then r.mark:SetColorTexture(e.color[1], e.color[2], e.color[3], e.none and 0.25 or 0.9) end
        r.bar:SetShown((e.bar or 0) > 0)
        if (e.bar or 0) > 0 then
          local g = e.good and GREEN or { 0.85, 0.64, 0.24 }
          r.bar:SetColorTexture(g[1], g[2], g[3], 0.8); r.bar:SetWidth(math.max(2, (cw - 24) * e.bar))
        end
        r:Show()
      end
      bottom[c] = bottom[c] + HEAD_H + #b.rows * ROW_H + 10 + GAP
    end
    for i = #list + 1, #boxes do boxes[i]:Hide() end
    for i = n + 1, #rows do rows[i]:Hide(); rows[i].e = nil end
    local h = 1
    for c = 1, cols do h = math.max(h, bottom[c]) end
    child:SetHeight(h)
    empty:SetShown(#list == 0)
    if #list == 0 then
      empty:SetText(not kept and L["Log in with this character once, then its numbers are kept here."]
        or state.text ~= "" and L["Nothing matches the search."]
        or tab[1] == "life" and not own and L["The lifetime statistics can only be read for the character you are playing."]
        or L["The game has no numbers here yet."])
    end
    note:SetText(hidden and L["In combat the game hides some numbers: those show their last known value."]
      or kept and not own and string.format(L["As of the last login with this character, %s."], FLT.Ess.Ago(kept.at)) or "")
    S._list = list
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)
  -- the numbers follow buffs and gear while the page is open
  local due = false
  local function changed()
    if due or not panel:IsVisible() then return end
    due = true
    C_Timer.After(0.5, function() due = false; if panel:IsVisible() then FLT.SafeCall("Statistics", panel.Refresh, panel) end end)
  end
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "UNIT_STATS", "UNIT_AURA", "UNIT_ATTACK_POWER", "UNIT_DAMAGE" }) do pcall(ev.RegisterUnitEvent or ev.RegisterEvent, ev, e, "player") end
  for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP" }) do pcall(ev.RegisterEvent, ev, e) end
  ev:SetScript("OnEvent", changed)
  if FLT.Who and FLT.Who.OnChange then FLT.Who.OnChange(changed) end
  sf:HookScript("OnSizeChanged", changed)
  S._panel = panel
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "essstats", glyph = ICON, label = N"Statistics", order = 6, tabWidth = 100, create = createPanel })
