local ADDON, FLT = ...

-- The public API for other addons and the "3rd party plugins" tab (6.10.0-beta5, user 05.12.2026; Discord suggestions manbearcow
-- "A small public API so other addons can add a tab", emzime "Essential with API for plugin", and Jay's guild addon).
-- OneForAll_API (global, version 1) is the ONLY thing other addons may rely on - everything else of OneForAll is private and
-- changes freely. Rules for this file: only add to the API, never change or remove what version 1 promised (API.md); copy what
-- a plugin hands in (never keep its table); call its functions only fenced (xpcall with the error handler) so its errors
-- show under its own name and never stop our window; our widgets (UI/Widgets.lua) are NOT handed out.
-- 6.10.0 (user 06.12.2026, after the wish list of the Enhancer's author - TODO.md): settings pages made of rows we draw (checkRows /
-- buildSettings), our options read only (GetOption / OnOptionChanged), events as plain messages (On, FLT.Tell), actions (OpenTab,
-- OpenDungeon, ToggleWindow) and an own menu for info bar elements. Still out, on purpose: our widgets and frames, replacing or hooking
-- our functions, skins, setting the player's options, a store in our saved variables.
-- The tab that drew the pages is gone (see the end of the file): RegisterPanel still checks and takes them, nothing shows them.

local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local UI = FLT.UI

local pages, byKey = {}, {} -- the registered pages in order / by key: { addon, key, label, desc, icon, create, frame, failed }
local elements = {} -- info bar element keys
local page -- { Select, Rebuild } once the tab was opened
local wanted -- the page to show (OpenPanel)

local function text(v, max) return type(v) == "string" and v ~= "" and #v <= max end
local function name(v) return text(v, 40) and v:find("^[%w_]+$") ~= nil end
local function icon(v) return (type(v) == "string" or type(v) == "number") and v or nil end

-- a plugin's function, fenced: its error goes to the error handler under its own name and never stops our code
local function fenced(fn, ...)
  if type(fn) ~= "function" then return false end
  if geterrorhandler then return xpcall(fn, geterrorhandler(), ...) end
  return pcall(fn, ...)
end

-- Settings rows (6.10.0, user 06.12.2026 after the wishes of the Enhancer's author): a page made of rows in OneForAll's look. The
-- plugin only DESCRIBES the rows (RegisterPanel settings = { ... }) and keeps its values itself (get / set, its own SavedVariables);
-- we draw them - it never gets one of our frames or widgets, so our look can change freely. Checked and copied here, drawn on the
-- page's first opening (buildSettings).
local ROW_TYPES = { heading = true, text = true, toggle = true, slider = true, dropdown = true, color = true, button = true, custom = true }
local function checkRows(rows)
  if type(rows) ~= "table" or #rows == 0 or #rows > 200 then return nil, "settings: a list of 1 - 200 rows" end
  local out = {}
  for i, r in ipairs(rows) do
    local at = "settings[" .. i .. "]: "
    if type(r) ~= "table" or not ROW_TYPES[r.type] then return nil, at .. "type: heading, text, toggle, slider, dropdown, color, button or custom" end
    local t = r.type
    local c = { type = t }
    if t == "heading" or t == "text" then
      if not text(r.text, t == "text" and 600 or 60) then return nil, at .. "text: a text of 1 - " .. (t == "text" and 600 or 60) .. " characters" end
      c.text = r.text
    elseif t == "custom" then
      if type(r.height) ~= "number" or r.height < 20 or r.height > 600 then return nil, at .. "height: 20 - 600" end
      if type(r.create) ~= "function" then return nil, at .. "create: function(frame)" end
      c.height, c.create = math.floor(r.height), r.create
    else
      if not text(r.label, 60) then return nil, at .. "label: a text of 1 - 60 characters" end
      if r.desc ~= nil and not text(r.desc, 120) then return nil, at .. "desc: a text of 1 - 120 characters" end
      if r.tooltip ~= nil and not text(r.tooltip, 400) then return nil, at .. "tooltip: a text of 1 - 400 characters" end
      if r.enabled ~= nil and type(r.enabled) ~= "function" then return nil, at .. "enabled: function() returning true or false" end
      c.label, c.desc, c.tooltip, c.enabled, c.indent = r.label, r.desc, r.tooltip, r.enabled, r.indent and true or false
      if t == "button" then
        if not text(r.text, 30) then return nil, at .. "text: the button's text, 1 - 30 characters" end
        if type(r.onClick) ~= "function" then return nil, at .. "onClick: function()" end
        c.text, c.onClick = r.text, r.onClick
      else
        if type(r.get) ~= "function" then return nil, at .. "get: function() returning the value" end
        if type(r.set) ~= "function" then return nil, at .. "set: function(value)" end
        c.get, c.set = r.get, r.set
        if t == "slider" then
          if type(r.min) ~= "number" or type(r.max) ~= "number" or r.min >= r.max then return nil, at .. "min / max: numbers, min below max" end
          if r.step ~= nil and (type(r.step) ~= "number" or r.step <= 0) then return nil, at .. "step: a number above 0" end
          if r.format ~= nil and not text(r.format, 20) then return nil, at .. "format: a text like \"%d %%\"" end
          c.min, c.max, c.step, c.format = r.min, r.max, r.step or 1, r.format
        elseif t == "dropdown" then
          if type(r.values) ~= "table" or #r.values == 0 or #r.values > 40 then return nil, at .. "values: a list of 1 - 40 { value, text }" end
          c.values = {}
          for j, v in ipairs(r.values) do
            if type(v) ~= "table" or v[1] == nil or type(v[1]) == "table" or type(v[1]) == "function" or not text(v[2], 60) then
              return nil, at .. "values[" .. j .. "]: { value, text }"
            end
            c.values[j] = { v[1], v[2] }
          end
        end
      end
    end
    out[i] = c
  end
  return out
end

local API = { version = 1 }
function API.GetVersion()
  return (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
end
-- the language OneForAll shows its texts in: "enUS", "deDE", "frFR", "esES" or "ptBR" (6.17.0-beta26; Discord Endrios 14.12.2026 for
-- his plugin "Essential Gamepad" - plugins should not read OneForAllDB.language themselves). A change needs a /reload.
function API.GetLanguage()
  return FLT.Language and FLT.Language() or "enUS"
end
-- a page in the "3rd party plugins" tab; true, or false and why
function API.RegisterPanel(spec)
  if type(spec) ~= "table" then return false, "spec: a table" end
  if not text(spec.addon, 60) then return false, "addon: the name of your addon" end
  if not name(spec.key) then return false, "key: 1 - 40 letters, digits or _" end
  if not text(spec.label, 40) then return false, "label: a text of 1 - 40 characters" end
  if spec.desc ~= nil and not text(spec.desc, 120) then return false, "desc: a text of 1 - 120 characters" end
  local rows
  if spec.settings ~= nil then -- a page of settings rows instead of an own page
    if spec.create ~= nil then return false, "create or settings, not both" end
    local why
    rows, why = checkRows(spec.settings)
    if not rows then return false, why end
  elseif type(spec.create) ~= "function" then return false, "create: function(panel)" end
  if byKey[spec.key] then return false, "key: already registered" end
  local p = { addon = spec.addon, key = spec.key, label = spec.label, desc = spec.desc, icon = icon(spec.icon), create = spec.create, rows = rows }
  pages[#pages + 1] = p; byKey[p.key] = p
  if page then page.Rebuild() end
  return true
end
-- opens the OneForAll window on that page; false when the key is unknown
function API.OpenPanel(key)
  if not byKey[key] then return false end
  wanted = key
  FLT:OpenPanel("plugins")
  if page then page.Select(key) end
  wanted = nil
  return true
end
-- a settings page reads its values again (they changed outside the page, e.g. by a slash command)
function API.RefreshPanel(key)
  local p = byKey[key]
  if p and p.refresh then p.refresh() end
end
-- Actions (6.10.0): open one of OneForAll's own tabs, a dungeon's page, the window itself. Like the player's own clicks - nothing
-- of the player's settings is changed, except that a tab he hid shows again when it is asked for (as with our own buttons).
function API.GetTabs()
  local out = {}
  for _, sp in ipairs(UI.panels or {}) do out[#out + 1] = sp.key end
  table.sort(out)
  return out
end
function API.OpenTab(key)
  local known = false
  for _, sp in ipairs(UI.panels or {}) do if sp.key == key then known = true end end
  if not known then return false end
  FLT:OpenPanel(key)
  return true
end
-- name: the dungeon's English name ("Scholomance"); false when we do not have it
function API.OpenDungeon(name)
  local d
  for _, x in ipairs(FLT.DUNGEONS or {}) do if x.name == name then d = x; break end end
  if not d then return false end
  FLT:OpenPanel("dungeons")
  if UI.OpenDungeon then UI.OpenDungeon(d) end
  return true
end
function API.ToggleWindow() FLT:ToggleUI() end
function API.IsWindowShown() return UI.IsWindowShown and UI.IsWindowShown() or false end

-- OneForAll's own Quality of Life options, READ ONLY (6.10.0): the value of an option by its internal name (the key QoL.Get takes),
-- and a call when the player changes it. Only plain values (switches, sizes, choices) - a table (the player's lists, colours) is never
-- handed out. There is no list of all names (most switches are off by default and have no entry anywhere until the player sets them):
-- an unknown name and a switch never touched both give nil. The names are ours and change freely; nothing can be set from outside.
function API.GetOption(key)
  local Q = FLT.QoL
  if not (name(key) and Q and Q.Get) then return nil end
  local v = Q.Get(key)
  if type(v) == "table" then return nil end
  return v
end
local watchers -- [key] = { fn, ... }; QoL.Set tells us only once somebody watches
function API.OnOptionChanged(key, fn)
  if not name(key) then return false, "key: the option's name" end
  if type(fn) ~= "function" then return false, "fn: function(value, key)" end
  if not (FLT.QoL and FLT.QoL.Set) then return false, "no options" end
  if not watchers then
    watchers = {}
    FLT.QoL._watch = function(k, v)
      local t = watchers[k]
      if t and type(v) ~= "table" then for i = 1, #t do fenced(t[i], v, k) end end
    end
  end
  local t = watchers[key]; if not t then t = {}; watchers[key] = t end
  t[#t + 1] = fn
  return true
end

-- Events (6.10.0): plain messages about what happened in OneForAll - values only, never one of our frames or tables. FLT.Tell is
-- called at the places below; without a listener it does nothing.
--   WISHLIST_CHANGED(itemID, onList)      UI/GearPlanner.lua FLT.ToggleWishlist
--   PANEL_OPENED(tab) / PANEL_CLOSED(tab) UI/MainFrame.lua tellTab: the tab the player sees (GetTabs names)
--   BOOK_ALERT_SHOWN(name, zone, x, y)    Proximity.lua: the "Library Book nearby" popup
local EVENTS = { WISHLIST_CHANGED = true, PANEL_OPENED = true, PANEL_CLOSED = true, BOOK_ALERT_SHOWN = true }
local listeners = {}
function API.On(event, fn)
  if not EVENTS[event] then return false, "event: WISHLIST_CHANGED, PANEL_OPENED, PANEL_CLOSED or BOOK_ALERT_SHOWN" end
  if type(fn) ~= "function" then return false, "fn: a function" end
  local t = listeners[event]; if not t then t = {}; listeners[event] = t end
  t[#t + 1] = fn
  return true
end
function FLT.Tell(event, ...)
  local t = listeners[event]
  if not t then return end
  for i = 1, #t do fenced(t[i], ...) end
end

-- an element for the info bar (the player ticks it under "Other addons"); true, or false and why
function API.RegisterInfoBarElement(spec)
  if type(spec) ~= "table" then return false, "spec: a table" end
  if not text(spec.addon, 60) then return false, "addon: the name of your addon" end
  if not name(spec.key) then return false, "key: 1 - 40 letters, digits or _" end
  if not text(spec.label, 40) then return false, "label: a text of 1 - 40 characters" end
  if spec.text ~= nil and type(spec.text) ~= "function" then return false, "text: function() returning a string" end
  if spec.tooltip ~= nil and type(spec.tooltip) ~= "function" then return false, "tooltip: function(tooltip)" end
  if spec.onClick ~= nil and type(spec.onClick) ~= "function" then return false, "onClick: function(frame, button)" end
  if spec.menu ~= nil and type(spec.menu) ~= "function" then return false, "menu: function() returning the entries" end
  if spec.text == nil and icon(spec.icon) == nil then return false, "text or icon is needed" end
  if elements[spec.key] or not (FLT.InfoBar and FLT.InfoBar.AddForeign) then return false, "key: already registered" end
  elements[spec.key] = true
  FLT.InfoBar.AddForeign({ key = spec.key, label = spec.label, icon = icon(spec.icon), text = spec.text, tooltip = spec.tooltip, onClick = spec.onClick,
    menu = spec.menu })
  return true
end
-- its text or icon changed: drawn again shortly (gathered, only while the bar is open)
function API.RefreshInfoBarElement(key)
  if elements[key] and FLT.InfoBar and FLT.InfoBar.Refresh then FLT.InfoBar.Refresh("api:" .. key) end
end

-- Read-only data (beta7, user 05.12.2026, Jay's guild addon: who wants an item as BiS, who can craft what): the BiS lists
-- (Data/BisLists.lua) and the recipe database (Data/Professions/*.lua). Every call hands out a FRESH COPY with the field names
-- promised in API.md - never our own tables, never our short field names; nothing personal (known recipes, alts, gold, wishlists)
-- is public. Our files may be rebuilt freely as long as these functions keep their answers. Indexes are built on first use.
local function listOf(class, spec, list)
  local c = type(class) == "string" and FLT.BIS_LISTS and FLT.BIS_LISTS[class:upper()]
  local s = c and type(spec) == "string" and c[spec]
  return s and s[type(list) == "string" and list or "preraid"] or nil
end
-- the spec names of a class token ("DRUID"), sorted; nil for an unknown class
function API.GetBisSpecs(class)
  local c = type(class) == "string" and FLT.BIS_LISTS and FLT.BIS_LISTS[class:upper()]
  if not c then return nil end
  local out = {}
  for spec in pairs(c) do out[#out + 1] = spec end
  table.sort(out)
  return out
end
-- { slot = { item IDs, best first } } of a class and spec (list: "preraid" = the default, or "t1" since 6.16.0); nil when there is none
function API.GetBisList(class, spec, list)
  local l = listOf(class, spec, list)
  if not l then return nil end
  local out = {}
  for slot, ids in pairs(l) do
    local t = {}
    for i, id in ipairs(ids) do t[i] = math.abs(id) end -- (our mark for the BiS pick, a negative ID, stays inside; it is always first)
    out[slot] = t
  end
  return out
end
-- who has the item on a list: { { class =, spec =, slot =, rank = } ... } (rank 1 = BiS), best rank first; an empty table when nobody
local bisIndex = {}
function API.GetBisRank(itemID, list)
  list = type(list) == "string" and list or "preraid"
  local idx = bisIndex[list]
  if not idx then
    idx = {}; bisIndex[list] = idx
    for cls, specs in pairs(FLT.BIS_LISTS or {}) do
      for spec, lists in pairs(specs) do
        for slot, ids in pairs(lists[list] or {}) do
          for i, id in ipairs(ids) do
            id = math.abs(id)
            local t = idx[id]; if not t then t = {}; idx[id] = t end
            t[#t + 1] = { cls, spec, slot, i }
          end
        end
      end
    end
    for _, t in pairs(idx) do
      table.sort(t, function(a, b)
        if a[4] ~= b[4] then return a[4] < b[4] end
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
      end)
    end
  end
  local out = {}
  for i, e in ipairs(idx[tonumber(itemID) or 0] or {}) do out[i] = { class = e[1], spec = e[2], slot = e[3], rank = e[4] } end
  return out
end
-- the professions with a recipe database, sorted
function API.GetProfessions()
  local out = {}
  for prof in pairs(FLT.PROFESSION_RECIPES or {}) do out[#out + 1] = prof end
  table.sort(out)
  return out
end
local function recipe(prof, r)
  local reagents = {}
  for i, x in ipairs(r.r or {}) do reagents[i] = { itemID = x[1], count = x[2], name = x[3] } end
  return { profession = prof, spellID = r.s, name = r.n, itemID = r.i, count = r.c or 1, quality = r.q, category = r.cat,
    learnedAt = r.req, learnedAtEstimated = r.rw and true or false, yellow = r.y, green = r.g, grey = r.gr,
    reagents = reagents, recipeItemID = r.ri, recipeItemName = r.rn, knownFromStart = r.start and true or false }
end
-- every recipe of a profession (English name as GetProfessions gives it); nil for an unknown one. About 200 - 500 small tables per
-- call: ask once and keep the answer.
function API.GetRecipes(profession)
  local list = type(profession) == "string" and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[profession]
  if not list then return nil end
  local out = {}
  for i, r in ipairs(list) do out[i] = recipe(profession, r) end
  return out
end
-- one recipe by its spell ID; nil when we do not have it
local bySpell
function API.GetRecipe(spellID)
  if not bySpell then
    bySpell = {}
    for prof, list in pairs(FLT.PROFESSION_RECIPES or {}) do for _, r in ipairs(list) do if r.s then bySpell[r.s] = { prof, r } end end end
  end
  local e = bySpell[tonumber(spellID) or 0]
  return e and recipe(e[1], e[2]) or nil
end

OneForAll_API = API
FLT.API = API -- (tests)

-- Essential (merge plan v3): no "3rd party plugins" tab any more (user 17.12.2026: "not needed anymore"). The API above stays
-- for addons that use it; its pages are not shown. Essential's own pages moved to Quality of Life / the side menu.
