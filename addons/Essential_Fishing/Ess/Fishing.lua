-- Essential: one-button fishing (2026-12-17, user: "the real utility is being able to fish clicking one button and the
-- autolure"; written for Essential, replaces Forever Fishing's). With a fishing pole in the main hand, out of combat:
--   * double right-click on the world, or the "Fish" key (Key Bindings > Essential), casts Fishing;
--   * when the pole has no lure and a lure is in the bags, that click puts the best usable lure on instead (the next casts);
--   * while Fishing is channelled the Fish key interacts with the bobber (soft target), so the same key reels the catch in.
-- Off while Forever Fishing is loaded (it binds the same clicks) and in combat (the bindings are cleared as combat starts).
local _, FLT = ..., Essential

local F = {}
FLT.Ess.Fishing = F
F.FISHING_SPELL = 7620
F.CLICK_WINDOW = 0.4 -- seconds between the two right-clicks
F.MAX_HOLD = 0.2     -- a longer press is turning the camera, not a click
F.MAX_TRAVEL = 12    -- pixels the cursor may move during a click
-- lures: item ID, bonus, fishing skill needed (best first)
F.LURES = {
  { 6533, 100, 100 }, -- Aquadynamic Fish Attractor
  { 6532, 75, 100 },  -- Bright Baubles
  { 7307, 75, 100 },  -- Flesh Eating Worm
  { 291005, 60, 50 }, -- Camper's Lure
  { 6530, 50, 50 },   -- Nightcrawlers
  { 6811, 50, 50 },   -- Aquadynamic Fish Lens
  { 6529, 25, 0 },    -- Shiny Bauble
}
F.BUTTON = "EssFishButton"
_G["BINDING_NAME_CLICK EssFishButton:LeftButton"] = "Fish (cast, lure, reel in)"

function F.Settings() return FLT.Ess.Sub("fishing", { doubleClick = true, autoLure = true }) end

local function fishingName() return GetSpellInfo and GetSpellInfo(F.FISHING_SPELL) or "Fishing" end
function F.Off()
  local M = FLT.Ess.Modules
  return (M and M.isLoaded and M.isLoaded("ForeverFishing")) or false
end

-- a fishing pole (weapon class 2, subclass 20) in the main hand
function F.HasPole()
  local id = GetInventoryItemID and GetInventoryItemID("player", 16)
  if not id or not GetItemInfoInstant then return false end
  local _, _, _, _, _, classID, subclassID = GetItemInfoInstant(id)
  return classID == 2 and subclassID == 20
end

function F.Skill()
  local want = fishingName()
  for i = 1, (GetNumSkillLines and GetNumSkillLines() or 0) do
    local name, header, _, rank = GetSkillLineInfo(i)
    if not header and name == want then return rank or 0 end
  end
  return 0
end

-- the main hand has a lure on
function F.HasLure()
  if not GetWeaponEnchantInfo then return true end -- (can't tell: no lure put on)
  return GetWeaponEnchantInfo() and true or false
end

-- the best lure in the bags the skill allows, or nil
function F.BestLure()
  local skill = F.Skill()
  for _, l in ipairs(F.LURES) do
    if skill >= l[3] and (GetItemCount and GetItemCount(l[1]) or 0) > 0 then return l[1] end
  end
end

-- what the button does now: the macro text
function F.Macro()
  if F.Settings().autoLure and F.HasPole() and not F.HasLure() then
    local lure = F.BestLure()
    if lure then return "/use item:" .. lure .. "\n/use 16", "lure" end
  end
  return "/cast " .. fishingName(), "cast"
end

local function channelling()
  local name = UnitChannelInfo and UnitChannelInfo("player")
  return name ~= nil and name == fishingName()
end

-- the secure button the clicks and the key go to; its macro is set just before each click (out of combat)
local button = CreateFrame("Button", F.BUTTON, UIParent, "SecureActionButtonTemplate")
F._button = button
button:RegisterForClicks("AnyUp")
button:SetAttribute("useOnKeyDown", false) -- (one click per press: a key sends down and up)
button:SetAttribute("type", "macro")
button:SetAttribute("macrotext", "/cast " .. fishingName())
button:SetScript("PreClick", function(self)
  if InCombatLockdown() then return end
  self:SetAttribute("macrotext", (F.Macro()))
end)

-- override bindings live on this owner; cleared in combat
local owner = CreateFrame("Frame")
F._owner = owner
local armed, armedAt, press, reel

function F.Disarm()
  armed = nil
  if not InCombatLockdown() then ClearOverrideBindings(owner); reel = nil end
end

-- first right-click done: the second one within CLICK_WINDOW goes to the button
function F.Arm(now)
  if InCombatLockdown() then return end
  armed, armedAt = true, now
  SetOverrideBindingClick(owner, true, "BUTTON2", F.BUTTON)
  if C_Timer and C_Timer.After then
    C_Timer.After(F.CLICK_WINDOW, function() if armed and armedAt == now then F.Disarm() end end)
  end
end
button:SetScript("PostClick", function() if armed then F.Disarm() end end)

-- double right-click is on: pole, out of combat, not fishing already (the right-click then loots the bobber), no modifier
function F.CanArm()
  return F.Settings().doubleClick and not F.Off() and not InCombatLockdown() and F.HasPole() and not channelling()
    and not (IsModifierKeyDown and IsModifierKeyDown())
end

local function overWorld()
  local foci = GetMouseFoci and GetMouseFoci()
  local focus = foci and foci[1] or (GetMouseFocus and GetMouseFocus())
  return focus == nil or focus == WorldFrame
end

function F.OnMouse(e, btn)
  if btn ~= "RightButton" then return end
  local now, x, y = GetTime(), GetCursorPosition()
  if e == "GLOBAL_MOUSE_DOWN" then
    press = { at = now, x = x, y = y }
    if armed and C_Timer and C_Timer.After then
      -- held: turning the camera; give the button back and start mouselook ourselves
      C_Timer.After(F.MAX_HOLD, function()
        if armed and press and press.at == now and IsMouseButtonDown and IsMouseButtonDown("RightButton") then
          F.Disarm()
          if MouselookStart and not (IsMouselooking and IsMouselooking()) then MouselookStart() end
        end
      end)
    end
  elseif e == "GLOBAL_MOUSE_UP" then
    local p = press
    press = nil
    if armed or not p then return end
    local moved = math.abs(x - p.x) + math.abs(y - p.y)
    if now - p.at <= F.MAX_HOLD and moved <= F.MAX_TRAVEL and overWorld() and F.CanArm() then F.Arm(now) end
  end
end

-- the Fish key reels in: while Fishing is channelled it is bound to interact with the soft target (the bobber)
function F.OnChannel(started)
  if InCombatLockdown() or F.Off() then return end
  local key = GetBindingKey and GetBindingKey("CLICK " .. F.BUTTON .. ":LeftButton")
  if started and key and channelling() then
    SetOverrideBinding(owner, true, key, "INTERACTTARGET"); reel = true
  elseif not started and reel then
    F.Disarm()
  end
end

-- Essential QoL rows (UI/QoL.lua)
local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local g = group(c, "Fishing")
  check(g, "Double right-click to fish", "With a fishing pole: double right-click on the world casts Fishing.",
    "Also a key: Key Bindings > Essential > Fish (it reels the catch in too). Off while Forever Fishing is loaded.", nil, nil,
    function() return F.Settings().doubleClick end, function(v) F.Settings().doubleClick = v end)
  check(g, "Put lures on", "Without a lure on the pole the fishing click puts the best lure from your bags on first.", nil, nil, nil,
    function() return F.Settings().autoLure end, function(v) F.Settings().autoLure = v end)
end

local ev = CreateFrame("Frame")
F._frame = ev
for _, e in ipairs({ "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP", "PLAYER_REGEN_DISABLED", "UNIT_SPELLCAST_CHANNEL_START",
  "UNIT_SPELLCAST_CHANNEL_STOP" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a1)
  if e == "PLAYER_REGEN_DISABLED" then
    armed, reel = nil, nil
    ClearOverrideBindings(owner) -- (still allowed as combat starts)
  elseif e == "UNIT_SPELLCAST_CHANNEL_START" or e == "UNIT_SPELLCAST_CHANNEL_STOP" then
    if a1 == "player" then FLT.SafeCall("Fishing", F.OnChannel, e == "UNIT_SPELLCAST_CHANNEL_START") end
  else
    FLT.SafeCall("Fishing", F.OnMouse, e, a1)
  end
end)
