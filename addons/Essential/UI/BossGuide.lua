-- Essential: Tactics of a boss on its page in Dungeons & Raids (2026-12-24): a few short lines per role, hand-written
-- (Essential_Data_Bosses/Data/BossGuideRaids.lua and BossGuideDungeons.lua, read when the first boss is opened).
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end

local ROLES = {
  { "all", N"Everyone", { 1, 0.82, 0.20 }, "Interface\\Icons\\INV_Misc_GroupLooking" },
  { "tank", N"Tank", { 0.45, 0.68, 1.00 }, "Interface\\Icons\\INV_Shield_06" },
  { "healer", N"Healer", { 0.45, 0.90, 0.50 }, "Interface\\Icons\\Spell_Holy_FlashHeal" },
  { "dps", N"Damage dealers", { 1.00, 0.45, 0.35 }, "Interface\\Icons\\INV_Sword_27" },
}

-- { { role, text }, ... } of a boss, nil = none written
function FLT.BossGuide(d, boss)
  if not (d and boss and boss.name) then return nil end
  local all = d.raid and FLT.BOSS_GUIDE_RAIDS or not d.raid and FLT.BOSS_GUIDE_DUNGEONS
  local t = all and all[d.name]
  t = t and t[boss.name]
  return t and #t > 0 and t or nil
end

-- the lines on a boss's page, from y down; returns the y below them
function UI.DrawTactics(host, guide, y)
  local W = 510
  for _, role in ipairs(ROLES) do
    local lines = {}
    for _, g in ipairs(guide) do if g[1] == role[1] then lines[#lines + 1] = g[2] end end
    if #lines > 0 then
      local card = CreateFrame("Frame", nil, host); card:SetPoint("TOPLEFT", 0, y); card:SetWidth(W)
      UI.Card(card, card, 5, { 0.28, 0.25, 0.20, 0.90 }, { 0.055, 0.058, 0.068, 0.96 }, "BACKGROUND", 0)
      local edge = card:CreateTexture(nil, "ARTWORK"); edge:SetPoint("TOPLEFT", 3, -4); edge:SetPoint("BOTTOMLEFT", 3, 4); edge:SetWidth(2)
      edge:SetColorTexture(role[3][1], role[3][2], role[3][3], 0.85)
      local icon = card:CreateTexture(nil, "ARTWORK"); icon:SetSize(18, 18); icon:SetPoint("TOPLEFT", 12, -7)
      icon:SetTexture(role[4]); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      local head = UI.NewLine(card, "GameFontNormal", W - 50, role[3]); head:SetPoint("LEFT", icon, "RIGHT", 7, 0); head:SetText(L[role[2]])
      local at = -31
      for _, text in ipairs(lines) do
        local dot = card:CreateTexture(nil, "ARTWORK"); dot:SetSize(4, 4); dot:SetPoint("TOPLEFT", 19, at - 5)
        dot:SetColorTexture(role[3][1], role[3][2], role[3][3], 0.9)
        local fs = UI.NewText(card, "GameFontHighlight", W - 50, { 0.92, 0.90, 0.85 }); fs:SetPoint("TOPLEFT", 37, at)
        fs:SetText(L[text])
        at = at - math.max(14, fs:GetStringHeight() or 14) - 6
      end
      card:SetHeight(-at + 4)
      y = y + at - 10
    end
  end
  return y
end
