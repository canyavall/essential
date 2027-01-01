-- Essential: Statistics for a dungeon or raid (button in its page band, Dungeons & Raids). Everything comes from the runs
-- OneForAll's run tracker already keeps (OneForAllCharDB.runs, UI/RunTracker.lua): runs entered and completed, best and
-- average time, each boss's kills, what you looted (c.items, every item with its count). Loot is put under a boss when
-- only that boss drops it in the dungeon data; anything else is listed as "other loot".
-- shortcut: this character's runs only, and the tracker keeps its last 100 runs; an account-wide view needs the
-- runs of the other characters saved somewhere.
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local C = FLT.Ess.COLORS

local DS = {}
FLT.Ess.DungeonStats = DS

local function lootId(it) return type(it) == "table" and (it.id or it[1]) or nil end

-- the numbers of dungeon d: { runs, done, best, avg, gold, deaths, last, bosses = { { name, kills, avg } },
-- items = { { id, n, boss } } sorted by count }
function DS.Stats(d)
  local RT = FLT.RunTracker
  local s = { runs = 0, done = 0, gold = 0, deaths = 0, bosses = {}, items = {} }
  if not (RT and d) then return s end
  local kills, killT, items = {}, {}, {}
  for _, c in ipairs(RT.Runs() or {}) do
    if c.key == d.key then
      s.runs = s.runs + 1
      if c.done then s.done = s.done + 1 end
      s.gold, s.deaths = s.gold + (c.gold or 0), s.deaths + (c.deaths or 0)
      if c.t0 and (not s.last or c.t0 > s.last) then s.last = c.t0 end
      for name, t in pairs(type(c.kills) == "table" and c.kills or {}) do
        kills[name] = (kills[name] or 0) + 1
        if type(t) == "number" and t > 0 then killT[name] = (killT[name] or 0) + t end
      end
      if type(c.items) == "table" then
        for id, n in pairs(c.items) do items[id] = (items[id] or 0) + n end
      else -- runs from before the item counts: the kept loot list
        for _, id in ipairs(c.loot or {}) do items[id] = (items[id] or 0) + 1 end
      end
    end
  end
  s.best, s.avg = RT.Stats(d.key)
  -- items only one boss drops -> that boss
  local only = {}
  for _, b in ipairs(d.bosses or {}) do
    local n = kills[b.name] or 0
    s.bosses[#s.bosses + 1] = { name = b.name, kills = n, avg = n > 0 and killT[b.name] and killT[b.name] / n or nil }
    for _, it in ipairs(b.loot or {}) do
      local id = lootId(it)
      if id then only[id] = (only[id] == nil or only[id] == b.name) and b.name or false end
    end
  end
  for id, n in pairs(items) do s.items[#s.items + 1] = { id = id, n = n, boss = only[id] or nil } end
  table.sort(s.items, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
  return s
end

local function itemName(d, id)
  for _, b in ipairs(d.bosses or {}) do
    for _, it in ipairs(b.loot or {}) do if lootId(it) == id and type(it) == "table" and it[2] then return it[2] end end
  end
  return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
end
local function clock(sec) return sec and FLT.RunTracker.Clock(sec) or "-" end
local function money(c) return FLT.Ess.Money(c) end -- (core: also with the Auction module off)

-- the overlay: list left (Overview + every boss), numbers right
local function build(ov, getDungeon)
  local state = { sel = "all" }
  local P
  local function render()
    local d = getDungeon()
    local s = DS.Stats(d)
    P.reset()
    if not d then P.finish(); return end
    if state.sel == "all" then
      P.title(FLT.DungeonName and FLT.DungeonName(d.name) or d.name,
        s.last and string.format(L["Last run: %s"], date("%d.%m.%Y %H:%M", s.last)) or L["This character's runs"])
      if s.runs == 0 then P.text(L["No runs recorded here yet on this character."], nil, C.GREY); P.finish(); return end
      P.stats({ { L["Runs"], tostring(s.runs) }, { L["Completed"], tostring(s.done) }, { L["Best time"], clock(s.best) },
        { L["Average"], clock(s.avg) }, { L["Gold looted"], money(s.gold) }, { L["Deaths"], tostring(s.deaths) } })
      P.heading(L["Bosses killed"])
      for _, b in ipairs(s.bosses) do
        P.text(string.format("%d x  %s", b.kills, FLT.Name and FLT.Name(b.name) or b.name), nil, b.kills > 0 and C.WHITE or C.GREY)
      end
      P.heading(L["Items looted"])
      if #s.items == 0 then P.text(L["Nothing looted yet."], nil, C.GREY) end
      for _, it in ipairs(s.items) do
        P.link(string.format("%d x  %s", it.n, itemName(d, it.id)) .. (it.boss and ("  |cff9a968c" .. (FLT.Name and FLT.Name(it.boss) or it.boss) .. "|r") or ""),
          nil, function(tt) if tt.SetItemByID then tt:SetItemByID(it.id) end end)
      end
    else
      local b
      for _, x in ipairs(s.bosses) do if x.name == state.sel then b = x end end
      if not b then P.finish(); return end
      P.title(FLT.Name and FLT.Name(b.name) or b.name, FLT.DungeonName and FLT.DungeonName(d.name) or d.name)
      P.stats({ { L["Killed"], string.format("%d / %d", b.kills, s.runs) }, { L["Dies after"], b.avg and clock(b.avg) or "-" } })
      P.heading(L["Its loot you got"])
      local any = false
      for _, it in ipairs(s.items) do
        if it.boss == b.name then
          any = true
          P.link(string.format("%d x  %s", it.n, itemName(d, it.id)), nil, function(tt) if tt.SetItemByID then tt:SetItemByID(it.id) end end)
        end
      end
      if not any then P.text(L["None of its items yet."], nil, C.GREY) end
    end
    P.finish()
  end
  P = FLT.Ess.NewPane(ov, { top = -10, listW = 240, rowH = 38, onRow = function(r) state.sel = r.key; P.markSelected(r.key); render() end })
  function ov:Refresh()
    local d = getDungeon()
    local s = DS.Stats(d)
    local r = P.row(1); r.key = "all"
    r.name:SetText(L["Overview"]); r.sub:SetText(string.format(L["%d runs  ·  %d completed"], s.runs, s.done))
    local n, found = 1, state.sel == "all"
    for _, b in ipairs(s.bosses) do
      n = n + 1
      local row = P.row(n); row.key = b.name
      if b.name == state.sel then found = true end
      row.name:SetText(FLT.Name and FLT.Name(b.name) or b.name)
      row.sub:SetText(string.format(L["killed %d"], b.kills))
    end
    P.endRows(n)
    if not found then state.sel = "all" end
    P.markSelected(state.sel)
    render()
  end
end

-- A head button of the dungeon page's band that lays a view over the page (Statistics, "Worth it?"): build(ov, getDungeon) fills the
-- frame and gives it ov:Refresh(). One view at a time; the other head buttons (Map, Bosses & Loot, Quests, back, < >) close it.
-- Returns the button and a function that clicks it and returns the view.
local heads, shownOf = {}, {} -- { [button] = close }, { [button] = is its view open }
function FLT.Ess.HeadOverlayShown()
  for _, shown in pairs(shownOf) do if shown() then return true end end
  return false
end
function FLT.Ess.HeadOverlay(band, getDungeon, label, icon, build)
  local detail = band:GetParent()
  local btn = band.headButton(label, icon) -- (UI/Dungeons.lua: made and placed like the page's own)
  local ov
  local function close() if ov and ov:IsShown() then ov:Hide(); btn:SetActive(false); band.paintHeads() end end
  btn:SetScript("OnClick", function()
    if not ov then
      ov = CreateFrame("Frame", nil, detail)
      ov:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 0, -6); ov:SetPoint("BOTTOMRIGHT", detail, "BOTTOMRIGHT", -8, 6)
      ov:SetFrameLevel((band:GetFrameLevel() or 0) + 20)
      ov:EnableMouse(true) -- the page under it stays unclickable while the view shows
      local bg = ov:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(FLT.SkinC(0.045, 0.045, 0.058, 1))
      build(ov, getDungeon)
      ov:SetScript("OnShow", function(self) self:Refresh() end)
      ov:Hide()
      -- a dungeon, boss or quest opened from elsewhere (search, map): that page, not this view over it
      if UI.OpenDungeon and hooksecurefunc then hooksecurefunc(UI, "OpenDungeon", close) end
    end
    for b, shut in pairs(heads) do if b ~= btn then shut() end end
    ov:SetShown(not ov:IsShown())
    btn:SetActive(ov:IsShown()); band.paintHeads()
  end)
  heads[btn] = close
  shownOf[btn] = function() return ov and ov:IsShown() end
  local function hookButtons(f)
    for _, ch in ipairs({ f:GetChildren() }) do
      if not heads[ch] then
        if ch.IsObjectType and ch:IsObjectType("Button") then ch:HookScript("OnClick", close) else hookButtons(ch) end
      end
    end
  end
  hookButtons(band)
  return btn, function() btn:GetScript("OnClick")(btn); return ov end
end

-- UI/Dungeons.lua calls this once with the dungeon page's band and a getter for the dungeon shown
function FLT.Ess.DungeonStatsButton(band, getDungeon)
  local btn, open = FLT.Ess.HeadOverlay(band, getDungeon, L["Statistics"], "Interface\\Icons\\INV_Misc_Spyglass_03", build)
  DS._open = open -- tests
  return btn
end
