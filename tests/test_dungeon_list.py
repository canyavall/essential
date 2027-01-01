"""The Dungeons & Raids page built whole in the mock game (2026-12-21: list only, a Runs column instead of Level, a level
bracket on the left shows only that bracket)."""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env, ESS  # noqa: E402

# more of the game for loading the whole addon: any unknown global API is a no-op
MOCK = r"""
-- more of the game for loading the whole addon: any unknown global API is a no-op function / table
local noop = function() end
local auto
auto = setmetatable({}, { __index = function(t, k) return noop end, __call = noop })
setmetatable(_G, { __index = function(_, k)
  if type(k) == "string" and k:match("^C_") then local t = setmetatable({}, { __index = function() return noop end }); rawset(_G, k, t); return t end
  if type(k) == "string" and k:match("^%u") and not k:match("^[%u_%d]+$") then return noop end
  return nil
end })
time = os.time; date = os.date
strsplit = function(sep, s) local out = {}; for p in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = p end; return unpack(out) end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strjoin = function(sep, ...) return table.concat({...}, sep) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove, tContains = table.insert, table.remove, function(t, v) for _, x in ipairs(t) do if x == v then return true end end end
format = string.format; strlower = string.lower; strupper = string.upper; strsub = string.sub; strlen = string.len; strfind = string.find; gsub = string.gsub; strrep = string.rep
floor, ceil, abs, max, min, sqrt, random = math.floor, math.ceil, math.abs, math.max, math.min, math.sqrt, math.random
bit = bit or { band = function() return 0 end, bor = function() return 0 end, lshift = function() return 0 end, rshift = function() return 0 end }
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return 0 end }) end })
LibStub = nil
TooltipComparisonManager = setmetatable({}, { __index = function() return function() end end })
"""
FRAMES = r"""
local frameMeta = getmetatable(UIParent)
local old = frameMeta.__index
frameMeta.__index = function(t, k)
  if k == "CreateMaskTexture" or k == "CreateLine" then return function() return setmetatable({}, frameMeta) end end
  if k == "Show" then return function(self) rawset(self, "_hidden", false) end end
  if k == "Hide" then return function(self) rawset(self, "_hidden", true) end end
  if k == "SetShown" then return function(self, v) rawset(self, "_hidden", not v) end end
  if k == "IsShown" or k == "IsVisible" then return function(self) return not rawget(self, "_hidden") end end
  if k == "GetStringWidth" or k == "GetStringHeight" then return function() return 40 end end
  if k == "GetVerticalScrollRange" or k == "GetVerticalScroll" or k == "GetFrameLevel" then return function() return 0 end end
  if k == "GetTop" or k == "GetBottom" or k == "GetLeft" or k == "GetRight" then return function() return nil end end
  if k == "GetChecked" then return function(self) return rawget(self, "_checked") end end
  if k == "SetChecked" then return function(self, v) rawset(self, "_checked", v) end end
  return old(t, k)
end
C_Timer = { After = function() end, NewTicker = function() return { Cancel = function() end } end, NewTimer = function() return { Cancel = function() end } end }
"""


def toc_files():
    def xml(rel):
        out = []
        d = os.path.dirname(rel)
        for kind, f in re.findall(r'<(Script|Include) file="([^"]+)"', open(os.path.join(ESS, rel), encoding="utf-8").read()):
            p = os.path.join(d, f.replace("\\", "/")).replace("\\", "/")
            out += xml(p) if kind == "Include" else [p]
        return out
    out = []
    for line in open(os.path.join(ESS, "Essential.toc"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            p = line.replace("\\", "/")
            out += xml(p) if p.endswith(".xml") else [p]
    return out


class DungeonListTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        env = Env()
        env.lua.execute(MOCK)
        for f in toc_files():
            try:
                env.load(f)
            except Exception:
                pass  # gaps of the mock game elsewhere in the addon
        env.lua.execute(FRAMES)
        env.run("""if type(OneForAllDB) ~= "table" then OneForAllDB = {} end
          OneForAllCharDB = { runs = { { key = "wc", done = true }, { key = "wc" } } }
          for _, p in ipairs(FLT.UI.panels) do if p.key == "dungeons" then p.create(UIParent) end end
          FLT.UI.RefreshDungeonList()""")
        cls.env = env

    def test_runs_column_and_bracket_filter(self):
        out = self.env.run(r"""
  local function up(fn, name) local i = 1; while true do local n, v = debug.getupvalue(fn, i); if not n then return end; if n == name then return v end; i = i + 1 end end
  local browse = up(FLT.UI.RefreshDungeonList, "browse")
  local relayout = up(FLT.UI.RefreshDungeonList, "relayout")
  local rows, only, secs = up(up(relayout, "countRuns"), "browseRows"), up(relayout, "onlyBracket"), up(relayout, "sections")
  local out = {}
  for _, e in ipairs(rows) do
    if e.dungeon.key == "wc" or e.dungeon.key == "dm" or e.dungeon.key == "rfc" then out[#out + 1] = e.dungeon.key .. "=" .. tostring(e.runsText:GetText()) .. "/" .. tostring(e.runsDone) end
  end
  local function shown() local n, ids = 0, {} for _, s in pairs(secs) do if s.y then n = n + 1; ids[#ids + 1] = s.bracket.id end end table.sort(ids); return n .. " [" .. table.concat(ids, ",") .. "]" end
  out[#out + 1] = "all: " .. shown()
  -- click the second bracket entry on the left
  local nav = {}
  for _, f in ipairs(CREATED) do if f.sec and f._scripts and f._scripts.OnClick then nav[#nav + 1] = f end end
  out[#out + 1] = "nav entries: " .. #nav
  local b = nav[2]
  if b then
    b._scripts.OnClick(b); out[#out + 1] = "picked " .. b.sec.bracket.id .. ": " .. shown()
    b._scripts.OnClick(b); out[#out + 1] = "again: " .. shown()
    b._scripts.OnClick(b); browse._setView("dungeons"); out[#out + 1] = "Dungeons clicked: " .. shown()
  end
  return table.concat(out, "\n")
""")
        self.assertIn("rfc=-/0", out)          # no runs: a dash
        self.assertIn("wc=2/1", out)           # two runs, one completed
        self.assertIn("all: 5 ", out)
        self.assertIn("picked 20: 1 [20]", out)  # a bracket on the left: only that one
        self.assertIn("again: 5 ", out)          # the same again: every bracket
        self.assertIn("Dungeons clicked: 5 ", out)

    def test_runs_open_the_history_of_that_dungeon(self):
        r = self.env.run(r"""
          local function up(fn, name) local i = 1; while true do local n, v = debug.getupvalue(fn, i); if not n then return end; if n == name then return v end; i = i + 1 end end
          OneForAllCharDB.runs = { { key = "wc", done = true, t0 = 1 }, { key = "wc", t0 = 2 }, { key = "rfc", t0 = 3 } }
          local relayout = up(FLT.UI.RefreshDungeonList, "relayout")
          local rows = up(up(relayout, "countRuns"), "browseRows")
          local browse = up(FLT.UI.RefreshDungeonList, "browse")
          local wc
          for _, e in ipairs(rows) do if e.dungeon.key == "wc" then wc = e end end
          local cell
          for _, f in ipairs(CREATED) do if f.entry == wc then cell = f end end
          cell._scripts.OnClick(cell)
          local hist = up(up(browse._showHistory, "applyHistory"), "histPane")
          local function count() local n = 0; for _, row in ipairs(up(hist.Refresh, "rows") or {}) do if row.run then n = n + 1 end end; return n end
          local only, n = hist.onlyKey, count()
          browse._showHistory("history")               -- History in the list on the left: every run again
          return only, n, hist.onlyKey == nil, count()
        """)
        self.assertEqual(r, ("wc", 2, True, 3))

    def test_list_only(self):
        self.assertIsNone(self.env.run("return OneForAllDB.dungeonBrowse.tiles"))


if __name__ == "__main__":
    unittest.main()
