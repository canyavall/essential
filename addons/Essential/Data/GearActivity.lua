local _, FLT = ...

-- PvP stat order per spec for the Gear Value's "PvP" ranking (UI/GearValue.lua, GV.ActivityWeights; user 2026-12-31: "world farming,
-- raid/dungeon and pvp required different items ... we can get the info [from wow websites]"). Only the order of the stats is taken
-- from the guides named per spec (facts, read 2026-12-31 for WoW Forever 1.60); the weights are made from it by GV.ActivityWeights.
-- A table = stats the guide ranks together. Destruction: ConquestCapped's order (Mobalytics' "sp > crit > sta" differs).
-- Keys as in Data/GearWeights.lua (scrit / shit count as crit / hit there).
FLT.GEAR_PVP = {
  WARRIOR = {
    ["Arms"] = { "dpsmelee", "hit", "crit", "str", "sta", "agi", "haste" }, -- https://conquestcapped.com/guides/wow-forever/arms-warrior-pvp-stats/
    ["Fury"] = { "hit", "sta", "str", "crit", "agi", "ap" }, -- https://conquestcapped.com/guides/wow-forever/fury-warrior-pvp-stats/
    ["Protection"] = { "sta", "hit", "bv", "str", "armor", "crit", { "dodge", "parry" }, "agi", "def" }, -- https://conquestcapped.com/guides/wow-forever/protection-warrior-pvp-stats/
  },
  PALADIN = {
    ["Holy"] = { "sta", "heal", "int", "scrit", "mp5", "armor", "spi" }, -- https://conquestcapped.com/guides/wow-forever/holy-paladin-pvp-stats/
    ["Protection"] = { "sta", "sp", "hit", "crit", "int", { "armor", "str", "bv" }, "def" }, -- https://conquestcapped.com/guides/wow-forever/protection-paladin-pvp-stats/
    ["Retribution"] = { "hit", "sta", "dpsmelee", { "str", "sp" }, "crit", "int", "agi" }, -- https://conquestcapped.com/guides/wow-forever/retribution-paladin-pvp-stats/
  },
  HUNTER = {
    ["Beast Mastery"] = { "hit", "sta", { "agi", "crit" }, "int", "ap" }, -- https://conquestcapped.com/guides/wow-forever/beast-mastery-hunter-pvp-stats/
    ["Marksmanship"] = { "hit", "sta", "agi", "crit", "int", "ap" }, -- https://conquestcapped.com/guides/wow-forever/marksmanship-hunter-pvp-stats/
    ["Survival"] = { "hit", "sta", "agi", "crit", "int", "ap", "str" }, -- https://conquestcapped.com/guides/wow-forever/survival-hunter-pvp-stats/
  },
  ROGUE = {
    ["Assassination"] = { "sta", "ap", "agi", "crit" }, -- https://mobalytics.gg/wow-forever/classes/rogue-pvp-guide
    ["Combat"] = { "sta", "ap", "agi", "crit" }, -- https://mobalytics.gg/wow-forever/classes/rogue-pvp-guide
    ["Subtlety"] = { "sta", "ap", "agi", "crit" }, -- https://mobalytics.gg/wow-forever/classes/rogue-pvp-guide
  },
  PRIEST = {
    ["Discipline"] = { "sta", "int", "heal", "spi", "mp5" }, -- https://mobalytics.gg/wow-forever/classes/priest-pvp-guide
    ["Holy"] = { "sta", "int", "heal", "spi", "mp5" }, -- https://mobalytics.gg/wow-forever/classes/priest-pvp-guide
    ["Shadow"] = { "sta", "sp", "scrit", "int", "spi", "shit" }, -- https://conquestcapped.com/guides/wow-forever/shadow-priest-pvp-stats/
  },
  SHAMAN = {
    ["Elemental"] = { "sta", "sp", "int", "scrit", "mp5", "spi" }, -- https://conquestcapped.com/guides/wow-forever/elemental-shaman-pvp-stats/
    ["Enhancement"] = { "hit", "sta", "str", "int", { "crit", "sp" }, "ap", "agi" }, -- https://conquestcapped.com/guides/wow-forever/enhancement-shaman-pvp-stats/
    ["Restoration"] = { "sta", "heal", "int", "scrit", "mp5", "spi" }, -- https://conquestcapped.com/guides/wow-forever/restoration-shaman-pvp-stats/
  },
  MAGE = {
    ["Arcane"] = { "sta", "sp", "int", "scrit", "shit" }, -- https://conquestcapped.com/guides/wow-forever/arcane-mage-pvp-stats/
    ["Fire"] = { "sta", "sp", "int", "scrit", "shit" }, -- https://conquestcapped.com/guides/wow-forever/fire-mage-pvp-stats/
    ["Frost"] = { "sta", "sp", "int", "scrit", "shit", "spi" }, -- https://conquestcapped.com/guides/wow-forever/frost-mage-pvp-stats/
  },
  WARLOCK = {
    ["Affliction"] = { "sta", "sp", "int", "shit", "spi" }, -- https://conquestcapped.com/guides/wow-forever/affliction-warlock-pvp-stats/
    ["Demonology"] = { "sta", "sp", "int", "shit", "spi" }, -- https://conquestcapped.com/guides/wow-forever/demonology-warlock-pvp-stats/
    ["Destruction"] = { "sta", "sp", "int", "shit", "scrit" }, -- https://www.conquestcapped.com/guides/wow-forever/destruction-warlock-pvp-stats/
  },
  DRUID = {
    ["Balance"] = { "sta", "sp", "int", "scrit", "shit" }, -- https://conquestcapped.com/guides/wow-forever/balance-druid-pvp-stats/
    ["Feral (Cat)"] = { "sta", "crit", "hit", "agi", "str", "ap", "int", "spi" }, -- https://mobalytics.gg/wow-forever/profile/mvq/classes/feral-druid-pvp-guide
    ["Feral (Bear)"] = { "sta", "crit", "hit", "agi", "str", "ap", "int", "spi" }, -- https://mobalytics.gg/wow-forever/profile/mvq/classes/feral-druid-pvp-guide
    ["Restoration"] = { "sta", "heal", "int", "spi", "scrit" }, -- https://conquestcapped.com/guides/wow-forever/restoration-druid-pvp-stats/
  },
}
