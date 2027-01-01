-- Essential: the PvP tab. Three columns as on Professions (user 2027-01-01: "3 sidebars one after the other"): the side list with the
-- kinds - who killed you (red: ganking you now), whom you killed, your friends and guild members with what they share, who killed
-- them (reported by others); the names of the chosen kind; the player: totals, every fight with when, where and both levels (a click
-- shows the place on the map), what others reported; or the settings.
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local B = FLT.Ess.PvP
local C = FLT.Ess.COLORS

local RED, GREEN, ORANGE, BLUE = { 1, 0.32, 0.26 }, { 0.40, 0.82, 0.40 }, { 0.95, 0.62, 0.25 }, { 0.45, 0.72, 1 }
local ICON = "Interface\\Icons\\INV_BannerPVP_02"
local state = { text = "" }
local panel, P
B._state = state

local GROUPS = {
  { key = "lost", label = N"Killed you", icon = "Interface\\Icons\\Spell_Shadow_DeathScream" },
  { key = "won", label = N"You killed", icon = "Interface\\Icons\\INV_Sword_04" },
  { key = "mates", label = N"Friends and guild", icon = "Interface\\Icons\\Ability_Warrior_BattleShout" },
  { key = "heard", label = N"Who killed them", icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
}
-- the reports as rows of the list: { id = "r:" .. key, h = report }
local function heardRows(text)
  local out = {}
  for key, h in pairs(B.DB().heard) do
    local hit = text == "" or key:gsub("%-", " "):lower():find(text, 1, true)
    if not hit then for v in pairs(h.by) do if v:lower():find(text, 1, true) then hit = true; break end end end
    if hit then out[#out + 1] = { id = "r:" .. key, key = key, h = h } end
  end
  table.sort(out, function(a, b) if a.h.last ~= b.h.last then return a.h.last > b.h.last end return a.id < b.id end)
  return out
end
-- friends and guild members: { id = "m:" .. name, r = row of B.Mates.List }
local function mateRows(text)
  local out = B.Mates.List(text)
  for i, r in ipairs(out) do out[i] = { id = "m:" .. r.name, r = r } end
  return out
end

local function levels(e)
  local a, b = e.lv and tostring(e.lv) or "??", e.my and tostring(e.my) or "??"
  return e.kind == "k" and string.format(L["they %s, you %s"], a, b) or string.format(L["you %s, they %s"], b, a)
end
local function stamp(t) return date("%d.%m.%Y %H:%M", t) end

local function reports(h)
  local list, all = B.Share.Reports(h)
  if not list then return end
  P.heading(L["Reported by others"])
  P.text(string.format(all == 1 and L["%d kill, told by friends and guild members. Not counted in your book."] or L["%d kills, told by friends and guild members. Not counted in your book."], all),
    "GameFontHighlightSmall", C.GREY)
  for _, r in ipairs(list) do
    P.link(string.format(L["killed %s %dx, last %s"], r.victim, #r.times, FLT.Ess.Ago(r.times[1])), nil, function(tt)
      for _, t in ipairs(r.times) do tt:AddLine(stamp(t) .. (h.z and h.z[t] and ("  ·  " .. h.z[t]) or ""), 0.9, 0.9, 0.9) end
    end)
  end
end

local function renderPlayer(id)
  local p = B.DB().people[id]
  if not p then return false end
  local now = time()
  local live = B.Ganking(p, now)
  P.title(B.Label(p), (p.lv and string.format(L["Level %d"], p.lv) or L["Level ??"]) .. " " .. FLT.Ess.ClassName(p.c)
    .. (p.gu and ("  ·  <" .. p.gu .. ">") or ""))
  P.stats({ { L["Killed you"], "|cffff5242" .. (p.lost or 0) .. "|r" }, { L["You killed"], "|cff66d166" .. (p.won or 0) .. "|r" },
    { L["Last fight"], p.last and FLT.Ess.Ago(p.last) or "-" } })
  if p.gk then
    P.heading(live and L["Ganking you"] or L["Ganked you"])
    P.text(string.format(L["%d kills or more within 10 minutes, last on %s."], B.GANK_KILLS, stamp(p.gk)), nil, RED)
  end
  P.heading(L["Fights"])
  if #p.log == 0 then P.text(L["Only the totals are known."], nil, C.GREY) end
  for _, text in ipairs(p.log) do
    local e = B.Event(text)
    local c = e.kind == "k" and "|cffff5242" or "|cff66d166"
    local what = e.kind == "k" and L["Killed you"] or L["You killed"]
    local where = e.sub and e.zone and e.sub ~= e.zone and (e.sub .. ", " .. e.zone) or e.zone or L["Unknown place"]
    local go = e.mapID and e.x and e.y and function()
      FLT:ShowOnMap({ mapID = e.mapID, x = e.x, y = e.y, label = B.Label(p, true), zone = e.zone })
    end or nil
    P.link(c .. what .. "|r  |cffd8d0c0" .. stamp(e.t) .. "  ·  " .. where .. "  ·  " .. levels(e) .. "|r", go, function(tt)
      tt:AddLine(where, 1, 0.82, 0.2)
      if e.x then tt:AddLine(string.format("%.1f, %.1f", e.x, e.y), 0.9, 0.9, 0.9) end
      local me = e.me and B.DB().chars[e.me]
      if me then tt:AddLine(string.format(L["Your character: %s"], me), 0.9, 0.9, 0.9) end
      if e.flag == "p" then tt:AddLine(L["The killing blow was a pet's."], 0.7, 0.7, 0.7) end
      if e.flag == "?" then tt:AddLine(L["The killing blow was a pet's; its owner is a guess."], 0.7, 0.7, 0.7) end
      if go then tt:AddLine(L["Click: show on the map."], 0.6, 0.6, 0.6) end
    end)
  end
  local known = (p.lost or 0) + (p.won or 0)
  if known > #p.log and #p.log > 0 then
    P.text(string.format(L["The newest %d of %d fights; the totals count all."], #p.log, known), "GameFontHighlightSmall", C.GREY)
  end
  reports(B.Share.About(p.name))
  P.heading(L["This player"])
  if (p.lost or 0) > 0 then P.link(L["Killer card"], nil, nil, L["Show"], function() B.Killer.Show(p, id) end) end
  P.link(L["Forget this player"], nil, nil, L["Remove"], function()
    UI.Confirm(string.format(L["Remove %s with all fights from your book?"], B.Label(p)), function()
      B.Remove(id, true); state.sel = nil; B.Changed()
    end)
  end)
  P.finish()
  return true
end

local function renderReport(key)
  local h = B.DB().heard[key]
  if not h then return false end
  P.title(FLT.Ess.ClassHex(h.c) .. key:gsub("%-", " ", 1) .. "|r",
    (h.lv and string.format(L["Level %d"], h.lv) or L["Level ??"]) .. " " .. FLT.Ess.ClassName(h.c))
  P.text(L["Not in your own book: you had no fight with this player, so there is no warning either."], nil, C.GREY)
  reports(h)
  P.finish()
  return true
end

-- somebody of the guild or a friend: who killed them, whom they killed
local function idOf(name) -- the entry of my own book with this full name
  for id, p in pairs(B.DB().people) do if B.SameName(p.name, name) then return id end end
end
local function renderMate(name)
  local r
  for _, x in ipairs(B.Mates.List()) do if x.name == name then r = x; break end end
  if not r then return false end
  local kind, m = B.Mates.Kind(name, r.m), r.m
  local has = m and (m.ess and L["has Essentials Forever"] or m.bk and L["has the Revenge Book"])
  P.title(FLT.Ess.ClassHex(B.Share.ClassOf(name)) .. name .. "|r", (kind == "friend" and L["Friend"] or L["Guild member"]) .. (has and ("  ·  " .. has) or ""))
  P.stats({ { L["Was killed"], "|cffff5242" .. r.lost .. "|r" }, { L["Killed"], "|cff66d166" .. r.won .. "|r" },
    { L["Last fight"], r.last > 0 and FLT.Ess.Ago(r.last) or "-" } })
  local function line(who, class, level, times, zones)
    local id = idOf(who)
    P.link(string.format("%s%s|r  |cffd8d0c0%s%dx, last %s|r", FLT.Ess.ClassHex(class), who, level and (string.format(L["Level %d"], level) .. "  ·  ") or "",
      #times, FLT.Ess.Ago(times[1])), id and function() state.sel, state.group = id, nil; panel:Refresh() end or nil, function(tt)
      for _, t in ipairs(times) do tt:AddLine(stamp(t) .. (zones and zones[t] and ("  ·  " .. zones[t]) or ""), 0.9, 0.9, 0.9) end
      if id then tt:AddLine(L["Also in your book. Click: show."], 1, 0.82, 0.2) end
    end)
  end
  P.heading(L["Killed by"])
  if #r.by == 0 then P.text(L["Nothing told yet."], nil, C.GREY) end
  for _, x in ipairs(r.by) do line((x.key:gsub("%-", " ", 1)), x.h.c, x.h.lv, x.times, x.h.z) end
  P.heading(L["They killed"])
  local kills = B.Mates.Kills(m)
  for _, x in ipairs(kills) do line(x.name, x.k.c, x.k.lv, x.k.t) end
  if not (m and m.ess) then P.text(L["The Revenge Book only tells of kills of a guild member's or friend's killer. With Essentials Forever all their kills are listed here."], "GameFontHighlightSmall", C.GREY)
  elseif #kills == 0 then P.text(L["Nothing told yet."], nil, C.GREY) end
  P.finish()
  return true
end

local SETTINGS = {
  { "killer", N"Killer card", N"A window about the player who killed you in the open world: level, race, guild, honor rank, health left, killing blow and your score." },
  { "alert", N"Warn me", N"A line on the screen when you point at, target or focus a player from your book." },
  { "sound", N"Sound", N"Play a sound with the warning.", "alert" },
  { "bg", N"Also in battlegrounds", N"Warnings about players from your book inside a battleground.", "alert" },
  { "lineup", N"Battleground line-up", N"A small window with the enemies from your book and the teammates from your Roster." },
  { "receive", N"See the fights of others", N"Shows what guild members and friends with the Revenge Book or Essentials Forever share." },
  { "share", N"Share mine", N"Guild members and friends see who killed you and whom you killed, when, and their level. Never where you are. Off: nothing is sent, so they are not asked for theirs either." },
  { "friends", N"Also with friends", N"Friends from your friend list and Battle.net, not only the guild." },
}
local function renderSettings()
  local s = B.Settings()
  P.title(L["Settings"], L["Only fights in the open world are written down: no battlegrounds, arenas or duels."])
  local nf, ng = 0, 0
  for name, m in pairs(B.DB().mates) do if B.Mates.Kind(name, m) == "friend" then nf = nf + 1 else ng = ng + 1 end end
  P.heading(L["Friends and guild"])
  P.text(string.format(L["Heard from so far: %d guild members, %d friends. They need the Revenge Book or Essentials Forever, and you both have to be online at the same time once."], ng, nf), nil, C.WHITE)
  P.heading(L["Settings"])
  for _, o in ipairs(SETTINGS) do
    local key = o[1]
    local usable = not o[4] or s[o[4]]
    P.link((usable and "" or "|cff808080") .. L[o[2]] .. (usable and "" or "|r"), nil, function(tt)
      tt:AddLine(L[o[2]], 1, 0.82, 0.2); tt:AddLine(L[o[3]], 0.9, 0.9, 0.9, true)
    end, s[key] and L["On"] or L["Off"], function()
      s[key] = not s[key]
      if key == "lineup" then B.Lineup.Check(); B.Lineup.Draw() end
      panel:Refresh()
    end, o[4] and 16 or 0)
    P.text(L[o[3]], "GameFontHighlightSmall", C.GREY)
  end
  P.finish()
end

local function createPanel(parent)
  panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent)
  -- the side list from the top and the head beside it (as Statistics); its entries are the kinds, the names in the middle column
  UI.TitleBand(panel)
  local nav, ny = UI.SideNav(panel, -74)
  local navBtn = {}
  for _, g in ipairs(GROUPS) do
    local b; b, ny = UI.NavEntry(nav, ny, L[g.label], g.icon)
    UI.NavCount(b)
    b:SetScript("OnClick", function() state.group, state.settings, state.sel = g.key, nil, nil; panel:Refresh() end)
    navBtn[g.key] = b
  end
  local body = UI.NavBody(panel, nav)
  local head = UI.PageHeader(body, { x = 0, y = 0, right = 46, placeholder = L["Name, class, guild, zone..."],
    onSearch = function(t) state.text = t or ""; if P then panel:Refresh() end end })
  panel.box = head.box

  local sortBtn = UI.GoldButton(body, "", 130, 22, nil, 11); sortBtn:SetPoint("TOPLEFT", 8, -62)
  sortBtn:SetScript("OnClick", function() state.sort = state.sort ~= "most" and "most" or nil; panel:Refresh() end)
  local setBtn = UI.GoldButton(body, L["Settings"], 100, 22, nil, 11); setBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
  setBtn:SetScript("OnClick", function() state.settings = not state.settings; panel:Refresh() end)
  local info = UI.NewLine(body, nil, nil, C.GREY); info:SetPoint("LEFT", setBtn, "RIGHT", 12, 0)

  P = FLT.Ess.NewPane(body, { top = -92, listW = 250, fold = true, onRow = function(r) state.settings = nil; state.sel = r.key; panel:Refresh() end })
  P.showBar(false)

  local function playerRow(x, field)
    local p = x.p
    P.fold.add(FLT.Ess.FOLD_ROW, function(r)
      r.key = x.id
      r.name:SetText(B.Label(p)); r.name:SetTextColor(FLT.TextC(1, 1, 1))
      r.tag:Set(string.format("%dx", p[field] or 0), field == "lost" and RED or GREEN, 0.22)
      if x.live then r.state:Set(L["ganking"], RED, 0.30) elseif field == "lost" and p.gk then r.state:Set(L["ganked you"], ORANGE, 0.20)
      else r.state:Set(nil) end
      if field == "lost" and p.gk then
        local c = x.live and RED or ORANGE
        r.bar:SetColorTexture(FLT.SkinC(c[1], c[2], c[3], 1))
      end
      r.bar:SetShown(field == "lost" and p.gk ~= nil)
      r.sub:SetText((p.lv and string.format(L["Level %d"], p.lv) or L["Level ??"]) .. "  ·  " .. FLT.Ess.Ago(x.at > 0 and x.at or nil))
      r.sub:SetTextColor(FLT.TextC(0.66, 0.64, 0.60))
      r:Indent(14)
    end, 14)
  end
  local function heardRow(x)
    P.fold.add(FLT.Ess.FOLD_ROW, function(r)
      local _, all = B.Share.Reports(x.h)
      r.key = x.id
      r.name:SetText(FLT.Ess.ClassHex(x.h.c) .. x.key:gsub("%-", " ", 1) .. "|r"); r.name:SetTextColor(FLT.TextC(1, 1, 1))
      r.tag:Set(string.format("%dx", all), ORANGE, 0.20); r.state:Set(nil); r.bar:Hide()
      r.sub:SetText((x.h.lv and string.format(L["Level %d"], x.h.lv) or L["Level ??"]) .. "  ·  " .. FLT.Ess.Ago(x.h.last))
      r.sub:SetTextColor(FLT.TextC(0.66, 0.64, 0.60))
      r:Indent(14)
    end, 14)
  end

  local function mateRow(x)
    P.fold.add(FLT.Ess.FOLD_ROW, function(r)
      r.key = x.id
      r.name:SetText(FLT.Ess.ClassHex(B.Share.ClassOf(x.r.name)) .. x.r.name .. "|r"); r.name:SetTextColor(FLT.TextC(1, 1, 1))
      local friend = B.Mates.Kind(x.r.name, x.r.m) == "friend"
      r.tag:Set(friend and L["friend"] or L["guild"], friend and BLUE or GREEN, 0.20); r.state:Set(nil); r.bar:Hide()
      r.sub:SetText(string.format(L["was killed %d  ·  killed %d"], x.r.lost, x.r.won) .. (x.r.last > 0 and ("  ·  " .. FLT.Ess.Ago(x.r.last)) or ""))
      r.sub:SetTextColor(FLT.TextC(0.66, 0.64, 0.60))
      r:Indent(14)
    end, 14)
  end
  local ROW = { heard = heardRow, mates = mateRow }

  function panel:Refresh()
    head:Set(ICON, L["PvP"], L["Who killed you and whom you killed in the open world. Battlegrounds, arenas and duels are left out."])
    sortBtn:SetLabel(state.sort == "most" and L["Sort: most kills"] or L["Sort: last fight"])
    setBtn:SetActive(state.settings and true or false)
    local tot = B.DB().tot
    info:SetText(string.format(L["%d players  ·  killed you %d times  ·  you killed %d"], B.Count(), tot.lost or 0, tot.won or 0))
    -- every kind's names (for the counts); the chosen kind: as picked, else the one with the player asked for (state.group nil:
    -- B.Open, a click on a name in a friend's list), else the first with names; the search moves to a kind that has hits
    local of, has = {}, nil
    for _, g in ipairs(GROUPS) do
      local rows = g.key == "heard" and heardRows(state.text) or g.key == "mates" and mateRows(state.text) or B.List(g.key, state.text, state.sort)
      of[g.key] = rows
      navBtn[g.key].count:SetText(#rows > 0 and tostring(#rows) or "")
      if not has and state.sel then for _, x in ipairs(rows) do if x.id == state.sel then has = g.key; break end end end
    end
    local group = state.group
    if not group or (#of[group] == 0 and state.text ~= "") then
      group = has or group
      if not group or #of[group] == 0 then for _, g in ipairs(GROUPS) do if #of[g.key] > 0 then group = g.key; break end end end
    end
    group = group or "lost"; state.group = group
    for k, b in pairs(navBtn) do b:SetActive(k == group) end
    local F, valid = P.fold, false
    F.clear()
    for _, x in ipairs(of[group]) do
      if x.id == state.sel then valid = true end
      if ROW[group] then ROW[group](x) else playerRow(x, group) end
    end
    P.empty:SetText(state.text ~= "" and L["Nothing matches the search."] or group == "mates" and L["Nobody yet. Guild members and friends with the Revenge Book or Essentials Forever show up here."]
      or group == "heard" and L["Nothing told yet."] or L["Nobody yet. Players who kill you in the open world, and those you kill, are listed here."])
    if not valid then state.sel = of[group][1] and of[group][1].id end
    P.selected = not state.settings and state.sel or nil
    F.show()
    P.reset()
    if state.settings then return renderSettings() end
    local id = state.sel
    if id and id:sub(1, 2) == "r:" then if renderReport(id:sub(3)) then return end
    elseif id and id:sub(1, 2) == "m:" then if renderMate(id:sub(3)) then return end elseif id and renderPlayer(id) then return end
    P.finish()
  end
  panel:SetScript("OnShow", function(self) self:Refresh() end)
  local due = false
  B.OnChange(function()
    if due or not panel:IsVisible() then return end
    due = true
    C_Timer.After(0.5, function() due = false; if panel:IsVisible() then panel:Refresh() end end)
  end)
  B._panel, B._pane, B._nav = panel, P, navBtn
  panel:Hide()
  return panel
end

UI.RegisterPanel({ key = "esspvp", glyph = ICON, label = N"PvP", order = 16, tabWidth = 80, create = createPanel })

-- /ess pvp [name]; id: that player
function B.Open(id)
  FLT:OpenPanel("esspvp")
  if not B._panel then return end
  if id and B.DB().people[id] then state.settings, state.sel, state.group = nil, id, nil; B._panel:Refresh() end
end
function B.Slash(rest)
  rest = (rest or ""):lower()
  B.Open()
  if rest ~= "" and B._panel then B._panel.box:SetText(rest) end
end
