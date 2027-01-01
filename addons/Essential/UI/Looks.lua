-- Essential: the looks of the addon's windows (user 2026-12-24). Chosen in Settings > Appearance (UI/Appearance.lua) or with /ess look;
-- changes with a /reload. Every look can have the player's own colours (2026-12-25: "different colors for each mode").
--   ember   warm charcoal, square corners, thin bronze lines, a blue glow under the head, the menu on the left; close to EllesmereUI's
--           options window. Drawn here from plain colours (none of its files); its font and accent colour are asked from EllesmereUI
--           itself while it runs, so both follow what is set there
--   grove   forest green, very round, leaf-coloured accents, a treeline along the bottom, the menu as a card, on the right at first
--   onyx    black and white with crimson, cut corners, the menu a slim rail of icons
--   classic the game's own windows: stone, the metal frame, red buttons, gold text - drawn with the game's own pictures (look.art)
-- How: the pages draw with FLT.SkinC, FLT.TextC, FLT.NewFS, FLT.SetTex and the parts of Widgets.lua, in golds and warm greys. Those
-- ask FLT.Look (always set) and turn them into the look's colours.
local ADDON, FLT = ...

local Looks = { list = {}, WHITE = "Interface\\Buttons\\WHITE8X8" }
FLT.Looks = Looks
Looks.ORDER = { "ember", "grove", "onyx", "classic" } -- (aurora went 2026-12-31, user: "is the only one different and is a pain")
Looks.NAMES = { ember = "Ember", grove = "Grove", onyx = "Onyx", classic = "Classic" }
Looks.DEFAULT = "ember"
local OLD_KEYS = { ellesmere = "ember", aurora = "ember" } -- (ember's name on the first day; aurora is gone)

local max, min = math.max, math.min
-- hue in degrees (nil for grey), how colourful (0 - 1), brightness
local function hsv(r, g, b)
  local hi, lo = max(r, g, b), min(r, g, b)
  local d = hi - lo
  if d <= 0 then return nil, 0, hi end
  local h
  if hi == r then h = ((g - b) / d) % 6 elseif hi == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
  return h * 60, d / hi, hi
end
local function readable(r, g, b)
  if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return false end
  return not (issecretvalue and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b)))
end

-- a fill or line (written in golds and greys) in the colours of look. Only its greys and golds change: item, class and status colours stay
local function fill(look, r, g, b)
  local h, s, v = hsv(r, g, b)
  if v <= 0.17 and v - min(r, g, b) < 0.06 then -- backgrounds
    local t = look.back
    return t[1] * v, t[2] * v, t[3] * v
  end
  if not h or h < 28 or h > 56 or (s < 0.24) then return r, g, b end
  if v <= 0.17 then local t = look.head; return t[1], t[2], t[3] end           -- the heads of folding lists
  if v <= 0.24 then local t = look.picked; return t[1], t[2], t[3] end         -- the chosen row
  if v <= 0.62 then                                                            -- lines: boxes (pale), rules (gold)
    local t = (s < 0.36) and look.edge or look.rule
    local k = v / 0.5
    return min(1, t[1] * k), min(1, t[2] * k), min(1, t[3] * k)
  end
  if s < 0.30 or h < 35 then return r, g, b end -- (orange: legendary items, warnings)
  local t = look.accent
  return t[1], t[2], t[3]
end
-- a text colour; big: a title
local function ink(look, r, g, b, big)
  local h, s, v = hsv(r, g, b)
  if h and h >= 36 and h <= 54 and s >= 0.30 and v >= 0.70 then
    local t = big and look.title or s >= 0.60 and (look.ink or look.accent) or look.soft
    return t[1], t[2], t[3]
  end
  if v >= 0.45 and s < 0.22 then local t = look.white; return t[1] * v, t[2] * v, t[3] * v end -- white and grey text
  return r, g, b
end

-- the art made in gold: drawn grey and tinted
local GOLD_ART = {}
for name in ([[divider_plain chevron icon_back icon_map icon_close icon_bug icon_heart icon_filter icon_share icon_plugin icon_key
  icon_star grip_resize grip_height ring_gold ring_plain window_ring frame_boss2 frame_badge eye sort_arrows
  emblem_armory emblem_books emblem_dungeons emblem_pets emblem_professions emblem_qol emblem_raids emblem_talents]]):gmatch("%S+") do GOLD_ART[name] = true end
local ART_KEEP = { icon_star = true, window_ring = true } -- (their users colour them)
function Looks.Art(tex, name)
  local look = FLT.Look
  if GOLD_ART[name] and not ART_KEEP[name] then
    tex._lookArt = true
    if tex.SetDesaturated then tex:SetDesaturated(true) end
    local c = name == "divider_plain" and look.rule or look.icon
    if tex.SetVertexColor then tex:SetVertexColor(c[1], c[2], c[3], 1) end
  elseif tex._lookArt then
    tex._lookArt = nil
    if tex.SetDesaturated then tex:SetDesaturated(false) end
    if tex.SetVertexColor then tex:SetVertexColor(1, 1, 1, 1) end
  end
end

-- texts ---------------------------------------------------------------------------------------------------------------------
local GOLD_CODES = { ["ffd100"] = true, ["ffd200"] = true, ["ffd133"] = true, ["ffd060"] = true, ["ffd27f"] = true, ["ffcc00"] = true }
-- the font string's own SetTextColor and SetText go through the look, so no page has to know of it
function Looks.Text(fs, template)
  local look = FLT.Look
  local big = type(template) == "string" and (template:find("Large") or template:find("Huge")) and true or false
  local setColor, setText = fs.SetTextColor, fs.SetText
  function fs:SetTextColor(r, g, b, a)
    if readable(r, g, b) then r, g, b = ink(look, r, g, b, big) end
    return setColor(self, r, g, b, a or 1)
  end
  function fs:SetText(t, ...)
    if type(t) == "string" and not (issecretvalue and issecretvalue(t)) and t:find("|cffff", 1, true) then
      t = t:gsub("|cff(%x%x%x%x%x%x)", function(c) if GOLD_CODES[c:lower()] then return "|cff" .. look.accentHex end end)
    end
    return setText(self, t, ...)
  end
  local setFont = fs.SetFontObject
  function fs:SetFontObject(font) -- (rows that change between head and text)
    if type(font) == "string" then big = (font:find("Large") or font:find("Huge")) and true or false; font = FLT.UI.OwnFont(font) end
    return setFont(self, font)
  end
  return fs
end
-- the look's own copy of one of the game's fonts: its face, a title's or gold text's colour
function Looks.Font(f, template)
  local look = FLT.Look
  local path, size, flags = f:GetFont()
  local big = template:find("Large") or template:find("Huge")
  local face = big and look.titleFace or look.face
  if face and size and not pcall(f.SetFont, f, face, size + (look.faceSize or 0), flags or "") then f:SetFont(path, size, flags or "") end
  local r, g, b = f:GetTextColor()
  if readable(r, g, b) then f:SetTextColor(ink(look, r, g, b, big and true or false)) end
end

-- the looks -----------------------------------------------------------------------------------------------------------------
-- back: backgrounds (times their brightness); head / picked: list heads, the chosen row; edge: box lines, rule: page lines; accent;
-- ink: headings (nil = accent), title, soft (button texts), white; icon; button..., buttonOn: the active one (nil = a dark accent).
-- square: no round corners, else fill / ring: the corners' pictures (tools/art/look_round.py), round: how much bigger they are drawn,
-- pill: a button's corners as a part of its height. tabs "line": page tabs with a line under them. topGlow: light on the window's edge.
-- nav: the menu's kind - "left" (a strip), "card", "rail" (icons); side: the side it is on, sides: the player may choose it
-- (Settings > Appearance); menuW: its width, room: what it takes from the pages (left / right are worked out from it); contentTop: where they start; menuTop / menuLow: the menu's ends; row: its rows' height; backX: the back button (false: none).
-- headH: the head's height (its line in ember and classic), logo / name: the size of the logo and of the name beside it.
local BASE = { nav = "left", side = "left", menuW = 200, room = 200, contentTop = 88, baseW = 1240, baseH = 718, menuTop = 84, menuLow = 22, row = 26,
  backX = 218, headH = 84, logo = 48, name = 22, round = 1, pill = 0.28 }
Looks.list.ember = {
  back = { 1.00, 0.95, 0.89 }, head = { 0.108, 0.100, 0.092 }, picked = { 0.205, 0.165, 0.135 },
  edge = { 0.30, 0.28, 0.26 }, rule = { 0.42, 0.32, 0.25 },
  accent = { 220 / 255, 167 / 255, 127 / 255 }, title = { 1, 1, 1 }, soft = { 0.86, 0.84, 0.82 }, white = { 1, 1, 1 },
  icon = { 0.86, 0.80, 0.75 }, glow = { 0.22, 0.60, 0.78 },
  button = { 0.105, 0.097, 0.090, 0.95 }, buttonEdge = { 0.33, 0.31, 0.29, 1 }, square = true, tabs = "line",
  -- (2026-12-25, user: a low head without the back button; the menu starts at the height of the line under the head)
  sides = true, headH = 52, logo = 32, name = 17, menuTop = 56, contentTop = 56, backX = false,
}
Looks.list.grove = {
  back = { 0.80, 1.28, 0.96 }, head = { 0.078, 0.130, 0.094 }, picked = { 0.150, 0.250, 0.140 },
  edge = { 0.24, 0.38, 0.27 }, rule = { 0.30, 0.46, 0.28 },
  accent = { 0.80, 0.89, 0.46 }, title = { 0.98, 0.97, 0.88 }, soft = { 0.90, 0.94, 0.82 }, white = { 0.99, 1, 0.95 },
  icon = { 0.76, 0.86, 0.56 }, glow = { 0.36, 0.72, 0.40 },
  button = { 0.092, 0.158, 0.110, 0.96 }, buttonEdge = { 0.24, 0.38, 0.27, 1 }, buttonOn = { 0.255, 0.360, 0.130, 0.98 },
  fill = "look_fill", ring = "look_thin", round = 1.9, pill = 0.48, titleFace = "Fonts\\MORPHEUS.TTF",
  nav = "card", side = "right", sides = true, menuW = 190, room = 206, baseW = 1250, baseH = 748, menuTop = 86, menuLow = 36, row = 25, backX = 236,
}
Looks.list.onyx = {
  back = { 0.56, 0.54, 0.55 }, head = { 0.082, 0.078, 0.080 }, picked = { 0.260, 0.050, 0.085 },
  edge = { 0.27, 0.26, 0.265 }, rule = { 0.33, 0.31, 0.32 },
  accent = { 0.96, 0.22, 0.32 }, ink = { 1, 0.66, 0.69 }, title = { 1, 1, 1 }, soft = { 0.92, 0.91, 0.91 }, white = { 1, 1, 1 },
  icon = { 0.90, 0.88, 0.88 }, glow = { 0.75, 0.12, 0.20 }, toggle = { 0.78, 0.15, 0.24 },
  button = { 0.075, 0.072, 0.074, 0.96 }, buttonEdge = { 0.34, 0.33, 0.335, 1 }, buttonOn = { 0.52, 0.075, 0.135, 0.98 },
  fill = "look_cut", ring = "look_cutring", face = "Fonts\\ARIALN.TTF", faceSize = 1,
  nav = "rail", sides = true, menuW = 58, room = 58, baseW = 1098, menuTop = 80, row = 27, backX = 230,
}
-- box: how solid the dark boxes on the stone are; stone: how bright it is
Looks.list.classic = {
  art = true, box = 0.62, stone = 0.80,
  back = { 1, 0.96, 0.90 }, head = { 0.115, 0.092, 0.060 }, picked = { 0.260, 0.185, 0.060 },
  edge = { 0.60, 0.56, 0.48 }, rule = { 0.52, 0.43, 0.27 },
  accent = { 1, 0.82, 0 }, title = { 1, 0.82, 0 }, soft = { 1, 0.82, 0 }, white = { 1, 1, 1 },
  icon = { 1, 0.84, 0.42 }, glow = { 1, 0.70, 0.20 },
  button = { 0.52, 0.06, 0.04, 1 }, buttonEdge = { 0.52, 0.43, 0.27, 1 }, buttonOn = { 0.70, 0.10, 0.05, 1 },
}
-- (these two of the game's fonts have no Cyrillic, Korean or Chinese letters: such clients keep their own)
local LATIN = { enUS = true, enGB = true, deDE = true, frFR = true, esES = true, esMX = true, itIT = true, ptBR = true }
if GetLocale and not LATIN[GetLocale()] then
  for _, look in pairs(Looks.list) do look.face, look.titleFace, look.faceSize = nil, nil, nil end
end

-- EllesmereUI's font and accent, while it runs (its theme is settled at login)
local function askEllesmere(look)
  local E = type(EllesmereUI) == "table" and EllesmereUI or nil
  if not E then return end
  if E.GetFontPath then
    local ok, path = pcall(E.GetFontPath)
    if ok and type(path) == "string" and path ~= "" then look.face = path end
  end
  if E.GetAccentColor then
    local ok, r, g, b = pcall(E.GetAccentColor)
    if ok and readable(r, g, b) then look.accent = { r, g, b } end
  end
end

-- the player's own colours ---------------------------------------------------------------------------------------------------
-- OneForAllDB.window.colors[look] = { accent = { r, g, b }, back, ink, white, rule, button }: only what was changed
Looks.SLOTS = { "accent", "back", "ink", "white", "rule", "button" }
local WINDOW = 0.065   -- how bright the window's background is written (MainFrame.lua); look.back is the factor to it
local BACK_MAX = 0.20  -- (the boxes on it are up to 2.6 times as bright: lighter than this and the texts are hard to read)
local function mix(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
local function times(a, k, alpha) return { min(1, a[1] * k), min(1, a[2] * k), min(1, a[3] * k), alpha } end
local function plus(a, b) return { min(1, a[1] + b[1]), min(1, a[2] + b[2]), min(1, a[3] + b[3]) } end
local PURE = { 1, 1, 1 }
local function isColor(c) return type(c) == "table" and readable(c[1], c[2], c[3]) end
-- puts the colours c into look; what belongs to a changed colour follows it
local function recolor(look, c)
  local back = isColor(c.back) and c.back
  if back then
    local hi = max(back[1], back[2], back[3], 0.012)
    if hi > BACK_MAX then back = times(back, BACK_MAX / hi) end
    look.back = { back[1] / WINDOW, back[2] / WINDOW, back[3] / WINDOW }
    look.head = plus(times(back, 1.4), { 0.02, 0.02, 0.02 })
    look.ownBack = true
    if not look.art then
      look.button = plus(times(back, 1.5), { 0.015, 0.015, 0.015 }); look.button[4] = 0.96
      look.edge = plus(times(back, 2.6), { 0.12, 0.12, 0.12 }); look.rule = look.edge; look.buttonEdge = look.edge
    end
  end
  if isColor(c.accent) then
    local a = c.accent
    look.accent, look.glow, look.toggle = a, a, times(a, 0.8)
    look.icon = mix(a, PURE, 0.45)
    look.buttonOn = times(a, 0.34, 0.98)
    if look.ink then look.ink = mix(a, PURE, 0.6) end
    if look.art then look.title, look.soft, look.buttonOn = a, a, nil end
  end
  if back or isColor(c.accent) then look.picked = plus(times(look.back, WINDOW * 1.5), times(look.accent, 0.14)) end
  if isColor(c.ink) then look.ink, look.title = c.ink, c.ink; if look.art then look.soft = c.ink end end
  if isColor(c.white) then look.white = c.white; if not look.art then look.soft = c.white end end
  if isColor(c.rule) then look.edge, look.rule, look.buttonEdge = c.rule, c.rule, c.rule end
  if isColor(c.button) then look.button = { c.button[1], c.button[2], c.button[3], 0.96 }; look.ownButton = true end
end
-- the side the menu is on: OneForAllDB.window.side[look], for the looks that leave it to the player
function Looks.Side(key)
  local own, w = Looks.list[key], type(OneForAllDB) == "table" and OneForAllDB.window
  local side = own.sides and type(w) == "table" and type(w.side) == "table" and w.side[key]
  return (side == "left" or side == "right") and side or own.side or BASE.side
end
-- look = the look key with colors (nil: the saved ones), worked out anew (in place: what is drawn keeps its table)
local function refresh(look, key, colors)
  for k in pairs(look) do if k ~= "Fill" and k ~= "Ink" then look[k] = nil end end
  for k, v in pairs(Looks.list[key]) do look[k] = v end
  if key == "ember" then askEllesmere(look) end
  recolor(look, colors or Looks.Colors(key))
  look.side = Looks.Side(key)
  look.left, look.right = look.side == "left" and look.room or 0, look.side == "right" and look.room or 0
  local i = look.ink or look.accent
  look.accentHex = string.format("%02x%02x%02x", i[1] * 255, i[2] * 255, i[3] * 255)
  look.buttonOn = look.buttonOn or times(look.accent, 0.34, 0.98)
  look.Fill = look.Fill or function(r, g, b) if readable(r, g, b) then return fill(look, r, g, b) end return r, g, b end
  look.Ink = look.Ink or function(r, g, b) if readable(r, g, b) then return ink(look, r, g, b) end return r, g, b end
  return look
end
local function made(store, key)
  store[key] = store[key] or setmetatable({}, { __index = BASE })
  return refresh(store[key], key)
end
-- the look as it would be after a reload, for the sample in Settings > Appearance
local drafts, live = {}, {}
function Looks.Draft(key) return made(drafts, key) end
-- runs fn while look is the one everything draws with
function Looks.With(look, fn, ...)
  local before = FLT.Look
  FLT.Look = look
  local ok, err = pcall(fn, ...)
  FLT.Look = before
  if not ok then error(err, 0) end
end
local function windowDB()
  if type(OneForAllDB) ~= "table" then return {} end
  OneForAllDB.window = type(OneForAllDB.window) == "table" and OneForAllDB.window or {}
  return OneForAllDB.window
end
function Looks.SetSide(key, side)
  local w = windowDB()
  w.side = type(w.side) == "table" and w.side or {}
  w.side[key] = side ~= (Looks.list[key].side or BASE.side) and side or nil
  if not next(w.side) then w.side = nil end
end
function Looks.Colors(key)
  local all = type(OneForAllDB) == "table" and type(OneForAllDB.window) == "table" and OneForAllDB.window.colors
  return type(all) == "table" and type(all[key]) == "table" and all[key] or {}
end
-- one colour of a look; r = nil: the look's own again
function Looks.SetColor(key, slot, r, g, b)
  local w = windowDB()
  w.colors = type(w.colors) == "table" and w.colors or {}
  local c = type(w.colors[key]) == "table" and w.colors[key] or {}
  c[slot] = r and { r, g, b } or nil
  w.colors[key] = next(c) and c or nil
end
-- the colour a slot has now (the player's or the look's own)
function Looks.ColorOf(look, slot)
  if slot == "back" then local t = look.back; return min(1, t[1] * WINDOW), min(1, t[2] * WINDOW), min(1, t[3] * WINDOW) end
  local t = slot == "ink" and (look.ink or look.accent) or look[slot]
  return t[1], t[2], t[3]
end
-- ready-made palettes: { name, the slots } per look; the first is always the look's own colours
Looks.PALETTES = {
  ember = { { "Original" },
    { "Copper", accent = { 0.93, 0.52, 0.30 }, back = { 0.075, 0.056, 0.048 } },
    { "Steel", accent = { 0.52, 0.72, 0.90 }, back = { 0.052, 0.062, 0.075 } },
    { "Moss", accent = { 0.64, 0.78, 0.46 }, back = { 0.055, 0.064, 0.048 } },
    { "Rose", accent = { 0.92, 0.56, 0.64 }, back = { 0.072, 0.054, 0.062 } } },
  grove = { { "Original" },
    { "Autumn", accent = { 0.96, 0.66, 0.28 }, back = { 0.082, 0.060, 0.040 } },
    { "Pine", accent = { 0.50, 0.86, 0.72 }, back = { 0.034, 0.074, 0.068 } },
    { "Blossom", accent = { 0.98, 0.70, 0.82 }, back = { 0.060, 0.070, 0.058 } },
    { "Moonlit", accent = { 0.74, 0.82, 1 }, back = { 0.046, 0.060, 0.088 } } },
  onyx = { { "Original" },
    { "Cobalt", accent = { 0.28, 0.54, 1 } },
    { "Emerald", accent = { 0.20, 0.84, 0.50 } },
    { "Amber", accent = { 1, 0.70, 0.16 } },
    { "Silver", accent = { 0.84, 0.86, 0.90 } } },
  classic = { { "Original" },
    { "Alliance", accent = { 1, 0.82, 0 }, back = { 0.050, 0.070, 0.115 }, button = { 0.10, 0.24, 0.60 } },
    { "Horde", accent = { 1, 0.76, 0.24 }, back = { 0.100, 0.046, 0.038 }, button = { 0.42, 0.05, 0.04 } },
    { "Druid", accent = { 1, 0.84, 0.36 }, back = { 0.050, 0.078, 0.046 }, button = { 0.14, 0.38, 0.12 } },
    { "Warlock", accent = { 0.88, 0.74, 1 }, back = { 0.074, 0.052, 0.100 }, button = { 0.34, 0.14, 0.50 } } },
}
function Looks.UsePalette(key, p)
  for _, slot in ipairs(Looks.SLOTS) do
    local c = p[slot]
    if c then Looks.SetColor(key, slot, c[1], c[2], c[3]) else Looks.SetColor(key, slot) end
  end
end
-- palette i of a look, worked out (for its chip)
local previews = {}
function Looks.Preview(key, i)
  local id = key .. i
  previews[id] = previews[id] or setmetatable({}, { __index = BASE })
  return refresh(previews[id], key, Looks.PALETTES[key][i])
end
-- is p what the look has now?
function Looks.HasPalette(key, p)
  local c = Looks.Colors(key)
  for _, slot in ipairs(Looks.SLOTS) do
    local a, b = c[slot], p[slot]
    if (a and true or false) ~= (b and true or false) then return false end
    if a then for i = 1, 3 do if math.abs(a[i] - b[i]) > 0.003 then return false end end end
  end
  return true
end
-- the look, its side and colours in one text: does a reload change something?
local function stamp(key)
  local out, c = { key, Looks.Side(key) }, Looks.Colors(key)
  for _, slot in ipairs(Looks.SLOTS) do
    local v = c[slot]; out[#out + 1] = isColor(v) and string.format("%.3f %.3f %.3f", v[1], v[2], v[3]) or "-"
  end
  return table.concat(out, "/")
end
function Looks.Changed(key) return stamp(key) ~= Looks.inUse end

-- the saved choice: OneForAllDB.window.look
function Looks.Saved()
  local w = type(OneForAllDB) == "table" and OneForAllDB.window
  local key = type(w) == "table" and w.look
  key = OLD_KEYS[key] or key
  return Looks.list[key] and key or Looks.DEFAULT
end
function Looks.Save(key) if Looks.list[key] then windowDB().look = key end end
-- (up to 2026-12-25 one background and one text colour for every look: they go to the look in use)
local function takeOldColors()
  local w = windowDB()
  for slot, old in pairs({ back = "bgColor", white = "textColor" }) do
    if isColor(w[old]) then Looks.SetColor(Looks.Saved(), slot, w[old][1], w[old][2], w[old][3]) end
    w[old] = nil
  end
end
-- takes the look into use: before anything is drawn (a window that exists keeps the look it was made in)
function Looks.Use(key)
  Looks.current = key
  FLT.Look = made(live, key)
  Looks.inUse = stamp(key)
  local UI = FLT.UI
  if UI and UI.UseLook then UI.UseLook(FLT.Look) end
end
-- saves the look; it comes with a /reload
function Looks.Choose(key)
  local UI, L = FLT.UI, FLT.L or setmetatable({}, { __index = function(_, k) return k end })
  Looks.Save(key)
  if not Looks.Changed(Looks.Saved()) then return end
  UI.Confirm(L["The look changes after a reload of the interface."], nil, L["Reload"], "/reload")
end
-- /ess look [name]
function Looks.Slash(rest)
  local say = FLT.Msg or print
  local key = (rest or ""):lower():match("%S+")
  key = OLD_KEYS[key] or key
  if key and Looks.list[key] then Looks.Choose(key); return end
  say("/ess look " .. table.concat(Looks.ORDER, " | ") .. "  (now: " .. Looks.Saved() .. ")")
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, e, name)
  if e == "ADDON_LOADED" then
    if name == ADDON then self:UnregisterEvent("ADDON_LOADED"); takeOldColors(); Looks.Use(Looks.Saved()) end
  elseif Looks.current == "ember" then Looks.Use("ember") end -- (EllesmereUI's font and colour are settled now)
end)
Looks.Use(Looks.DEFAULT) -- (what is drawn while the files load; the saved choice comes with ADDON_LOADED)
