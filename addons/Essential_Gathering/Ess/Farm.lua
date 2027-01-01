-- Essential: farming (2026-12-23, user: "not only focus when gathering but in farming overall, killing creatures, drop from creatures
-- and gathering items ... without blowing an insane amount of items in the dialog"). Kills, their loot and coin go into the same
-- sessions as the gathers (Ess/Gather.lua); every item falls into one of a few categories and is worth what it really brings.
-- A kill starts a session only as the fifth within a few minutes, so a single quest kill opens nothing. Dungeons, raids and
-- battlegrounds are left out: they have trackers of their own.
local _, FLT = ..., Essential
local G = FLT.Ess.Gather
local K = FLT.Ess.Creatures

local F = {}
FLT.Ess.Farm = F
F.START_KILLS, F.START_SECS = 5, 5 * 60
-- in the order they are shown; "quest" items count nowhere
F.CATS = { "gathered", "materials", "valuable", "other", "trash" }

local DEFAULTS = { valuable = 10000 }
function F.Settings() return FLT.Ess.Sub("farm", DEFAULTS) end

-- what an item is ---------------------------------------------------------------------------------------------------------
-- (the core's, Ess/Pane.lua: the Mobs tab counts with the same)
F.Item, F.Worth = FLT.Ess.Item, FLT.Ess.Worth

local TRADE, GEM, REAGENT, QUEST, METAL, HERB = 7, 3, 5, 12, 7, 9
-- gathered = it came from a node or fishing
function F.Cat(id, gathered)
  local i = F.Item(id)
  if i.class == QUEST or i.bind == 4 then return "quest" end
  if i.q == 0 then return "trash" end
  if i.q >= 3 or (F.Worth(id) or 0) >= F.Settings().valuable then return "valuable" end
  if gathered or (i.class == TRADE and (i.sub == METAL or i.sub == HERB)) then return "gathered" end
  if i.class == TRADE or i.class == GEM or i.class == REAGENT then return "materials" end
  return "other"
end

-- { coin, sure, hoped, value (all three), missing = items without a price, cats = { [cat] = { q, v, items = { { id, q, v } } } } }
-- of { [itemID] = quantity }; from = { [itemID] = true } gathered ones; withList = also the items, best first
function F.Sum(items, coin, from, withList)
  local r = { coin = coin or 0, sure = 0, hoped = 0, missing = 0, cats = {} }
  for id, q in pairs(items or {}) do
    local cat = F.Cat(id, from and from[id])
    if cat ~= "quest" then
      local one, sure = F.Worth(id)
      local v = one and one * q
      if not v then r.missing = r.missing + 1 elseif sure then r.sure = r.sure + v else r.hoped = r.hoped + v end
      if withList then
        local c = r.cats[cat]
        if not c then c = { q = 0, v = 0, items = {} }; r.cats[cat] = c end
        c.q, c.v = c.q + q, c.v + (v or 0)
        c.items[#c.items + 1] = { id = id, q = q, v = v }
      end
    end
  end
  for _, c in pairs(r.cats) do
    table.sort(c.items, function(a, b)
      if (a.v or -1) ~= (b.v or -1) then return (a.v or -1) > (b.v or -1) end
      if a.q ~= b.q then return a.q > b.q end
      return a.id < b.id
    end)
  end
  r.value = r.coin + r.sure + r.hoped
  return r
end
function F.Session(s, withList) return F.Sum(s.items, s.coin, s.got, withList) end

-- counting ----------------------------------------------------------------------------------------------------------------
-- EssGatherDB.mobs = { [npcID] = { n = name, k = kills, l = corpses looted, c = coin, items = { [itemID] = qty }, zones = { [zone] = kills } } }
-- sessions also have: kills, coin, mobs = { [npcID] = kills }, got = { [itemID] = true } (gathered, not dropped)
local function mob(id)
  local t = G.DB().mobs
  local m = t[id]
  if not m then m = { k = 0, l = 0, c = 0, items = {}, zones = {} }; t[id] = m end
  return m
end
local function learn(id, guid)
  local m = mob(id)
  local known = FLT.Ess.Mobs and FLT.Ess.Mobs.DB().npcs[id]
  m.n = m.n or K.NameOf(guid) or (known and known.name)
  return m
end
function F.MobName(id) local m = G.DB().mobs[id]; return m and m.n or ("NPC " .. tostring(id)) end

function F.Away() return IsInInstance and IsInInstance() and true or false end

-- a session of kills not begun yet (not saved): it becomes one with its START_KILLS-th kill, or with a gather in the same zone
local pre
function F.TakePre(zone, now)
  local p = pre
  pre = nil
  if p and p.zone == zone and now - p.last <= F.START_SECS then p.times = nil; return p end
end
-- the session kills and loot in this zone count for: the running one, else the one about to begin
local function open(zone, now)
  local s = G.Running(now)
  if s and s.zone == zone then return s end
  if pre and pre.zone == zone and now - pre.last <= F.START_SECS then return pre end
end

function F.AddKill(id, zone, now)
  now = now or time()
  if id then
    local m = mob(id)
    m.k, m.zones[zone] = m.k + 1, (m.zones[zone] or 0) + 1
  end
  local s = open(zone, now)
  if not s then s = G.NewSession(zone, now); s.times = {}; pre = s end
  s.last, s.kills = now, (s.kills or 0) + 1
  if id then s.mobs = s.mobs or {}; s.mobs[id] = (s.mobs[id] or 0) + 1 end
  if s == pre then
    local t = s.times
    t[#t + 1] = now
    local first = t[#t - F.START_KILLS + 1]
    if first and now - first <= F.START_SECS then
      s.start = first
      G.PushSession(F.TakePre(zone, now))
    end
  end
  G.Changed()
end

function F.AddCoin(copper, id, zone, now)
  if id then local m = mob(id); m.c = m.c + copper end
  local s = open(zone, now or time())
  if s then s.coin = (s.coin or 0) + copper; G.Changed() end
end
-- an item that was not gathered
function F.AddLoot(item, name, qty, id, zone, now)
  if id then local m = mob(id); m.items[item] = (m.items[item] or 0) + qty end
  local s = open(zone, now or time())
  if not s then return end
  s.items[item] = (s.items[item] or 0) + qty
  local it = G.DB().items[item]
  if not it then it = { n = 0 }; G.DB().items[item] = it end -- (n counts gathered ones only)
  it.name = name or it.name
  G.Changed()
end

-- what a creature paid: value of everything it gave (coin, items), and per kill
function F.MobPay(m)
  return FLT.Ess.LootValue(m.items, m.c, math.max(1, m.k, m.l))
end

-- the coin of a line like "You loot 3 Silver, 20 Copper" / "Your share of the loot is 5 Copper."
local coinPat
function F.ParseCoin(text)
  text = FLT.Str(text)
  if not text then return 0 end
  if not coinPat then
    coinPat = {}
    for key, c in pairs({ GOLD_AMOUNT = { "%d Gold", 10000 }, SILVER_AMOUNT = { "%d Silver", 100 }, COPPER_AMOUNT = { "%d Copper", 1 } }) do
      local fmt = FLT.Str(_G[key]) or c[1]
      coinPat[#coinPat + 1] = { (fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%d", "(%%d+)")), c[2] }
    end
  end
  local sum = 0
  for _, p in ipairs(coinPat) do local n = text:match(p[1]); if n then sum = sum + tonumber(n) * p[2] end end
  return sum
end

-- the corpses of the open loot window: which creature gave which item; each corpse counts once
local seen, seenN = {}, 0
function F.ReadCorpses(ctx)
  for _, s in ipairs(K.WithCorpse(K.LootSlots())) do
    for _, guid in ipairs(s.guids) do
      local id = K.NpcID(guid)
      if id then
        local m = learn(id, guid)
        ctx.mob = ctx.mob or id
        if s.id then ctx.src = ctx.src or {}; ctx.src[s.id] = ctx.src[s.id] or id end
        if not seen[guid] then
          if seenN > 5000 then seen, seenN = {}, 0 end -- shortcut: forget old corpses on very long sessions
          seen[guid], seenN = true, seenN + 1
          m.l = m.l + 1
        end
      end
    end
  end
end

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PARTY_KILL")
ev:RegisterEvent("CHAT_MSG_MONEY")
function F.OnEvent(e, a1, a2)
  if F.Away() then return end
  if e == "PARTY_KILL" then
    -- (a hidden GUID still counts as a kill, a player's doesn't)
    local guid = FLT.Str(a2)
    local id = K.NpcID(guid)
    if guid and not id then return end
    if id then learn(id, guid) end
    F.AddKill(id, G.ZoneName())
  elseif e == "CHAT_MSG_MONEY" then
    local n = F.ParseCoin(a1)
    if n > 0 then F.AddCoin(n, G.LootMob(), G.ZoneName()) end
  end
end
ev:SetScript("OnEvent", function(_, e, ...) FLT.SafeCall("Farm", F.OnEvent, e, ...) end)
F._reset = function() pre = nil; FLT.Ess.ResetItems() end -- (tests)
