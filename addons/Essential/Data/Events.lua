-- Essential: the events of the game year, for months in which the game's own calendar has nothing to say, and the weekly quests of
-- Booty Bay. Hand-written on 2026-12-24 from https://wowfah.com/wow-forever-events , https://kami-labs.fr/en/wow-forever/calendrier-wow-forever-janvier/ ,
-- https://rankedboost.com/world-of-warcraft/forever/events/ (dates) and https://onlyfarms.gg/guides/wow-forever-level-60-checklist/ (quests).
local _, FLT = ...
local function N(s) return s end

-- { name, first day, last day, place or note }; the game's calendar wins where it has events
FLT.GAME_EVENTS = {
  { N"Feast of Winter Veil", "2026-12-15", "2027-01-02", N"Presents under the tree from 25 December." },
  { N"Lunar Festival", "2027-02-02", "2027-02-15" },
  { N"Love is in the Air", "2027-02-11", "2027-02-15" },
  { N"Noblegarden", "2027-03-29", "2027-03-29" },
  { N"Midsummer Fire Festival", "2027-06-21", "2027-07-04" },
  { N"Harvest Festival", "2027-09-11", "2027-09-17" },
  { N"Hallow's End", "2027-10-18", "2027-11-01" },
}
local ELWYNN, MULGORE = N"Elwynn Forest", N"Mulgore"
for i, first in ipairs({ "2027-01-04", "2027-02-08", "2027-03-08", "2027-04-05", "2027-05-03", "2027-06-07", "2027-07-05", "2027-08-09",
  "2027-09-06", "2027-10-04", "2027-11-08", "2027-12-06" }) do
  FLT.GAME_EVENTS[#FLT.GAME_EVENTS + 1] = { N"Darkmoon Faire", first, 7, i % 2 == 1 and ELWYNN or MULGORE }
end
-- one battleground a week in turn, from Tuesday (known up to 9 February 2027)
for i, first in ipairs({ "2026-12-22", "2026-12-29", "2027-01-05", "2027-01-12", "2027-01-19", "2027-01-26", "2027-02-02" }) do
  local bg = ({ N"Warsong Gulch", N"Darkspear Islands", N"Arathi Basin" })[(i - 1) % 3 + 1]
  FLT.GAME_EVENTS[#FLT.GAME_EVENTS + 1] = { bg, first, 7, N"Call to Arms: the battleground of the week.", bg = true }
end

-- Pix Xizzix's weekly quests (Booty Bay, level 60): one item from each of three bosses, reward an Undermine Satchel
FLT.WEEKLY_QUESTS = {
  { id = 96076, name = N"In Demand: Ancient Elven Curiosities", where = N"Dire Maul: Alzzin the Wildshaper (East), Prince Tortheldrin (West), King Gordok (North)" },
  { id = 96075, name = N"In Demand: Blackrock Legal Records", where = N"General Drakkisath, Overlord Wyrmthalak (Blackrock Spire), Emperor Thaurissan (Blackrock Depths)" },
  { id = 96087, name = N"In Demand: Plague Records", where = N"Darkmaster Gandling (Scholomance), Baron Rivendare, Grand Crusader Dathrohan (Stratholme)" },
  { id = 96088, name = N"In Demand: Titan Relics", where = N"Shade of Eranikus (Sunken Temple), Varrox Bleakhoof (Blackmaw Hold), Nanaya (Shaper's Terrace)" },
}
