local ADDON, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Shared UI building blocks and the panel registry used by every tab.
-- Each tab lives in its own file under UI/ and registers itself with
-- UI.RegisterPanel(); MainFrame.lua builds the window and tab bar from that.
local UI = {}
FLT.UI = UI

UI.DISPLAY_NAME = FLT.DISPLAY_NAME or "Essential"
UI.ASSET_ROOT = FLT.ASSET_ROOT or ("Interface\\AddOns\\" .. ADDON .. "\\Assets\\")
local ASSET_ROOT = UI.ASSET_ROOT

-- Colours are written in golds and warm greys everywhere; the helpers below turn them into those of the chosen look (UI/Looks.lua).
local Looks = FLT.Looks
function FLT.SkinC(...)
  local r, g, b = FLT.Look.Fill(...)
  return r, g, b, select(4, ...) -- (the alpha, and the dungeon rows' "chosen" after it)
end
-- modern style: these textures are drawn in place of the ornate ones
local MODERN_SWAP = { divider_ornate = "divider_plain" }
-- Small yellow "!" for features that are new since the last live release, with a
-- "New" tooltip. Returns the frame (anchor it yourself).
function UI.NewMark(parent, tip)
  local f = CreateFrame("Frame", nil, parent); f:SetSize(12, 16); f:EnableMouse(true)
  local t = f:CreateTexture(nil, "OVERLAY"); t:SetAllPoints(); t:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["New"], 1, 0.82, 0)
    GameTooltip:AddLine(tip or L["New in this version."], 1, 1, 1, true); GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end
function FLT.SetTex(tex, path, ...)
  if type(path) == "string" then
    local swap = MODERN_SWAP[path:match("[Aa]ssets\\(.+)$") or ""]
    if swap then path = ASSET_ROOT .. swap end
  end
  tex:SetTexture(path, ...)
  Looks.Art(tex, type(path) == "string" and path:match("[Aa]ssets\\(.+)$") or "")
end
-- header test (user 30.10.): Blizzard checkboxes (UICheckButtonTemplate) become the switches of the Classic Refined
-- test; the API stays (Click / GetChecked / SetChecked / SetEnabled), the button is as wide as the switch + 8
local SW_W, SW_H = 34, 18
-- ht4 (user 30.10.: "gold/gelb, aber nicht so kraeftig"): a muted gold track when on, a slightly softer knob
local SW_TRACK_OFF, SW_TRACK_ON = { 0.23, 0.23, 0.25 }, { 0.62, 0.49, 0.27 }
local SW_KNOB_OFF, SW_KNOB_ON = { 0.55, 0.56, 0.58 }, { 0.90, 0.87, 0.80 }
local function toggleSkin(cb)
  if cb._ofaToggle then return cb end
  cb._ofaToggle = true
  for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture", "GetDisabledCheckedTexture", "GetDisabledTexture" }) do
    local t = cb[get] and cb[get](cb)
    if t then t:SetTexture(nil); t:SetAlpha(0) end
  end
  local setSize = cb.SetSize
  function cb:SetSize(_, h) setSize(self, SW_W + 8, math.max(h or SW_H, SW_H)) end
  cb:SetSize(SW_W, cb:GetHeight() or SW_H)
  local pill = CreateFrame("Frame", nil, cb); pill:SetSize(SW_W, SW_H); pill:SetPoint("CENTER", 0, 0)
  local track = UI.RoundRect(cb, pill, "ARTWORK", 0, SW_H / 2, 0, 1, 1, 1, 1, ASSET_ROOT .. "pill_fill")
  local hov = UI.RoundRect(cb, pill, "HIGHLIGHT", 0, SW_H / 2, 0, 0.07, 0.07, 0.07, 1, ASSET_ROOT .. "pill_fill")
  for _, t in ipairs(hov.pieces) do if t.SetBlendMode then t:SetBlendMode("ADD") end end
  local knob = cb:CreateTexture(nil, "OVERLAY"); knob:SetSize(14, 14); FLT.SetTex(knob, ASSET_ROOT .. "knob")
  local function paint()
    local on, en = cb:GetChecked() and true or false, cb:IsEnabled() and true or false
    local own = on and FLT.Look.toggle
    if own then track:SetPlain(own[1], own[2], own[3], 1) else track:SetColor(unpack(on and SW_TRACK_ON or SW_TRACK_OFF)) end
    knob:SetVertexColor(unpack(on and SW_KNOB_ON or SW_KNOB_OFF))
    knob:ClearAllPoints(); knob:SetPoint(on and "RIGHT" or "LEFT", pill, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    cb:SetAlpha(en and 1 or 0.4); hov:SetShown(en)
  end
  local setChecked, setEnabled = cb.SetChecked, cb.SetEnabled
  function cb:SetChecked(v) setChecked(self, v); paint() end
  function cb:SetEnabled(v) setEnabled(self, v); paint() end
  if cb.Enable then function cb:Enable() setEnabled(self, true); paint() end end
  if cb.Disable then function cb:Disable() setEnabled(self, false); paint() end end
  cb.Paint = paint
  cb:SetScript("PostClick", paint) -- callers set OnClick themselves (that drops hooks)
  cb:HookScript("OnShow", paint)
  local fs = cb.Text or cb.text
  if type(fs) == "table" and fs.ClearAllPoints then fs:ClearAllPoints(); fs:SetPoint("LEFT", cb, "RIGHT", 4, 0) end
  paint()
  return cb
end
-- ht12 (user 30.10.): the scroll bars of UIPanelScrollFrameTemplate thin and plain - no arrows, a 4 px grey track,
-- a grey thumb (still dragged and scrolled as before)
local function slimBar(bar)
  if type(bar) ~= "table" or bar._ofaSlim or not bar.GetRegions then return end
  bar._ofaSlim = true
  local thumb = bar.GetThumbTexture and bar:GetThumbTexture()
  for _, r in ipairs({ bar:GetRegions() }) do
    if r ~= thumb and r.GetObjectType and r:GetObjectType() == "Texture" then r:SetAlpha(0) end
  end
  for _, k in ipairs({ "ScrollUpButton", "ScrollDownButton", "Back", "Forward" }) do
    local btn = bar[k]
    if type(btn) == "table" and btn.SetAlpha then btn:SetAlpha(0); if btn.EnableMouse then btn:EnableMouse(false) end end
  end
  local track = bar:CreateTexture(nil, "BACKGROUND"); track:SetColorTexture(FLT.SkinC(0.071, 0.082, 0.098, 1)) -- ht13: Classic Refined colours
  track:SetPoint("TOP", 0, 0); track:SetPoint("BOTTOM", 0, 0); track:SetWidth(4)
  if thumb and FLT.Look.art then
    thumb:SetTexture(UI.ART.knob); thumb:SetTexCoord(0.20, 0.80, 0.125, 0.875); thumb:SetSize(16, 22)
  elseif thumb and thumb.SetColorTexture then thumb:SetColorTexture(FLT.SkinC(0.431, 0.329, 0.204, 1)); thumb:SetWidth(4) end
end
UI.SlimScrollBar = slimBar
function FLT.SkinBlizz(f)
  if f and f.GetObjectType and f:GetObjectType() == "CheckButton" and f.GetCheckedTexture and f:GetCheckedTexture() then
    if not FLT.Look.art then toggleSkin(f) end -- (Classic keeps the game's tick box)
  elseif f and f.GetObjectType and f:GetObjectType() == "EditBox" then
    -- the game's input box: a plain field in the look's colours
    for _, k in ipairs({ "Left", "Middle", "Right" }) do if type(f[k]) == "table" and f[k].SetAlpha then f[k]:SetAlpha(0) end end
    local back = CreateFrame("Frame", nil, f); back:SetPoint("TOPLEFT", -6, 1); back:SetPoint("BOTTOMRIGHT", 2, -1)
    back:SetFrameLevel(math.max(0, (f:GetFrameLevel() or 1) - 1))
    UI.Card(back, back, 4, { 0.28, 0.25, 0.20, 0.90 }, { 0.040, 0.040, 0.044, 0.95 }, "BACKGROUND", 0)
  elseif f and f.GetObjectType and f:GetObjectType() == "ScrollFrame" and type(f.ScrollBar) == "table" then
    slimBar(f.ScrollBar)
  end
  return f
end
function FLT.SkinArtTex(tex)
  local look = FLT.Look
  if not tex then return end
  if tex.SetDesaturated then tex:SetDesaturated(true) end
  if tex.SetVertexColor then tex:SetVertexColor(look.icon[1], look.icon[2], look.icon[3]) end
end
-- inline colour code ("|cffRRGGBB")
function FLT.SkinHex(hex) return "|cff" .. hex end
-- grey look for disabled icons
function FLT.Desat(tex, on)
  if tex and tex.SetDesaturated then tex:SetDesaturated((on or tex._lookArt) and true or false) end
end
-- the look's copies of the game's fonts ("OneForAll_<name>"); Blizzard's own stay untouched
local ownFonts = {}
local function ownFont(name)
  local f = ownFonts[name]
  if f ~= nil then return f end
  local src = _G[name]
  f = false
  if src and CreateFont then
    f = CreateFont("OneForAll_" .. name)
    if f and f.CopyFontObject then f:CopyFontObject(src) else f = false end
    if f then Looks.Font(f, name) end
  end
  ownFonts[name] = f
  return f
end
-- the look's copy of a game font, for SetFontObject (edit boxes; FLT.NewFS's texts do it themselves)
function UI.OwnFont(name) local f = ownFont(name); return f and f:GetName() or name end
function FLT.NewFS(owner, name, layer, template, ...)
  local f = template and ownFont(template)
  return Looks.Text(owner:CreateFontString(name, layer, f and f:GetName() or template, ...), template)
end
function FLT.TextC(r, g, b, a)
  r, g, b = FLT.Look.Ink(r, g, b)
  return r, g, b, a
end
-- the copies of the game's fonts as the look wants them now
local function freshFonts()
  for name, f in pairs(ownFonts) do
    local src = _G[name]
    if f and src then f:CopyFontObject(src); Looks.Font(f, name) end
  end
end
-- Blizzard's colour picker: old = { r, g, b }, onPick(r, g, b) on every change and on cancel (with the old colour and true)
function UI.PickColor(old, onPick)
  local CPF = ColorPickerFrame
  if type(CPF) ~= "table" or type(old) ~= "table" then return end
  local o = { old[1], old[2], old[3] }
  local function picked() local cr, cg, cb = CPF:GetColorRGB(); onPick(cr, cg, cb) end
  local function cancel() onPick(o[1], o[2], o[3], true) end
  if CPF.SetupColorPickerAndShow then
    CPF:SetupColorPickerAndShow({ r = o[1], g = o[2], b = o[3], hasOpacity = false, swatchFunc = picked, cancelFunc = cancel })
  else -- older clients
    CPF.hasOpacity = false; CPF.func = picked; CPF.cancelFunc = cancel; CPF.previousValues = o
    CPF:SetColorRGB(o[1], o[2], o[3]); CPF:Hide(); CPF:Show()
  end
end

local LAYOUT = {
  QUEST_LIST_WIDTH = 350,
  QUEST_ROW_WIDTH = 338,
  QUEST_DETAIL_CHILD_WIDTH = 450,
}
UI.LAYOUT = LAYOUT

-- Window background opacity --------------------------------------------------
-- Backgrounds register here (UI.MarkBG). Settings > Window turns down only the
-- backgrounds inside the main window, so text, icons and pictures stay readable.
-- "base" = the window's own background (takes the value as it is), "inner" =
-- boxes, bands and rows on top of it: they fade faster, otherwise the stacked
-- layers would look much more solid than the bare window (uneven look in beta2).
-- Only textures are registered (weak keys: they live as long as their frame).
-- RoundRect pieces fade through their vertex colour (BG_VC), others through SetAlpha.
-- (beta4 registered the RoundRect tables themselves; nobody kept those tables, so the
-- garbage collector removed them and their pieces stayed see-through at 100 %.)
local BG = setmetatable({}, { __mode = "k" })     -- texture -> "base" | "inner"
local BG_A = setmetatable({}, { __mode = "k" })   -- texture -> its own alpha when registered
local BG_VC = setmetatable({}, { __mode = "k" })  -- RoundRect piece -> { r, g, b, a } (skinned)
local BG_IN = setmetatable({}, { __mode = "k" })  -- object -> inside the main window?
local bgAlpha = 1
local function innerMul(a)
  if a >= 0.999 then return 1 end
  local x = math.max(0, math.min(1, (a - 0.3) / 0.7))
  return x * x
end
local function insideWindow(obj)
  local known = BG_IN[obj]
  if known ~= nil then return known end
  local win = UI.mainWindow
  if not win then return false end
  local p = obj._owner or (obj.GetParent and obj:GetParent())
  for _ = 1, 40 do
    if not p then break end
    if p._ofaNoBG then break end -- popups inside the window keep their background
    if p == win then BG_IN[obj] = true; return true end
    p = p.GetParent and p:GetParent()
  end
  BG_IN[obj] = false
  return false
end
local function mulFor(t)
  local role, box = BG[t], FLT.Look.box or 1 -- (box: Classic lets the stone through its dark boxes)
  if not role or (bgAlpha >= 0.999 and box == 1) or not insideWindow(t) then return 1 end
  return (role == "base") and bgAlpha or innerMul(bgAlpha) * box
end
local function applyBG(t)
  local m = mulFor(t)
  local vc = BG_VC[t]
  if vc then t:SetVertexColor(vc[1], vc[2], vc[3], vc[4] * m)
  elseif t.SetAlpha then t:SetAlpha((BG_A[t] or 1) * m) end
end
local function markTex(t, role)
  -- own alpha only the first time (a second call while faded would store the faded value)
  if BG[t] == nil and not BG_VC[t] and t.GetAlpha then BG_A[t] = t:GetAlpha() or 1 end
  BG[t] = role or "inner"
  if bgAlpha < 0.999 or FLT.Look.box then applyBG(t) end
end
-- obj: a texture, or a RoundRect / Card part (table with .pieces)
function UI.MarkBG(obj, role)
  if not obj then return obj end
  if type(obj.pieces) == "table" then
    for _, t in ipairs(obj.pieces) do markTex(t, role) end
  else
    markTex(obj, role)
  end
  return obj
end
-- shades over pictures (banner fades) must keep their alpha
function UI.UnmarkBG(obj)
  if not obj then return obj end
  for _, t in ipairs(type(obj.pieces) == "table" and obj.pieces or { obj }) do
    if BG[t] then
      BG[t] = nil
      if BG_VC[t] then applyBG(t) elseif t.SetAlpha then t:SetAlpha(BG_A[t] or 1) end
      BG_A[t] = nil
    end
  end
  return obj
end
-- force (6.8.0-beta17, Discord kshb 28.11.: "it resets all the time ... if I click back into the settings, it snaps into my
-- preferred settings"): set every background again although the value did not change - the window does it when it opens, so a
-- background that code made solid in between gets its opacity back
function UI.SetBackgroundAlpha(a, force)
  a = math.max(0.05, math.min(1, tonumber(a) or 1))
  if a > 0.985 then a = 1 end
  if not force and math.abs(a - bgAlpha) < 0.001 then return end
  bgAlpha = a
  for t in pairs(BG) do applyBG(t) end
end
local function makeTexture(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(FLT.SkinC(r, g, b, a or 1))
  if layer == nil or layer == "BACKGROUND" or layer == "BORDER" then UI.MarkBG(t) end
  return t
end

-- Art-based building blocks ---------------------------------------------------
-- RoundRect: a rounded rectangle from a 9-sliced white texture (corner radius =
-- c px), tinted with SetVertexColor. Card: border + fill (1 px border).
-- OrnateFrame: the thin line around panels.
local unpack = unpack or table.unpack
local RR_TEX = ASSET_ROOT .. "rr_fill"

local function sliceTex(owner, layer, sub, tex, l, r, t, b)
  local x = owner:CreateTexture(nil, layer, nil, sub)
  FLT.SetTex(x, tex); x:SetTexCoord(l, r, t, b)
  return x
end

local RING_TEX = ASSET_ROOT .. "rr_ring_w"
-- the game's own pictures, for the look that wears them (look.art: Classic)
local ART = { box = "Interface\\Tooltips\\UI-Tooltip-Border", window = "Interface\\DialogFrame\\UI-DialogBox-Border",
  stone = "Interface\\FrameGeneral\\UI-Background-Rock", button = "Interface\\Buttons\\UI-Panel-Button-Up",
  buttonGrey = "Interface\\Buttons\\UI-Panel-Button-Disabled", buttonLight = "Interface\\Buttons\\UI-Panel-Button-Highlight",
  knob = "Interface\\Buttons\\UI-ScrollBar-Knob", bar = "Interface\\QuestFrame\\UI-QuestTitleHighlight" }
UI.ART = ART
-- a frame from one of the game's border pictures: eight pieces side by side (left, right, top, bottom, the corners), the top and
-- bottom ones lying on their side. e: how thick it is drawn, out: how far outside the anchor; tile: the pattern repeats (else one
-- stretched piece, enough for the plain thin border). Returns the pieces, corners first, like RoundRect.
local function edgePieces(owner, anchor, layer, sub, file, e, out, tile)
  local function piece(i)
    local t = owner:CreateTexture(nil, layer, nil, sub); t:SetTexture(file, "REPEAT", "REPEAT")
    return t, i / 8 + 0.0078, (i + 1) / 8 - 0.0078
  end
  local function corner(i, point, x, y)
    local t, l, r = piece(i); t:SetTexCoord(l, r, 0.0625, 0.9375); t:SetSize(e, e); t:SetPoint(point, anchor, point, x, y); return t
  end
  local tl, tr = corner(4, "TOPLEFT", -out, out), corner(5, "TOPRIGHT", out, out)
  local bl, br = corner(6, "BOTTOMLEFT", -out, -out), corner(7, "BOTTOMRIGHT", out, -out)
  local lef, l1, l2 = piece(0); lef:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); lef:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
  local rig, r1, r2 = piece(1); rig:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); rig:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
  local top, t1, t2 = piece(2); top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
  local bot, b1, b2 = piece(3); bot:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  local function coords()
    local across, down = 0.9375, 0.9375
    if tile then
      across = math.max(1, ((anchor:GetWidth() or 0) + 2 * out - 2 * e) / e); down = math.max(1, ((anchor:GetHeight() or 0) + 2 * out - 2 * e) / e)
    end
    lef:SetTexCoord(l1, l2, 0.0625, down); rig:SetTexCoord(r1, r2, 0.0625, down)
    top:SetTexCoord(t1, across, t2, across, t1, 0.0625, t2, 0.0625); bot:SetTexCoord(b1, across, b2, across, b1, 0.0625, b2, 0.0625)
  end
  coords()
  if tile then anchor:HookScript("OnSizeChanged", coords) end
  return { tl, tr, bl, br, top, bot, lef, rig }
end
-- the stone behind Classic's windows; returns the texture (t:Paint() after the look's colours changed)
function UI.Stone(owner, sub, inset)
  local t = owner:CreateTexture(nil, "BACKGROUND", nil, sub)
  t:SetTexture(ART.stone, "REPEAT", "REPEAT"); t:SetPoint("TOPLEFT", inset, -inset); t:SetPoint("BOTTOMRIGHT", -inset, inset)
  local function coords() t:SetTexCoord(0, math.max(1, owner:GetWidth() or 0) / 1024, 0, math.max(1, owner:GetHeight() or 0) / 1024) end
  coords(); owner:HookScript("OnSizeChanged", coords)
  local look = FLT.Look
  function t.Paint()
    -- (with an own background colour the picture gives only its pattern; it is about 0.17 bright)
    local b, k = look.back, look.ownBack and 0.38 or look.stone
    t:SetDesaturated(look.ownBack and true or false)
    t:SetVertexColor(math.min(1, b[1] * k), math.min(1, b[2] * k), math.min(1, b[3] * k))
  end
  t.Paint()
  return t
end

-- The shadow round the windows and popups (Settings > Appearance): only outside the frame, so a see-through window is not darkened.
local shadows, shadowA, shadowS = setmetatable({}, { __mode = "k" }), 0.5, 18
local function placeShadow(p, f)
  local s = shadowS
  for i, t in ipairs(p) do
    t:SetVertexColor(0, 0, 0, shadowA); t:SetShown(shadowA > 0.01)
    if i <= 4 then t:SetSize(2 * s, 2 * s) end
  end
  p[1]:SetPoint("TOPLEFT", f, "TOPLEFT", -s, s); p[2]:SetPoint("TOPRIGHT", f, "TOPRIGHT", s, s)
  p[3]:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -s, -s); p[4]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", s, -s)
end
function UI.Shadow(f)
  local A, B, p = 0.375, 0.625, {}
  local function piece(l, r, t, b)
    local x = f:CreateTexture(nil, "BACKGROUND", nil, -8); x:SetTexture(ASSET_ROOT .. "look_shadow"); x:SetTexCoord(l, r, t, b); p[#p + 1] = x; return x
  end
  local tl, tr, bl, br = piece(0, A, 0, A), piece(B, 1, 0, A), piece(0, A, B, 1), piece(B, 1, B, 1)
  local top = piece(A, B, 0, A); top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
  local bot = piece(A, B, B, 1); bot:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  local lef = piece(0, A, A, B); lef:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); lef:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
  local rig = piece(B, 1, A, B); rig:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); rig:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
  f._shadow = p; shadows[f] = true
  placeShadow(p, f)
end
-- strength 0 - 1, size in pixels
function UI.SetShadow(strength, size)
  shadowA, shadowS = strength, size
  for f in pairs(shadows) do placeShadow(f._shadow, f) end
end
-- tex (optional): RING_TEX draws only the outline (no middle piece)
local function RoundRect(owner, anchor, layer, sub, c, inset, cr, cg, cb, ca, tex)
  anchor = anchor or owner; inset = inset or 0
  local RR_TEX = tex or RR_TEX
  local look = FLT.Look
  local ring = tex and tex:find("_ring", 1, true) and true or false
  local p = {}
  if ring or not tex then -- (other pictures, e.g. the switches' pill, are the same in every look)
    local square = look.square
    if look.art then -- the game's thin border, except round things too small for it
      local small = math.min(anchor:GetWidth() or 0, anchor:GetHeight() or 0)
      if c <= 3 or small > 2 and small < 14 then square = true
      elseif ring then p.pieces = edgePieces(owner, anchor, layer, sub, ART.box, c >= 7 and 13 or 10, -inset)
      else square = true; if inset > 0 then inset = inset + 1 end end
    end
    if p.pieces then -- (done)
    elseif square then RR_TEX = Looks.WHITE; if ring then c = 1 end -- plain edges, 1 px lines
    else
      c = math.floor(c * look.round + 0.5); RR_TEX = ASSET_ROOT .. (ring and look.ring or look.fill)
      local small = math.min(anchor:GetWidth() or 0, anchor:GetHeight() or 0)
      if small > 2 then c = math.min(c, math.floor(small / 2)) end -- (never more corner than box)
    end
  end
  if not p.pieces then
  local A, B = 0.25, 0.75
  local tl = sliceTex(owner, layer, sub, RR_TEX, 0, A, 0, A); tl:SetSize(c, c); tl:SetPoint("TOPLEFT", anchor, "TOPLEFT", inset, -inset)
  local tr = sliceTex(owner, layer, sub, RR_TEX, B, 1, 0, A); tr:SetSize(c, c); tr:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -inset, -inset)
  local bl = sliceTex(owner, layer, sub, RR_TEX, 0, A, B, 1); bl:SetSize(c, c); bl:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", inset, inset)
  local br = sliceTex(owner, layer, sub, RR_TEX, B, 1, B, 1); br:SetSize(c, c); br:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -inset, inset)
  local top = sliceTex(owner, layer, sub, RR_TEX, A, B, 0, A); top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
  local bot = sliceTex(owner, layer, sub, RR_TEX, A, B, B, 1); bot:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  local lef = sliceTex(owner, layer, sub, RR_TEX, 0, A, A, B); lef:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); lef:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
  local rig = sliceTex(owner, layer, sub, RR_TEX, B, 1, A, B); rig:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); rig:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
  p.pieces = { tl, tr, bl, br, top, bot, lef, rig }
  if not ring then
    local mid = sliceTex(owner, layer, sub, RR_TEX, A, B, A, B); mid:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); mid:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    p.pieces[9] = mid
  end
  end
  function p:SetColor(r, g, b, a)
    local sr, sg, sb, sa = FLT.SkinC(r, g, b, a or 1)
    for _, t in ipairs(self.pieces) do
      BG_VC[t] = { sr, sg, sb, sa or 1 }
      t:SetVertexColor(sr, sg, sb, (sa or 1) * mulFor(t)) -- window opacity (UI.MarkBG)
    end
  end
  -- a colour of the look itself: taken as it is
  function p:SetPlain(r, g, b, a)
    for _, t in ipairs(self.pieces) do BG_VC[t] = { r, g, b, a or 1 }; t:SetVertexColor(r, g, b, (a or 1) * mulFor(t)) end
  end
  function p:SetShown(v) for _, t in ipairs(self.pieces) do t:SetShown(v) end end
  p:SetColor(cr or 1, cg or 1, cb or 1, ca or 1)
  return p
end

local function Card(owner, anchor, c, border, fill, layer, sub)
  layer = layer or "BACKGROUND"; sub = sub or 0
  local card = {}
  -- modern: the border is only a ring, so a see-through fill does not show a
  -- filled border plate behind it (grey cards in 5.6.1-beta3)
  local r_, g_, b_, a_ = unpack(border)
  card.border = RoundRect(owner, anchor, layer, sub, c, 0, r_, g_, b_, a_, RING_TEX)
  card.fill = RoundRect(owner, anchor, layer, sub + 1, math.max(1, c - 1), 1, unpack(fill))
  UI.MarkBG(card.fill)
  function card:SetBorder(r, g, b, a) self.border:SetColor(r, g, b, a) end
  function card:SetFill(r, g, b, a) self.fill:SetColor(r, g, b, a) end
  return card
end

-- a thin line on the anchor's edge; returns its pieces, so callers can tint them. (c, outset, tex: unused, from the old frames.)
-- The line lies inside the anchor (scroll frames clip anything outside).
local function OrnateFrame(owner, anchor, c, outset, layer, sub)
  return RoundRect(owner, anchor or owner, layer or "OVERLAY", sub or 0, 8, 0, 0.50, 0.38, 0.19, 0.9, RING_TEX).pieces
end

-- Plate: the skin of buttons and tabs - one fill, one line; the active one in the accent colour
-- the game's red button: three pieces, lighter under the mouse; the active one glows, the others of its row are darker
local function ArtPlate(b)
  local look = FLT.Look
  local function row(layer, sub, file)
    local t = {}
    for i, u in ipairs({ { 0, 0.09375 }, { 0.09375, 0.53125 }, { 0.53125, 0.625 } }) do
      t[i] = b:CreateTexture(nil, layer, nil, sub); t[i]:SetTexture(file); t[i]:SetTexCoord(u[1], u[2], 0, 0.6875)
    end
    t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("BOTTOMLEFT"); t[1]:SetWidth(10); t[3]:SetPoint("TOPRIGHT"); t[3]:SetPoint("BOTTOMRIGHT"); t[3]:SetWidth(10)
    t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT"); t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
    return t
  end
  local face, light, hover = row("BACKGROUND", 0, ART.button), row("BACKGROUND", 1, ART.buttonLight), row("HIGHLIGHT", 0, ART.buttonLight)
  for i = 1, 3 do light[i]:SetBlendMode("ADD"); hover[i]:SetBlendMode("ADD") end
  local p, on, tint = { baseA = 1 }, nil, nil
  local function paint()
    local off, c, k = p.enabled == false, tint or look.ownButton and look.button, on == false and 0.62 or 1
    for i = 1, 3 do
      local t = face[i]
      t:SetTexture((off or c) and ART.buttonGrey or ART.button); t:SetDesaturated(c and true or false) -- (own colour: the grey button tinted)
      if c and not off then t:SetVertexColor(math.min(1, c[1] * 2.6 * k), math.min(1, c[2] * 2.6 * k), math.min(1, c[3] * 2.6 * k)) else t:SetVertexColor(k, k, k) end
      for _, l in ipairs({ light[i], hover[i] }) do -- (the red light in the button's own colour)
        l:SetDesaturated(c and true or false)
        if c then l:SetVertexColor(math.min(1, c[1] * 2.4), math.min(1, c[2] * 2.4), math.min(1, c[3] * 2.4)) else l:SetVertexColor(1, 1, 1) end
      end
      t:SetAlpha(p.baseA); light[i]:SetShown(on and not off or false); light[i]:SetAlpha(0.8)
    end
  end
  function p:SetActive(v) on = v and true or false; paint() end
  function p:SetEnabledLook(v) p.enabled = v and true or false; paint(); for i = 1, 3 do hover[i]:SetShown(p.enabled) end end
  function p:SetBaseAlpha(a) p.baseA = a or 1; paint() end
  function p:SetTint(r, g, bl) tint = r and { r * 0.5, g * 0.5, bl * 0.5 } or nil; paint() end
  p.Paint = paint
  paint()
  return p
end
local function Plate(b, h)
  local look = FLT.Look
  if look.art then return ArtPlate(b) end
  local round = look.square and 1 or math.max(4, math.floor(h * look.pill)) / look.round -- (RoundRect makes it bigger again)
  local fill = RoundRect(b, b, "BACKGROUND", 0, round, 0, 1, 1, 1, 1)
  local ring = RoundRect(b, b, "BACKGROUND", 1, round, 0, 1, 1, 1, 1, RING_TEX)
  local hover = RoundRect(b, b, "HIGHLIGHT", 0, round, 0, 1, 1, 1, 1); hover:SetPlain(1, 1, 1, 0.07)
  local p = { baseA = 1 }
  local on, tint = false, nil
  local function paint()
    local k = (p.enabled == false and 0.45 or 1) * p.baseA
    local f, e = on and look.buttonOn or look.button, on and look.accent or look.buttonEdge
    if tint then fill:SetPlain(tint[1] * 0.30, tint[2] * 0.30, tint[3] * 0.30, 0.95 * k); ring:SetPlain(tint[1] * 0.75, tint[2] * 0.75, tint[3] * 0.75, k); return end
    fill:SetPlain(f[1], f[2], f[3], (f[4] or 1) * k); ring:SetPlain(e[1], e[2], e[3], k)
  end
  function p:SetActive(v) on = v and true or false; paint() end
  function p:SetEnabledLook(v) p.enabled = v and true or false; paint(); hover:SetShown(p.enabled) end
  function p:SetBaseAlpha(a) p.baseA = a or 1; paint() end
  function p:SetTint(r, g, bl) tint = r and { r, g, bl } or nil; paint() end
  p.Paint = paint
  paint()
  return p
end
-- GoldButton: plate button with optional icon. b:SetActive(on) for toggles.
-- ht11 (user 30.10.): "Map" buttons are only the map symbol (like the trainer list in Professions); same API
local function MapIcon(parent, h)
  local b = CreateFrame("Button", nil, parent); local sz = math.max(18, math.min(22, (h or 20)))
  b:SetSize(sz, sz)
  local t = b:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(); FLT.SetTex(t, ASSET_ROOT .. "icon_map")
  b:SetHighlightTexture(ASSET_ROOT .. "icon_map", "ADD")
  b.icon = t
  b._label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal"); b._label:Hide()
  function b:SetLook(on) t:SetAlpha(on and 1 or 0.3); FLT.Desat(t, not on) end
  function b:SetActive() end
  function b:SetLabel() end
  return b
end
-- plain = true: a real "Map" button with text (the dungeon / raid detail head, user 31.10.)
local function GoldButton(parent, text, w, h, icon, fontSize, plain)
  if text == "Map" and not plain and type(icon) == "string" and icon:find("icon_map$") then return MapIcon(parent, h) end
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local plate = Plate(b, h)
  local label = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormal")
  do local font, _, flags = label:GetFont(); if font then label:SetFont(font, fontSize or 12, flags) end end
  label:SetText(text); label:SetTextColor(FLT.TextC(0.95, 0.82, 0.50)); label:SetWordWrap(false)
  local function place(dx, dy)
    label:ClearAllPoints()
    if b.icon and b.icon:IsShown() then
      -- b.iconGap: room between icon and text; b.iconRight: the icon after the text (b:SetArrows, Welcome setup)
      local gap = b.iconGap or 5
      local tw = (label:GetStringWidth() or 0) + (b.icon:GetWidth() or 14) + gap
      b.icon:ClearAllPoints()
      if b.iconRight then
        label:SetPoint("LEFT", b, "CENTER", -tw / 2 + dx, dy); b.icon:SetPoint("LEFT", label, "RIGHT", gap, 0)
      else
        b.icon:SetPoint("LEFT", b, "CENTER", -tw / 2 + dx, dy); label:SetPoint("LEFT", b.icon, "RIGHT", gap, 0)
      end
    else
      label:SetPoint("CENTER", dx, dy)
    end
  end
  if icon then
    local ic = b:CreateTexture(nil, "ARTWORK"); ic:SetSize(h - 8, h - 8); FLT.SetTex(ic, icon)
    b.icon = ic
  end
  -- 6.2.0-beta6: a longer text (German "So bekommst du Gunst") makes the button wider instead of running over its edge
  local function fit()
    local tw = label:GetStringWidth() or 0
    if tw <= 0 then return end
    local need = math.ceil(tw + 18 + ((b.icon and b.icon:IsShown()) and ((b.icon:GetWidth() or 14) + (b.iconGap or 5)) or 0))
    if need > (b:GetWidth() or 0) then b:SetWidth(need) end
  end
  fit(); place(0, 0)
  b._label, b.plate = label, plate
  function b:SetActive(on)
    plate:SetActive(on)
    if on then label:SetTextColor(FLT.TextC(1, 0.93, 0.66)) else label:SetTextColor(FLT.TextC(0.95, 0.82, 0.50)) end
  end
  function b:SetLook(enabled)
    plate:SetEnabledLook(enabled)
    if b.wantGreen then b:SetGreen(enabled) end -- (first: SetGreen(false) sets the gold text, grey comes after it)
    if enabled then if not b.green then label:SetTextColor(FLT.TextC(0.95, 0.82, 0.50)) end else label:SetTextColor(FLT.TextC(0.5, 0.5, 0.5)) end
    if b.icon then FLT.Desat(b.icon, not enabled); b.icon:SetAlpha(enabled and 1 or 0.5) end
  end
  function b:SetLabel(t) label:SetText(t); fit(); place(0, 0) end
  function b:SetPlateAlpha(a) plate:SetBaseAlpha(a) end
  -- b:SetGreen(on): a green plate for the one button that should catch the eye (6.2.12-beta17); off while disabled
  function b:SetGreen(on)
    b.green = on and true or nil
    if on then plate:SetTint(0.45, 1, 0.5); label:SetTextColor(0.85, 1, 0.85) else plate:SetTint(); label:SetTextColor(FLT.TextC(0.95, 0.82, 0.50)) end
  end
  -- the gold chevron of the "< Dungeons" button as a page arrow (Welcome setup, user 31.10.): dir "prev" / "next" / nil
  function b:SetArrow(dir)
    if not b.icon then b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(h - 10, h - 10); FLT.SetTex(b.icon, ASSET_ROOT .. "icon_back") end
    b.icon:SetShown(dir ~= nil); b.iconRight, b.iconGap = dir == "next", 8
    if dir == "next" then b.icon:SetTexCoord(1, 0, 0, 1) else b.icon:SetTexCoord(0, 1, 0, 1) end
    place(0, 0)
  end
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then place(1, -1) end end)
  b:SetScript("OnMouseUp", function() place(0, 0) end)
  return b
end

-- A row of GoldButtons one after the other (6.2.14, Discord miti86 21.11.: French tab texts ran into each other - a GoldButton
-- grows with its text). A row wider than its parent gets a smaller text (sizes, e.g. { 12, 11, 10 }; the first one is the
-- buttons' own). widths = the buttons' normal widths; x, y = the first button's TOPLEFT. No size yet: once more on the first show.
-- endInset (optional): the buttons share the spare room, so the row ends that far in from the parent's right edge - also when
-- the parent is resized.
function UI.ButtonRow(parent, buttons, widths, gap, x, y, sizes, endInset)
  local function layout()
    local avail = (parent:GetWidth() or 0) - x - 8
    local total
    for si, size in ipairs(sizes) do
      total = 0
      for i, b in ipairs(buttons) do
        if si > 1 then local font, _, flags = b._label:GetFont(); if font then b._label:SetFont(font, size, flags) end end
        b:SetWidth(widths[i]); b:SetLabel(b._label:GetText()); total = total + b:GetWidth() + gap
      end
      if avail <= 0 or total - gap <= avail then break end
    end
    if endInset and avail > 0 and total then
      local extra = ((parent:GetWidth() or 0) - x - endInset - (total - gap)) / #buttons
      if extra > 0 then for _, b in ipairs(buttons) do b:SetWidth(b:GetWidth() + extra) end end
    end
    for i, b in ipairs(buttons) do
      b:ClearAllPoints()
      if i == 1 then b:SetPoint("TOPLEFT", x, y) else b:SetPoint("LEFT", buttons[i - 1], "RIGHT", gap, 0) end
    end
    return avail > 0
  end
  if not layout() and parent.HookScript then
    local done; parent:HookScript("OnShow", function() if not done then done = layout() end end)
  end
  if endInset and parent.HookScript then parent:HookScript("OnSizeChanged", layout) end
end

-- A secure button inside an addon window makes the whole window protected: in combat it then cannot be closed
-- (ADDON_ACTION_BLOCKED on OneForAllFrame:Hide(), user 30.10.). Right before combat starts (PLAYER_REGEN_DISABLED still
-- runs outside the lockdown) such buttons leave their window (parent UIParent, hidden); after combat they go back to
-- their place. onBack (optional) runs after that, e.g. to update what the button shows.
local detached, detachFrame = {}, nil
function UI.CombatDetach(btn, onBack)
  detached[#detached + 1] = { b = btn, onBack = onBack }
  if detachFrame then return end
  detachFrame = CreateFrame("Frame")
  detachFrame:RegisterEvent("PLAYER_REGEN_DISABLED"); detachFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  detachFrame:SetScript("OnEvent", function(_, event)
    for _, d in ipairs(detached) do
      local b = d.b
      if event == "PLAYER_REGEN_DISABLED" and not d.home then
        if not (InCombatLockdown and InCombatLockdown()) then
          d.home, d.shown, d.points = b:GetParent(), b:IsShown(), {}
          for i = 1, (tonumber(b:GetNumPoints()) or 0) do d.points[i] = { b:GetPoint(i) } end
          b:Hide(); b:ClearAllPoints(); b:SetParent(UIParent)
        end
      elseif event == "PLAYER_REGEN_ENABLED" and d.home then
        b:SetParent(d.home); b:ClearAllPoints()
        for _, pt in ipairs(d.points) do b:SetPoint(unpack(pt)) end
        b:SetShown(d.shown); d.home, d.points = nil, nil
        if d.onBack then d.onBack() end
      end
    end
  end)
end

-- Settings pages locked in combat (6.2.2, user 08.11.: "koennen wir schalter und sowas sperren waehrend des kampfes?"):
-- a shade with a short note lies over the page and catches the clicks; it goes away after combat. Not secure itself,
-- so it can show / hide in combat. QoL.Set also waits for the end of combat (QoL.lua) for changes made elsewhere.
local locks, lockFrame = {}, nil
local function inCombatNow() return InCombatLockdown and InCombatLockdown() end
function UI.CombatLock(panel)
  local o = CreateFrame("Frame", nil, panel)
  -- from just under the tab line down (the page reaches up behind the tabs; user 08.11.: the shade over the tabs looked bad)
  -- (Essential: from just under the banner; locked pages are title band pages, placed TITLE_BAND_H higher)
  local top = UI.TITLE_BAND_H - 3
  o:SetPoint("TOPLEFT", 0, -top); o:SetPoint("BOTTOMRIGHT", 0, 0)
  o:SetFrameLevel((panel:GetFrameLevel() or 1) + 50); o:EnableMouse(true)
  if o.EnableMouseWheel then o:EnableMouseWheel(true); o:SetScript("OnMouseWheel", function() end) end
  local shade = o:CreateTexture(nil, "ARTWORK"); shade:SetAllPoints(); shade:SetColorTexture(0, 0, 0, 0.55)
  local box = CreateFrame("Frame", nil, o); box:SetSize(320, 44); box:SetPoint("CENTER", 0, 20)
  UI.FramedPanel(box)
  local icon = box:CreateTexture(nil, "OVERLAY"); icon:SetSize(18, 18); icon:SetPoint("LEFT", 14, 0)
  icon:SetTexture("Interface\\Buttons\\LockButton-Locked-Up")
  local t = FLT.NewFS(box, nil, "OVERLAY", "GameFontNormal"); t:SetPoint("LEFT", icon, "RIGHT", 8, 0); t:SetPoint("RIGHT", -12, 0)
  t:SetJustifyH("LEFT"); t:SetText(L["Locked in combat - free again after the fight."])
  o:SetShown(inCombatNow() and true or false)
  locks[#locks + 1] = o
  if lockFrame then return o end
  lockFrame = CreateFrame("Frame")
  lockFrame:RegisterEvent("PLAYER_REGEN_DISABLED"); lockFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
  lockFrame:SetScript("OnEvent", function(_, event)
    for _, l in ipairs(locks) do l:SetShown(event == "PLAYER_REGEN_DISABLED") end
    -- an open dropdown / edit box of a locked page closes too
    if event == "PLAYER_REGEN_DISABLED" and UI.CloseDropDown then pcall(UI.CloseDropDown) end
  end)
  return o
end

UI.Plate = Plate

-- the list <-> tiles button (6.13.0-beta17: from the dungeon list, now also in the dungeon tracker's head). b.paint(tilesOn) shows
-- the view a click switches to: three lines (to the list) while the tiles are on, four squares (to the tiles) otherwise.
function UI.ViewToggle(parent, w, h)
  local b = GoldButton(parent, "", w, h, nil, 10)
  -- (the symbol is 10 x 10 since beta18, user 09.12.2026: "schaut etwas gequetscht aus. das gelbe innen bisschen kleiner")
  local ox, oy = math.floor((w - 10) / 2 + 0.5), math.floor((h - 10) / 2 + 0.5)
  local bars, cells = {}, {}
  for k = 1, 3 do
    local dot = b:CreateTexture(nil, "OVERLAY"); dot:SetSize(2, 2); dot:SetPoint("TOPLEFT", ox, -oy - (k - 1) * 4); dot:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 1))
    local bar = b:CreateTexture(nil, "OVERLAY"); bar:SetSize(7, 2); bar:SetPoint("TOPLEFT", ox + 3, -oy - (k - 1) * 4); bar:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 1))
    bars[#bars + 1] = dot; bars[#bars + 1] = bar
  end
  for k = 0, 3 do
    local c = b:CreateTexture(nil, "OVERLAY"); c:SetSize(4, 4); c:SetPoint("TOPLEFT", ox + (k % 2) * 6, -oy - math.floor(k / 2) * 6); c:SetColorTexture(FLT.SkinC(1, 0.82, 0.3, 1))
    cells[#cells + 1] = c
  end
  function b.paint(tilesOn)
    for _, tx in ipairs(bars) do tx:SetShown(tilesOn and true or false) end
    for _, tx in ipairs(cells) do tx:SetShown(not tilesOn) end
  end
  return b
end

-- Shared page layout --------------------------------------------------------
-- Panels sit PANEL_INSET px inside the window on both sides; page content is
-- CONTENT_W wide starting at x=8, so the margin to the gold frame is the same
-- left and right. List scroll bars go into the right margin (PlaceScrollBar).
UI.PANEL_INSET = 18
UI.CONTENT_W = 988
UI.GOLD = {1, 0.82, 0.20}
UI.HEAD_GOLD = {0.90, 0.74, 0.42}

-- header test (user 30.10.): pages start under the banner and the tabs; a page with a title band starts
-- TITLE_BAND_H higher, because the band is gone (UI.TitleBand)
-- (where they start and what the menu takes from them: the look)
UI.TITLE_BAND_H = 66
function UI.UseLook(look)
  UI.MENU_W, UI.MENU_LEFT, UI.MENU_RIGHT, UI.CONTENT_TOP, UI.ACCENT = look.menuW, look.left, look.right, look.contentTop, look.accent
  -- a page's own entries (UI.PageNav): tabs across the top where the pages are in a side menu, else a list on the left.
  -- PAGE_X, PAGE_W: where the page beside / below them starts and its width; PAGE_MORE: what the tabs leave it more than the list
  -- (2026-12-31, user: "go back to sidebar for armory, talents, statistics, dungeons and raids, collections": the list on the left
  -- again in every look; the tabs stay for a later change of mind)
  UI.NAV_TABS = false
  UI.PAGE_MORE = UI.NAV_TABS and 174 or 0
  UI.PAGE_X, UI.PAGE_W = 182 - UI.PAGE_MORE, UI.CONTENT_W - 174 + UI.PAGE_MORE
  freshFonts()
end
UI.UseLook(FLT.Look)
function UI.PlacePanel(panel, parent, up)
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", UI.PANEL_INSET + UI.MENU_LEFT, -UI.CONTENT_TOP + (up or 0))
  panel:SetPoint("BOTTOMRIGHT", -UI.PANEL_INSET - UI.MENU_RIGHT, 15)
end

-- Moves a UIPanelScrollFrameTemplate bar into the right page margin and
-- hides it while there is nothing to scroll.
function UI.PlaceScrollBar(sf)
  local bar = sf.ScrollBar
  if type(bar) ~= "table" or not bar.ClearAllPoints then return end
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 1, -16)
  bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 1, 16)
  local function upd() bar:SetShown((sf:GetVerticalScrollRange() or 0) > 0.5) end
  sf:HookScript("OnScrollRangeChanged", upd)
  sf:HookScript("OnShow", upd)
  upd()
end

-- Hides a UIPanelScrollFrameTemplate bar while there is nothing to scroll
-- (also after the window was resized); the bar keeps its place.
function UI.AutoHideScrollBar(sf)
  local bar = sf and sf.ScrollBar
  if type(bar) ~= "table" or not bar.SetShown then return end
  local function upd() bar:SetShown((sf:GetVerticalScrollRange() or 0) > 0.5) end
  sf:HookScript("OnScrollRangeChanged", upd)
  sf:HookScript("OnSizeChanged", upd)
  sf:HookScript("OnShow", upd)
  upd()
end

-- 6.7.0-beta3 (user 01.12.: "wieviel die scrollbar nach unten geht mit einer rollmaus drehung ... das ist zu viel"): a fixed
-- step per wheel turn instead of the template's half a page
function UI.WheelStep(sf, step)
  if not (sf and sf.SetScript and sf.EnableMouseWheel) then return end
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local range = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * step)))
  end)
end

-- upper() that also handles UTF-8 umlauts and accents (à..þ -> À..Þ, not ÷; ß stays)
local function upLatin(c) local b = c:byte(2); if b ~= 183 then return "\195" .. string.char(b - 32) end end
function UI.Upper(s) return (s:upper():gsub("\195[\160-\190]", upLatin)) end

-- "Small caps": first letter of every word larger, the rest in capitals.
function UI.SmallCaps(parent, text, big, small, color, template)
  local holder = CreateFrame("Frame", nil, parent)
  local total, gap = 0, math.floor(small * 0.35 + 0.5)
  local function add(str, size, spacing)
    local fs = FLT.NewFS(holder, nil, "OVERLAY", template or "GameFontNormal")
    local font, _, flags = fs:GetFont(); if font then fs:SetFont(font, size, flags) end
    fs:SetText(str); fs:SetTextColor(FLT.TextC(unpack(color)))
    -- common baseline: a font string's box includes room for descenders that
    -- grows with the font size, so bigger letters are moved down accordingly
    total = total + spacing
    fs:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", total, -math.floor(size * 0.22 + 0.5) + math.floor(small * 0.22 + 0.5))
    total = total + (fs:GetStringWidth() or 0)
  end
  local first = true
  for word in tostring(text):gmatch("%S+") do
    -- UTF-8 (6.2.0): the first letter may be 2 bytes ("Ä"); upper() leaves ä/ö/ü/é.. alone -> Latin-1 range minus 32
    local head = word:match("^[\1-\127\192-\255][\128-\191]*") or word:sub(1, 1)
    add(UI.Upper(head), big, first and 0 or gap)
    if #word > #head then add(UI.Upper(word:sub(#head + 1)), small, 0) end
    first = false
  end
  holder:SetSize(math.max(1, total), big + 2)
  return holder
end

-- header test (user 30.10.): no title band, no tab name, no emblem under the tabs any more: the page moves up by the
-- band's height (its content keeps its offsets); the band stays as an empty, hidden frame for callers
function UI.TitleBand(parent)
  local band = CreateFrame("Frame", nil, parent); band:SetPoint("TOPLEFT", 8, -8); band:SetSize(UI.CONTENT_W, 58); band:Hide()
  UI.PlacePanel(parent, nil, UI.TITLE_BAND_H)
  return band
end

-- Column header strip: small caps, separators. cols = { {x=,w=,text=,justify=} }
function UI.ColumnHeader(parent, cols, width, y)
  local h = CreateFrame("Frame", nil, parent); h:SetPoint("TOPLEFT", 8, y); h:SetSize(width or UI.CONTENT_W, 24)
  -- ht8: no gold bar - the column names on the page with a fine line under them
  local ln = h:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.6)); ln:SetHeight(1)
  ln:SetPoint("BOTTOMLEFT", 2, 0); ln:SetPoint("BOTTOMRIGHT", -2, 0)
  for i, c in ipairs(cols) do
    local holder = CreateFrame("Frame", nil, h); holder:SetPoint("LEFT", c.x, 0); holder:SetSize(c.w or 100, 22)
    local label = UI.SmallCaps(holder, c.text, 12, 9, UI.HEAD_GOLD)
    if c.justify == "CENTER" then label:SetPoint("LEFT", holder, "CENTER", -math.floor(label:GetWidth() / 2), 0)
    else label:SetPoint("LEFT", 10, 0) end
    if i > 1 then
      local sep = makeTexture(h, "ARTWORK", 0.72, 0.50, 0.12, 0.25); sep:SetPoint("LEFT", c.x - 2, 0); sep:SetSize(1, 12)
    end
  end
  return h
end

-- The client's dressing-room picture of the player's race (Interface\DressUpFrame, 4 pieces = 318 x 383) filling the
-- rectangle (x1, y1) - (x2, y2) of parent: scaled to its height, cropped at the sides, dimmed (6.0.1, user 30.10.:
-- behind the character in the Gear Planner). Gnome / Troll use Dwarf / Orc when the client has no own picture.
-- Returns the frame that holds it (one level above parent; raise what must stay on top).
local DRESS_PIECES = { -- point x, y, w, h, u2, v2
  { 0, 0, 256, 255, 1, 255 / 256 }, { 256, 0, 62, 255, 62 / 64, 255 / 256 },
  { 0, -255, 256, 128, 1, 1 }, { 256, -255, 62, 128, 62 / 64, 1 },
}
local DRESS_ALT = { Gnome = "Dwarf", Troll = "Orc", Goblin = "Orc", Worgen = "Human" }
function UI.RaceBackdrop(parent, x1, y1, x2, y2)
  local clip = CreateFrame("Frame", nil, parent)
  clip:SetPoint("TOPLEFT", x1, y1); clip:SetPoint("BOTTOMRIGHT", x2, y2)
  clip:SetFrameLevel(parent:GetFrameLevel() + 1)
  if clip.SetClipsChildren then clip:SetClipsChildren(true) end
  local H = math.max(1, (parent:GetHeight() or 0) + y1 - y2)
  local sc = H / 383
  local pic = CreateFrame("Frame", nil, clip); pic:SetSize(318 * sc, H); pic:SetPoint("CENTER")
  local tex = {}
  local function load(name)
    local ok = true
    for i, p in ipairs(DRESS_PIECES) do
      local t = tex[i] or pic:CreateTexture(nil, "BACKGROUND"); tex[i] = t
      if t:SetTexture("Interface\\DressUpFrame\\DressUpBackground-" .. name .. i) == false then ok = false end
      t:SetSize(p[3] * sc, p[4] * sc); t:SetPoint("TOPLEFT", p[1] * sc, p[2] * sc); t:SetTexCoord(0, p[5], 0, p[6])
    end
    return ok
  end
  local race
  -- (a guild member's race: Essential_Inspect/Doll.lua)
  function clip:SetRace(r)
    r = r or "Human"
    if r == race then return end
    race = r
    if not load(r) and DRESS_ALT[r] then load(DRESS_ALT[r]) end
  end
  clip:SetRace(UnitRace and select(2, UnitRace("player")))
  -- dimmed by a shade on a frame above the picture (a child frame draws over its parent)
  local ov = CreateFrame("Frame", nil, clip); ov:SetAllPoints(); ov:SetFrameLevel(pic:GetFrameLevel() + 1)
  local shade = ov:CreateTexture(nil, "BACKGROUND"); shade:SetAllPoints(); shade:SetColorTexture(0, 0, 0, 0.42)
  -- the picture's lower end fades into the panel's dark (no hard edge where it stops; beta3, user 30.10.)
  local fade = ov:CreateTexture(nil, "ARTWORK"); fade:SetPoint("BOTTOMLEFT"); fade:SetPoint("BOTTOMRIGHT"); fade:SetHeight(H * 0.38)
  fade:SetColorTexture(1, 1, 1, 1)
  local r, g, b = 0.045, 0.045, 0.055 -- the panel background (FramedPanel)
  if not (fade.SetGradient and CreateColor and pcall(fade.SetGradient, fade, "VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))) then
    if fade.SetGradientAlpha then fade:SetGradientAlpha("VERTICAL", r, g, b, 1, r, g, b, 0) else fade:Hide() end
  end
  return clip
end
-- The picture's top fades into the dark above, so name and spec stay readable on every picture (user 08.11.: a shade
-- only behind the text left a light gap above it; beta8's solid band + straight fade looked odd): no solid part, an
-- eased fade in four steps (dark behind the name, gone about 90 px down). On its own frame just above the picture and
-- its shade (+3), below the character model and the rest (+4). Gear Planner and Gear Sets
function UI.FadeBackdropTop(clip)
  local r, g, b = 0.045, 0.045, 0.055 -- the panel background, as RaceBackdrop's lower fade
  local tf = CreateFrame("Frame", nil, clip); tf:SetAllPoints(); tf:SetFrameLevel(clip:GetFrameLevel() + 3)
  local STOPS = { { 0, 0.92 }, { 18, 0.85 }, { 38, 0.6 }, { 62, 0.25 }, { 90, 0 } } -- { px from the top, alpha }
  for i = 1, #STOPS - 1 do
    local y1, a1, y2, a2 = STOPS[i][1], STOPS[i][2], STOPS[i + 1][1], STOPS[i + 1][2]
    local t = tf:CreateTexture(nil, "BACKGROUND"); t:SetColorTexture(1, 1, 1, 1)
    t:SetPoint("TOPLEFT", 0, -y1); t:SetPoint("TOPRIGHT", 0, -y1); t:SetHeight(y2 - y1)
    if not (t.SetGradient and CreateColor and pcall(t.SetGradient, t, "VERTICAL", CreateColor(r, g, b, a2), CreateColor(r, g, b, a1))) then
      if t.SetGradientAlpha then t:SetGradientAlpha("VERTICAL", r, g, b, a2, r, g, b, a1) else t:SetColorTexture(r, g, b, (a1 + a2) / 2) end
    end
  end
end
-- The mouse on a character model: the wheel zooms, dragging turns it; the OnUpdate only runs while the button is held.
-- Returns the function that puts zoom and facing back.
function UI.ModelMouse(model)
  local zoom = 0
  model:EnableMouse(true); model:EnableMouseWheel(true)
  model:SetScript("OnMouseWheel", function(self, delta)
    zoom = math.max(0, math.min(0.9, zoom + delta * 0.1))
    if self.SetPortraitZoom then self:SetPortraitZoom(zoom) end
  end)
  local function dragUpdate(self)
    local x = GetCursorPosition()
    self:SetFacing(self.dragFacing + (x - self.dragX) / (80 * self:GetEffectiveScale()))
  end
  model:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" or not self.GetFacing then return end
    self.dragX = GetCursorPosition(); self.dragFacing = self:GetFacing() or 0
    self:SetScript("OnUpdate", dragUpdate)
  end)
  local function stopDrag(self) self:SetScript("OnUpdate", nil) end
  model:SetScript("OnMouseUp", stopDrag); model:SetScript("OnHide", stopDrag)
  return function()
    zoom = 0; if model.SetPortraitZoom then model:SetPortraitZoom(0) end
    if model.SetFacing then model:SetFacing(0) end
  end
end

-- Collapsible section band: a quiet head (ht8, no landscape) and the box below it that holds the rows.
-- Returns section = { header=, box=, chevron=, info=, title=, SetCollapsed(on) }; strip: the old landscape's number, unused
function UI.SectionBand(parent, label, strip, width, onToggle)
  width = width or UI.CONTENT_W
  local holder = CreateFrame("Button", nil, parent); holder:SetSize(width, 34)
  local chevron, title, info = UI.QuietHead(holder, label)
  local box = CreateFrame("Frame", nil, parent); box:SetWidth(width)
  local section = { header = holder, box = box, chevron = chevron, info = info, title = title }
  function section:SetCollapsed(on)
    if on then chevron:SetTexCoord(0.5, 1, 0, 1) else chevron:SetTexCoord(0, 0.5, 0, 1) end
  end
  holder:SetScript("OnClick", function() if onToggle then onToggle() end end)
  section:SetCollapsed(false)
  return section
end

-- Accent edge that shows while the mouse is over a button (HIGHLIGHT layer,
-- so it needs no OnEnter/OnLeave scripts and cannot get stuck).
function UI.HoverEdge(b)
  local a = FLT.Look.accent
  local ring = RoundRect(b, b, "HIGHLIGHT", 1, 4, 0, 1, 1, 1, 1, RING_TEX); ring:SetPlain(a[1], a[2], a[3], 0.8)
  return ring
end

-- Dark panel with a thin rounded line.
function UI.FramedPanel(f)
  -- flat background with the same rounded corners as the line
  local bg = UI.MarkBG(RoundRect(f, f, "BACKGROUND", 0, 7, 1, 0.045, 0.045, 0.055, 0.96))
  -- ht3 (user 30.10.: "alle Rahmen deutlich schlanker"): a 1 px line (Assets/window_ring) instead of the 1.5 px gold line
  RoundRect(f, f, "OVERLAY", 3, 8, 0, 0.50, 0.42, 0.30, 0.85, ASSET_ROOT .. "window_ring")
  return bg -- the background (6.2.14: the dungeon tracker sets its own opacity on it)
end
-- ht3 (user 30.10.): the side list, middle and right parts of a tab without a frame of their own; lineX: a quiet
-- upright line that far right of the column's right edge (the gap to the next column)
function UI.Column(f, lineX)
  if not lineX then return end
  local vl = f:CreateTexture(nil, "ARTWORK"); vl:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); vl:SetWidth(1)
  vl:SetPoint("TOPLEFT", f, "TOPRIGHT", lineX, 0); vl:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", lineX, 0)
  return vl
end
-- ht3 (user 30.10.): the tab's emblem and name at the top of its side list; returns the height it takes
function UI.NavHeader(nav, emblem, title)
  local e = nav:CreateTexture(nil, "ARTWORK"); e:SetSize(36, 36); e:SetPoint("TOPLEFT", 4, -4); FLT.SetTex(e, ASSET_ROOT .. emblem)
  local t = FLT.NewFS(nav, nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("LEFT", e, "RIGHT", 8, 0); t:SetText(title)
  t:SetTextColor(1, 0.84, 0.42); t:SetJustifyH("LEFT")
  local w = (nav:GetWidth() or 160) - 52
  if (t:GetStringWidth() or 0) > w then -- narrow lists (Talents): a little smaller
    local font, _, flags = t:GetFont(); if font then t:SetFont(font, 13, flags) end
  end
  t:SetWidth(w)
  return 54 -- ht5: no line under it (user 30.10.)
end
-- ht8 (user 30.10.: "die Liste links einheitlich"): one geometry for every side list. The list frame sits 12 from the
-- window's edge, its entries 4 inside it (16 from the edge), 156 wide; the line follows 16 after them; pages from 182.
-- Entries 27 high, every 32; a separator: a quiet line with the same gap above and below.
UI.NAV = { x = -6, w = 164, line = 12, entryX = 4, entryW = 156, entryH = 27, step = 32 }
function UI.SideNav(panel, top, emblem, title)
  local nav = CreateFrame("Frame", nil, panel); nav:SetPoint("TOPLEFT", UI.NAV.x, top); nav:SetSize(UI.NAV.w, 560)
  UI.Column(nav, UI.NAV.line)
  local y = -12
  if emblem then y = y - UI.NavHeader(nav, emblem, title) end
  return nav, y
end
-- the entries of a page (user 2026-12-28: "sidepanel first ... and next level tabs on top then another sidepanel if needed,
-- otherwise are too many columns"): UI.SideNav's list, or with the pages in a side menu (UI.NAV_TABS) tabs across the top, in as many
-- rows as they need. NavEntry and NavSeparator fill both; nav.Flow (the tabs only) places them again after a name, a count
-- (b.count) or what is shown changed. UI.NavBody: the frame of the page beside or below them
local TAB_H, TAB_GAP, TAB_PAD = 26, 4, 18
function UI.PageNav(panel, top, emblem, title)
  if not UI.NAV_TABS then return UI.SideNav(panel, top, emblem, title) end
  return UI.TabStrip(panel, top), 0
end
-- x, w: where the strip starts and how wide it is (default: the page's place beside the side menu)
function UI.TabStrip(panel, top, x, w)
  w = w or UI.PAGE_W
  local nav = CreateFrame("Frame", nil, panel); nav:SetPoint("TOPLEFT", x or UI.PAGE_X, top); nav:SetSize(w, TAB_H + 2)
  local line = nav:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(FLT.SkinC(0.36, 0.28, 0.16, 1)); line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
  nav.tabs = {}
  function nav.Flow()
    -- a little too long for one row: closer together
    local n, need = 0, 0
    for _, b in ipairs(nav.tabs) do
      if b.isLine then need = need + 13 elseif b:IsShown() then n = n + 1; need = need + b:ContentWidth() + TAB_GAP end
    end
    local pad = TAB_PAD
    if n > 0 and need + n * 8 <= w then pad = math.min(TAB_PAD, math.floor((w - need) / n)) end
    local x, y, sep = 0, 0, nil
    for _, b in ipairs(nav.tabs) do
      if b.isLine then b:Hide(); sep = x > 0 and b or nil
      elseif b:IsShown() then
        local bw = b:ContentWidth() + pad
        b.Pad(pad / 2)
        if x + (sep and 13 or 0) + bw > w then x, y, sep = 0, y + TAB_H + TAB_GAP, nil end
        if sep then sep:ClearAllPoints(); sep:SetPoint("TOPLEFT", x + 4, -y - 6); sep:Show(); x, sep = x + 13, nil end
        b:SetWidth(bw); b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y)
        x = x + bw + TAB_GAP
      end
    end
    nav:SetHeight(y + TAB_H + 2)
  end
  return nav
end
function UI.NavBody(panel, nav)
  local body = CreateFrame("Frame", nil, panel)
  if nav.tabs then body:SetPoint("TOPLEFT", nav, "BOTTOMLEFT", 0, 0) else body:SetPoint("TOPLEFT", UI.PAGE_X, -74) end
  body:SetPoint("BOTTOMRIGHT", -8, 4)
  return body
end
local function navTab(nav, label, icon)
  local b = UI.TabButton(nav, label, 60, TAB_H)
  local text, ic = b._label, nil
  do local font, _, flags = text:GetFont(); if font then text:SetFont(font, 12, flags) end end
  text:ClearAllPoints()
  if icon then
    ic = b:CreateTexture(nil, "ARTWORK"); ic:SetSize(16, 16); FLT.SetTex(ic, icon)
    if icon:find("^Interface\\Icons") then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    text:SetPoint("LEFT", ic, "RIGHT", 5, 0)
  end
  b.icon = ic
  function b.Pad(px) -- the room at both ends
    (ic or text):SetPoint("LEFT", px, 0)
    if b.count then b.count:SetPoint("RIGHT", -px, 0) end
  end
  function b:ContentWidth()
    local n = self.count and self.count:GetStringWidth() or 0
    return math.ceil((text:GetStringWidth() or 60) + (ic and 21 or 0) + (n > 0 and n + 6 or 0))
  end
  nav.tabs[#nav.tabs + 1] = b
  return b
end
-- the grey number at an entry's right end
function UI.NavCount(b)
  local fs = FLT.NewFS(b, nil, "OVERLAY", "GameFontDisableSmall"); fs:SetPoint("RIGHT", -5, 0)
  do local font, _, flags = fs:GetFont(); if font then fs:SetFont(font, 10, flags) end end
  b.count = fs
  return fs
end
-- an entry at y (top), returns it and the y of the next one
-- (every entry is kept in UI.navEntries: the addon's search lists the pages of the tabs' side lists, UI/Search.lua, 6.13.0-beta13.
-- An entry that is an action, not a page, sets b._noSearch.)
UI.navEntries = {}
function UI.NavEntry(nav, y, label, icon, h)
  local b = nav.tabs and navTab(nav, label, icon) or UI.NavButton(nav, label, UI.NAV.entryW, h or UI.NAV.entryH, icon)
  b._searchLabel = label
  UI.navEntries[#UI.navEntries + 1] = b
  if nav.tabs then nav.Flow(); return b, y end
  b:SetPoint("TOPLEFT", UI.NAV.entryX, y)
  return b, y - (h or UI.NAV.entryH) - (UI.NAV.step - UI.NAV.entryH)
end
-- a separator under the entry above y (y = the next entry's top as NavEntry returned it); returns the new y
function UI.NavSeparator(nav, y)
  if nav.tabs then
    local bar = nav:CreateTexture(nil, "ARTWORK"); bar:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); bar:SetSize(1, TAB_H - 12)
    bar.isLine = true; nav.tabs[#nav.tabs + 1] = bar
    return y
  end
  local sep = nav:CreateTexture(nil, "ARTWORK"); FLT.SetTex(sep, ASSET_ROOT .. "divider_ornate"); sep:SetHeight(12)
  sep:SetPoint("LEFT", nav, "TOPLEFT", 6, y - 3); sep:SetPoint("RIGHT", nav, "TOPLEFT", UI.NAV.entryX + UI.NAV.entryW - 2, y - 3)
  return y - 11
end
-- ht8: a quiet group head (dark plate, thin line, chevron, gold title, the count right) instead of the landscape band
function UI.QuietHead(holder, label)
  UI.MarkBG(RoundRect(holder, holder, "BACKGROUND", 0, 7, 1, 0.075, 0.068, 0.058, 0.96))
  RoundRect(holder, holder, "BORDER", 0, 8, 0, 0.42, 0.33, 0.20, 0.9, ASSET_ROOT .. "window_ring")
  local hov = RoundRect(holder, holder, "HIGHLIGHT", 0, 7, 1, 0.07, 0.06, 0.04, 1); for _, t in ipairs(hov.pieces) do t:SetBlendMode("ADD") end
  local chevron = holder:CreateTexture(nil, "OVERLAY"); chevron:SetSize(14, 14); chevron:SetPoint("LEFT", 14, 0)
  FLT.SetTex(chevron, ASSET_ROOT .. "chevron")
  local title = FLT.NewFS(holder, nil, "OVERLAY", "GameFontNormal"); title:SetPoint("LEFT", 38, 0); title:SetText(label or "")
  do local font, _, flags = title:GetFont(); if font then title:SetFont(font, 14, flags) end end
  title:SetTextColor(FLT.TextC(unpack(UI.GOLD)))
  local info = FLT.NewFS(holder, nil, "OVERLAY", "GameFontHighlightSmall"); info:SetPoint("RIGHT", -16, 0); info:SetJustifyH("RIGHT")
  info:SetTextColor(0.72, 0.70, 0.66)
  return chevron, title, info
end
-- ht8: a table row without a frame: a fine line under it and a faint hover; returns a stub with :SetBorder
function UI.QuietRow(row)
  local ln = row:CreateTexture(nil, "BORDER"); ln:SetColorTexture(FLT.SkinC(0.40, 0.32, 0.20, 0.35)); ln:SetHeight(1)
  ln:SetPoint("BOTTOMLEFT", 4, 0); ln:SetPoint("BOTTOMRIGHT", -4, 0)
  local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.06))
  return { SetBorder = function() end, SetFill = function() end, line = ln }
end

-- the window's outer line; a look may put a light along the top edge as well (topGlow). deco: a frame above the content; frame: the
-- window to frame. The main window and every popup use it. quiet (the trackers): darker, without the light.
-- Classic: the game's metal frame round the outside (quiet: its thin one). It also gives the window its shadow. Returns the line;
-- line.Paint() after the look's colours changed.
function UI.WindowFrame(deco, frame, quiet)
  local look = FLT.Look
  local metal = look.art and not quiet
  local ring = metal and { pieces = edgePieces(deco, frame, "OVERLAY", 0, ART.window, 32, 8, true) }
    or RoundRect(deco, frame, "OVERLAY", 0, 8, 0, 1, 1, 1, 1, RING_TEX)
  local bar = look.topGlow and not quiet and UI.GlowBar(deco, "OVERLAY", 3, look.accent, look.glow, 1) or nil
  if bar then bar:SetPoints("TOPLEFT", frame, "TOPLEFT", 14, 0, "TOPRIGHT", frame, "TOPRIGHT", -14, 0, 2) end
  function ring.Paint()
    if metal then return end
    local k = quiet and 0.55 or 1
    ring:SetPlain(look.rule[1] * k, look.rule[2] * k, look.rule[3] * k, 1)
    if bar then bar:SetColors(look.accent, look.glow, 1) end
  end
  ring.Paint()
  if not quiet then UI.Shadow(frame) end
  return ring
end
-- a line of light that runs out at both ends (the looks): from colour c1 to c2, strongest in the middle
function UI.GlowBar(owner, layer, sub, c1, c2, alpha)
  local g = {}
  local function tint(t, ca, a1, cb, a2)
    t:SetColorTexture(1, 1, 1, 1)
    if not (t.SetGradient and CreateColor and pcall(t.SetGradient, t, "HORIZONTAL", CreateColor(ca[1], ca[2], ca[3], a1), CreateColor(cb[1], cb[2], cb[3], a2))) then
      t:SetColorTexture(ca[1], ca[2], ca[3], (a1 + a2) / 2)
    end
  end
  g.left, g.right = owner:CreateTexture(nil, layer, nil, sub), owner:CreateTexture(nil, layer, nil, sub)
  function g:SetColors(a, b, al)
    local mid = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
    tint(self.left, a, 0, mid, al); tint(self.right, mid, al, b, 0)
  end
  g:SetColors(c1, c2, alpha)
  -- the two ends (a point and what it hangs on), the height
  function g:SetPoints(p1, r1, rp1, x1, y1, p2, r2, rp2, x2, y2, h)
    self.left:SetPoint(p1, r1, rp1, x1, y1); self.right:SetPoint(p2, r2, rp2, x2, y2)
    self.left:SetHeight(h); self.right:SetHeight(h)
    local w = math.max(2, ((r1:GetWidth() or 0) - math.abs(x1) - math.abs(x2)) / 2)
    self.left:SetWidth(w); self.right:SetWidth(w)
    return self
  end
  return g
end
-- a popup's background and frame, like the main window's (ht7, user 30.10.)
function UI.PopupPanel(f)
  if FLT.Look.art then
    local under = f:CreateTexture(nil, "BACKGROUND", nil, -7); under:SetAllPoints(); under:SetColorTexture(0, 0, 0, 1)
    UI.Stone(f, -6, 0)
  else UI.FramedPanel(f) end
  local deco = CreateFrame("Frame", nil, f); deco:SetAllPoints(f)
  deco:SetFrameLevel((f:GetFrameLevel() or 0) + 15)
  UI.WindowFrame(deco, f)
end
-- the left mouse button drags the window; key: its place is kept in OneForAllDB[key] (our own, not the game's layout cache)
function UI.Draggable(f, key)
  local pos = key and type(OneForAllDB) == "table" and OneForAllDB[key]
  if type(pos) == "table" and pos[1] then f:ClearAllPoints(); f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0) end
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if not key then return end
    if self.SetUserPlaced then self:SetUserPlaced(false) end
    local p1, _, p2, x, y = self:GetPoint()
    if type(OneForAllDB) == "table" and p1 then OneForAllDB[key] = { p1, p2, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
  end)
end

-- Left-aligned navigation button (plate skin, icon, label); b:SetActive(on).
-- a bar in the accent colour: side "LEFT" upright on the left edge, else along the bottom
function UI.GlowLine(owner, side, alpha)
  local look = FLT.Look
  local g = owner:CreateTexture(nil, "ARTWORK", nil, 2); g:SetColorTexture(look.accent[1], look.accent[2], look.accent[3], alpha or 0.85)
  if side == "LEFT" then
    local y = look.square and 0 or math.floor(2 + 3 * look.round)
    g:SetWidth(3); g:SetPoint("TOPLEFT", 0, -y); g:SetPoint("BOTTOMLEFT", 0, y)
  else g:SetHeight(2); g:SetPoint("BOTTOMLEFT"); g:SetPoint("BOTTOMRIGHT") end
  return g
end

-- header test (user 30.10.): side lists are lists, no buttons - no plate; the chosen entry gets a dark warm plate and
-- the gold glow on its left edge, hover lightens a little
local NAV_TEXT, NAV_TEXT_ON = { 0.90, 0.86, 0.78 }, { 1, 0.86, 0.45 }
function UI.NavButton(parent, text, w, h, icon)
  local b = CreateFrame("Button", nil, parent); b:SetSize(w, h)
  local sel = RoundRect(b, b, "BACKGROUND", 1, 6, 0, 0.21, 0.15, 0.08, 0.95)
  local hov = RoundRect(b, b, "HIGHLIGHT", 0, 6, 0, 0.07, 0.06, 0.04, 1)
  for _, t in ipairs(hov.pieces) do t:SetBlendMode("ADD") end
  local glow = UI.GlowLine(b, "LEFT", 0.85)
  local plate = {}
  function plate:SetActive(on) sel:SetShown(on and true or false); glow:SetShown(on and true or false) end
  plate:SetActive(false)
  local ic
  if icon then ic = b:CreateTexture(nil, "ARTWORK"); ic:SetSize(h - 9, h - 9); ic:SetPoint("LEFT", 7, 0); FLT.SetTex(ic, icon) end
  local label = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormal")
  do local font, _, flags = label:GetFont(); if font then label:SetFont(font, 12, flags) end end
  label:SetPoint("LEFT", icon and (h + 2) or 10, 0); label:SetJustifyH("LEFT"); label:SetText(text); label:SetTextColor(unpack(NAV_TEXT))
  -- a longer name (French / Spanish, beta42) gets a smaller font instead of running over the line on the right
  local avail = w - (icon and (h + 2) or 10) - 2
  for _, size in ipairs({ 11, 10 }) do
    if (label:GetStringWidth() or 0) <= avail then break end
    local font, _, flags = label:GetFont(); if font then label:SetFont(font, size, flags) end
  end
  b._label, b.icon = label, ic
  function b:SetActive(on)
    plate:SetActive(on)
    label:SetTextColor(unpack(on and NAV_TEXT_ON or NAV_TEXT))
  end
  return b
end

-- The game's own tooltip of an attribute (1-5) of the played character; false when it cannot be shown (its values are hidden now)
function UI.AttributeTip(owner, name, i)
  return PaperDollFrame_SetStatTooltip and PaperDollFrame_SetStatTooltip2 and PaperDollStatTooltip and pcall(function()
    local base, now, up, down = UnitStat("player", i)
    PaperDollFrame_SetStatTooltip(owner, name, base, now, up, down)
    PaperDollFrame_SetStatTooltip2(owner, name, i, now, "player")
    PaperDollStatTooltip(owner)
  end) or false
end

-- Rounded card for a row/tile with a gold hover ring; returns the card.
function UI.CardRow(b, fill, border)
  local card = Card(b, b, 4, border or {0.28, 0.25, 0.20, 0.90}, fill or {0.060, 0.062, 0.074, 0.97}, "BACKGROUND", 0)
  local hi = b:CreateTexture(nil, "HIGHLIGHT"); hi:SetPoint("TOPLEFT", 1, -1); hi:SetPoint("BOTTOMRIGHT", -1, 1); hi:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.07))
  UI.HoverEdge(b)
  -- selection: gold border + warm fill
  function card:SetSelected(on, nfill)
    if on then self:SetBorder(1, 0.80, 0.34, 1); self:SetFill(0.22, 0.155, 0.055, 0.98)
    else self:SetBorder(unpack(border or {0.28, 0.25, 0.20, 0.90})); self:SetFill(unpack(nfill or fill or {0.060, 0.062, 0.074, 0.97})) end
  end
  return card
end

-- Section title with the ornate divider below it.
function UI.SectionTitle(parent, text, x, y, right)
  local t = FLT.NewFS(parent, nil, "OVERLAY", "GameFontNormal"); t:SetPoint("TOPLEFT", x, y); t:SetText(text); t:SetTextColor(FLT.TextC(unpack(UI.GOLD)))
  do local font, _, flags = t:GetFont(); if font then t:SetFont(font, 14, flags) end end
  local dv = parent:CreateTexture(nil, "ARTWORK"); FLT.SetTex(dv, ASSET_ROOT .. "divider_ornate"); dv:SetHeight(14)
  -- ht5 (user 30.10.): the line right next to the word (like Classic Refined), same line, a little quieter
  dv:SetPoint("LEFT", t, "RIGHT", 12, -1); dv:SetPoint("RIGHT", parent, "RIGHT", right or -20, 0); dv:SetAlpha(0.65)
  t.divider = dv
  return t
end

-- Close button in the addon style (top right of popups); onClick defaults to
-- hiding the parent.
function UI.CloseButton(parent, onClick)
  local b = GoldButton(parent, "", 24, 20, ASSET_ROOT .. "icon_close", 11)
  if b.icon then b.icon:ClearAllPoints(); b.icon:SetSize(14, 14); b.icon:SetPoint("CENTER", 0, 0) end
  b:SetScript("OnMouseDown", nil); b:SetScript("OnMouseUp", nil)
  b:SetScript("OnClick", onClick or function() parent:Hide() end)
  b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(CLOSE or L["Close"]); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- Puts our plate look on a Blizzard UIPanelButtonTemplate button (kept where the
-- template is needed, e.g. secure buttons); its text stays its own.
function UI.SkinBlizzButton(b, h)
  if not b then return b end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do if type(b[k]) == "table" and b[k].SetAlpha then b[k]:SetAlpha(0) end end
  for _, fn in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
    local t = b[fn] and b[fn](b)
    if t and t.SetAlpha then t:SetAlpha(0) end
  end
  Plate(b, h or (b.GetHeight and b:GetHeight()) or 22)
  local fs = b.GetFontString and b:GetFontString()
  if fs and fs.SetTextColor then fs:SetTextColor(FLT.TextC(0.95, 0.82, 0.50)) end
  return b
end

-- Horizontal slider in the addon style: thin framed track with a gold fill up
-- to the knob, mouse wheel steps. onChange(value) runs on every change.
-- Returns the Slider (SetValue / GetValue as usual).
function UI.Slider(parent, w, minV, maxV, step, onChange)
  local s = CreateFrame("Slider", nil, parent)
  s:SetOrientation("HORIZONTAL"); s:SetSize(w, 18)
  s:SetMinMaxValues(minV, maxV); s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouse(true); s:EnableMouseWheel(true)
  local track = CreateFrame("Frame", nil, s); track:SetHeight(6)
  track:SetPoint("LEFT", 0, 0); track:SetPoint("RIGHT", 0, 0)
  Card(track, track, 3, {0.55, 0.42, 0.20, 0.95}, {0.04, 0.04, 0.05, 0.95}, "BACKGROUND", 0)
  local fill = makeTexture(track, "ARTWORK", 0.85, 0.64, 0.24, 0.75)
  fill:SetPoint("TOPLEFT", 1, -1); fill:SetPoint("BOTTOMLEFT", 1, 1); fill:SetWidth(1)
  local thumb = s:CreateTexture(nil, "OVERLAY"); thumb:SetSize(24, 24)
  thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  s:SetThumbTexture(thumb)
  local TW = 24 -- thumb width: the thumb's centre moves from TW/2 to width - TW/2
  local function update(v)
    local lo, hi = s:GetMinMaxValues()
    local f = (hi > lo) and ((v - lo) / (hi - lo)) or 0
    local tw = (s:GetWidth() or w)
    fill:SetWidth(math.max(1, TW / 2 + f * (tw - TW) - 1))
  end
  s:SetScript("OnValueChanged", function(self, v)
    local lo, hi = self:GetMinMaxValues()
    v = math.floor(v / step + 0.5) * step
    if v > hi - step / 2 then v = hi elseif v < lo + step / 2 then v = lo end
    update(v)
    if onChange then onChange(v) end
  end)
  s:SetScript("OnMouseWheel", function(self, d)
    local lo, hi = self:GetMinMaxValues()
    self:SetValue(math.max(lo, math.min(hi, (self:GetValue() or lo) + d * step)))
  end)
  s:HookScript("OnShow", function(self) update(self:GetValue() or minV) end)
  return s
end

-- colours of the recipe knowers (I / guild), shown with UI.Mark below
UI.KNOW_COLORS = { me = {0.92, 0.78, 0.35}, guild = {0.45, 0.85, 0.45} }

-- Status symbol instead of a plain coloured dot (6.2.3, user 10.11.: colour weakness): a white glyph from
-- Assets/know_marks (tools/art/know_marks.py) tinted in the state's colour, so the shape tells the state too.
-- m = UI.Mark(parent, size, kind, r, g, b); m:SetKind(kind); m:SetColor(r, g, b)
UI.MARK_CELL = { check = 0, guild = 1, person = 2, bag = 3, bank = 4, pencil = 5, bang = 6, ring = 7 }
UI.KNOW_MARKS = { me = "check", guild = "guild" }
function UI.Mark(parent, size, kind, r, g, b)
  local f = CreateFrame("Frame", nil, parent); f:SetSize(size, size)
  local t = f:CreateTexture(nil, "ARTWORK", nil, 2); t:SetAllPoints(); FLT.SetTex(t, ASSET_ROOT .. "know_marks")
  function f:SetKind(k) local c = UI.MARK_CELL[k] or 7; t:SetTexCoord(c / 8, (c + 1) / 8, 0, 1) end
  function f:SetColor(cr, cg, cb) t:SetVertexColor(FLT.SkinC(cr, cg, cb)) end
  f:SetKind(kind)
  if r then f:SetColor(r, g, b) end
  return f
end

-- Head of a page's right side (QoL; Dungeons and Hunter Pets since 31.10., user): masked icon, gold title, one grey
-- line, a search box at the top right with an X next to it. opts = { x = left edge, y = top, right = inset of the box
-- from the right edge, placeholder = text, onSearch = function(lowerText) }. The page content starts 60 below y.
-- h:Set(icon, title, line); h.box is the edit box (h.box:SetText("") clears the search).
function UI.PageHeader(parent, opts)
  local x, y = opts.x or 0, opts.y or 0
  local h = {}
  local icon = parent:CreateTexture(nil, "ARTWORK"); icon:SetSize(30, 30); icon:SetPoint("TOPLEFT", x + 16, y - 12)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if icon.AddMaskTexture and parent.CreateMaskTexture then
    local m = parent:CreateMaskTexture(); FLT.SetTex(m, ASSET_ROOT .. "talent_icon_mask2", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(icon); icon:AddMaskTexture(m)
  end
  local title = FLT.NewFS(parent, nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", x + 56, y - 12)
  title:SetTextColor(1, 0.82, 0.20)
  local sub = FLT.NewFS(parent, nil, "OVERLAY", "GameFontHighlightSmall"); sub:SetPoint("TOPLEFT", x + 56, y - 32)
  sub:SetTextColor(0.84, 0.81, 0.74)
  local box = FLT.SkinBlizz(CreateFrame("EditBox", nil, parent, "InputBoxTemplate"))
  box:SetSize(210, 20); box:SetPoint("TOPRIGHT", -(opts.right or 46), y - 18); box:SetAutoFocus(false)
  local ph = FLT.NewFS(box, nil, "OVERLAY", "GameFontDisableSmall"); ph:SetPoint("LEFT", 4, 0); ph:SetText(opts.placeholder or "Search...")
  -- X next to the box, not inside (user 22.10.)
  local clear = GoldButton(parent, "X", 20, 20, nil, 10); clear:SetPoint("LEFT", box, "RIGHT", 4, 0); clear:Hide()
  clear:SetScript("OnClick", function() box:SetText(""); box:ClearFocus() end)
  box:SetScript("OnTextChanged", function(self)
    local t = (self:GetText() or ""):lower(); ph:SetShown(t == ""); clear:SetShown(t ~= "")
    if opts.onSearch then opts.onSearch(t) end
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  h.icon, h.title, h.sub, h.box = icon, title, sub, box
  function h:Set(tex, text, line) FLT.SetTex(icon, tex); title:SetText(text or ""); sub:SetText(line or "") end
  return h
end

-- a left-aligned text; w: its width, color: { r, g, b }. NewLine: small, on one line
function UI.NewText(parent, font, w, color)
  local fs = FLT.NewFS(parent, nil, "OVERLAY", font or "GameFontHighlight")
  if w then fs:SetWidth(w) end
  fs:SetJustifyH("LEFT")
  if color then fs:SetTextColor(FLT.TextC(unpack(color))) end
  return fs
end
function UI.NewLine(parent, font, w, color)
  local fs = UI.NewText(parent, font or "GameFontHighlightSmall", w, color)
  fs:SetWordWrap(false)
  return fs
end
-- r, g, b of an item quality; other: { r, g, b } while it is not known
function UI.QualityColor(q, other)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
  return unpack(other)
end
-- the tooltip of an item's button (self.item)
function UI.ItemTip(self)
  if not self.item then return end
  UI.TipAtMouse(self)
  if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.item) else GameTooltip:SetHyperlink("item:" .. self.item) end
  GameTooltip:Show()
end

-- a page with a list on the left (LIST_W wide) and one entry on the right: the list and its child, the text of an empty
-- list, the entry's child, LIST_W (Dungeons & Raids > History and Roster)
function UI.ListDetail(pane)
  local LIST_W = 236
  local lsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate"))
  lsf:SetPoint("TOPLEFT", 8, -60); lsf:SetPoint("BOTTOMLEFT", 8, 6); lsf:SetWidth(LIST_W); UI.PlaceScrollBar(lsf)
  local lchild = CreateFrame("Frame", nil, lsf); lchild:SetSize(LIST_W, 1); lsf:SetScrollChild(lchild)
  local empty = FLT.NewFS(pane, nil, "OVERLAY", "GameFontDisable"); empty:SetPoint("TOPLEFT", 20, -80); empty:SetWidth(LIST_W - 20)
  empty:SetJustifyH("LEFT")
  local vl = pane:CreateTexture(nil, "ARTWORK"); vl:SetColorTexture(FLT.SkinC(0.50, 0.38, 0.19, 0.55)); vl:SetWidth(1)
  vl:SetPoint("TOPLEFT", LIST_W + 26, -60); vl:SetPoint("BOTTOMLEFT", LIST_W + 26, 6)
  local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate"))
  dsf:SetPoint("TOPLEFT", LIST_W + 36, -60); dsf:SetPoint("BOTTOMRIGHT", -24, 6); UI.PlaceScrollBar(dsf)
  local dchild = CreateFrame("Frame", nil, dsf); dchild:SetSize(400, 1); dsf:SetScrollChild(dchild)
  dsf:SetScript("OnSizeChanged", function(_, w) dchild:SetWidth(math.max(300, w or 400)) end)
  return lsf, lchild, empty, dchild, LIST_W
end
-- a box with a number: label above, value, note bottom right
function UI.StatCard(parent, h)
  local c = CreateFrame("Frame", nil, parent); c:SetHeight(h)
  UI.Card(c, c, 4, { 0.28, 0.25, 0.20, 0.90 }, { 0.060, 0.062, 0.074, 0.97 }, "BACKGROUND", 0)
  local function text(font) return FLT.NewFS(c, nil, "OVERLAY", font) end
  c.label = text("GameFontDisableSmall"); c.label:SetPoint("TOPLEFT", 10, -7)
  c.value = text("GameFontHighlightLarge"); c.value:SetPoint("TOPLEFT", 10, -22)
  c.note = text("GameFontDisableSmall"); c.note:SetPoint("BOTTOMRIGHT", -10, 8)
  return c
end

-- a dialog above the middle of the screen: movable, close button, title in gold (f.title), Esc closes it
function UI.Popup(name, w, h)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(w, h); f:SetPoint("CENTER", 0, 80); f:SetFrameStrata("FULLSCREEN_DIALOG")
  UI.Draggable(f)
  UI.PopupPanel(f)
  UI.CloseButton(f):SetPoint("TOPRIGHT", -12, -12)
  f.title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOP", 0, -20)
  f.title:SetTextColor(FLT.TextC(1, 0.82, 0.20))
  if UISpecialFrames then table.insert(UISpecialFrames, name) end
  return f
end

-- Small confirmation popup: UI.Confirm(text, onYes[, yesLabel[, secureMacro]]).
-- With secureMacro the Yes button runs that macro (e.g. "/reload", which an
-- addon may not call directly) through a secure button; onYes runs first.
local confirmFrame
-- altLabel / onAlt: an optional third button between Yes and Cancel (6.2.10: "Clear list" / "Keep and add" / Cancel)
-- checks (6.14.0-beta26): { { label, ticked }, ... } - ticks under the text; onYes then gets { [i] = true / false }
function UI.Confirm(text, onYes, yesLabel, secureMacro, altLabel, onAlt, checks)
  if not confirmFrame then
    local f = CreateFrame("Frame", "OneForAllConfirm", UIParent)
    f:SetSize(380, 130); f:SetPoint("CENTER", 0, 80); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true); f:SetToplevel(true)
    UI.PopupPanel(f)
    f.text = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); f.text:SetPoint("TOP", 0, -24); f.text:SetWidth(330); f.text:SetJustifyH("CENTER")
    f.yes = GoldButton(f, L["Yes"], 110, 26, nil, 13); f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -8, 18)
    f.no = GoldButton(f, L["Cancel"], 110, 26, nil, 13); f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 8, 18)
    f.no:SetScript("OnClick", function() f:Hide() end)
    -- the secure twin of the Yes button is made on first use (out of combat)
    f:SetScript("OnHide", function()
      if f.secureYes and not (InCombatLockdown and InCombatLockdown()) then f.secureYes:Hide(); f.yes:SetAlpha(1) end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllConfirm") end
    confirmFrame = f
  end
  local f = confirmFrame
  f.text:SetText(text); f.yes:SetLabel(yesLabel or L["Yes"])
  if altLabel and not f.alt then f.alt = GoldButton(f, "", 110, 26, nil, 13); f.alt:SetPoint("BOTTOM", 0, 18) end
  f.yes:ClearAllPoints(); f.no:ClearAllPoints()
  if altLabel then
    f:SetWidth(400)
    f.alt:SetLabel(altLabel); f.alt:Show()
    f.alt:SetScript("OnClick", function() f:Hide(); if onAlt then onAlt() end end)
    f.yes:SetPoint("RIGHT", f.alt, "LEFT", -8, 0); f.no:SetPoint("LEFT", f.alt, "RIGHT", 8, 0)
  else
    f:SetWidth(380)
    if f.alt then f.alt:Hide() end
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -8, 18); f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 8, 18)
  end
  f.checks = f.checks or {}
  for _, cb in ipairs(f.checks) do cb:Hide() end
  local nChecks = type(checks) == "table" and #checks or 0
  for i = 1, nChecks do
    local cb = f.checks[i]
    if not cb then
      cb = FLT.SkinBlizz(CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")); cb:SetSize(22, 22)
      cb.label = FLT.NewFS(cb, nil, "OVERLAY", "GameFontHighlight"); cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
      f.checks[i] = cb
    end
    cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 30, -6 - (i - 1) * 24)
    cb.label:SetText(checks[i][1]); cb:SetChecked(checks[i][2] and true or false); cb:Show()
  end
  f:SetHeight(math.max(120, (f.text:GetStringHeight() or 14) + 84 + (nChecks > 0 and (nChecks * 24 + 6) or 0)))
  -- above other windows of the same layer (6.5.0-beta18, user 29.11.: over the weights editor its boxes showed through the question)
  if not (InCombatLockdown and InCombatLockdown()) and f.Raise then f:Raise() end
  f.yes:SetScript("OnClick", function()
    local ticked
    if nChecks > 0 then ticked = {}; for i = 1, nChecks do ticked[i] = f.checks[i]:GetChecked() and true or false end end
    f:Hide(); if onYes then onYes(ticked) end
  end)
  local combat = InCombatLockdown and InCombatLockdown()
  if secureMacro and not combat and not f.secureYes then
    local sy = CreateFrame("Button", "OneForAllConfirmSecure", f, "SecureActionButtonTemplate")
    -- on the parent at the "Yes" spot, not anchored to the button (6.1.5: the live client does not let a secure
    -- button hang on a normal one - "Cannot anchor protected frames to regions")
    sy:SetSize(110, 26); sy:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -8, 18); sy:SetFrameLevel(f.yes:GetFrameLevel() + 5)
    sy:RegisterForClicks("AnyUp", "AnyDown")
    sy:SetAttribute("type", "macro")
    UI.Plate(sy, 26)
    sy.label = FLT.NewFS(sy, nil, "OVERLAY", "GameFontNormal"); sy.label:SetPoint("CENTER")
    do local font, _, flags = sy.label:GetFont(); if font then sy.label:SetFont(font, 13, flags) end end
    sy.label:SetTextColor(FLT.TextC(0.95, 0.82, 0.50))
    sy:Hide()
    f.secureYes = sy
  end
  local sy = f.secureYes
  if sy then
    if combat then
      if sy:IsShown() then return end -- cannot swap the secure button in combat
    elseif secureMacro then
      sy:SetAttribute("macrotext", secureMacro)
      sy.label:SetText(yesLabel or L["Yes"])
      sy:SetScript("PreClick", function() if onYes then onYes() end end)
      sy:Show(); f.yes:SetAlpha(0)
    else
      sy:Hide(); f.yes:SetAlpha(1)
    end
  end
  f:Show()
end

-- Bug report window: where to report (Discord #bug-reports) in a box that can be copied (WoW cannot open a
-- browser), version / class / level and the last caught errors (OneForAllDB.errors, see FLT.SafeCall) to paste along.
-- GitHub issues are switched off (user 07.11.2026); CurseForge comments too (user 07.11.2026), so Discord only.
UI.DISCORD_URL = "https://discord.gg/bQhjSpdA3S" -- the invite does not expire (user 24.10.)
local bugFrame
-- read-only box: typing puts the text back, a click selects it all
local function copyBox(parent, w, h, multi)
  local box
  if multi then
    local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate"))
    sf:SetSize(w, h)
    box = CreateFrame("EditBox", nil, sf); box:SetMultiLine(true); box:SetWidth(w - 4)
    sf:SetScrollChild(box)
    local bg = makeTexture(sf, "BACKGROUND", 0.02, 0.02, 0.03, 0.85); bg:SetPoint("TOPLEFT", -4, 4); bg:SetPoint("BOTTOMRIGHT", 4, -4)
    box.holder = sf
  else
    box = FLT.SkinBlizz(CreateFrame("EditBox", nil, parent, "InputBoxTemplate")); box:SetSize(w, h)
    box.holder = box
  end
  box:SetAutoFocus(false); box:SetFontObject(UI.OwnFont("GameFontHighlightSmall"))
  box:SetScript("OnTextChanged", function(b, user) if user then b:SetText(b.value or ""); b:HighlightText() end end)
  box:SetScript("OnEditFocusGained", function(b) b:HighlightText() end)
  box:SetScript("OnMouseUp", function(b) b:SetFocus(); b:HighlightText() end)
  box:SetScript("OnEscapePressed", function() parent:Hide() end)
  function box:SetValue(t) self.value = t; self:SetText(t); self:SetCursorPosition(0) end
  return box
end
function UI.ShowBugReport()
  if not bugFrame then
    local f = UI.Popup("OneForAllBugReport", 440, 302)
    f.title:SetText(L["Report a bug or idea"])
    local text = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); text:SetPoint("TOP", 0, -44); text:SetWidth(390)
    text:SetJustifyH("CENTER")
    text:SetText(L["Copy the link (Ctrl+C) and open it in your browser: a post in #bug-reports or #suggestions on our Discord. A screenshot helps a lot."])
    local function label(t, y)
      local l = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalSmall"); l:SetPoint("TOPLEFT", 28, y); l:SetText(t); l:SetTextColor(FLT.TextC(0.90, 0.74, 0.42))
    end
    label("Discord", -80)
    f.dc = copyBox(f, 300, 20); f.dc:SetPoint("TOPLEFT", 112, -76)
    label(L["Please add"], -110)
    f.err = copyBox(f, 384, 116, true); f.err.holder:SetPoint("TOPLEFT", 28, -128)
    local ok = GoldButton(f, L["Close"], 110, 26, nil, 13); ok:SetPoint("BOTTOM", 0, 16)
    ok:SetScript("OnClick", function() f:Hide() end)
    bugFrame = f
  end
  local f = bugFrame
  local ver
  if C_AddOns and C_AddOns.GetAddOnMetadata then ver = C_AddOns.GetAddOnMetadata(ADDON, "Version")
  elseif GetAddOnMetadata then ver = GetAddOnMetadata(ADDON, "Version") end
  local class = UnitClass and UnitClass("player")
  local level = UnitLevel and UnitLevel("player")
  local lines = { string.format("Essentials Forever %s | %s | Level %s | %s", tostring(ver or "?"), tostring(class or "?"),
    tostring(level or "?"), GetLocale and GetLocale() or "?") }
  local errs = type(OneForAllDB) == "table" and OneForAllDB.errors
  if type(errs) == "table" and #errs > 0 then
    lines[#lines + 1] = L["Last caught errors:"]
    for i = 1, math.min(5, #errs) do lines[#lines + 1] = tostring(errs[i]) end
  else
    lines[#lines + 1] = L["No errors caught."]
  end
  f.dc:SetValue(UI.DISCORD_URL)
  f.err:SetValue(table.concat(lines, "\n"))
  f:Show()
  f.dc:SetFocus(); f.dc:HighlightText()
end

-- Support and community (title bar heart; 5.7.3: the Discord invite alone): the Ko-fi and the Discord link to copy, built on first use
local discordFrame
function UI.ShowDiscord()
  if not discordFrame then
    local f = UI.Popup("OneForAllDiscord", 500, 184)
    f.title:SetWidth(420); f.title:SetWordWrap(false); f.title:SetText(L["Community and support"])
    -- one block per link: its name in gold, a line of text, the link to copy
    local function block(y, name, line)
      local h = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormal"); h:SetPoint("TOPLEFT", 30, y); h:SetText(name)
      h:SetTextColor(FLT.TextC(1, 0.82, 0.20))
      local t = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); t:SetPoint("TOPLEFT", 30, y - 17); t:SetWidth(440)
      t:SetJustifyH("LEFT"); t:SetText(line)
      local box = copyBox(f, 434, 20); box:SetPoint("TOPLEFT", 36, y - 34)
      return box
    end
    f.link = block(-56, "Discord", L["News, questions, bug reports and ideas."])
    local hint = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("BOTTOMLEFT", 30, 22)
    hint:SetText(L["Copy a link (Ctrl+C) and open it in your browser."])
    local ok = GoldButton(f, L["Close"], 110, 26, nil, 13); ok:SetPoint("BOTTOMRIGHT", -28, 16)
    ok:SetScript("OnClick", function() f:Hide() end)
    discordFrame = f
  end
  discordFrame.link:SetValue(UI.DISCORD_URL)
  discordFrame:Show()
end

-- TSM shopping search (6.4.0-beta1): TSM has no shopping list API, so the list is shown as one TSM search to copy
-- ("Name/exact/x20;Name/exact/x5") - pasted into the search bar of TSM's Browse tab it finds them all
local tsmFrame
function UI.ShowTSMSearch(text, listName)
  if not tsmFrame then
    local f = UI.Popup("OneForAllTSMSearch", 440, 250)
    local tx = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); tx:SetPoint("TOP", 0, -46); tx:SetWidth(390)
    tx:SetJustifyH("CENTER")
    tx:SetText(L["Copy the search (Ctrl+C), then at the auction house open TSM's Browse tab, paste it into the search bar and press Enter."])
    f.box = copyBox(f, 384, 96, true); f.box.holder:SetPoint("TOPLEFT", 28, -92)
    local ok = GoldButton(f, L["Close"], 110, 26, nil, 13); ok:SetPoint("BOTTOM", 0, 16)
    ok:SetScript("OnClick", function() f:Hide() end)
    tsmFrame = f
  end
  tsmFrame.title:SetText(listName and (L["TSM shopping search"] .. ": " .. listName) or L["TSM shopping search"])
  tsmFrame.box:SetValue(text or "")
  tsmFrame:Show()
  tsmFrame.box:SetFocus(); tsmFrame.box:HighlightText()
  return true
end

-- A text window to copy out of (onOK nil: read only) or to paste into (onOK(text) returns an error text or nil to close),
-- e.g. Pawn scales in the custom weights editor (6.5.0-beta17)
local textFrame
function UI.ShowTextBox(title, hint, text, onOK, okLabel)
  if not textFrame then
    local f = UI.Popup("OneForAllTextBox", 460, 270)
    f:SetToplevel(true)
    f.hint = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.hint:SetPoint("TOP", 0, -46); f.hint:SetWidth(410)
    f.hint:SetJustifyH("CENTER")
    f.box = copyBox(f, 404, 104, true); f.box.holder:SetPoint("TOPLEFT", 28, -82)
    f.msg = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.msg:SetPoint("BOTTOMLEFT", 28, 50); f.msg:SetWidth(404)
    f.msg:SetJustifyH("LEFT")
    f.ok = GoldButton(f, L["Import"], 120, 26, nil, 13); f.ok:SetPoint("BOTTOMRIGHT", -24, 16)
    f.cancel = GoldButton(f, L["Close"], 110, 26, nil, 13); f.cancel:SetPoint("BOTTOMLEFT", 24, 16)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    textFrame = f
  end
  local f = textFrame
  f.title:SetText(title or ""); f.hint:SetText(hint or ""); f.msg:SetText("")
  if onOK then
    -- typing allowed (copyBox puts its text back on every change)
    f.box:SetScript("OnTextChanged", nil); f.box.value = nil; f.box:SetText(text or "")
    f.ok:SetLabel(okLabel or L["Import"]); f.ok:Show()
    f.ok:SetScript("OnClick", function()
      local err = onOK(f.box:GetText() or "")
      if err then f.msg:SetText("|cffff6040" .. err .. "|r") else f:Hide() end
    end)
  else
    f.box:SetScript("OnTextChanged", function(b, user) if user then b:SetText(b.value or ""); b:HighlightText() end end)
    f.box:SetValue(text or ""); f.ok:Hide()
  end
  f:Show(); f:Raise(); f.box:SetFocus(); if not onOK then f.box:HighlightText() end
  return f
end

-- Shared drop-down list (one at a time); a click outside closes it.
-- options = { {key=, label=[, checked=][, remove=][, header=]}, ... }; the current one (or every o.checked) gets a check mark.
-- width: list width (default: the owner's width).
local ddMenu, ddCatcher
function UI.OpenDropDown(owner, options, current, onPick, width)
  if not ddMenu then
    ddCatcher = CreateFrame("Button", nil, UIParent); ddCatcher:SetAllPoints(UIParent)
    ddCatcher:SetFrameStrata("FULLSCREEN_DIALOG"); ddCatcher:SetFrameLevel(1)
    ddCatcher:RegisterForClicks("AnyUp"); ddCatcher:Hide()
    ddMenu = CreateFrame("Frame", nil, UIParent); ddMenu:SetFrameStrata("FULLSCREEN_DIALOG"); ddMenu:SetFrameLevel(20)
    ddMenu:EnableMouse(true); ddMenu:Hide()
    UI.FramedPanel(ddMenu)
    ddMenu.rows = {}
    ddCatcher:SetScript("OnClick", function() ddMenu:Hide() end)
    ddMenu:SetScript("OnHide", function() ddCatcher:Hide() end)
  end
  if ddMenu:IsShown() and ddMenu.owner == owner then ddMenu:Hide(); return end
  local w = width or owner:GetWidth() or 170
  -- options.max: a long list shows that many at a time; the wheel or a click on its last line goes on
  local all, max, first = options, options.max, 0
  local function page()
    options = all
    if max and #all > max then
      options = {}
      for i = 1, max do options[i] = all[first + i] end
      local left = #all - first - max
      options[max + 1] = { label = "|cff66ccff" .. (left > 0 and string.format(L["+%d more"], left) or L["Back to the top"]) .. "|r", checked = false,
        go = function() first = left > 0 and math.min(first + max, #all - max) or 0; page() end }
    end
    for _, r in ipairs(ddMenu.rows) do r:Hide() end
    for i, o in ipairs(options) do
      local r = ddMenu.rows[i]
      if not r then
        r = CreateFrame("Button", nil, ddMenu); r:SetHeight(22)
        local hi = r:CreateTexture(nil, "HIGHLIGHT"); hi:SetAllPoints(); hi:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.18))
        r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.text:SetPoint("LEFT", 22, 0)
        r.check = r:CreateTexture(nil, "OVERLAY"); r.check:SetSize(14, 14); r.check:SetPoint("LEFT", 5, 0)
        r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); FLT.SkinBlizz(r)
        -- o.remove: a red cross on the right - a click on this entry deletes it (user 31.10.)
        r.del = r:CreateTexture(nil, "OVERLAY"); r.del:SetSize(14, 14); r.del:SetPoint("RIGHT", -6, 0)
        r.del:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
        ddMenu.rows[i] = r
      end
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22)
      r.text:SetText(o.label)
      -- o.header: a gold heading, not clickable (Gear Planner filter "Armor type", 6.2.3)
      r:SetEnabled(not o.header); r.text:ClearAllPoints(); r.text:SetPoint("LEFT", o.header and 6 or 22, 0)
      -- the menu grows with its longest entry (6.1.0, user 03.11.: long buff names ran over the edge)
      local need = (r.text:GetStringWidth() or 0) + 22 + (o.remove and 24 or 10) + 8
      if need > w then w = math.ceil(need) end
      local sel = not o.header and o.key == current
      if o.checked ~= nil then sel = o.checked end -- several picks at once (Gear Planner sources, user 31.10.)
      r.check:SetShown(sel); r.del:SetShown(o.remove and true or false)
      if o.header then r.text:SetTextColor(FLT.TextC(0.90, 0.66, 0.22))
      elseif sel then r.text:SetTextColor(FLT.TextC(1, 0.82, 0.2)) else r.text:SetTextColor(0.92, 0.90, 0.84) end
      r:SetScript("OnClick", function() if o.go then o.go() return end ddMenu:Hide(); onPick(o.key) end)
      r:Show()
    end
    for i = 1, #options do ddMenu.rows[i]:SetWidth(w - 8) end
    ddMenu:SetSize(w, #options * 22 + 8)
  end
  page()
  local scrolls = max ~= nil and #all > max
  ddMenu:EnableMouseWheel(scrolls)
  ddMenu:SetScript("OnMouseWheel", scrolls and function(_, d) first = math.max(0, math.min(#all - max, first - d * 3)); page() end or nil)
  ddMenu:ClearAllPoints(); ddMenu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
  ddMenu.owner = owner
  ddCatcher:Show(); ddMenu:Show()
end
function UI.CloseDropDown() if ddMenu then ddMenu:Hide() end end

-- Cascading menu (6.2.10, user 16.11.: Gear Planner filter - "Armor type" / "Weapon type" open a list to the right, "Two-Hand"
-- toggles all two-handers and opens its own list on mouseover). build() returns the items, built again after each click
-- so the checks stay right: { key, label, checked (nil = no box), part (some of the children checked), children = {...} }.
-- onPick(key) runs for a click on an item with a key; the menus stay open (a click outside closes them).
local cascade = { menus = {}, path = {} }
local function cascadeMenu(level)
  local m = cascade.menus[level]
  if m then return m end
  m = CreateFrame("Frame", nil, UIParent); m:SetFrameStrata("FULLSCREEN_DIALOG"); m:SetFrameLevel(20 + level * 5)
  m:EnableMouse(true); m:Hide(); UI.FramedPanel(m); m.rows = {}; m.level = level
  if m.SetClampedToScreen then m:SetClampedToScreen(true) end -- (opened from the info bar at the screen's edge, 6.9.0-beta10)
  cascade.menus[level] = m
  return m
end
local function cascadeClose(from)
  for l = from, #cascade.menus do cascade.menus[l]:Hide(); cascade.path[l] = nil end
end
local cascadeShow
local function cascadeRow(m, i)
  local r = m.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, m); r:SetHeight(22)
  local hi = r:CreateTexture(nil, "HIGHLIGHT"); hi:SetAllPoints(); hi:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.18))
  r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.text:SetPoint("LEFT", 22, 0)
  r.check = r:CreateTexture(nil, "OVERLAY"); r.check:SetSize(14, 14); r.check:SetPoint("LEFT", 5, 0)
  r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); FLT.SkinBlizz(r)
  r.arrow = r:CreateTexture(nil, "OVERLAY"); r.arrow:SetSize(12, 12); r.arrow:SetPoint("RIGHT", -6, 0)
  r.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  r:SetScript("OnEnter", function(self)
    if self.item and self.item.children then cascade.path[m.level] = self.index; cascadeShow(m.level + 1, self.item.children, self)
    else cascadeClose(m.level + 1) end
  end)
  r:SetScript("OnClick", function(self)
    local it = self.item
    if not (it and it.key) then return end
    cascade.onPick(it.key)
    -- built again: the same path stays open with the new checks
    local open, path = 0, {}
    for l, menu in ipairs(cascade.menus) do if menu:IsShown() then open = l; path[l] = cascade.path[l] end end
    local items = cascade.build()
    for level = 1, open do
      if not items then break end
      local anchor = level == 1 and cascade.owner or (cascade.menus[level - 1].rows[path[level - 1]])
      cascadeShow(level, items, anchor)
      cascade.path[level] = path[level]
      items = path[level] and items[path[level]] and items[path[level]].children
    end
  end)
  m.rows[i] = r
  return r
end
cascadeShow = function(level, items, anchor)
  local m = cascadeMenu(level)
  cascadeClose(level + 1)
  local w = cascade.width or 170
  for _, r in ipairs(m.rows) do r:Hide() end
  for i, it in ipairs(items) do
    local r = cascadeRow(m, i)
    r.item, r.index = it, i
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22)
    r.text:SetText(it.label)
    local need = (r.text:GetStringWidth() or 0) + 22 + (it.children and 24 or 10) + 8
    if need > w then w = math.ceil(need) end
    r.check:SetShown(it.checked or it.part or false)
    r.check:SetAlpha(it.checked and 1 or 0.35) -- a faint check: only some of the types below are on
    r.arrow:SetShown(it.children and true or false)
    r.text:SetTextColor(it.checked and 1 or 0.92, it.checked and 0.82 or 0.90, it.checked and 0.2 or 0.84)
    r:Show()
  end
  for i = 1, #items do m.rows[i]:SetWidth(w - 8) end
  m:SetSize(w, #items * 22 + 8)
  m:ClearAllPoints()
  if level == 1 then m:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
  else m:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 4) end
  m.anchor = anchor
  m:Show()
end
function UI.OpenCascadeMenu(owner, build, onPick, width)
  if not cascade.catcher then
    local c = CreateFrame("Button", nil, UIParent); c:SetAllPoints(UIParent)
    c:SetFrameStrata("FULLSCREEN_DIALOG"); c:SetFrameLevel(1); c:RegisterForClicks("AnyUp"); c:Hide()
    c:SetScript("OnClick", function() cascadeClose(1); c:Hide() end)
    cascade.catcher = c
  end
  if cascade.menus[1] and cascade.menus[1]:IsShown() and cascade.owner == owner then cascadeClose(1); cascade.catcher:Hide(); return end
  if ddMenu then ddMenu:Hide() end
  cascade.owner, cascade.build, cascade.onPick, cascade.width = owner, build, onPick, width
  cascade.catcher:Show()
  cascadeShow(1, build(), owner)
end
function UI.CloseCascadeMenu() cascadeClose(1); if cascade.catcher then cascade.catcher:Hide() end end
function UI.DropDownShown() return ddMenu ~= nil and ddMenu:IsShown() end

UI.GoldButton = GoldButton
UI.RoundRect = RoundRect
UI.Card = Card
UI.OrnateFrame = OrnateFrame
UI.makeTexture = makeTexture

-- Panel registry ------------------------------------------------------------
-- spec = { key=, label=, order=, tabWidth=, create=function(parent) return frame end, combatLock=true (settings pages) }
-- A panel may define panel:Refresh(), which runs whenever the window refreshes.
UI.panels = {}
function UI.RegisterPanel(spec)
  UI.panels[#UI.panels + 1] = spec
  table.sort(UI.panels, function(a, b) return (a.order or 99) < (b.order or 99) end)
end
