-- Essential: the layer dialog (Layers.lua does the work). One big button asks the guild; below it who is there, and the two requests of the
-- LayerSwap addon when that is loaded (run as its own slash commands). Opened by the "Layer" element of the info bar, the button on the
-- Guild page, a key (Options > Keybindings > Essential) or /ess layer.
local _, FLT = ...
local UI = FLT.UI
local Y = FLT.Ess.Layers
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local W, PAD, ROWS, ROW_H = 340, 18, 5, 20
local GREEN, GREY, GOLD = { 0.45, 0.90, 0.50 }, { 0.62, 0.60, 0.56 }, { 1, 0.82, 0.38 }
local frame

local function mapName(id)
  local ok, info = pcall(function() return id and id > 0 and C_Map.GetMapInfo(id) end)
  return ok and info and info.name or ""
end
local function layerSwap() return FLT.Ess.Modules.isLoaded("LayerSwap") and SlashCmdList and SlashCmdList.LAYERSWAP ~= nil end

local function build()
  local f = UI.Popup("EssentialLayers", W, 300)
  f:SetFrameStrata("HIGH"); f:SetToplevel(true) -- (under the game's invite question)
  UI.Draggable(f, "layersPos")
  f.title:SetText(L["Swap layer"])
  local w = W - 2 * PAD
  f.box = UI.StatCard(f, 48); f.box:SetPoint("TOPLEFT", PAD, -46); f.box:SetWidth(w)
  f.box.label:SetText(L["Your layer"])

  f.go = UI.GoldButton(f, L["Swap with guild"], w, 36, nil, 15); f.go:SetPoint("TOPLEFT", PAD, -102)
  f.go:SetScript("OnClick", function()
    local phase = Y.State()
    if phase == "joined" or phase == "moved" then Y.Leave() elseif phase then Y.Stop() else Y.Ask() end
  end)
  f.note = UI.NewText(f, "GameFontHighlightSmall", w); f.note:SetPoint("TOPLEFT", PAD, -144); f.note:SetHeight(28); f.note:SetJustifyV("TOP")
  f.note:SetJustifyH("CENTER")

  f.head = UI.NewLine(f, "GameFontNormal", w, GOLD); f.head:SetPoint("TOPLEFT", PAD, -178)
  f.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, f); r:SetSize(w, ROW_H); r:SetPoint("TOPLEFT", PAD, -196 - (i - 1) * ROW_H)
    r.name = UI.NewLine(r, "GameFontHighlightSmall", 120); r.name:SetPoint("LEFT", 2, 0)
    r.zone = UI.NewLine(r, "GameFontDisableSmall", 92); r.zone:SetPoint("LEFT", 126, 0)
    r.state = UI.NewLine(r, "GameFontHighlightSmall", w - 222); r.state:SetPoint("RIGHT", -2, 0); r.state:SetJustifyH("RIGHT")
    f.rows[i] = r
  end
  f.empty = UI.NewText(f, "GameFontDisableSmall", w); f.empty:SetPoint("TOPLEFT", PAD, -198)

  -- what follows moves up when fewer members are listed
  f.foot = CreateFrame("Frame", nil, f); f.foot:SetSize(w, 92)
  f.help = FLT.SkinBlizz(CreateFrame("CheckButton", nil, f.foot, "UICheckButtonTemplate")); f.help:SetSize(22, 22); f.help:SetPoint("TOPLEFT", -2, 0)
  f.help.text2 = UI.NewLine(f.foot, "GameFontHighlight", w - 28); f.help.text2:SetPoint("LEFT", f.help, "RIGHT", 4, 0)
  f.help.text2:SetText(L["Help guild members swap"])
  f.help:SetScript("OnClick", function(self) Y.SetHelp(self:GetChecked()) end)
  f.help:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Help guild members swap"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Guild members on another layer who ask are invited to your group by itself. Never in combat, in a dungeon, on a flight, in a raid or with a full group."], 1, 1, 1, true)
    GameTooltip:AddLine(L["While this is on, guild members with Essentials Forever see your layer and zone."], 0.75, 0.75, 0.75, true); GameTooltip:Show()
  end)
  f.help:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.ls = CreateFrame("Frame", nil, f.foot); f.ls:SetSize(w, 48); f.ls:SetPoint("TOPLEFT", 0, -32)
  local t = UI.NewLine(f.ls, "GameFontDisableSmall", w); t:SetPoint("TOPLEFT", 0, 0); t:SetText(L["Or ask with LayerSwap:"])
  local function other(label, cmd, tip, x)
    local b = UI.GoldButton(f.ls, label, (w - 8) / 2, 24, nil, 12); b:SetPoint("TOPLEFT", x, -18)
    b:SetScript("OnClick", function() Y.Stop(); if SlashCmdList.LAYERSWAP then SlashCmdList.LAYERSWAP(cmd) end end)
    b:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine(label, 1, 0.82, 0); GameTooltip:AddLine(tip, 1, 1, 1, true); GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return b
  end
  f.lsGuild = other(L["Guild chat"], "guild", L["LayerSwap writes its request in guild chat. Reaches guild members who host with LayerSwap."], 0)
  f.lsAll = other(L["Anyone"], "swap", L["LayerSwap looks for a host among all players near you."], (w - 8) / 2 + 8)

  f:SetScript("OnShow", function() Y.Who(); Y.Paint() end)
  f:Hide()
  frame, Y._frame = f, f
  return f
end

local function N(s) return s end
local WORK = {
  asking = N"Asking your guild...", taken = N"%s can help: waiting for the invite...", invite = N"Accept the invite from %s.",
  joined = N"In the group of %s. Waiting for the other layer...",
}
function Y.Paint()
  local f = frame
  if not (f and f:IsShown()) then return end
  local layer = Y.Layer()
  local phase, note, helper = Y.State()
  f.box.value:SetText(layer or "?")
  f.box.value:SetTextColor(FLT.TextC(unpack(phase == "moved" and GREEN or { 1, 1, 1 })))
  f.box.note:SetText(layer and "" or L["Target or point at any NPC"])

  local why = not phase and Y.Hindrance()
  f.go:SetLabel(phase == "joined" and L["Leave group"] or phase == "moved" and L["Leave group"] or phase and L["Stop asking"] or L["Swap with guild"])
  f.go:SetEnabled(not why); f.go:SetLook(not why); f.go:SetGreen(not why and (not phase or phase == "moved"))
  local text = note or why or (phase and string.format(L[WORK[phase] or ""], helper or "?")) or L["Asks guild members with Essentials Forever, not in chat."]
  if why and not phase then text = why end
  f.note:SetText(text)
  local c = phase == "moved" and GREEN or phase and GOLD or GREY
  f.note:SetTextColor(FLT.TextC(c[1], c[2], c[3]))

  local list, can = Y.People(), 0
  for _, p in ipairs(list) do if p.can then can = can + 1 end end
  f.head:SetText(L["Guild helpers"] .. (#list > 0 and ("  |cffb8b2a6" .. string.format(L["%d can swap you now"], can) .. "|r") or ""))
  for i, r in ipairs(f.rows) do
    local p = list[i]
    r:SetShown(p ~= nil)
    if p then
      r.name:SetText(p.name); r.zone:SetText(mapName(p.map))
      local s, k = L["busy"], GREY
      if not p.near then s = L["other continent"]
      elseif not layer then s = string.format(L["Layer %s"], p.layer)
      elseif not p.other then s = L["your layer"]
      elseif p.ready then s, k = L["can help"], GREEN end
      r.state:SetText(s); r.state:SetTextColor(FLT.TextC(k[1], k[2], k[3]))
    end
  end
  if #list > ROWS then f.rows[ROWS].name:SetText(string.format(L["+%d more"], #list - ROWS + 1)); f.rows[ROWS].zone:SetText(""); f.rows[ROWS].state:SetText("") end
  f.empty:SetShown(#list == 0)
  f.empty:SetText(L["Nobody seen yet. Members need Essentials Forever with \"Help guild members swap\" on."])

  local ls = layerSwap()
  local y = -196 - math.max(1.5, math.min(ROWS, #list)) * ROW_H - 8
  f.foot:ClearAllPoints(); f.foot:SetPoint("TOPLEFT", PAD, y)
  f.help:SetChecked(Y.Helping())
  f.ls:SetShown(ls and true or false)
  f:SetHeight(-y + (ls and 78 or 26) + PAD - 2)
end

function Y.Open() local f = frame or build(); if f:IsShown() then Y.Paint() else f:Show() end f:Raise() end
function Y.Toggle() if frame and frame:IsShown() then frame:Hide() else Y.Open() end end
function Y.OnChange()
  Y.Paint()
  if FLT.InfoBar and FLT.InfoBar.Refresh then FLT.InfoBar.Refresh("layer") end
end
-- the info bar gets the element once (user, 2026-12-29: "something easy to access"); taken off, it stays off
function Y.OnLogin()
  local st, q = Y.Settings(), type(OneForAllDB) == "table" and OneForAllDB.qol
  if st.onBar or not (q and q.infoBar == true and type(q.infoBarItems) == "table") then return end
  st.onBar = true
  for _, k in ipairs(q.infoBarItems) do if k == "layer" then return end end
  q.infoBarItems[#q.infoBarItems + 1] = "layer"
  if FLT.InfoBar and FLT.InfoBar.Apply then FLT.InfoBar.Apply() end
end
