-- Essential: the class + archetype picked in the window's header, for every tab (Armory, Dungeons, Quests, Auction ...).
-- Your own class: the archetype is the Gear Value's spec (GV.SetSpec), so tooltips, upgrade arrows and the auction upgrades
-- follow it. Another class: the tabs browse as that class - FLT.Who.UnitClass("player") answers with it (Gear Value,
-- Gear Planner, BiS), the Gear Value keeps that class's settings apart (OneForAllCharDB.essView.cfg[class]) and the upgrade
-- arrows are off (your gear is not that class's). FLT.ViewClass() is read by the Armory and the quest class filters.
-- Kept per character: OneForAllCharDB.essView = { class = token or nil, char = character key or nil, cfg = { [class] = { gearSpec = i } } }.
-- One of your characters (2026-12-20, user: "the profile on top shows the data of all my chars ... I play hunter 10, I can select
-- druid balance and see my druid armory"): the menu lists your characters of this server and faction first (FLT.Who.Candidates),
-- each with its archetypes. Picking one sets FLT.Who (Characters.lua) for the whole window: his gear, level, spec, wishlist,
-- reputation and quests, as saved at his last login. The class list below stays for browsing a class you do not play.
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local V = {}
FLT.Ess.View = V
local W = FLT.Who or {}
local function alt() return W.Data and W.Data() or nil end -- the saved data of another character picked, else nil
V.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function realClass()
  local fn = _G.UnitClass
  if not fn then return nil end
  local _, token = fn("player")
  return token
end
local function db()
  if type(OneForAllCharDB) ~= "table" then return nil end
  local t = OneForAllCharDB.essView
  if type(t) ~= "table" then t = {}; OneForAllCharDB.essView = t end
  if type(t.cfg) ~= "table" then t.cfg = {} end
  return t
end

-- the class the tabs show (the picked one, else your own)
function V.Class()
  local a = alt(); if a then return a.class end
  local d = db()
  return (d and d.class) or realClass()
end
-- the picked class when it is not your own, else nil
function V.Other()
  local a = alt(); if a then return a.class ~= realClass() and a.class or nil end
  local d = db()
  local c = d and d.class
  if c and c ~= realClass() then return c end
  return nil
end
function FLT.ViewClass() return V.Class() end
function FLT.ViewOther() return V.Other() end

-- the Gear Value's settings table while browsing another class (FLT.Who.DB asks), nil for your own class
function V.OtherDB()
  if alt() then return nil end -- (another character: his own settings, FLT.Who.DB)
  local c, d = V.Other(), db()
  if not (c and d) then return nil end
  d.cfg[c] = type(d.cfg[c]) == "table" and d.cfg[c] or {}
  return d.cfg[c]
end
FLT.ViewDB = V.OtherDB

-- archetypes of a class: the Gear Value's specs ({ name = ... })
function V.Specs(cls)
  local w = FLT.GEAR_WEIGHTS and FLT.GEAR_WEIGHTS[cls]
  return w and w.specs or {}
end
-- the picked archetype index (nil = your active talents, own class only)
function V.Spec()
  if alt() then local c = W.DB and W.DB(); local s = type(c) == "table" and c.gearSpec; return type(s) == "number" and s or nil end
  local other = V.OtherDB()
  if other then return other.gearSpec or 1 end
  local s = type(OneForAllCharDB) == "table" and OneForAllCharDB.gearSpec
  return type(s) == "number" and s or nil
end

local listeners = {}
function V.OnChange(fn) listeners[#listeners + 1] = fn end
FLT.Ess.OnView = V.OnChange

local function className(c) return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[c]) or c end
local function charName(key, d) return (FLT.ShowName and FLT.ShowName(key, d)) or d.name or "?" end
function V.Label()
  local c, s = V.Class(), V.Spec()
  local spec = s and V.Specs(c)[s]
  local a = alt()
  local who = a and charName(W.key, a) or className(c or "?")
  local GV = FLT.GearValue
  local text = spec and L[spec.name] or L["Active spec"]
  if not V.Other() or a then
    local pick = W.DB and W.DB()
    -- own weights or a scale of Pawn: their name; planning for a gear set: its name
    if type(pick) == "table" and type(pick.gearSpec) == "string" and GV and GV.DisplayName then text = GV.DisplayName() or text end
    local base = GV and GV.Base and GV.Base()
    if base then text = text .. "  (" .. base .. ")" end
  end
  return who .. "  ·  " .. text
end

-- the window shows the new pick: upgrade arrows, listeners, the open tab, the button
local function changed()
  if FLT.GearMarks and FLT.GearMarks.Refresh then FLT.SafeCall("GearMarks", FLT.GearMarks.Refresh) end
  for _, fn in ipairs(listeners) do FLT.SafeCall("ViewAs", fn) end
  -- the open tab shows the new class at once; the others when they are opened
  local key = UI.ActiveTab and UI.ActiveTab()
  local p = key and UI.EnsurePanel and UI.EnsurePanel(key)
  if type(p) == "table" and p.IsShown and p:IsShown() then
    if p.Refresh then pcall(p.Refresh, p) else p:Hide(); p:Show() end
  end
  if V._button then V._button:Paint() end
end

-- any pick of a character, class or archetype compares with the worn gear again, not with a gear set (V.PickExtra)
local function dropBase()
  local GV = FLT.GearValue
  if GV and GV.SetBase and GV.Base and GV.Base() then GV.SetBase(nil) end
end

-- What only the character shown has, after his archetypes (from the Gear Planner's own picker, removed 2026-12-26): his weight
-- profiles and Pawn's scales, the gear sets to plan for, and the editor of the own weights. Keys "!p1", "!pawn:..", "!set1", "!edit".
-- Second value: true when one of the weights is in use (then no archetype is).
function V.Extras()
  local out, GV = {}, FLT.GearValue
  if not (GV and GV.SpecOptions) then return out, false end
  local opts, chosen, cur = GV.SpecOptions()
  local own = false
  for _, o in ipairs(opts) do
    if type(o.key) == "string" then
      out[#out + 1] = { key = "!" .. o.key, label = o.label, checked = o.key == chosen }
      own = own or o.key == chosen
    end
  end
  local sets, base = not alt() and GV.SetPairs and GV.SetPairs() or {}, GV.Base and GV.Base()
  if #sets > 0 then
    out[#out + 1] = { label = "|cff9a968c" .. L["Plan for a gear set"] .. "|r" }
    local active = GV.ActiveKey()
    for i, p in ipairs(sets) do
      out[#out + 1] = { key = "!set" .. i, label = p.label .. "  |cffb0b0b0" .. p.set.name .. "|r", checked = base == p.set.name and p.key == active }
    end
  end
  out[#out + 1] = { key = "!edit", label = "|cffd9a63a" .. (cur > 0 and L["Edit custom weights..."] or L["Add custom weights..."]) .. "|r" }
  return out, own
end
local function useWeights(key)
  local GV = FLT.GearValue
  local pn = tonumber(key:match("^p(%d+)$"))
  if pn then GV.SelectProfile(pn) else GV.SetSpec(tonumber(key:match("^s(%d)$")) or key) end
end
function V.PickExtra(key)
  local GV = FLT.GearValue
  if key == "edit" then
    local _, cur = GV.Profiles()
    if cur > 0 then GV.SetSpec("custom") else GV.NewProfile() end
    if UI.CloseCascadeMenu then UI.CloseCascadeMenu() end
    changed()
    if UI.ShowWeightEditor then UI.ShowWeightEditor(changed) end
    return
  end
  local sn = tonumber(key:match("^set(%d+)$"))
  if sn then
    -- a gear set: the weights of its spec, compared with the set's items instead of what is worn
    local p = GV.SetPairs()[sn]
    if not p then return end
    useWeights(p.key); GV.SetBase(p.set.name)
  else
    dropBase(); useWeights(key)
  end
  changed()
end

-- pick one of your characters (nil or the played one = back to him) and his archetype (nil = keep his; for the played one:
-- active talents)
function V.SetChar(key, spec)
  local d = db()
  if not d then return end
  if key and FLT.IsMyChar and FLT.IsMyChar(key) then key = nil end
  d.class, d.char = nil, key
  if W.Set then W.Set(key) end
  local GV = FLT.GearValue
  dropBase()
  if key and alt() then
    if spec then local c = W.DB(); c.gearSpec = spec; if GV and GV.Retarget then GV.Retarget() end end
  else
    d.char = nil
    if GV and GV.Retarget then GV.Retarget() end
    if GV and GV.SetSpec then GV.SetSpec(spec) end
  end
  changed()
end
-- pick: class token (nil = your own) and archetype index (nil = active talents)
function V.Set(cls, spec)
  local d = db()
  if not d then return end
  if cls == realClass() then cls = nil end
  d.char = nil
  if W.key and W.Set then W.Set(nil) end -- (a class, not one of your characters)
  d.class = cls
  local GV = FLT.GearValue
  dropBase()
  if cls then
    local o = V.OtherDB()
    o.gearSpec = spec or o.gearSpec or 1
    if GV and GV.Retarget then GV.Retarget() end
  else
    if GV and GV.Retarget then GV.Retarget() end
    if GV and GV.SetSpec then GV.SetSpec(spec) end
  end
  changed()
end

-- the menu: every class, each with its archetypes
local function grey(s) return "|cff9a968c" .. s .. "|r" end
function V.MenuItems()
  local items, mine, cur, curSpec = {}, realClass(), V.Class(), V.Spec()
  local chars = W.Candidates and W.Candidates() or {}
  local extras, ownWeights = {}, false
  if alt() or not V.Other() then extras, ownWeights = V.Extras() end
  local function withExtras(children) for _, e in ipairs(extras) do children[#children + 1] = e end end
  local byChar = #chars >= 2 -- (only the played character: the class list alone, as before)
  if byChar then
    items[1] = { label = grey(L["Your characters"]) }
    for _, c in ipairs(chars) do
      local d = c.d
      local on = (W.key == c.key) or (W.key == nil and c.mine and not V.Other())
      local children = {}
      if c.mine then children[1] = { key = "@" .. c.key .. ":", label = L["Active spec"], checked = on and curSpec == nil and not ownWeights } end
      for i, s in ipairs(V.Specs(d.class)) do
        children[#children + 1] = { key = "@" .. c.key .. ":" .. i, label = L[s.name], checked = on and curSpec == i }
      end
      if on then withExtras(children) end
      items[#items + 1] = { key = "@" .. c.key .. ":", checked = on, children = #children > 0 and children or nil,
        label = FLT.Ess.ClassHex(d.class) .. charName(c.key, d) .. "|r  " .. grey(string.format(L["Level %d"], d.lv or 1) .. (c.mine and ("  " .. L["(you)"]) or "")) }
    end
    items[#items + 1] = { label = grey(L["Any class"]) }
  end
  for _, c in ipairs(V.CLASSES) do
    local children = {}
    if c == mine then children[1] = { key = c .. ":", label = L["Active spec"], checked = cur == c and curSpec == nil and not ownWeights } end
    for i, s in ipairs(V.Specs(c)) do
      children[#children + 1] = { key = c .. ":" .. i, label = L[s.name], checked = cur == c and curSpec == i }
    end
    if c == mine and not byChar and cur == c then withExtras(children) end
    local on = cur == c and not alt() and not (byChar and c == mine)
    if byChar then for _, ch in ipairs(children) do ch.checked = ch.checked and on end end
    items[#items + 1] = { key = c .. ":", label = className(c) .. ((c == mine and not byChar) and ("  |cff9a968c" .. L["(you)"] .. "|r") or ""),
      checked = on, children = #children > 0 and children or nil }
  end
  return items
end
function V.Pick(key)
  local extra = tostring(key):match("^!(.+)$")
  if extra then V.PickExtra(extra); return end
  local who, ws = tostring(key):match("^@(.+):(%d*)$")
  if who then V.SetChar(who, tonumber(ws)); return end
  local c, s = tostring(key):match("^(%u+):(%d*)$")
  if c then V.Set(c, tonumber(s)) end
end

-- at login: the character picked last time, when he is still one of yours on this server and faction
function V.Restore()
  local d = db()
  if not (d and d.char) then return end
  for _, c in ipairs(W.Candidates and W.Candidates() or {}) do
    if c.key == d.char and not c.mine then W.Set(c.key); if V._button then V._button:Paint() end return end
  end
  d.char = nil
end
if CreateFrame then
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function() FLT.SafeCall("ViewAs", V.Restore) end)
end

-- the header button at the top right (UI/MainFrame.lua calls this with the window and the name text)
function FLT.Ess.ViewSelector(frame, anchor)
  local b = CreateFrame("Button", nil, frame)
  b:SetSize(230, 26)
  -- at the right of the head, left of the search field (2026-12-17, user: it sat between the side menu and the page)
  local right = FLT.UI.searchBox or FLT.UI.settingsButton
  if right then b:SetPoint("RIGHT", right, "LEFT", -10, 0) else b:SetPoint("LEFT", anchor, "RIGHT", 16, 0) end
  b:SetFrameLevel(frame:GetFrameLevel() + 25)
  FLT.UI.Plate(b, 26)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 0.10))
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(20, 20); b.icon:SetPoint("LEFT", 4, 0)
  b.text = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0); b.text:SetPoint("RIGHT", -18, 0); b.text:SetJustifyH("LEFT"); b.text:SetWordWrap(false)
  local arrow = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormalSmall"); arrow:SetPoint("RIGHT", -6, 0); arrow:SetText("v")
  function b:Paint()
    local c = V.Class()
    local tc = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[c]
    if tc then
      self.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles"); self.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    end
    local col = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[c]
    self.text:SetText(V.Label())
    if col then self.text:SetTextColor(col.r, col.g, col.b) end
  end
  b:SetScript("OnClick", function(self) UI.OpenCascadeMenu(self, V.MenuItems, V.Pick, 190) end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L["Character, class and archetype"])
    GameTooltip:AddLine(L["Your own weights and gear sets are in your character's list, after the specs."], 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(L["Every tab shows what fits this class: Armory sets and BiS, dungeon loot, class quests, gear values and auction upgrades."], 1, 1, 1, true)
    local a = alt()
    if a then
      GameTooltip:AddLine(string.format(L["%s's gear, level, reputation and quests, as saved at the last login."], charName(W.key, a)), 0.6, 0.85, 1, true)
    elseif #(W.Candidates and W.Candidates() or {}) >= 2 then
      GameTooltip:AddLine(L["Pick one of your characters to see his gear, reputation and quests."], 0.8, 0.8, 0.8, true)
    end
    if V.Other() then GameTooltip:AddLine(L["Another class: no upgrade arrows (your gear is not that class's)."], 1, 0.6, 0.3, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:Paint()
  V._button = b
  return b
end
