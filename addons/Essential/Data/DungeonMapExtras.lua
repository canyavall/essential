local _, FLT = ...

-- Hand-made additions to Data/DungeonMaps.lua (that file is generated; these stay when it is built again).
-- (2026-12-31: the entrances of Alcaz Prison, The Drowned City and Krol'dok and the statue order, read off another addon's map
-- pictures, went - user: data from other addons only from public sources. The statues now come from CMaNGOS classic-db.)
-- roomMask = { file, u1, v1, u2, v2 } a soft mask (Assets\Maps\<file>) over the ROOM pictures too, so only what lies inside it shows
-- on black (6.6.0-beta8).
-- bosses = { [our boss name] = { u, v } } moves a boss pin of Data/DungeonMaps.lua (6.6.0-beta7: seen in the game by the user);
-- add = { { our boss name, u, v } } a boss pin the generated file does not have.
-- entrance = { u, v }; marks = { { text, u, v, title, tip } } - a plain number on the map (no symbol), title / tip are English
-- texts translated where shown.
local function N(t) return t end -- (marks an English text for tools/locale/extract.py)
local EXTRA = {
  -- the user's screenshot 30.11.2026 15:44 ("bei black fathom deeps ist ein boss falsch ... mit einem X markiert"): west of Baron Aquanis
  ["Blackfathom Deeps"] = { bosses = { ["Lorgus Jett"] = { 17055, 17830 } } },
  -- the user's screenshot 30.11.2026 21:47 ("ich steh am dungeon eingang"): our own position arrow there, west of the Unstable Sentinel
  ["City of Dalaran"] = { entrance = { 16696, 16740 } },
  -- user 30.11.2026 15:57 "razorfen kraul hat immer noch eine andere karte als alle anderen ... braune flaeche und die ist auch noch schief"
  -- (its room pictures are filled to the edge with flat ground and turned 137 degrees): a mask of the bramble area, made from the room
  -- pictures themselves (flat ground = little texture; tools/dungeon-maps/roommask.py), like Razorfen Downs
  ["Razorfen Kraul"] = { roomMask = { "47_mask.tga", 14913.9, 14709.1, 15809.3, 15250.5 } },
  -- 27.12.2026: the prison bosses had only placeholder positions in a row; these come from Wowhead's Forever NPC positions, turned into our
  -- yards with the five upper bosses both maps show (they fit within about 20 yards)
  ["Barrow Deeps"] = { bosses = { ["Ravus and Darlissa"] = { 17186, 16485 }, ["Del'lynar Songwood"] = { 17174, 16075 },
    ["Sonya Darkhallow"] = { 17515, 16006 } }, add = { { "Umbrinoth", 17537, 15723 } } },
  -- the six Atal'ai statues around Atal'alarion's pit, in the order they must be used (1 south, 2 north, 3 south-west,
  -- 4 south-east, 5 north-west, 6 north-east; the order as the game's quest and the guides give it): their spawns in CMaNGOS
  -- classic-db (GPL-3, game objects 148830 - 148835 on map 109), turned into our canvas yards (u = 17066.67 - y, v = 17066.67 - x)
  ["The Temple of Atal'Hakkar"] = { marks = {
    { "1", 16971.4, 17582.2 }, { "2", 16972.2, 17486.5 }, { "3", 16930.7, 17558.1 },
    { "4", 17013.2, 17558.2 }, { "5", 16930.6, 17510.5 }, { "6", 17012.8, 17510.1 },
    title = N"Atal'ai statue %s", tip = N"Use the six statues in this order (1 to 6) to summon Atal'alarion." } },
}
for name, e in pairs(EXTRA) do
  local m = FLT.DUNGEON_MAPS and FLT.DUNGEON_MAPS[name]
  if m then
    if e.entrance and not m.entrance then m.entrance = e.entrance end
    if e.marks then m.marks = e.marks end
    if e.roomMask then m.roomMask = e.roomMask end
    for _, b in ipairs(e.bosses and m.bosses or {}) do
      local at = e.bosses[b[1]]
      if at then b[2], b[3] = at[1], at[2] end
    end
    for _, b in ipairs(e.add or {}) do m.bosses[#m.bosses + 1] = b end
  end
end

-- Set floors (6.6.0-beta16, user 30.11.2026: "ebenen funktionieren in dalaran nicht"): per map ID, top floor first: heights in yards
-- (from inclusive), ground = how bright the outdoor ground stays, under = the floor shown faintly beneath. 2026-12-31: the borders lie
-- in the gaps between the room floors of the game client's WMO (Data/DungeonMaps.lua heights): the Underbelly's rooms start at
-- 48 yards and lower, the street rooms at 72 - 120, the towers at 290 and higher
FLT.DUNGEON_FLOORS = {
  [2959] = { -- City of Dalaran
    { name = "Towers", from = 200, ground = 0.45, under = "Streets" },
    { name = "Streets", from = 60, to = 200 },
    { name = "Underbelly", to = 60, ground = 0.3 },
  },
}
