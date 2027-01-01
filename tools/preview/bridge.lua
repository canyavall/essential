-- Essential preview: what Python and the page get out of the Lua side - JSON of the draw list and state, and the
-- saved tables written back out as Lua (so a reload from disk keeps what you did, like /reload in the game).

local function esc(s)
  return (s:gsub('[%c"\\\128-\255]', function(c)
    local b = c:byte()
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" elseif c == "\r" then return "" elseif c == "\t" then return "\\t"
    elseif b >= 128 then return c else return string.format("\\u%04x", b) end
  end))
end
local function isArray(t)
  local n = #t
  if n == 0 then return next(t) == nil end
  for k in pairs(t) do if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then return false end end
  return true
end
local function enc(v, out, depth)
  local tv = type(v)
  if tv == "string" then out[#out + 1] = '"' .. esc(v) .. '"'
  elseif tv == "number" then
    if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "0"
    elseif v % 1 == 0 and math.abs(v) < 1e15 then out[#out + 1] = string.format("%d", v)
    else out[#out + 1] = string.format("%.3f", v) end
  elseif tv == "boolean" then out[#out + 1] = v and "true" or "false"
  elseif tv == "table" and depth < 12 then
    if isArray(v) then
      out[#out + 1] = "["
      for i = 1, #v do if i > 1 then out[#out + 1] = "," end; enc(v[i], out, depth + 1) end
      out[#out + 1] = "]"
    else
      out[#out + 1] = "{"
      local first = true
      for k, x in pairs(v) do
        local tx = type(x)
        if (type(k) == "string" or type(k) == "number") and tx ~= "function" and tx ~= "userdata" then
          if not first then out[#out + 1] = "," end
          first = false
          out[#out + 1] = '"' .. esc(tostring(k)) .. '":'
          enc(x, out, depth + 1)
        end
      end
      out[#out + 1] = "}"
    end
  else out[#out + 1] = "null" end
end
function PV.JSON(v) local out = {}; enc(v, out, 0); return table.concat(out) end

PV.chat = {}
function PV.Chat(s)
  local c = PV.chat
  c[#c + 1] = tostring(s)
  if #c > 300 then table.remove(c, 1) end
end

function PV.StateJSON(withDraw)
  local errs = {}
  for _, e in pairs(PV.errors) do errs[#errs + 1] = e end
  -- the ones the addon caught itself (FLT.SafeCall -> OneForAllDB.errors), from this preview only
  local db = rawget(_G, "OneForAllDB")
  if type(db) == "table" and type(db.errors) == "table" then
    for i, line in ipairs(db.errors) do
      if type(line) == "string" and line:find("| preview |", 1, true) then
        errs[#errs + 1] = { n = 1, msg = "(caught by the addon) " .. line:gsub("^.-| preview | %S+ | ", ""), order = -i }
      end
    end
  end
  table.sort(errs, function(a, b) return a.order > b.order end)
  local miss = {}
  for k in pairs(PV.missing) do miss[#miss + 1] = k end
  table.sort(miss)
  return PV.JSON({ gen = PV.gen, W = PV.W, H = PV.H, draw = withDraw and PV.Draw() or nil, errors = errs, chat = PV.chat, missing = miss,
    popup = PV.popup, me = { name = ME.name, realm = ME.realm, class = ME.class, level = ME.level } })
end

-- a saved table as Lua source (tables, strings, numbers, booleans; nothing else is saved by the game either)
local function ser(v, out, seen)
  local tv = type(v)
  if tv == "string" then out[#out + 1] = string.format("%q", v)
  elseif tv == "number" then
    if v ~= v then out[#out + 1] = "0/0" elseif v == math.huge then out[#out + 1] = "math.huge" elseif v == -math.huge then out[#out + 1] = "-math.huge"
    else out[#out + 1] = string.format("%.17g", v) end
  elseif tv == "boolean" then out[#out + 1] = tostring(v)
  elseif tv == "table" and not seen[v] then
    seen[v] = true
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      local tk, tx = type(k), type(x)
      if (tk == "string" or tk == "number" or tk == "boolean") and (tx == "string" or tx == "number" or tx == "boolean" or tx == "table") then
        out[#out + 1] = "["; ser(k, out, seen); out[#out + 1] = "]="; ser(x, out, seen); out[#out + 1] = ","
      end
    end
    out[#out + 1] = "}\n"
    seen[v] = nil
  else out[#out + 1] = "nil" end
end
function PV.SaveLua(names)
  local out = {}
  for _, n in ipairs(names) do
    local v = rawget(_G, n)
    if v ~= nil then out[#out + 1] = n .. " = "; ser(v, out, {}); out[#out + 1] = "\n" end
  end
  return table.concat(out)
end

-- names for items / zones from the addon's own data, when it has them
function PV.ItemName(id)
  local FLT = rawget(_G, "Essential")
  if type(FLT) ~= "table" then return nil end
  for _, k in ipairs({ "ItemNames", "ITEM_NAMES", "itemNames" }) do
    local t = rawget(FLT, k)
    if type(t) == "table" and type(t[id]) == "string" then return t[id] end
  end
  return nil
end

-- a slash command typed on the page (/ess ..., /ofa ...)
function PV.Slash(text)
  local cmd, rest = tostring(text):match("^(/%S+)%s*(.-)$")
  if not cmd then return end
  cmd = cmd:lower()
  if cmd == "/run" or cmd == "/script" then -- like the game's /run
    local fn, err = loadstring(rest, "/run")
    if fn then PV.Try(fn) else PV.Report(err) end
    return
  end
  for key, fn in pairs(SlashCmdList) do
    for i = 1, 12 do
      local s = rawget(_G, "SLASH_" .. key .. i)
      if not s then break end
      if s:lower() == cmd then PV.Try(fn, rest); return end
    end
  end
  PV.Chat("Unknown command: " .. cmd)
end
