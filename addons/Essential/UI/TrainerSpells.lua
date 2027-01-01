local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)

-- "What can I learn next": spells and ranks a class trainer teaches. For your
-- own class everything you do not know yet up to level 60 (own race only);
-- any other class can be picked at the top and shows its whole list.
-- Opened from the spellbook button in the Talents tab.
-- Spell list: Data/TrainerSpells.lua (generated from the Forever client data).
-- Known spells are read from your spellbook. Training costs are not in the
-- client data: they are remembered when you open a class trainer
-- (OneForAllDB.trainerCosts[class]["Name|rank"] = { c = copper, l = level }).
-- Spells taught by a quest instead of the trainer get a yellow "!".

local CLASS_TEX = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local QUEST_TEX = "Interface\\GossipFrame\\AvailableQuestIcon"
local CLASSES = {
  { id = 1, token = "WARRIOR", name = "Warrior" }, { id = 2, token = "PALADIN", name = "Paladin" },
  { id = 3, token = "HUNTER", name = "Hunter" },   { id = 4, token = "ROGUE", name = "Rogue" },
  { id = 5, token = "PRIEST", name = "Priest" },   { id = 7, token = "SHAMAN", name = "Shaman" },
  { id = 8, token = "MAGE", name = "Mage" },       { id = 9, token = "WARLOCK", name = "Warlock" },
  { id = 11, token = "DRUID", name = "Druid" },
}
local function classByID(id) for _, c in ipairs(CLASSES) do if c.id == id then return c end end end
local function className(c) return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[c.token]) or c.name end
-- names the client knows (spells) or that we translate (class quest milestones, Data/ClassQuests.lua) (6.2.0)
local function client() return FLT.ClientTexts and FLT.ClientTexts() end
local function _words() return N"Defensive Stance", N"Berserker Stance", N"Whirlwind Axe", N"Redemption", N"Verigan's Fist",
  N"Summon Warhorse", N"Summon Charger", N"Tame Beast", N"Rhok'delar", N"Poisons", N"Racial spell (level 10)",
  N"Racial spell (level 20)", N"Eye of Divinity", N"Earth Totem", N"Fire Totem", N"Water Totem", N"Air Totem", N"Mage's Wand",
  N"Summon Voidwalker", N"Summon Succubus", N"Summon Felhunter", N"Summon Felsteed", N"Inferno (Infernal)", N"Ritual of Doom",
  N"Summon Dreadsteed", N"Bear Form", N"Cure Poison", N"Aquatic Form" end

local _, myToken, myClass = UnitClass("player")
myClass = tonumber(myClass)
local dlg = { cls = myClass, mode = "spells" } -- the trainer window's class and view; mode: "spells" (the class trainer), "weapons" (weapon masters, 5.7.3, user 25.10.), "quests",
-- "pet" (hunters only: Pet Trainer skills and the pet trainers, 6.2.2, user 09.11.), "demon" (warlocks only: the demon
-- grimoires and the demon trainers, 6.8.0-beta2, user 02.12.2026)

local function curLevel() return UnitLevel and UnitLevel("player") or 1 end
local function curRaceID() return UnitRace and select(3, UnitRace("player")) end
local function curSide() return UnitFactionGroup and UnitFactionGroup("player") or "Alliance" end
-- a race mask (the client's PlayableRaceBit; the Skyborne 95 / 96 have the bits 32 / 33) and a race
local function raceOK(mask, raceID)
  if not mask or mask == 0 or not raceID then return true end
  local bit = 2 ^ (({ [95] = 32, [96] = 33 })[raceID] or (raceID - 1))
  return math.floor(mask / bit) % 2 == 1
end

local function classIconCoords(token)
  local tc = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[token]
  if not tc then return nil end
  local dx, dy = (tc[2] - tc[1]) * 0.06, (tc[4] - tc[3]) * 0.06
  return tc[1] + dx, tc[2] - dx, tc[3] + dy, tc[4] - dy
end

local function costsDB(token)
  if type(OneForAllDB) ~= "table" or not token then return {} end
  -- 6.2.9 (Discord 14.11., druids: "Swipe Rank 1 at level 54"): 6.2.8 saved the level and fee of a spell's highest rank
  -- under its rank 1 (see serviceSpellID); those values are dropped once and read again at the next trainer visit
  if (OneForAllDB.trainerCostsV or 1) < 2 then OneForAllDB.trainerCosts = nil; OneForAllDB.trainerCostsV = 2 end
  OneForAllDB.trainerCosts = OneForAllDB.trainerCosts or {}
  OneForAllDB.trainerCosts[token] = OneForAllDB.trainerCosts[token] or {}
  return OneForAllDB.trainerCosts[token]
end

local function rankOf(text)
  return tonumber(type(text) == "string" and text:match("(%d+)") or nil) or 0
end

-- spells the spellbook drops once a later one is learned: id -> the later spell's id
local SUPERSEDED = { [5487] = 9634 } -- Bear Form -> Dire Bear Form
-- spellbook: highest known rank per spell name
local function knownSpells()
  local known = {}
  local book = BOOKTYPE_SPELL or "spell"
  if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
    for tab = 1, GetNumSpellTabs() do
      local _, _, offset, num = GetSpellTabInfo(tab)
      for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
        local name, sub = GetSpellBookItemName(i, book)
        if name then
          local r = rankOf(sub)
          if (known[name] or -1) < r then known[name] = r end
        end
      end
    end
  end
  return known
end

local function money(c) return FLT.Ess.Money(c) end

-- learn costs (and the real level) while a class trainer of your class is open
-- the spell behind a trainer line, read from a hidden tooltip (names and rank
-- texts are not reliable enough to match our list)
-- 6.2.8 (Discord FatPunk 13.11.: "Freeze when visiting the trainer"): building a tooltip per line is slow, so each line's
-- spell ID is read once per trainer visit (keyed by name and rank text; wiped when the trainer opens / closes)
local scanTip
local idCache = {}
-- 6.2.9: the key also holds the level and the fee - the Forever client gives no rank text, so name and rank text alone
-- were the same for every rank and all ranks got the first rank's spell ID (Discord 14.11.: Swipe Rank 1 listed at 54)
local function serviceSpellID(i)
  local name, sub = GetTrainerServiceInfo(i)
  local lvl = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i)
  local cost = GetTrainerServiceCost and GetTrainerServiceCost(i)
  local key = name and (name .. "|" .. tostring(sub) .. "|" .. tostring(lvl) .. "|" .. tostring(cost))
  if key and idCache[key] ~= nil then return idCache[key] or nil end
  if not scanTip then
    scanTip = CreateFrame("GameTooltip", "OneForAllTrainerScanTip", nil, "GameTooltipTemplate")
  end
  local id
  pcall(function()
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:SetTrainerService(i)
    id = select(2, scanTip:GetSpell())
    scanTip:Hide()
  end)
  id = tonumber(id)
  if key then idCache[key] = id or false end
  return id
end
-- Learn level of recipes (6.1.5, user 05.11.: not in the client data, the trainer knows it): read at a profession
-- trainer, kept in OneForAllDB.recipeLearn[profession][spellID] and filled into the recipe data (r.req) where it is missing
local function learnDB()
  if type(OneForAllDB) ~= "table" then return nil end
  OneForAllDB.recipeLearn = OneForAllDB.recipeLearn or {}
  return OneForAllDB.recipeLearn
end
function FLT.ApplyRecipeLearnLevels()
  local db, all = learnDB(), FLT.PROFESSION_RECIPES
  if not (db and all) then return end
  for prof, levels in pairs(db) do
    for _, r in ipairs(all[prof] or {}) do
      local lv = levels[r.s]
      -- rw = filled from web lists (6.1.8, tools/prof-sources/csv_levels.py): the trainer's value replaces it
      if lv and (not r.req or r.reqSeen or r.rw) then r.req, r.reqSeen = lv, true end
    end
  end
end
local byNameCache = {}
local function recipeByName(prof)
  local t = byNameCache[prof]
  if not t then
    t = {}
    for _, r in ipairs(FLT.PROFESSION_RECIPES[prof] or {}) do t[r.n] = r end
    byNameCache[prof] = t
  end
  return t
end
local function readProfTrainer(all)
  if not (GetTrainerServiceSkillReq and FLT.PROFESSION_RECIPES) then return end
  -- user 05.11.: learned recipes kept their "?" - the trainer list hides them (filter "already learned" off). On opening
  -- the trainer all filters are switched on for the read and set back right after (the restore fires TRAINER_UPDATE,
  -- which reads again without switching)
  -- 6.1.6 (Discord BCL 06.11.: "Missing on/off parameter in SetTrainerServiceTypeFilter"): the Forever client wants
  -- true / false, not 1 / 0; every switch is guarded - if the client refuses, the list is read as it is (like 6.1.4)
  local db = learnDB(); if not db then return end
  local saved
  if all and GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    saved = {}
    for _, t in ipairs({ "available", "unavailable", "used" }) do
      local ok, v = pcall(GetTrainerServiceTypeFilter, t)
      if ok and not (v == true or v == 1) and pcall(SetTrainerServiceTypeFilter, t, true) then saved[t] = true end
    end
  end
  local got = 0
  local ranks = {} -- 6.2.18-beta13: the profession ranks this trainer offers (Professions > Trainers): [bit] = true
  for i = 1, GetNumTrainerServices() do
    local name, _, category = GetTrainerServiceInfo(i)
    if name and category ~= "header" then
      local skill, rank = GetTrainerServiceSkillReq(i)
      rank = tonumber(rank)
      -- the trainer names the profession in the client's language ("Schneiderei"): our key (6.2.0)
      skill = FLT.ProfKey and FLT.ProfKey(skill) or skill
      -- a rank of the profession itself ("Mining" needing Mining 50 = Journeyman; Apprentice needs no skill)
      local pk = FLT.ProfKey and FLT.ProfKey(name)
      if pk then
        local req = (skill == pk and rank) or 0
        ranks[(req >= 200 and 8) or (req >= 125 and 4) or (req >= 50 and 2) or 1] = true
      end
      if type(skill) == "string" and rank then
        -- by name first (one table per profession, built once); the slow spell ID only when the name does not match
        local r = recipeByName(skill)[name]
        if not r then
          local id = serviceSpellID(i)
          if id then for _, x in ipairs(FLT.PROFESSION_RECIPES[skill] or {}) do if x.s == id then r = x; break end end end
        end
        if r then
          db[skill] = db[skill] or {}; db[skill][r.s] = rank; got = got + 1
          -- the fee as the trainer asks it (6.2.6, Skill-Up Helper; beats Data/ProfessionFees.lua)
          local cost = GetTrainerServiceCost and tonumber((GetTrainerServiceCost(i)))
          if cost and type(OneForAllDB) == "table" then
            OneForAllDB.trainerFees = OneForAllDB.trainerFees or {}
            local f = OneForAllDB.trainerFees[skill] or {}; OneForAllDB.trainerFees[skill] = f
            f[r.s] = cost
          end
        end
      end
    end
  end
  -- switch back only what was switched on above
  if saved then for t in pairs(saved) do pcall(SetTrainerServiceTypeFilter, t, false) end end
  if next(ranks) and type(OneForAllDB) == "table" then
    local guid = UnitGUID and UnitGUID("npc")
    local id = type(guid) == "string" and tonumber((select(6, strsplit("-", guid))))
    if id then
      OneForAllDB.trainerRanks = OneForAllDB.trainerRanks or {}
      local old, m = OneForAllDB.trainerRanks[id] or 0, 0
      for _, b in ipairs({ 1, 2, 4, 8 }) do if ranks[b] or math.floor(old / b) % 2 == 1 then m = m + b end end
      OneForAllDB.trainerRanks[id] = m
    end
  end
  if got > 0 then FLT.ApplyRecipeLearnLevels(); if FLT.RefreshProfessions then FLT.RefreshProfessions() end end
end

local trainerRaw = {}
local readThisVisit = false -- 6.2.8 (Discord Pylons 13.11.: every learned spell froze the game): read once per visit
local function readTrainer(show)
  if not GetNumTrainerServices or not GetTrainerServiceInfo then return end
  -- fees, levels and recipe levels do not change while you stand at the trainer: once per visit (the list can still be
  -- empty on TRAINER_SHOW - then the first TRAINER_UPDATE reads it)
  if readThisVisit then if FLT.RefreshTrainerSpells then FLT.RefreshTrainerSpells() end return end
  if (GetNumTrainerServices() or 0) == 0 then return end
  readThisVisit = true
  if IsTradeskillTrainer and IsTradeskillTrainer() then readProfTrainer(show); return end
  local db = costsDB(myToken)
  trainerRaw = {}
  for i = 1, GetNumTrainerServices() do
    local name, sub, category = GetTrainerServiceInfo(i)
    if name and category ~= "header" then
      local cost = GetTrainerServiceCost and GetTrainerServiceCost(i)
      local lvl = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i)
      local id = serviceSpellID(i)
      local e = {}
      if tonumber(cost) then e.c = cost end
      if tonumber(lvl) and lvl > 0 then e.l = lvl end
      db[name .. "|" .. rankOf(sub)] = e
      if id then db["#" .. id] = e end
      trainerRaw[#trainerRaw + 1] = { name, tostring(sub), tostring(category), tostring(cost), tostring(lvl), tostring(id) }
    end
  end
  if FLT.RefreshTrainerSpells then FLT.RefreshTrainerSpells() end
end

-- /ess trainer: what the last trainer visit read (for bug reports)
function FLT.PrintTrainerDebug()
  local say = FLT.Msg or print
  if #trainerRaw == 0 then say(L["Open your class trainer first, then type /ess trainer again."]); return end
  say(string.format(L["%d trainer lines read (name | rank text | type | cost | level | spell ID):"], #trainerRaw))
  for i = 1, math.min(12, #trainerRaw) do say("  " .. table.concat(trainerRaw[i], " | ")) end
end

local ev = CreateFrame("Frame")
-- not every event exists in every client (e.g. LEARNED_SPELL_IN_TAB is missing in Forever)
for _, e in ipairs({ "PLAYER_LOGIN", "TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "PLAYER_LEVEL_UP" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local updatePending = false
local function onEventSafe(_, event)
  if event == "PLAYER_LOGIN" then FLT.ApplyRecipeLearnLevels()
  elseif event == "TRAINER_SHOW" then idCache = {}; updatePending = false; readThisVisit = false; readTrainer(true)
  elseif event == "TRAINER_CLOSED" then idCache = {}; updatePending = false; readThisVisit = false
  elseif event == "TRAINER_UPDATE" then
    -- one purchase (and our own filter switching) fires several updates: read once, a moment after the last
    if updatePending then return end
    updatePending = true
    if C_Timer and C_Timer.After then
      C_Timer.After(0.5, function() if updatePending then updatePending = false; FLT.SafeCall("Trainer", readTrainer, false) end end)
    else updatePending = false; readTrainer(false) end
  elseif FLT.RefreshTrainerSpells then
    if C_Timer and C_Timer.After then C_Timer.After(0.3, FLT.RefreshTrainerSpells) else FLT.RefreshTrainerSpells() end
  end
end
ev:SetScript("OnEvent", function(...) FLT.SafeCall("Trainer", onEventSafe, ...) end)

-- the list: { level, spellID, name, rank, cost or nil, icon, quest, talent }, sorted by level.
-- Own class: only what is not known yet (up to level 60), own race only.
-- Other classes: everything.
-- a spell for one side only (race mask of the data, PlayableRaceBit): "Alliance" / "Horde", else nil.
-- Alliance: Human 0, Dwarf 2, Night Elf 3, Gnome 6, Skyborne High Order 32; Horde: Orc 1, Undead 4, Tauren 5, Troll 7,
-- Skyborne Windshaper 33 (the other bits are races of later games)
local A_BITS, H_BITS = { 0, 2, 3, 6, 32 }, { 1, 4, 5, 7, 33 }
local function hasBit(mask, list) for _, b in ipairs(list) do if math.floor(mask / 2 ^ b) % 2 == 1 then return true end end return false end
local function sideOnly(mask)
  if not mask or mask == 0 then return nil end
  local a, h = hasBit(mask, A_BITS), hasBit(mask, H_BITS)
  if a and not h then return "Alliance" elseif h and not a then return "Horde" end
end

-- your class: what you have not learned yet; another class: everything
local function spellList(cid)
  local c = classByID(cid)
  local list = FLT.TRAINER_SPELLS and FLT.TRAINER_SPELLS[cid] or {}
  local own = cid == myClass
  local known = own and knownSpells() or {}
  local raceID = tonumber((select(3, UnitRace("player"))))
  -- the race masks of the data use the client's PlayableRaceBit: race ID - 1 for Human ... Troll, the Skyborne have
  -- bits 32 / 33 (High Order 95, Windshaper 96; 6.2.2, Discord 08.11.: Alliance teleports for a Horde mage)
  local raceBit = raceID and 2 ^ (({ [95] = 32, [96] = 33 })[raceID] or (raceID - 1)) or 0
  local level = UnitLevel("player") or 1
  local maxLevel = 60
  local db = costsDB(c and c.token)
  local out = {}
  -- 6.1.9: the client names no ranks in the spellbook any more and calls only the highest rank "known", so rank 1
  -- came back as "not learned" once rank 2 was learned (Discord 07.11.). A known higher rank covers the lower ones.
  if own then
    for _, s in ipairs(list) do
      local id, name, rank = s[2], s[3], s[4]
      if rank > (known[name] or -1) then
        local ok, yes = pcall(IsSpellKnown or function() end, id)
        -- rogue poisons are recipes of the Poisons skill, not in the spellbook (6.2.2): IsPlayerSpell knows them
        if not (ok and yes) and IsPlayerSpell then ok, yes = pcall(IsPlayerSpell, id) end
        -- replaced in the spellbook by a later spell (6.2.10, Discord eclipsetech 15.11.: Bear Form quest listed again
        -- once Dire Bear Form was learned at 40)
        if not (ok and yes) and SUPERSEDED[id] then ok, yes = pcall(IsSpellKnown or function() end, SUPERSEDED[id]) end
        if ok and yes then known[name] = rank end
      end
    end
  end
  for _, s in ipairs(list) do
    local lvl, id, name, rank, race, talent, icon, quest = s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8]
    local learned = db["#" .. id] or db[name .. "|" .. rank]
    lvl = (learned and learned.l) or lvl
    local show = lvl <= maxLevel
    if own and show then
      local okRace = race == 0 or raceID == nil or (math.floor(race / raceBit) % 2 == 1)
      local have = known[name]
      local isKnown = have and have >= rank
      show = okRace and not isKnown and (not talent or have)
    end
    if show then out[#out + 1] = { lvl, id, name, rank, learned and learned.c, icon, quest, talent, race } end
  end
  table.sort(out, function(a, b)
    if a[1] ~= b[1] then return a[1] < b[1] end
    if a[3] ~= b[3] then return a[3] < b[3] end
    return a[4] < b[4]
  end)
  return out, level
end
-- the spell IDs of the class trainer's list (and the weapon skills, the demon summons) the played character knows: saved per
-- character (Characters.lua, d.spells)
local DEMON_SUMMON_IDS = { 688, 697, 712, 691 }
function FLT.TrainerKnownIDs()
  local list = FLT.TRAINER_SPELLS and FLT.TRAINER_SPELLS[myClass] or {}
  local book = knownSpells()
  local function knows(id)
    for _, fn in ipairs({ IsSpellKnown, IsPlayerSpell }) do
      local ok, yes = pcall(fn or function() end, id)
      if ok and yes then return true end
    end
    return false
  end
  local out, seen = {}, {}
  local function add(id) if not seen[id] then seen[id] = true; out[#out + 1] = id end end
  for _, s in ipairs(list) do
    local id, name, rank = s[2], s[3], s[4]
    if (book[name] or -1) >= rank or knows(id) or (SUPERSEDED[id] and knows(SUPERSEDED[id])) then add(id) end
  end
  for _, sid in pairs(FLT.WEAPON_SKILL_SPELL or {}) do if knows(sid) then add(sid) end end
  if myToken == "WARLOCK" then for _, id in ipairs(DEMON_SUMMON_IDS) do if knows(id) then add(id) end end end
  table.sort(out)
  return out
end
-- the spells of your class you could learn at the trainer right now (level reached, not known): count, list
-- (the info bar's "New trainer spells", 6.2.2; only called when the level or the spellbook changed)
function FLT.TrainerSpellsDue()
  local list, level = spellList(myClass)
  local due = {}
  for _, s in ipairs(list) do if s[1] <= level and not s[7] then due[#due + 1] = s end end
  return #due, due
end

local frame
local ROW_W = 412
local NAME_W = ROW_W - 122
local function createFrame()
  local f = CreateFrame("Frame", "OneForAllTrainerSpells", UIParent)
  f:SetSize(470, 632); f:SetPoint("CENTER", 0, 20)
  f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
  UI.Draggable(f)
  UI.PopupPanel(f)

  -- title: class crest in a gold frame, "Class trainer - Priest", subtitle
  local crestF = CreateFrame("Frame", nil, f); crestF:SetSize(46, 46); crestF:SetPoint("TOPLEFT", 16, -14)
  f.crest = crestF:CreateTexture(nil, "ARTWORK"); f.crest:SetPoint("TOPLEFT", 3, -3); f.crest:SetPoint("BOTTOMRIGHT", -3, 3)
  local cfr = crestF:CreateTexture(nil, "OVERLAY"); cfr:SetAllPoints(); FLT.SetTex(cfr, UI.ASSET_ROOT .. "talent_frame")
  f.title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", crestF, "TOPRIGHT", 12, -3)
  f.title:SetTextColor(FLT.TextC(1, 0.82, 0.20))
  do local font, _, flags = f.title:GetFont(); if font then f.title:SetFont(font, 20, flags) end end
  f.sub = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
  f.sub:SetTextColor(0.85, 0.82, 0.74)
  local close = UI.CloseButton(f); close:SetPoint("TOPRIGHT", -12, -12)

  -- class picker: one crest per class
  f.classButtons = {}
  local x = 16
  for _, c in ipairs(CLASSES) do
    local b = CreateFrame("Button", nil, f); b:SetSize(34, 34); b:SetPoint("TOPLEFT", x, -73); x = x + 37
    local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetPoint("TOPLEFT", 3, -3); ic:SetPoint("BOTTOMRIGHT", -3, 3)
    ic:SetTexture(CLASS_TEX)
    local l, r, tt, bo = classIconCoords(c.token)
    if l then ic:SetTexCoord(l, r, tt, bo) end
    local ring = b:CreateTexture(nil, "OVERLAY"); ring:SetAllPoints(); FLT.SetTex(ring, UI.ASSET_ROOT .. "talent_frame")
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); FLT.SetTex(hl, UI.ASSET_ROOT .. "talent_frame"); hl:SetAllPoints(); hl:SetBlendMode("ADD")
    hl:SetVertexColor(FLT.SkinC(1, 0.86, 0.40, 0.85)); b:SetHighlightTexture(hl)
    b.icon, b.ring = ic, ring
    b:SetScript("OnClick", function() dlg.cls = c.id; if f.sf then f.sf:SetVerticalScroll(0) end; FLT.RefreshTrainerSpells() end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(className(c), 1, 0.82, 0)
      GameTooltip:AddLine(c.id == myClass and L["Your class: what you can learn next"] or L["All spells this trainer teaches"], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.classButtons[c.id] = b
  end
  -- right of the classes, apart and in a box of their own so they do not look like an other class (user 25.10.):
  -- the class trainer's spells (book, default) or the weapon skills (sword)
  f.modeButtons = {}
  -- in a row of their own under the classes (user 27.10.: the window was too wide)
  x = 16
  -- no box around them, 30 % smaller than the class crests (user 27.10.)
  for _, m in ipairs({ { "spells", "Interface\\Icons\\INV_Misc_Book_09", N"Spells", N"What the class trainer teaches." },
      { "weapons", "Interface\\Icons\\INV_Sword_04", N"Weapon skills", N"Weapon skills this class can learn and where the weapon masters of your faction are." },
      { "quests", "Interface\\Icons\\INV_Scroll_03", N"Class quests", N"The important class quests (abilities, pets, class items): what you have done and where the next quest starts." },
      { "pet", "Interface\\Icons\\Ability_Hunter_BeastTraining", N"Pet training", N"What the pet trainers teach (Growl, Great Stamina, Natural Armor, resistances ...) and where the pet trainers of your faction are." },
      { "demon", "Interface\\Icons\\INV_Misc_Book_06", N"Grimoires", N"The demon grimoires: what your Imp, Voidwalker, Succubus and Felhunter can still learn, and where the demon trainers of your faction are." } }) do
    if m[1] == "demon" then x = x - 32 end -- in the place of "pet" (a class has only one of the two)
    local b = CreateFrame("Button", nil, f); b:SetSize(26, 26); b:SetPoint("TOPLEFT", x, -116); x = x + 32
    local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetPoint("TOPLEFT", 3, -3); ic:SetPoint("BOTTOMRIGHT", -3, 3)
    ic:SetTexture(m[2]); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ring = b:CreateTexture(nil, "OVERLAY"); ring:SetAllPoints(); FLT.SetTex(ring, UI.ASSET_ROOT .. "talent_frame")
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); FLT.SetTex(hl, UI.ASSET_ROOT .. "talent_frame"); hl:SetAllPoints(); hl:SetBlendMode("ADD")
    hl:SetVertexColor(FLT.SkinC(1, 0.86, 0.40, 0.85)); b:SetHighlightTexture(hl)
    b.icon, b.ring = ic, ring
    b:SetScript("OnClick", function() dlg.mode = m[1]; if f.sf then f.sf:SetVerticalScroll(0) end; FLT.RefreshTrainerSpells() end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L[m[3]], 1, 0.82, 0); GameTooltip:AddLine(L[m[4]], 1, 1, 1, true); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.modeButtons[m[1]] = b
  end
  local dv = f:CreateTexture(nil, "ARTWORK"); FLT.SetTex(dv, UI.ASSET_ROOT .. "divider_ornate"); dv:SetHeight(14)
  dv:SetPoint("TOPLEFT", 12, -146); dv:SetPoint("TOPRIGHT", -12, -146)

  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 14, -164); sf:SetPoint("BOTTOMRIGHT", -32, 62)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(ROW_W, 10); sf:SetScrollChild(child)
  if UI.AutoHideScrollBar then UI.AutoHideScrollBar(sf) end
  f.sf, f.child = sf, child

  -- footer: divider, total on the left, legend on the right
  local fdv = f:CreateTexture(nil, "ARTWORK"); FLT.SetTex(fdv, UI.ASSET_ROOT .. "divider_ornate"); fdv:SetHeight(14)
  fdv:SetPoint("BOTTOMLEFT", 12, 48); fdv:SetPoint("BOTTOMRIGHT", -12, 48)
  f.total = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); f.total:SetPoint("BOTTOMLEFT", 20, 22)
  f.legend = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.legend:SetPoint("BOTTOMRIGHT", -20, 23); f.legend:SetJustifyH("RIGHT")
  f.legend:SetText(string.format(L["%s = Quest     |cff9d9d9d?|r = cost not known yet"], "|T" .. QUEST_TEX .. ":14:12|t"))
  f.legend:SetTextColor(0.80, 0.77, 0.70)
  local lh = CreateFrame("Frame", nil, f); lh:SetAllPoints(f.legend)
  lh:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Costs"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Training costs are not part of the game data. They are filled in when you open your class trainer."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  lh:SetScript("OnLeave", function() GameTooltip:Hide() end)

  f.rows, f.heads, f.state = {}, {}, dlg
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllTrainerSpells") end
  f:SetScript("OnShow", function() FLT.RefreshTrainerSpells() end)
  f:Hide()
  return f
end

local ROW_H = 26
local function getRow(f, i)
  local r = f.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, f.child); r:SetSize(ROW_W, ROW_H - 2)
  r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.03)
  local hi = r:CreateTexture(nil, "HIGHLIGHT"); hi:SetAllPoints(); hi:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.12))
  local iconF = CreateFrame("Frame", nil, r); iconF:SetSize(22, 22); iconF:SetPoint("LEFT", 8, 0)
  r.icon = iconF:CreateTexture(nil, "ARTWORK"); r.icon:SetPoint("TOPLEFT", 2, -2); r.icon:SetPoint("BOTTOMRIGHT", -2, 2); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local ifr = iconF:CreateTexture(nil, "OVERLAY"); ifr:SetAllPoints(); FLT.SetTex(ifr, UI.ASSET_ROOT .. "talent_frame")
  ifr:SetVertexColor(FLT.SkinC(0.66, 0.48, 0.16, 0.98))
  -- yellow "!" on the icon: taught by a quest
  r.quest = iconF:CreateTexture(nil, "OVERLAY", nil, 2); r.quest:SetSize(10, 13); r.quest:SetPoint("BOTTOMRIGHT", 4, -3)
  r.quest:SetTexture(QUEST_TEX)
  r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.name:SetPoint("LEFT", 38, 0); r.name:SetWidth(NAME_W); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  do local font, _, flags = r.name:GetFont(); if font then r.name:SetFont(font, 12, flags) end end
  r.cost = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.cost:SetPoint("RIGHT", -10, 0); r.cost:SetJustifyH("RIGHT")
  -- weapon masters: map pin
  r.map = UI.GoldButton(r, L["Map"], 56, 18, UI.ASSET_ROOT .. "icon_map", 10); r.map:SetPoint("RIGHT", -8, 0); r.map:Hide()
  -- class quests: the chain popup of the Gear Planner (every step, done / in the log, Map per step)
  r.chain = UI.GoldButton(r, L["Chain"], 50, 18, nil, 10); r.chain:SetPoint("RIGHT", -(r.map:GetWidth() + 14), 0); r.chain:Hide()
  r.chain:SetScript("OnClick", function(self) if self.qid and FLT.ShowQuestChain then FLT.ShowQuestChain(self.qid) end end)
  r.chain:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Quest chain"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Every quest of the chain: green = done, yellow = in your quest log, Map = its quest giver."], 1, 1, 1, true); GameTooltip:Show()
  end)
  r.chain:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.map:SetScript("OnClick", function(self)
    local t = self.trainer
    if not (t and FLT.ShowOnMap) then return end
    local nm = FLT.Name and FLT.Name(t.name) or t.name
    FLT:ShowOnMap({ mapID = t.map, x = t.x, y = t.y, name = t.quest and string.format(L["%s (quest: %s)"], t.name, t.quest)
      or string.format(t.pet and L["%s (Pet Trainer)"] or t.demon and L["%s (Demon Trainer)"] or L["%s (Weapon Master)"], nm) })
  end)
  r:SetScript("OnEnter", function(self)
    if self.cq then
      local c, q = self.cq, self.cq.q
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L[c.milestone], 1, 0.82, 0)
      if c.finished then GameTooltip:AddLine(L["Done"], 0.35, 1, 0.45)
      elseif q then
        GameTooltip:AddLine(string.format(c.current and L["In your quest log: %s"] or (c.own and L["Next quest: %s"] or L["First quest: %s"]), q.name), 1, 1, 1, true)
        if q.giver and not c.current then GameTooltip:AddLine(string.format(L["Starts at %s"], q.giver), 1, 1, 1, true) end
        if (q.req or 0) > 0 then GameTooltip:AddLine(string.format(L["From level %d"], q.req), 0.8, 0.8, 0.8) end
      end
      if c.n > 1 then GameTooltip:AddLine(c.own and string.format(L["Chain of %d quests, %d done (button Chain)"], c.n, c.done) or string.format(L["Chain of %d quests (button Chain)"], c.n), 0.7, 0.7, 0.7, true) end
      GameTooltip:Show()
      return
    end
    if self.trainer then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(FLT.Name and FLT.Name(self.trainer.name) or self.trainer.name, 1, 0.82, 0)
      GameTooltip:AddLine(string.format(self.trainer.pet and L["Pet Trainer, %s"] or self.trainer.demon and L["Demon Trainer, %s"] or L["Weapon Master, %s"], FLT.ZoneName and FLT.ZoneName(self.trainer.city) or self.trainer.city), 1, 1, 1); GameTooltip:Show()
      return
    end
    if self.gr then FLT._grimoireTip(self, self.gr); return end
    if self.pa then -- a Pet Trainer skill rank (no spell ID in our data)
      local a, rk = self.pa.a, self.pa.r
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L[a.name] .. "  " .. string.format(L["Rank %s"], rk.rank), 1, 0.82, 0)
      if rk.desc and rk.desc ~= "" then GameTooltip:AddLine(FLT.LNum and FLT.LNum(rk.desc) or rk.desc, 1, 1, 1, true) end
      GameTooltip:AddLine(string.format(L["Pet level %s, %s training points"], rk.level or "?", rk.tp or 0), 0.8, 0.8, 0.8)
      GameTooltip:AddLine(L["Learned from any Pet Trainer."], 0.65, 0.85, 1, true)
      GameTooltip:Show()
      return
    end
    if not self.id then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then GameTooltip:SetText(self.label or "") end
    if self.questName then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(self.questName == "class quest" and L["Learned from a class quest, not at the trainer."]
        or string.format(L["Learned from the quest %s, not at the trainer."], self.questName), 1, 0.82, 0, true)
    end
    if self.talent then GameTooltip:AddLine(L["Higher rank of a talent: only when you have the talent."], 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.rows[i] = r
  return r
end

-- level band: warm gold bar with a thin frame (not collapsible, so no chevron)
local HEAD_H = 24
local function getHead(f, i)
  local h = f.heads[i]
  if h then return h end
  h = CreateFrame("Frame", nil, f.child); h:SetSize(ROW_W, HEAD_H)
  local base = h:CreateTexture(nil, "BACKGROUND"); base:SetPoint("TOPLEFT", 1, -1); base:SetPoint("BOTTOMRIGHT", -1, 1)
  base:SetColorTexture(1, 1, 1, 1)
  -- dark bronze with only a hint of gold (the plain gold looked too heavy)
  local r1, g1, b1 = FLT.SkinC(0.20, 0.15, 0.07)
  local r2, g2, b2 = FLT.SkinC(0.10, 0.08, 0.04)
  if base.SetGradient and CreateColor then
    pcall(base.SetGradient, base, "VERTICAL", CreateColor(r2, g2, b2, 0.92), CreateColor(r1, g1, b1, 0.92))
  else
    base:SetColorTexture(r1, g1, b1, 0.92)
  end
  for _, tx in ipairs(UI.OrnateFrame(h, h, 8, 1, "OVERLAY", 1) or {}) do tx:SetVertexColor(FLT.SkinC(0.70, 0.56, 0.32, 0.85)) end
  h.text = FLT.NewFS(h, nil, "OVERLAY", "GameFontNormalLarge"); h.text:SetPoint("LEFT", 12, 0)
  do local font, _, flags = h.text:GetFont(); if font then h.text:SetFont(font, 13, flags) end end
  h.right = FLT.NewFS(h, nil, "OVERLAY", "GameFontHighlightSmall"); h.right:SetPoint("RIGHT", -12, 0)
  f.heads[i] = h
  return h
end

-- headings and rows below each other, for every view of the window
local function layout(f)
  local y, ri, hi, stripe = 0, 0, 0, 0
  local o = {}
  function o.head(text, r, g, b, right)
    hi = hi + 1
    if hi > 1 then y = y - 6 end
    local h = getHead(f, hi)
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); y = y - HEAD_H - 2
    h.text:SetText(text); h.text:SetTextColor(r, g, b); h.right:SetText(right or ""); h:Show()
    stripe = 0
  end
  -- the heading of a level group ("now" = available now)
  function o.group(g, r, gr, b)
    if g == "now" then o.head(L["Available now"], 0.45, 1.00, 0.50) else o.head(string.format(L["Level %s"], g), r, gr, b) end
  end
  function o.row(label)
    ri = ri + 1; stripe = stripe + 1
    local row = getRow(f, ri)
    row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, y); y = y - ROW_H
    row.bg:SetAlpha(stripe % 2 == 1 and 1 or 0)
    row.id, row.label, row.questName, row.talent = nil, label, nil, nil
    row.quest:Hide(); row:Show()
    return row
  end
  -- a trainer with his city (and a note) and the Map button
  function o.trainer(t, icon, note)
    local row = o.row(t.name)
    row.trainer = t
    row.name:SetText((FLT.Name and FLT.Name(t.name) or t.name) .. "   |cff9d9d9d" .. (FLT.ZoneName and FLT.ZoneName(t.city) or t.city) .. "|r" .. (note or ""))
    row.name:SetTextColor(1, 1, 1)
    row.icon:SetTexture(icon); row.cost:SetText(""); row.map.trainer = t; row.map:Show()
  end
  function o.done() f.child:SetHeight(math.max(10, -y + 4)) end
  return o
end

local function spellIcon(id, fileID)
  if fileID and fileID > 0 then return fileID end
  local tex
  if C_Spell and C_Spell.GetSpellTexture then pcall(function() tex = C_Spell.GetSpellTexture(id) end) end
  if not tex and GetSpellTexture then pcall(function() tex = GetSpellTexture(id) end) end
  if not tex and GetSpellInfo then pcall(function() tex = select(3, GetSpellInfo(id)) end) end
  return tex or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function spellName(id)
  local n
  if C_Spell and C_Spell.GetSpellName then pcall(function() n = C_Spell.GetSpellName(id) end) end
  if not n and GetSpellInfo then pcall(function() n = GetSpellInfo(id) end) end
  return n
end
local function knowsSpell(id)
  local fn = IsPlayerSpell or IsSpellKnown
  if not fn then return false end
  local ok, v = pcall(fn, id)
  return ok and v and true or false
end

-- Weapon skills (5.7.3, user 25.10.): what the class can learn, each with the weapon masters of your faction
-- (Data/WeaponTrainers.lua). Your own class: learned skills only get a "Known" band.
local function refreshWeapons(f, c, own)
  local subs = FLT.CLASS_WEAPONS and FLT.CLASS_WEAPONS[c.token] or {}
  local side = curSide() == "Horde" and "H" or "A"
  local o, toLearn = layout(f), 0
  for _, sub in ipairs(subs) do
    local sid = FLT.WEAPON_SKILL_SPELL and FLT.WEAPON_SKILL_SPELL[sub]
    local name = (sid and spellName(sid)) or (FLT.WEAPON_SKILL_NAME and FLT.WEAPON_SKILL_NAME[sub]) or string.format(L["Weapon %s"], sub)
    local known = own and sid and knowsSpell(sid)
    local trainers = {}
    for _, t in ipairs(FLT.WEAPON_TRAINERS or {}) do
      if t.side == side then for _, k in ipairs(t.skills) do if k == sub then trainers[#trainers + 1] = t; break end end end
    end
    local right
    if known then right = "|cff59ff73" .. L["Known"] .. "|r"
    elseif #trainers == 0 then right = "|cff9d9d9d" .. (sub == 19 and L["From the start, no trainer"] or L["No weapon master of your faction"]) .. "|r"
    else right = sub == 6 and L["1 gold, from level 20"] or L["10 silver"]; toLearn = toLearn + 1 end
    local r, g, b = FLT.TextC(1, 0.84, 0.30)
    o.head(name, r, g, b, right)
    if not known then
      local wi = FLT.WEAPON_SKILL_ICON and FLT.WEAPON_SKILL_ICON[sub]
      local icon = wi and ("Interface\\Icons\\" .. wi) or (sid and spellIcon(sid)) or "Interface\\Icons\\INV_Sword_04"
      for _, t in ipairs(trainers) do o.trainer(t, icon) end
    end
  end
  o.done()
  f.total:SetText(own and (toLearn > 0 and string.format(L["%d weapon skills to learn"], toLearn) or L["You know every weapon skill of your class"]) or string.format(L["%d weapon skills"], #subs))
end

-- Class quests (5.7.3, user 27.10.): the important quests per class (Data/ClassQuests.lua), grouped by level like the
-- spells. Quest data, chains and the chain popup come from the Gear Planner (FLT.QuestInfo / QuestChain / ShowQuestChain).
-- A milestone can have several chains (one per race or home city, e.g. Voidwalker: Durotar for orcs and trolls,
-- Tirisfal for the undead): yours is the one with your progress, else the one that starts in your home zones.
local function questDone(id)
  local fn = FLT.IsQuestDoneReal or FLT.IsQuestDone -- (the played one, also while the header shows another character)
  return fn(FLT, id) and true or false
end
local SIDE_MASK = { Alliance = { 1, 3, 4, 7, 33 }, Horde = { 2, 5, 6, 8, 34 } } -- race bit + 1 (33 / 34 = Skyborne, 6.2.14)
local function forFaction(q, side)
  if not q.races or q.races == 0 then return true end
  for _, r in ipairs(SIDE_MASK[side] or {}) do if math.floor(q.races / 2 ^ (r - 1)) % 2 == 1 then return true end end
  return false
end

-- one milestone -> the chain to show: { final = id, steps = { id, ... }, done = n, finished, current, nextQ }
local function pickChain(m, own, home, side)
  local qs, isPre = {}, {}
  for id in m[4]:gmatch("%d+") do
    local q = FLT.QuestInfo(tonumber(id))
    if q and (own and raceOK(q.races, curRaceID()) or (not own and forFaction(q, side))) then qs[#qs + 1] = q end
  end
  for _, q in ipairs(qs) do
    for _, p in ipairs(q.one) do isPre[p] = true end
    for _, p in ipairs(q.all) do isPre[p] = true end
  end
  local best, bestScore
  for _, q in ipairs(qs) do
    if not isPre[q.id] then
      local c = { final = q.id, steps = {}, done = 0 }
      local score, homeStart = 0, false
      for i, ids in ipairs(FLT.QuestChain(q.id, home)) do
        local show = ids[1]
        for _, id in ipairs(ids) do
          if own and questDone(id) then show = id; break end
          if own and FLT.QuestInLog(id) then show = id end
        end
        c.steps[i] = show
        local info = FLT.QuestInfo(show)
        if own and questDone(show) then c.done = c.done + 1; score = score + 10
        elseif own and FLT.QuestInLog(show) then score = score + 5; c.current = c.current or info
        elseif not c.nextQ and not c.current then c.nextQ = info end
        if info and info.loc and home and home[info.loc.mapID] then score = score + 1; if i == 1 then homeStart = true end end
      end
      c.finished = own and questDone(q.id)
      if c.finished then score = score + 1000 end
      if homeStart then score = score + 3 end
      if not best or score > bestScore then best, bestScore = c, score end
    end
  end
  return best
end


local function refreshQuests(f, c, own)
  local list = FLT.CLASS_QUESTS and FLT.CLASS_QUESTS.milestones[c.token] or {}
  local raceID = curRaceID()
  local home = raceID and FLT.HOME_MAPS and FLT.HOME_MAPS[raceID]
  local side = curSide()
  local level = curLevel()
  -- the order of the spells view: available now, then by level; done ones at the end
  local entries = {}
  for i, m in ipairs(list) do
    local ch = FLT.QuestInfo and pickChain(m, own, home, side)
    if ch then
      local group = (own and ch.finished) and "done" or (own and m[2] <= level) and "now" or m[2]
      entries[#entries + 1] = { m = m, ch = ch, group = group, order = group == "now" and -1 or group == "done" and 999 or group, i = i }
    end
  end
  table.sort(entries, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.i < b.i end)
  local o, done, lastGroup = layout(f), 0, nil
  for _, e in ipairs(entries) do
    local m, ch = e.m, e.ch
    if e.group ~= lastGroup then
      lastGroup = e.group
      if e.group == "done" then o.head(L["Done"], 0.45, 1.00, 0.50) else o.group(e.group, FLT.TextC(1, 0.84, 0.30)) end
    end
    if ch.finished then done = done + 1 end
    local row = o.row(m[1])
    local q = ch.finished and FLT.QuestInfo(ch.final) or ch.current or ch.nextQ or FLT.QuestInfo(ch.steps[1])
    row.cq = { milestone = m[1], q = q, current = ch.current ~= nil, finished = ch.finished, n = #ch.steps, done = ch.done, own = own }
    local what = ""
    if not ch.finished and q then
      what = ch.current and ("   |cffffd200" .. q.name .. "|r") or ("   |cff9d9d9d" .. q.name .. "|r")
    end
    row.name:SetWidth(NAME_W - 80); row.name:SetText(L[m[1]] .. what)
    if ch.finished then row.name:SetTextColor(0.55, 0.85, 0.55)
    elseif e.group == "now" or not own then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.80, 0.78, 0.72) end
    row.icon:SetTexture("Interface\\Icons\\" .. m[3])
    row.quest:SetShown(not ch.finished)
    -- right: progress, Chain, Map (the giver of the next quest)
    row.chain.qid = ch.final; row.chain:SetShown(#ch.steps > 1)
    local mapQ = not ch.finished and not ch.current and q and q.loc and q or nil
    if mapQ then row.map.trainer = { map = mapQ.loc.mapID, x = mapQ.loc.x, y = mapQ.loc.y, name = mapQ.giver or mapQ.name, quest = mapQ.name }; row.map:Show() end
    -- done rows have no Chain / Map buttons: "Done" sits at the right edge (user 07.11.)
    row.cost:ClearAllPoints(); row.cost:SetPoint("RIGHT", ch.finished and -10 or -128, 0)
    if ch.finished then row.cost:SetText("|cff59ff73" .. L["Done"] .. "|r")
    elseif own and #ch.steps > 1 then row.cost:SetText((ch.done > 0 and "|cffffd200" or "|cff9d9d9d") .. ch.done .. " / " .. #ch.steps .. "|r")
    else row.cost:SetText("") end
  end
  if #entries == 0 then o.head(L["No class quests for your faction"], 0.75, 0.75, 0.75) end
  o.done()
  local total = own and string.format(L["%d of %d done"], done, #entries) or string.format(L["%d class quests"], #entries)
  f.total:SetText(total)
end

-- Pet training (6.2.2, user 09.11.): hunters only. The ranks of the Pet Trainer skills (Data/HunterPets.lua, source
-- "trainer") by level like the spells - your own: what Beast Training does not list yet (FLT:HasPetRank, read by
-- UI/HunterPets.lua) - then the pet trainers of your faction with a Map button (Data/PetTrainers.lua). Costs are read
-- at a pet trainer like at the class trainer (readTrainer keeps them under the hunter's costs).
local function hasPetRank(name, rank) return FLT.HasPetRank and FLT:HasPetRank(name, rank) or false end
local function petScanned() return type(OneForAllCharDB) == "table" and OneForAllCharDB.petAbilitiesScanned and true or false end
local function refreshPet(f, c, own)
  local level = curLevel()
  local db = costsDB(c.token)
  local list = {}
  for _, a in ipairs(FLT.PET_ABILITIES or {}) do
    if a.source == "trainer" then
      for _, rk in ipairs(a.ranks or {}) do -- every rank you do not have yet, also a lower one (6.2.11: ranks are learned one by one)
        if not (own and hasPetRank(a.name, rk.rank)) then list[#list + 1] = { lvl = rk.level or 1, a = a, r = rk } end
      end
    end
  end
  table.sort(list, function(x, y)
    if x.lvl ~= y.lvl then return x.lvl < y.lvl end
    if x.a.name ~= y.a.name then return x.a.name < y.a.name end
    return x.r.rank < y.r.rank
  end)
  local o, lastGroup = layout(f), nil
  local nowCount, nowCost, nowUnknown = 0, 0, 0
  for _, e in ipairs(list) do
    local group = (own and e.lvl <= level) and "now" or e.lvl
    if group ~= lastGroup then
      lastGroup = group
      o.group(group, FLT.SkinC(1, 0.84, 0.30))
    end
    local row = o.row(e.a.name)
    row.pa = e
    local tp = (e.r.tp or 0) > 0 and ("   |cff9d9d9d" .. string.format(L["%s TP"], e.r.tp) .. "|r") or ""
    row.name:SetText(L[e.a.name] .. "   |cff9d9d9d" .. string.format(L["Rank %s"], e.r.rank) .. "|r" .. tp)
    if group == "now" or not own then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.80, 0.78, 0.72) end
    row.icon:SetTexture("Interface\\Icons\\" .. e.a.icon)
    local learned = db[L[e.a.name] .. "|" .. e.r.rank] or db[e.a.name .. "|" .. e.r.rank]
    local cost = learned and learned.c
    row.cost:SetText(cost and money(cost) or "|cff9d9d9d?|r")
    if group == "now" then nowCount = nowCount + 1; if cost then nowCost = nowCost + cost else nowUnknown = nowUnknown + 1 end end
  end
  if #list == 0 then o.head(L["Nothing left to learn"], 0.75, 0.75, 0.75) end
  -- the pet trainers of your faction (both sides: Zephras Isle)
  local side = curSide() == "Horde" and "H" or "A"
  local first = true
  for _, t in ipairs(FLT.PET_TRAINERS or {}) do
    if t.side:find(side, 1, true) then
      if first then first = false; o.head(L["Pet trainers of your faction"], FLT.SkinC(1, 0.84, 0.30)) end
      t.pet = true
      o.trainer(t, "Interface\\Icons\\Ability_Hunter_BeastTraining")
    end
  end
  o.done()
  if not own then f.total:SetText(string.format(L["%d pet skills and ranks"], #list))
  elseif nowCount > 0 then f.total:SetText(string.format(L["Available now: %d  |  Cost: %s%s"], nowCount, money(nowCost), nowUnknown > 0 and " + ?" or ""))
  else f.total:SetText(L["Nothing to learn at the trainer right now"]) end
end

-- Grimoires (6.8.0-beta2, user 02.12.2026: "die buecher fuer die warlock pets ... separat bitte mit eigenem icon"):
-- warlocks only. The demon grimoires (Data/WarlockGrimoires.lua) by level like the pet training - your own: what your
-- demons have not learned yet (read from the summoned demon, OneForAllCharDB.demonKnown) - then the demon trainers of
-- your faction with a Map button.
local function _demonWords() return N"Imp", N"Voidwalker", N"Succubus", N"Felhunter" end
-- rank 1 that every demon knows from the start (tells which demon is out) and the warlock's summon spell
local DEMON_BASE = { Imp = 3110, Voidwalker = 3716, Succubus = 7814, Felhunter = 19505 }
local DEMON_SUMMON = { Imp = 688, Voidwalker = 697, Succubus = 712, Felhunter = 691 }
local DEMON_ORDER = { "Imp", "Voidwalker", "Succubus", "Felhunter" }
local function petKnows(id)
  if not IsSpellKnown then return false end
  local ok, v = pcall(IsSpellKnown, id, true)
  return ok and v and true or false
end
-- the spell IDs of the demon that is out: its spellbook and its action bar (6.9.0-beta5, Discord puz0tron 04.12.: grimoires learned
-- earlier stayed on the list and "Summon once: Imp, Voidwalker" stayed after summoning - the client calls only the highest rank
-- "known", so asking for rank 1 (which told us the demon) or a lower rank said no)
local petIds = {}
local function readPetSpells()
  wipe(petIds)
  local SB = type(C_SpellBook) == "table" and C_SpellBook or nil
  local bank = type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Pet or nil
  local okN, n = pcall(function() return (SB and SB.HasPetSpells and SB.HasPetSpells()) or (HasPetSpells and HasPetSpells()) or 0 end)
  n = okN and tonumber(n) or 0
  for i = 1, n do
    local id
    if SB and SB.GetSpellBookItemInfo and bank then
      local ok, info = pcall(SB.GetSpellBookItemInfo, i, bank)
      if ok and type(info) == "table" then id = info.spellID or (info.actionID and info.actionID % 0x1000000) end
    elseif GetSpellBookItemInfo then
      local ok, _, sid = pcall(GetSpellBookItemInfo, i, "pet")
      if ok and type(sid) == "number" then id = sid % 0x1000000 end
    end
    if type(id) == "number" then petIds[id] = true end
  end
  if GetPetActionInfo then
    for i = 1, tonumber(NUM_PET_ACTION_SLOTS) or 10 do
      local ok, _, _, _, _, _, _, sid = pcall(GetPetActionInfo, i)
      if ok and type(sid) == "number" then petIds[sid] = true end
    end
  end
end
-- what the summoned demon knows, kept per character (each demon only while it is out)
local function scanDemon()
  local db = OneForAllCharDB
  if type(db) ~= "table" or not FLT.WARLOCK_GRIMOIRES then return end
  db.demonKnown, db.demonSeen = db.demonKnown or {}, db.demonSeen or {}
  readPetSpells()
  local function has(id) return petIds[id] or petKnows(id) end
  -- which demon: its rank 1 spell, or any of its grimoire spells (a higher rank replaced rank 1)
  local seen
  for demon, id in pairs(DEMON_BASE) do if has(id) then seen = demon end end
  if not seen then
    for _, e in ipairs(FLT.WARLOCK_GRIMOIRES) do if has(e.spell) then seen = e.demon; break end end
  end
  if not seen then return end
  db.demonSeen[seen] = true
  for _, e in ipairs(FLT.WARLOCK_GRIMOIRES) do
    if e.demon == seen and not db.demonKnown[e.spell] and has(e.spell) then db.demonKnown[e.spell] = true end
  end
end
local function sideOf() return UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A" end

function FLT._grimoireTip(owner, e)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, e.item)) then GameTooltip:SetText(spellName(e.spell) or e.name) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(string.format(L["Teaches your %s. From level %d."], L[e.demon], e.lvl), 1, 0.82, 0, true)
  local side, names = sideOf(), {}
  for _, i in ipairs(e.v or {}) do
    local t = FLT.DEMON_TRAINERS and FLT.DEMON_TRAINERS[i]
    if t and t.side:find(side, 1, true) then names[#names + 1] = (FLT.Name and FLT.Name(t.name) or t.name) .. " (" .. (FLT.ZoneName and FLT.ZoneName(t.city) or t.city) .. ")" end
  end
  if #names > 0 then GameTooltip:AddLine(string.format(L["Sold by: %s"], table.concat(names, ", ")), 1, 1, 1, true) end
  local db = type(OneForAllCharDB) == "table" and OneForAllCharDB or {}
  if e.own and not (db.demonSeen or {})[e.demon] then
    GameTooltip:AddLine(string.format(L["Summon your %s once so Essentials Forever knows what it has learned."], L[e.demon]), 0.65, 0.85, 1, true)
  end
  GameTooltip:Show()
end

local function refreshDemon(f, c, own)
  local level = curLevel()
  local db = type(OneForAllCharDB) == "table" and OneForAllCharDB or {}
  local known = own and db.demonKnown or {}
  -- a known rank means the lower ranks are known too
  local top = {}
  for _, e in ipairs(FLT.WARLOCK_GRIMOIRES or {}) do
    if known[e.spell] and e.rank > (top[e.name] or -1) then top[e.name] = e.rank end
  end
  local list = {}
  for _, e in ipairs(FLT.WARLOCK_GRIMOIRES or {}) do -- (sorted by level in the data file)
    if not (top[e.name] and e.rank <= top[e.name]) then e.own = own; list[#list + 1] = e end
  end
  local o, lastGroup = layout(f), nil
  local nowCount, nowCost = 0, 0
  -- your own demons you have but never summoned since: their ranks are not known yet
  if own then
    local miss = {}
    for _, d in ipairs(DEMON_ORDER) do
      if not (db.demonSeen or {})[d] and knowsSpell(DEMON_SUMMON[d]) then miss[#miss + 1] = L[d] end
    end
    if #miss > 0 then o.head(string.format(L["Summon once: %s"], table.concat(miss, ", ")), 0.65, 0.85, 1) end
  end
  for _, e in ipairs(list) do
    local group = (own and e.lvl <= level) and "now" or e.lvl
    if group ~= lastGroup then
      lastGroup = group
      o.group(group, FLT.SkinC(1, 0.84, 0.30))
    end
    local row = o.row(e.name)
    row.gr = e
    local rk = e.rank > 0 and ("   |cff9d9d9d" .. string.format(L["Rank %s"], e.rank) .. "|r") or ""
    row.name:SetText((spellName(e.spell) or e.name) .. rk .. "   |cffa38ad6" .. L[e.demon] .. "|r")
    if group == "now" or not own then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.80, 0.78, 0.72) end
    row.icon:SetTexture(spellIcon(e.spell))
    row.cost:SetText(money(e.cost))
    if group == "now" then nowCount = nowCount + 1; nowCost = nowCost + e.cost end
  end
  if #list == 0 then o.head(L["Nothing left to learn"], 0.75, 0.75, 0.75) end
  -- the demon trainers of your faction; those outside the capitals sell the grimoires of some demons only
  local side, first = curSide() == "Horde" and "H" or "A", true
  local sells = {}
  for _, e in ipairs(FLT.WARLOCK_GRIMOIRES or {}) do
    for _, i in ipairs(e.v or {}) do sells[i] = sells[i] or {}; sells[i][e.demon] = true end
  end
  for i, t in ipairs(FLT.DEMON_TRAINERS or {}) do
    if t.side:find(side, 1, true) then
      if first then first = false; o.head(L["Demon trainers of your faction"], FLT.SkinC(1, 0.84, 0.30)) end
      t.demon = true
      local only = {}
      for _, d in ipairs(DEMON_ORDER) do if (sells[i] or {})[d] then only[#only + 1] = L[d] end end
      local note = (#only > 0 and #only < #DEMON_ORDER) and ("  |cffa38ad6" .. string.format(L["(%s only)"], table.concat(only, ", ")) .. "|r") or ""
      o.trainer(t, "Interface\\Icons\\INV_Misc_Book_06", note)
    end
  end
  o.done()
  if not own then f.total:SetText(string.format(L["%d grimoires"], #list))
  elseif nowCount > 0 then f.total:SetText(string.format(L["Available now: %d  |  Cost: %s%s"], nowCount, money(nowCost), ""))
  else f.total:SetText(L["Nothing to buy at the demon trainer right now"]) end
end

-- read the summoned demon when it comes out or learns something (warlocks only, once a moment after a burst)
if myToken == "WARLOCK" then
  local dev, pending = CreateFrame("Frame"), false
  for _, e in ipairs({ "UNIT_PET", "PET_BAR_UPDATE" }) do pcall(dev.RegisterEvent, dev, e) end
  dev:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_PET" and unit ~= "player" then return end
    if pending then return end
    pending = true
    C_Timer.After(1, function()
      pending = false
      scanDemon()
      FLT.RefreshTrainerSpells()
    end)
  end)
end

-- draws the trainer window; f.state = { cls = class ID, mode = view }
local function drawView(f)
  local st = f.state
  local c = classByID(st.cls) or classByID(myClass) or CLASSES[1]
  st.cls = c.id
  local own = c.id == myClass -- your progress; another class: everything it teaches
  local l, r, tt, b = classIconCoords(c.token)
  f.crest:SetTexture(CLASS_TEX); if l then f.crest:SetTexCoord(l, r, tt, b) end
  for id, btn in pairs(f.classButtons) do
    local on = id == c.id
    btn.icon:SetAlpha(on and 1 or 0.6); FLT.Desat(btn.icon, not on)
    if on then btn.ring:SetVertexColor(FLT.SkinC(1, 0.84, 0.36, 1)) else btn.ring:SetVertexColor(FLT.SkinC(0.55, 0.42, 0.22, 1)) end
  end
  -- Pet training only for hunters: picking another class goes back to the spells
  if st.mode == "pet" and c.token ~= "HUNTER" then st.mode = "spells" end
  if st.mode == "demon" and c.token ~= "WARLOCK" then st.mode = "spells" end
  f.modeButtons.pet:SetShown(c.token == "HUNTER")
  f.modeButtons.demon:SetShown(c.token == "WARLOCK")
  for key, btn in pairs(f.modeButtons) do
    local on = key == st.mode
    btn.icon:SetAlpha(on and 1 or 0.6); FLT.Desat(btn.icon, not on)
    if on then btn.ring:SetVertexColor(FLT.SkinC(1, 0.84, 0.36, 1)) else btn.ring:SetVertexColor(FLT.SkinC(0.55, 0.42, 0.22, 1)) end
  end
  for _, row in ipairs(f.rows) do row:Hide(); row.trainer, row.cq, row.pa, row.gr = nil, nil, nil, nil; row.map:Hide(); row.map.trainer = nil; row.chain:Hide(); row.cost:ClearAllPoints(); row.cost:SetPoint("RIGHT", -10, 0); row.name:SetWidth(NAME_W) end
  for _, h in ipairs(f.heads) do h:Hide() end
  if st.mode == "quests" then
    f.title:SetText(string.format(L["Class quests - %s"], className(c)))
    f.sub:SetText(own and L["Your progress and where the next quest starts"] or L["The important quests of this class"])
    f.legend:Hide()
    refreshQuests(f, c, own)
    return
  end
  if st.mode == "pet" then
    f.title:SetText(L["Pet training"])
    f.sub:SetText(own and (petScanned() and L["What you can still learn for your pet, and where"]
      or L["Open Beast Training once so Essentials Forever knows your ranks"]) or L["What the pet trainers teach, and where (your faction)"])
    f.legend:Hide()
    refreshPet(f, c, own)
    return
  end
  if st.mode == "demon" then
    f.title:SetText(L["Grimoires"])
    f.sub:SetText(own and L["What your demons can still learn, and where (your faction)"] or L["The demon grimoires, and where (your faction)"])
    f.legend:Hide()
    refreshDemon(f, c, own)
    return
  end
  if st.mode == "weapons" then
    f.title:SetText(string.format(L["Weapon skills - %s"], className(c)))
    f.sub:SetText(own and L["What you can still learn, and where (your faction)"] or L["What this class can learn, and where (your faction)"])
    f.legend:Hide()
    refreshWeapons(f, c, own)
    return
  end
  f.legend:Show()
  local list, level = spellList(c.id)
  local mySide = UnitFactionGroup and UnitFactionGroup("player")
  f.title:SetText(string.format(L["Class trainer - %s"], className(c)))
  if own then f.sub:SetText(L["Spells and ranks you have not learned yet, up to level 60"])
  else f.sub:SetText(L["Everything this trainer teaches, level 1 to 60"]) end
  local o, lastGroup = layout(f), nil
  local nowCost, nowCount, nowUnknown = 0, 0, 0
  for _, s in ipairs(list) do
    local lvl, id, name, rank, cost, icon, quest, talent = s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8]
    local group = (own and lvl <= level) and "now" or lvl
    -- a spell of the other side (other classes show everything; user 09.11.: "Teleport: Stormwind (only Alliance)" in
    -- blue for a Horde character, Horde ones in red for Alliance)
    local only = sideOnly(s[9])
    local sideTag = ""
    if only and only ~= mySide then
      sideTag = only == "Alliance" and ("  |cff4a90ff" .. L["(only Alliance)"] .. "|r") or ("  |cffff4a4a" .. L["(only Horde)"] .. "|r")
    end
    if group ~= lastGroup then
      lastGroup = group
      o.group(group, FLT.TextC(1, 0.84, 0.30))
    end
    local row = o.row(name)
    row.id, row.questName, row.talent = id, quest, talent
    row.name:SetText((client() and spellName(id) or name) .. (rank > 0 and ("   |cff9d9d9d" .. string.format(L["Rank %s"], rank) .. "|r") or "") .. (talent and ("  |cff9d9d9d" .. L["(talent)"] .. "|r") or "") .. sideTag)
    row.icon:SetTexture(spellIcon(id, icon))
    row.quest:SetShown(quest and true or false)
    if group == "now" or not own then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.80, 0.78, 0.72) end
    if quest then row.cost:SetText("|cffffd200" .. L["Quest"] .. "|r")
    else row.cost:SetText(cost and money(cost) or "|cff9d9d9d?|r") end
    if group == "now" and not quest then
      nowCount = nowCount + 1
      if cost then nowCost = nowCost + cost else nowUnknown = nowUnknown + 1 end
    end
  end
  if #list == 0 then o.head(L["Nothing left to learn"], 0.75, 0.75, 0.75) end
  o.done()
  if not own then
    f.total:SetText(string.format(L["%d spells and ranks"], #list))
  elseif nowCount > 0 then
    f.total:SetText(string.format(L["Available now: %d  |  Cost: %s%s"], nowCount, money(nowCost), nowUnknown > 0 and " + ?" or ""))
  else
    f.total:SetText(L["Nothing to learn at the trainer right now"])
  end
  -- long totals (German, gold + silver + copper) ran into the legend (user 07.11.): then the legend steps back
  if f.total:GetStringWidth() + f.legend:GetStringWidth() + 24 > f:GetWidth() - 40 then f.legend:Hide() end
end

function FLT.RefreshTrainerSpells()
  if frame and frame:IsVisible() then drawView(frame) end
end

-- classID: class to show (the class picked in the talent planner); default your own
function FLT.ToggleTrainerSpells(classID)
  if not frame then frame = createFrame() end
  if frame:IsShown() and (not classID or classID == dlg.cls) then frame:Hide(); return end
  dlg.cls = (classID and classByID(classID)) and classID or myClass
  if frame:IsShown() then FLT.RefreshTrainerSpells() else frame:Show(); frame:Raise() end
end

