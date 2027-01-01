-- Essential: layers (2026-12-29, user: "a button to swap layer with guild ... dialog, not page, something easy to access"). This file reads the
-- layer and talks to guild members with Essential; LayersUI.lua is the dialog. Own code and own messages: the LayerSwap addon is
-- never read, changed or imitated, the dialog only runs its slash commands when it is there.
--   * The layer: the server number in the GUID of a creature you see (Creature-0-<server>-<continent>-<zone>-<npc>-<spawn>).
--   * A swap: you ask, hidden, in the guild; members on another layer who help (switch, off by default) offer; you take the first
--     offer, that one invites you. You accept the invite yourself. When it does not come, the next offer is taken.
-- Messages (tab separated, prefix "EssLayer", guild only; id = a random word per login):
--   1 W id                               who is there?
--   1 S id layer map continent ready     here I am (ready 1 = can invite now)
--   1 A id layer map continent           I look for another layer
--   1 O id asker                         I can invite you
--   1 T id helper                        please invite me
--   1 X id                               no longer looking
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local Y = { PREFIX = "EssLayer", FRESH = 600, WAIT = 7, INVITE_WAIT = 10, ACCEPT = 65, MOVE = 45, HELP_AGAIN = 60, HELP_GAP = 5,
  SAY_AGAIN = 15, WHO_AGAIN = 20, KEEP = 300, MAX_OFFERS = 3, FLOOD = 40, SENDERS = 200 }
FLT.Ess.Layers = Y

function Y.Settings() return FLT.Ess.Sub("layers", { help = false }) end
function Y.Helping() return Y.Settings().help == true end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b = pcall(fn, ...)
  if not ok or secret(a) or secret(b) then return nil end
  return a, b
end
local function clock() return GetTime and GetTime() or time() end
local function later(secs, fn) C_Timer.After(secs, function() FLT.SafeCall("Layers", fn) end) end
local function changed() if Y.OnChange then FLT.SafeCall("Layers", Y.OnChange) end end

-- my layer ---------------------------------------------------------------------------------------------------------------------------
local mine -- { id = server number, cont = continent, at = clock of the last creature }
local ask, note -- my request (below), the last result as text
function Y.Layer()
  if mine and clock() - mine.at < Y.FRESH then return mine.id, mine.cont end
end
function Y.Parse(guid)
  if type(guid) ~= "string" or secret(guid) then return nil end
  local kind, server, cont = guid:match("^(%a+)%-%d+%-(%d+)%-(%d+)%-%d+%-%d+%-%x+$")
  if kind ~= "Creature" and kind ~= "Vehicle" then return nil end -- (pets keep the number of where they were called)
  return server, cont
end
function Y.See(unit)
  if call(IsInInstance) or call(UnitPlayerControlled, unit) then return end
  local id, cont = Y.Parse((call(UnitGUID, unit)))
  if not id then return end
  local old = mine
  mine = { id = id, cont = cont, at = clock() }
  if ask and ask.phase == "joined" and id ~= ask.from then
    ask.phase, note = "moved", L["Done: you are on another layer. You can leave the group now."]
    changed()
  elseif not old or old.id ~= id then changed() end
end
local function map() return call(C_Map and C_Map.GetBestMapForUnit, "player") or 0 end

-- can I invite somebody now? -----------------------------------------------------------------------------------------------------------
local lastHelp, helped = -1000, {}
function Y.Ready()
  if not Y.Helping() or not Y.Layer() or ask then return false end
  if call(InCombatLockdown) or call(IsInInstance) or call(UnitIsDeadOrGhost, "player") or call(UnitOnTaxi, "player") then return false end
  if call(IsInRaid) then return false end
  if call(IsInGroup) and not (call(UnitIsGroupLeader, "player") and (call(GetNumGroupMembers) or 5) < 5) then return false end
  return true
end

-- messages ----------------------------------------------------------------------------------------------------------------------------
local ABC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
local me
local function id()
  if not me then
    me = ""
    for _ = 1, 8 do local i = math.random(#ABC); me = me .. ABC:sub(i, i) end
  end
  return me
end
local function send(what, ...)
  if not (call(IsInGuild) and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  local text, tries = table.concat({ "1", what, id(), ... }, "\t"), 0
  local function go()
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, Y.PREFIX, text, "GUILD")
    if secret(res) then res = nil end
    tries = tries + 1
    if not (ok and (res == nil or res == true or res == 0)) and tries < 3 then later(tries, go) end
  end
  go()
end
local W, N = "(%w+)", "(%d+)"
local FORMS = { W = { W }, S = { W, N, N, N, "([01])" }, A = { W, N, N, N }, O = { W, W }, T = { W, W }, X = { W } }
for k, f in pairs(FORMS) do FORMS[k] = "^1\t" .. k .. "\t" .. table.concat(f, "\t") .. "$" end
-- text -> kind, id, fields... or nil; never raises
function Y.Decode(text)
  if type(text) ~= "string" or secret(text) or #text > 100 then return nil end
  local form = FORMS[text:match("^1\t(%u)\t") or ""]
  if not form then return nil end
  local a, b, c, d, e = text:match(form)
  if a then return text:sub(3, 3), a, b, c, d, e end
end

-- who is there ---------------------------------------------------------------------------------------------------------------------------
local people = {} -- [name] = { layer, map, cont, ready, at }
local lastSaid, lastWho, saying = -1000, -1000, false
local function say()
  saying = false
  local layer, cont = Y.Layer()
  if not (Y.Helping() and layer) then return end
  lastSaid = clock()
  send("S", layer, tostring(map()), cont, Y.Ready() and "1" or "0")
end
function Y.Who()
  if clock() - lastWho < Y.WHO_AGAIN or not call(IsInGuild) or call(InCombatLockdown) then return end
  lastWho = clock()
  send("W")
end
-- the members heard of lately: those who can help you first; { name, layer, map, ready, other = on another layer, near = same continent }
function Y.People()
  local out, layer, cont = {}, Y.Layer()
  for name, p in pairs(people) do
    if clock() - p.at < Y.KEEP then
      local near = not cont or p.cont == cont
      out[#out + 1] = { name = name, layer = p.layer, map = p.map, ready = p.ready, near = near, other = layer ~= nil and p.layer ~= layer,
        can = p.ready and near and layer ~= nil and p.layer ~= layer }
    end
  end
  table.sort(out, function(a, b) if a.can ~= b.can then return a.can end return a.name < b.name end)
  return out
end

-- my request ------------------------------------------------------------------------------------------------------------------------------
-- ask = { phase = "asking" | "taken" | "invite" | "joined" | "moved", from = layer, offers = { { id, name } }, helper = name }
function Y.State() return ask and ask.phase, note, ask and ask.helper end
local function finish(text)
  if ask and ask.phase ~= "joined" and ask.phase ~= "moved" then send("X") end
  ask, note = nil, text
  changed()
end
local function take()
  local a, o = ask, table.remove(ask.offers, 1)
  if not o then finish(L["No guild member could invite you. Try again in a moment."]) return end
  a.phase, a.helper, a.tries = "taken", o.name, (a.tries or 0) + 1
  send("T", o.id)
  local try = a.tries
  later(Y.INVITE_WAIT, function() if ask == a and a.phase == "taken" and a.tries == try then take() end end)
  changed()
end
-- why you can't ask now; nil = you can
function Y.Hindrance()
  if not call(IsInGuild) then return L["You are not in a guild."] end
  if call(IsInInstance) then return L["Not in a dungeon, raid or battleground."] end
  if call(IsInGroup) then return L["Leave your group first: a swap needs a new one."] end
  if call(InCombatLockdown) then return L["Not in combat."] end
  if not Y.Layer() then return L["Your layer is not known yet: target or point at any NPC."] end
end
function Y.Ask()
  if ask then return false end
  local why = Y.Hindrance()
  if why then note = why; changed(); return false end
  local layer, cont = Y.Layer()
  local a = { phase = "asking", from = layer, offers = {} }
  ask, note = a, nil
  send("A", layer, tostring(map()), cont)
  later(Y.WAIT, function()
    if ask == a and a.phase == "asking" then finish(L["No guild member with Essentials Forever on another layer can help right now."]) end
  end)
  changed()
  return true
end
function Y.Stop() if ask then finish(L["Stopped asking."]) end end
function Y.Leave()
  local fn = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
  if fn then pcall(fn) end
end

-- the group -------------------------------------------------------------------------------------------------------------------------------
local function short(name) return type(name) == "string" and not secret(name) and #name <= 80 and name:match("^([^%-|%c]+)") or nil end
function Y.OnInvite(from)
  if not (ask and ask.phase == "taken") or short(from) ~= ask.helper then return end
  local a = ask
  a.phase = "invite"
  later(Y.ACCEPT, function() if ask == a and a.phase == "invite" then finish(L["The invite ran out."]) end end)
  changed()
end
function Y.OnGroup()
  if not ask then return end
  if call(IsInGroup) then
    if ask.phase == "joined" or ask.phase == "moved" then return end
    local a = ask
    if a.phase == "asking" then finish(nil) return end -- (some other group)
    a.phase = "joined"
    later(Y.MOVE, function()
      if ask == a and a.phase == "joined" then
        note = L["No other layer seen yet. Target an NPC near you; if nothing changes, leave the group and ask again."]
        changed()
      end
    end)
    changed()
  elseif ask.phase == "joined" or ask.phase == "moved" then
    finish(ask.phase == "moved" and L["You left the group. The game may move you again later."] or nil)
  end
end

-- helping ---------------------------------------------------------------------------------------------------------------------------------
local asks = {} -- [asker's id] = { name, sender, offers heard, mine = I offered }
local function onAsk(from, name, sender, layer, atMap, cont)
  local own, ownCont = Y.Layer()
  if not Y.Ready() or own == layer or ownCont ~= cont then return end
  if helped[name] and clock() - helped[name] < Y.HELP_AGAIN then return end
  local a = { name = name, sender = sender, offers = 0, at = clock() }
  asks[from] = a
  -- (the same zone first; a little chance keeps the answers apart)
  later((tonumber(atMap) == map() and 0.2 or 1.5) + math.random() * 1.2, function()
    if asks[from] ~= a or a.offers >= Y.MAX_OFFERS or not Y.Ready() then return end
    a.mine = true
    send("O", from)
  end)
  later(60, function() if asks[from] == a then asks[from] = nil end end)
end
local function onTake(from, name)
  local a = asks[from]
  asks[from] = nil
  if not (a and a.mine and a.name == name) or not Y.Ready() or clock() - lastHelp < Y.HELP_GAP then return end
  local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if not fn then return end
  lastHelp, helped[name] = clock(), clock()
  pcall(fn, Ambiguate and call(Ambiguate, a.sender, "none") or a.sender)
  if FLT.Msg then FLT.Msg(string.format(L["Invited %s from your guild to your layer."], name)) end
end

-- receiving -------------------------------------------------------------------------------------------------------------------------------
local flood, senders = {}, 0
local function flooded(name)
  local f = flood[name]
  if not f then
    if senders >= Y.SENDERS then flood, senders = {}, 0 end
    f = { at = clock(), n = 0 }; flood[name] = f; senders = senders + 1
  end
  if clock() - f.at > 60 then f.at, f.n = clock(), 0 end
  f.n = f.n + 1
  return f.n > Y.FLOOD
end
function Y.OnMessage(prefix, text, channel, sender)
  if secret(prefix) or prefix ~= Y.PREFIX or secret(channel) or channel ~= "GUILD" then return end
  local name = short(sender)
  if not name or flooded(name) then return end
  local what, from, b, c, d, e = Y.Decode(text)
  if not what or from == id() then return end
  if what == "W" then
    -- (everybody hears an answer, so one in a while is enough)
    if Y.Helping() and not saying and clock() - lastSaid > Y.SAY_AGAIN then saying = true; later(math.random() * 2.5, say) end
  elseif what == "S" then
    people[name] = { layer = b, map = tonumber(c), cont = d, ready = e == "1", at = clock() }
    changed()
  elseif what == "A" then onAsk(from, name, sender, b, c, d)
  elseif what == "O" then
    if ask and b == id() then
      if #ask.offers < 10 then ask.offers[#ask.offers + 1] = { id = from, name = name } end
      if ask.phase == "asking" then take() end
    elseif asks[b] then asks[b].offers = asks[b].offers + 1 end
  elseif what == "T" then
    if b == id() then onTake(from, name) end -- (somebody else's turn: my offer stands until the request ends)
  elseif what == "X" then asks[from] = nil end
end

function Y.SetHelp(on)
  Y.Settings().help = on and true or false
  if on then say() end
  changed()
end

-- /ess layer [swap | help]
function Y.Slash(rest)
  if rest == "swap" then Y.Ask() end
  if rest == "help" then Y.SetHelp(not Y.Helping()) end
  if Y.Open then Y.Open() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "CHAT_MSG_ADDON",
  "PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, a, ...)
  if e == "CHAT_MSG_ADDON" then
    if not secret(a) and a == Y.PREFIX then FLT.SafeCall("Layers", Y.OnMessage, a, ...) end
  elseif e == "PLAYER_TARGET_CHANGED" then FLT.SafeCall("Layers", Y.See, "target")
  elseif e == "UPDATE_MOUSEOVER_UNIT" then FLT.SafeCall("Layers", Y.See, "mouseover")
  elseif e == "NAME_PLATE_UNIT_ADDED" then FLT.SafeCall("Layers", Y.See, a)
  elseif e == "PARTY_INVITE_REQUEST" then FLT.SafeCall("Layers", Y.OnInvite, a)
  elseif e == "GROUP_ROSTER_UPDATE" then FLT.SafeCall("Layers", Y.OnGroup)
  elseif e == "PLAYER_ENTERING_WORLD" then mine = nil; changed() -- (another continent or a dungeon: another number)
  else
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, Y.PREFIX) end
    if Y.OnLogin then FLT.SafeCall("Layers", Y.OnLogin) end
  end
end)
