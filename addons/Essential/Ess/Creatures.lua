-- Essential: creatures seen through the game's GUIDs and loot window, shared by the Mobs and the Gathering module (2026-12-23).
-- Forever forbids the combat log and may hide values ("secret"): everything read here is checked first.
local _, FLT = ...
local K = {}
FLT.Ess.Creatures = K

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end

-- NPC ID of a creature GUID ("Creature-0-1-2-3-<npcID>-<spawn>"), nil for players, objects, secrets
function K.NpcID(guid)
  guid = plain(guid)
  if type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

-- the unit with this GUID among those the player can see now
local UNITS = { "target", "mouseover", "focus" }
for i = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. i end
function K.UnitOf(guid)
  if not UnitGUID then return nil end
  for _, u in ipairs(UNITS) do
    local g = plain(UnitGUID(u))
    if g and g == guid then return u end
  end
end
function K.NameOf(guid)
  local u = K.UnitOf(guid)
  local name = u and plain(UnitName and UnitName(u))
  return type(name) == "string" and name ~= "" and name or nil
end

-- the open loot window: { { id = itemID or nil, name, guids = { guid, ... } }, ... } read from the game
function K.LootSlots()
  local okN, n = pcall(GetNumLootItems)
  n = okN and plain(n)
  if type(n) ~= "number" then return {} end
  local slots = {}
  for slot = 1, n do
    local okL, link = pcall(GetLootSlotLink, slot)
    link = okL and plain(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
    local src = { pcall(GetLootSourceInfo, slot) }
    local guids = {}
    if src[1] then for i = 2, #src, 2 do if type(plain(src[i])) == "string" then guids[#guids + 1] = src[i] end end end
    slots[#slots + 1] = { id = id, name = type(link) == "string" and link:match("%[(.-)%]") or nil, guids = guids }
  end
  return slots
end

-- an empty corpse's window has no slots, so no GUID (user 17.12.: "looted one elemental, he had nothing, and didn't count"):
-- the corpse is then the dead target or mouseover, added as a slot with no item
function K.WithCorpse(slots)
  for _, s in ipairs(slots) do if #s.guids > 0 then return slots end end
  for _, unit in ipairs({ "target", "mouseover" }) do
    local g = UnitGUID and plain(UnitGUID(unit))
    if type(g) == "string" and K.NpcID(g) and UnitIsDead and UnitIsDead(unit) then
      slots[#slots + 1] = { guids = { g } }
      return slots
    end
  end
  return slots
end
