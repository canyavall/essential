-- Essential preview: WoW's frame system, enough of it to run the addon's real UI code outside the game.
-- Frames keep their anchors, sizes, scripts and look; Layout() works out where everything is on screen,
-- Draw() returns the list of things to paint (tools/preview/index.html paints them), the Input* functions
-- play mouse and keyboard into the frames' scripts. tools/preview/preview.py drives it.
-- (Lua 5.1, like the game. Python gives MEASURE(font, size, text) -> width in pixels.)

local S = setmetatable({}, { __mode = "k" }) -- object -> its state (the object's own table stays the addon's)
PV = { errors = {}, missing = {}, all = {}, W = 1400, H = 860, now = 0, gen = 0 }
local all = PV.all
local function noop() end
local nextId = 0

local function report(err)
  local msg = tostring(err)
  local e = PV.errors[msg]
  if e then e.n = e.n + 1 else PV.errors[msg] = { n = 1, msg = msg, trace = debug.traceback("", 2), order = PV.now } end
end
PV.Report = report
local function try(fn, ...)
  local args, n = { ... }, select("#", ...)
  local ok, err = xpcall(function() return fn(unpack(args, 1, n)) end, function(e) report(e); return e end)
  return ok, err
end
PV.Try = try
local function dirty() PV.gen = PV.gen + 1 end

------------------------------------------------------------------------------------------------
-- object types
------------------------------------------------------------------------------------------------
local M = {}       -- kind -> methods
local CHAIN = {}   -- kind -> list of method tables to look in
local function chain(kind, ...) CHAIN[kind] = { ... } end

local VERBS = {}
for v in ("Set Get Is Has Can Enable Disable Register Unregister Create Clear Add Remove Update Start Stop Play Lock Unlock " ..
  "Show Hide Use Apply Refresh Reset Toggle Load Release Acquire Adjust Init Raise Lower Scroll Fade Hook Fire Click " ..
  "Highlight Insert Select Deselect Copy Attach Detach Mark Sort Animate Snap Wipe Pause Resume Cancel Run Flash"):gmatch("%a+") do VERBS[v] = true end
local function lookup(o, k)
  local s = S[o]
  local c = s and CHAIN[s.kind]
  if c then for _, t in ipairs(c) do local v = t[k] if v ~= nil then return v end end end
  -- an unknown method (by its verb) does nothing; any other name is a plain field the addon did not set: nil
  if type(k) == "string" then
    local verb = k:match("^(%u%l+)")
    if verb and VERBS[verb] then
      PV.missing[(s and s.kind or "?") .. ":" .. k] = true
      return noop
    end
  end
  return nil
end
local META = { __index = lookup }

local STRATA = { WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }

local function new(kind, parent, name, isRegion)
  nextId = nextId + 1
  local o = setmetatable({}, META)
  local s = { kind = kind, id = nextId, parent = parent, name = name, points = {}, shown = true, alpha = 1, scale = 1,
    children = {}, regions = {}, scripts = {}, region = isRegion }
  S[o] = s
  all[#all + 1] = o
  if name then _G[name] = o end
  if parent and S[parent] then
    local ps = S[parent]
    if isRegion then ps.regions[#ps.regions + 1] = o else ps.children[#ps.children + 1] = o end
  end
  dirty()
  return o, s
end
PV.State = function(o) return S[o] end

------------------------------------------------------------------------------------------------
-- regions (frames, textures, font strings): anchors, size, shown, alpha
------------------------------------------------------------------------------------------------
local R = {}
M.Region = R
local function resolveRel(o, rel)
  if type(rel) == "string" then rel = _G[rel] end
  if rel == nil then local p = S[o].parent; return p or UIParent end
  return rel
end
function R:SetPoint(p, a, b, c, d)
  p = type(p) == "string" and p:upper() or "TOPLEFT"
  local rel, rp, x, y
  if type(a) == "number" or a == nil and type(b) == "number" then x, y = a, b        -- SetPoint(p, x, y)
  elseif a == nil and b == nil then                                                   -- SetPoint(p)
  else
    if type(b) == "string" then rel, rp, x, y = a, b, c, d else rel, x, y = a, b, c end -- (p, rel, rp, x, y) / (p, rel, x, y)
  end
  local s = S[self]
  local pts = s.points
  for i = #pts, 1, -1 do if pts[i].p == p then table.remove(pts, i) end end
  pts[#pts + 1] = { p = p, rel = (rel ~= nil) and resolveRel(self, rel) or nil, rp = rp and rp:upper() or p, x = x or 0, y = y or 0 }
  dirty()
end
function R:ClearAllPoints() S[self].points = {}; dirty() end
function R:ClearPoint(p) local pts = S[self].points; for i = #pts, 1, -1 do if pts[i].p == p then table.remove(pts, i) end end; dirty() end
function R:SetAllPoints(rel)
  rel = rel and resolveRel(self, rel) or nil
  S[self].points = {}
  self:SetPoint("TOPLEFT", rel or resolveRel(self, nil), "TOPLEFT", 0, 0)
  self:SetPoint("BOTTOMRIGHT", rel or resolveRel(self, nil), "BOTTOMRIGHT", 0, 0)
end
function R:GetNumPoints() return #S[self].points end
function R:GetPoint(i)
  local p = S[self].points[i or 1]
  if p then return p.p, p.rel or resolveRel(self, nil), p.rp, p.x, p.y end
end
function R:SetSize(w, h) local s = S[self]; s.w, s.h = w, h or w; dirty() end
function R:SetWidth(w) S[self].w = w; dirty() end
function R:SetHeight(h) S[self].h = h; dirty() end
function R:Show() self:SetShown(true) end
function R:Hide() self:SetShown(false) end
function R:IsShown() return S[self].shown == true end
local function visible(o)
  local s = S[o]
  while s do
    if not s.shown then return false end
    if not s.parent then return true end
    s = S[s.parent]
  end
  return true
end
PV.Visible = visible
function R:IsVisible() return visible(self) end
function R:SetAlpha(a) S[self].alpha = a or 1; dirty() end
function R:GetAlpha() return S[self].alpha end
function R:GetParent() return S[self].parent end
function R:GetName() return S[self].name end
function R:GetDebugName() return S[self].name or ("<" .. S[self].kind .. " " .. S[self].id .. ">") end
function R:GetObjectType() return S[self].kind end
function R:IsObjectType(t) local k = S[self].kind; return k == t or t == "Frame" and not S[self].region or t == "Region" end
function R:IsForbidden() return false end
function R:IsProtected() return false end
function R:SetParent(p)
  local s = S[self]
  local old = s.parent and S[s.parent]
  if old then
    local list = s.region and old.regions or old.children
    for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
  end
  if type(p) == "string" then p = _G[p] end
  s.parent = p
  if p and S[p] then local ps = S[p]; local list = s.region and ps.regions or ps.children; list[#list + 1] = self end
  if not s.region and not s.levelSet then s.level = nil end
  dirty()
end
function R:GetEffectiveScale()
  local s, k = S[self], 1
  if s.region then s = S[s.parent] end
  while s do k = k * (s.scale or 1); s = s.parent and S[s.parent] end
  return k
end
function R:GetScale() return S[self].scale or 1 end
function R:SetScale(k) if k and k > 0 then S[self].scale = k; dirty() end end
function R:GetEffectiveAlpha()
  local s, a = S[self], 1
  while s do a = a * (s.alpha or 1); s = s.parent and S[s.parent] end
  return a
end
-- the rect (in the object's own scale, WoW coordinates: y up)
function R:GetLeft() local r = PV.Rect(self); return r and r.l / self:GetEffectiveScale() end
function R:GetRight() local r = PV.Rect(self); return r and r.r / self:GetEffectiveScale() end
function R:GetTop() local r = PV.Rect(self); return r and r.t / self:GetEffectiveScale() end
function R:GetBottom() local r = PV.Rect(self); return r and r.b / self:GetEffectiveScale() end
function R:GetCenter() local r = PV.Rect(self); if r then local k = self:GetEffectiveScale(); return (r.l + r.r) / 2 / k, (r.t + r.b) / 2 / k end end
function R:GetRect() local r = PV.Rect(self); if r then local k = self:GetEffectiveScale(); return r.l / k, r.b / k, (r.r - r.l) / k, (r.t - r.b) / k end end
function R:GetWidth() local r = PV.Rect(self); if r then return (r.r - r.l) / self:GetEffectiveScale() end; return S[self].w or 0 end
function R:GetHeight() local r = PV.Rect(self); if r then return (r.t - r.b) / self:GetEffectiveScale() end; return S[self].h or 0 end
function R:GetSize() return self:GetWidth(), self:GetHeight() end
function R:IsMouseOver() return PV.hover ~= nil and (PV.hover == self or PV.IsAncestor(self, PV.hover)) end
function R:SetDrawLayer(layer, sub) local s = S[self]; s.layer = layer or s.layer; s.sub = sub or s.sub or 0; dirty() end
function R:GetDrawLayer() return S[self].layer, S[self].sub end
function R:SetIgnoreParentAlpha() end
function R:SetIgnoreParentScale() end
function R:CreateAnimationGroup() return PV.Anim() end

function PV.IsAncestor(a, o)
  local s = S[o]
  while s and s.parent do if s.parent == a then return true end; s = S[s.parent] end
  return false
end

------------------------------------------------------------------------------------------------
-- textures
------------------------------------------------------------------------------------------------
local T = {}
M.Texture = T
chain("Texture", T, R)
chain("MaskTexture", T, R)
chain("Line", T, R)
function T:SetTexture(path, ...)
  local s = S[self]
  s.tex, s.color, s.atlas, s.grad = path, nil, nil, nil
  s.wrap = ...
  dirty()
  return true
end
function T:GetTexture() local s = S[self]; return s.tex or s.atlas end
function T:SetColorTexture(r, g, b, a) local s = S[self]; s.color, s.tex, s.atlas, s.grad = { r or 1, g or 1, b or 1, a or 1 }, nil, nil, nil; dirty() end
function T:SetVertexColor(r, g, b, a) S[self].vc = { r or 1, g or 1, b or 1, a or 1 }; dirty() end
function T:GetVertexColor() local v = S[self].vc or { 1, 1, 1, 1 }; return v[1], v[2], v[3], v[4] end
function T:SetTexCoord(...)
  local n = select("#", ...)
  local a = { ... }
  S[self].lying = nil
  if n == 8 and a[1] == a[5] and a[2] ~= a[6] then S[self].tc, S[self].lying = { a[1], a[3], a[6], a[2] }, true -- a border's top and bottom: turned by 90 degrees
  elseif n == 8 then S[self].tc = { a[1], a[5], a[2], a[4] } -- ULx, LRx (as l, r), ULy, LLy (as t, b)
  elseif n >= 4 then S[self].tc = { a[1], a[2], a[3], a[4] } end
  dirty()
end
function T:GetTexCoord() local t = S[self].tc or { 0, 1, 0, 1 }; return t[1], t[3], t[1], t[4], t[2], t[3], t[2], t[4] end
function T:SetAtlas(name, useSize)
  local s = S[self]
  s.atlas, s.tex, s.color = name, nil, nil
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
  if useSize and info then s.w, s.h = info.width, info.height end
  dirty()
end
function T:GetAtlas() return S[self].atlas end
function T:SetDesaturated(on) S[self].desat = on and true or nil; dirty() end
function T:IsDesaturated() return S[self].desat == true end
function T:SetDesaturation(v) S[self].desat = (v or 0) > 0.5 or nil end
function T:SetBlendMode(m) S[self].blend = m end
function T:SetRotation(r) S[self].rot = r; dirty() end
function T:SetGradient(orient, a, b)
  local function rgba(c) if type(c) == "table" then if c.GetRGBA then return { c:GetRGBA() } end; return { c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, c.a or c[4] or 1 } end end
  S[self].grad = { orient, rgba(a), rgba(b) }; dirty()
end
function T:SetGradientAlpha(orient, r1, g1, b1, a1, r2, g2, b2, a2) S[self].grad = { orient, { r1, g1, b1, a1 }, { r2, g2, b2, a2 } }; dirty() end
function T:AddMaskTexture(m) S[self].mask = m end
function T:RemoveMaskTexture() S[self].mask = nil end
function T:SetMask(path) S[self].maskPath = path end
-- lines (CreateLine)
function T:SetStartPoint(rp, rel, x, y) S[self].lineA = { rp, rel, x or 0, y or 0 }; dirty() end
function T:SetEndPoint(rp, rel, x, y) S[self].lineB = { rp, rel, x or 0, y or 0 }; dirty() end
function T:SetThickness(n) S[self].thick = n end

------------------------------------------------------------------------------------------------
-- fonts and font strings
------------------------------------------------------------------------------------------------
local FONT_SERIF = "Fonts\\FRIZQT__.TTF"
local F = {}  -- font objects
M.Font = F
chain("Font", F)
local function fontObj(name, size, r, g, b, path, flags)
  local o, s = new("Font", nil, name)
  s.font = { path = path or FONT_SERIF, size = size or 12, flags = flags or "" }
  s.fcolor = { r or 1, g or 1, b or 1, 1 }
  s.shadow = true
  return o
end
PV.FontObj = fontObj
function F:SetFont(path, size, flags) local s = S[self]; s.font = { path = path or s.font.path, size = size or s.font.size, flags = flags or "" }; dirty(); return true end
function F:GetFont() local f = S[self].font; return f.path, f.size, f.flags end
function F:SetTextColor(r, g, b, a) S[self].fcolor = { r or 1, g or 1, b or 1, a or 1 }; dirty() end
function F:GetTextColor() local c = S[self].fcolor; return c[1], c[2], c[3], c[4] end
function F:SetShadowColor() end
function F:SetShadowOffset(x, y) S[self].shadow = (x or 0) ~= 0 or (y or 0) ~= 0 end
function F:GetShadowOffset() return 1, -1 end
function F:SetJustifyH(j) S[self].justH = j; dirty() end
function F:SetJustifyV(j) S[self].justV = j; dirty() end
function F:GetJustifyH() return S[self].justH or "CENTER" end
function F:GetJustifyV() return S[self].justV or "MIDDLE" end
function F:SetSpacing(n) S[self].spacing = n; dirty() end
function F:GetSpacing() return S[self].spacing or 0 end
function F:SetFontObject(fo)
  if type(fo) == "string" then fo = _G[fo] end
  local fs = fo and S[fo]
  if fs and fs.font then
    local s = S[self]
    s.font = { path = fs.font.path, size = fs.font.size, flags = fs.font.flags }
    s.fcolor = { unpack(fs.fcolor or { 1, 1, 1, 1 }) }
    s.fontObj = fo
    if fs.justH and not s.justH then s.justH = fs.justH end
    dirty()
  end
end
function F:GetFontObject() return S[self].fontObj end
function F:CopyFontObject(fo) self:SetFontObject(fo) end
function F:GetName() return S[self].name end

local FS = {}
M.FontString = FS
chain("FontString", FS, F, R)
function FS:SetText(t)
  local s = S[self]
  if t ~= nil then t = tostring(t) end
  if s.text ~= t then s.text = t; dirty() end
end
function FS:SetFormattedText(fmt, ...) self:SetText(string.format(fmt, ...)) end
function FS:GetText() return S[self].text end
function FS:SetWordWrap(on) S[self].wrap = on and true or false; dirty() end
function FS:GetWordWrap() return S[self].wrap ~= false end
function FS:SetNonSpaceWrap() end
function FS:SetMaxLines(n) S[self].maxLines = n; dirty() end
function FS:GetMaxLines() return S[self].maxLines or 0 end
function FS:SetTextHeight(h) local s = S[self]; s.font.size = h; dirty() end
function FS:GetLineHeight() return S[self].font.size end
function FS:IsTruncated() return false end
function FS:GetNumLines() local L = PV.TextLayout(self); return L and #L.lines or 0 end
function FS:CanWordWrap() return true end
function FS:SetIndentedWordWrap() end
function FS:GetUnboundedStringWidth() return PV.TextWidth(self) end
function FS:GetStringWidth() local L = PV.TextLayout(self); if L and L.boxW then return L.width end; return PV.TextWidth(self) end
function FS:GetStringHeight() local L = PV.TextLayout(self); return L and L.height or 0 end
function FS:SetAlphaGradient() end

------------------------------------------------------------------------------------------------
-- frames
------------------------------------------------------------------------------------------------
local Fr = {}
M.Frame = Fr
chain("Frame", Fr, R)
local DEFAULT_MOUSE = { Button = true, CheckButton = true, EditBox = true, Slider = true }
local MOUSE_SCRIPTS = { OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true, OnClick = true, OnDragStart = true }
function Fr:SetScript(ev, fn)
  local s = S[self]
  s.scripts[ev] = fn
  if fn and MOUSE_SCRIPTS[ev] and s.mouse == nil then s.mouse = true end
  if fn and ev == "OnMouseWheel" and s.wheel == nil then s.wheel = true end
end
function Fr:GetScript(ev) return S[self].scripts[ev] end
function Fr:HookScript(ev, fn)
  local old = S[self].scripts[ev]
  if old then self:SetScript(ev, function(...) old(...); return fn(...) end) else self:SetScript(ev, fn) end
end
function Fr:HasScript() return true end
function Fr:RegisterEvent(ev) local s = S[self]; s.events = s.events or {}; s.events[ev] = true; return true end
function Fr:RegisterUnitEvent(ev) return Fr.RegisterEvent(self, ev) end
function Fr:UnregisterEvent(ev) local s = S[self]; if s.events then s.events[ev] = nil end end
function Fr:UnregisterAllEvents() S[self].events = nil end
function Fr:IsEventRegistered(ev) local e = S[self].events; return e and e[ev] or false end
function Fr:CreateTexture(name, layer, template, sub)
  local o, s = new("Texture", self, name, true)
  s.layer, s.sub = layer or "ARTWORK", sub or 0
  return o
end
function Fr:CreateMaskTexture(name, layer)
  local o, s = new("MaskTexture", self, name, true)
  s.layer, s.mask = layer or "ARTWORK", true
  s.shown = true
  s.isMask = true
  return o
end
function Fr:CreateLine(name, layer, template, sub)
  local o, s = new("Line", self, name, true)
  s.layer, s.sub, s.isLine = layer or "ARTWORK", sub or 0, true
  return o
end
function Fr:CreateFontString(name, layer, template)
  local o, s = new("FontString", self, name, true)
  s.layer, s.sub = layer or "ARTWORK", 0
  s.font = { path = FONT_SERIF, size = 12, flags = "" }
  s.fcolor = { 1, 1, 1, 1 }
  if template then F.SetFontObject(o, template) end
  return o
end
function Fr:SetFrameStrata(st) if STRATA[st] then S[self].strata = st; dirty() end end
function Fr:GetFrameStrata()
  local s = S[self]
  while s do if s.strata then return s.strata end; s = s.parent and S[s.parent] end
  return "MEDIUM"
end
function Fr:SetFrameLevel(n) local s = S[self]; s.level, s.levelSet = n, true; dirty() end
function Fr:GetFrameLevel()
  local s = S[self]
  if s.level then return s.level end
  local p = s.parent and S[s.parent]
  if not p then return 0 end
  return Fr.GetFrameLevel(s.parent) + 1
end
function Fr:SetToplevel() end
function Fr:Raise() local s = S[self]; s.level = Fr.GetFrameLevel(self) + 1; s.raised = PV.now + nextId; dirty() end
function Fr:Lower() end
function Fr:EnableMouse(on) S[self].mouse = on and true or false end
function Fr:IsMouseEnabled() return S[self].mouse == true or (S[self].mouse == nil and DEFAULT_MOUSE[S[self].kind]) end
function Fr:EnableMouseWheel(on) S[self].wheel = on and true or false end
function Fr:IsMouseWheelEnabled() return S[self].wheel == true end
function Fr:SetMouseClickEnabled(on) S[self].mouse = on and true or false end
function Fr:SetMouseMotionEnabled(on) if on then S[self].mouse = true end end
function Fr:SetPropagateMouseClicks() end
function Fr:SetPropagateMouseMotion() end
function Fr:SetClipsChildren(on) S[self].clip = on and true or nil; dirty() end
function Fr:DoesClipChildren() return S[self].clip == true end
function Fr:SetMovable(on) S[self].movable = on end
function Fr:IsMovable() return S[self].movable == true end
function Fr:SetResizable() end
function Fr:RegisterForDrag() end
function Fr:StartMoving() PV.moving = self end
function Fr:StopMovingOrSizing() PV.moving = nil end
function Fr:SetUserPlaced() end
function Fr:IsUserPlaced() return false end
function Fr:SetClampedToScreen() end
function Fr:SetID(n) S[self].fid = n end
function Fr:GetID() return S[self].fid or 0 end
function Fr:GetChildren() return unpack(S[self].children) end
function Fr:GetNumChildren() return #S[self].children end
function Fr:GetRegions() return unpack(S[self].regions) end
function Fr:GetNumRegions() return #S[self].regions end
function Fr:SetAttribute(k, v) local s = S[self]; s.attr = s.attr or {}; s.attr[k] = v end
function Fr:GetAttribute(k) local a = S[self].attr; return a and a[k] end
function Fr:SetHitRectInsets() end
function Fr:SetFixedFrameStrata() end
function Fr:SetFixedFrameLevel() end
function Fr:SetFlattensRenderLayers() end
function Fr:SetDontSavePosition() end
function Fr:SetBackdrop(b) S[self].backdrop = b and {} or nil; dirty() end
function Fr:SetBackdropColor(r, g, b, a) local s = S[self]; s.backdrop = s.backdrop or {}; s.backdrop.bg = { r, g, b, a or 1 }; dirty() end
function Fr:SetBackdropBorderColor(r, g, b, a) local s = S[self]; s.backdrop = s.backdrop or {}; s.backdrop.edge = { r, g, b, a or 1 }; dirty() end
function Fr:ApplyBackdrop() end

local function fire(o, ev, ...)
  local s = S[o]
  local fn = s and s.scripts[ev]
  if fn then return try(fn, o, ...) end
end
PV.Fire = fire

-- Show / Hide with OnShow / OnHide like the game: on the frame and its shown children when it becomes visible
local function walkShow(o, ev)
  local s = S[o]
  fire(o, ev)
  for _, c in ipairs(s.children) do if S[c].shown then walkShow(c, ev) end end
end
function R:SetShown(on)
  local s = S[self]
  on = on and true or false
  if s.shown == on then return end
  if s.region then s.shown = on; dirty(); return end
  local parentVis = not s.parent or visible(s.parent)
  s.shown = on
  dirty()
  if parentVis then walkShow(self, on and "OnShow" or "OnHide") end
  if not on and S[self].kind == "EditBox" and PV.focus == self then PV.focus = nil end
end

local Btn = {}
M.Button = Btn
chain("Button", Btn, Fr, R)
chain("CheckButton", M.Check or {}, Btn, Fr, R)
local function btnFS(self)
  local s = S[self]
  if not s.fs then
    s.fs = Fr.CreateFontString(self, nil, "OVERLAY", s.normalFont or "GameFontNormal")
    s.fs:SetPoint("CENTER", self, "CENTER", 0, 0)
  end
  return s.fs
end
function Btn:SetText(t) btnFS(self):SetText(t) end
function Btn:SetFormattedText(f, ...) btnFS(self):SetText(string.format(f, ...)) end
function Btn:GetText() return S[self].fs and S[self].fs:GetText() end
function Btn:GetFontString() return btnFS(self) end
function Btn:SetFontString(fs) S[self].fs = fs end
function Btn:SetNormalFontObject(fo) S[self].normalFont = fo; if S[self].fs then S[self].fs:SetFontObject(fo) end end
function Btn:SetHighlightFontObject() end
function Btn:SetDisabledFontObject() end
function Btn:GetTextWidth() return S[self].fs and S[self].fs:GetStringWidth() or 0 end
local function stateTex(key, layer)
  return function(self, tex, ...)
    local s = S[self]
    if type(tex) == "table" and S[tex] then s[key] = tex; S[tex].layer = layer; if not S[tex].points[1] then tex:SetAllPoints(self) end; return end
    local t = s[key]
    if not t then
      t = Fr.CreateTexture(self, nil, layer); t:SetAllPoints(self); s[key] = t
      if key == "pushedTex" or key == "disabledTex" or key == "checkedTex" or key == "dischkTex" then S[t].stateOnly = key end
    end
    if type(tex) == "string" or type(tex) == "number" then t:SetTexture(tex) elseif tex == nil then t:SetTexture(nil) end
    if key == "highlightTex" and select(1, ...) == "ADD" then S[t].blend = "ADD" end
  end
end
local function getTex(key, layer)
  return function(self)
    local s = S[self]
    if not s[key] then stateTex(key, layer)(self, false) end
    return s[key]
  end
end
Btn.SetNormalTexture, Btn.GetNormalTexture = stateTex("normalTex", "ARTWORK"), getTex("normalTex", "ARTWORK")
Btn.SetPushedTexture, Btn.GetPushedTexture = stateTex("pushedTex", "ARTWORK"), getTex("pushedTex", "ARTWORK")
Btn.SetHighlightTexture, Btn.GetHighlightTexture = stateTex("highlightTex", "HIGHLIGHT"), getTex("highlightTex", "HIGHLIGHT")
Btn.SetDisabledTexture, Btn.GetDisabledTexture = stateTex("disabledTex", "ARTWORK"), getTex("disabledTex", "ARTWORK")
Btn.SetCheckedTexture, Btn.GetCheckedTexture = stateTex("checkedTex", "OVERLAY"), getTex("checkedTex", "OVERLAY")
Btn.SetDisabledCheckedTexture, Btn.GetDisabledCheckedTexture = stateTex("dischkTex", "OVERLAY"), getTex("dischkTex", "OVERLAY")
function Btn:SetNormalAtlas(a) Btn.GetNormalTexture(self):SetAtlas(a) end
function Btn:SetPushedAtlas(a) Btn.GetPushedTexture(self):SetAtlas(a) end
function Btn:SetHighlightAtlas(a) Btn.GetHighlightTexture(self):SetAtlas(a) end
function Btn:SetDisabledAtlas(a) Btn.GetDisabledTexture(self):SetAtlas(a) end
function Btn:Enable() S[self].disabled = nil; dirty() end
function Btn:Disable() S[self].disabled = true; dirty() end
function Btn:SetEnabled(on) S[self].disabled = not on or nil; dirty() end
function Btn:IsEnabled() return not S[self].disabled end
function Btn:RegisterForClicks(...) S[self].clicks = { ... } end
function Btn:LockHighlight() S[self].lockHi = true; dirty() end
function Btn:UnlockHighlight() S[self].lockHi = nil; dirty() end
function Btn:SetButtonState(st) S[self].pushed = st == "PUSHED" or nil end
function Btn:GetButtonState() return S[self].pushed and "PUSHED" or "NORMAL" end
function Btn:Click(button)
  if S[self].disabled then return end
  if S[self].kind == "CheckButton" then S[self].checked = not S[self].checked; dirty() end
  fire(self, "PreClick", button or "LeftButton", false)
  fire(self, "OnClick", button or "LeftButton", false)
  fire(self, "PostClick", button or "LeftButton", false)
end
function Btn:SetChecked(on) S[self].checked = on and true or false; dirty() end
function Btn:GetChecked() return S[self].checked == true end
function Btn:SetMotionScriptsWhileDisabled() end

local Sf = {}
M.ScrollFrame = Sf
chain("ScrollFrame", Sf, Fr, R)
function Sf:SetScrollChild(c)
  local s = S[self]
  s.child = c
  if c and S[c] then S[c].scrollParent = self; if S[c].parent ~= self then R.SetParent(c, self) end end
  dirty()
end
function Sf:GetScrollChild() return S[self].child end
local function range(self)
  local s = S[self]
  local c = s.child
  if not c then return 0, 0 end
  local ch, cw = R.GetHeight(c), R.GetWidth(c)
  return math.max(0, ch - R.GetHeight(self)), math.max(0, cw - R.GetWidth(self))
end
function Sf:GetVerticalScrollRange() return (range(self)) end
function Sf:GetHorizontalScrollRange() local _, h = range(self); return h end
function Sf:SetVerticalScroll(v)
  local s = S[self]
  v = math.max(0, v or 0)
  if s.vs ~= v then s.vs = v; dirty(); fire(self, "OnVerticalScroll", v) end
end
function Sf:GetVerticalScroll() return S[self].vs or 0 end
function Sf:SetHorizontalScroll(v) S[self].hs = math.max(0, v or 0); dirty() end
function Sf:GetHorizontalScroll() return S[self].hs or 0 end
function Sf:UpdateScrollChildRect() end

local Sl = {}
M.Slider = Sl
chain("Slider", Sl, Fr, R)
chain("StatusBar", Sl, Fr, R)
function Sl:SetMinMaxValues(a, b) local s = S[self]; s.min, s.max = a or 0, b or 0; if (s.value or 0) > s.max then Sl.SetValue(self, s.max) end; dirty() end
function Sl:GetMinMaxValues() local s = S[self]; return s.min or 0, s.max or 0 end
function Sl:SetValue(v)
  local s = S[self]
  if s.min and v < s.min then v = s.min end
  if s.max and v > s.max then v = s.max end
  if s.value ~= v then s.value = v; dirty(); fire(self, "OnValueChanged", v, false) end
end
function Sl:GetValue() return S[self].value or 0 end
function Sl:SetValueStep(n) S[self].step = n end
function Sl:GetValueStep() return S[self].step or 1 end
function Sl:SetObeyStepOnDrag() end
function Sl:SetOrientation(o) S[self].orient = o end
function Sl:GetOrientation() return S[self].orient or "HORIZONTAL" end
function Sl:SetThumbTexture(t) if type(t) == "table" then S[self].thumb = t else local x = Fr.CreateTexture(self, nil, "OVERLAY"); x:SetTexture(t); x:SetSize(16, 16); S[self].thumb = x end end
function Sl:GetThumbTexture() local s = S[self]; if not s.thumb then local x = Fr.CreateTexture(self, nil, "OVERLAY"); x:SetSize(16, 16); s.thumb = x end; return s.thumb end
function Sl:SetStatusBarTexture(t)
  local s = S[self]
  if not s.bar then s.bar = Fr.CreateTexture(self, nil, "ARTWORK"); S[s.bar].isBar = self end
  if type(t) == "table" then s.bar = t; S[t].isBar = self else s.bar:SetTexture(t) end
end
function Sl:GetStatusBarTexture() if not S[self].bar then Sl.SetStatusBarTexture(self, "Interface\\Buttons\\WHITE8X8") end; return S[self].bar end
function Sl:SetStatusBarColor(r, g, b, a) Sl.GetStatusBarTexture(self):SetVertexColor(r, g, b, a) end
function Sl:SetFillStyle() end
function Sl:SetReverseFill() end
function Sl:Enable() end
function Sl:Disable() end
function Sl:SetEnabled() end

local Eb = {}
M.EditBox = Eb
chain("EditBox", Eb, F, Fr, R)
local function ebFS(self)
  local s = S[self]
  if not s.fs then
    s.fs = Fr.CreateFontString(self, nil, "OVERLAY", "ChatFontNormal")
    s.fs:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0); s.fs:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
    s.fs:SetJustifyH("LEFT")
    S[s.fs].ebText = self
  end
  return s.fs
end
function Eb:SetText(t)
  local s = S[self]
  t = tostring(t or "")
  if s.maxLetters and s.maxLetters > 0 and #t > s.maxLetters then t = t:sub(1, s.maxLetters) end
  s.etext = t
  local fs = ebFS(self)
  local sf = S[fs]
  sf.font, sf.fcolor = s.font or sf.font, s.fcolor or sf.fcolor
  dirty()
  fire(self, "OnTextChanged", PV.userInput == true)
end
function Eb:GetText() return S[self].etext or "" end
function Eb:Insert(t) Eb.SetText(self, Eb.GetText(self) .. (t or "")) end
function Eb:SetFocus() PV.focus = self; fire(self, "OnEditFocusGained") end
function Eb:ClearFocus() if PV.focus == self then PV.focus = nil; fire(self, "OnEditFocusLost") end end
function Eb:HasFocus() return PV.focus == self end
function Eb:SetAutoFocus(on) S[self].autoFocus = on end
function Eb:SetMultiLine(on) S[self].multi = on end
function Eb:IsMultiLine() return S[self].multi == true end
function Eb:SetNumeric(on) S[self].numeric = on end
function Eb:GetNumber() return tonumber(Eb.GetText(self)) or 0 end
function Eb:SetNumber(n) Eb.SetText(self, tostring(n)) end
function Eb:SetMaxLetters(n) S[self].maxLetters = n end
function Eb:GetMaxLetters() return S[self].maxLetters or 0 end
function Eb:HighlightText() end
function Eb:SetCursorPosition() end
function Eb:GetCursorPosition() return #(Eb.GetText(self)) end
function Eb:SetTextInsets(l, r, t, b) local fs = ebFS(self); fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", self, "TOPLEFT", l or 0, -(t or 0)); fs:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(r or 0), b or 0) end
function Eb:SetFont(path, size, flags) F.SetFont(self, path, size, flags); local fs = ebFS(self); fs:SetFont(path, size, flags) end
function Eb:SetFontObject(fo) ebFS(self):SetFontObject(fo); local fs = S[ebFS(self)]; S[self].font, S[self].fcolor = fs.font, fs.fcolor end
function Eb:SetTextColor(r, g, b, a) ebFS(self):SetTextColor(r, g, b, a) end
function Eb:SetJustifyH(j) ebFS(self):SetJustifyH(j) end
function Eb:Enable() S[self].disabled = nil end
function Eb:Disable() S[self].disabled = true end
function Eb:SetEnabled(on) S[self].disabled = not on or nil end
function Eb:IsEnabled() return not S[self].disabled end
function Eb:AddHistoryLine() end
function Eb:SetHistoryLines() end
PV.EditFS = ebFS

-- GameTooltip: lines kept and drawn by the page next to its owner
local Tt = {}
M.GameTooltip = Tt
chain("GameTooltip", Tt, Fr, R)
function Tt:SetOwner(owner, anchor, x, y) local s = S[self]; s.owner, s.anchor, s.lines = owner, anchor or "ANCHOR_RIGHT", {}; s.ax, s.ay = x or 0, y or 0 end
function Tt:GetOwner() return S[self].owner end
function Tt:IsOwned(o) return S[self].owner == o end
function Tt:ClearLines() S[self].lines = {} end
local function ttAdd(self, l) local s = S[self]; s.lines = s.lines or {}; s.lines[#s.lines + 1] = l; dirty() end
function Tt:AddLine(t, r, g, b, wrap) ttAdd(self, { t = tostring(t or ""), c = { r or 1, g or 0.82, b or 0 }, wrap = wrap }) end
function Tt:AddDoubleLine(a, b, r1, g1, b1, r2, g2, b2) ttAdd(self, { t = tostring(a or ""), t2 = tostring(b or ""), c = { r1 or 1, g1 or 0.82, b1 or 0 }, c2 = { r2 or 1, g2 or 1, b2 or 1 } }) end
function Tt:SetText(t, r, g, b) S[self].lines = {}; ttAdd(self, { t = tostring(t or ""), c = { r or 1, g or 1, b or 1 }, head = true }) end
function Tt:NumLines() return #(S[self].lines or {}) end
function Tt:SetItemByID(id) Tt.SetText(self, (GetItemInfo(id)) or ("Item " .. tostring(id))) end
function Tt:SetHyperlink(link)
  local id = tostring(link):match("item:(%d+)")
  if id then Tt.SetItemByID(self, tonumber(id)) else Tt.SetText(self, tostring(link)) end
end
function Tt:SetSpellByID(id) Tt.SetText(self, "Spell " .. tostring(id)) end
function Tt:SetUnit(u) Tt.SetText(self, UnitName(u) or u) end
function Tt:SetBagItem() Tt.SetText(self, "Item") end
function Tt:GetItem() return nil end
function Tt:GetUnit() return nil end
function Tt:GetSpell() return nil end
function Tt:SetMinimumWidth() end
function Tt:SetPadding() end
function Tt:FadeOut() self:Hide() end
function Tt:AddTexture() end
function Tt:SetQuestByID(id) Tt.SetText(self, "Quest " .. tostring(id)) end

local Md = {}
chain("PlayerModel", Md, Fr, R)
chain("DressUpModel", Md, Fr, R)
chain("Model", Md, Fr, R)
chain("ModelScene", Md, Fr, R)
chain("Cooldown", Fr, R)
chain("ColorSelect", Fr, R)
chain("SimpleHTML", Fr, R)
chain("MessageFrame", Fr, R)
chain("ScrollingMessageFrame", Fr, R)
chain("MovieFrame", Fr, R)

-- animation groups: kept, never run (the preview draws the end state)
function PV.Anim()
  local g = {}
  local function obj()
    local a = {}
    return setmetatable(a, { __index = function(_, k)
      if k == "IsPlaying" then return function() return false end end
      if k == "GetDuration" then return function() return 0 end end
      if k == "CreateAnimation" then return function() return obj() end end
      if k == "GetProgress" then return function() return 1 end end
      if type(k) == "string" and k:match("^%u") then return noop end
    end })
  end
  return obj()
end

------------------------------------------------------------------------------------------------
-- templates (the few the addon uses)
------------------------------------------------------------------------------------------------
local TEMPLATES = {}
TEMPLATES.UIPanelScrollFrameTemplate = function(f)
  local name = S[f].name
  local bar = CreateFrame("Slider", name and (name .. "ScrollBar") or nil, f)
  bar:SetWidth(16); bar:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, -16); bar:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 6, 16)
  bar:SetMinMaxValues(0, 0)
  local track = bar:CreateTexture(nil, "BACKGROUND"); track:SetAllPoints(); track:SetColorTexture(0, 0, 0, 0.35)
  local thumb = bar:CreateTexture(nil, "OVERLAY"); thumb:SetColorTexture(0.55, 0.45, 0.28, 0.9); thumb:SetSize(8, 24)
  S[bar].thumb = thumb; S[bar].isScrollBar = f
  bar.ScrollUpButton = CreateFrame("Button", nil, bar); bar.ScrollUpButton:SetSize(16, 16); bar.ScrollUpButton:SetPoint("BOTTOM", bar, "TOP")
  bar.ScrollDownButton = CreateFrame("Button", nil, bar); bar.ScrollDownButton:SetSize(16, 16); bar.ScrollDownButton:SetPoint("TOP", bar, "BOTTOM")
  bar.ScrollUpButton:SetScript("OnClick", function() f:SetVerticalScroll(f:GetVerticalScroll() - 20) end)
  bar.ScrollDownButton:SetScript("OnClick", function() f:SetVerticalScroll(f:GetVerticalScroll() + 20) end)
  bar:SetScript("OnValueChanged", function(_, v) f:SetVerticalScroll(v) end)
  f.ScrollBar = bar
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(self, d)
    local v = math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 40))
    self:SetVerticalScroll(v)
  end)
  f:SetScript("OnVerticalScroll", function(self, v) local s = S[bar]; s.value = v; dirty() end)
  f:SetScript("OnScrollRangeChanged", function() end)
end
TEMPLATES.InputBoxTemplate = function(f)
  local l = f:CreateTexture(nil, "BACKGROUND"); l:SetPoint("TOPLEFT", -5, 0); l:SetPoint("BOTTOMRIGHT", 0, 0); l:SetColorTexture(0, 0, 0, 0.55)
  local e = f:CreateTexture(nil, "BORDER"); e:SetPoint("TOPLEFT", -5, 0); e:SetPoint("BOTTOMRIGHT", 0, 0); S[e].outline = { 0.45, 0.42, 0.38, 0.9 }
  f.Left, f.Middle, f.Right = l, e, f:CreateTexture(nil, "BACKGROUND")
  f:SetFontObject("ChatFontNormal")
  f:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
end
TEMPLATES.UICheckButtonTemplate = function(f)
  f:SetSize(26, 26)
  f:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  f:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  local t = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall"); t:SetPoint("LEFT", f, "RIGHT", 0, 1)
  f.Text, f.text = t, t
end
TEMPLATES.UIPanelButtonTemplate = function(f)
  for _, k in ipairs({ "Left", "Middle", "Right" }) do
    local t = f:CreateTexture(nil, "BACKGROUND"); f[k] = t
  end
  f.Left:SetPoint("TOPLEFT"); f.Left:SetPoint("BOTTOMRIGHT"); f.Left:SetColorTexture(0.45, 0.08, 0.06, 1)
  S[f].normalFont = "GameFontNormal"
  f.Text = f:GetFontString()
end
TEMPLATES.UIPanelCloseButton = function(f)
  f:SetSize(24, 24)
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("CENTER"); t:SetText("x")
end
TEMPLATES.BasicFrameTemplateWithInset = function(f)
  local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.06, 0.06, 0.07, 0.95)
  f.TitleText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"); f.TitleText:SetPoint("TOP", 0, -5)
  f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton"); f.CloseButton:SetPoint("TOPRIGHT", 2, 1)
  f.CloseButton:SetScript("OnClick", function() f:Hide() end)
end
TEMPLATES.GameTooltipTemplate = function(f) S[f].kind = "GameTooltip" end
TEMPLATES.BackdropTemplate = function() end

function CreateFrame(kind, name, parent, template, id)
  kind = kind or "Frame"
  if type(parent) == "string" then parent = _G[parent] end
  if parent == nil and kind ~= "GameTooltip" and UIParent then parent = nil end
  local o, s = new(CHAIN[kind] and kind or "Frame", parent, name)
  s.ckind = kind
  if id then s.fid = id end
  if kind == "Frame" or not CHAIN[kind] then s.kind = "Frame" end
  if type(template) == "string" then
    for t in template:gmatch("[^,%s]+") do
      local fn = TEMPLATES[t]
      if fn then try(fn, o) end
    end
  end
  return o
end
function CreateFont(name) local o = fontObj(name); return o end

------------------------------------------------------------------------------------------------
-- text: colour codes, inline textures, wrapping (widths measured by Python with the same font the page draws)
------------------------------------------------------------------------------------------------
local wcache = {}
local function fontKey(path)
  path = tostring(path or ""):upper()
  if path:find("ARIALN") or path:find("NUMBER") then return "num" end
  if path:find("SKURRI") or path:find("MORPHEUS") then return "deco" end
  return "serif"
end
PV.FontKey = fontKey
local function measure(fk, size, text)
  local key = fk .. size .. "\1" .. text
  local w = wcache[key]
  if not w then w = MEASURE(fk, size, text); wcache[key] = w end
  return w
end
-- one string -> runs { {t=text, c={r,g,b}} | {icon=path, w=, h=} | {br=true} }
local function parse(text, base)
  local runs, col, stack = {}, base, {}
  local i, n, buf = 1, #text, {}
  local function flush() if #buf > 0 then runs[#runs + 1] = { t = table.concat(buf), c = col }; buf = {} end end
  while i <= n do
    local ch = text:sub(i, i)
    if ch == "|" and i < n then
      local nx = text:sub(i + 1, i + 1)
      if nx == "c" and text:sub(i + 2, i + 9):match("^%x%x%x%x%x%x%x%x$") then
        flush(); stack[#stack + 1] = col
        local h = text:sub(i + 4, i + 9)
        col = { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
        i = i + 10
      elseif nx == "r" then flush(); col = table.remove(stack) or base; i = i + 2
      elseif nx == "n" then flush(); runs[#runs + 1] = { br = true }; i = i + 2
      elseif nx == "|" then buf[#buf + 1] = "|"; i = i + 2
      elseif nx == "T" or nx == "A" then
        local close = nx == "T" and "|t" or "|a"
        local e = text:find(close, i + 2, true)
        if not e then i = i + 2 else
          local spec = text:sub(i + 2, e - 1)
          local parts = {}
          for p in (spec .. ":"):gmatch("([^:]*):") do parts[#parts + 1] = p end
          local h = tonumber(parts[2]) or 0
          local w = tonumber(parts[3]) or 0
          flush()
          runs[#runs + 1] = { icon = parts[1], atlas = nx == "A" or nil, h = h, w = w }
          i = e + 2
        end
      elseif nx == "H" then local e = text:find("|h", i + 2, true); i = e and e + 2 or i + 2
      elseif nx == "h" then i = i + 2
      elseif nx == "K" then local e = text:find("|k", i + 2, true); buf[#buf + 1] = "?"; i = e and e + 2 or i + 2
      else buf[#buf + 1] = "|"; i = i + 1 end
    elseif ch == "\n" then flush(); runs[#runs + 1] = { br = true }; i = i + 1
    else
      local j = text:find("[|\n]", i) or (n + 1)
      buf[#buf + 1] = text:sub(i, j - 1)
      i = j
    end
  end
  flush()
  return runs
end
-- lays the runs into lines no wider than maxW (nil = no wrapping)
local function wrapRuns(runs, fk, size, maxW, wrapOn)
  local lines, cur, curW = {}, {}, 0
  local function push() lines[#lines + 1] = { runs = cur, w = curW }; cur, curW = {}, 0 end
  local function iconW(r) local h = (r.h and r.h > 0) and r.h or size; return (r.w and r.w > 0) and r.w or h end
  for _, r in ipairs(runs) do
    if r.br then push()
    elseif r.icon then
      local w = iconW(r)
      if maxW and wrapOn and curW + w > maxW and #cur > 0 then push() end
      cur[#cur + 1] = { icon = r.icon, atlas = r.atlas, w = w, h = (r.h and r.h > 0) and r.h or size }; curW = curW + w
    else
      -- words (keep the spaces with the word before)
      local t = r.t
      local pos = 1
      while pos <= #t do
        local s, e = t:find("%S+%s*", pos)
        local word
        if not s then word = t:sub(pos); pos = #t + 1
        elseif s > pos then word = t:sub(pos, s - 1); pos = s
        else word = t:sub(s, e); pos = e + 1 end
        local w = measure(fk, size, word)
        if maxW and wrapOn and curW + measure(fk, size, (word:gsub("%s+$", ""))) > maxW + 0.5 and curW > 0 then push(); word = word:gsub("^%s+", "") ; w = measure(fk, size, word) end
        local last = cur[#cur]
        if last and last.t and last.c == r.c then last.t = last.t .. word else cur[#cur + 1] = { t = word, c = r.c } end
        curW = curW + w
      end
    end
  end
  push()
  -- trailing spaces do not count
  for _, L in ipairs(lines) do
    local last = L.runs[#L.runs]
    if last and last.t then
      local trimmed = last.t:gsub("%s+$", "")
      if trimmed ~= last.t then L.w = L.w - (measure(fk, size, last.t) - measure(fk, size, trimmed)); last.t = trimmed end
    end
  end
  return lines
end

local function textOf(o)
  local s = S[o]
  if s.ebText then return S[s.ebText].etext or "" end
  return s.text
end
function PV.TextWidth(o)
  local s = S[o]
  local t = textOf(o)
  if not t or t == "" then return 0 end
  local fk, size = fontKey(s.font.path), s.font.size
  local lines = wrapRuns(parse(t, s.fcolor), fk, size, nil, false)
  local w = 0
  for _, L in ipairs(lines) do if L.w > w then w = L.w end end
  return w
end
-- the text laid into its box (box width known when the string has two horizontal anchors or a width)
function PV.TextLayout(o, boxW)
  local s = S[o]
  local t = textOf(o)
  if not t or t == "" then return { lines = {}, width = 0, height = 0, boxW = boxW } end
  local fk, size = fontKey(s.font.path), s.font.size
  if boxW == nil then
    -- its width: the set one, else the one its anchors give (two horizontal anchors), else none (one line)
    if s.w and s.w > 0 then boxW = s.w
    else
      local r = PV.Rect(o)
      boxW = r and s.rectBoxW or nil
    end
  end
  local key = t .. "\1" .. fk .. size .. "\1" .. tostring(boxW) .. tostring(s.wrap) .. tostring(s.maxLines) .. tostring(s.fcolor[1]) .. tostring(s.fcolor[2]) .. tostring(s.fcolor[3]) .. tostring(s.fcolor[4])
  if s.tlKey == key then return s.tl end
  local lines = wrapRuns(parse(t, s.fcolor), fk, size, boxW, s.wrap ~= false)
  if s.maxLines and s.maxLines > 0 and #lines > s.maxLines then for i = #lines, s.maxLines + 1, -1 do lines[i] = nil end end
  local w = 0
  for _, L in ipairs(lines) do if L.w > w then w = L.w end end
  local lh = size + (s.spacing or 0) + math.floor(size * 0.15 + 0.5)
  local tl = { lines = lines, width = w, height = #lines * lh - (s.spacing or 0), lh = lh, size = size, fk = fk, boxW = boxW }
  s.tlKey, s.tl = key, tl
  return tl
end

------------------------------------------------------------------------------------------------
-- layout: every region's rect in screen pixels (y up, UIParent = 0..W x 0..H)
------------------------------------------------------------------------------------------------
local rectGen, rects, busy = -1, {}, {}
local function anchorXY(r, p)
  local x = (p:find("LEFT") and r.l) or (p:find("RIGHT") and r.r) or (r.l + r.r) / 2
  local y = (p:find("TOP") and r.t) or (p:find("BOTTOM") and r.b) or (r.t + r.b) / 2
  return x, y
end
local function rect(o)
  if PV.gen ~= rectGen then rects, rectGen = {}, PV.gen end
  local c = rects[o]
  if c ~= nil then return c or nil end
  local s = S[o]
  if not s then return nil end
  if o == UIParent or o == WorldFrame then
    c = { l = 0, b = 0, r = PV.W, t = PV.H }; rects[o] = c; return c
  end
  if busy[o] then return nil end
  busy[o] = true
  local k = R.GetEffectiveScale(o)
  local L, Rr, Tp, B, CX, CY
  local pts = s.points
  if #pts == 0 and s.scrollParent then
    local pr = rect(s.scrollParent)
    if pr then L = pr.l - (S[s.scrollParent].hs or 0) * k; Tp = pr.t + (S[s.scrollParent].vs or 0) * k end
  end
  for _, p in ipairs(pts) do
    local rel = p.rel or s.parent or UIParent
    local rr = rect(rel)
    if rr then
      local ax, ay = anchorXY(rr, p.rp)
      ax, ay = ax + p.x * k, ay + p.y * k
      local pp = p.p
      if pp:find("LEFT") then L = ax elseif pp:find("RIGHT") then Rr = ax else CX = ax end
      if pp:find("TOP") then Tp = ay elseif pp:find("BOTTOM") then B = ay else CY = ay end
    end
  end
  busy[o] = nil
  if not (L or Rr or CX) or not (Tp or B or CY) then
    if #pts == 0 and not s.scrollParent then rects[o] = false; return nil end
    if not (L or Rr or CX) then L = 0 end
    if not (Tp or B or CY) then Tp = 0 end
  end
  local w = s.w and s.w * k
  local isFS = s.kind == "FontString"
  if not (L and Rr) then
    if not w or (isFS and (s.w or 0) == 0) then
      if isFS then w = PV.TextWidth(o) * k else w = (s.w or 0) * k end
    end
    if L then Rr = L + w elseif Rr then L = Rr - w else L = CX - w / 2; Rr = CX + w / 2 end
  end
  local h = s.h and s.h * k
  if not (Tp and B) then
    if not h or (isFS and (s.h or 0) == 0) then
      if isFS then
        s.rectBoxW = (Rr - L) / k
        local tl = PV.TextLayout(o, (Rr - L) / k)
        h = (tl.height > 0 and tl.height or s.font.size) * k
      else h = (s.h or 0) * k end
    end
    if Tp then B = Tp - h elseif B then Tp = B + h else B = CY - h / 2; Tp = CY + h / 2 end
  end
  if isFS then s.rectBoxW = (Rr - L) / k end
  c = { l = L, r = Rr, t = Tp, b = B }
  rects[o] = c
  return c
end
PV.Rect = rect

------------------------------------------------------------------------------------------------
-- drawing: the visible things in paint order (strata, frame level, layer), each with its clip rect
------------------------------------------------------------------------------------------------
local function strataOf(o) return STRATA[Fr.GetFrameStrata(o)] or 3 end
local function clipOf(o)
  -- the frame's clip: scroll frames and clipping frames above it
  local s, box = S[o], nil
  local p = s.parent
  local cur = o
  while cur do
    local cs = S[cur]
    if cur ~= o and (cs.kind == "ScrollFrame" or cs.clip) then
      local r = rect(cur)
      if r then
        if not box then box = { l = r.l, r = r.r, t = r.t, b = r.b }
        else box = { l = math.max(box.l, r.l), r = math.min(box.r, r.r), t = math.min(box.t, r.t), b = math.max(box.b, r.b) } end
      end
    end
    cur = cs.parent
  end
  return box
end
local function screen(r)
  return { x = r.l, y = PV.H - r.t, w = r.r - r.l, h = r.t - r.b }
end
local function frameAlpha(o)
  local s, a = S[o], 1
  while s do a = a * (s.alpha or 1); s = s.parent and S[s.parent] end
  return a
end

-- the frames that can be seen, sorted the way the game paints them
local function paintOrder()
  local list = {}
  local function walk(o)
    local s = S[o]
    if not s.shown then return end
    list[#list + 1] = o
    for _, c in ipairs(s.children) do if not S[c].region then walk(c) end end
  end
  walk(UIParent)
  for _, o in ipairs(all) do
    local s = S[o]
    if s.parent == nil and o ~= UIParent and not s.region and s.kind ~= "Font" and s.shown and s.kind ~= "GameTooltip" then walk(o) end
  end
  local key = {}
  for i, o in ipairs(list) do key[o] = { strataOf(o), Fr.GetFrameLevel(o), i } end
  table.sort(list, function(a, b)
    local ka, kb = key[a], key[b]
    if ka[1] ~= kb[1] then return ka[1] < kb[1] end
    if ka[2] ~= kb[2] then return ka[2] < kb[2] end
    return ka[3] < kb[3]
  end)
  return list
end
PV.PaintOrder = paintOrder

local function hoverOn(o)
  local h = PV.hover
  return h ~= nil and (h == o or PV.IsAncestor(o, h))
end

function PV.Draw()
  local out = {}
  local order = paintOrder()
  -- the game sorts what it paints by strata, frame level, then layer: frames on the same level mix their layers
  local entries = {}
  local fdata = {}
  for fi, f in ipairs(order) do
    local fs = S[f]
    local fr = rect(f)
    if fr then
      local clip = clipOf(f)
      fdata[f] = { fr = fr, clip = clip, fa = frameAlpha(f) }
      local st, lv = strataOf(f), Fr.GetFrameLevel(f)
      entries[#entries + 1] = { f = f, st = st, lv = lv, ly = 0, sub = 0, fi = fi, ri = 0, extra = "back" }
      for ri, r in ipairs(fs.regions) do
        local rs = S[r]
        if rs.shown and not rs.isMask then
          entries[#entries + 1] = { f = f, r = r, st = st, lv = lv, ly = LAYER[rs.layer or "ARTWORK"] or 3, sub = rs.sub or 0, fi = fi, ri = ri }
        end
      end
      entries[#entries + 1] = { f = f, st = st, lv = lv, ly = 9, sub = 0, fi = fi, ri = 0, extra = "top" }
    end
  end
  table.sort(entries, function(x, y)
    if x.st ~= y.st then return x.st < y.st end
    if x.lv ~= y.lv then return x.lv < y.lv end
    if x.ly ~= y.ly then return x.ly < y.ly end
    if x.sub ~= y.sub then return x.sub < y.sub end
    if x.fi ~= y.fi then return x.fi < y.fi end
    return x.ri < y.ri
  end)
  for _, e in ipairs(entries) do
    local f = e.f
    local fs = S[f]
    local d = fdata[f]
    local fr, clip, fa = d.fr, d.clip, d.fa
    if e.extra == "back" then
      if fs.backdrop and fs.backdrop.bg then
        local sc = screen(fr)
        out[#out + 1] = { k = "rect", x = sc.x, y = sc.y, w = sc.w, h = sc.h, c = fs.backdrop.bg, e = fs.backdrop.edge, a = fa, clip = clip and screen(clip) }
      end
    elseif e.extra == "top" then
        if fs.kind == "Slider" and fs.isScrollBar then
          local sf = fs.isScrollBar
          local rng = Sf.GetVerticalScrollRange(sf)
          local th = fs.thumb and S[fs.thumb]
          if th then th.shown = false end
          if rng > 0.5 then
            local sc = screen(fr)
            local frac = (Sf.GetVerticalScroll(sf) or 0) / rng
            local hh = math.max(20, sc.h * (R.GetHeight(sf) / (R.GetHeight(sf) + rng)))
            out[#out + 1] = { k = "tex", x = sc.x + sc.w / 2 - 3, y = sc.y + (sc.h - hh) * frac, w = 4, h = hh, c = th and th.color or { 0.62, 0.50, 0.30, 0.85 }, a = fa, clip = clip and screen(clip), round = 3 }
          end
        end
        if PV.focus == f then
          local sc = screen(fr)
          local tl = S[ebFS(f)]
          local w = PV.TextWidth(ebFS(f))
          local ins = rect(ebFS(f))
          if ins then
            local x = ins.l + math.min(w, ins.r - ins.l)
            if (tl.justH or "LEFT") == "CENTER" then x = (ins.l + ins.r) / 2 + w / 2 end
            out[#out + 1] = { k = "caret", x = x + 1, y = PV.H - (ins.t + ins.b) / 2 - 7, h = 14, clip = clip and screen(clip) }
          end
        end
    
    else
      repeat
      local r = e.r
      local rs = S[r]
      local skip = false
      if rs.layer == "HIGHLIGHT" and not ((hoverOn(f) and not fs.disabled) or fs.lockHi) then skip = true end
      if rs.stateOnly == "pushedTex" then skip = not fs.pushed end
      if rs.stateOnly == "disabledTex" then skip = not fs.disabled end
      if rs.stateOnly == "checkedTex" then skip = not fs.checked or fs.disabled end
      if rs.stateOnly == "dischkTex" then skip = not (fs.checked and fs.disabled) end
      if r == fs.normalTex and fs.disabled and fs.disabledTex and S[fs.disabledTex].tex then skip = true end
      if not skip then
        local rr = rect(r)
        if rs.isBar and rr then
          local min, max = Sl.GetMinMaxValues(rs.isBar)
          local v = Sl.GetValue(rs.isBar)
          local frac = max > min and (v - min) / (max - min) or 0
          rr = { l = rr.l, r = rr.l + (rr.r - rr.l) * frac, t = rr.t, b = rr.b }
        end
        if rs.isLine or (rr and (rr.r - rr.l) > 0.01 and (rr.t - rr.b) > 0.01) then
          local sc = rr and screen(rr) or { x = 0, y = 0, w = 0, h = 0 }
          local a = fa * (rs.alpha or 1)
          if a > 0.003 then
            if rs.kind == "FontString" then
              local tl = PV.TextLayout(r, (rr.r - rr.l) / R.GetEffectiveScale(r))
              if #tl.lines > 0 then
                out[#out + 1] = { k = "text", x = sc.x, y = sc.y, w = sc.w, h = sc.h, a = a, clip = clip and screen(clip),
                  lines = tl.lines, lh = tl.lh * R.GetEffectiveScale(r), size = tl.size * R.GetEffectiveScale(r), fk = tl.fk,
                  jh = rs.justH or "CENTER", jv = rs.justV or "MIDDLE", th = tl.height * R.GetEffectiveScale(r),
                  outline = rs.font.flags and rs.font.flags ~= "" or nil, shadow = rs.shadow, sk = R.GetEffectiveScale(r) }
              end
            elseif rs.isLine then
              local A, B = rs.lineA, rs.lineB
              if A and B then
                local ra, rb = rect(A[2] or f), rect(B[2] or f)
                if ra and rb then
                  local ax, ay = anchorXY(ra, A[1]); local bx, by = anchorXY(rb, B[1])
                  out[#out + 1] = { k = "line", x1 = ax + A[3], y1 = PV.H - (ay + A[4]), x2 = bx + B[3], y2 = PV.H - (by + B[4]),
                    th = rs.thick or 1, c = rs.color or rs.vc or { 1, 1, 1, 1 }, a = a, clip = clip and screen(clip) }
                end
              end
            else
              local item = { k = "tex", x = sc.x, y = sc.y, w = sc.w, h = sc.h, a = a, clip = clip and screen(clip) }
              if rs.color then item.c = rs.color
              elseif rs.outline then item.k = "rect"; item.e = rs.outline
              elseif rs.atlas then item.atlas = rs.atlas
              elseif rs.tex ~= nil then item.src = tostring(rs.tex) else item = nil end
              if item then
                item.vc, item.tc, item.desat, item.blend, item.rot, item.lying = rs.vc, rs.tc, rs.desat, rs.blend, rs.rot, rs.lying
                if rs.grad then item.grad = rs.grad end
                local m = rs.mask and S[rs.mask]
                if m and m.tex then item.mask = tostring(m.tex) end
                if rs.maskPath then item.mask = tostring(rs.maskPath) end
                out[#out + 1] = item
              end
            end
          end
        end
      end
    
      until true
    end
  end
  -- what lies outside its clip or the screen is left out (long lists draw only what shows)
  local kept = {}
  for _, d in ipairs(out) do
    local x, y, w, h = d.x, d.y, d.w, d.h
    local keep = true
    if x and w then
      local c = d.clip
      if c and (x > c.x + c.w or x + w < c.x or y > c.y + c.h or y + h < c.y) then keep = false end
      if x > PV.W or x + w < 0 or y > PV.H or y + h < 0 then keep = false end
    end
    if keep then kept[#kept + 1] = d end
  end
  out = kept
  -- the tooltip
  local tip = GameTooltip and S[GameTooltip]
  if tip and tip.shown and tip.lines and #tip.lines > 0 and tip.owner and visible(tip.owner) then
    local r = rect(tip.owner)
    if r then
      out[#out + 1] = { k = "tip", lines = tip.lines, anchor = tip.anchor, ox = r.l, oy = PV.H - r.t, ow = r.r - r.l, oh = r.t - r.b, ax = tip.ax or 0, ay = tip.ay or 0 }
    end
  end
  return out
end

------------------------------------------------------------------------------------------------
-- input
------------------------------------------------------------------------------------------------
local function inRect(r, x, y) return r and x >= r.l and x <= r.r and y >= r.b and y <= r.t end
-- the top frame under the point that takes the mouse (want = "mouse" or "wheel")
function PV.FrameAt(x, y, want)
  local order = paintOrder()
  for i = #order, 1, -1 do
    local f = order[i]
    local s = S[f]
    local ok
    if want == "wheel" then ok = s.wheel == true or (s.scripts.OnMouseWheel ~= nil and s.wheel ~= false)
    else ok = s.mouse == true or (s.mouse == nil and DEFAULT_MOUSE[s.kind]) end
    if ok and f ~= UIParent and s.kind ~= "GameTooltip" then
      local r = rect(f)
      if inRect(r, x, y) then
        local c = clipOf(f)
        if not c or inRect(c, x, y) then return f end
      end
    end
  end
end
local function toWow(x, y) return x, PV.H - y end
function PV.MouseMove(x, y)
  x, y = toWow(x, y)
  if PV.moving and PV.drag then
    local f, d = PV.moving, PV.drag
    local k = R.GetEffectiveScale(f)
    local s = S[f]
    s.points = { { p = "TOPLEFT", rel = UIParent, rp = "BOTTOMLEFT", x = (d.l + x - d.x) / k, y = (d.t + y - d.y) / k } }
    dirty()
    return
  end
  local f = PV.FrameAt(x, y, "mouse")
  if f ~= PV.hover then
    local old = PV.hover
    PV.hover = f
    dirty()
    if old then fire(old, "OnLeave") end
    if f then fire(f, "OnEnter", true) end
  end
end
function PV.MouseDown(x, y, button)
  x, y = toWow(x, y)
  local f = PV.FrameAt(x, y, "mouse")
  PV.down = f
  if PV.focus and PV.focus ~= f then local e = PV.focus; e:ClearFocus() end
  if not f then return end
  local s = S[f]
  if (s.kind == "Button" or s.kind == "CheckButton") and not s.disabled then s.pushed = true; dirty() end
  fire(f, "OnMouseDown", button)
  -- dragging a movable window by a frame that starts it
  if s.scripts.OnDragStart then
    fire(f, "OnDragStart", button)
    if PV.moving then local r = rect(PV.moving); PV.drag = { x = x, y = y, l = r.l, t = r.t } end
  end
end
function PV.MouseUp(x, y, button)
  x, y = toWow(x, y)
  local f = PV.down
  PV.down = nil
  if PV.moving then
    local m = PV.moving
    local ms = S[m]
    if ms.scripts.OnDragStop then fire(m, "OnDragStop") end
    for _, o in ipairs(all) do if S[o].scripts and S[o].scripts.OnDragStop and o ~= m and PV.moving then fire(o, "OnDragStop") end end
    PV.moving, PV.drag = nil, nil
  end
  if not f then return end
  local s = S[f]
  s.pushed = nil
  dirty()
  fire(f, "OnMouseUp", button)
  local r = rect(f)
  if not inRect(r, x, y) then return end
  if s.kind == "EditBox" then
    if not s.disabled then PV.focus = f; fire(f, "OnEditFocusGained") end
  elseif s.kind == "Button" or s.kind == "CheckButton" then
    Btn.Click(f, button)
  elseif s.kind == "Slider" and not s.isScrollBar then
    local min, max = Sl.GetMinMaxValues(f)
    local frac = (r.r - r.l) > 0 and (x - r.l) / (r.r - r.l) or 0
    local step = s.step or 1
    local v = min + (max - min) * frac
    v = math.floor(v / step + 0.5) * step
    PV.userInput = true; Sl.SetValue(f, v); PV.userInput = nil
  elseif s.isScrollBar then
    local sf = s.isScrollBar
    local frac = (r.t - y) / math.max(1, r.t - r.b)
    Sf.SetVerticalScroll(sf, Sf.GetVerticalScrollRange(sf) * math.max(0, math.min(1, frac)))
  end
end
function PV.Wheel(x, y, delta)
  x, y = toWow(x, y)
  local f = PV.FrameAt(x, y, "wheel")
  while f do
    local s = S[f]
    if s.scripts.OnMouseWheel and s.wheel ~= false then fire(f, "OnMouseWheel", delta); return end
    f = s.parent
  end
end
function PV.Key(key, text)
  local e = PV.focus
  if not e then
    if key == "Escape" then
      -- close the top window, like the game's Escape (UISpecialFrames)
      for i = #(UISpecialFrames or {}), 1, -1 do
        local f = _G[UISpecialFrames[i]]
        if f and S[f] and visible(f) then f:Hide(); return end
      end
    end
    return
  end
  local s = S[e]
  PV.userInput = true
  if key == "Enter" then fire(e, "OnEnterPressed")
  elseif key == "Escape" then if s.scripts.OnEscapePressed then fire(e, "OnEscapePressed") else e:ClearFocus() end
  elseif key == "Tab" then fire(e, "OnTabPressed")
  elseif key == "Backspace" then local t = Eb.GetText(e); if #t > 0 then Eb.SetText(e, t:sub(1, -2)) end
  elseif text and text ~= "" then
    if s.numeric and not text:match("^%d+$") then PV.userInput = nil; return end
    Eb.SetText(e, Eb.GetText(e) .. text)
    fire(e, "OnChar", text)
  end
  PV.userInput = nil
end

------------------------------------------------------------------------------------------------
-- time: timers and OnUpdate
------------------------------------------------------------------------------------------------
PV.timers = {}
function PV.After(d, fn, ticker)
  local t = { due = PV.now + math.max(0, d or 0), fn = fn, every = ticker and math.max(0.05, d or 0) or nil, left = ticker }
  PV.timers[#PV.timers + 1] = t
  return t
end
function PV.Tick(dt)
  PV.now = PV.now + dt
  -- timers (a timer made while running waits for the next tick)
  local list = PV.timers
  PV.timers = {}
  local keep = {}
  for _, t in ipairs(list) do
    if t.cancelled then
    elseif t.due <= PV.now then
      local ok = try(t.fn, t.handle)
      if t.every and not t.cancelled then
        if type(t.left) == "number" then t.left = t.left - 1 end
        if t.left == true or (type(t.left) == "number" and t.left > 0) then t.due = PV.now + t.every; keep[#keep + 1] = t end
      end
    else keep[#keep + 1] = t end
  end
  for _, t in ipairs(PV.timers) do keep[#keep + 1] = t end
  PV.timers = keep
  -- OnUpdate of visible frames
  for _, o in ipairs(all) do
    local s = S[o]
    if s.scripts and s.scripts.OnUpdate and not s.region and visible(o) then fire(o, "OnUpdate", dt) end
  end
end
function PV.FireEvent(ev, ...)
  local list = {}
  for _, o in ipairs(all) do local s = S[o]; if s.events and s.events[ev] and s.scripts.OnEvent then list[#list + 1] = o end end
  for _, o in ipairs(list) do fire(o, "OnEvent", ev, ...) end
  return #list
end

-- check for size changes (OnSizeChanged) after a layout
function PV.SizeEvents()
  for _ = 1, 3 do
    local any = false
    for _, o in ipairs(all) do
      local s = S[o]
      if s.scripts and s.scripts.OnSizeChanged and visible(o) then
        local r = rect(o)
        if r then
          local k = R.GetEffectiveScale(o)
          local w, h = (r.r - r.l) / k, (r.t - r.b) / k
          if not s.lastW or math.abs(s.lastW - w) > 0.5 or math.abs(s.lastH - h) > 0.5 then
            s.lastW, s.lastH = w, h
            fire(o, "OnSizeChanged", w, h)
            any = true
          end
        end
      end
    end
    if not any then return end
  end
end

UIParent = CreateFrame("Frame", "UIParent")
WorldFrame = CreateFrame("Frame", "WorldFrame")
S[UIParent].parent, S[WorldFrame].parent = nil, nil
