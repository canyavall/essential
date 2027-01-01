-- Essential: the small tracker window, shared (2026-12-23: the gathering tracker's window, also for battlegrounds). Looks like the
-- dungeon run tracker (UI/RunTracker.lua): head with icon, title and X, a grey line, rows, a foot in cells. It can be dragged, keeps
-- its place in settings().pos and uses the dungeon tracker's opacity and scale. What it shows is up to its owner.
local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })

local TW = { W = 236, ROW_H = 18, HEAD_H = 26, SUB_H = 16, FOOT_H = 38 }
FLT.Ess.TrackerWindow = TW
local W = TW.W

-- 125 -> "2:05", 3725 -> "1:02:05"
function TW.Clock(sec)
  sec = math.floor(sec)
  if sec >= 3600 then return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60) end
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local function cornerTip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_NONE"); GameTooltip:ClearAllPoints()
  GameTooltip:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 0, 0)
end
local function hideTip() GameTooltip:Hide() end

-- o: name, place = { x, y } from the screen's top right, settings() = the table that keeps pos, foot = { 3 labels },
--    onClose, closeTip, closeNote, headTip() (adds the tooltip's lines, false = none), onHead (click), rowTip(row),
--    footTip() (as headTip, for the foot), rowClick(row),
--    stop = { tip, note, fn } (a second button, optional)
function TW.New(o)
  local f = CreateFrame("Frame", o.name, UIParent)
  f:SetSize(W, 120); f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true)
  f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  local function dragStart() f:StartMoving() end
  local function dragStop()
    f:StopMovingOrSizing()
    local l, t = f:GetLeft(), f:GetTop()
    if not (l and t) then return end
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    o.settings().pos = { l, t }
  end
  f:SetScript("OnDragStart", dragStart); f:SetScript("OnDragStop", dragStop)
  local pos = o.settings().pos
  if type(pos) == "table" and pos[1] and pos[2] then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
  else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", o.place[1], o.place[2]) end
  f._ofaNoBG = true
  f.bg = UI.UnmarkBG(UI.FramedPanel(f))
  local deco = CreateFrame("Frame", nil, f); deco:SetAllPoints(f); deco:SetFrameLevel((f:GetFrameLevel() or 0) + 15)
  UI.WindowFrame(deco, f, true)

  f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(16, 16); f.icon:SetPoint("TOPLEFT", 9, -7)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormal"); f.title:SetPoint("LEFT", f.icon, "RIGHT", 5, 0)
  f.title:SetJustifyH("LEFT"); f.title:SetWordWrap(false); f.title:SetTextColor(FLT.TextC(1, 0.82, 0.2))

  local last = UI.CloseButton(f, o.onClose)
  last:SetSize(18, 16); last:SetPoint("TOPRIGHT", -5, -6)
  last:SetScript("OnEnter", function(self)
    cornerTip(self); GameTooltip:AddLine(o.closeTip, 0.9, 0.9, 0.9)
    GameTooltip:AddLine(o.closeNote, 0.6, 0.6, 0.6, true); GameTooltip:Show()
  end)
  last:SetScript("OnLeave", hideTip)
  if o.stop then
    -- o.stop.label: a word on the button (Battleground timers' "Leave") instead of the red square
    local stop = UI.GoldButton(f, o.stop.label or "", o.stop.label and 46 or 18, 16, nil, 10); stop:SetPoint("RIGHT", last, "LEFT", -2, 0)
    if not o.stop.label then
      stop.sq = stop:CreateTexture(nil, "OVERLAY"); stop.sq:SetSize(7, 7); stop.sq:SetPoint("CENTER"); stop.sq:SetColorTexture(FLT.SkinC(0.9, 0.35, 0.3))
    end
    f.stop = stop
    stop:SetScript("OnClick", o.stop.fn)
    stop:SetScript("OnEnter", function(self)
      cornerTip(self); GameTooltip:AddLine(o.stop.tip, 1, 0.82, 0.2); GameTooltip:AddLine(o.stop.note, 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    stop:SetScript("OnLeave", hideTip)
    last = stop
  end
  f.title:SetPoint("RIGHT", last, "LEFT", -4, 0)
  local hb = CreateFrame("Button", nil, f); hb:SetPoint("TOPLEFT", 4, -4); hb:SetPoint("RIGHT", last, "LEFT", -2, 0)
  hb:SetHeight(TW.HEAD_H + TW.SUB_H - 6); hb:RegisterForDrag("LeftButton")
  hb:SetScript("OnDragStart", dragStart); hb:SetScript("OnDragStop", dragStop)
  if o.onHead then hb:SetScript("OnClick", o.onHead) end
  hb:SetScript("OnEnter", function(self)
    if not o.headTip then return end
    cornerTip(self)
    if o.headTip() ~= false then GameTooltip:Show() end
  end)
  hb:SetScript("OnLeave", hideTip)

  f.sub = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.sub:SetPoint("TOPLEFT", 10, -TW.HEAD_H)
  f.sub:SetPoint("RIGHT", f, "RIGHT", -10, 0); f.sub:SetJustifyH("LEFT"); f.sub:SetTextColor(FLT.TextC(0.62, 0.60, 0.55))
  f.rows = {}
  f.more = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); f.more:SetJustifyH("LEFT")

  f.foot = CreateFrame("Frame", nil, f); f.foot:SetSize(W, TW.FOOT_H)
  if o.footTip then
    f.foot:EnableMouse(true); f.foot:RegisterForDrag("LeftButton")
    f.foot:SetScript("OnDragStart", dragStart); f.foot:SetScript("OnDragStop", dragStop)
    f.foot:SetScript("OnEnter", function(self) cornerTip(self); if o.footTip() ~= false then GameTooltip:Show() end end)
    f.foot:SetScript("OnLeave", hideTip)
  end
  local line = f.foot:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); line:SetHeight(1)
  line:SetPoint("TOPLEFT", 5, 0); line:SetPoint("TOPRIGHT", -5, 0)
  local cw = (W - 8) / 3
  f.cells, f.labels = {}, {}
  for i, label in ipairs(o.foot) do
    local x = 4 + (i - 1) * cw
    local l = FLT.NewFS(f.foot, nil, "OVERLAY", "GameFontNormalSmall"); l:SetText(L[label]); l:SetTextColor(FLT.TextC(1, 0.82, 0.2))
    l:SetPoint("TOPLEFT", f.foot, "TOPLEFT", x + 6, -6)
    local v = FLT.NewFS(f.foot, nil, "OVERLAY", "GameFontHighlight"); v:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -2)
    if i > 1 then
      local sep = f.foot:CreateTexture(nil, "ARTWORK"); sep:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.40)); sep:SetWidth(1)
      sep:SetPoint("TOPLEFT", f.foot, "TOPLEFT", x, -4); sep:SetPoint("BOTTOMLEFT", f.foot, "BOTTOMLEFT", x, 4)
    end
    f.cells[i], f.labels[i] = v, l
  end

  -- row i: icon, name, qty (gold, 74 from the right) and val (right), placed below the rows before it
  function f.Row(i)
    local r = f.rows[i]
    if not r then
      r = CreateFrame("Button", nil, f); r:SetSize(W - 16, TW.ROW_H)
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 0, 0)
      r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      r.val = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.val:SetPoint("RIGHT", 0, 0); r.val:SetJustifyH("RIGHT")
      r.qty = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.qty:SetPoint("RIGHT", r, "RIGHT", -74, 0)
      r.qty:SetJustifyH("RIGHT"); r.qty:SetTextColor(FLT.TextC(1, 0.82, 0.2))
      r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
      r.name:SetPoint("RIGHT", r.qty, "LEFT", -4, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
      r:SetPoint("TOPLEFT", f, "TOPLEFT", 9, -(TW.HEAD_H + TW.SUB_H + (i - 1) * TW.ROW_H))
      r:SetScript("OnEnter", function(self) cornerTip(f); if o.rowTip(self) ~= false then GameTooltip:Show() end end)
      r:SetScript("OnLeave", hideTip)
      if o.rowClick then r:SetScript("OnClick", o.rowClick) end
      function r.Indent(px) r.icon:SetPoint("LEFT", px, 0) end
      -- a progress bar behind the row: part 0..1 filled, in a color (part nil = no bar)
      function r.Bar(part, cr, cg, cb)
        if part and not r.fill then
          r.track = r:CreateTexture(nil, "BACKGROUND", nil, 0)
          r.track:SetPoint("TOPLEFT", -3, -1); r.track:SetPoint("BOTTOMRIGHT", 3, 0)
          r.fill = r:CreateTexture(nil, "BACKGROUND", nil, 1)
          r.fill:SetPoint("TOPLEFT", -3, -1); r.fill:SetPoint("BOTTOMLEFT", -3, 0)
        end
        if not r.fill then return end
        r.track:SetShown(part and true or false); r.fill:SetShown(part and part > 0 or false)
        if not part then return end
        r.track:SetColorTexture(cr, cg, cb, 0.15); r.fill:SetColorTexture(cr, cg, cb, 0.55)
        r.fill:SetWidth(math.max(1, (W - 10) * math.min(1, part)))
      end
      f.rows[i] = r
    end
    r:Show()
    return r
  end
  -- after the rows: n rows used, more = a grey line below them (nil = none); hides the others, places the foot, sizes the window
  -- noFoot: without the cells at the bottom
  function f.Finish(n, more, noFoot)
    for i = n + 1, #f.rows do f.rows[i]:Hide() end
    local y = -(TW.HEAD_H + TW.SUB_H + n * TW.ROW_H)
    f.more:SetShown(more and true or false)
    if more then
      f.more:SetText(more); f.more:ClearAllPoints(); f.more:SetPoint("TOPLEFT", f, "TOPLEFT", 10, y - 2)
      y = y - 16
    end
    f.foot:ClearAllPoints(); f.foot:SetPoint("TOPLEFT", f, "TOPLEFT", 0, y - 4)
    f.foot:SetShown(not noFoot)
    f:SetHeight(-y + 4 + (noFoot and 0 or TW.FOOT_H) + 4)
    -- the dungeon tracker's opacity and scale (its cog), so all trackers look alike
    local RT = FLT.RunTracker
    local cfg = RT and RT.Cfg and RT.Cfg() or {}
    if f.bg and f.bg.SetColor then f.bg:SetColor(0.045, 0.045, 0.055, 0.96 * (cfg.bgAlpha or 0.85)) end
    local sc = tonumber(cfg.scale); f:SetScale((sc and sc >= 0.6 and sc <= 2) and sc or 1)
  end
  return f
end

-- show or hide a tracker; while shown, update() runs once a second. holder keeps the ticker.
function TW.Run(holder, frame, on, tag, update)
  if on then
    frame:Show()
    if not holder.ticker and C_Timer and C_Timer.NewTicker then
      holder.ticker = C_Timer.NewTicker(1, function() FLT.SafeCall(tag, update) end)
    end
  else
    if frame then frame:Hide() end
    if holder.ticker then holder.ticker:Cancel(); holder.ticker = nil end
  end
end
