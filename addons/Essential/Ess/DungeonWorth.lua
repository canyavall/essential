-- Essential: "Worth it?" for a dungeon or raid (button in its page band beside Statistics; user 2026-12-24: "one new view by dungeon
-- where I can see what is worth for me, reputation, items, or quests"). Four pages: Overview, Items, Quests, Reputation.
--   items: loot that is an upgrade (Gear Value, UI/GearValue.lua) or on the wishlist, best first, with boss and drop chance
--   quests: the dungeon's quests you can still do, with their upgrades and reputation
--   reputation: per quest from QuestieDB Forever, per kill from Classic (Data/DungeonRep.lua), and what your own runs brought: the
--   standings when you enter against those when you leave, kept with the run (c.rep) - Forever's new dungeons are in no database
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local C = FLT.Ess.COLORS

local W = { EXALTED = 8, SHOWN = 5 }
FLT.Ess.DungeonWorth = W

-- Barrow Deeps, the raid of 9 December 2026: The Watchers, 700 per boss for these five, normal enemies only up to Friendly (Wowhead's
-- reputation guide, 14 December 2026; 770 for humans); the other three bosses' amounts are not known
local GUIDE = { barrow = { faction = 2819, names = { ["Chillhowl"] = 700, ["Elder Tangleclaw"] = 700, ["Amethrax"] = 700,
  ["Khalith the Dreadspinner"] = 700, ["Well of Sorrow"] = 700 } } }
-- the cities' reputation: most quests give some of it, so it is listed last
local CITY = { [47] = true, [54] = true, [69] = true, [72] = true, [68] = true, [76] = true, [81] = true, [530] = true }
local NAMES = { [21] = "Booty Bay", [47] = "Ironforge", [54] = "Gnomeregan Exiles", [59] = "Thorium Brotherhood", [68] = "Undercity",
  [69] = "Darnassus", [72] = "Stormwind", [76] = "Orgrimmar", [81] = "Thunder Bluff", [87] = "Bloodsail Buccaneers", [349] = "Ravenholdt",
  [369] = "Gadgetzan", [470] = "Ratchet", [529] = "Argent Dawn", [530] = "Darkspear Trolls", [576] = "Timbermaw Hold", [577] = "Everlook",
  [609] = "Cenarion Circle", [749] = "Hydraxian Waterlords", [809] = "Shen'dralar", [2740] = "Kirin Tor", [2787] = "Earthen Ring",
  [2819] = "The Watchers", [2827] = "Powderfuse" }

local function name(s) return FLT.Name and FLT.Name(s) or s end
local function bossName(b) return type(b) == "table" and b.name or tostring(b) end

-- items ---------------------------------------------------------------------------------------------------------------------
-- is the item better than what you wear? -> kind ("up" / "new" or nil), gain in %, true when the client has not loaded it yet
local function judge(id)
  local pending
  if C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
    pending = true
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  end
  local GV = FLT.GearValue
  if not (GV and GV.Change) then return nil, nil, pending end
  local ok, kind, pct = pcall(GV.Change, id)
  if ok and (kind == "up" or kind == "new") then return kind, pct, pending end
  return nil, nil, pending
end
local function better(a, b)
  if (a.pct or -1) ~= (b.pct or -1) then return (a.pct or -1) > (b.pct or -1) end
  return a.id < b.id
end
-- { { id, name, kind, pct, wish, from = { { boss, chance } } } } best first; and how many are not loaded yet
function W.Items(d)
  local out, seen, pending = {}, {}, 0
  local function add(rec, boss)
    local id = type(rec) == "table" and (rec.id or rec[1])
    if not id then return end
    local e = seen[id]
    if e == nil then
      local kind, pct, wait = judge(id)
      if wait then pending = pending + 1 end
      local wish = FLT.IsOnWishlist and FLT.IsOnWishlist(id) and true or false
      e = (kind or wish) and { id = id, name = rec.name or rec[2], q = tonumber(rec.quality or rec[4]), kind = kind, pct = pct, wish = wish, from = {} } or false
      seen[id] = e
      if e then out[#out + 1] = e end
    end
    if e then
      local chance = FLT.GetDropChance and FLT.GetDropChance(d.name, boss and bossName(boss) or "Trash", id)
      e.from[#e.from + 1] = { boss = boss and bossName(boss) or nil, chance = tonumber(chance) }
    end
  end
  for _, b in ipairs(d.bosses or {}) do
    if type(b) == "table" and (not FLT.BossForMe or FLT.BossForMe(b)) then for _, it in ipairs(b.loot or {}) do add(it, b) end end
  end
  for _, it in ipairs(d.trashLoot or {}) do add(it) end
  table.sort(out, better)
  return out, pending
end

-- quests --------------------------------------------------------------------------------------------------------------------
-- gear rewards per quest (Data/QuestRewards.lua "itemID,level,quest[/quest],name"), read on the first look
local gear
local function rewards(qid)
  if not gear then
    gear = {}
    for id, quests, nm in ((FLT.QUEST_REWARDS and FLT.QUEST_REWARDS.items) or ""):gmatch("(%d+),%d*,([%d/]+),([^\n]*)") do
      for q in quests:gmatch("%d+") do
        q = tonumber(q); gear[q] = gear[q] or {}
        local t = gear[q]; t[#t + 1] = { id = tonumber(id), name = nm }
      end
    end
  end
  return gear[qid] or {}
end
local questRep
local function repOf(qid)
  if not questRep then
    questRep = {}
    for q, list in ((FLT.DUNGEON_REP and FLT.DUNGEON_REP.quests) or ""):gmatch("(%d+)=([^\n]*)") do
      local t = {}
      for f, n in list:gmatch("(%d+):(%-?[%d.]+)") do t[#t + 1] = { f = tonumber(f), n = tonumber(n) } end
      questRep[tonumber(q)] = t
    end
  end
  return questRep[qid] or {}
end
local ORDER = { ready = 1, inlog = 2, available = 3, chain = 4, unavailable = 5 }
local STATUS = { ready = L["Ready to turn in"], inlog = L["In log"], available = L["Available"], chain = L["Chain"] }
-- { { q, status, up = best upgrade among its rewards, items, rep } }: open ones first, then those you need more levels for; and pending
function W.Quests(d)
  local H = UI.DungeonHelpers
  local out, pending = {}, 0
  if not (H and H.getDungeonQuestStatus) then return out, pending end
  for _, q in ipairs(d.quests or {}) do
    local st = H.getDungeonQuestStatus(d, q)
    local level
    if st == "unavailable" and H.getUnavailableReason then
      local why, need = H.getUnavailableReason(q)
      if why == "level" then level = need end
    end
    if ORDER[st] and (st ~= "unavailable" or level) then
      local e = { q = q, status = st, level = level, rep = repOf(q.id), items = {} }
      for _, it in ipairs(rewards(q.id)) do
        local kind, pct, wait = judge(it.id)
        if wait then pending = pending + 1 end
        if kind then e.items[#e.items + 1] = { id = it.id, name = it.name, kind = kind, pct = pct } end
      end
      table.sort(e.items, better)
      e.up = e.items[1]
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b)
    if ORDER[a.status] ~= ORDER[b.status] then return ORDER[a.status] < ORDER[b.status] end
    local x, y = a.up and (a.up.pct or 0) or -1, b.up and (b.up.pct or 0) or -1
    if x ~= y then return x > y end
    return (a.q.id or 0) < (b.q.id or 0)
  end)
  return out, pending
end

-- reputation ----------------------------------------------------------------------------------------------------------------
-- standing (1 - 8), points in it, its size, name; nil = not met yet
function W.Standing(fid)
  local Who = FLT.Who
  if Who and Who.Standing then
    local st, v, m, n = Who.Standing(fid)
    if st then return st, v, m, n elseif st == false then return nil end
  end
  if type(C_Reputation) == "table" and C_Reputation.GetFactionDataByID then
    local ok, f = pcall(C_Reputation.GetFactionDataByID, fid)
    if ok and type(f) == "table" and f.name then
      local lo = f.currentReactionThreshold or 0
      return f.reaction, (f.currentStanding or 0) - lo, (f.nextReactionThreshold or 0) - lo, f.name
    end
  end
end
local function armory(fid) for _, f in ipairs(FLT.ARMORY_REPUTATION or {}) do if f.id == fid then return f end end end
-- what the faction's quartermaster still has ahead of standing st: { all = how many, ups = { { id, name, pct, st } } }, pending
local function ahead(fid, st)
  local a, pending = { all = 0, ups = {} }, 0
  local f = armory(fid)
  for _, it in ipairs(f and f.i or {}) do
    local need = (tonumber(it[6]) or 0) + 1 -- (the data counts the ranks from 0)
    if need > (st or 4) then
      a.all = a.all + 1
      if it[7] == "gear" then
        local kind, pct, wait = judge(it[1])
        if wait then pending = pending + 1 end
        if kind then a.ups[#a.ups + 1] = { id = it[1], name = it[2], q = it[4], kind = kind, pct = pct, st = need } end
      end
    end
  end
  table.sort(a.ups, better)
  return a, pending
end
-- { { id, name, st, at, of, quests = points from open quests, nquests, bosses = points of the bosses that still count, trash = text,
--     mine = points per run of yours, runs, guide = from a guide, ahead } }: useful ones first, the cities last; and pending
function W.Reputation(d, quests)
  local by, list, pending = {}, {}, 0
  local function at(fid)
    local e = by[fid]
    if not e then
      e = { id = fid, quests = 0, nquests = 0, bosses = 0 }
      local nm
      e.st, e.at, e.of, nm = W.Standing(fid)
      local f = armory(fid)
      e.name = nm or (f and f.n) or NAMES[fid] or ("#" .. fid)
      by[fid] = e; list[#list + 1] = e
    end
    return e
  end
  for _, q in ipairs(quests or (W.Quests(d))) do
    for _, r in ipairs(q.rep) do
      if r.n > 0 then local e = at(r.f); e.quests = e.quests + r.n; e.nquests = e.nquests + 1 end
    end
  end
  local R = FLT.DUNGEON_REP or { kill = {}, trash = {} }
  local G = GUIDE[d.key]
  for _, b in ipairs(d.bosses or {}) do
    local k = type(b) == "table" and b.npcID and R.kill[b.npcID]
    if k then local e = at(k[1]); if (e.st or 4) <= k[3] then e.bosses = e.bosses + k[2] end end
    if G and G.names[bossName(b)] then local e = at(G.faction); e.bosses = e.bosses + G.names[bossName(b)]; e.guide = true end
  end
  for _, t in ipairs(R.trash or {}) do
    if t[1] == d.instanceID then
      local e = at(t[2])
      if (e.st or 4) <= t[3] then e.trash = t[4] == t[5] and tostring(t[4]) or (t[4] .. "-" .. t[5]) end
    end
  end
  -- what your runs brought
  local sum, runs = {}, 0
  for _, c in ipairs(FLT.RunTracker and FLT.RunTracker.Runs and FLT.RunTracker.Runs() or {}) do
    if c.key == d.key and type(c.rep) == "table" then
      runs = runs + 1
      for f, n in pairs(c.rep) do sum[f] = (sum[f] or 0) + n end
    end
  end
  for f, n in pairs(sum) do if n > 0 then local e = at(f); e.mine, e.runs = n / runs, runs end end
  for _, e in ipairs(list) do
    e.gain = e.quests + e.bosses
    e.useful = (e.st or 4) < W.EXALTED and (e.gain > 0 or e.trash ~= nil or e.mine ~= nil)
    local wait
    e.ahead, wait = ahead(e.id, e.st); pending = pending + wait
  end
  table.sort(list, function(a, b)
    if a.useful ~= b.useful then return a.useful end
    local ca, cb = CITY[a.id] or false, CITY[b.id] or false
    if ca ~= cb then return cb end
    if #a.ahead.ups ~= #b.ahead.ups then return #a.ahead.ups > #b.ahead.ups end
    local ga, gb = a.gain + (a.mine or 0), b.gain + (b.mine or 0)
    if ga ~= gb then return ga > gb end
    return a.id < b.id
  end)
  return list, pending
end

-- the standings when you came in, against those when you left: added to the run in OneForAllCharDB.runs. Twice per visit, no more.
local function points()
  local out = {}
  for id, f in pairs(FLT.Ess.BattleTracker.Standings()) do out[id] = f.v end
  return out
end
function W.Watch()
  if type(OneForAllCharDB) ~= "table" then return end
  local d, snap = FLT.RunTracker and FLT.RunTracker.active, OneForAllCharDB.repIn
  local map = d and (d.instanceID or d.key)
  if snap and snap.map ~= map then
    OneForAllCharDB.repIn = nil
    local run = FLT.RunTracker and (FLT.RunTracker.Runs() or {})[1]
    if d then run = (FLT.RunTracker.Runs() or {})[2] end -- (straight into another dungeon: its run is the first now)
    if run and run.t0 == snap.run then
      for id, v in pairs(points()) do
        local gain = snap.v[id] and v - snap.v[id] or 0
        if gain ~= 0 then run.rep = run.rep or {}; run.rep[id] = (run.rep[id] or 0) + gain end
      end
      run.rep = run.rep or {} -- (a run without any counts for the average)
    end
    snap = nil
  end
  if d and not snap then
    local run = (FLT.RunTracker.Runs() or {})[1]
    if run then OneForAllCharDB.repIn = { map = map, run = run.t0, v = points() } end
  end
end
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_ENTERING_WORLD")
  ev:SetScript("OnEvent", function() C_Timer.After(3, function() FLT.SafeCall("DungeonWorth", W.Watch) end) end) -- (the run tracker first)
end

-- the view ------------------------------------------------------------------------------------------------------------------
local GREEN, ORANGE = "|cff5fd35f", "|cffffa640"
local function gain(e)
  if not e.kind then return "" end
  if not e.pct then return GREEN .. L["Empty slot"] .. "|r" end
  return GREEN .. "+" .. (FLT.GearValue.Pct and FLT.GearValue.Pct(e.pct) or string.format("%.1f", e.pct)) .. "%|r"
end
local function percent(c) return (c < 1 and string.format("%.2g", c) or string.format("%d", math.floor(c + 0.5))) .. "%" end
local function whole(n) n = math.floor(n + 0.5); return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
local function itemText(e)
  local nm = FLT.ItemName and FLT.ItemName(e.id, e.name) or e.name or ("item " .. e.id)
  local r, g, b = UI.QualityColor(e.q or FLT.Ess.Item(e.id).q, C.WHITE)
  return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, nm)
end
local function from(e)
  local t = {}
  for _, f in ipairs(e.from) do
    t[#t + 1] = (f.boss and name(f.boss) or L["Normal enemies"]) .. (f.chance and (" " .. percent(f.chance)) or "")
    if #t == 2 and #e.from > 2 then t[#t + 1] = "..."; break end
  end
  return table.concat(t, ", ")
end
local function itemTip(id) return function(tt) if tt.SetItemByID then tt:SetItemByID(id) end end end
local function standingText(st) return st and (_G["FACTION_STANDING_LABEL" .. st] or tostring(st)) or L["Not met yet"] end

local function read(d)
  local r = { d = d }
  local a, b, c
  r.items, a = W.Items(d)
  r.quests, b = W.Quests(d)
  r.rep, c = W.Reputation(d, r.quests)
  r.pending = a + b + c
  r.ups, r.wish, r.open, r.useful = 0, 0, 0, 0
  for _, e in ipairs(r.items) do if e.kind then r.ups = r.ups + 1 end; if e.wish then r.wish = r.wish + 1 end end
  for _, q in ipairs(r.quests) do if q.status ~= "unavailable" then r.open = r.open + 1 end end
  for _, e in ipairs(r.rep) do if e.useful and not CITY[e.id] then r.useful = r.useful + 1 end end
  return r
end
W.Read = read

local function drawItems(P, r, most)
  if #r.items == 0 then
    P.text(r.pending > 0 and L["Loading the items ..."] or L["No upgrade for you here, and nothing from your wishlist."], nil, C.GREY)
  end
  for i, e in ipairs(r.items) do
    if most and i > most then P.text(string.format(L["and %d more"], #r.items - most), nil, C.GREY); break end
    P.link(itemText(e) .. "  " .. gain(e) .. (e.wish and ("  " .. ORANGE .. L["Wishlist"] .. "|r") or "") .. "  |cff9a968c" .. from(e) .. "|r", nil, itemTip(e.id))
  end
end
local function drawQuests(P, r, most)
  if #r.quests == 0 then P.text(L["No quests left for you here."], nil, C.GREY) end
  for i, q in ipairs(r.quests) do
    if most and i > most then P.text(string.format(L["and %d more"], #r.quests - most), nil, C.GREY); break end
    local st = q.level and string.format(L["Needs level %d"], q.level) or STATUS[q.status]
    P.link(name(q.q.name) .. "  |cff9a968c" .. st .. "|r" .. (q.up and most and ("  " .. gain(q.up)) or ""))
    if not most then
      for _, it in ipairs(q.items) do P.link(itemText(it) .. "  " .. gain(it), nil, itemTip(it.id), nil, nil, 18) end
      local t = {}
      for _, x in ipairs(q.rep) do
        if not CITY[x.f] and x.n > 0 then
          for _, e in ipairs(r.rep) do if e.id == x.f then t[#t + 1] = e.name .. " +" .. whole(x.n) end end
        end
      end
      if #t > 0 then P.link("|cff9a968c" .. table.concat(t, ", ") .. "|r", nil, nil, nil, nil, 18) end
    end
  end
end
-- one line on what a run and the open quests bring
local function repGain(e)
  local t = {}
  if e.quests > 0 then t[#t + 1] = string.format(e.nquests == 1 and L["+%s from %d quest"] or L["+%s from %d quests"], whole(e.quests), e.nquests) end
  if e.bosses > 0 then t[#t + 1] = string.format(L["+%s from the bosses"], whole(e.bosses)) end
  if e.trash then t[#t + 1] = string.format(L["+%s per normal enemy"], e.trash) end
  if e.mine then t[#t + 1] = string.format(L["your runs: +%s each"], whole(e.mine)) end
  return table.concat(t, ", ")
end
local function repLine(P, e)
  P.link(e.name .. "  |cff9a968c" .. standingText(e.st) .. "|r  " .. (e.useful and GREEN .. repGain(e) .. "|r" or "|cff9a968c" .. L["nothing more to gain"] .. "|r"))
end
local function drawRep(P, r)
  local any, city = false, false
  for _, e in ipairs(r.rep) do
    if not CITY[e.id] then
      any = true
      P.heading(e.name)
      P.text(standingText(e.st) .. (e.of and e.of > 0 and (e.st or 0) < W.EXALTED and string.format("  %s / %s", whole(e.at), whole(e.of)) or ""), nil, C.GREY)
      P.text(e.useful and repGain(e) or L["nothing more to gain"], nil, e.useful and C.WHITE or C.GREY)
      if e.guide then P.text(L["Bosses: from a players' guide of December 2026, for the five bosses it knows."], "GameFontHighlightSmall", C.GREY) end
      if #e.ahead.ups > 0 then
        P.text(L["Upgrades from its quartermaster still ahead of you:"], nil, C.GOLD, 4)
        for i, it in ipairs(e.ahead.ups) do
          if i > W.SHOWN then break end
          P.link(itemText(it) .. "  " .. gain(it) .. "  |cff9a968c" .. standingText(it.st) .. "|r", nil, itemTip(it.id))
        end
      elseif e.ahead.all > 0 and e.useful then
        P.text(string.format(L["%d rewards still ahead, none of them an upgrade for you."], e.ahead.all), nil, C.GREY)
      end
    else city = true end
  end
  if city then
    P.heading(L["Cities"])
    for _, e in ipairs(r.rep) do if CITY[e.id] then repLine(P, e) end end
  end
  if not any and not city then P.text(L["No reputation known here yet. It is noted when you run it."], nil, C.GREY) end
  P.text(L["Bosses and normal enemies: Classic's values, WoW Forever can differ. After a run you see what it brought."], "GameFontHighlightSmall", C.GREY, 8)
end

local function drawOverview(P, r)
  local best
  for _, e in ipairs(r.items) do if e.pct and (not best or e.pct > best) then best = e.pct end end
  P.stats({ { L["Upgrades"], tostring(r.ups) }, { L["Best upgrade"], best and ("+" .. (FLT.GearValue.Pct(best)) .. "%") or "-" },
    { L["Wishlist"], tostring(r.wish) }, { L["Quests to do"], tostring(r.open) }, { L["Reputations"], tostring(r.useful) } })
  P.heading(L["Items"]); drawItems(P, r, W.SHOWN)
  P.heading(L["Quests"]); drawQuests(P, r, W.SHOWN)
  P.heading(L["Reputation"])
  local n = 0
  for _, e in ipairs(r.rep) do if e.useful and not CITY[e.id] and n < W.SHOWN then n = n + 1; repLine(P, e) end end
  if n == 0 then P.text(L["None but the cities', if any."], nil, C.GREY) end
  local R = FLT.Reals
  if R and R.Dungeon then
    local give, got = R.Dungeon(r.d)
    if give > 0 then
      P.heading(L["Tarnished Undermine Reals"])
      P.text(string.format(L["%d of %d bosses can still give one today."], give - got, give), nil, got < give and C.WHITE or C.GREY)
    end
  end
end

local function build(ov, getDungeon)
  local state, P = { sel = "all", tries = 0 }, nil
  local r
  local function render()
    P.reset()
    if not r then P.finish(); return end
    P.title(FLT.DungeonName and FLT.DungeonName(r.d.name) or r.d.name,
      r.pending > 0 and L["Some items are still loading ..."] or L["What it still has for this character"])
    if state.sel == "items" then P.heading(L["Items"]); drawItems(P, r)
    elseif state.sel == "quests" then P.heading(L["Quests"]); drawQuests(P, r)
    elseif state.sel == "rep" then drawRep(P, r)
    else drawOverview(P, r) end
    P.finish()
  end
  P = FLT.Ess.NewPane(ov, { top = -10, listW = 240, rowH = 38, onRow = function(row) state.sel = row.key; P.markSelected(row.key); render() end })
  function ov:Refresh(again)
    local d = getDungeon()
    if not again then state.tries = 0 end
    r = d and read(d) or nil
    if r then
      local rows = { { "all", L["Overview"], "" }, { "items", L["Items"], string.format(L["%d upgrades"], r.ups) },
        { "quests", L["Quests"], string.format(L["%d to do"], r.open) }, { "rep", L["Reputation"], string.format(L["%d to gain"], r.useful) } }
      for i, x in ipairs(rows) do local row = P.row(i); row.key = x[1]; row.name:SetText(x[2]); row.sub:SetText(x[3]) end
      P.endRows(#rows); P.markSelected(state.sel)
      -- items the client loads now are judged on a later look
      if r.pending > 0 and state.tries < 8 and not state.wait then
        state.tries, state.wait = state.tries + 1, true
        C_Timer.After(0.7, function() state.wait = nil; if ov:IsShown() then ov:Refresh(true) end end)
      end
    end
    render()
  end
  function ov:Pick(key) state.sel = key; P.markSelected(key); render() end -- (tests)
end

function FLT.Ess.DungeonWorthButton(band, getDungeon)
  local btn, open = FLT.Ess.HeadOverlay(band, getDungeon, L["Worth it?"], "Interface\\Icons\\INV_Misc_Coin_01", build)
  W._open = open -- tests
  return btn
end
