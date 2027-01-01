"""Minimal WoW API stand-in for running Essential's Lua under Lua 5.1 (lupa)."""
import os

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ESS = os.path.join(ROOT, "addons", "Essential")

MOCK = r"""
local state = { done = {}, log = {}, level = 60, faction = "Alliance", class = "WARRIOR", bags = {} }
WOW = state
local function noop() end
local frameMeta
frameMeta = { __index = function(t, k)
  if k == "SetScript" then return function(self, ev, fn) rawset(self, "_scripts", rawget(self, "_scripts") or {}); self._scripts[ev] = fn end end
  if k == "GetScript" then return function(self, ev) return self._scripts and self._scripts[ev] end end
  if k == "RegisterEvent" then return function(self, ev) rawset(self, "_events", rawget(self, "_events") or {}); self._events[ev] = true end end
  if k == "CreateFontString" or k == "CreateTexture" then return function() return setmetatable({}, frameMeta) end end
  if k == "GetText" then return function(self) return rawget(self, "_text") end end
  if k == "SetText" then return function(self, s) rawset(self, "_text", s) end end
  if k == "IsShown" then return function() return true end end
  if k == "GetName" then return function() return nil end end
  if k == "GetWidth" or k == "GetHeight" then return function() return 400 end end
  if type(k) == "string" and k:match("^%u") then return noop end -- methods; plain fields stay nil like real frames
  return nil
end }
CREATED = {}
function CreateFrame(kind, name, parent, template)
  local f = setmetatable({ _kind = kind, _name = name }, frameMeta)
  CREATED[#CREATED + 1] = f
  if name then _G[name] = f end
  return f
end
UIParent = CreateFrame("Frame", "UIParent")
function UnitFactionGroup() return state.faction end
function UnitClass() return state.class, state.class end
function UnitLevel() return state.level end
function UnitName() return "Tester" end
function GetLocale() return "enUS" end
function GetTime() return 0 end
function hooksecurefunc(a, b, c)
  local t, name, fn = a, b, c
  if type(a) == "string" then t, name, fn = _G, a, b end
  local orig = t[name]
  t[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
C_QuestLog = {
  IsQuestFlaggedCompleted = function(q) return state.done[q] == true end,
  GetNumQuestLogEntries = function() return #state.log end,
  GetInfo = function(i) local e = state.log[i]; return e and { questID = e.id, isComplete = e.complete, isHeader = false } end,
}
C_Container = {
  GetContainerNumSlots = function(bag) return state.bags[bag] and #state.bags[bag] or 0 end,
  GetContainerItemID = function(bag, slot) return state.bags[bag] and state.bags[bag][slot] end,
}
C_Map = {
  GetAreaInfo = function(id) return "Area" .. id end,
  GetMapInfo = function(id) return { name = "Map" .. id } end,
}
C_Timer = { After = function(_, fn) fn() end }
GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
GameTooltip._lines = {}
GameTooltip.AddLine = function(self, s) self._lines[#self._lines + 1] = s end
GameTooltip.AddDoubleLine = function(self, a, b) self._lines[#self._lines + 1] = a .. " " .. tostring(b) end
GameTooltip.GetItem = function(self) return "item", "item:" .. tostring(self._item or 0) end
GameTooltip.Show = noop
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) PRINTED = (PRINTED or "") .. s .. "\n" end }
print = function(...) local t = {...}; for i = 1, select("#", ...) do t[i] = tostring(t[i]) end; PRINTED = (PRINTED or "") .. table.concat(t, " ") .. "\n" end
"""


def resolve(rel):
    """A path of the Essential addon; files of the modules (addons/Essential_<Name>/, tools/modules/split.py) keep their
    path inside the module folder, so an old path is found there too."""
    if os.path.isabs(rel):
        return rel
    path = os.path.join(ESS, rel)
    if os.path.exists(path):
        return path
    base = os.path.dirname(ESS)
    for name in sorted(os.listdir(base)):
        if name.startswith("Essential_"):
            p = os.path.join(base, name, rel)
            if os.path.exists(p):
                return p
    return path


class Env:
    def __init__(self, flt=None):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(MOCK)
        self.g = self.lua.globals()
        self.flt = flt if flt is not None else self.lua.table()
        self.g.Essential = self.flt  # (Data.lua: _G.Essential = FLT - the modules reach the core through it)
        self.state = self.g.WOW
        # the core's FLT.Ess and its settings helper FLT.Ess.Sub, the bag and quest log helpers, as Data.lua makes them
        data = open(os.path.join(ESS, "Data.lua"), encoding="utf-8").read().replace("\r\n", "\n")
        sub = data[data.index("function FLT.Ess.Sub("):]
        sub = sub[:sub.index("-- Keep the visible product name")]
        self.lua.eval("function(FLT, src) FLT.Ess = FLT.Ess or {}; local f = assert(loadstring('local FLT = ...\\n' .. src)); f(FLT) end")(self.flt, sub)
        # the core's FLT.SafeCall logs an error and goes on; here it is raised
        self.lua.eval("function(FLT) FLT.SafeCall = FLT.SafeCall or function(_, fn, ...) return fn(...) end end")(self.flt)
        # colours as they are written (UI/Widgets.lua)
        self.lua.eval("function(FLT) FLT.SkinC = FLT.SkinC or function(...) return ... end end")(self.flt)

    def load(self, rel, addon="Essential"):
        path = resolve(rel)
        with open(path, encoding="utf-8-sig") as fh:
            src = fh.read()
        fn = self.g.loadstring(src, "@" + rel)
        if isinstance(fn, tuple):
            raise SyntaxError(fn[1])
        return fn(addon, self.flt)

    def run(self, code):
        """Run Lua with FLT bound as a local; returns the chunk's results."""
        fn = self.g.loadstring("local FLT = ...\n" + code)
        if isinstance(fn, tuple):
            raise SyntaxError(fn[1])
        return fn(self.flt)

    def set(self, path, values):
        t = self.lua.table()
        for k, v in values.items():
            t[k] = v
        self.state[path] = t

    def lua_list(self, xs):
        t = self.lua.table()
        for i, x in enumerate(xs, 1):
            t[i] = x
        return t

    @staticmethod
    def pylist(t):
        return [t[i] for i in range(1, len(t) + 1)] if t is not None else []
