-- Essential: Dungeons & Raids > Roster (2026-12-22, see Ess/RunRoster.lua): everyone you ran a dungeon or raid with, on all your
-- characters. The list left (newest first; search by name, class or note; all / guild), the player right: class, level,
-- guild, your note, and the runs together with their role, damage, healing and deaths (a run of this character opens in History).
-- Also the role icons the History's group uses.
local _, FLT = ...
local UI = FLT.UI
local R = FLT.Ess.Roster
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end

-- role icons -----------------------------------------------------------------------------------------------------------------
local ROLE_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_TC = { TANK = { 0, 19 / 64, 22 / 64, 41 / 64 }, HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
  DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 } }
local ROLE_NAME = { TANK = N"Tank", HEALER = N"Healer", DAMAGER = N"Damage" }
-- puts role on texture t (hidden without one); a guessed role is paler
function UI.SetRoleIcon(t, role, guessed)
  local tc = role and ROLE_TC[role]
  t:SetShown(tc ~= nil)
  if not tc then return end
  t:SetTexture(ROLE_TEX); t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]); t:SetAlpha(guessed and 0.55 or 1)
end
function R.RoleText(role, guessed)
  if not role then return "" end
  return L[ROLE_NAME[role]] .. (guessed and (" " .. L["(guessed)"]) or "")
end
local function classHex(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return string.format("|cff%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
  return "|cffe6e6e6"
end

local function dungeonName(key)
  local RT = FLT.RunTracker
  local d = RT and RT.DungeonByKey and RT.DungeonByKey(key)
  return d and (FLT.DungeonName and FLT.DungeonName(d.name) or d.name) or tostring(key or "?")
end
local function short(n) local RM = FLT.Ess.RunMeter; return RM and RM.Short(n or 0) or tostring(n or 0) end
local function ago(t) return FLT.Ess.Ago and FLT.Ess.Ago(t) or date("%d.%m.%Y", t or 0) end

-- a summary of a person's runs: n, done, main role, damage / healing per second over the runs with meter time
function R.Stats(p)
  local out = { n = 0, done = 0, roles = {}, dmg = 0, heal = 0, secs = 0, deaths = 0, chars = {} }
  for _, r in ipairs(p and p.runs or {}) do
    out.n = out.n + 1
    if r.done then out.done = out.done + 1 end
    if r.role then out.roles[r.role] = (out.roles[r.role] or 0) + 1 end
    if (r.secs or 0) > 0 then out.dmg, out.heal, out.secs = out.dmg + (r.dmg or 0), out.heal + (r.heal or 0), out.secs + r.secs end
    out.deaths = out.deaths + (r.deaths or 0)
    if r.by then out.chars[r.by] = true end
  end
  local best, bn
  for role, n in pairs(out.roles) do if not bn or n > bn then best, bn = role, n end end
  out.role = best
  return out
end

-- the pane ---------------------------------------------------------------------------------------------------------------------
local FILTERS = { { nil, N"Everyone" }, { "guild", N"Guild" } }
function UI.CreateRoster(parent)
  local pane = CreateFrame("Frame", nil, parent)
  local head = UI.PageHeader(pane, { x = 0, y = 0, right = 46, placeholder = L["Name, class or note..."],
    onSearch = function(t) pane.search = t; if pane.Refresh then pane:Refresh() end end })
  head:Set("Interface\\Icons\\INV_Misc_GroupLooking", L["Roster"],
    L["Everyone you ran a dungeon or raid with, on all your characters: their role, damage and healing, and your note."])
  pane.filter = 1
  local fb = UI.GoldButton(pane, "", 110, 22)
  if head.box then fb:SetPoint("RIGHT", head.box, "LEFT", -12, 0) else fb:SetPoint("TOPRIGHT", -60, -16) end
  fb:SetScript("OnClick", function() pane.filter = pane.filter % #FILTERS + 1; pane:Refresh() end)
  -- the line under the title ends before the filter button (it ran under the button and the search box), two lines at most
  if head.sub then
    head.sub:SetPoint("RIGHT", fb, "LEFT", -10, 0); head.sub:SetJustifyH("LEFT")
    head.sub:SetWordWrap(true); if head.sub.SetMaxLines then head.sub:SetMaxLines(2) end
  end

  local lsf, lchild, empty, dchild, LIST_W = UI.ListDetail(pane)
  local function text(p, tmpl) return FLT.NewFS(p, nil, "OVERLAY", tmpl or "GameFontHighlight") end

  -- the player on the right
  local det = {}
  det.name = text(dchild, "GameFontNormalLarge"); det.name:SetPoint("TOPLEFT", 4, -4)
  det.info = text(dchild, "GameFontHighlightSmall"); det.info:SetPoint("TOPLEFT", 4, -28); det.info:SetTextColor(FLT.TextC(0.80, 0.77, 0.70))
  det.noteL = text(dchild, "GameFontNormalSmall"); det.noteL:SetPoint("TOPLEFT", 4, -50); det.noteL:SetText(L["Note"])
  det.noteL:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  local note = FLT.SkinBlizz(CreateFrame("EditBox", nil, dchild, "InputBoxTemplate"))
  note:SetHeight(20); note:SetPoint("TOPLEFT", 44, -46); note:SetPoint("RIGHT", dchild, "RIGHT", -12, 0); note:SetAutoFocus(false)
  note:SetMaxLetters(200)
  local noteHint = text(note, "GameFontDisableSmall"); noteHint:SetPoint("LEFT", 4, 0); noteHint:SetText(L["A note on this player (Enter saves)"])
  local function saveNote(self) if det.key then R.SetNote(det.key, self:GetText()) end end
  note:SetScript("OnTextChanged", function(self) noteHint:SetShown((self:GetText() or "") == "") end)
  note:SetScript("OnEnterPressed", function(self) saveNote(self); self:ClearFocus() end)
  note:SetScript("OnEditFocusLost", saveNote)
  note:SetScript("OnEscapePressed", function(self) self:SetText(det.key and (R.Person(det.key) or {}).note or ""); self:ClearFocus() end)
  det.note = note

  det.cards = {}
  local CARD_H = 50
  local function card(i)
    local c = det.cards[i] or UI.StatCard(dchild, CARD_H)
    det.cards[i] = c
    return c
  end
  det.runsHead = UI.SectionTitle(dchild, L["Runs together"], 4, 0, -4)
  det.runRows = {}
  local COLS = { { "dmg", N"Damage", 120 }, { "heal", N"Healing", 60 }, { "deaths", N"Deaths", 10 } }
  local function runRow(i)
    local r = det.runRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, dchild); r:SetHeight(34)
    r.card = UI.CardRow(r)
    r.role = r:CreateTexture(nil, "ARTWORK"); r.role:SetSize(18, 18); r.role:SetPoint("LEFT", 8, 0)
    r.name = text(r, "GameFontHighlight"); r.name:SetPoint("TOPLEFT", 32, -4); r.name:SetPoint("RIGHT", r, "RIGHT", -170, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.sub = text(r, "GameFontHighlightSmall"); r.sub:SetPoint("TOPLEFT", 32, -19); r.sub:SetTextColor(FLT.TextC(0.72, 0.70, 0.66))
    for _, col in ipairs(COLS) do r[col[1]] = text(r, "GameFontHighlightSmall"); r[col[1]]:SetPoint("RIGHT", -col[3], 0) end
    r:SetScript("OnClick", function(self)
      local c = self.run
      if c and pane.openRun then pane.openRun(c) end
    end)
    r:SetScript("OnEnter", function(self)
      if not self.e then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(dungeonName(self.e.key), 1, 0.82, 0.2)
      GameTooltip:AddLine(date("%d.%m.%Y  %H:%M", self.e.t or 0), 0.8, 0.8, 0.8)
      if self.e.role then GameTooltip:AddLine(R.RoleText(self.e.role, self.e.guessed), 0.9, 0.9, 0.9) end
      GameTooltip:AddLine(self.run and L["Click: this run in History."] or string.format(L["A run of %s (open it in History on that character)."], self.e.by or "?"), 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    det.runRows[i] = r
    return r
  end

  local rows, selected = {}, nil
  local function findRun(e)
    local RT = FLT.RunTracker
    if e.by ~= (UnitName and UnitName("player")) or not (RT and RT.Runs) then return nil end
    for _, c in ipairs(RT.Runs() or {}) do if c.t0 == e.t then return c end end
  end
  local function showPerson(key)
    selected = key
    for _, r in ipairs(rows) do if r.card then r.card:SetSelected(r.key == key) end end
    local p = key and R.Person(key)
    det.key = key
    for _, o in ipairs({ det.name, det.info, det.noteL, det.note, det.runsHead }) do o:SetShown(p ~= nil) end
    for _, o in ipairs(det.cards) do o:SetShown(p ~= nil) end
    if not p then for _, r in ipairs(det.runRows) do r:Hide() end; dchild:SetHeight(1); return end
    det.name:SetText(classHex(p.class) .. key .. "|r")
    local cls = p.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.class] or p.class
    local parts = {}
    if p.lvl then parts[#parts + 1] = string.format(L["Level %d"], p.lvl) end
    if cls then parts[#parts + 1] = cls end
    if p.guild then parts[#parts + 1] = "|cff40ff40" .. L["your guild"] .. "|r" end
    det.info:SetText(table.concat(parts, "  ·  "))
    if not note:HasFocus() then note:SetText(p.note or "") end
    local st = R.Stats(p)
    local w = dchild:GetWidth() or 400
    local cw = math.floor((w - 16) / 2)
    local chars = {}
    for c in pairs(st.chars) do chars[#chars + 1] = c end
    table.sort(chars)
    local items = {
      { L["Runs together"], tostring(st.n), st.done > 0 and string.format(L["%d completed"], st.done) or "" },
      { L["Main role"], st.role and L[ROLE_NAME[st.role]] or "-", st.deaths > 0 and string.format(L["%d deaths"], st.deaths) or "" },
      { L["Damage"], st.secs > 0 and (short(st.dmg / st.secs) .. "/s") or "-", st.secs > 0 and string.format(L["%s in all"], short(st.dmg)) or "" },
      { L["Healing"], st.secs > 0 and (short(st.heal / st.secs) .. "/s") or "-", #chars > 0 and table.concat(chars, ", ") or "" },
    }
    local y = -76
    for i, it in ipairs(items) do
      local cd = card(i)
      cd:SetWidth(cw); cd:ClearAllPoints(); cd:SetPoint("TOPLEFT", 4 + ((i - 1) % 2) * (cw + 8), y - math.floor((i - 1) / 2) * (CARD_H + 8))
      cd.label:SetText(it[1]); cd.value:SetText(it[2]); cd.note:SetText(it[3]); cd:Show()
    end
    y = y - math.ceil(#items / 2) * (CARD_H + 8) - 6
    det.runsHead:ClearAllPoints(); det.runsHead:SetPoint("TOPLEFT", 4, y); y = y - 24
    for i, e in ipairs(p.runs or {}) do
      local r = runRow(i)
      r.e, r.run = e, findRun(e)
      UI.SetRoleIcon(r.role, e.role, e.guessed)
      r.name:SetText(dungeonName(e.key) .. (e.done and "" or ("  |cff9a968c" .. L["not finished"] .. "|r")))
      r.sub:SetText(date("%d.%m.%Y %H:%M", e.t or 0) .. ((e.by and e.by ~= (UnitName and UnitName("player"))) and ("  ·  " .. e.by) or ""))
      r.dmg:SetText((e.dmg or 0) > 0 and (short(e.dmg) .. ((e.secs or 0) > 0 and ("  |cff9a968c" .. short(e.dmg / e.secs) .. "/s|r") or "")) or "-")
      r.heal:SetText((e.heal or 0) > 0 and short(e.heal) or "-")
      r.deaths:SetText((e.deaths or 0) > 0 and ("|cffff6060" .. e.deaths .. "|r") or "0")
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, y); r:SetPoint("RIGHT", dchild, "RIGHT", -4, 0); r:Show()
      y = y - 37
    end
    for i = #(p.runs or {}) + 1, #det.runRows do det.runRows[i]:Hide() end
    dchild:SetHeight(math.max(1, -y + 8))
  end

  local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, lchild); r:SetSize(LIST_W - 4, 46)
    r.card = UI.CardRow(r)
    r.role = r:CreateTexture(nil, "ARTWORK"); r.role:SetSize(16, 16); r.role:SetPoint("TOPRIGHT", -8, -6)
    r.name = text(r, "GameFontNormal"); r.name:SetPoint("TOPLEFT", 10, -7); r.name:SetPoint("RIGHT", -28, 0)
    r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
    r.sub = text(r, "GameFontHighlightSmall"); r.sub:SetPoint("TOPLEFT", 10, -26); r.sub:SetPoint("RIGHT", -8, 0)
    r.sub:SetJustifyH("LEFT"); r.sub:SetWordWrap(false)
    r:SetScript("OnClick", function(self) showPerson(self.key) end)
    rows[i] = r
    return r
  end

  function pane:Refresh()
    fb:SetLabel(L["Show"] .. ": " .. L[FILTERS[self.filter][2]])
    local list = R.List(self.search, FILTERS[self.filter][1])
    local keep = false
    for i, it in ipairs(list) do
      local r = row(i)
      r.key = it.key
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 50)
      local p = it.p
      r.name:SetText(classHex(p.class) .. it.key .. "|r")
      local st = R.Stats(p)
      UI.SetRoleIcon(r.role, st.role)
      r.sub:SetText((it.n == 1 and L["1 run"] or string.format(L["%d runs"], it.n)) .. (it.last > 0 and ("  ·  " .. ago(it.last)) or "")
        .. (p.guild and ("  ·  |cff40ff40" .. L["Guild"] .. "|r") or "") .. (p.note and ("  ·  |cff9a968c" .. p.note .. "|r") or ""))
      r:Show()
      if it.key == selected then keep = true end
    end
    for i = #list + 1, #rows do rows[i]:Hide(); rows[i].key = nil end
    lchild:SetHeight(math.max(1, #list * 50))
    empty:SetShown(#list == 0)
    empty:SetText((self.search or "") ~= "" and L["Nothing matches the search."]
      or L["Nobody yet - the players of your next dungeon or raid show here."])
    showPerson(keep and selected or (list[1] and list[1].key) or nil)
  end
  -- on a player (R.Open: History's group, the battleground line-up)
  function pane:Select(key)
    if key and not R.Person(key) then key = nil end
    self.filter, self.search = 1, nil
    if head.box then head.box:SetText("") end
    selected = key
    self:Refresh()
    if key then
      for i, it in ipairs(R.List(nil, nil)) do if it.key == key then lsf:SetVerticalScroll(math.max(0, (i - 3) * 50)); break end end
    end
  end
  pane:SetScript("OnShow", function(self) self:Refresh() end)
  -- a new frame is shown already, so the game sends it no OnShow: filled here (the first click on Roster showed an empty page)
  pane:Refresh()
  local due = false
  R.OnChange(function()
    if due or not pane:IsVisible() then return end
    due = true
    local function go() due = false; if pane:IsVisible() and not note:HasFocus() then pane:Refresh() end end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, go) else go() end
  end)
  return pane
end
