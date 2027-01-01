-- Essential: a player's sheet (2026-12-23, user: "inspect tab, same format than in the guild ... reuse the same components"): name and
-- two lines, tabs - Armory (Essential_Inspect/Doll.lua) and Talents (the planner's three trees, read only) - and the owner's
-- own pages. The Guild tab and the Inspect tab both show it.
-- FLT.Ess.NewSheet(parent, { pages = { { key, label, width }, ... }, frame = fn -> the frame of those pages, onPage = fn(key) })
--   opts.nav: the tabs in that row (UI.TabStrip) across the owner's page; opts.right: room for his buttons right of the name
--   opts.short: no line1, all below it 18 higher (sheet.up)
--   sheet.page; sheet:Draw(data) - nil: sheet.empty's text. data = { name, line1, line2 (texts), rec (a record of the Inspect module),
--   unit (that player when near: his model), hide = { [page] = true }, missing (text without a record) }; it returns the owner's
--   page when one is open, for him to fill, else nil.
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end

-- shared by the lists and heads of players (Guild, Inspect, Bank) ----------------------------------------------------------------
-- a class's colour as a text's colour code, white for none; its name in the client's language
function FLT.Ess.ClassHex(token)
  local c = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[token]
  return c and string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) or "|cffffffff"
end
function FLT.Ess.ClassName(token) return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[token]) or token or "" end

-- the name, two lines under it and the "nobody" text at the top of a sheet
function FLT.Ess.SheetHead(d)
  local name = FLT.NewFS(d, nil, "OVERLAY", "GameFontNormalLarge"); name:SetPoint("TOPLEFT", 12, -10); name:SetPoint("RIGHT", -12, 0)
  name:SetJustifyH("LEFT"); name:SetWordWrap(false)
  local line1 = FLT.NewFS(d, nil, "OVERLAY", "GameFontHighlight"); line1:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
  line1:SetPoint("RIGHT", -12, 0); line1:SetJustifyH("LEFT"); line1:SetWordWrap(false)
  local line2 = FLT.NewFS(d, nil, "OVERLAY", "GameFontHighlightSmall"); line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -4)
  line2:SetPoint("RIGHT", -12, 0); line2:SetJustifyH("LEFT"); line2:SetWordWrap(false); line2:SetTextColor(0.72, 0.70, 0.66)
  local empty = FLT.NewFS(d, nil, "OVERLAY", "GameFontDisable"); empty:SetPoint("TOPLEFT", 14, -14); empty:SetPoint("RIGHT", -14, 0)
  empty:SetJustifyH("LEFT"); empty:SetWordWrap(true)
  return name, line1, line2, empty
end

-- the players on the left of a tab: a scrolling list of cards (r.name, r.sub, r.card) and the line right of it.
-- opts: top (its y), w, subY (the second line's y), wheel (rows per wheel step), onClick(row), make(row) adds to a new row
--   list.sf; list.row(i): the i-th card, shown; list.done(n): n cards are used
local CARD_STEP = 38
function FLT.Ess.PlayerList(parent, opts)
  local w = opts.w
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 8, opts.top); sf:SetPoint("BOTTOMLEFT", 8, 6); sf:SetWidth(w)
  UI.PlaceScrollBar(sf)
  if opts.wheel and UI.WheelStep then UI.WheelStep(sf, CARD_STEP * opts.wheel) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(w, 1); sf:SetScrollChild(child)
  local line = parent:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); line:SetWidth(1)
  line:SetPoint("TOPLEFT", w + 26, opts.top); line:SetPoint("BOTTOMLEFT", w + 26, 6)
  local rows, list = {}, { sf = sf }
  local function newRow()
    local r = CreateFrame("Button", nil, child); r:SetSize(w - 4, CARD_STEP - 2)
    r.card = UI.CardRow and UI.CardRow(r)
    r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontNormal"); r.name:SetPoint("TOPLEFT", 10, -4); r.name:SetPoint("RIGHT", -8, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.sub = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.sub:SetPoint("TOPLEFT", 10, opts.subY or -19); r.sub:SetPoint("RIGHT", -8, 0)
    r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false); r.sub:SetTextColor(0.72, 0.70, 0.66)
    r:SetScript("OnClick", opts.onClick)
    if opts.make then opts.make(r) end
    return r
  end
  function list.row(i)
    local r = rows[i]
    if not r then r = newRow(); rows[i] = r end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * CARD_STEP); r:Show()
    return r
  end
  function list.done(n)
    for i = n + 1, #rows do rows[i]:Hide() end
    child:SetHeight(math.max(1, n * CARD_STEP))
  end
  return list
end

local PAGE_ICON = { armory = "Interface\\Icons\\INV_Chest_Plate06", talents = "Interface\\Icons\\Ability_Marksmanship",
  profs = "Interface\\Icons\\Trade_BlackSmithing", rep = "Interface\\Icons\\INV_Misc_Note_02" }
function FLT.Ess.NewSheet(parent, opts)
  opts = opts or {}
  local d = CreateFrame("Frame", nil, parent)
  d:SetAllPoints()
  d.page = "armory"
  local name, line1, line2, empty = FLT.Ess.SheetHead(d)
  d.empty = empty
  d.up = opts.short and 18 or 0
  if opts.short then line2:ClearAllPoints(); line2:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4); line2:SetPoint("RIGHT", -12, 0) end

  if opts.right then for _, t in ipairs({ name, line1, line2 }) do t:SetPoint("RIGHT", -opts.right, 0) end end
  local nav = opts.nav
  if nav then d.up = d.up + 26 end -- (no tabs under the name)

  local tabs, x, own = {}, 10, {}
  local function addTab(p)
    local b
    if nav then b = UI.NavEntry(nav, 0, L[p[2]]); b._noSearch = true
    else -- (2026-12-31, user: "tabs should be in the preview of the selected player ... add icons")
      b = UI.GoldButton(d, L[p[2]], p[3] + 20, 22, p[4] or PAGE_ICON[p[1]], 11); b:SetPoint("TOPLEFT", x, -72 + d.up)
      x = x + (b:GetWidth() or p[3]) + 6
    end
    b:SetScript("OnClick", function() d.page = p[1]; if opts.onPage then opts.onPage(p[1]) end d:Refresh() end)
    tabs[p[1]] = b
  end
  addTab({ "armory", N"Armory", 80 }); addTab({ "talents", N"Talents", 80 })
  for _, p in ipairs(opts.pages or {}) do own[p[1]] = true; addTab(p) end

  -- armory and talents
  local pageHost = CreateFrame("Frame", nil, d); pageHost:SetPoint("TOPLEFT", 0, -98 + d.up); pageHost:SetPoint("BOTTOMRIGHT", 0, 0)
  local none = FLT.NewFS(pageHost, nil, "OVERLAY", "GameFontDisable"); none:SetPoint("TOPLEFT", 14, -14)
  none:SetPoint("RIGHT", -14, 0); none:SetJustifyH("LEFT"); none:SetWordWrap(true)
  local doll, trees
  -- below the trees: the build's buttons
  local open = UI.GoldButton(pageHost, L["Open in Talents"], 150, 22, nil, 11); open:SetPoint("BOTTOMLEFT", 10, 6)
  local copy = UI.GoldButton(pageHost, "", 150, 22, nil, 11); copy:SetPoint("LEFT", open, "RIGHT", 6, 0)
  for _, b in ipairs({ open, copy }) do b:SetFrameLevel((pageHost:GetFrameLevel() or 1) + 20) end -- above the trees' frame
  open:SetScript("OnClick", function() if d.code and FLT.TalentImport then FLT.TalentImport(d.code) end end)
  copy:SetScript("OnClick", function()
    local c = d.code or d.gameCode
    if c and FLT.TalentCode and FLT.TalentCode.ShowExport then FLT.TalentCode.ShowExport(c) end
  end)
  -- the planner's three trees, as large as fits
  local function newTrees()
    local t = CreateFrame("Frame", nil, pageHost); t:SetAllPoints()
    local box = CreateFrame("Frame", nil, t); box:SetSize(FLT.TALENT_EMBED_W, FLT.TALENT_EMBED_H)
    local function fit()
      local w, h = pageHost:GetWidth() or 0, pageHost:GetHeight() or 0
      if w < 50 or h < 50 then return end
      local s = math.max(0.5, math.min(1.15, (w - 12) / FLT.TALENT_EMBED_W, (h - 36) / FLT.TALENT_EMBED_H))
      box:SetScale(s); box:ClearAllPoints(); box:SetPoint("TOP", t, "TOP", 0, 0)
    end
    fit(); pageHost:HookScript("OnSizeChanged", fit)
    t.panel = FLT:CreateTalentPlannerPanel(box, { character = true, embed = { class = function() return t.classID end,
      build = function() return t.code, t.who end } })
    function t:SetBuild(id, code, who)
      local same = self.classID == id and self.code == code
      self.classID, self.code, self.who = id, code, who
      if not self.panel:IsShown() then self.panel:Show() -- (its OnShow draws)
      elseif not same then self.panel:RefreshTalentPlanner() end
    end
    return t
  end
  d._pages = function() return doll, trees end -- (tests)

  function d:Draw(data)
    for _, w in ipairs({ name, line1, line2 }) do w:SetShown(data ~= nil) end
    empty:SetShown(data == nil)
    local hide = data and data.hide or {}
    if hide[self.page] then self.page = "armory" end
    for k, b in pairs(tabs) do
      b:SetShown(data ~= nil and not hide[k])
      if b.SetActive then b:SetActive(k == self.page) end
    end
    if nav then nav.Flow() end
    local mine = data ~= nil and own[self.page] or false
    if opts.frame then opts.frame():SetShown(mine) end
    pageHost:SetShown(data ~= nil and not mine)
    if not data then return end
    name:SetText(data.name or ""); line1:SetText(data.line1 or ""); line2:SetText(data.line2 or "")
    if mine then return self.page end
    local I, rec = FLT.Ess.Inspect, data.rec
    local isTalents = self.page == "talents"
    self.code, self.gameCode = rec and rec.talents and rec.talents.code, rec and rec.gameCode
    local ready
    if isTalents then
      if self.code and rec.classID then trees = trees or newTrees(); ready = trees end
    elseif rec and I and I.NewDoll then doll = doll or I.NewDoll(pageHost); ready = doll end
    if doll then doll:SetShown(ready == doll) end
    if trees then trees:SetShown(ready == trees) end
    if not ready then -- (a text below)
    elseif isTalents then trees:SetBuild(rec.classID, self.code, rec.name)
    else doll:SetRecord(rec, data.unit) end
    open:SetShown(isTalents and self.code ~= nil)
    copy:SetShown(isTalents and (self.code or self.gameCode) ~= nil)
    copy:SetLabel(self.code and L["Copy build"] or L["Copy game build code"])
    none:SetShown(not ready)
    none:SetText(not I and L["Turn on the Inspect module (Settings > Modules) to keep the gear and talents of guild members."]
      or rec and ((rec.lv or 0) < 10 and L["No talents before level 10."] or L["The game did not send talents for this player."])
      or data.missing or "")
  end
  return d
end
