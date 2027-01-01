-- Hot functions for tools/bench.py, run after every addon is loaded and the login is played (FLT is the core's namespace).
-- Each case: name, run (timed n times, the median is reported), optional setup (once, not timed), n, budget_ms (over it:
-- "OVER BUDGET", and bench.py --check fails). Times are from plain Lua 5.1 on this machine: compare runs, not the game.
-- A case for a module that is off or a function the mock game can not run reports its error and the rest go on.
local cases = {}
local function add(c) cases[#cases + 1] = c end

-- the search field: the index is built on the first search (every dungeon, quest, item, recipe ...) - then each key press
add({ name = "Search: build the index", n = 3, budget_ms = 150,
  run = function() FLT.Search.Reset(); FLT.Search.Find("th") end })
add({ name = "Search: one key press", n = 9, budget_ms = 10,
  setup = function() FLT.Search.Find("th") end,
  run = function() FLT.Search.Find("thunder") end })

-- the gear planner's item-name search over every item in the game (Data/ItemNames.lua)
add({ name = "Item names: search 'of the'", n = 5, budget_ms = 30,
  setup = function() FLT.EachItemName("x", function() end) end, -- (the lower-case copy is made on the first search)
  run = function() local n = 0; FLT.EachItemName("of the", function() n = n + 1 end) end })

-- translation lookups: on every text drawn
add({ name = "L[] x 10000", n = 5, budget_ms = 5,
  run = function() local L = FLT.L; for i = 1, 10000 do local _ = L["Settings"] end end })

-- the Quests page's list: every quest, in its zones / chains, with the done counts (the drawing needs the game)
for _, by in ipairs({ "ByZone", "Group" }) do
  add({ name = "Quests: all quests, " .. (by == "ByZone" and "by zone" or "by chain"), n = 3, budget_ms = 400,
    setup = function() Essential.Ess.QuestsUI.Group(Essential.Ess.Quests.Search({})) end, -- (the chains are worked out once)
    run = function()
      local Q = Essential.Ess.Quests
      local ids = Q.Search({ mine = true })
      Essential.Ess.QuestsUI[by](ids)
      for _, id in ipairs(ids) do Q.IsDone(id) end
    end })
end

-- the first item tooltip of a session (2026-12-24: QoL.WarmTips makes the indexes after the login, in parts; this is all of them at once)
add({ name = "Item tooltip: the indexes", n = 1, budget_ms = 80,
  run = function()
    local Q, EQ = FLT.QoL, FLT.Ess.Quests
    Q._questItemIdx = nil
    Q.QuestItemIndex(); EQ.IndexItems(); EQ.ItemQuests(2589)
  end })

-- the game's list of the guild's professions, 600 lines in a guild of 500 (2026-12-26: it searched the roster for every line, 270 ms)
add({ name = "Guild professions: 600 lines, 500 members", n = 3, budget_ms = 30,
  run = function()
    local old = { IsInGuild, GetGuildInfo, GetNumGuildMembers, GetGuildRosterInfo, GetNumGuildTradeSkill, GetGuildTradeSkillInfo, OneForAllDB.guildRecipes }
    IsInGuild, GetGuildInfo = function() return true end, function() return "Bench" end
    GetNumGuildMembers = function() return 500 end
    GetGuildRosterInfo = function(i) return "Member" .. i .. " Stone-Realm", "Member", 3, 60, "Mage", "Durotar", "", "", i < 60, 0, "MAGE", 0, 0, false, false, 0, "G-" .. i end
    local lines = { 171, 197, 333, 185, 129 }
    GetNumGuildTradeSkill = function() return 605 end
    GetGuildTradeSkillInfo = function(i)
      local k, m = math.floor((i - 1) / 121) + 1, (i - 1) % 121
      if m == 0 then return lines[k], false, 1, "x", 1, 120, 120 end
      return lines[k], nil, 1, nil, nil, nil, nil, "Member" .. m * 4, "Member" .. m * 4 .. "Stone-Realm", "x", false, "", 300, "MAGE"
    end
    for _, f in ipairs(CREATED) do -- (the handler itself: BENCH_FIRE cleans the memory each time, which takes far longer)
      local evs = rawget(f, "_events")
      if evs and evs.GUILD_TRADESKILL_UPDATE then for _, e in ipairs({ "GUILD_ROSTER_UPDATE", "GUILD_TRADESKILL_UPDATE" }) do f._scripts.OnEvent(f, e) end end
    end
    IsInGuild, GetGuildInfo, GetNumGuildMembers, GetGuildRosterInfo, GetNumGuildTradeSkill, GetGuildTradeSkillInfo, OneForAllDB.guildRecipes = unpack(old, 1, 7)
  end })

-- gathering pins: who is near, four times a second, 300 pins on the minimap (a stand-in for the map library); 40 looks
for _, walking in ipairs({ false, true }) do
  add({ name = "Gathering pins: 300, near check x 40, " .. (walking and "walking" or "standing"), n = 3, budget_ms = 10,
    run = function()
      local G, P, E = FLT.Ess.Gather, FLT.Ess.GatherPins, FLT.Ess
      local x, map, stub, ring, all = 0, -1, LibStub, E.TrackRing, G.DB().spots
      local spots = {}
      for i = 1, 300 do spots[i] = { x = (i * 37 % 100) / 100, y = (i * 91 % 100) / 100, node = "Peacebloom", n = 0, k = "herb" } end
      local none = function() end
      local pins = { RemoveAllMinimapIcons = none, AddMinimapIconMap = none, GetVectorToIcon = function() return 0, 500 end }
      local hbd = { GetPlayerZonePosition = function() return 0, 0, map end, GetPlayerWorldPosition = function() return x, 0, 1 end,
        GetWorldCoordinatesFromZone = function(_, a, b) return a * 2000, b * 2000, 1 end }
      LibStub = function(name) return name:find("Pins") and pins or hbd end
      E.TrackRing = { Yards = function() return 100 end }
      all[map] = spots
      local ok, err = pcall(function()
        if P.RefreshMinimap() ~= 300 then error("no pins") end
        for _ = 1, 40 do if walking then x = x + 2 end P.NearTick() end
      end)
      all[map] = nil
      P.RefreshMinimap()
      LibStub, E.TrackRing = stub, ring
      if not ok then error(err, 0) end
    end })
end

-- Cheap Upgrades after a scan: 1,600 items with 20 random bonuses each; the list of the items, then the bonuses up to a price
local function scan()
  local vars, t = {}, FLT.BOE_RANDOM
  for i = 1, #t - 1, 2 do
    local s = {}
    for k = 1, 20 do s[k] = "::::::" .. k .. ":::::0:0=" .. (k * 5000 + t[i] % 97) end
    vars[t[i]] = table.concat(s, ";")
  end
  local AS = FLT.AHScan
  OneForAllDB = OneForAllDB or {}
  local db, all = OneForAllDB, OneForAllDB.ahScan
  -- (the auction house is the mock player's: whatever its key is, every one gives this scan)
  db.ahScan = setmetatable({}, { __index = function() return { t = time(), fixed = {}, vars = vars } end })
  AS.gen = AS.gen + 1
  return function() db.ahScan = all; AS.gen = AS.gen + 1 end
end
add({ name = "Cheap Upgrades: list and bonuses", n = 1, budget_ms = 400,
  run = function()
    local back, C, out = scan(), FLT.GearPlanner_cheap, {}
    for _, e in ipairs(C.index()) do if e.rand then C.bonuses(out, e, 25000) end end
    back()
    if #out < 5000 then error(#out .. " bonuses", 0) end
  end })

return cases
