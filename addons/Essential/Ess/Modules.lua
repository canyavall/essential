-- Essential: suite glue. /ess, the side menu's "Modules" group, Essential's Quality of Life rows, and a guard that
-- keeps the original OneForAll from running next to this fork (both own OneForAllDB).
local _, FLT = ...
FLT.Ess = FLT.Ess or {}
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local M = {}
FLT.Ess.Modules = M

local function isLoaded(name)
  if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) and true or false end
  return IsAddOnLoaded and IsAddOnLoaded(name) and true or false
end
M.isLoaded = isLoaded

-- Run a slash command typed as text ("/fish") through whichever addon registered it.
function M.RunSlash(cmd, rest)
  cmd = cmd:lower()
  for key, fn in pairs(SlashCmdList or {}) do
    for i = 1, 10 do
      local s = _G["SLASH_" .. key .. i]
      if not s then break end
      if s:lower() == cmd then fn(rest or ""); return true end
    end
  end
  return false
end

-- (the side menu's "Modules" group with Layers is gone, user 21.12.: "not interested to show other modules";
-- it keeps its minimap button and /ls; Settings > Modules turns it on and off)
local MM = FLT.Ess.ModuleManager
-- a command of a module that is turned off: say so
function M.Missing(key) if MM then MM.Missing(key) end end

-- Quality of Life rows for Essential's own switches (were pages of the removed plugins tab): quest lines and auction
-- prices on item tooltips; check(g, label, desc, tip, key, indent, get, set) as in UI/QoL.lua
local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local T, A = FLT.Ess.QuestTips, FLT.Ess.Auction
  if not (T or A) then return end -- (both modules off: no empty heading)
  local g = group(c, "Item tooltips")
  if T then
    check(g, "Quest lines on items", "Which quests use an item and whether you still need it.", nil, nil, nil,
      function() return T.DB().tip end, function(v) T.DB().tip = v end)
    check(g, "Alt+click opens the item", "Alt+click an item link to see its quests in the Quests tab.", nil, nil, nil,
      function() return T.DB().altClick end, function(v) T.DB().altClick = v end)
  end
  if A then
    check(g, "Auction price on items", "The last price seen at the auction house, on item tooltips.", nil, nil, nil,
      function() return A.Settings().tip end, function(v) A.Settings().tip = v end)
  end
end

-- The original OneForAll and this fork share SavedVariables; never let both run.
function M.CheckDuplicate()
  if not isLoaded("OneForAll") then return false end
  if C_AddOns and C_AddOns.DisableAddOn then pcall(C_AddOns.DisableAddOn, "OneForAll")
  elseif DisableAddOn then pcall(DisableAddOn, "OneForAll") end
  local text = "|cffff4040Essential:|r the original OneForAll is also loaded. It has been disabled - type /reload. "
    .. "Uninstall OneForAll in CurseForge so it does not come back."
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(text) end
  return true
end

-- A LibDBIcon button its addon wants shown (its "hide" setting off): EllesmereUI's minimap hides the addon buttons it
-- groups, and the collector (MinimapCollector.lua) leaves hidden buttons out of its bar - it shows these again.
function FLT.Ess.WantShown(f)
  local name = f and f.GetName and f:GetName()
  local key = type(name) == "string" and name:match("^LibDBIcon10_(.+)$")
  local ldb = key and LibStub and LibStub("LibDBIcon-1.0", true)
  local obj = ldb and type(ldb.objects) == "table" and ldb.objects[key]
  if not obj then return false end
  return not (type(obj.db) == "table" and obj.db.hide)
end

-- /ess buttons: the minimap button collector's report plus every LibDBIcon button, shown in chat and kept in
-- OneForAllDB.ess.debug.buttonsDump (read after /reload, chat can't be copied)
function M.DumpButtons()
  local lines = {}
  local say = FLT.Msg or print
  local function add(s) lines[#lines + 1] = s; say(s) end
  local oldMsg = FLT.Msg
  FLT.Msg = add
  if FLT.PrintMinimapCollector then pcall(FLT.PrintMinimapCollector) end
  FLT.Msg = oldMsg
  local ldb = LibStub and LibStub("LibDBIcon-1.0", true)
  if ldb and type(ldb.objects) == "table" then
    for name, f in pairs(ldb.objects) do
      local p = f.GetParent and f:GetParent()
      local pt, rel, _, x, y = f:GetPoint(1)
      add(("LDB %s: shown %s, visible %s, alpha %.2f, parent %s, point %s %s %.0f %.0f, size %.0f"):format(tostring(name),
        tostring(f:IsShown()), tostring(f:IsVisible()), f:GetAlpha() or 0, tostring(p and p.GetName and p:GetName()),
        tostring(pt), tostring(rel and rel.GetName and rel:GetName()), x or 0, y or 0, f:GetWidth() or 0))
    end
  else add("LibDBIcon-1.0 not loaded") end
  FLT.Ess.Sub("debug", {}).buttonsDump = { t = time(), lines = lines }
  say("Saved. Type /reload so Essential writes it to disk.")
end

SLASH_ESSENTIAL1 = "/ess"
SLASH_ESSENTIAL2 = "/essential"
SlashCmdList.ESSENTIAL = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  local verb, rest = msg:match("^(%S+)%s*(.*)$")
  verb = verb and verb:lower()
  if verb == "quest" or verb == "q" then
    if FLT.Ess.QuestsUI then FLT.Ess.QuestsUI.Open(rest) else M.Missing("quests") end
  elseif verb == "bags" then
    if FLT.Ess.QuestsUI then FLT.Ess.QuestsUI.OpenBags() else M.Missing("quests") end
  elseif verb == "auction" or verb == "ah" then
    if FLT.Ess.AuctionUI then FLT.Ess.AuctionUI.Open() else M.Missing("auction") end
  elseif verb == "inspect" then
    if FLT.Ess.Inspect and FLT.Ess.Inspect.Open then FLT.Ess.Inspect.Open(rest ~= "" and rest or nil) else M.Missing("inspect") end
  elseif verb == "bank" then
    if FLT.Ess.BankUI then FLT.Ess.BankUI.Open(rest ~= "" and rest or nil) else M.Missing("bank") end
  elseif verb == "guild" then
    if FLT.Ess.Guild and FLT.Ess.Guild.Open then FLT.Ess.Guild.Open(rest ~= "" and rest or nil) else M.Missing("guild") end
  elseif verb == "pvp" then
    if FLT.Ess.PvP and FLT.Ess.PvP.Slash then FLT.Ess.PvP.Slash(rest) else M.Missing("pvp") end
  elseif verb == "layer" or verb == "layers" then
    FLT.Ess.Layers.Slash(rest)
  elseif verb == "buttons" then
    M.DumpButtons()
  elseif verb == "mobs" or verb == "mob" then
    if FLT.Ess.MobsUI then FLT.Ess.MobsUI.Open(rest ~= "" and rest or nil) else M.Missing("mobs") end
  elseif verb == "drops" or verb == "drop" then
    if FLT.Ess.DropsUI then FLT.Ess.DropsUI.Open(rest ~= "" and rest or nil) else M.Missing("mobs") end
  elseif verb == "gather" or verb == "farm" then
    if not FLT.Ess.GatherUI then M.Missing("gathering")
    elseif rest == "stop" then -- /ess gather stop: ends the running session
      local s = FLT.Ess.Gather.EndSession()
      local say = FLT.Msg or print
      say(s and string.format(L["Farming session stopped: %d kills, %d gathers."], s.kills or 0, s.n) or L["No farming session is running."])
    elseif rest:match("^share") and FLT.Ess.GatherShare then FLT.Ess.GatherShare.Slash(rest:match("^share%s*(.-)%s*$")) -- [on | off | clear]
    else FLT.Ess.GatherUI.Open() end
  elseif verb == "load" then
    FLT.LoadTimes.Slash()
  elseif verb == "look" then
    if FLT.Looks then FLT.Looks.Slash(rest) end
  elseif verb == "perf" then
    FLT.Perf.Slash(rest)
  elseif verb == "errors" or verb == "err" then
    if FLT.Ess.Debug then FLT.Ess.Debug.Slash(rest) end
  elseif verb == "ring" then
    if FLT.Ess.TrackRing then FLT.Ess.TrackRing.Slash(rest) else M.Missing("gathering") end
  elseif verb == "scan" then
    if not FLT.Ess.Auction then M.Missing("auction") else
      local ok, why = FLT.Ess.Auction.Scan()
      if not ok and FLT.Msg then FLT.Msg(why) end
    end
  elseif verb == "modules" then
    if MM then MM.Open() end
  elseif verb == "options" then
    FLT:OpenPanel("qol")
  elseif SlashCmdList.ONEFORALL then
    SlashCmdList.ONEFORALL(msg)
  end
end

-- Quality of Life is the last page of the menu.
function M.QoLLast()
  local UI = FLT.UI
  if not (UI and type(UI.panels) == "table") then return end
  for _, spec in ipairs(UI.panels) do if spec.key == "qol" then spec.order = 50 end end
  table.sort(UI.panels, function(a, b) return (a.order or 99) < (b.order or 99) end)
end
M.QoLLast()

if CreateFrame then
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function() M.CheckDuplicate() end)
end
