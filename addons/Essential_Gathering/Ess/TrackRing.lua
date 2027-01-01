-- Essential: a faint ring on the minimap showing how far the game's herb / ore tracking reaches (its yellow dots).
-- The game sends tracked nodes only within a fixed distance; the ring is that distance at the minimap's zoom.
-- The distance: AUTO (default) = 80% of the minimap's radius at its zoom, where the game's dots start showing (user 18.12.:
-- "I see them around 10% from the border, in any direction"); /ess ring <yards> fixes one, /ess ring auto goes back.
local _, FLT = ..., Essential

local TR = {}
FLT.Ess.TrackRing = TR

-- minimap diameter in yards per zoom level 0-5, outdoors / indoors (the sizes HereBeDragons-Pins uses)
TR.SIZE = { out = { 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }, ins = { 300, 240, 180, 120, 80, 50 } }
TR.TEXTURE = "Interface\\AddOns\\Essential\\Assets\\track_ring"
TR.ALPHA = 0.11 -- the fill: 89% transparent
TR.COLOR = { 0.25, 0.55, 1 } -- blue

TR.AUTO = 0.80 -- (0.9, 0.85, 0.82 were a bit far, user 18.12.)
local DEFAULTS = { enabled = true }
function TR.Settings() return FLT.Ess.Sub("trackRing", DEFAULTS) end

-- GatherMate2 (while still installed): its node icons turn into its coloured circle at the ring's distance (its slider: 50-240)
function TR.SyncGM2()
  local gm = _G.GatherMate2
  local p = gm and gm.db and gm.db.profile
  if p then p.trackDistance = math.max(50, math.min(240, TR.Yards())) end
end

-- the yards from the minimap's centre to its edge: the client's own number when it has one, else the classic table
function TR.ViewRadius(zoom, indoors)
  if C_Minimap and C_Minimap.GetViewRadius then
    local ok, r = pcall(C_Minimap.GetViewRadius)
    if ok and type(r) == "number" and r > 0 then return r end
  end
  return (TR.SIZE[indoors and "ins" or "out"][(zoom or 0) + 1] or TR.SIZE.out[1]) / 2
end

-- the distance in yards: the fixed one, else AUTO of the minimap's radius now
function TR.Yards()
  local s = TR.Settings()
  if s.yards then return s.yards end
  local zoom = Minimap and Minimap.GetZoom and Minimap:GetZoom() or 0
  return TR.ViewRadius(zoom, IsIndoors and IsIndoors()) * TR.AUTO
end

-- the ring's radius in pixels for a distance at a zoom level on a minimap this wide
function TR.Radius(yards, zoom, indoors, width)
  return yards / TR.ViewRadius(zoom, indoors) * (width / 2)
end

local tex
function TR.Update()
  if not Minimap then return end
  local s = TR.Settings()
  if not tex then
    tex = Minimap:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(TR.TEXTURE)
    tex:SetPoint("CENTER")
    tex:SetVertexColor(TR.COLOR[1], TR.COLOR[2], TR.COLOR[3], TR.ALPHA)
    TR._tex = tex
  end
  local r = TR.Radius(TR.Yards(), Minimap.GetZoom and Minimap:GetZoom() or 0, IsIndoors and IsIndoors(), Minimap:GetWidth() or 140)
  tex:SetSize(r * 2, r * 2)
  tex:SetShown(s.enabled and r > 0)
end

-- /ess ring: on / off; /ess ring 120: the distance in yards; /ess ring auto: 80% of the minimap
function TR.Slash(rest)
  local s, n = TR.Settings(), tonumber(rest)
  if n and n > 0 then s.yards, s.enabled = n, true
  elseif type(rest) == "string" and rest:lower():match("^%s*auto") then s.yards, s.enabled = nil, true
  else s.enabled = not s.enabled end
  TR.Update()
  TR.SyncGM2()
  local say = FLT.Msg or print
  say(s.enabled and string.format("Tracking ring: %d yards%s.", TR.Yards(), s.yards and "" or " (auto: 80% of the minimap)") or "Tracking ring: off.")
  if Minimap then
    local zoom, indoors = Minimap.GetZoom and Minimap:GetZoom() or 0, IsIndoors and IsIndoors()
    say(string.format("Minimap: zoom %d, %s, edge at %.0f yards (%s), %d px wide.", zoom, indoors and "indoors" or "outdoors",
      TR.ViewRadius(zoom, indoors), (C_Minimap and C_Minimap.GetViewRadius) and "client" or "table", Minimap:GetWidth() or 0))
    local GP = FLT.Ess.GatherPins
    if GP then
      local near, best = GP.NearTick()
      say(string.format("Gathering pins: %d on the minimap, %d within %.0f yards (ring only), nearest %s.", GP._placed and GP._placed.mini or 0,
        near, GP.NearYards(), best and string.format("%.0f yards", best) or "unknown"))
    end
  end
end

-- Essential QoL rows (UI/QoL.lua): after the loot sparkles
local prevRows = FLT.Ess.QoLRows
function FLT.Ess.QoLRows(c, group, check)
  if prevRows then prevRows(c, group, check) end
  local g = group(c, "Tracking range")
  check(g, "Tracking range on the minimap", "A faint blue area: how far herb and ore tracking (the yellow dots) reaches.",
    "Its size follows the minimap's zoom (80% of it). A fixed one: /ess ring <yards>, e.g. /ess ring 200; back: /ess ring auto.", nil, nil,
    function() return TR.Settings().enabled end, function(v) TR.Settings().enabled = v; TR.Update() end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "MINIMAP_UPDATE_ZOOM", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_LOGIN" then
    local s = TR.Settings()
    if s.yards == 110 or s.yards == 132 or s.yards == 158 then s.yards = nil end -- the old defaults go auto; a /ess ring value stays
    TR.SyncGM2()
    if Minimap and hooksecurefunc and Minimap.SetZoom then hooksecurefunc(Minimap, "SetZoom", TR.Update) end
    if Minimap and Minimap.HookScript then Minimap:HookScript("OnSizeChanged", TR.Update) end
  end
  TR.Update()
end)
