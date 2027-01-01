-- Essential: the Calendar tab (Character group): a month with the game's events and the weekly reset, next to it what the character
-- shown has left this week; the second view is the same for all your characters. Numbers: Ess/Week.lua.
local _, FLT = ...
local UI, W = FLT.UI, FLT.Ess.Week
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"
local GOLD, TEXT, DIM = { 1, 0.82, 0.20 }, { 0.92, 0.90, 0.85 }, { 0.62, 0.60, 0.55 }
local OK, WARN, GREY = "|cff66e070", "|cffffb84d", "|cff9a968c"
local COLOR = { holiday = { 0.62, 0.42, 0.10 }, bg = { 0.55, 0.16, 0.14 }, guild = { 0.14, 0.45, 0.22 }, mine = { 0.18, 0.36, 0.62 }, game = { 0.35, 0.33, 0.40 } }
local MONTHS = { N"January", N"February", N"March", N"April", N"May", N"June", N"July", N"August", N"September", N"October", N"November", N"December" }
local DAYS = { N"Monday", N"Tuesday", N"Wednesday", N"Thursday", N"Friday", N"Saturday", N"Sunday" }
local SIDE_W, TOP, HEAD, LANE, LANES = 330, -98, 22, 17, 3
local state = { view = "month" } -- year, month, day (picked, nil = none)
W._state = state

local function noon(y, m, d) return time({ year = y, month = m, day = d, hour = 12 }) end
local function weekday(t) return (date("*t", t).wday + 5) % 7 + 1 end -- 1 = Monday
local function dayName(t) return L[DAYS[weekday(t)]] end
local function short(t) local d = date("*t", t); return d.day .. " " .. L[MONTHS[d.month]]:sub(1, 3) end
local function span(e) return e.a == e.b and short(e.a) or (short(e.a) .. " - " .. short(e.b)) end

-- what the lines and cells say: text, tooltip lines
local function questText(of)
  if of.low then return GREY .. L["from level 60"] .. "|r" end
  if not of.known then return GREY .. "?|r" end
  if of.quest == "done" then return OK .. L["Done"] .. "|r" end
  if of.quest == "ready" then return WARN .. L["Turn it in"] .. "|r" end
  if of.quest == "log" then return WARN .. (of.need > 0 and string.format(L["%d of %d items"], of.have, of.need) or L["In your quest log"]) .. "|r" end
  return L["Not picked up"]
end
local function questTip(of) return function(tt)
  tt:AddLine(L["Weekly quest in Booty Bay"], 1, 0.82, 0.2)
  if of.q then tt:AddLine(L[of.q.name], 1, 1, 1); tt:AddLine(L[of.q.where], 0.85, 0.85, 0.85, true)
  else tt:AddLine(L["Pix Xizzix in Booty Bay has one \"In Demand\" quest a week: bring an item from each of three dungeon bosses."], 0.85, 0.85, 0.85, true) end
  tt:AddLine(L["Reward: an Undermine Satchel with something to sell for gold. The quest and its items are gone at the weekly reset."], 0.62, 0.60, 0.55, true)
end end
local function lockText(of, raid)
  if of.low then return GREY .. "-|r" end
  local k = W.LockOf(of, raid)
  if not k then return of.known and L["Open"] or GREY .. "?|r" end
  local all = k.of > 0 and k.of or raid.bosses
  return (k.done >= all and OK or WARN) .. string.format(L["%d of %d bosses"], k.done, all) .. "|r"
end
local function lockTip(of, raid) return function(tt)
  local k = W.LockOf(of, raid)
  tt:AddLine(L[raid.name], 1, 0.82, 0.2)
  if not k then tt:AddLine(L["No boss killed this week."], 0.85, 0.85, 0.85); return end
  for _, b in ipairs(k.dead) do tt:AddLine(b, 0.40, 0.88, 0.45) end
  tt:AddLine(string.format(L["Open again in %s"], W.Left(k.till - time())), 0.62, 0.60, 0.55)
end end
local function realTip(of) return function(tt)
  tt:AddLine(L["Tarnished Undermine Reals"], 1, 0.82, 0.2)
  tt:AddLine(string.format(L["Collected today: %d"], of.reals), 1, 1, 1)
  tt:AddLine(string.format(L["You have %d"], of.inHand), 1, 1, 1)
  tt:AddLine(L["The coins for Pix Xizzix in Booty Bay. Dungeon bosses above level 55 give one a day each; Dungeons & Raids shows which gave theirs."], 0.62, 0.60, 0.55, true)
end end
local function cdText(c)
  local left = c.ready - time()
  return left <= 0 and (OK .. L["Ready"] .. "|r") or W.Left(left)
end
W._text = { quest = questText, lock = lockText }

-- the character shown in the header (or the played one)
local function shown()
  local key = FLT.Who and FLT.Who.key or FLT.CharKey()
  local d = type(OneForAllDB) == "table" and type(OneForAllDB.chars) == "table" and OneForAllDB.chars[key]
  return key, type(d) == "table" and d or {}
end

local function createPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  local head = UI.PageHeader(panel, { placeholder = "" })
  head.box:Hide()
  local views = {}
  for i, v in ipairs({ { "month", L["Calendar"] }, { "chars", L["My characters"] } }) do
    local b = UI.GoldButton(panel, v[2], 120, 24); b:SetPoint("TOPLEFT", 12 + (i - 1) * 126, -62)
    b:SetScript("OnClick", function() state.view = v[1]; panel:Refresh() end)
    views[v[1]] = b
  end

  -- the month ---------------------------------------------------------------------------------------------------------------
  local month = CreateFrame("Frame", nil, panel); month:SetPoint("TOPLEFT", 0, 0); month:SetPoint("BOTTOMRIGHT")
  local grid = CreateFrame("Frame", nil, month); grid:SetPoint("TOPLEFT", 12, TOP); grid:SetPoint("BOTTOMRIGHT", -(SIDE_W + 20), 8)
  local title = FLT.NewFS(month, nil, "OVERLAY", "GameFontNormalLarge"); title:SetTextColor(FLT.TextC(GOLD[1], GOLD[2], GOLD[3]))
  local function turn(by)
    local t = date("*t", noon(state.year, state.month + by, 1))
    state.year, state.month, state.day = t.year, t.month, nil
    panel:Refresh()
  end
  local nextB = UI.GoldButton(month, ">", 26, 24); nextB:SetPoint("BOTTOMRIGHT", grid, "TOPRIGHT", 0, 12); nextB:SetScript("OnClick", function() turn(1) end)
  title:SetPoint("RIGHT", nextB, "LEFT", -6, 0); title:SetWidth(170); title:SetJustifyH("CENTER")
  local prevB = UI.GoldButton(month, "<", 26, 24); prevB:SetPoint("RIGHT", title, "LEFT", -6, 0); prevB:SetScript("OnClick", function() turn(-1) end)
  local today = UI.GoldButton(month, L["Today"], 70, 24); today:SetPoint("RIGHT", prevB, "LEFT", -8, 0)
  today:SetScript("OnClick", function() state.year = nil; panel:Refresh() end)
  local names, cells, bars = {}, {}, {}
  for i, n in ipairs(DAYS) do names[i] = UI.NewLine(grid, "GameFontNormalSmall", nil, DIM); names[i]:SetText(L[n]) end
  local function cell(i)
    local c = cells[i]
    if c then return c end
    c = CreateFrame("Button", nil, grid)
    c.card = UI.CardRow(c)
    c.num = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlight"); c.num:SetPoint("TOPLEFT", 6, -4)
    c.reset = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.reset:SetPoint("TOPRIGHT", -5, -5); c.reset:SetTextColor(0.40, 0.78, 0.92)
    c:SetScript("OnClick", function(self) state.day = state.day ~= self.day and self.day or nil; panel:Refresh() end)
    cells[i] = c
    return c
  end
  local function bar(i)
    local b = bars[i]
    if b then return b end
    b = CreateFrame("Frame", nil, grid); b:SetHeight(LANE - 2)
    b.bg = b:CreateTexture(nil, "ARTWORK"); b.bg:SetAllPoints()
    b.text = UI.NewLine(b, "GameFontHighlightSmall"); b.text:SetPoint("LEFT", 5, 0); b.text:SetPoint("RIGHT", -3, 0)
    bars[i] = b
    return b
  end
  local side = CreateFrame("Frame", nil, month); side:SetPoint("TOPRIGHT", 0, -62); side:SetPoint("BOTTOMRIGHT", 0, 0); side:SetWidth(SIDE_W)
  local P = FLT.Ess.NewPane(side, { noList = true, top = 0 })

  local function drawMonth()
    local now = date("*t")
    if not state.year then state.year, state.month, state.day = now.year, now.month, nil end
    local y, m = state.year, state.month
    title:SetText(L[MONTHS[m]] .. " " .. y)
    local first, count = noon(y, m, 1), date("*t", noon(y, m + 1, 0)).day
    local lead = weekday(first) - 1
    local weeks = math.ceil((lead + count) / 7)
    local gw, gh = grid:GetWidth() or 0, grid:GetHeight() or 0
    if gw < 300 then gw = 616 end
    if gh < 200 then gh = 480 end
    local cw, ch = math.floor(gw / 7), math.floor((gh - HEAD) / weeks)
    for i = 1, 7 do names[i]:ClearAllPoints(); names[i]:SetPoint("TOPLEFT", (i - 1) * cw + 6, -4); names[i]:SetWidth(cw - 8) end
    local events, weekly = W.Events(y, m), W.Weekly()
    local lanes = math.max(1, math.min(LANES, math.floor((ch - 24) / LANE)))
    for day = 1, count do
      local c, at = cell(day), lead + day - 1
      c.day = day
      c:ClearAllPoints(); c:SetPoint("TOPLEFT", at % 7 * cw, -HEAD - math.floor(at / 7) * ch); c:SetSize(cw - 3, ch - 3)
      local isToday = now.year == y and now.month == m and now.day == day
      c.num:SetText(day)
      if isToday then c.num:SetTextColor(1, 0.82, 0.2) else c.num:SetTextColor(0.85, 0.83, 0.78) end
      c.card:SetSelected(state.day == day, isToday and { 0.14, 0.11, 0.05, 0.98 } or nil)
      if isToday and state.day ~= day then c.card:SetBorder(0.80, 0.62, 0.22, 1) end
      local t = weekly and date("*t", weekly)
      local reset = t and (weekday(noon(y, m, day)) == weekday(noon(t.year, t.month, t.day)))
      c.reset:SetText(reset and L["Reset"] or "")
      c.over = 0
      c:Show()
    end
    for i = count + 1, #cells do cells[i]:Hide() end
    -- the events as bars, a piece per week, each in the first free lane
    local nb, day = 0, 86400
    for w = 0, weeks - 1 do
      local from, to = math.max(1, w * 7 - lead + 1), math.min(count, w * 7 - lead + 7)
      local busy = {}
      for _, e in ipairs(events) do
        local a = math.max(from, math.floor((e.a - first) / day + 0.5) + 1)
        local b = math.min(to, math.floor((e.b - first) / day + 0.5) + 1)
        if a <= b then
          local lane = 1
          while busy[lane] and busy[lane] >= a do lane = lane + 1 end
          if lane <= lanes then
            busy[lane] = b
            nb = nb + 1
            local f, col = bar(nb), COLOR[e.kind] or COLOR.game
            local x = (lead + a - 1) % 7
            f:ClearAllPoints(); f:SetPoint("TOPLEFT", x * cw + 2, -HEAD - w * ch - 21 - (lane - 1) * LANE)
            f:SetWidth((b - a + 1) * cw - 7); f:SetFrameLevel((grid:GetFrameLevel() or 1) + 6)
            f.bg:SetColorTexture(col[1], col[2], col[3], 0.92); f.text:SetText(e.name); f:Show()
          else for d = a, b do cells[d].over = cells[d].over + 1 end end
        end
      end
    end
    for i = nb + 1, #bars do bars[i]:Hide() end
    for d = 1, count do if cells[d].over > 0 then cells[d].reset:SetText("+" .. cells[d].over) end end
    W._events, W._bars = events, bars
    return events
  end

  local function eventRow(e, now)
    local when = e.a > now and string.format(L["in %d days"], math.floor((e.a - now) / 86400 + 0.5)) or OK .. L["now"] .. "|r"
    P.text(e.name .. "  " .. GREY .. span(e) .. "  ·  |r" .. when)
    if e.note then P.text(e.note, "GameFontHighlightSmall", DIM) end
  end
  local function drawSide(events)
    local t = date("*t")
    local now = noon(t.year, t.month, t.day)
    P.reset()
    if state.day then
      local at = noon(state.year, state.month, state.day)
      P.heading(dayName(at) .. ", " .. state.day .. " " .. L[MONTHS[state.month]])
      local any = false
      for _, e in ipairs(events) do
        if e.a <= at and e.b >= at then
          any = true
          P.text(e.name, "GameFontNormal", GOLD)
          local clock = e.from and not e.list and (e.a == at or e.b == at) and ("  ·  " .. (e.a == at and e.from or "") .. (e.b == at and e.to and (" - " .. e.to) or "")) or ""
          P.text(span(e) .. clock, "GameFontHighlightSmall", DIM)
          local text = W.Describe(e)
          if text then P.text(text, "GameFontHighlightSmall", TEXT) end
        end
      end
      if not any then P.text(L["Nothing on this day."], "GameFontHighlight", DIM) end
    end
    P.heading(L["Resets"])
    local weekly, daily = W.Weekly(), W.Daily()
    P.text(L["Weekly"] .. ":  " .. (weekly and (W.Left(weekly - time()) .. GREY .. "  ·  " .. dayName(weekly) .. " " .. date("%H:%M", weekly) .. "|r") or "?"))
    P.text(L["Daily"] .. ":  " .. (daily and (W.Left(daily - time()) .. GREY .. "  ·  " .. date("%H:%M", daily) .. "|r") or "?"))

    local key, d = shown()
    local of = W.Of(key, d)
    P.heading(string.format(L["This week: %s"], FLT.CharLabel(OneForAllDB.chars or {}, key, d) or "?"))
    P.link(L["Weekly quest"] .. ":  " .. questText(of), nil, questTip(of))
    for _, r in ipairs(W.Raids()) do P.link(L[r.name] .. ":  " .. lockText(of, r), nil, lockTip(of, r)) end
    P.link(L["Undermine Reals today"] .. ":  " .. of.reals .. GREY .. "  ·  " .. string.format(L["%d in hand"], of.inHand) .. "|r", nil, realTip(of))
    for _, c in ipairs(of.cds) do P.link(c.name .. ":  " .. cdText(c)) end

    local soon = W.Soon(45)
    if #soon > 0 then
      P.heading(L["Now and soon"])
      local fromList = false
      for i = 1, math.min(8, #soon) do eventRow(soon[i], now); fromList = fromList or soon[i].list end
      if fromList then P.text(L["Dates from players' sites, the game's own calendar names no event there."], "GameFontHighlightSmall", DIM) end
    end
    P.finish()
  end

  -- all characters ------------------------------------------------------------------------------------------------------------
  local chars = CreateFrame("Frame", nil, panel); chars:SetPoint("TOPLEFT"); chars:SetPoint("BOTTOMRIGHT")
  local cols = { { x = 0, w = 200, text = L["Character"] }, { x = 200, w = 130, text = L["Weekly quest"] } }
  local x = 330
  for _, r in ipairs(W.Raids()) do cols[#cols + 1] = { x = x, w = 128, text = L[r.name], raid = r }; x = x + 128 end
  cols[#cols + 1] = { x = x, w = 100, text = L["Reals"], reals = true }; x = x + 100
  cols[#cols + 1] = { x = x, w = 150, text = L["Cooldowns"], cds = true }
  UI.ColumnHeader(chars, cols, x + 150, TOP + 2)
  local csf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, chars, "UIPanelScrollFrameTemplate"))
  csf:SetPoint("TOPLEFT", 8, TOP - 28); csf:SetPoint("BOTTOMRIGHT", -24, 24); UI.PlaceScrollBar(csf)
  local cchild = CreateFrame("Frame", nil, csf); cchild:SetSize(x + 150, 1); csf:SetScrollChild(cchild)
  local foot = UI.NewLine(chars, "GameFontHighlightSmall", nil, DIM); foot:SetPoint("BOTTOMLEFT", 14, 6)
  foot:SetText(L["Each character is as it was when you last played it."])
  local rows = {}
  local function charRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, cchild); r:SetSize(x + 146, 36); r:SetPoint("TOPLEFT", 0, -(i - 1) * 38)
    UI.CardRow(r)
    r.cells = {}
    for k, c in ipairs(cols) do
      local b = CreateFrame("Frame", nil, r); b:SetPoint("LEFT", c.x, 0); b:SetSize(c.w, 34); b:EnableMouse(true)
      b.text = UI.NewLine(b, k == 1 and "GameFontNormal" or "GameFontHighlight"); b.text:SetPoint("LEFT", 10, 0); b.text:SetPoint("RIGHT", -2, 0)
      b:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); self.tip(GameTooltip); GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      r.cells[k] = b
    end
    rows[i] = r
    return r
  end
  local function drawChars()
    local list = FLT.Who and FLT.Who.Candidates and FLT.Who.Candidates() or {}
    for i, c in ipairs(list) do
      local r, of = charRow(i), W.Of(c.key, c.d)
      for k, col in ipairs(cols) do
        local b = r.cells[k]
        b.tip = nil
        if k == 1 then
          b.text:SetText(FLT.Ess.ClassHex(c.d.class) .. (FLT.CharLabel(OneForAllDB.chars, c.key, c.d) or "?") .. "|r  " .. GREY .. (c.d.lv or "?") .. "|r")
          b.tip = function(tt) tt:AddLine(FLT.CharLabel(OneForAllDB.chars, c.key, c.d) or "?", 1, 0.82, 0.2)
            tt:AddLine(c.mine and L["The character you are playing"] or string.format(L["Last played: %s"], FLT.Ess.Ago(c.d.seen)), 0.85, 0.85, 0.85) end
        elseif col.raid then b.text:SetText(lockText(of, col.raid)); b.tip = lockTip(of, col.raid)
        elseif col.reals then b.text:SetText(of.reals .. GREY .. " / " .. of.inHand .. "|r"); b.tip = realTip(of)
        elseif col.cds then
          local ready = 0
          for _, cd in ipairs(of.cds) do if cd.ready <= time() then ready = ready + 1 end end
          b.text:SetText(#of.cds == 0 and GREY .. "-|r" or #of.cds == 1 and cdText(of.cds[1]) or string.format(L["%d of %d ready"], ready, #of.cds))
          b.tip = #of.cds > 0 and function(tt)
            tt:AddLine(L["Cooldowns"], 1, 0.82, 0.2)
            for _, cd in ipairs(of.cds) do tt:AddDoubleLine(cd.name, cdText(cd), 1, 1, 1, 1, 1, 1) end
          end or nil
        else b.text:SetText(questText(of)); b.tip = questTip(of) end
      end
      r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    cchild:SetHeight(math.max(1, #list * 38))
    W._rows = rows
  end

  function panel:Refresh()
    head:Set(ICON, L["Calendar"], L["Events, resets and what your characters have already done this week."])
    for k, b in pairs(views) do b:SetActive(k == state.view) end
    month:SetShown(state.view == "month"); chars:SetShown(state.view == "chars")
    if state.view == "month" then drawSide(drawMonth()) else drawChars() end
  end
  local due = false
  local function changed()
    if due or not panel:IsVisible() then return end
    due = true
    C_Timer.After(0.3, function() due = false; if panel:IsVisible() then FLT.SafeCall("Calendar", panel.Refresh, panel) end end)
  end
  panel:SetScript("OnShow", function(self)
    -- (the game sends its events and raid locks when asked: the page is drawn again when they come)
    if C_Calendar and C_Calendar.OpenCalendar then pcall(C_Calendar.OpenCalendar) end
    W.AskRaids()
    FLT.SafeCall("Week", W.Save)
    self:Refresh()
  end)
  W.OnChange(changed)
  if FLT.Who and FLT.Who.OnChange then FLT.Who.OnChange(changed) end
  grid:SetScript("OnSizeChanged", changed)
  local ev = CreateFrame("Frame"); pcall(ev.RegisterEvent, ev, "CALENDAR_UPDATE_EVENT_LIST"); ev:SetScript("OnEvent", changed)
  W._panel = panel
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "esscal", glyph = ICON, label = N"Calendar", order = 7, tabWidth = 100, create = createPanel })
