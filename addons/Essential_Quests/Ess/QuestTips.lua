-- Essential: quest lines on item tooltips and Alt+click an item to open it in the Quests tab (switches: Quality of Life,
-- Ess/Modules.lua). Settings live in OneForAllDB.ess.
local _, FLT = ..., Essential
local Q = FLT.Ess.Quests
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local T = {}
FLT.Ess.QuestTips = T

local DEFAULTS = { tip = true, tipMax = 3, altClick = true }

-- Only valid after SavedVariables are loaded (PLAYER_LOGIN or later); never call at file load.
function T.DB()
  OneForAllDB = OneForAllDB or {}
  local db = OneForAllDB.ess
  if type(db) ~= "table" then db = {}; OneForAllDB.ess = db end
  for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
  return db
end

local ROLE = { objective = "needs it", starts = "starts from it", provided = "given during the quest" }

-- Lines for one item; returns a list of { text, r, g, b } (testable without a tooltip).
function T.Lines(itemID)
  local list, verdict = Q.ItemVerdict(itemID)
  if not list then return {} end
  local out, shown = {}, 0
  local max = T.DB().tipMax or 3
  for _, e in ipairs(list) do
    if e.status ~= "na" and shown < max then
      shown = shown + 1
      out[#out + 1] = { "|cffffd100" .. L["Quest: "] .. "|r" .. (Q.Name(e.qid) or e.qid) .. " |cff9a968c(" .. L[ROLE[e.role] or e.role]
        .. ")|r  " .. (Q.STATUS_TEXT[e.status] or ""), 1, 1, 1 }
    end
  end
  local hidden = 0
  for _, e in ipairs(list) do if e.status ~= "na" then hidden = hidden + 1 end end
  hidden = hidden - shown
  if hidden > 0 then out[#out + 1] = { string.format(L["... and %d more quests"], hidden), 0.6, 0.6, 0.6 } end
  -- OneForAll already prints its own leftover line for mob drops; do not say it twice
  local ofaLeftover = FLT.QoL and FLT.QoL.IsLeftoverQuestItem and FLT.QoL.IsLeftoverQuestItem(itemID)
  if verdict and not (verdict == "leftover" and ofaLeftover) then out[#out + 1] = { Q.VERDICT_TEXT[verdict], 1, 1, 1 } end
  if #out > 0 and T.DB().altClick then out[#out + 1] = { L["Alt+click: open in Essentials Forever > Quests"], 0.5, 0.5, 0.5 } end
  return out
end

local function onItemTooltip(tt)
  if not T.DB().tip or not tt or not tt.GetItem then return end
  local _, link = tt:GetItem()
  link = FLT.Str and FLT.Str(link) or (type(link) == "string" and link or nil)
  local id = link and tonumber(link:match("item:(%d+)"))
  if not id then return end
  for _, line in ipairs(T.Lines(id)) do tt:AddLine(line[1], line[2], line[3], line[4], true) end
end
T.OnItemTooltip = onItemTooltip

function T.Setup()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
      if tt == GameTooltip or tt == ItemRefTooltip then onItemTooltip(tt) end
    end)
  else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tt and tt.HookScript then pcall(tt.HookScript, tt, "OnTooltipSetItem", onItemTooltip) end
    end
  end
  if hooksecurefunc and HandleModifiedItemClick then
    hooksecurefunc("HandleModifiedItemClick", function(link)
      if not (IsAltKeyDown and IsAltKeyDown()) or not T.DB().altClick then return end
      link = type(link) == "string" and link or nil
      local id = link and tonumber(link:match("item:(%d+)"))
      if id and Q.ItemQuests(id) and FLT.Ess.QuestsUI then FLT.Ess.QuestsUI.OpenItem(id) end
    end)
  end
end

if CreateFrame then
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function() T.Setup() end)
end
