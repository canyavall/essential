-- Essential: Guild stats (2026-12-31, user: "in guild create a new category called stats, with amount of players on each class
-- and on each profession, this gives a better visualization of guild composition. If possible, raids accomplished too").
-- The "Stats" button of the Guild tab shows, in place of the picked member, the members (all or online only, as the list) by
-- class and by profession as bars, and the raid attunements of the guild. Boss kills are not known: nobody shares them, so the
-- raids are the attunements members who use Essential (or OneForAll) send each other (FLT.Attune, prefix "OFAAtt"), plus yours.
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local G = FLT.Ess.Guild

G.MAX_LEVEL = 60
G.MAX_SKILL = 300

-- { { key, n } } biggest first (then by key); count(m) -> key or nil
local function tally(list, keyOf)
  local by, out = {}, {}
  for _, m in ipairs(list) do
    for _, k in ipairs(keyOf(m)) do by[k] = (by[k] or 0) + 1 end
  end
  for k, n in pairs(by) do out[#out + 1] = { key = k, n = n } end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.key < b.key end)
  return out
end

-- members by class: { { key = class token, n, max = at level 60 } }
function G.ClassCounts(list)
  local out = tally(list, function(m) return m.class and { m.class } or {} end)
  for _, c in ipairs(out) do
    c.max = 0
    for _, m in ipairs(list) do if m.class == c.key and (m.lv or 0) >= G.MAX_LEVEL then c.max = c.max + 1 end end
  end
  return out
end

-- members by profession (the game's guild list and shared recipes, G.Professions): { { key = profession, n, max = skill 300 } }
function G.ProfessionCounts(list)
  local skills = {}
  local out = tally(list, function(m)
    local ks = {}
    for _, p in ipairs(G.Professions(m)) do
      ks[#ks + 1] = p.prof
      if (p.skill or 0) >= G.MAX_SKILL then skills[p.prof] = (skills[p.prof] or 0) + 1 end
    end
    return ks
  end)
  for _, c in ipairs(out) do c.max = skills[c.key] or 0 end
  return out
end

-- raid attunements: { { name, attuned, known } }; known = members whose state we have (you and those who share it)
function G.RaidCounts()
  local A = FLT.Attune
  local out = {}
  if not (A and A.List and A.Guild and A.Mine and A.Graph and A.Progress) then return out end
  local side = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "Horde" or "Alliance"
  local guild = A.Guild()
  local q, i = A.Mine(true)
  for _, e in ipairs(A.List()) do
    if e.raid then
      local g = A.Graph(e, side)
      local attuned, known = A.Progress(e, g, q, i).attuned and 1 or 0, 1
      for _, st in pairs(guild) do
        known = known + 1
        if A.Progress(e, g, st.q or {}, st.i or {}).attuned then attuned = attuned + 1 end
      end
      out[#out + 1] = { name = e.name, attuned = attuned, known = known }
    end
  end
  return out
end

-- the view ------------------------------------------------------------------------------------------------------------------------
local BAR_H, ROW = 16, 22
function G.NewStats(parent)
  local v = CreateFrame("Frame", nil, parent); v:SetAllPoints()
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, v, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 8, -8); sf:SetPoint("BOTTOMRIGHT", -28, 6)
  if UI.PlaceScrollBar then UI.PlaceScrollBar(sf) end
  if UI.WheelStep then UI.WheelStep(sf, ROW * 4) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(400, 1); sf:SetScrollChild(child)
  sf:SetScript("OnSizeChanged", function(_, w) child:SetWidth(math.max(240, w or 400)); if v:IsShown() and v.list then v:Set(v.list) end end)
  local heads, bars, notes = {}, {}, {}
  local function head(i)
    local h = heads[i]
    if not h then h = FLT.NewFS(child, nil, "OVERLAY", "GameFontNormalLarge"); heads[i] = h end
    return h
  end
  local function note(i)
    local t = notes[i]
    if not t then t = FLT.NewFS(child, nil, "OVERLAY", "GameFontDisableSmall"); t:SetJustifyH("LEFT"); notes[i] = t end
    return t
  end
  local function bar(i)
    local b = bars[i]
    if b then return b end
    b = CreateFrame("Frame", nil, child); b:SetHeight(BAR_H)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(BAR_H, BAR_H); b.icon:SetPoint("LEFT"); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.label = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); b.label:SetPoint("LEFT", BAR_H + 6, 0); b.label:SetWidth(120)
    b.label:SetJustifyH("LEFT"); b.label:SetWordWrap(false)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetColorTexture(FLT.SkinC(0.12, 0.11, 0.10, 0.9))
    b.bg:SetPoint("LEFT", BAR_H + 132, 0); b.bg:SetPoint("RIGHT", -110, 0); b.bg:SetHeight(BAR_H - 4)
    b.fill = b:CreateTexture(nil, "ARTWORK"); b.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.fill:SetPoint("TOPLEFT", b.bg); b.fill:SetPoint("BOTTOMLEFT", b.bg)
    b.value = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); b.value:SetPoint("LEFT", b.bg, "RIGHT", 8, 0)
    b.value:SetWidth(102); b.value:SetJustifyH("LEFT")
    bars[i] = b
    return b
  end

  -- list = the members shown in the list (all or online only)
  function v:Set(list)
    self.list = list
    for _, h in ipairs(heads) do h:Hide() end
    for _, b in ipairs(bars) do b:Hide() end
    for _, t in ipairs(notes) do t:Hide() end
    local y, nh, nb, nn = -4, 0, 0, 0
    local total = #list
    local function section(title, sub)
      nh = nh + 1
      local h = head(nh); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); h:SetText(title); h:Show()
      y = y - 22
      if sub then
        nn = nn + 1
        local t = note(nn); t:ClearAllPoints(); t:SetPoint("TOPLEFT", 0, y); t:SetWidth(child:GetWidth() - 8); t:SetText(sub); t:Show()
        y = y - 16
      end
    end
    local function row(icon, label, n, of, value, r, g, b)
      nb = nb + 1
      local w = bar(nb); w:ClearAllPoints(); w:SetPoint("TOPLEFT", 0, y); w:SetPoint("RIGHT", child, "RIGHT", -4, 0); w:Show()
      if icon then FLT.SetTex(w.icon, icon); w.icon:Show() else w.icon:Hide() end
      w.label:SetText(label)
      local full = (w.bg:GetWidth() or 0)
      if full <= 0 then full = math.max(40, (child:GetWidth() or 400) - BAR_H - 132 - 114) end
      local share = of > 0 and n / of or 0
      w.fill:SetWidth(math.max(1, full * share)); w.fill:SetVertexColor(r, g, b, 0.9)
      w.value:SetText(value)
      y = y - ROW
    end

    section(L["Members by class"], string.format(L["%d members"], total))
    for _, c in ipairs(G.ClassCounts(list)) do
      local col = (rawget(_G, "RAID_CLASS_COLORS") or {})[c.key] or { r = 0.6, g = 0.6, b = 0.6 }
      local tc = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[c.key]
      local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c.key]) or c.key
      row(nil, FLT.Ess.ClassHex(c.key) .. name .. "|r", c.n, total,
        string.format("%d  (%d%%)  |cff9d9d9d%s|r", c.n, math.floor(c.n * 100 / math.max(1, total) + 0.5), string.format(L["%d at 60"], c.max)),
        col.r, col.g, col.b)
      local w = bars[nb]
      if tc then w.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"); w.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4]); w.icon:Show() end
    end

    y = y - 10
    local profs = G.ProfessionCounts(list)
    section(L["Members by profession"], L["From the game's guild list and the recipes members share."])
    for _, c in ipairs(profs) do
      local w0 = nb + 1
      row(G.ProfessionIcon(c.key), L[c.key], c.n, total, string.format("%d  |cff9d9d9d%s|r", c.n, string.format(L["%d at 300"], c.max)),
        0.85, 0.68, 0.30)
      bars[w0].icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if #profs == 0 then
      nn = nn + 1
      local t = note(nn); t:ClearAllPoints(); t:SetPoint("TOPLEFT", 0, y); t:SetText(L["No professions known yet: open the Professions page once."]); t:Show()
      y = y - 18
    end

    y = y - 10
    local raids = G.RaidCounts()
    section(L["Raid attunements"], L["You and the members who use Essentials Forever (they share it). Boss kills are not shared."])
    for _, r in ipairs(raids) do
      local wr = nb + 1
      row(nil, L[r.name], r.attuned, r.known, string.format(L["%d of %d attuned"], r.attuned, r.known), 0.55, 0.40, 0.85)
      bars[wr].icon:Hide()
    end
    child:SetHeight(math.max(1, -y + 8))
  end
  v:Hide()
  return v
end
