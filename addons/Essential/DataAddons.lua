-- DATA ON DEMAND (2026-12-24): lists that only a page needs, and the languages, are addons of their own that the game reads when
-- something asks for them - not at every login. They are parts of Essential, no modules: Settings > Modules does not show them.
local _, FLT = ...

-- reads such an addon now: true when it is there. Turned off by hand in the game's addon list: on again.
function FLT.LoadData(addon)
  local C = C_AddOns or {}
  local load, enable = C.LoadAddOn or LoadAddOn, C.EnableAddOn or EnableAddOn
  if not load then return false end
  local ok, done, why = pcall(load, addon)
  if ok and not done and why == "DISABLED" and enable then
    pcall(enable, addon)
    ok, done = pcall(load, addon)
  end
  return ok and done and true or false
end

-- FLT.<name> of these is not there until it is read the first time: then its addon loads (tests/test_data_addons.py compares the
-- names with the files). Do not read them while the files load or at the login, that would undo it.
local ON_DEMAND = {
  Essential_Data_Items = { "ARMORY_SETS", "ARMORY_REPUTATION", "REAGENT_SOURCES", "REAGENT_VENDORS", "REAGENT_MOBS",
    "BOE_ITEMS", "BOE_RANDOM", "BOE_SKILL", "ITEM_NAMES" },
  Essential_Data_Bosses = { "BOSS_GUIDE_RAIDS", "BOSS_GUIDE_DUNGEONS" },
  Essential_Data_Pets = { "PET_FAMILIES", "PET_ABILITIES", "PET_RARES", "PET_TEACH_SPELLS", "PET_TAMES_EXTRA",
    "PET_TEACHERS_EXTRA", "PET_TAME_AREAS" },
}
FLT.ON_DEMAND = ON_DEMAND
local from = {}
for addon, names in pairs(ON_DEMAND) do for _, name in ipairs(names) do from[name] = addon end end
setmetatable(FLT, { __index = function(t, name)
  local addon = from[name]
  if not addon then return nil end
  for _, n in ipairs(ON_DEMAND[addon]) do from[n] = nil end -- once: without the addon the pages show their empty lists
  FLT.LoadData(addon)
  return rawget(t, name)
end })
