-- Essential: what a quest is for, from OneForAll's own data. Built lazily on first use.
-- D dungeon, RA raid, K dungeon key, AT raid attunement, T rewards a set item ("tier"), M missable, S special reward.
local _, FLT = ..., Essential
local Q = FLT.Ess.Quests

-- quest chains with an unusual reward (picked by hand; until 2026-12-23 the Armory's "Special Quests"): reward items, their quests
local SPECIAL = {
  { items = { 211527, 216619 }, quests = { 79007, 79008, 79192, 79980, 79974, 79975, 79976 } }, -- the sleeping bag
  { items = { 267369 }, quests = { 91858, 91859, 91860, 91861, 91862, 96204, 95034, 95036, 95111, 95125, 95126, 95140 } }, -- Wolfsbane (paladin)
}
Q.ITEM_NAMES = { [211527] = "Cozy Sleeping Bag", [216619] = "Student Fodder" } -- until the game has loaded them
local specialOf = {} -- [qid] = reward items of its chain

local built
local dungeonsOf, keysOf = {}, {} -- [qid] = { dungeon record, ... } / { "Key name (Dungeon)", ... }

local function push(t, qid, v)
  local l = t[qid]
  if not l then l = {}; t[qid] = l end
  for _, x in ipairs(l) do if x == v then return end end
  l[#l + 1] = v
end

local function tag(qid, code) push(Q.extraTags, qid, code) end

local function isRaidName(name)
  for _, d in ipairs(FLT.DUNGEONS or {}) do
    if d.name == name or d.key == name then return d.raid and true or false, d end
  end
  return false, nil
end

function Q.BuildTags()
  if built then return end
  built = true
  local sets = FLT.ITEM_SETS and FLT.ITEM_SETS.items or {}

  for _, d in ipairs(FLT.DUNGEONS or {}) do
    for _, q in ipairs(d.quests or {}) do
      if q.id then
        tag(q.id, d.raid and "RA" or "D")
        push(dungeonsOf, q.id, d)
        for _, r in ipairs(q.rewards or {}) do
          if r.id and sets[r.id] then tag(q.id, "T") end
        end
      end
    end
  end

  for name, keys in pairs(FLT.DUNGEON_KEYS or {}) do
    local raid, d = isRaidName(name)
    for _, key in ipairs(keys) do
      for _, step in ipairs(key.steps or {}) do
        if step.quest then
          tag(step.quest, raid and "AT" or "K")
          push(keysOf, step.quest, (key.name or "?") .. " (" .. name .. ")")
          if d then push(dungeonsOf, step.quest, d) end
        end
      end
    end
  end
  for qid in pairs(FLT.ATTUNE_PRE or {}) do tag(qid, "AT") end
  for qid in pairs(FLT.QUEST_MISSABLE or {}) do tag(qid, "M") end
  for _, s in ipairs(SPECIAL) do for _, qid in ipairs(s.quests) do tag(qid, "S"); specialOf[qid] = s.items end end

  -- gear rewards: "itemID,requiredLevel,questID[/questID],name" per line
  local items = FLT.QUEST_REWARDS and FLT.QUEST_REWARDS.items
  if type(items) == "string" then
    for item, quests in items:gmatch("(%d+),%-?%d+,([%d/]+),[^\n]*") do
      if sets[tonumber(item)] then
        for qid in quests:gmatch("%d+") do tag(tonumber(qid), "T") end
      end
    end
  end
end

-- Dungeon / raid records (FLT.DUNGEONS entries) a quest belongs to or unlocks.
function Q.Dungeons(qid) Q.BuildTags(); return dungeonsOf[qid] or {} end
-- "Skeleton Key (Scholomance)" style names of keys / attunements a quest is a step of.
function Q.Keys(qid) Q.BuildTags(); return keysOf[qid] or {} end

-- the unusual reward items at the end of a quest's chain
function Q.SpecialRewards(qid) Q.BuildTags(); return specialOf[qid] or {} end

local baseTags = Q.Tags
function Q.Tags(qid) Q.BuildTags(); return baseTags(qid) end
