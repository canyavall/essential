-- Essential <-> EllesmereUI: one owner per feature (PLAN-merge.md). EllesmereUI keeps the combat / frame modules; what
-- Essential does itself (B.OFF) is switched off on Ellesmere's side at every login, what both have (B.YIELD) once on ours, and the Ellesmere modules nobody uses are
-- disabled. A change counts from the next /reload (Ellesmere read its settings before this runs).
local _, FLT = ...

local B = {}
FLT.Ess.EUI = B

-- EllesmereUIDB.<key>.enabled: features Essential has (loot feed, zone level range on the world map)
B.OFF = { "lootFeed", "zoneLevels" }
-- EllesmereUIDB.<key> = true / false: the same as an Essential QoL switch (quick loot)
B.OFF_FLAGS = { "quickLoot" }
-- the SpellID, ItemID and IconID lines in tooltips (user 2026-12-24: "not needed"); Ellesmere shows them unless told not to.
-- showSpellID is its main switch and also turns off the game's own ID line on auras (it sets tooltipShowAuraSpellIDs from it).
-- Only while the player has not set them: turned on again in Ellesmere's options ("Spell ID on Tooltip" and its cog), they stay on
B.HIDE = { "showSpellID", "showItemID", "showIconID" }
-- unused (or Essential's: buff reminder, info bar) Ellesmere modules; Friends / MythicTimer never load on Forever
B.DISABLE = { "EllesmereUIAuraBuffReminders", "EllesmereUIDataBars", "EllesmereUIQuickdraw", "EllesmereUIGroupFinder",
  "EllesmereUIFriends", "EllesmereUIMythicTimer" }

-- turns the duplicates off in EllesmereUIDB; returns the keys it changed
function B.Dedupe(db)
  local changed = {}
  if type(db) ~= "table" then return changed end
  for _, k in ipairs(B.OFF) do
    local t = db[k]
    if type(t) == "table" and t.enabled then t.enabled = false; changed[#changed + 1] = k end
  end
  for _, k in ipairs(B.OFF_FLAGS) do
    if db[k] then db[k] = false; changed[#changed + 1] = k end
  end
  return changed
end

function B.HideIDs(db)
  if type(db) ~= "table" then return end
  for _, k in ipairs(B.HIDE) do if db[k] == nil then db[k] = false end end
end

-- Features both have, EllesmereUI's the main one (2026-12-23, user: "keep ours, but disable them all, and let the ellesmeres in
-- our case to be the main, unless for minimap button bar"): ours are switched off once per profile (qol.euiMain), only where
-- Ellesmere's is on. The options stay: what the player turns on again afterwards is left alone.
-- { Ellesmere's module, its switch is on? (its db, its profile's settings of that module), our Quality of Life switches }
local function no(v) return v == false end
B.YIELD = {
  { "EllesmereUIQoL", function(db) return not no(db.autoRepair) end, { "autoRepair" } },
  { "EllesmereUIQoL", function(db) return not no(db.autoSellJunk) end, { "sellJunk" } },
  { "EllesmereUIQoL", function(db) return db.autoGossip end, { "flightMapNow", "gossipVendor", "gossipBank", "gossipTrainer",
    "gossipAuction", "gossipStable", "gossipGuildBank", "gossipTabard", "gossipBattle" } },
  { "EllesmereUIQoL", function()
    local get = type(EllesmereUI) == "table" and EllesmereUI.QoLExtrasGet
    return not (get and no(get("repairWarning")))
  end, { "durability" } },
  { "EllesmereUIQuestTracker", function(_, p) return p.questTracker and p.questTracker.autoTurnIn end, { "autoTurnIn" } },
  { "EllesmereUIQuestTracker", function(_, p) return p.questTracker and p.questTracker.autoAccept end, { "autoAccept" } },
  { "EllesmereUIForeverEssentials", function(db) return type(db.mapTravel) == "table" and db.mapTravel.enabled end,
    { "lmDungeons", "lmFlight", "lmFlightCont", "lmTransport", "lmTransitions" } },
  { "EllesmereUIChat", function(_, p) return not (p.chat and no(p.chat.showCopy)) end, { "copyChat" } },
}
local function loaded(name)
  local fn = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  return fn and fn(name) and true or false
end
-- our switches whose feature EllesmereUI is doing right now: { [key] = true }, and the same as a list in B.YIELD's order
-- (also asked by the Welcome setup: "Recommended settings" leaves these off)
function B.Owned(db)
  local own, list = {}, {}
  if type(db) ~= "table" then return own, list end
  local profile = type(db.profiles) == "table" and db.profiles[db.activeProfile or "Default"]
  local addons = type(profile) == "table" and profile.addons or {}
  for _, y in ipairs(B.YIELD) do
    if loaded(y[1]) and y[2](db, addons[y[1]] or {}) then
      for _, key in ipairs(y[3]) do own[key] = true; list[#list + 1] = key end
    end
  end
  return own, list
end
-- returns our switches it turned off
function B.Yield(db)
  local off = {}
  local Q, qol = FLT.QoL, type(OneForAllDB) == "table" and OneForAllDB.qol
  if type(db) ~= "table" or not (Q and Q.Set) or type(qol) ~= "table" or qol.euiMain then return off end
  local profile = type(db.profiles) == "table" and db.profiles[db.activeProfile or "Default"]
  local addons = type(profile) == "table" and profile.addons or {}
  local _, list = B.Owned(db)
  for _, key in ipairs(list) do
    if Q.Get(key) then Q.Set(key, false); off[#off + 1] = key end
  end
  -- the bar for other addons' minimap buttons is ours: Ellesmere's group button hides
  local mm = addons.EllesmereUIMinimap and addons.EllesmereUIMinimap.minimap
  if type(mm) == "table" and Q.Get("mmCollect") then
    mm.hideExtraBtns = mm.hideExtraBtns or {}
    mm.hideExtraBtns.groupButton = true
  end
  qol.euiMain = true
  return off
end

local function addonState(name)
  if C_AddOns and C_AddOns.GetAddOnEnableState then
    local ok, st = pcall(C_AddOns.GetAddOnEnableState, name, UnitName and UnitName("player"))
    if ok then return st end
  end
  return nil
end

-- disables the dropped Ellesmere modules that are still on; returns their names
function B.DisableUnused()
  local off = {}
  local disable = C_AddOns and C_AddOns.DisableAddOn or DisableAddOn
  if not disable then return off end
  for _, name in ipairs(B.DISABLE) do
    local st = addonState(name)
    if st and st > 0 then pcall(disable, name); off[#off + 1] = name end
  end
  return off
end

-- Only with the Quality of Life switch "Let Essential manage EllesmereUI" (qol.euiManage; 2026-12-31, user: "I use Ellesmere but
-- other players not"): off for new profiles, so a public install never writes into EllesmereUIDB or disables its modules. A
-- profile that this ran for before (qol.euiMain set) keeps it on.
function B.Wanted()
  local qol = type(OneForAllDB) == "table" and OneForAllDB.qol
  if type(qol) == "table" and qol.euiManage == nil and qol.euiMain then qol.euiManage = true end
  return loaded("EllesmereUI") and type(qol) == "table" and qol.euiManage == true
end

function B.Run()
  if not B.Wanted() then return end
  local changed = B.Dedupe(_G.EllesmereUIDB)
  B.HideIDs(_G.EllesmereUIDB)
  local off = B.DisableUnused()
  if #B.Yield(_G.EllesmereUIDB) > 0 and FLT.Msg then
    FLT.Msg((FLT.L or {})["EllesmereUI has these too, so Essential's are now off: repair, junk, durability, quests, NPC talk, map icons and copy chat where EllesmereUI's are on. Turn any back on in Quality of Life."]
      or "EllesmereUI is now the main one for what both have.")
  end
  if #changed + #off > 0 and FLT.Msg then
    FLT.Msg("EllesmereUI duplicates turned off (Essential has them): " .. table.concat(changed, ", ")
      .. (#off > 0 and ((#changed > 0 and "; " or "") .. "modules disabled: " .. table.concat(off, ", ")) or "")
      .. ". Type /reload.")
  end
end

if CreateFrame then
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function() FLT.SafeCall("EUI", B.Run) end)
end
