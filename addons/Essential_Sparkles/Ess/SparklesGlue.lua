-- Essential: loot sparkles, switched in Quality of Life > Loot & Vendors.
-- Quest items: keeps the game's loot sparkle on (outlineModeShowLootEffectWhenDisabled; graphics presets reset it),
-- as Forever Loot Sparkles does (GPL-3.0-or-later). Herbs, ore, corpses with loot, skinnable corpses, footlockers and
-- quest objects: the glints of Forever Loot Sparkles - Herbs & Ores, ported to Ess/Sparkles/ (tools/port_sparkles.py).
-- Loaded before the ported files: they take FLT.Ess.SparkleNS as their namespace.
local ADDON, FLT = ..., Essential
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local ns = {}
FLT.Ess.SparkleNS = ns
local SP = {}
FLT.Ess.Sparkles = SP

-- the ported code's own switch per category (kept in EssSparklesDB, the ported saved variables)
SP.CATS = {
  { key = "sparkleHerbs", label = "Herbs", desc = "Herbs you can gather (only with Herbalism, see below)." },
  { key = "sparkleOre", label = "Ore", desc = "Ore veins you can mine (only with Mining, see below)." },
  { key = "sparkleCorpseLoot", label = "Corpses with loot", desc = "Creatures you killed that still hold loot." },
  { key = "sparkleSkinning", label = "Skinnable corpses", desc = "Corpses you can skin (only with Skinning, see below)." },
  { key = "sparkleFootlocker", label = "Footlockers", desc = "Locked footlockers a rogue can pick." },
  { key = "sparkleQuest", label = "Quest objects", desc = "Objects for your quests (the game already marks many of them)." },
}
local DEFAULTS = { enabled = true, questItems = true }
local QUEST_CVAR = "outlineModeShowLootEffectWhenDisabled"
local WATCHED = { graphicsquality = true, raidgraphicsquality = true, [QUEST_CVAR:lower()] = true }

function SP.Settings()
  local s = FLT.Ess.Sub("sparkles", DEFAULTS)
  if type(s.cats) ~= "table" then
    -- first run: take the categories from the imported Herbs & Ores settings (or its defaults)
    s.cats = {}
    local old = type(EssSparklesDB) == "table" and EssSparklesDB or {}
    local def = { sparkleQuest = false }
    for _, c in ipairs(SP.CATS) do
      local v = old[c.key]
      if v == nil then v = def[c.key] ~= false end
      s.cats[c.key] = v and true or false
    end
  end
  return s
end

-- what the ported code reads: a category sparkles only while the whole feature is on
local function push()
  local db, s = ns.db, SP.Settings()
  if not db then return end
  for _, c in ipairs(SP.CATS) do db[c.key] = (s.enabled and s.cats[c.key]) and true or false end
end

local function getCVar(name) return C_CVar and C_CVar.GetCVar and C_CVar.GetCVar(name) end
local function setCVar(name, v)
  if getCVar(name) ~= nil and getCVar(name) ~= v then pcall(C_CVar.SetCVar, name, v) end
end
local applyingQuest, questShown, pendingQuest = false, false, false
function SP.ApplyQuestItems()
  local s = SP.Settings()
  if not (s.enabled and s.questItems) then return end
  if InCombatLockdown and InCombatLockdown() then pendingQuest = true; return end
  applyingQuest = true; setCVar(QUEST_CVAR, "1"); applyingQuest = false
  questShown = true
end

-- a switch in the QoL tab changed; on = the new state of that switch
function SP.Changed(on)
  push()
  if ns.SparkleOptionChanged then pcall(ns.SparkleOptionChanged, on and true or false) end
  local s = SP.Settings()
  if s.enabled and s.questItems then SP.ApplyQuestItems()
  else
    applyingQuest = true; setCVar(QUEST_CVAR, "0"); applyingQuest = false
    -- the game keeps showing the sparkles it drew until a restart
    if questShown and FLT.Msg then FLT.Msg(L["Quest item sparkles: restart the game to remove them (/reload is not enough)."]) end
  end
end

-- QoL tab rows (UI/QoL.lua calls this inside Loot & Vendors; check(g, label, desc, tip, key, indent, get, set))
local prevRows = FLT.Ess.QoLRows -- (this module loads after the others: without it their switches were gone)
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local g = group(c, "Loot sparkles")
  local s = SP.Settings
  check(g, "Loot sparkles", "Sparkles on quest items, herbs, ore and corpses with loot.",
    "Off: no sparkles from Essential. Sparkles the game already drew stay until you restart the game.", nil, nil,
    function() return s().enabled end, function(v) s().enabled = v; SP.Changed(v) end)
  check(g, "Quest items", "Keeps the game's loot sparkle on lootable quest items.",
    "Graphics presets switch it off; this puts it back at login and after every graphics change.", nil, 24,
    function() return s().questItems end, function(v) s().questItems = v; SP.Changed(v) end)
  for _, cat in ipairs(SP.CATS) do
    check(g, cat.label, cat.desc, nil, nil, 24,
      function() return s().cats[cat.key] end, function(v) s().cats[cat.key] = v; SP.Changed(v) end)
  end
  check(g, "In combat too", "Sparkles stay on during fights.",
    "The interact key keeps its target in combat too. Off: sparkles stop as a fight starts and come back after it.", nil, 24,
    function() return ns.db and ns.db.sparkleInCombat ~= false end,
    function(v) if ns.db then ns.db.sparkleInCombat = v end end)
  check(g, "Only my professions", "Herbs, ore and skinning only sparkle for characters with that profession.", nil, nil, 24,
    function() return ns.db and ns.db.onlyOwnProfessions ~= false end,
    function(v) if ns.db then ns.db.onlyOwnProfessions = v; if ns.ProfessionsChanged then ns.ProfessionsChanged() end end end)
end

local ev = CreateFrame("Frame")
SP._frame = ev
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(ev.RegisterEvent, ev, "CVAR_UPDATE")
for _, e in ipairs({ "LEARNED_SPELL_IN_TAB", "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(self, e, arg1)
  if e == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    -- the ported code's saved variables, then its start (what its options file did at ADDON_LOADED)
    ns.InitDB()
    ns.modern = true
    push()
    ns.SparkleInit(ns.db)
  elseif e == "PLAYER_LOGIN" then
    if ns.IconOptionsChanged then pcall(ns.IconOptionsChanged) end
    SP.ApplyQuestItems()
    if C_Timer then C_Timer.After(5, SP.ApplyQuestItems) end
  elseif e == "PLAYER_REGEN_ENABLED" then
    if pendingQuest then pendingQuest = false; SP.ApplyQuestItems() end
  elseif e == "CVAR_UPDATE" then
    if not applyingQuest and type(arg1) == "string" and WATCHED[arg1:lower()] and C_Timer then C_Timer.After(1, SP.ApplyQuestItems) end
  elseif ns.db and ns.ProfessionsChanged then
    pcall(ns.ProfessionsChanged)
  end
end)
