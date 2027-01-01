-- Essential preview: the game around the addon - a made-up world with your character in it (name, class, level and
-- gold come from your saved data when there is some, see PV.UseCharacter). Anything not here is missing on purpose:
-- the addon then takes the same path as when the game lacks it. Missing names that were looked up are listed on the page.
local function noop() end
local function retfalse() return false end
local function retzero() return 0 end
local function retnil() return nil end

ME = { name = "Tester", realm = "Preview", class = "WARRIOR", race = "Human", faction = "Alliance", level = 60, money = 1234567,
  guid = "Player-1-00000001", zone = "Stormwind City", map = 1453, sex = 2 }

-- language and fonts
function GetLocale() return "enUS" end
LOCALE_enUS = true
STANDARD_TEXT_FONT, UNIT_NAME_FONT, DAMAGE_TEXT_FONT, NAMEPLATE_FONT = "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT__.TTF"
local GOLDC, WHITEC, GREYC = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }
for name, spec in pairs({
  GameFontNormal = { 12, GOLDC }, GameFontHighlight = { 12, WHITEC }, GameFontDisable = { 12, GREYC },
  GameFontNormalSmall = { 10, GOLDC }, GameFontHighlightSmall = { 10, WHITEC }, GameFontDisableSmall = { 10, GREYC },
  GameFontNormalLarge = { 16, GOLDC }, GameFontHighlightLarge = { 16, WHITEC }, GameFontDisableLarge = { 16, GREYC },
  GameFontNormalHuge = { 20, GOLDC }, GameFontHighlightHuge = { 20, WHITEC }, GameFontNormalMed3 = { 14, GOLDC },
  GameFontNormalMed2 = { 14, GOLDC }, GameFontNormalMed1 = { 13, GOLDC }, GameFontHighlightMedium = { 14, WHITEC },
  GameFontNormalLarge2 = { 18, GOLDC }, GameFontHighlightSmall2 = { 11, WHITEC }, GameFontNormalSmall2 = { 11, GOLDC },
  GameFontRed = { 12, { 1, 0.1, 0.1 } }, GameFontRedSmall = { 10, { 1, 0.1, 0.1 } }, GameFontGreen = { 12, { 0.1, 1, 0.1 } },
  GameFontGreenSmall = { 10, { 0.1, 1, 0.1 } }, GameFontWhite = { 12, WHITEC }, GameFontWhiteSmall = { 10, WHITEC },
  GameFontBlack = { 12, { 0, 0, 0 } }, GameFontBlackMedium = { 14, { 0, 0, 0 } }, GameFontDisableTiny = { 9, GREYC },
  GameFontHighlightLeft = { 12, WHITEC }, GameFontNormalLeft = { 12, GOLDC }, GameFontHighlightOutline = { 12, WHITEC },
  GameTooltipText = { 12, WHITEC }, GameTooltipTextSmall = { 10, WHITEC }, GameTooltipHeaderText = { 14, WHITEC },
  ChatFontNormal = { 13, WHITEC }, ChatFontSmall = { 11, WHITEC }, SystemFont_Small = { 10, WHITEC },
  SystemFont_Med1 = { 12, WHITEC }, SystemFont_Large = { 16, WHITEC }, SystemFont_Huge1 = { 20, WHITEC },
  SystemFont_Shadow_Small = { 10, WHITEC }, SystemFont_Shadow_Med1 = { 12, WHITEC }, SystemFont_Outline_Small = { 10, WHITEC },
  QuestFont = { 13, { 0.18, 0.12, 0.06 } }, QuestFontNormalSmall = { 12, { 0.18, 0.12, 0.06 } }, QuestTitleFont = { 18, { 0.18, 0.12, 0.06 } },
  ObjectiveFont = { 12, { 0.8, 0.8, 0.8 } }, SubZoneTextFont = { 26, GOLDC }, ZoneTextFont = { 32, GOLDC },
  WorldMapTextFont = { 32, GOLDC }, DialogButtonNormalText = { 12, GOLDC }, DialogButtonHighlightText = { 12, WHITEC },
  GameNormalNumberFont = { 12, WHITEC }, Game11Font = { 11, WHITEC }, Game12Font = { 12, WHITEC }, Game13Font = { 13, WHITEC },
  Game15Font = { 15, WHITEC }, Game18Font = { 18, WHITEC }, Game20Font = { 20, WHITEC }, Game24Font = { 24, WHITEC },
}) do PV.FontObj(name, spec[1], spec[2][1], spec[2][2], spec[2][3]) end
for name, size in pairs({ NumberFontNormal = 14, NumberFontNormalSmall = 12, NumberFontNormalLarge = 16, NumberFontNormalHuge = 30,
  NumberFont_Outline_Med = 13, NumberFont_Outline_Large = 15, NumberFont_Shadow_Small = 12, NumberFont_Shadow_Med = 14,
  NumberFontNormalSmallGray = 12, NumberFont_OutlineThick_Mono_Small = 12, TextStatusBarText = 12 }) do
  PV.FontObj(name, size, 1, 1, 1, "Fonts\\ARIALN.TTF")
end
-- a font object asked for by a name we do not know: made up from its name
setmetatable(_G, { __index = function(t, k)
  if type(k) == "string" then
    if k:match("Font") and (k:match("^Game") or k:match("^System") or k:match("^Number") or k:match("^Fancy") or k:match("^Quest") or k:match("^Chat")) then
      local size = k:match("(%d%d)") and tonumber(k:match("(%d%d)")) or (k:match("Small") and 10 or k:match("Large") and 16 or k:match("Huge") and 20 or k:match("Tiny") and 9 or 12)
      local c = k:match("Normal") and GOLDC or k:match("Disable") and GREYC or WHITEC
      local o = PV.FontObj(k, size, c[1], c[2], c[3], k:match("^Number") and "Fonts\\ARIALN.TTF" or nil)
      return o
    end
    PV.missing["_G." .. k] = true
  end
  return nil
end })

-- colours
RAID_CLASS_COLORS = {}
for cls, c in pairs({ WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1, 0.96, 0.41 },
  PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 },
  DEATHKNIGHT = { 0.77, 0.12, 0.23 } }) do
  RAID_CLASS_COLORS[cls] = { r = c[1], g = c[2], b = c[3], colorStr = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255),
    GenerateHexColor = function(self) return self.colorStr end, GetRGB = function(self) return self.r, self.g, self.b end,
    WrapTextInColorCode = function(self, s) return "|c" .. self.colorStr .. s .. "|r" end }
end
CLASS_ICON_TCOORDS = {}
LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE = {}, {}
for cls in pairs(RAID_CLASS_COLORS) do
  local n = cls:sub(1, 1) .. cls:sub(2):lower()
  if cls == "DEATHKNIGHT" then n = "Death Knight" end
  LOCALIZED_CLASS_NAMES_MALE[cls], LOCALIZED_CLASS_NAMES_FEMALE[cls] = n, n
  CLASS_ICON_TCOORDS[cls] = { 0, 0.25, 0, 0.25 }
end
CLASS_SORT_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
ITEM_QUALITY_COLORS = {}
local QC = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 }, { 0.9, 0.8, 0.5 }, { 0, 0.8, 1 } }
for q, c in pairs(QC) do
  local hex = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255)
  ITEM_QUALITY_COLORS[q] = { r = c[1], g = c[2], b = c[3], hex = "|c" .. hex, color = { GetRGB = function() return c[1], c[2], c[3] end, GenerateHexColor = function() return hex end } }
end
function GetItemQualityColor(q) local c = ITEM_QUALITY_COLORS[q or 1] or ITEM_QUALITY_COLORS[1]; return c.r, c.g, c.b, c.hex:sub(3) end
NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0, GetRGB = function() return 1, 0.82, 0 end }
HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1, GetRGB = function() return 1, 1, 1 end }
GRAY_FONT_COLOR = { r = 0.5, g = 0.5, b = 0.5, GetRGB = function() return 0.5, 0.5, 0.5 end }
RED_FONT_COLOR = { r = 1, g = 0.1, b = 0.1, GetRGB = function() return 1, 0.1, 0.1 end }
GREEN_FONT_COLOR = { r = 0.1, g = 1, b = 0.1, GetRGB = function() return 0.1, 1, 0.1 end }
NORMAL_FONT_COLOR_CODE, HIGHLIGHT_FONT_COLOR_CODE, FONT_COLOR_CODE_CLOSE = "|cffffd100", "|cffffffff", "|r"
RED_FONT_COLOR_CODE, GREEN_FONT_COLOR_CODE, GRAY_FONT_COLOR_CODE = "|cffff2020", "|cff20ff20", "|cff808080"
function CreateColor(r, g, b, a)
  return { r = r, g = g, b = b, a = a or 1, GetRGB = function(s) return s.r, s.g, s.b end, GetRGBA = function(s) return s.r, s.g, s.b, s.a end,
    WrapTextInColorCode = function(s, t) return string.format("|cff%02x%02x%02x%s|r", s.r * 255, s.g * 255, s.b * 255, t) end,
    GenerateHexColor = function(s) return string.format("ff%02x%02x%02x", s.r * 255, s.g * 255, s.b * 255) end }
end
function WrapTextInColorCode(t, hex) return "|c" .. hex .. t .. "|r" end

-- strings
CLOSE, OKAY, CANCEL, ACCEPT, YES, NO, NONE, DONE = "Close", "Okay", "Cancel", "Accept", "Yes", "No", "None", "Done"
SEARCH, FILTER, LEVEL, NAME, CLASS, ZONE, RESET, SETTINGS, DELETE, BACK = "Search", "Filter", "Level", "Name", "Class", "Zone", "Reset", "Settings", "Delete", "Back"
UNKNOWN, TOOLTIP_UNIT_LEVEL, LEVEL_GAINED = "Unknown", "Level %s", "Level %d"
ITEM_SOULBOUND, ITEM_BIND_ON_EQUIP, ITEM_BIND_ON_PICKUP = "Soulbound", "Binds when equipped", "Binds when picked up"
TANK, HEALER, DAMAGER = "Tank", "Healer", "Damage"
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
SECONDS_ABBR, MINUTES_ABBR, HOURS_ABBR = "%d sec", "%d min", "%d hr"
KEY_BINDING, NOT_BOUND = "Key Binding", "Not Bound"
FACTION_ALLIANCE, FACTION_HORDE = "Alliance", "Horde"
UISpecialFrames = {}
StaticPopupDialogs = {}
function StaticPopup_Show(which, a, b, data)
  local d = StaticPopupDialogs[which]
  PV.popup = d and { which = which, text = string.format(d.text or which, a or "", b or ""), button1 = d.button1, button2 = d.button2, data = data } or nil
  return nil
end
function StaticPopup_Hide() PV.popup = nil end
function StaticPopup_Visible() return nil end

-- string helpers of the game
strsplit = function(sep, s, n)
  local out, pos = {}, 1
  s = tostring(s or "")
  while true do
    local a, b = s:find(sep, pos, true)
    if not a or (n and #out == n - 1) then out[#out + 1] = s:sub(pos); break end
    out[#out + 1] = s:sub(pos, a - 1); pos = b + 1
  end
  return unpack(out)
end
strtrim = function(s, chars) s = tostring(s or ""); return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strjoin = function(sep, ...) return table.concat({ ... }, sep) end
strlower, strupper, strlen, strsub, strfind, strmatch, strrep, strbyte, strchar, format, gsub, gmatch =
  string.lower, string.upper, string.len, string.sub, string.find, string.match, string.rep, string.byte, string.char, string.format, string.gsub, string.gmatch
strlenutf8 = function(s) local _, n = tostring(s):gsub("[^\128-\191]", ""); return n end
tinsert, tremove, tContains, wipe = table.insert, table.remove, function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end, function(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
sort = table.sort
tInvert = function(t) local o = {} for k, v in pairs(t) do o[v] = k end return o end
CopyTable = function(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and CopyTable(v) or v end return o end
Mixin = function(o, ...) for i = 1, select("#", ...) do local m = select(i, ...); if type(m) == "table" then for k, v in pairs(m) do o[k] = v end end end return o end
CreateFromMixins = function(...) return Mixin({}, ...) end
floor, ceil, abs, min, max, mod, sqrt, random = math.floor, math.ceil, math.abs, math.min, math.max, math.fmod, math.sqrt, math.random
Clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
Round = function(v) return math.floor(v + 0.5) end
date, time = os.date, os.time
debugprofilestop = function() return os.clock() * 1000 end
debugstack = function() return debug.traceback() end
issecretvalue = function() return false end
scrub = function(...) return ... end
function GetTime() return PV.now end
function GetServerTime() return os.time() end
function GetTimePreferences() return "local" end
function GetGameTime() local t = os.date("*t"); return t.hour, t.min end
function SecondsToTime(s) s = math.floor(s or 0); local h, m = math.floor(s / 3600), math.floor(s % 3600 / 60); if h > 0 then return h .. " Hr " .. m .. " Min" end; return m .. " Min" end
function GetCoinTextureString(c)
  c = math.floor(c or 0)
  local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
  if s > 0 then out[#out + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
  if cp > 0 or #out == 0 then out[#out + 1] = cp .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
  return table.concat(out, " ")
end
GetMoneyString = GetCoinTextureString
function BreakUpLargeNumbers(n) local s = tostring(math.floor(n or 0)); local r = s:reverse():gsub("(%d%d%d)", "%1,"):reverse(); return (r:gsub("^,", "")) end
AbbreviateNumbers = function(n) return tostring(n) end
AbbreviateLargeNumbers = AbbreviateNumbers
function CreateAtlasMarkup(atlas, w, h) return "|A:" .. tostring(atlas) .. ":" .. (h or 0) .. ":" .. (w or 0) .. "|a" end
function CreateTextureMarkup(file, fw, fh, w, h) return "|T" .. tostring(file) .. ":" .. (h or 0) .. ":" .. (w or 0) .. "|t" end
function CreateSimpleTextureMarkup(file, w, h) return "|T" .. tostring(file) .. ":" .. (h or w or 0) .. ":" .. (w or 0) .. "|t" end

-- the player and units
local function isMe(u) return u == "player" or u == "Player" end
function UnitName(u) if isMe(u) then return ME.name, nil end; local p = PV.Party(u); if p then return p.name end end
function UnitNameUnmodified(u) if isMe(u) then return ME.name .. (ME.surname and (" " .. ME.surname) or ""), nil end; local p = PV.Party(u); if p then return p.name end end
function UnitFullName(u) if isMe(u) then return ME.name, ME.realm end; return UnitName(u) end
local CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
function UnitClass(u) if isMe(u) then local n = LOCALIZED_CLASS_NAMES_MALE[ME.class]; return n, ME.class, CLASS_IDS[ME.class] or 1 end; local p = PV.Party(u); if p then return p.class, p.class end end
function UnitClassBase(u) local _, c = UnitClass(u); return c end
function UnitRace(u) if isMe(u) then return ME.race, ME.race:gsub(" ", ""), 1 end end
function UnitLevel(u) if isMe(u) then return ME.level end; local p = PV.Party(u); return p and p.level or 0 end
function UnitEffectiveLevel(u) return UnitLevel(u) end
function UnitFactionGroup(u) return ME.faction, ME.faction end
function UnitGUID(u) if isMe(u) then return ME.guid end end
function UnitSex() return ME.sex end
function UnitExists(u) return isMe(u) or PV.Party(u) ~= nil end
function UnitIsPlayer(u) return UnitExists(u) end
function UnitIsUnit(a, b) return a == b end
function UnitIsDead() return false end
function UnitIsDeadOrGhost() return false end
function UnitIsGhost() return false end
function UnitIsConnected() return true end
function UnitIsAFK() return false end
function UnitIsInMyGuild() return false end
function UnitInParty() return false end
function UnitInRaid() return nil end
function UnitAffectingCombat() return false end
function UnitHealth() return 1000 end
function UnitHealthMax() return 1000 end
function UnitPower() return 100 end
function UnitPowerMax() return 100 end
function UnitPowerType() return 0, "MANA" end
function UnitXP() return ME.xp or 0 end
function UnitXPMax() return ME.xpMax or 1 end
function GetXPExhaustion() return nil end
function UnitOnTaxi() return false end
function UnitCanAttack() return false end
function UnitIsFriend() return true end
function UnitReaction() return 5 end
function UnitCreatureType() return nil end
function UnitClassification() return "normal" end
function UnitGroupRolesAssigned() return "NONE" end
function UnitPosition() return nil end
function UnitAura() return nil end
function UnitBuff() return nil end
function UnitDebuff() return nil end
function UnitIsGroupLeader() return false end
function UnitIsGroupAssistant() return false end
function UnitStat(_, i) local v = ({ 77, 79, 171, 261, 205 })[i] or 50; return v, v, 0, 0 end
function UnitArmor() return 1000, 1000 end
function UnitAttackPower() return 500, 0, 0 end
function UnitRangedAttackPower() return 0, 0, 0 end
function UnitAttackSpeed() return 2, 2 end
function UnitDamage() return 100, 150 end
function UnitResistance() return 0, 0, 0, 0 end
function GetPlayerInfoByGUID() return nil end
function GetRealmName() return ME.realm end
function GetNormalizedRealmName() return ME.realm end
function GetMoney() return ME.money end
function IsInGroup() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
function GetNumSubgroupMembers() return 0 end
function IsInGuild() return ME.guild ~= nil end
function GetGuildInfo(u) if isMe(u) and ME.guild then return ME.guild, "Member", 1 end end
function GetNumGuildMembers() return 0, 0, 0 end
function GetGuildRosterInfo() return nil end
function C_GuildInfo_GuildRoster() end
function GuildRoster() end
function InCombatLockdown() return false end
function IsResting() return true end
function IsFlying() return false end
function IsMounted() return false end
function IsSwimming() return false end
function IsFalling() return false end
function IsStealthed() return false end
function IsIndoors() return false end
function IsOutdoors() return true end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return ME.zone, "none", 0, "", 5, 0, false, 0, 0 end
function GetZoneText() return ME.zone end
function GetRealZoneText() return ME.zone end
function GetSubZoneText() return "" end
function GetMinimapZoneText() return ME.zone end
function GetZonePVPInfo() return "friendly" end
function IsShiftKeyDown() return PV.mods and PV.mods.shift or false end
function IsControlKeyDown() return PV.mods and PV.mods.ctrl or false end
function IsAltKeyDown() return PV.mods and PV.mods.alt or false end
function IsModifierKeyDown() return IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() end
function IsModifiedClick(what) if what == "CHATLINK" then return IsShiftKeyDown() end; if what == "DRESSUP" then return IsControlKeyDown() end; return false end
function IsMouselooking() return false end
function IsMouseButtonDown() return false end
function GetCursorPosition() return PV.mx or 0, PV.H - (PV.my or 0) end
function GetCursorInfo() return nil end
function ClearCursor() end
function GetScreenWidth() return PV.W end
function GetScreenHeight() return PV.H end
function GetPhysicalScreenSize() return PV.W, PV.H end
function GetCVar(k) return PV.cvars[k] end
function GetCVarBool(k) local v = PV.cvars[k]; return v == "1" or v == true end
function GetCVarDefault() return "0" end
function SetCVar(k, v) PV.cvars[k] = tostring(v) end
PV.cvars = { minimapZoom = "0", minimapInsideZoom = "0", rotateMinimap = "0", uiScale = "1", useUiScale = "0", autoLootDefault = "1", nameplateShowEnemies = "1" }
C_CVar = { GetCVar = GetCVar, SetCVar = SetCVar, GetCVarBool = GetCVarBool, GetCVarDefault = GetCVarDefault, RegisterCVar = noop }
function GetBuildInfo() return "1.15.8", "60000", "Dec 1 2026", 11508, "", "", 11508 end
function GetAddOnMetadata(addon, field) if field == "Version" then return "preview" end; if field == "Title" then return addon end end
function IsAddOnLoaded(name) return PV.loaded[name] == true, PV.loaded[name] == true end
function GetNumAddOns() return #PV.addonList end
function GetAddOnInfo(i) local n = type(i) == "number" and PV.addonList[i] or i; return n, n, "", true, "INSECURE", nil, nil end
function GetAddOnEnableState() return 2 end
function EnableAddOn() end
function DisableAddOn() end
function LoadAddOn(n) return PV.loaded[n] == true end
C_AddOns = { GetAddOnMetadata = GetAddOnMetadata, IsAddOnLoaded = IsAddOnLoaded, GetNumAddOns = GetNumAddOns, GetAddOnInfo = GetAddOnInfo,
  GetAddOnEnableState = GetAddOnEnableState, EnableAddOn = noop, DisableAddOn = noop, LoadAddOn = LoadAddOn, IsAddOnLoadOnDemand = retfalse,
  DoesAddOnExist = function(n) return PV.loaded[n] ~= nil end, SaveAddOns = noop }
function ReloadUI() PV.wantReload = true end
function PlaySound() end
function PlaySoundFile() end
function StopSound() end
SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
function hooksecurefunc(a, b, c)
  local t, name, fn = a, b, c
  if type(a) == "string" then t, name, fn = _G, a, b end
  local orig = rawget(t, name) or (type(t) == "table" and t[name])
  if type(orig) ~= "function" then return end
  t[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
function securecall(fn, ...) if type(fn) == "string" then fn = _G[fn] end; if fn then return fn(...) end end
function securecallfunction(fn, ...) return fn(...) end
function issecurevariable() return false end
function geterrorhandler() return PV.Report end
function seterrorhandler() end
function CallErrorHandler(e) PV.Report(e) end
function RegisterStateDriver() end
function UnregisterStateDriver() end
function InterfaceOptions_AddCategory() end
function InterfaceOptionsFrame_OpenToCategory() end
Settings = { RegisterCanvasLayoutCategory = function(f, name) return { GetID = function() return name end, ID = name } end, RegisterAddOnCategory = noop,
  OpenToCategory = noop, RegisterVerticalLayoutCategory = function(n) return { GetID = function() return n end }, {} end }
function SetBinding() return true end
function SetBindingClick() return true end
function SetOverrideBindingClick() end
function ClearOverrideBindings() end
function GetBindingKey() return nil end
function GetBindingText(k) return k or "" end
function SaveBindings() end
function GetCurrentBindingSet() return 1 end
function RegisterAddonMessagePrefix() return true end
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = noop, IsAddonMessagePrefixRegistered = function() return true end,
  GetChannelName = function() return 0 end }
function SendChatMessage() end
function SendAddonMessage() end
function JoinChannelByName() end
function GetChannelName() return 0 end
function GetChannelList() return end
function ChatFrame_AddMessageEventFilter() end
function ChatFrame_RemoveMessageEventFilter() end
function ChatFrame_OpenChat() end
function ChatEdit_InsertLink() return false end
function ChatEdit_GetActiveWindow() return nil end
DEFAULT_CHAT_FRAME = CreateFrame("Frame", "ChatFrame1", UIParent)
DEFAULT_CHAT_FRAME:SetSize(430, 120); DEFAULT_CHAT_FRAME:SetPoint("BOTTOMLEFT", 20, 120); DEFAULT_CHAT_FRAME:Hide()
DEFAULT_CHAT_FRAME.AddMessage = function(_, s) PV.Chat(s) end
SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME
NUM_CHAT_WINDOWS = 1
print = function(...) local t = { ... }; for i = 1, select("#", ...) do t[i] = tostring(t[i]) end; PV.Chat(table.concat(t, " ")) end
SlashCmdList = {}
hash_SlashCmdList = {}

-- timers
C_Timer = {}
function C_Timer.After(d, fn) PV.After(d, fn) end
local function ticker(d, fn, n)
  local h = { Cancel = function(self) self._t.cancelled = true end, IsCancelled = function(self) return self._t.cancelled == true end }
  h._t = PV.After(d, fn, n or true)
  h._t.handle = h
  return h
end
function C_Timer.NewTicker(d, fn, n) return ticker(d, fn, n) end
function C_Timer.NewTimer(d, fn) return ticker(d, fn, 1) end

-- items (names from the addon's data when it has them)
local function itemName(id)
  id = tonumber(id)
  if not id then return nil end
  local n = PV.ItemName and PV.ItemName(id)
  return n or ("Item " .. id)
end
function GetItemInfo(id)
  if type(id) == "string" then id = tonumber(id:match("item:(%d+)") or id) end
  if not id then return nil end
  local q = (id % 5) + 1
  local name = itemName(id)
  local hex = ITEM_QUALITY_COLORS[q].hex
  return name, hex .. "|Hitem:" .. id .. "::::::::60:::::|h[" .. name .. "]|h|r", q, 50, 45, "Armor", "Cloth", 1, "INVTYPE_CHEST", 134400, 1000, 4, 1, 0
end
function GetItemInfoInstant(id)
  if type(id) == "string" then id = tonumber(id:match("item:(%d+)") or id) end
  if not id then return nil end
  local loc = PV.ItemLoc(id)
  if loc == "INVTYPE_WEAPON" or loc == "INVTYPE_RANGED" then return id, "Weapon", "Mace", loc, 134400, 2, 4 end
  return id, "Armor", "Cloth", loc, 134400, 4, 1
end
-- where an item goes: from the slot it is worn in and the BiS lists; everything else is a chest
local LOC_OF = { head = "HEAD", neck = "NECK", shoulder = "SHOULDER", back = "CLOAK", chest = "CHEST", wrist = "WRIST", hands = "HAND", waist = "WAIST",
  legs = "LEGS", feet = "FEET", finger1 = "FINGER", finger2 = "FINGER", trinket1 = "TRINKET", trinket2 = "TRINKET", weapon = "WEAPON", offhand = "HOLDABLE", ranged = "RANGED" }
local BY_SLOT = { "HEAD", "NECK", "SHOULDER", "BODY", "CHEST", "WAIST", "LEGS", "FEET", "WRIST", "HAND", "FINGER", "FINGER", "TRINKET", "TRINKET", "CLOAK", "WEAPON", "HOLDABLE", "RANGED", "TABARD" }
local locs
function PV.ItemLoc(id)
  local E = rawget(_G, "Essential")
  if not locs and E and E.BIS_LISTS and PV.gear and next(PV.gear) then
    locs = {}
    for _, specs in pairs(E.BIS_LISTS) do for _, lists in pairs(specs) do for _, list in pairs(lists) do for slot, ids in pairs(list) do
      for _, i in ipairs(ids) do locs[math.abs(i)] = LOC_OF[slot] end
    end end end end
    for slot, w in ipairs(BY_SLOT) do local i = GetInventoryItemID("player", slot); if i then locs[i] = w end end
  end
  return "INVTYPE_" .. (locs and locs[id] or "CHEST")
end
-- made-up stats, always the same for an item
function PV.ItemStats(link)
  local id = tonumber(tostring(link):match("item:(%d+)") or link) or 0
  local out = { RESISTANCE0_NAME = 40 + id % 60, ITEM_MOD_STAMINA_SHORT = 4 + id % 14, ITEM_MOD_INTELLECT_SHORT = 3 + id % 17 }
  if id % 2 == 0 then out.ITEM_MOD_SPELL_POWER_SHORT = 8 + id % 23 else out.ITEM_MOD_SPIRIT_SHORT = 5 + id % 11 end
  if id % 3 == 0 then out.ITEM_MOD_CRIT_RATING_SHORT = 14 elseif id % 3 == 1 then out.ITEM_MOD_HIT_RATING_SHORT = 10 end
  return out
end
function GetItemIcon() return 134400 end
function GetItemCount() return 0 end
function GetItemSpell() return nil end
function GetItemStats(link) return PV.ItemStats(link) end
function GetItemQualityColor(q) local c = ITEM_QUALITY_COLORS[q or 1] or ITEM_QUALITY_COLORS[1]; return c.r, c.g, c.b, c.hex:sub(3) end
function IsEquippableItem() return true end
function IsEquippedItem() return false end
function GetInventoryItemLink() return nil end
function GetInventoryItemID() return nil end
function GetInventoryItemTexture() return nil end
function GetInventoryItemDurability() return nil end
function GetInventorySlotInfo(s) return ({ HeadSlot = 1, NeckSlot = 2, ShoulderSlot = 3, ShirtSlot = 4, ChestSlot = 5, WaistSlot = 6, LegsSlot = 7, FeetSlot = 8,
  WristSlot = 9, HandsSlot = 10, Finger0Slot = 11, Finger1Slot = 12, Trinket0Slot = 13, Trinket1Slot = 14, BackSlot = 15, MainHandSlot = 16,
  SecondaryHandSlot = 17, RangedSlot = 18, TabardSlot = 19 })[s] or 0 end
C_Item = {
  GetItemInfo = GetItemInfo, GetItemInfoInstant = GetItemInfoInstant, GetItemIconByID = function() return 134400 end,
  GetItemNameByID = function(id) return itemName(id) end, GetItemQualityByID = function(id) return ((tonumber(id) or 0) % 5) + 1 end,
  RequestLoadItemDataByID = noop, IsItemDataCachedByID = function() return true end, GetItemCount = GetItemCount, GetItemSpell = retnil,
  DoesItemExistByID = function() return true end, GetItemLink = retnil, GetItemQuality = function() return 1 end, IsEquippableItem = function() return true end,
  GetItemStats = GetItemStats, GetDetailedItemLevelInfo = function() return 50 end, GetCurrentItemLevel = function() return 50 end,
}
Item = { CreateFromItemID = function(_, id) return { ContinueOnItemLoad = function(_, fn) fn() end, GetItemName = function() return itemName(id) end,
  GetItemIcon = function() return 134400 end, GetItemLink = function() return select(2, GetItemInfo(id)) end, IsItemEmpty = retfalse, GetItemID = function() return id end,
  IsItemDataCached = function() return true end, GetItemQuality = function() return 1 end } end }
Item.CreateFromItemLink = function(_, l) return Item:CreateFromItemID(tonumber(tostring(l):match("item:(%d+)")) or 0) end
Spell = { CreateFromSpellID = function(_, id) return { ContinueOnSpellLoad = function(_, fn) fn() end, GetSpellName = function() return "Spell " .. id end,
  GetSpellDescription = function() return "" end, IsSpellEmpty = retfalse } end }
function GetSpellInfo(id) if not id then return nil end; return "Spell " .. tostring(id), nil, 136243, 0, 0, 0, tonumber(id) or 0 end
function GetSpellTexture() return 136243 end
function GetSpellLink(id) return "|cff71d5ff|Hspell:" .. tostring(id) .. "|h[Spell " .. tostring(id) .. "]|h|r" end
function GetSpellDescription() return "" end
function GetSpellCooldown() return 0, 0, 1 end
function IsSpellKnown() return false end
function IsPlayerSpell() return false end
function IsUsableSpell() return true end
function GetNumSpellTabs() return 0 end
function GetSpellTabInfo() return nil end
function GetSpellBookItemName() return nil end
C_Spell = { GetSpellName = function(id) return "Spell " .. tostring(id) end, GetSpellTexture = function() return 136243 end,
  GetSpellInfo = function(id) return { name = "Spell " .. tostring(id), iconID = 136243, spellID = id } end, GetSpellDescription = function() return "" end,
  RequestLoadSpellData = noop, IsSpellDataCached = function() return true end, GetSpellLink = GetSpellLink, GetSpellCooldown = function() return { startTime = 0, duration = 0, isEnabled = true } end,
  DoesSpellExist = function() return true end }
C_SpellBook = { IsSpellKnown = retfalse, GetNumSpellBookSkillLines = retzero }
function GetNumSkillLines() return 0 end
function GetSkillLineInfo() return nil end
function GetProfessions() return nil end
function GetProfessionInfo() return nil end
function GetNumTradeSkills() return 0 end
function GetTradeSkillLine() return "UNKNOWN", 0, 0 end
function GetCraftDisplaySkillLine() return nil end
function GetNumCrafts() return 0 end
function GetNumTalentTabs() return 3 end
function GetTalentTabInfo(i) return ({ "Tree 1", "Tree 2", "Tree 3" })[i], nil, 0, "" end
function GetNumTalents() return 0 end
function GetTalentInfo() return nil end
function GetUnspentTalentPoints() return 0 end
function UnitCharacterPoints() return 0, 0 end
function GetActiveTalentGroup() return 1 end
function GetNumTalentGroups() return 1 end
function GetStablePetInfo() return nil end
function GetNumStableSlots() return 0 end
function HasPetUI() return false end
function GetPetExperience() return 0, 1 end
function GetPetLoyalty() return nil end
function GetPetHappiness() return nil end
function PetHasActionBar() return false end

-- bags and money
C_Container = {
  GetContainerNumSlots = function(b) return (b == 0) and 16 or 0 end, GetContainerItemID = retnil, GetContainerItemInfo = retnil,
  GetContainerItemLink = retnil, GetContainerNumFreeSlots = function() return 10, 0 end, GetBagName = function() return "Backpack" end,
  UseContainerItem = noop, PickupContainerItem = noop, SortBags = noop, GetContainerItemCooldown = function() return 0, 0, 1 end,
  SetSortBagsRightToLeft = noop, GetSortBagsRightToLeft = retfalse, SetInsertItemsLeftToRight = noop,
}
GetContainerNumSlots, GetContainerItemID, GetContainerItemInfo, GetContainerItemLink = C_Container.GetContainerNumSlots, retnil, retnil, retnil
GetContainerNumFreeSlots = C_Container.GetContainerNumFreeSlots
NUM_BAG_SLOTS, NUM_BANKBAGSLOTS, BACKPACK_CONTAINER, BANK_CONTAINER, KEYRING_CONTAINER = 4, 6, 0, -1, -2
function GetBankSlotCost() return 1000 end
function GetNumBankSlots() return 0, false end
function GetMerchantNumItems() return 0 end
function GetNumLootItems() return 0 end
function GetLootSlotInfo() return nil end
function GetLootSlotLink() return nil end
function GetLootMethod() return "group", 0 end
function GetLootThreshold() return 2 end

-- quests
C_QuestLog = {
  IsQuestFlaggedCompleted = function(q) return PV.done[q] == true end, GetNumQuestLogEntries = function() return 0, 0 end,
  GetInfo = retnil, GetQuestIDForLogIndex = retnil, GetLogIndexForQuestID = retnil, GetQuestObjectives = function() return {} end,
  IsOnQuest = retfalse, GetTitleForQuestID = function(q) return nil end, IsComplete = retfalse, GetQuestTagInfo = retnil,
  GetQuestsCompleted = function() local o = {}; for q in pairs(PV.done) do o[#o + 1] = q end; return o end, RequestLoadQuestByID = noop,
  GetMaxNumQuestsCanAccept = function() return 25 end, GetQuestWatchType = retnil, GetSelectedQuest = retnil, SetSelectedQuest = noop,
  IsQuestFlaggedCompletedOnAccount = retfalse, GetAllCompletedQuestIDs = function() local o = {}; for q in pairs(PV.done) do o[#o + 1] = q end; return o end,
}
PV.done = {}
function IsQuestFlaggedCompleted(q) return PV.done[q] == true end
function GetQuestsCompleted(t) t = t or {}; for q in pairs(PV.done) do t[q] = true end; return t end
function GetNumQuestLogEntries() return 0, 0 end
function GetQuestLogTitle() return nil end
function GetQuestLogIndexByID() return 0 end
function GetQuestLogSelection() return 0 end
function SelectQuestLogEntry() end
function GetQuestLogQuestText() return "", "" end
function GetNumQuestLeaderBoards() return 0 end
function GetQuestLogLeaderBoard() return nil end
function GetQuestLogItemLink() return nil end
function GetQuestLink() return nil end
function GetQuestID() return 0 end
function GetQuestReward() end
function IsQuestComplete() return false end
function GetNumQuestWatches() return 0 end
function IsQuestWatched() return false end
function AddQuestWatch() end
function RemoveQuestWatch() end
function QuestLog_Update() end
function QuestLogFrame_Update() end
function GetQuestGreenRange() return 8 end
function GetQuestDifficultyColor(l) return { r = 1, g = 1, b = 0 } end
function GetDifficultyColor() return { r = 1, g = 1, b = 0 } end
C_QuestInfoSystem = {}
C_GossipInfo = { GetNumAvailableQuests = retzero, GetNumActiveQuests = retzero, GetAvailableQuests = function() return {} end, GetActiveQuests = function() return {} end,
  GetOptions = function() return {} end }
C_TaskQuest = {}

-- maps
local MAPS = { [947] = { name = "Azeroth", mapType = 0 }, [1414] = { name = "Kalimdor", mapType = 2, parentMapID = 947 }, [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 },
  [1453] = { name = "Stormwind City", mapType = 3, parentMapID = 1415 } }
C_Map = {
  GetMapInfo = function(id) local m = MAPS[id]; if m then return { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID or 0 } end
    return { mapID = id, name = (PV.MapName and PV.MapName(id)) or ("Map " .. tostring(id)), mapType = 3, parentMapID = 1415 } end,
  GetBestMapForUnit = function() return ME.map end, GetPlayerMapPosition = function() return { x = 0.5, y = 0.5, GetXY = function() return 0.5, 0.5 end } end,
  GetAreaInfo = function(id) return (PV.AreaName and PV.AreaName(id)) or ("Area " .. tostring(id)) end, GetMapChildrenInfo = function() return {} end,
  GetWorldPosFromMapPos = function() return 0, { x = 0, y = 0, GetXY = function() return 0, 0 end } end, GetMapRectOnMap = function() return 0, 1, 0, 1 end,
  GetMapArtLayers = function() return {} end, GetMapArtLayerTextures = function() return {} end, GetMapGroupID = retnil, GetMapLevels = retnil,
  GetFallbackWorldMapID = function() return 947 end, CanSetUserWaypointOnMap = retfalse, SetUserWaypoint = noop, ClearUserWaypoint = noop,
  HasUserWaypoint = retfalse, GetMapInfoAtPosition = retnil, GetMapExplorationInfo = function() return {} end, GetExploredMapTextures = function() return {} end,
  GetMapArtID = retzero, GetMapPosFromWorldPos = retnil, GetMapLinksForMap = function() return {} end,
}
C_MapExplorationInfo = { GetExploredMapTextures = function() return {} end, GetExploredAreaIDsAtPosition = function() return {} end }
C_Minimap = { GetNumTrackingTypes = retzero, GetTrackingInfo = retnil }
function GetPlayerFacing() return 0 end
function Minimap_SetPing() end
function GetMinimapShape() return "ROUND" end
WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
WorldMapFrame:Hide()
WorldMapFrame.ScrollContainer = CreateFrame("Frame", nil, WorldMapFrame)
WorldMapFrame.ScrollContainer.Child = CreateFrame("Frame", nil, WorldMapFrame.ScrollContainer)
WorldMapFrame.GetMapID = function() return ME.map end
WorldMapFrame.SetMapID = noop
WorldMapFrame.AddDataProvider = function(self, p) p.owningMap = self end
WorldMapFrame.RemoveAllPinsByTemplate = noop
WorldMapFrame.AcquirePin = function() local f = CreateFrame("Frame"); f.OnReleased = noop; f.SetPosition = noop; return f end
WorldMapFrame.RemovePin = noop
WorldMapFrame.GetCanvas = function(self) return self.ScrollContainer.Child end
WorldMapFrame.RemoveDataProvider = noop
WorldMapFrame.RegisterCallback = noop
WorldMapFrame.overlayFrames = {}
WorldMapFrame.pinPools = {}
WorldMapFrame.dataProviders = {}
WorldMapFrame.EnumeratePinsByTemplate = function() return function() return nil end end
Minimap = CreateFrame("Frame", "Minimap", UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", -20, -20)
do -- a plain round minimap (the game's map is not here), so the buttons around it sit where they do in the game
  local t = Minimap:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); t:SetColorTexture(0.10, 0.13, 0.10, 0.9)
  local m = Minimap:CreateMaskTexture(); m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); t:AddMaskTexture(m)
  local n = Minimap:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); n:SetPoint("BOTTOM", Minimap, "TOP", 0, 4); n:SetText("Minimap")
end
Minimap.GetZoom = retzero
Minimap.SetZoom = noop
Minimap.GetZoomLevels = function() return 6 end
MinimapCluster = CreateFrame("Frame", "MinimapCluster", UIParent)
MinimapBackdrop = CreateFrame("Frame", "MinimapBackdrop", Minimap)

-- Blizzard frames the addon hooks or skins (hidden; just there)
for _, n in ipairs({ "GameMenuFrame", "CharacterFrame", "PaperDollFrame", "SpellBookFrame", "QuestLogFrame", "QuestFrame", "GossipFrame",
  "MerchantFrame", "BankFrame", "MailFrame", "AuctionFrame", "TradeSkillFrame", "CraftFrame", "ClassTrainerFrame", "LootFrame", "TalentFrame",
  "PlayerTalentFrame", "FriendsFrame", "GuildFrame", "CommunitiesFrame", "PVEFrame", "LFGParentFrame", "PetStableFrame", "TaxiFrame",
  "ContainerFrame1", "ContainerFrame2", "ContainerFrame3", "ContainerFrame4", "ContainerFrame5", "PlayerFrame", "TargetFrame", "PartyMemberFrame1",
  "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight", "ObjectiveTrackerFrame", "QuestWatchFrame",
  "ChatFrame1EditBox", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "DressUpFrame", "InspectFrame", "TimeManagerClockButton",
  "QuestLogDetailScrollFrame", "QuestLogListScrollFrame", "QuestNPCModel", "UIErrorsFrame", "ZoneTextFrame", "SubZoneTextFrame", "BuffFrame",
  "CastingBarFrame", "StaticPopup1", "ColorPickerFrame", "OpacitySliderFrame", "SettingsPanel", "InterfaceOptionsFrame", "KeyBindingFrame",
  "VideoOptionsFrame", "AddonList", "MiniMapTracking", "MiniMapMailFrame", "GameTimeFrame", "MinimapZoomIn", "MinimapZoomOut",
  "MinimapZoneTextButton", "MinimapBorderTop", "MainMenuBarArtFrame", "WorldStateScoreFrame", "ReputationFrame", "SkillFrame", "HonorFrame",
  "PVPFrame", "GuildBankFrame", "RaidFrame", "QuestLogDetailFrame" }) do
  if not rawget(_G, n) then local f = CreateFrame("Frame", n, UIParent); f:Hide() end
end
UIErrorsFrame.AddMessage = function(_, s) PV.Chat("|cffff4040" .. tostring(s) .. "|r") end
GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
GameTooltip:Hide()
ItemRefTooltip.SetHyperlink = noop
ColorPickerFrame.GetColorRGB = function() return 1, 1, 1 end
ColorPickerFrame.SetupColorPickerAndShow = noop
function ShowUIPanel(f) if f then f:Show() end end
function HideUIPanel(f) if f then f:Hide() end end
function ToggleFrame(f) if f then f:SetShown(not f:IsShown()) end end
function CloseDropDownMenus() end
function ToggleDropDownMenu() end
function UIDropDownMenu_Initialize() end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton() end
function UIDropDownMenu_SetWidth() end
function UIDropDownMenu_SetText() end
function EasyMenu() end
MenuUtil = { CreateContextMenu = function(owner, gen) PV.menu = { owner = owner, gen = gen } end, CreateCheckbox = noop }
function DressUpItemLink() end
function SetItemRef() end
function HandleModifiedItemClick() return false end
function SetPortraitTexture() end
function SetPortraitToTexture() end
function PanelTemplates_SetNumTabs() end
function PanelTemplates_SetTab() end
function PanelTemplates_TabResize() end
function PanelTemplates_UpdateTabs() end
function FauxScrollFrame_Update() end
function FauxScrollFrame_GetOffset() return 0 end
function FauxScrollFrame_OnVerticalScroll() end
function ScrollFrame_OnLoad() end
function GameTooltip_Hide() GameTooltip:Hide() end
function GameTooltip_SetDefaultAnchor(t, o) t:SetOwner(o or UIParent, "ANCHOR_CURSOR") end
function GetMouseFocus() return PV.hover end
function GetMouseFoci() return { PV.hover } end
function CursorUpdate() end
function ResetCursor() end
function SetCursor() end
function IsInteractingWithNpcOfType() return false end
function CanInspect() return false end
function NotifyInspect() end
function ClearInspectPlayer() end
function GetFramerate() return 60 end
function GetNetStats() return 0, 0, 30, 30 end
function GetFileIDFromPath() return nil end
function GetAchievementInfo() return nil end
function GetStatistic() return "--" end
function GetNumFactions() return 0 end
function GetFactionInfo() return nil end
function GetFactionInfoByID() return nil end
function GetWatchedFactionInfo() return nil end
function GetNumRaidMembers() return 0 end
function GetNumPartyMembers() return 0 end
function GetRaidRosterInfo() return nil end
function GetPartyLeaderIndex() return 0 end
function GetSavedInstanceInfo() return nil end
function GetNumSavedInstances() return 0 end
function RequestRaidInfo() end
function GetDifficultyInfo() return "Normal" end
function GetNumMacros() return 0, 0 end
function GetTaxiMapID() return nil end
function NumTaxiNodes() return 0 end
function GetActionInfo() return nil end
function GetActionTexture() return nil end
function HasAction() return false end
function GetShapeshiftFormInfo() return nil end
function GetNumShapeshiftForms() return 0 end
function GetPetActionInfo() return nil end
function GetMirrorTimerInfo() return nil end
function GetTotemInfo() return nil end
function GetWeaponEnchantInfo() return nil end
function GetCombatRating() return 0 end
function GetCritChance() return 5 end
function GetDodgeChance() return 5 end
function GetParryChance() return 5 end
function GetBlockChance() return 5 end
function GetRangedCritChance() return 5 end
function GetSpellCritChance() return 5 end
function GetSpellBonusDamage() return 364 end
function GetSpellBonusHealing() return 389 end
function GetManaRegen() return 33.9, 17.9 end
function GetHitModifier() return 0 end
function GetSpellHitModifier() return 0 end
function GetExpertise() return 0 end
function GetArmorPenetration() return 0 end
function GetAttackPowerForStat(i, v) return i == 1 and v * 2 or 0 end
function GetCritChanceFromStat(_, v) return v / 2000 end
function GetSpellCritChanceFromStat(_, v) return v / 6000 end
function GetDodgeChanceFromAttribute() return 0.0395 end
function UnitHPPerStamina() return 10 end
function GetRestState() return 1 end
function GetPVPLifetimeStats() return 0, 0 end
function GetHonorCurrency() return 0 end
function GetArenaCurrency() return 0 end
function GetCurrencyInfo() return nil end
C_CurrencyInfo = { GetCurrencyInfo = retnil, GetCurrencyListSize = retzero }
C_Texture = { GetAtlasInfo = function(n) return { width = 16, height = 16, file = n, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 } end }
C_PartyInfo = { IsPartyFull = retfalse, LeaveParty = noop, InviteUnit = noop, GetMinItemLevel = retzero }
C_LFGList = { GetActiveEntryInfo = retnil, HasActiveEntryInfo = retfalse, GetSearchResults = function() return 0, {} end }
C_FriendList = { GetNumFriends = retzero, GetFriendInfoByIndex = retnil, IsFriend = retfalse, GetNumWhoResults = retzero, SendWho = noop, SetWhoToUi = noop }
C_GuildInfo = { GuildRoster = noop, IsGuildOfficer = retfalse, CanViewOfficerNote = retfalse, GetGuildRankOrder = retzero }
C_Club = { GetClubInfo = retnil }
C_PlayerInfo = { GetPlayerMythicPlusRatingSummary = retnil, IsPlayerInChromieTime = retfalse, GUIDIsPlayer = function() return true end,
  GetClass = function() return LOCALIZED_CLASS_NAMES_MALE[ME.class], ME.class, 1 end }
C_DateAndTime = { GetCurrentCalendarTime = function() local t = os.date("*t"); return { year = t.year, month = t.month, monthDay = t.day, weekday = t.wday, hour = t.hour, minute = t.min } end,
  GetServerTimeLocal = function() return os.time() end, GetSecondsUntilDailyReset = function() return 36000 end, GetSecondsUntilWeeklyReset = function() return 300000 end }
C_Calendar = { GetDate = C_DateAndTime.GetCurrentCalendarTime, GetNumDayEvents = retzero, OpenCalendar = noop }
C_EquipmentSet = { GetEquipmentSetIDs = function() return {} end }
C_TradeSkillUI = { GetTradeSkillLine = retnil, GetAllRecipeIDs = function() return {} end, IsTradeSkillReady = retfalse }
C_PetJournal = {}
C_MountJournal = { GetNumMounts = retzero }
C_ToyBox = {}
C_Seasons = { HasActiveSeason = retfalse, GetActiveSeason = retnil }
C_GameRules = { IsHardcoreActive = retfalse }
C_UnitAuras = { GetAuraDataByIndex = retnil, GetPlayerAuraBySpellID = retnil, GetBuffDataByIndex = retnil, GetDebuffDataByIndex = retnil }
C_NamePlate = { GetNamePlateForUnit = retnil, GetNamePlates = function() return {} end }
C_VoiceChat = {}
C_Console = {}
C_Social = {}
C_StorePublic = { IsEnabled = retfalse }
C_BattleNet = {}
BNGetNumFriends = function() return 0, 0 end
C_Engraving = { IsEngravingEnabled = retfalse }
C_ClassTrainer = {}
C_Reputation = { GetNumFactions = retzero, GetFactionDataByIndex = retnil, GetWatchedFactionData = retnil }
C_SkillInfo = {}
C_ItemSocketInfo = {}
C_LootHistory = { GetNumItems = retzero }
C_Loot = {}
C_ScenarioInfo = {}
C_Housing = nil
C_EncounterJournal = nil
C_DamageMeter = nil
Enum = setmetatable({ ItemQuality = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Artifact = 6, Heirloom = 7 },
  ItemClass = { Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4, Reagent = 5, Projectile = 6, Tradegoods = 7, Recipe = 9, Quiver = 11, Questitem = 12, Key = 13, Miscellaneous = 15 },
  UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 }, PowerType = { Mana = 0, Rage = 1, Energy = 3 },
  BagIndex = { Backpack = 0, Bank = -1, Keyring = -2 } }, { __index = function(t, k) local v = setmetatable({}, { __index = function() return 0 end }); rawset(t, k, v); return v end })
EventRegistry = { RegisterCallback = noop, UnregisterCallback = noop, TriggerEvent = noop, RegisterFrameEventAndCallback = noop }
CallbackRegistryMixin = { OnLoad = noop, RegisterCallback = noop, TriggerEvent = noop, GenerateCallbackEvents = noop }
TooltipDataProcessor = { AddTooltipPostCall = noop }
function GetClassColor(c) local x = RAID_CLASS_COLORS[c] or RAID_CLASS_COLORS.PRIEST; return x.r, x.g, x.b, x.colorStr end
function GetClassInfo(i) local c = CLASS_SORT_ORDER[i]; if c then return LOCALIZED_CLASS_NAMES_MALE[c], c, i end end
function GetNumClasses() return #CLASS_SORT_ORDER end
C_CreatureInfo = { GetClassInfo = function(i) local c = CLASS_SORT_ORDER[i]; if c then return { className = LOCALIZED_CLASS_NAMES_MALE[c], classFile = c, classID = i } end end,
  GetRaceInfo = function() return { raceName = ME.race, clientFileString = ME.race } end }
function FormatLargeNumber(n) return BreakUpLargeNumbers(n) end
function GetRelativeDifficultyColor() return { r = 1, g = 1, b = 0 } end
function UnitIsTapDenied() return false end
function GetCombatRatingBonus() return 0 end
function GetShieldBlock() return 0 end
function GetSpellPenetration() return 0 end
function GetRangedHaste() return 0 end
function GetMeleeHaste() return 0 end
function UnitSpellHaste() return 0 end

-- people in the made-up group (none by default)
PV.party = {}
function PV.Party(u) local i = type(u) == "string" and tonumber(u:match("^party(%d)$") or u:match("^raid(%d+)$")); return i and PV.party[i] end

-- more of the game's globals
WOW_PROJECT_MAINLINE, WOW_PROJECT_CLASSIC, WOW_PROJECT_BURNING_CRUSADE_CLASSIC, WOW_PROJECT_WRATH_CLASSIC, WOW_PROJECT_CATACLYSM_CLASSIC, WOW_PROJECT_MISTS_CLASSIC = 1, 2, 5, 11, 14, 19
WOW_PROJECT_ID = WOW_PROJECT_CLASSIC
function IsLoggedIn() return true end
function GetMaxPlayerLevel() return 60 end
function GetMaxLevelForPlayerExpansion() return 60 end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
NUM_CONTAINER_FRAMES, NUM_GROUP_LOOT_FRAMES = 13, 4
BOOKTYPE_SPELL, BOOKTYPE_PET = "spell", "pet"
MapCanvasDataProviderMixin = { OnAdded = noop, OnRemoved = noop, RemoveAllData = noop, RefreshAllData = noop, GetMap = function(self) return self.owningMap end }
MapCanvasPinMixin = { OnLoad = noop, SetPosition = noop, UseFrameLevelType = noop }
function CreateVector2D(x, y) return { x = x or 0, y = y or 0, GetXY = function(s) return s.x, s.y end, SetXY = function(s, a, b) s.x, s.y = a, b end } end
function CreateFramePool() local p = { active = {} }; function p:Acquire() local f = CreateFrame("Frame"); self.active[f] = true; return f, true end; function p:Release(f) self.active[f] = nil; f:Hide() end; function p:ReleaseAll() for f in pairs(self.active) do f:Hide() end; self.active = {} end; function p:EnumerateActive() return pairs(self.active) end; return p end
function CreateTexturePool(parent, layer) local p = { active = {} }; function p:Acquire() local t = parent:CreateTexture(nil, layer); self.active[t] = true; return t, true end; function p:Release(t) self.active[t] = nil; t:Hide() end; function p:ReleaseAll() for t in pairs(self.active) do t:Hide() end; self.active = {} end; return p end
function SetItemButtonCount() end
function SetItemButtonTexture() end
function GameTooltip_ShowCompareItem() end
function Logout() end
function Quit() end
function CancelLogout() end
function ForceQuit() end
function TakeTaxiNode() end
function ContainerFrame_Update() end
function UpdateContainerFrameAnchors() end
function UpdateUIPanelPositions() end
function ActionButton_ShowOverlayGlow() end
function ActionButton_HideOverlayGlow() end

-- your character's quest log, gear and skills from the saved data (preview.py fills PV.qlog / PV.gear / PV.profs)
PV.qlog, PV.gear, PV.profs = PV.qlog or {}, PV.gear or {}, PV.profs or {}
local function qtitle(id) local Q = rawget(_G, "Essential"); local n = Q and Q.Quests and Q.Quests.Name and Q.Quests.Name(id); return n or ("Quest " .. id) end
function GetNumQuestLogEntries() return #PV.qlog, #PV.qlog end
C_QuestLog.GetNumQuestLogEntries = GetNumQuestLogEntries
function GetQuestLogTitle(i) local e = PV.qlog[i]; if e then return qtitle(e.id), 60, 0, false, false, e.ready and 1 or nil, 1, e.id end end
C_QuestLog.GetInfo = function(i) local e = PV.qlog[i]; if e then return { questID = e.id, title = qtitle(e.id), isComplete = e.ready, isHeader = false, level = 60 } end end
C_QuestLog.GetQuestIDForLogIndex = function(i) local e = PV.qlog[i]; return e and e.id end
C_QuestLog.GetLogIndexForQuestID = function(q) for i, e in ipairs(PV.qlog) do if e.id == q then return i end end end
GetQuestLogIndexByID = function(q) return C_QuestLog.GetLogIndexForQuestID(q) or 0 end
C_QuestLog.IsOnQuest = function(q) return C_QuestLog.GetLogIndexForQuestID(q) ~= nil end
C_QuestLog.IsComplete = function(q) for _, e in ipairs(PV.qlog) do if e.id == q then return e.ready end end return false end
IsQuestComplete = function(i) local e = PV.qlog[i]; return e and e.ready or false end
local SLOTS = { "HeadSlot", "NeckSlot", "ShoulderSlot", "ShirtSlot", "ChestSlot", "WaistSlot", "LegsSlot", "FeetSlot", "WristSlot", "HandsSlot",
  "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot", "BackSlot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot", "TabardSlot" }
local function gearAt(slot) local g = PV.gear[slot] or PV.gear[SLOTS[slot] or ""]; return type(g) == "string" and g or nil end
function GetInventoryItemLink(u, slot) local g = u == "player" and gearAt(slot); if g then local id = tonumber(g:match("item:(%d+)") or g:match("^(%d+)")); if id then return select(2, GetItemInfo(id)):gsub("item:%d+[^|]*", "item:" .. g:gsub("^item:", "")) end end end
function GetInventoryItemID(u, slot) local g = u == "player" and gearAt(slot); return g and tonumber(g:match("item:(%d+)") or g:match("^(%d+)")) end
function GetInventoryItemTexture(u, slot) return GetInventoryItemID(u, slot) and 134400 or nil end
function GetNumSkillLines() return #PV.profs end
function GetSkillLineInfo(i) local p = PV.profs[i]; if p then return p[1] or p.name, false, true, p[2] or p.rank or 0, 0, 0, p[3] or p.max or 0, false, 0, 0, 0, 0, "" end end
