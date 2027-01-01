-- Essential: the numbers of the character window (key C) and the game's lifetime statistics, for the Statistics tab
-- (2026-12-24, user: "take all statistics from wow which we can already see in C but tab separated and well formated").
-- In combat the game hides some of them ("secret" values): the last number we could read stays.
local _, FLT = ...
local function N(s) return s end

local S = {}
FLT.Ess.CharStats = S

-- all results of a game function that can be read: numbers; a hidden or missing one = nil
local function get(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  for i = 2, 8 do if FLT.IsSecret(r[i]) or type(r[i]) ~= "number" then r[i] = nil end end
  return r[2], r[3], r[4], r[5], r[6], r[7], r[8]
end
local function add(...)
  local sum
  for i = 1, select("#", ...) do local v = select(i, ...); if v then sum = (sum or 0) + v end end
  return sum
end
local function rating(name) local id = _G[name]; return id and get(GetCombatRatingBonus, id) or nil end
local function dps(lo, hi, speed) return lo and hi and speed and speed > 0 and (lo + hi) / 2 / speed or nil end

-- { key, label, format, get, tooltip }; format: n = whole number, p = percent, d = one decimal, s = seconds
local TIP = {
  ap = N"14 attack power are one more damage per second with your weapon.",
  hit = N"From your gear and talents. Your weapon skill is not in this number.",
  regen = N"Mana you get back in 5 seconds while you have not cast for a moment.",
  cast = N"Mana you get back in 5 seconds while you are casting.",
  reduce = N"How much less physical damage you take from an attacker of your own level.",
}
local BASE = { N"Strength", N"Agility", N"Stamina", N"Intellect", N"Spirit" }
local SCHOOLS = { { 2, "holy", N"Holy" }, { 3, "fire", N"Fire" }, { 4, "nature", N"Nature" }, { 5, "frost", N"Frost" }, { 6, "shadow", N"Shadow" }, { 7, "arcane", N"Arcane" } }

local attributes, power, resist = {}, {}, {}
for i, name in ipairs(BASE) do
  attributes[i] = { "stat" .. i, name, "n", function() return (select(2, get(UnitStat, "player", i))) end, stat = i }
end
for _, s in ipairs(SCHOOLS) do
  power[#power + 1] = { "sp_" .. s[2], s[3], "n", function() return (get(GetSpellBonusDamage, s[1])) end }
  if s[1] > 2 then resist[#resist + 1] = { "res_" .. s[2], s[3], "n", function() return (select(2, get(UnitResistance, "player", s[1] - 1))) end } end
end

S.SHEETS = {
  { key = "general", label = N"General", groups = {
    { N"Attributes", attributes },
    { N"Health and power", {
      { "health", N"Health", "n", function() return (get(UnitHealthMax, "player")) end },
      { "mana", N"Mana, rage or energy", "n", function() return (get(UnitPowerMax, "player")) end },
      { "hp5", N"Health in 5 seconds", "n", function() local r = get(GetHealthRegen); return r and r * 5 end },
      { "mp5", N"Mana in 5 seconds", "n", function() local r = get(GetManaRegen); return r and r * 5 end, TIP.regen },
    } },
    { N"Other", {
      { "ilvl", N"Item level", "d", function() local all, on = get(GetAverageItemLevel); return on or all end },
      { "speed", N"Movement speed", "p0", function() local _, run = get(GetUnitSpeed, "player"); return run and run / 7 * 100 end },
    } },
  } },
  { key = "melee", label = N"Melee", groups = {
    { N"Main hand", {
      { "mlo", N"Damage, lowest", "n", function() return (get(UnitDamage, "player")) end },
      { "mhi", N"Damage, highest", "n", function() return (select(2, get(UnitDamage, "player"))) end },
      { "mspeed", N"Attack speed", "s", function() return (get(UnitAttackSpeed, "player")) end },
      { "mdps", N"Damage per second", "d", function() local lo, hi = get(UnitDamage, "player"); return dps(lo, hi, (get(UnitAttackSpeed, "player"))) end },
    } },
    { N"Off hand", {
      { "olo", N"Damage, lowest", "n", function() return (select(2, get(UnitAttackSpeed, "player"))) and (select(3, get(UnitDamage, "player"))) end },
      { "ohi", N"Damage, highest", "n", function() return (select(2, get(UnitAttackSpeed, "player"))) and (select(4, get(UnitDamage, "player"))) end },
      { "ospeed", N"Attack speed", "s", function() return (select(2, get(UnitAttackSpeed, "player"))) end },
      { "ohit", N"Hit chance", "p", function() return (select(2, get(UnitAttackSpeed, "player"))) and add(rating("CR_HIT_MELEE"), (get(GetOffhandHitModifier))) end, TIP.hit },
    } },
    { N"Power and chances", {
      { "ap", N"Attack power", "n", function() return add(get(UnitAttackPower, "player")) end, TIP.ap },
      { "mhit", N"Hit chance", "p", function() return add(rating("CR_HIT_MELEE"), (get(GetHitModifier))) end, TIP.hit },
      { "mcrit", N"Critical strike", "p", function() return (get(GetCritChance)) end },
      { "mhaste", N"Haste", "p", function() return (get(GetMeleeHaste)) end },
    } },
  } },
  { key = "ranged", label = N"Ranged", groups = {
    { N"Weapon", {
      { "rlo", N"Damage, lowest", "n", function() return (select(2, get(UnitRangedDamage, "player"))) end },
      { "rhi", N"Damage, highest", "n", function() return (select(3, get(UnitRangedDamage, "player"))) end },
      { "rspeed", N"Attack speed", "s", function() local v = get(UnitRangedDamage, "player"); return v and v > 0 and v or nil end },
      { "rdps", N"Damage per second", "d", function() local sp, lo, hi = get(UnitRangedDamage, "player"); return dps(lo, hi, sp) end },
    } },
    { N"Power and chances", {
      { "rap", N"Attack power", "n", function() return add(get(UnitRangedAttackPower, "player")) end, TIP.ap },
      { "rhit", N"Hit chance", "p", function() return add(rating("CR_HIT_RANGED"), (get(GetRangedHitModifier))) end, TIP.hit },
      { "rcrit", N"Critical strike", "p", function() return (get(GetRangedCritChance)) end },
      { "rhaste", N"Haste", "p", function() return add(get(GetRangedHaste)) end },
    } },
  } },
  { key = "spells", label = N"Spells", groups = {
    { N"Spell power", power },
    { N"Healing and chances", {
      { "heal", N"Healing power", "n", function() return (get(GetSpellBonusHealing)) end },
      { "shit", N"Hit chance", "p", function() return add(rating("CR_HIT_SPELL"), (get(GetSpellHitModifier))) end, TIP.hit },
      { "scrit", N"Critical strike", "p", function() return (get(GetSpellCritChance)) end },
      { "shaste", N"Haste", "p", function() return (get(UnitSpellHaste, "player")) end },
      { "spen", N"Spell penetration", "n", function() return (get(GetSpellPenetration)) end },
    } },
    { N"Mana", {
      { "mp5a", N"Mana in 5 seconds", "n", function() local r = get(GetManaRegen); return r and r * 5 end, TIP.regen },
      { "mp5b", N"While casting", "n", function() local _, r = get(GetManaRegen); return r and r * 5 end, TIP.cast },
    } },
  } },
  { key = "defense", label = N"Defense", groups = {
    { N"Armor", {
      { "armor", N"Armor", "n", function() return (select(2, get(UnitArmor, "player"))) end },
      { "reduce", N"Less physical damage", "p", function()
        local _, a = get(UnitArmor, "player")
        local lv = get(UnitLevel, "player")
        local r = a and lv and C_PaperDollInfo and get(C_PaperDollInfo.GetArmorEffectiveness, a, lv)
        return r and r * 100 or a and lv and a / (a + 400 + 85 * lv) * 100
      end, TIP.reduce },
      { "defense", N"Defense skill", "n", function() return add(get(UnitDefenseSkill, "player")) end },
    } },
    { N"Avoid and block", {
      { "dodge", N"Dodge", "p", function() return (get(GetDodgeChance)) end },
      { "parry", N"Parry", "p", function() return (get(GetParryChance)) end },
      { "block", N"Block", "p", function() return (get(GetBlockChance)) end },
      { "blockv", N"Damage blocked", "n", function() return (get(GetShieldBlock)) end },
    } },
    { N"Resistances", resist },
  } },
}

function S.Text(fmt, v)
  if not v then return "-" end
  if fmt == "p" then return string.format("%.2f%%", v) end
  if fmt == "p0" then return string.format("%.0f%%", v) end
  if fmt == "d" then return string.format("%.1f", v) end
  if fmt == "s" then return string.format("%.2f s", v) end
  v = math.floor(v + 0.5)
  return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v)
end

-- weapon skills, professions, languages ... as the game groups them: { { name, rows = { { name, rank, max, bonus } } } }
function S.Skills()
  local C, out, open = C_SkillInfo, {}, nil
  local count = C and C.GetNumSkillLines or GetNumSkillLines
  for i = 1, get(count) or 0 do
    local name, header, rank, max, bonus
    if C and C.GetSkillLineInfo then
      local ok, t = pcall(C.GetSkillLineInfo, i)
      if ok and type(t) == "table" then name, header, rank, max, bonus = t.name, t.isHeader, t.rank, t.maxRank, (t.modifier or 0) + (t.tempPoints or 0) end
    elseif GetSkillLineInfo then
      local n, h, _, r, temp, mod, m = GetSkillLineInfo(i)
      name, header, rank, max, bonus = n, h, r, m, (temp or 0) + (mod or 0)
    end
    name = FLT.Str(name)
    if name and header then open = { name = name, rows = {} }; out[#out + 1] = open
    elseif name and rank then
      if not open then open = { name = "", rows = {} }; out[#out + 1] = open end
      open.rows[#open.rows + 1] = { name, rank, max or 0, bonus or 0 }
    end
  end
  for i = #out, 1, -1 do if #out[i].rows == 0 then table.remove(out, i) end end
  return out
end

-- what one point of an attribute, one point of a rating gives this character, by the game (the Armory's changes, UI/GearStats.lua):
-- { critAgi, critInt, dodgeAgi, apStr, apAgi, rapAgi, hp, regen (mana in 5 seconds), hit, crit, haste, dodge, parry, block }; missing = not told
local RATES = { hit = "CR_HIT_MELEE", crit = "CR_CRIT_MELEE", haste = "CR_HASTE_MELEE", dodge = "CR_DODGE", parry = "CR_PARRY", block = "CR_BLOCK" }
function S.Rates()
  local function stat(i) return (select(2, get(UnitStat, "player", i))) end
  local function per(fn, i, factor) -- (the difference: the first points of an attribute can count for nothing)
    local now = stat(i)
    local a, b = get(fn, i, now), get(fn, i, now and now + 100)
    return a and b and (b - a) * (factor or 1) / 100 or nil
  end
  local function share(fn, i, factor) local n, v = stat(i), get(fn); return n and n > 0 and v and v * factor / n or nil end
  local hp, mod = get(UnitHPPerStamina, "player"), get(GetUnitMaxHealthModifier, "player")
  local out = { critAgi = per(GetCritChanceFromStat, 2, 100), critInt = per(GetSpellCritChanceFromStat, 4, 100),
    dodgeAgi = share(GetDodgeChanceFromAttribute, 2, 100), apStr = per(GetAttackPowerForStat, 1), apAgi = per(GetAttackPowerForStat, 2),
    rapAgi = per(GetRangedAttackPowerForStat, 2), hp = hp and hp > 0 and hp * (mod and mod > 0 and mod or 1) or nil,
    regen = share(GetManaRegenFromSpirit, 5, 5) }
  for k, cr in pairs(RATES) do
    local v = _G[cr] and get(GetCombatRatingBonusForCombatRatingValue, _G[cr], 100)
    if v and v > 0 then out[k] = v / 100 end
  end
  return out
end

-- the played character's numbers now, kept with the character for the others: { at, v = { [key] = number }, skills, rates }
function S.Read()
  local W = type(OneForAllDB) == "table" and type(OneForAllDB.chars) == "table" and FLT.CharKey and OneForAllDB.chars[FLT.CharKey()]
  local d = type(W) == "table" and W or S
  local kept = type(d.stats) == "table" and d.stats or { v = {} }
  d.stats = kept
  local v, hidden = kept.v, false
  local locked = InCombatLockdown and InCombatLockdown()
  for _, sheet in ipairs(S.SHEETS) do
    for _, g in ipairs(sheet.groups) do
      for _, row in ipairs(g[2]) do
        local now = row[4]()
        if now ~= nil then v[row[1]] = math.floor(now * 100 + 0.5) / 100
        elseif not locked then v[row[1]] = nil else hidden = true end
      end
    end
  end
  local rates = S.Rates()
  kept.rates = kept.rates or {}
  for k, r in pairs(rates) do kept.rates[k] = r end
  local skills = S.Skills()
  if #skills > 0 then kept.skills = skills end -- (nothing right after the login: the last list stays)
  kept.at = time()
  return kept, hidden
end
-- the character shown in the window's header: his numbers and whether he is the played one
function S.Get()
  local alt = FLT.Who and FLT.Who.Data and FLT.Who.Data()
  if alt then return type(alt.stats) == "table" and alt.stats or nil, false end
  local kept, hidden = S.Read()
  return kept, true, hidden
end

-- LIFETIME: the game's own statistics (kills, deaths, quests, gold ...) of the played character, by the game's categories:
-- { { name, rows = { { name, value } } } }. A value the game has not counted yet ("--") is left out.
function S.Lifetime()
  local out, byID = {}, {}
  if GetStatisticsCategoryList and GetCategoryInfo and GetCategoryNumAchievements and GetStatistic then
    local ok, list = pcall(GetStatisticsCategoryList)
    for _, id in ipairs(ok and type(list) == "table" and list or {}) do
      local okC, name, parent = pcall(GetCategoryInfo, id)
      name = okC and FLT.Str(name)
      if name then byID[id] = { name = name, parent = parent, rows = {} }; out[#out + 1] = byID[id] end
      for i = 1, name and get(GetCategoryNumAchievements, id) or 0 do
        local okS, value, skip, stat = pcall(GetStatistic, id, i)
        value = okS and not skip and FLT.Str(value)
        if value and value ~= "--" and value ~= "" and stat then
          local okA, _, label = pcall(GetAchievementInfo, stat)
          label = okA and FLT.Str(label)
          if label then byID[id].rows[#byID[id].rows + 1] = { label, value } end
        end
      end
    end
  end
  local got = {}
  for _, c in ipairs(out) do
    local up = c.parent and byID[c.parent]
    if #c.rows > 0 then got[#got + 1] = { name = up and up ~= c and (up.name .. ": " .. c.name) or c.name, rows = c.rows } end
  end
  return got
end
-- honorable kills: { { label, value } }
function S.Honor()
  local rows = {}
  local kills, best = get(GetPVPLifetimeStats)
  if kills then rows[#rows + 1] = { N"Honorable kills", S.Text("n", kills) } end
  local y = get(GetPVPYesterdayStats)
  if y then rows[#rows + 1] = { N"Honorable kills yesterday", S.Text("n", y) } end
  local s = get(GetPVPSessionStats)
  if s then rows[#rows + 1] = { N"Honorable kills today", S.Text("n", s) } end
  local title = best and best > 0 and GetPVPRankInfo and select(2, pcall(GetPVPRankInfo, best))
  if FLT.Str(title) then rows[#rows + 1] = { N"Highest rank", title } end
  return rows
end
