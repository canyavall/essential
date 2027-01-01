-- Essential: the pretty tooltips' start and their one switch (Quality of Life > Tooltips > Pretty tooltips; user 2026-12-23:
-- "I dont need the options, only that the tooltip looks better, nothing else"), and three settings of the look below it:
-- opacity, padding, border shadow (user 2026-12-24). The panels are PrettyTooltip's
-- (tools/port_prettytooltip.py): drawn over the game's tooltip, which stays as it is underneath, so lines of other addons are
-- kept; a tooltip whose text the game protects shows as the game's own. Hold Alt for the game's own tooltip.
-- Off from the start: nothing is hooked into the tooltips' data. Loads last in the module.
local _, ns = ...
local FLT = Essential

local PT = { ns = ns }
FLT.Ess.PrettyTips = PT
ns.suspended = true -- until PT.Apply

function ns.hidesAppearance() return FLT.QoL.Get("hideAppearance") end

function PT.On() return ns.suspended == nil end

-- The three settings, handed to the panels' own options; the next tooltip shown is drawn with them.
function PT.Look()
  local get, set = FLT.QoL.Get, ns.setOption
  local opacity = get("prettyOpacity") / 100
  local rest = math.min(1, opacity / 0.9) -- the header band and the armor / school pictures fade along (90 % = the panels' own look)
  set("backdropAlpha", opacity)
  set("headerTopAlpha", 0.96 * rest); set("headerBottomAlpha", 0.96 * rest)
  set("armorTextureAlpha", 0.5 * rest); set("schoolTextureAlpha", 0.5 * rest)
  set("padding", get("prettyPadding"))
  set("glowAlpha", get("prettyShadow") / 100)
end

function PT.Apply()
  local on = FLT.QoL.Get("prettyTips") and true or false
  if on == PT.On() then return end
  if on and not PT.started then PT.started = true; ns.Hooks.install() end
  ns.Hooks.setSuspended(not on)
end

FLT.QoL.On("prettyTips", PT.Apply)
for _, key in ipairs({ "prettyOpacity", "prettyPadding", "prettyShadow" }) do FLT.QoL.On(key, PT.Look) end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() FLT.SafeCall("PrettyTips", PT.Look); FLT.SafeCall("PrettyTips", PT.Apply) end)
