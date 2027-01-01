-- Essential: quest knowledge on top of FLT.QUEST_DB (Ess/Data/QuestDB.lua, generated from QuestieDB).
-- Pure logic, no frames: lookups, status, chains, tags, search and the item -> quests index.
local _, FLT = ..., Essential
FLT.Ess = FLT.Ess or {}
local Q = {}
FLT.Ess.Quests = Q

local RAW, ENT = FLT.QUEST_DB or {}, FLT.QUEST_ENT or {}
local tonumber, pairs, ipairs, type = tonumber, pairs, ipairs, type

-- The data has one line of text per quest (2026-12-24: a table each took 5 MB): its fields with a tab between, in the order of
-- tools/questdb/gen.py FIELDS (tests/test_questdb_data.py). DB[id] makes the quest's table when it is asked for; the garbage
-- collector takes it away again.
local FIELDS = 22
local ROW, TABS = "^" .. ("([^\t]*)\t"):rep(FIELDS), ("\t"):rep(FIELDS)
-- only what the item index needs: st, ob, rsi, src
local ITEMS = "^" .. ("[^\t]*\t"):rep(7) .. "([^\t]*)\t[^\t]*\t([^\t]*)\t" .. ("[^\t]*\t"):rep(4) .. "([^\t]*)\t[^\t]*\t([^\t]*)\t"
local function record(n, lv, rl, side, cls, z, txt, st, fi, ob, pre, preg, ex, ch, rsi, nx, src, par, bc, ml, sk, tag)
  if sk ~= "" then local id, value = sk:match("^(%d+),(%d+)$"); sk = { tonumber(id), tonumber(value) } else sk = nil end
  return { n = n, lv = tonumber(lv), rl = tonumber(rl), side = side ~= "" and side or nil, cls = tonumber(cls), z = tonumber(z),
    txt = txt ~= "" and txt or nil, st = st ~= "" and st or nil, fi = fi ~= "" and fi or nil, ob = ob ~= "" and ob or nil,
    pre = pre ~= "" and pre or nil, preg = preg ~= "" and preg or nil, ex = ex ~= "" and ex or nil, ch = ch ~= "" and ch or nil,
    rsi = rsi ~= "" and rsi or nil, nx = tonumber(nx), src = tonumber(src), par = tonumber(par), bc = tonumber(bc), ml = tonumber(ml),
    sk = sk, tag = tag ~= "" and tag or nil }
end
local DB = setmetatable({}, { __mode = "v", __index = function(t, qid)
  local q = RAW[qid]
  if type(q) == "string" then q = record((q .. TABS):match(ROW)); t[qid] = q end
  return q
end })
local gmatch, lower, find = string.gmatch, string.lower, string.find

local function idlist(s)
  local t = {}
  if s then for n in gmatch(s, "%d+") do t[#t + 1] = tonumber(n) end end
  return t
end
Q.idlist = idlist

-- "n12,o3,i5" -> { {kind="n", id=12}, ... }
local function reflist(s)
  local t = {}
  if s then for k, n in gmatch(s, "(%a)(%d+)") do t[#t + 1] = { kind = k, id = tonumber(n) } end end
  return t
end
Q.reflist = reflist

-- (FLT.Ess.Sub, the settings sub-tables, is in the core: Essential/Data.lua)
function Q.Get(qid) return DB[qid] end
function Q.Name(qid) local q = DB[qid]; return q and q.n end

-- Entity: kind "n" npc, "o" object, "i" item. Returns name, uiMapID, areaID, x, y (items: name, dropNpcIds).
function Q.Ent(kind, id)
  local e = ENT[kind] and ENT[kind][tonumber(id)] or ENT[kind .. id]
  if not e then return nil end
  if type(e) == "string" then
    local name, a, area, x, y = (e .. "\t\t\t\t\t"):match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t")
    if kind == "i" then return name, a ~= "" and a or nil end
    return name, tonumber(a), tonumber(area), tonumber(x), tonumber(y)
  end
  return e[1], e[2], e[3], e[4], e[5]
end

function Q.ZoneName(z)
  if not z or z == 0 then return nil end
  if z < 0 then return FLT.QUEST_SORTS and FLT.QUEST_SORTS[z] end
  if C_Map and C_Map.GetAreaInfo then
    local ok, name = pcall(C_Map.GetAreaInfo, z)
    if ok and name and name ~= "" then return name end
  end
  local map = FLT.QUEST_AREA_MAP and FLT.QUEST_AREA_MAP[z]
  if map and C_Map and C_Map.GetMapInfo then
    local info = C_Map.GetMapInfo(map)
    if info and info.name then return info.name end
  end
  return nil
end

------------------------------------------------------------------------------------------------
-- Indexes (built once, on first use)
------------------------------------------------------------------------------------------------
-- item -> its quests: { [itemID] = "o12,s34,p56" } (objective of 12, starts 34, provided for 56). On its own, as every item
-- tooltip needs it: built in small parts after the login (QoL.lua, QoL.WarmTips) or at the first tooltip.
local ROLE = { o = "objective", s = "starts", p = "provided" }
local itemIndex, itemAt, itemsDone = {}, nil, false
function Q.IndexItems(max) -- max: this many quests now (nil = all that are left); true when it is complete
  if itemsDone then return true end
  local function add(item, tag)
    item = tonumber(item)
    local l = itemIndex[item]
    itemIndex[item] = l and (l .. "," .. tag) or tag
  end
  local n = 0
  while not max or n < max do
    local qid, q = next(RAW, itemAt)
    if qid == nil then itemsDone, itemAt = true, nil; return true end
    itemAt, n = qid, n + 1
    local ob, st, rsi, src
    if type(q) == "string" then st, ob, rsi, src = (q .. TABS):match(ITEMS)
    else st, ob, rsi, src = q.st, q.ob, q.rsi, q.src end
    if ob and ob ~= "" then for id in gmatch(ob, "i(%d+)") do add(id, "o" .. qid) end end
    if st and st ~= "" then for id in gmatch(st, "i(%d+)") do add(id, "s" .. qid) end end
    if rsi and rsi ~= "" then for id in gmatch(rsi, "%d+") do add(id, "p" .. qid) end end
    if src and src ~= "" then add(src, "p" .. qid) end
  end
  return false
end

local prevIndex, sortedIds
local function buildIndexes()
  if sortedIds then return end
  prevIndex, sortedIds = {}, {}
  local level = {}
  for qid in pairs(RAW) do
    local q = DB[qid]
    sortedIds[#sortedIds + 1] = qid
    level[qid] = q.lv
    if q.nx then
      local l = prevIndex[q.nx] or {}; prevIndex[q.nx] = l; l[#l + 1] = qid
    end
  end
  table.sort(sortedIds, function(a, b)
    if level[a] ~= level[b] then return level[a] < level[b] end
    return a < b
  end)
end

-- Quests that use this item: { {qid=, role="objective"|"starts"|"provided"}, ... }
function Q.ItemQuests(itemID)
  Q.IndexItems()
  local s = itemIndex[itemID]
  if not s then return nil end
  local list = {}
  for role, qid in gmatch(s, "(%a)(%d+)") do list[#list + 1] = { qid = tonumber(qid), role = ROLE[role] } end
  return list
end

------------------------------------------------------------------------------------------------
-- Player state
------------------------------------------------------------------------------------------------
-- real = the played character, whoever is picked in the header: what your own bags are for (Q.ItemVerdict)
local logCache
function Q.InvalidateLog() logCache = nil end

-- questID -> { index=, complete=bool } for quests in the quest log
-- logCache = { [character] = his log } (FLT.Who.key; false = the played one)
function Q.QuestLog(real)
  local W = not real and FLT.Who or nil
  local who = W and W.key or false
  logCache = logCache or {}
  if logCache[who] then return logCache[who] end
  local log = {}
  logCache[who] = log
  local alt = W and W.QuestLog and W.QuestLog() -- another of your characters picked in the header: his saved log
  if alt then
    for id, complete in pairs(alt) do log[id] = { complete = complete and true or false } end
    return log
  end
  FLT.EachLogQuest(function(id, _, complete, index) if id then log[id] = { index = index, complete = complete } end end)
  return log
end

function Q.IsDone(qid, real)
  local W = not real and FLT.Who or nil
  local v = W and W.IsQuestDone and W.IsQuestDone(qid)
  if v ~= nil then return v end
  if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
    return C_QuestLog.IsQuestFlaggedCompleted(qid) and true or false
  end
  return IsQuestFlaggedCompleted and IsQuestFlaggedCompleted(qid) and true or false
end

local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128,
                    WARLOCK = 256, DRUID = 1024 }

local function playerSide(real)
  local W = not real and FLT.Who or nil
  local f = (W and W.UnitFactionGroup) and W.UnitFactionGroup("player") or (UnitFactionGroup and UnitFactionGroup("player"))
  return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

local function playerClassBit(real)
  if not UnitClass then return 0 end
  local _, cls = UnitClass("player")
  if FLT.ViewClass and not real then cls = FLT.ViewClass() or cls end -- the class picked in the header (Ess/ViewAs.lua)
  return cls and CLASS_BIT[cls] or 0
end

-- Can this character ever take the quest (side + class)?
function Q.ForMe(qid, real)
  local q = DB[qid]
  if not q then return false end
  local side = playerSide(real)
  if q.side and side and q.side ~= side then return false end
  if q.cls and q.cls > 0 then
    local bit = playerClassBit(real)
    if bit > 0 and math.floor(q.cls / bit) % 2 ~= 1 then return false end
  end
  return true
end

local function prereqsDone(q, real)
  local single = idlist(q.pre)
  if #single > 0 then
    local any = false
    for _, p in ipairs(single) do if Q.IsDone(p, real) then any = true; break end end
    if not any then return false end
  end
  for _, p in ipairs(idlist(q.preg)) do if not Q.IsDone(p, real) then return false end end
  return true
end

-- "done" | "complete" (in log, ready to turn in) | "log" | "avail" | "low" | "locked" | "na"
function Q.Status(qid, real)
  local q = DB[qid]
  if not q then return nil end
  local entry = Q.QuestLog(real)[qid]
  if entry then return entry.complete and "complete" or "log" end
  if Q.IsDone(qid, real) then return "done" end
  if not Q.ForMe(qid, real) then return "na" end
  for _, x in ipairs(idlist(q.ex)) do if Q.IsDone(x, real) then return "na" end end
  if not prereqsDone(q, real) then return "locked" end
  local W = not real and FLT.Who or nil
  local level = (W and W.UnitLevel and W.UnitLevel("player")) or (UnitLevel and UnitLevel("player")) or 0
  if q.ml and q.ml > 0 and level > q.ml then return "na" end
  if q.rl and level < q.rl then return "low" end
  return "avail"
end

-- the colours of the Dungeons & Raids tab (UI/Dungeons.lua STATUS_COLOR)
Q.STATUS_COLOR = {
  done = { 0.40, 0.94, 0.50 }, complete = { 1, 0.82, 0.20 }, log = { 0.50, 0.78, 1.00 }, avail = { 0.80, 0.78, 0.72 },
  low = { 0.90, 0.45, 0.38 }, locked = { 0.56, 0.54, 0.50 }, na = { 0.45, 0.43, 0.40 },
}
function Q.Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
Q.STATUS_TEXT = {}
for st, label in pairs({ done = "Done", complete = "Ready to turn in", log = "In quest log", avail = "Available",
  low = "Level too low", locked = "Needs earlier quest", na = "Not for this character" }) do
  Q.STATUS_TEXT[st] = Q.Hex(Q.STATUS_COLOR[st]) .. label .. "|r"
end

------------------------------------------------------------------------------------------------
-- Chains
------------------------------------------------------------------------------------------------
-- Direct previous steps (one-of list first, then all-of), and quests whose next-in-chain is qid.
function Q.Prev(qid)
  local q = DB[qid]
  if not q then return {} end
  local out, seen = {}, {}
  for _, p in ipairs(idlist(q.pre)) do if RAW[p] and not seen[p] then out[#out + 1] = p; seen[p] = true end end
  for _, p in ipairs(idlist(q.preg)) do if RAW[p] and not seen[p] then out[#out + 1] = p; seen[p] = true end end
  buildIndexes()
  for _, p in ipairs(prevIndex[qid] or {}) do if not seen[p] then out[#out + 1] = p; seen[p] = true end end
  return out
end

local nextIndex
function Q.Next(qid)
  if not nextIndex then
    nextIndex = {}
    for id in pairs(RAW) do
      local q = DB[id]
      for _, p in ipairs(idlist(q.pre)) do
        local l = nextIndex[p] or {}; nextIndex[p] = l; l[#l + 1] = id
      end
      for _, p in ipairs(idlist(q.preg)) do
        local l = nextIndex[p] or {}; nextIndex[p] = l; l[#l + 1] = id
      end
    end
    for _, l in pairs(nextIndex) do table.sort(l) end
  end
  local q = DB[qid]
  local out, seen = {}, {}
  if q and q.nx and RAW[q.nx] then out[1] = q.nx; seen[q.nx] = true end
  for _, n in ipairs(nextIndex[qid] or {}) do if not seen[n] then out[#out + 1] = n; seen[n] = true end end
  return out
end

-- Linear chain through qid: follow the first previous step back, then the first next step forward.
function Q.Chain(qid, maxLen)
  maxLen = maxLen or 40
  if not RAW[qid] then return {} end
  local back, seen, cur = {}, { [qid] = true }, qid
  while #back < maxLen do
    local p = Q.Prev(cur)[1]
    if not p or seen[p] then break end
    seen[p] = true; back[#back + 1] = p; cur = p
  end
  local chain = {}
  for i = #back, 1, -1 do chain[#chain + 1] = back[i] end
  chain[#chain + 1] = qid
  cur = qid
  while #chain < maxLen do
    local n = Q.Next(cur)[1]
    if not n or seen[n] then break end
    seen[n] = true; chain[#chain + 1] = n; cur = n
  end
  return chain
end

------------------------------------------------------------------------------------------------
-- Tags (own data + OneForAll's dungeon/raid/key/attunement/tier knowledge, see Ess/QuestTags.lua)
------------------------------------------------------------------------------------------------
Q.TAG_TEXT = {
  C = "Class", P = "Profession", R = "Repeatable", B = "Breadcrumb", E = "Event",
  S = "Special reward", D = "Dungeon", RA = "Raid", K = "Key", AT = "Attunement", T = "Tier set", M = "Missable",
}
Q.extraTags = {} -- [qid] = { "D", "K", ... } filled by Ess/QuestTags.lua

function Q.Tags(qid)
  local q = DB[qid]
  local out, seen = {}, {}
  local function add(t) if t and not seen[t] then seen[t] = true; out[#out + 1] = t end end
  if q and q.tag then for c in gmatch(q.tag, "%a") do add(c) end end
  for _, t in ipairs(Q.extraTags[qid] or {}) do add(t) end
  return out
end

------------------------------------------------------------------------------------------------
-- Search
------------------------------------------------------------------------------------------------
-- filters: { text=, mine=bool, status=set, tag=code, minLevel=, maxLevel=, searchText=bool (the objective too) }
function Q.Search(filters)
  buildIndexes()
  filters = filters or {}
  local text = filters.text and filters.text ~= "" and lower(filters.text) or nil
  local num = text and tonumber(text)
  local out = {}
  for _, qid in ipairs(sortedIds) do
    local q = DB[qid]
    local ok = true
    if num then ok = qid == num or find(lower(q.n), text, 1, true) ~= nil
    elseif text then
      ok = find(lower(q.n), text, 1, true) ~= nil
      if not ok and filters.searchText and q.txt then ok = find(lower(q.txt), text, 1, true) ~= nil end
    end
    if ok and filters.mine and not Q.ForMe(qid) then ok = false end
    if ok and filters.minLevel and (q.lv or 0) < filters.minLevel then ok = false end
    if ok and filters.maxLevel and (q.lv or 0) > filters.maxLevel then ok = false end
    if ok and filters.tag then
      local has = false
      for _, t in ipairs(Q.Tags(qid)) do if t == filters.tag then has = true; break end end
      ok = has
    end
    if ok and filters.status and not filters.status[Q.Status(qid)] then ok = false end
    if ok then out[#out + 1] = qid end
  end
  return out
end

------------------------------------------------------------------------------------------------
-- Items: what an item in your bags is for
------------------------------------------------------------------------------------------------
-- Returns list of { qid=, role=, status= } and a verdict: "needed" | "future" | "leftover" | nil
-- Always the played character's quests: it is his bags the item is in, not those of the character picked in the header.
function Q.ItemVerdict(itemID)
  local list = Q.ItemQuests(itemID)
  if not list then return nil end
  local out, needed, future, relevant = {}, false, false, false
  for _, e in ipairs(list) do
    local st = Q.Status(e.qid, true)
    out[#out + 1] = { qid = e.qid, role = e.role, status = st }
    if st ~= "na" then relevant = true end
    if st == "log" or st == "complete" then needed = true
    elseif st == "avail" or st == "low" or st == "locked" then future = true end
  end
  if not relevant then return out, nil end
  return out, needed and "needed" or future and "future" or "leftover"
end

Q.VERDICT_TEXT = {
  needed = "|cff20ff20Needed for a quest in your log|r",
  future = "|cff40c0ffFor a quest you have not done yet|r",
  leftover = "|cffff6060Leftover: its quests are done, safe to sell/destroy|r",
}

-- Bags: every quest-related item you carry, with its verdict.
function Q.ScanBags()
  local out = {}
  local seen = {}
  FLT.EachBagItem((FLT.BagLists()), function(id, _, bag, slot)
    if seen[id] then return end
    seen[id] = true
    local list, verdict = Q.ItemVerdict(id)
    if verdict then out[#out + 1] = { itemID = id, verdict = verdict, quests = list, bag = bag, slot = slot } end
  end, true)
  table.sort(out, function(a, b)
    if a.verdict ~= b.verdict then return a.verdict > b.verdict end
    return a.itemID < b.itemID
  end)
  return out
end

-- Event plumbing: quest log changes invalidate the cached log.
if CreateFrame then
  local f = CreateFrame("Frame")
  for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP" }) do
    pcall(f.RegisterEvent, f, ev)
  end
  f:SetScript("OnEvent", function() logCache = nil end)
end

-- Rewards (2026-12-21, user: "can we have in quests the reward?") ------------------------------------------------------------
-- Two sources: the gear rewards of every quest (FLT.QUEST_REWARDS.items in the core, the Gear Planner's data), and what the
-- game shows: when an NPC offers a quest, on the turn-in screen and for quests in your log, the exact rewards (items you get,
-- items to choose from, money, XP at your level) are saved for all characters: Sub("questRewards")[qid] =
-- { r = { {id, n}, ... }, c = { {id, n}, ... }, m = copper, xp = XP, lv = the level it was seen at, t = time }.
local gearOf -- [questID] = { itemID, ... } (built once)
function Q.GearRewards(qid)
  if not gearOf then
    gearOf = {}
    local items = FLT.QUEST_REWARDS and FLT.QUEST_REWARDS.items
    if type(items) == "string" then
      for item, quests in items:gmatch("(%d+),%-?%d+,([%d/]+),[^\n]*") do
        for q in quests:gmatch("%d+") do
          q = tonumber(q)
          gearOf[q] = gearOf[q] or {}
          table.insert(gearOf[q], tonumber(item))
        end
      end
    end
  end
  return gearOf[qid] or {}
end
local function seenDB() return FLT.Ess.Sub("questRewards") end
function Q.SeenRewards(qid) local e = seenDB()[qid]; return type(e) == "table" and e or nil end
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
-- reads one set of rewards through the given calls; nil when the quest has none at all
local function capture(qid, nR, rInfo, rLink, nC, cInfo, cLink, money, xp)
  if not qid or qid == 0 then return nil end
  local e = { r = {}, c = {}, t = time and time() or 0, lv = UnitLevel and UnitLevel("player") or nil }
  local function read(n, info, link, out)
    for i = 1, n or 0 do
      local id = link and idOf(link(i))
      local count = info and select(3, info(i)) or 1
      if not id and info then id = select(6, info(i)) end
      if type(id) == "number" and id > 0 then out[#out + 1] = { id, (tonumber(count) or 1) } end
    end
  end
  read(nR, rInfo, rLink, e.r); read(nC, cInfo, cLink, e.c)
  e.m = (tonumber(money) or 0) > 0 and money or nil
  e.xp = (tonumber(xp) or 0) > 0 and xp or nil
  if #e.r == 0 then e.r = nil end
  if #e.c == 0 then e.c = nil end
  if not (e.r or e.c or e.m or e.xp) then return nil end
  seenDB()[qid] = e
  return e
end
-- the quest window (an NPC offers the quest, or the turn-in screen)
function Q.CaptureGossipRewards()
  local qid = GetQuestID and GetQuestID()
  local function info(kind) return function(i) return GetQuestItemInfo(kind, i) end end
  local function link(kind) return GetQuestItemLink and function(i) return GetQuestItemLink(kind, i) end end
  return capture(qid, GetNumQuestRewards and GetNumQuestRewards() or 0, GetQuestItemInfo and info("reward"), link("reward"),
    GetNumQuestChoices and GetNumQuestChoices() or 0, GetQuestItemInfo and info("choice"), link("choice"),
    GetRewardMoney and GetRewardMoney() or 0, GetRewardXP and GetRewardXP() or 0)
end
-- a quest in your log (its entry is selected for the reading, then the old selection comes back)
function Q.CaptureLogRewards(qid)
  if not (GetQuestLogIndexByID and SelectQuestLogEntry and GetQuestLogSelection) then return nil end
  local idx = GetQuestLogIndexByID(qid)
  if not idx or idx == 0 then return nil end
  local old = GetQuestLogSelection()
  SelectQuestLogEntry(idx)
  local ok, e = pcall(capture, qid,
    GetNumQuestLogRewards and GetNumQuestLogRewards() or 0, GetQuestLogRewardInfo,
    GetQuestLogItemLink and function(i) return GetQuestLogItemLink("reward", i) end,
    GetNumQuestLogChoices and GetNumQuestLogChoices() or 0, GetQuestLogChoiceInfo,
    GetQuestLogItemLink and function(i) return GetQuestLogItemLink("choice", i) end,
    GetQuestLogRewardMoney and GetQuestLogRewardMoney() or 0, GetQuestLogRewardXP and GetQuestLogRewardXP() or 0)
  SelectQuestLogEntry(old or 0)
  return ok and e or nil
end
-- what to show: { seen = the saved entry or nil, gear = { itemID, ... } not in it }
function Q.Rewards(qid)
  local seen = Q.SeenRewards(qid)
  local have = {}
  for _, list in ipairs({ seen and seen.r or {}, seen and seen.c or {} }) do for _, it in ipairs(list) do have[it[1]] = true end end
  local gear = {}
  for _, id in ipairs(Q.GearRewards(qid)) do if not have[id] then gear[#gear + 1] = id end end
  return { seen = seen, gear = gear }
end
if CreateFrame then
  local f = CreateFrame("Frame")
  for _, ev in ipairs({ "QUEST_DETAIL", "QUEST_COMPLETE" }) do pcall(f.RegisterEvent, f, ev) end
  f:SetScript("OnEvent", function() if FLT.SafeCall then FLT.SafeCall("QuestRewards", Q.CaptureGossipRewards) else pcall(Q.CaptureGossipRewards) end end)
end
