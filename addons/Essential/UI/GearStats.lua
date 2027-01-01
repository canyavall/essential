-- Essential: what other gear does to the character's numbers (2026-12-26, user: "armory, I want to see crit, hit and so on ... when
-- equiping an item from the side panel I should see how numbers change and the plus minus").
-- The numbers are the character window's (Ess/CharStats.lua: talents and buffs included). A change = the items' stats (without
-- enchants, like the planner's %, set bonuses included) turned into those numbers with the game's own rates (S.Rates).
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
local GS = {}
FLT.GearStats = GS

local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local function locOf(link) local id = idOf(link); return id and GetItemInfoInstant and select(4, GetItemInfoInstant(id)) or nil end
-- the item without its enchant; a random "of the Eagle" bonus stays
local function bare(link) return (link:gsub("(item:%d+):%d*", "%1:0", 1)) end

-- items { [slot] = link } -> fn(slot or nil, key, value) for every stat of the items, of the set bonuses worn, and of their enchants
-- when asked for; returns true when an item's stats are not loaded yet (the client asks the server; GET_ITEM_INFO_RECEIVED)
function GS.Each(items, fn, enchants)
  local sets, open = {}, false
  for slot, link in pairs(items or {}) do
    if type(link) == "string" then
      local s = getStats and getStats(bare(link))
      if s then for k, v in pairs(s) do fn(slot, k, v) end
      else open = true; if GetItemInfo then GetItemInfo(link) end end
      local e = enchants and tonumber(link:match("item:%d+:(%d+)"))
      local en = e and FLT.ENCHANTS and FLT.ENCHANTS[e]
      if en and type(en[2]) == "table" then for k, v in pairs(en[2]) do fn(slot, k, v) end end
      local id = idOf(link)
      local set = id and FLT.ITEM_SETS and FLT.ITEM_SETS.items[id]
      if set then sets[set] = (sets[set] or 0) + 1 end
    end
  end
  for set, n in pairs(sets) do
    for _, b in ipairs(FLT.ITEM_SETS.bonus[set] or {}) do
      if b[1] <= n then for k, v in pairs(b[2]) do fn(nil, k, v) end end
    end
  end
  return open
end

-- a character's rates while the game has not told them (another character not played since): level 60 values of the classic game
local PER_AGI = { HUNTER = 53, ROGUE = 29 }        -- agility for 1 % critical strike, else 20
local PER_AGI_DODGE = { HUNTER = 26.5, ROGUE = 14.5 }
local AP_STR = { WARRIOR = 2, PALADIN = 2, SHAMAN = 2, DRUID = 2 }
local function guess(class, level)
  local k = 60 / math.max(1, level or 60) -- (lower levels need less for 1 %)
  local melee = class == "WARRIOR" or class == "ROGUE"
  return { critAgi = k / (PER_AGI[class] or 20), dodgeAgi = k / (PER_AGI_DODGE[class] or 20), critInt = melee and 0 or k / 60,
    apStr = AP_STR[class] or 1, apAgi = (class == "ROGUE" or class == "HUNTER") and 1 or 0, rapAgi = class == "HUNTER" and 2 or 0,
    hp = 10, regen = 0 }
end

local SCHOOL = { holy = true, fire = true, nature = true, frost = true, shadow = true, arcane = true }
local STAT = { str = "stat1", agi = "stat2", sta = "stat3", int = "stat4", spi = "stat5" }
-- items -> { [CharStats key] = what they give }; 2nd value: something is not loaded yet
function GS.Totals(items, rates, class, level, extra)
  local KEYS, RATING = FLT.GEAR_STAT_KEYS or {}, FLT.GEAR_RATING or {}
  local g = guess(class, level)
  local r = setmetatable({}, { __index = function(_, k) local v = rates and rates[k]; if v == nil then v = g[k] end return v end })
  local c = setmetatable({}, { __index = function() return 0 end })
  local function add(slot, key, v)
    local pct = key:match("^PCT_(.+)$")
    local s = KEYS[pct or key]
    if not s or type(v) ~= "number" then return end
    if s == "shit" then s = "hit" elseif s == "scrit" then s = "crit" elseif s == "shaste" then s = "haste" end -- (Forever has one of each)
    if s == "dps" then
      s = slot == 16 and "mdps" or slot == 18 and "rdps" or nil
      if not s then return end
    elseif key == "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" then s = "dmg" -- (spell power also heals, spell damage does not)
    elseif not pct and RATING[s] and s ~= "def" then v = v * (r[s] or 1 / RATING[s]) end
    c[s] = c[s] + v
  end
  local open = GS.Each(items, add)
  for _, e in ipairs(extra or {}) do for k, v in pairs(e[2]) do add(nil, k, v * e[1]) end end -- { 1 or -1, stats }: an enchant
  if class == "HUNTER" and FLT.GearValue and FLT.GearValue.RangedHit then -- (only the item's tooltip has it)
    for _, link in pairs(items) do local id = idOf(link); if id then c.rhit = c.rhit + ((FLT.GearValue.RangedHit(id)) or 0) end end
  end
  local out = {}
  for s, key in pairs(STAT) do out[key] = c[s] end
  out.ap = c.ap + c.str * r.apStr + c.agi * r.apAgi
  out.rap = c.ap + c.rap + c.agi * r.rapAgi
  out.mhit = c.hit; out.rhit = c.hit + c.rhit; out.shit = c.hit
  out.mcrit = c.crit + c.agi * r.critAgi; out.rcrit = out.mcrit; out.scrit = c.crit + c.int * r.critInt
  out.mhaste, out.rhaste, out.shaste = c.haste, c.haste, c.haste
  out.defense = c.def
  out.dodge = c.dodge + c.agi * r.dodgeAgi + c.def * 0.04
  out.parry = c.parry + c.def * 0.04; out.block = c.block + c.def * 0.04
  out.blockv = c.bv + c.str / 20
  out.armor = c.armor + c.agi * 2
  out.health = c.hp + c.sta * r.hp
  out.mana = c.mana + c.int * 15
  out.mp5b = c.mp5; out.mp5a = c.mp5 + c.spi * r.regen
  out.heal = c.sp + c.heal; out.spen = c.spen
  for s in pairs(SCHOOL) do out["sp_" .. s] = c.sp + c.dmg + c[s] end
  out.mdps = c.mdps + out.ap / 14; out.rdps = c.rdps + out.rap / 14
  return out, open
end
-- TALENTS THAT CHANGE THE NUMBERS (2027-01-01, user: "stats in guild dont count talents, it should count them ... as hit or crit").
-- Per rank. Flat keys add to that number (mhit +1 = +1 % melee hit); str/agi/sta/int/spi/armor/health/mana = + % of it (of the gear
-- part: another player's base stats are not known); def = defense skill (with its dodge / parry / block); sp_spi = % of spirit as
-- spell power and healing; ap_int = % of intellect as attack power. The names are WoW Forever's (Data: TalentData.lua); the
-- numbers are those of the Classic / TBC talents of the same name (TBC where it has one) - Forever may have changed some.
-- Left out: talents for one spell or school only, damage / threat / cost talents, pet talents, procs.
GS.TALENT_STATS = {
  WARRIOR = { ["Cruelty"] = { mcrit = 1, rcrit = 1 }, ["Furious Precision"] = { mhit = 1, rhit = 1 }, ["Deflection"] = { parry = 1 },
    ["Anticipation"] = { def = 4 }, ["Shield Specialization"] = { block = 1 } },
  PALADIN = { ["Divine Strength"] = { str = 2 }, ["Divine Intellect"] = { int = 2 }, ["Precision"] = { mhit = 1, rhit = 1 },
    ["Toughness"] = { armor = 2 }, ["Anticipation"] = { def = 4 }, ["Deflection"] = { parry = 1 }, ["Sacred Duty"] = { sta = 3 },
    ["Conviction"] = { mcrit = 1, rcrit = 1, scrit = 1 }, ["Holy Power"] = { scrit = 1 } },
  HUNTER = { ["Lethal Attacks"] = { rcrit = 1 }, ["Surefooted"] = { mhit = 1, rhit = 1 }, ["Lightning Reflexes"] = { agi = 3 },
    ["Deflection"] = { parry = 1 }, ["Survivalist"] = { health = 2 } },
  ROGUE = { ["Malice"] = { mcrit = 1, rcrit = 1 }, ["Precision"] = { mhit = 1, rhit = 1 }, ["Lightning Reflexes"] = { dodge = 1 },
    ["Deflection"] = { parry = 1 } },
  PRIEST = { ["Mental Strength"] = { int = 2 }, ["Holy Specialization"] = { scrit = 1 }, ["Spiritual Guidance"] = { sp_spi = 5 },
    ["Shadow Focus"] = { shit = 2 } },
  SHAMAN = { ["Thundering Strikes"] = { mcrit = 1, rcrit = 1 }, ["Ancestral Knowledge"] = { mana = 1 }, ["Toughness"] = { armor = 2 },
    ["Anticipation"] = { dodge = 1 }, ["Tidal Mastery"] = { scrit = 1 }, ["Mental Dexterity"] = { ap_int = 33 } },
  MAGE = { ["Precision"] = { shit = 1 }, ["Arcane Mind"] = { int = 3 }, ["Arcane Instability"] = { scrit = 1 }, ["Critical Mass"] = { scrit = 2 } },
  WARLOCK = { ["Suppression"] = { shit = 2 }, ["Demonic Embrace"] = { sta = 3 } },
  DRUID = { ["Sharpened Claws"] = { mcrit = 2 }, ["Thick Hide"] = { armor = 3.33 }, ["Heart of the Wild"] = { int = 4 },
    ["Living Spirit"] = { spi = 5 }, ["Nature's Majesty"] = { scrit = 2 } },
}
local PCT_STAT = { str = "stat1", agi = "stat2", sta = "stat3", int = "stat4", spi = "stat5" }
-- a build (talent code, as the Talents page reads it) -> { [talent name, lower case] = rank } or nil
function GS.TalentRanks(code)
  local TC = FLT.TalentCode
  if not (TC and type(code) == "string" and code ~= "") then return nil end
  local ok, classID, trees = pcall(TC.Parse, code)
  if not (ok and classID and type(trees) == "table") then return nil end
  return TC.Ranks(classID, trees)
end
-- out (GS.Totals) + the talents of ranks -> out, { [CharStats key] = { { name, amount }, ... } } (what each talent added)
function GS.AddTalents(out, class, level, ranks)
  local from = {}
  local list = ranks and GS.TALENT_STATS[class]
  if not list then return out, from end
  local g = guess(class, level)
  local function add(key, v, name)
    if not out[key] or v == 0 then return end
    out[key] = out[key] + v
    local t = from[key] or {}; from[key] = t; t[#t + 1] = { name, v }
  end
  local picked = {}
  for name, eff in pairs(list) do
    local r = ranks[string.lower(name)]
    if r and r > 0 then picked[#picked + 1] = { name, eff, r } end
  end
  table.sort(picked, function(a, b) return a[1] < b[1] end)
  for pass = 1, 2 do -- (the % of a stat first, then what is made from stats)
    for _, p in ipairs(picked) do
      local name, r = p[1], p[3]
      for k, v in pairs(p[2]) do
        local n, stat = v * r, PCT_STAT[k]
        if pass == 1 and stat then
          local x = (out[stat] or 0) * n / 100
          add(stat, x, name)
          if k == "str" then add("ap", x * g.apStr, name); add("blockv", x / 20, name)
          elseif k == "agi" then
            add("ap", x * g.apAgi, name); add("rap", x * g.rapAgi, name); add("mcrit", x * g.critAgi, name); add("rcrit", x * g.critAgi, name)
            add("dodge", x * g.dodgeAgi, name); add("armor", x * 2, name)
          elseif k == "sta" then add("health", x * g.hp, name)
          elseif k == "int" then add("mana", x * 15, name); add("scrit", x * g.critInt, name) end
        elseif pass == 1 and (k == "armor" or k == "health" or k == "mana") then add(k, (out[k] or 0) * n / 100, name)
        elseif pass == 2 and k == "sp_spi" then
          local x = (out.stat5 or 0) * n / 100
          add("heal", x, name); for sc in pairs(SCHOOL) do add("sp_" .. sc, x, name) end
        elseif pass == 2 and k == "ap_int" then add("ap", (out.stat4 or 0) * n / 100, name)
        elseif pass == 2 and k == "def" then add("defense", n, name); add("dodge", n * 0.04, name); add("parry", n * 0.04, name); add("block", n * 0.04, name)
        elseif pass == 2 and not stat and k ~= "armor" and k ~= "health" and k ~= "mana" then add(k, n, name) end
      end
    end
  end
  -- the weapons' DPS follows the attack power the talents added
  local dap, drap = 0, 0
  for _, e in ipairs(from.ap or {}) do dap = dap + e[2] end
  for _, e in ipairs(from.rap or {}) do drap = drap + e[2] end
  if out.mdps and dap ~= 0 then out.mdps = out.mdps + dap / 14 end
  if out.rdps and drap ~= 0 then out.rdps = out.rdps + drap / 14 end
  return out, from
end
-- what changes from the items `from` to the items `to`: { [CharStats key] = difference }; 2nd value: not all loaded yet
function GS.Delta(from, to, rates, class, level, extra)
  local a, openA = GS.Totals(from, rates, class, level)
  local b, openB = GS.Totals(to, rates, class, level, extra)
  for k, v in pairs(b) do
    v = v - a[k]
    b[k] = math.abs(v) >= 0.005 and v or nil
  end
  return b, openA or openB
end
-- kept.v with a difference on top; "sp" = the highest of the magic schools; a chance the character does not have stays 0
function GS.Value(v, d, key)
  if key == "sp" then
    local best
    for s in pairs(SCHOOL) do local n = v["sp_" .. s]; if n then n = n + (d["sp_" .. s] or 0); if not best or n > best then best = n end end end
    return best
  end
  local n = v[key]
  if not n then return nil end
  if (key == "parry" or key == "block" or key == "blockv" or key == "mana") and n == 0 then return 0 end
  return math.max(0, n + (d[key] or 0))
end

-- ITEMS TRIED ON: tried = list of links in the order they were put on, worn(slot) = the link worn there or nil
-- -> { [slot] = link, or false = empty now }, { [index in tried] = slot it went to }
function GS.Place(tried, worn)
  local plan, at = {}, {}
  local function on(slot) local p = plan[slot]; if p ~= nil then return p or nil end return worn(slot) end
  for i, link in ipairs(tried) do
    local id, loc = idOf(link), locOf(link)
    local slots = loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc]
    if slots then
      local GV, slot, partner = FLT.GearValue, slots[1], nil
      if loc == "INVTYPE_WEAPONOFFHAND" then slot = 17 end
      if GV and GV.Upgrade then -- the slot (and the partner of a one-hand weapon) the planner's % is for
        local _, _, _, _, replaced, _, _, mate, hand = GV.Upgrade(id, link)
        if hand then slot, partner = 33 - hand, mate elseif replaced then slot = replaced end
      end
      if #slots == 2 and (loc ~= "INVTYPE_WEAPON" or (FLT.CanDualWield and FLT.CanDualWield())) and plan[slot] then
        local other = slot == slots[1] and slots[2] or slots[1]
        if not plan[other] then slot = other end -- a second ring, trinket or weapon goes to the other place
      end
      if slot == 17 and locOf(on(16)) == "INVTYPE_2HWEAPON" then plan[16] = false end
      if slot == 16 and loc ~= "INVTYPE_2HWEAPON" and locOf(on(16)) ~= "INVTYPE_2HWEAPON" then partner = nil end
      plan[slot] = link; at[i] = slot
      if loc == "INVTYPE_2HWEAPON" then plan[17] = false
      elseif partner and not on(33 - slot) then plan[33 - slot] = "item:" .. partner end
    end
  end
  for i, slot in pairs(at) do if plan[slot] ~= tried[i] then at[i] = nil end end -- (another one took its place)
  return plan, at
end

-- WHICH NUMBERS, the most telling ones first (a low window shows five lines)
local LEFT = { "stat1", "stat2", "stat3", "stat4", "stat5", "health", "mana", "armor" }
GS.ROLES = {
  caster = { "sp", "scrit", "shit", "shaste", "mp5a", "heal", "spen", "dodge" },
  healer = { "heal", "scrit", "mp5a", "shaste", "sp", "shit", "mp5b", "dodge" },
  melee = { "ap", "mcrit", "mhit", "mhaste", "mdps", "dodge", "parry", "defense" },
  ranged = { "rap", "rcrit", "rhit", "rhaste", "rdps", "mp5a", "dodge", "defense" },
  tank = { "defense", "dodge", "parry", "block", "mhit", "mcrit", "ap", "blockv" },
}
local LABEL = { sp = N"Spell power", scrit = N"Crit", mcrit = N"Crit", rcrit = N"Crit", shit = N"Hit", mhit = N"Hit", rhit = N"Hit",
  shaste = N"Haste", mhaste = N"Haste", rhaste = N"Haste", mp5a = N"Mana / 5 sec", mp5b = N"While casting", heal = N"Healing", spen = N"Penetration",
  ap = N"Attack power", rap = N"Attack power", mdps = N"Weapon DPS", rdps = N"Weapon DPS", defense = N"Defense", blockv = N"Blocked",
  health = N"Health", mana = N"Mana", armor = N"Armor", dodge = N"Dodge", parry = N"Parry", block = N"Block" }
local BASE = { N"Strength", N"Agility", N"Stamina", N"Intellect", N"Spirit" }
for i, n in ipairs(BASE) do LABEL["stat" .. i] = n end
local CASTER = { MAGE = true, WARLOCK = true, PRIEST = true }
local SPEC = { Balance = "caster", Elemental = "caster", Shadow = "caster", Restoration = "healer", Holy = "healer", Discipline = "healer",
  Protection = "tank", ["Feral (Cat)"] = "melee", ["Feral (Bear)"] = "tank", Enhancement = "melee", Retribution = "melee" }
function GS.Role(class, spec, v)
  if class == "HUNTER" then return "ranged" end
  local r = spec and SPEC[spec]
  if r then return r end
  if CASTER[class] then return "caster" end
  if class == "WARRIOR" or class == "ROGUE" then return "melee" end
  return v and (GS.Value(v, {}, "sp") or 0) > (v.ap or 0) and "caster" or "melee" -- (no talents yet)
end
local FMT -- CharStats' format of each number
local function text(key, v)
  local S = FLT.Ess.CharStats
  if not FMT then
    FMT = { sp = "n" }
    for _, sheet in ipairs(S.SHEETS) do for _, g in ipairs(sheet.groups) do for _, row in ipairs(g[2]) do FMT[row[1]] = row[3] end end end
  end
  return S.Text(FMT[key] or "n", v), FMT[key] or "n"
end
GS.Text = function(key, v) return (text(key, v)) end
function GS.Label(key) return L[LABEL[key] or key] end
-- "+12" green, "-0.40%" red; nil = no difference that shows
function GS.DiffText(key, old, new)
  if not (old and new) then return nil end
  local d = new - old
  local s, fmt = text(key, math.abs(d))
  if math.abs(d) < (fmt == "n" and 0.5 or fmt == "d" and 0.05 or 0.005) then return nil end
  return (d > 0 and "+" or "-") .. s, d > 0
end

-- WHAT A NUMBER DOES (the tooltips of the box; 2027-01-01, user: "the tooltip should be about how it affects damage or hp or
-- regeneration, not what items affect it"). Level 60 rules of the game (Classic formulas), rounded; class = "WARRIOR", ...
local STR_AP = { WARRIOR = 2, PALADIN = 2, SHAMAN = 2, DRUID = 2 }
local AGI_CRIT = { ROGUE = 29, HUNTER = 53 } -- agility for 1 % crit (20 for the others)
local AGI_DODGE = { ROGUE = 14.5, HUNTER = 26.5 }
local MANA_USER = { MAGE = true, PRIEST = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true, HUNTER = true }
local function pct(x) return string.format("%.2f%%", x) end
function GS.Effect(key, v, class)
  v = tonumber(v) or 0
  local out = {}
  local function add(fmt, ...) out[#out + 1] = string.format(L[fmt], ...) end
  if key == "stat1" then
    add("+%d attack power (melee).", math.floor(v * (STR_AP[class] or 1)))
    if class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN" then add("+%d damage blocked with a shield.", math.floor(v / 20)) end
  elseif key == "stat2" then
    if class == "ROGUE" or class == "HUNTER" then add("+%d attack power (melee).", math.floor(v)) end
    if class == "HUNTER" then add("+%d ranged attack power.", math.floor(v * 2)) elseif class == "WARRIOR" or class == "ROGUE" then add("+%d ranged attack power.", math.floor(v)) end
    add("+%s chance to crit with attacks.", pct(v / (AGI_CRIT[class] or 20)))
    add("+%s chance to dodge.", pct(v / (AGI_DODGE[class] or 20)))
    add("+%d armor.", math.floor(v * 2))
  elseif key == "stat3" then add("+%d health.", math.floor(v * 10))
  elseif key == "stat4" then
    if MANA_USER[class] then add("+%d mana.", math.floor(v * 15)); add("+%s chance to crit with spells.", pct(v / (class == "PALADIN" and 54 or 60))) end
  elseif key == "stat5" then add("More health regeneration out of combat%s.", MANA_USER[class] and L[", and mana regeneration 5 seconds after your last spell"] or "")
  elseif key == "ap" or key == "rap" then add("+%.1f damage per second (14 attack power = 1 DPS).", v / 14)
  elseif key == "mdps" or key == "rdps" then add("Your weapon's damage per second, before attack power.")
  elseif key == "sp" then add("Up to +%d damage per spell: all of it on 3.5 sec casts, less on faster and over-time spells.", math.floor(v))
  elseif key == "heal" then add("Up to +%d healing per spell: all of it on 3.5 sec casts, less on faster and over-time spells.", math.floor(v))
  elseif key == "spen" then add("Lowers the target's resistance to your spells by %d.", math.floor(v))
  elseif key == "mcrit" or key == "rcrit" then add("%s of your attacks hit for double damage.", pct(v))
  elseif key == "scrit" then add("%s of your spells hit or heal for 1.5 times as much.", pct(v))
  elseif key == "mhit" or key == "rhit" then add("%s fewer misses. A boss (3 levels higher) needs 9%% with attacks, players 5%%.", pct(v))
  elseif key == "shit" then add("%s fewer misses and resists. A boss (3 levels higher) needs 16%% with spells.", pct(v))
  elseif key == "mhaste" or key == "rhaste" then add("Attacks %s faster.", pct(v))
  elseif key == "shaste" then add("Spells cast %s faster.", pct(v))
  elseif key == "mp5a" then add("%d mana every 5 seconds, also while casting.", math.floor(v))
  elseif key == "mp5b" then add("%d mana every 5 seconds while you keep casting.", math.floor(v))
  elseif key == "armor" then add("%s less physical damage from a level 63 boss (%s from level 60).", pct(100 * v / (v + 5755)), pct(100 * v / (v + 5500)))
  elseif key == "defense" then
    local over = math.max(0, v - 300)
    add("+%s chance to be missed, dodge, parry and block, %s less chance to be crit (from %d over 300).", pct(over * 0.04), pct(over * 0.04), over)
    add("440 defense: a boss (3 levels higher) can not crit you.")
  elseif key == "dodge" then add("%s of melee attacks you dodge.", pct(v))
  elseif key == "parry" then add("%s of melee attacks from the front you parry.", pct(v))
  elseif key == "block" then add("%s of attacks from the front you block with a shield.", pct(v))
  elseif key == "blockv" then add("A block stops %d damage.", math.floor(v))
  elseif key == "health" then add("The damage you can take.")
  elseif key == "mana" then add("Mana for your spells.")
  end
  return out
end
function GS.AddEffect(key, v, class)
  for _, line in ipairs(GS.Effect(key, v, class)) do GameTooltip:AddLine(line, 0.6, 0.85, 1, true) end
end

-- THE BOX under the character panel: box:Fit(room) shows as many lines as fit (false = none), box:Set fills them
local ROW_MIN, ROW_MAX, HEAD_H = 14, 18, 18
function UI.GearStatsBox(parent, panel)
  local box = CreateFrame("Frame", nil, parent); box:Hide()
  box:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -4); box:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -4)
  UI.Card(box, box, 4, { 0.28, 0.25, 0.20, 0.90 }, { 0.05, 0.05, 0.06, 0.95 }, "BACKGROUND", 0)
  local W = panel:GetWidth() or 350
  local half = math.floor((W - 26) / 2)
  local title = UI.NewLine(box, "GameFontNormalSmall", nil, UI.GOLD); title:SetPoint("TOPLEFT", 9, -4); title:SetPoint("RIGHT", -9, 0)
  local cells, lines, rowH = {}, 0, ROW_MIN
  local function place(c, i)
    c:SetSize(half, rowH); c:ClearAllPoints()
    c:SetPoint("TOPLEFT", 9 + (i - 1) % 2 * (half + 8), -HEAD_H - math.floor((i - 1) / 2) * rowH)
    for _, fs in ipairs({ c.label, c.value, c.diff }) do
      local font, _, flags = fs:GetFont(); if font then fs:SetFont(font, rowH >= 17 and 11 or 10, flags) end
    end
  end
  local function cell(i)
    local c = cells[i]; if c then return c end
    c = CreateFrame("Frame", nil, box); c:EnableMouse(true)
    c.label = UI.NewLine(c, "GameFontHighlightSmall"); c.label:SetPoint("LEFT")
    c.diff = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.diff:SetPoint("RIGHT"); c.diff:SetJustifyH("RIGHT")
    c.value = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.value:SetPoint("RIGHT", -46, 0); c.value:SetJustifyH("RIGHT")
    c.label:SetPoint("RIGHT", c.value, "LEFT", -4, 0)
    c:SetScript("OnEnter", function(self)
      if not self.key then return end
      if box.Tip then return box.Tip(self) end -- (another player's numbers: Essential_Inspect/Doll.lua)
      local stat = tonumber(self.key:match("^stat(%d)$"))
      if stat and box.own and not self.new and UI.AttributeTip(self, L[LABEL[self.key]], stat) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L[LABEL[self.key]], 1, 0.82, 0.2)
      if self.new then GameTooltip:AddLine(string.format(L["Now %s, with these items %s"], (text(self.key, self.old)), (text(self.key, self.new))), 1, 1, 1) end
      GS.AddEffect(self.key, self.new or self.old, select(2, UnitClass("player")))
      GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[i] = c; place(c, i)
    return c
  end
  -- a width other than the panel's (the box placed on a page that changes its size)
  function box:SetWide(w)
    local h = math.floor((w - 26) / 2)
    if h == half or h < 60 then return end
    half = h
    for i, c in ipairs(cells) do place(c, i) end
  end
  function box:Fit(room)
    room = room - 4 - HEAD_H - 3
    lines = math.min(#LEFT, math.floor(room / ROW_MIN))
    self:SetShown(lines >= 3)
    if lines >= 3 then
      local h = math.max(ROW_MIN, math.min(ROW_MAX, math.floor(room / lines)))
      if h ~= rowH then rowH = h; for i, c in ipairs(cells) do place(c, i) end end
      self:SetHeight(HEAD_H + lines * rowH + 4)
    end
    return lines >= 3
  end
  -- kept: CharStats' numbers; base: what the gear compared with adds to them (nil = it is worn); d: the change; head: what is tried on
  function box:Set(kept, own, role, base, d, head, open)
    local S = FLT.Ess.CharStats
    local v, right = kept and kept.v or {}, GS.ROLES[role]
    box.own = own
    local from = base or {}
    local to = d and setmetatable({}, { __index = function(_, k) return (from[k] or 0) + (d[k] or 0) end }) or from
    title:SetText(head or (kept and L["Stats"] or L["Stats: log in once with this character to see them."]))
    for i = 1, math.max(#cells, lines * 2) do
      local c = cell(i)
      local key = i <= lines * 2 and (i % 2 == 1 and LEFT or right)[math.ceil(i / 2)] or nil
      c:SetShown(key ~= nil); c.key, c.new = key, nil
      if key then
        local color = S.COLOR_OF[key == "sp" and "sp_arcane" or key] or { 0.9, 0.9, 0.9 }
        c.label:SetText(L[LABEL[key]]); c.label:SetTextColor(FLT.TextC(color[1], color[2], color[3]))
        local old, new = GS.Value(v, from, key), GS.Value(v, to, key)
        local diff, up = GS.DiffText(key, old, new)
        if d and not kept then diff, up = GS.DiffText(key, 0, d[key == "sp" and "sp_arcane" or key] or 0) end -- (not known: the change alone)
        c.old = old; if diff and new then c.new = new end
        c.value:SetText((text(key, new)))
        c.diff:SetText(diff or (open and d and "..." or ""))
        local r, g, b = 1, 1, 1
        if diff then if up then r, g, b = 0.25, 1, 0.25 else r, g, b = 1, 0.35, 0.35 end end
        c.value:SetTextColor(r, g, b); c.diff:SetTextColor(r, g, b)
      end
    end
  end
  return box
end
