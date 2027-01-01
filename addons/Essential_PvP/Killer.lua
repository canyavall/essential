-- Essential: PvP, the killer's card (2026-12-28, user: "when I'm killed open world by someone, I want to see a message, a cool one, as a
-- dialog, with the name, stats, guild and so on from my killer"). Opens when Detect.lua knows who it was: model or class picture, name, level, race, class,
-- guild, honor rank, health left, the killing blow, the damage in the recap, who helped, and your score against each other.
-- The game shows no gear and no attributes of an enemy. What it hides or does not know is left out; nothing is guessed.
-- A plain frame of its own (nothing protected). It closes by itself when you are alive again. Switch: PvP > Settings > Killer card.
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local B = FLT.Ess.PvP
local D = B.Detect
local Str, Num, True, Call = B.Str, B.Num, B.True, B.Call

local K = { W = 580, H = 350, HELPERS = 3 }
B.Killer = K
function K.On() return B.Settings().killer ~= false end

-- what the units on the screen tell ---------------------------------------------------------------------------------------------
-- { race, guild, guildRank, rank = honor title, hp = percent left, maxhp }
function K.Read(unit)
  local c = { race = Str((Call(UnitRace, unit))) }
  local guild, guildRank = Call(GetGuildInfo, unit)
  c.guild, c.guildRank = Str(guild), Str(guildRank)
  local pr = Num(Call(UnitPVPRank, unit))
  c.rank = pr and pr > 0 and Str((Call(GetPVPRankInfo, pr, unit))) or nil
  local hp, max = Num(Call(UnitHealth, unit)), Num(Call(UnitHealthMax, unit))
  if hp and max and max > 0 then
    c.hp = math.max(0, math.min(100, math.ceil(hp / max * 100)))
    if max > 100 then c.maxhp = max end -- (100: the client only gives percents)
  end
  return c
end
-- at the moment of death: every enemy player in sight, since the recap comes later and the killer may be gone by then
local cards = {} -- GUID -> card
function K.Snapshot()
  cards = {}
  if not K.On() then return end
  for _, u in ipairs(D.UNITS) do
    local guid = Str(Call(UnitGUID, u))
    if B.IsPlayerGUID(guid) and not cards[guid] and True(Call(UnitCanAttack, "player", u)) then
      cards[guid] = K.Read(u)
      D.Note(u, guid)
    end
  end
end

-- the recap: { spell, icon, amount, over = overkill, crit, total = the killer's damage, hits, help = { names } }
function K.Fight(events, guid, byPet)
  local f = { total = 0, hits = 0, help = {} }
  if type(events) ~= "table" then return f end
  local blow, mine, met = D.Blow(events), Str(Call(UnitGUID, "player")), {}
  if blow then
    local id = Num(blow.spellId)
    f.spell = Str(blow.spellName) or (id and Str(Call(C_Spell and C_Spell.GetSpellName or GetSpellInfo, id)))
    f.icon = id and Num((Call(C_Spell and C_Spell.GetSpellTexture or GetSpellTexture, id)))
    if Str(blow.event) == "SWING_DAMAGE" or not f.spell then f.spell, f.icon = L["Melee"], nil end
    f.amount, f.crit = Num(blow.amount), True(blow.critical)
    local over = Num(blow.overkill)
    f.over = over and over > 0 and over or nil
  end
  for _, e in ipairs(events) do
    local g = type(e) == "table" and not True(e.hideCaster) and Str(e.sourceGUID)
    if g then
      if g == guid or (byPet and blow and g == Str(blow.sourceGUID)) then
        local a = Num(e.amount)
        if a and a > 0 then f.total, f.hits = f.total + a, f.hits + 1 end
      elseif g ~= mine and B.IsPlayerGUID(g) and not met[g] then
        met[g] = true
        local who = D.Who(g, Str(e.sourceName))
        f.help[#f.help + 1] = FLT.Ess.ClassHex(who.class) .. (who.name or L["Unknown player"]) .. "|r"
      end
    end
  end
  return f
end

-- the window ----------------------------------------------------------------------------------------------------------------------
local frame
local RED = { 1, 0.27, 0.22 }
local function resize(fs, size) local font, _, flags = fs:GetFont(); if font then fs:SetFont(font, size, flags) end return fs end

local function build()
  local f = UI.Popup("EssentialPvPKiller", K.W, K.H)
  f:ClearAllPoints(); f:SetPoint("CENTER", 0, -50) -- (below the game's "Release Spirit")
  f:SetFrameStrata("DIALOG")
  f.title:ClearAllPoints(); f.title:SetPoint("TOP", 0, -14); resize(f.title, 15)
  f.glow = UI.GlowBar(f, "ARTWORK", 2, RED, RED, 0.9):SetPoints("TOPLEFT", f, "TOPLEFT", 60, -38, "TOPRIGHT", f, "TOPRIGHT", -60, -38, 2)

  -- left: the killer
  local pic = CreateFrame("Frame", nil, f); pic:SetSize(170, 246); pic:SetPoint("TOPLEFT", 18, -52)
  f.pic = UI.Card(pic, pic, 4, { 0.45, 0.16, 0.12, 0.9 }, { 0.050, 0.035, 0.040, 0.97 }, "BACKGROUND", 0)
  f.class = pic:CreateTexture(nil, "ARTWORK"); f.class:SetSize(96, 96); f.class:SetPoint("CENTER"); f.class:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f.model = CreateFrame("PlayerModel", nil, pic); f.model:SetPoint("TOPLEFT", 4, -4); f.model:SetPoint("BOTTOMRIGHT", -4, 4)
  f.resetModel = UI.ModelMouse(f.model)

  -- right: name, three lines, four boxes, the blow
  local x, w = 204, K.W - 204 - 18
  local function line(font, y, size, color)
    local t = UI.NewLine(f, font, w, color); t:SetPoint("TOPLEFT", x, y)
    return size and resize(t, size) or t
  end
  f.name = line("GameFontNormalLarge", -52, 23)
  f.who = line("GameFontHighlight", -82)
  f.guild = line("GameFontHighlight", -100, nil, { 0.45, 0.85, 0.45 })
  f.rank = line("GameFontHighlightSmall", -118, nil, { 0.95, 0.75, 0.35 })
  f.box = {}
  local bw = (w - 8) / 2
  for i = 1, 4 do
    local c = UI.StatCard(f, 46); c:SetWidth(bw)
    c:SetPoint("TOPLEFT", x + ((i - 1) % 2) * (bw + 8), -138 - math.floor((i - 1) / 2) * 52)
    f.box[i] = c
  end
  f.icon = f:CreateTexture(nil, "ARTWORK"); f.icon:SetSize(32, 32); f.icon:SetPoint("TOPLEFT", x, -248); f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f.blow = UI.NewLine(f, "GameFontHighlight", w - 40); f.blow:SetPoint("TOPLEFT", x + 40, -248)
  f.help = UI.NewLine(f, "GameFontHighlightSmall", w - 40, { 0.72, 0.70, 0.66 }); f.help:SetPoint("TOPLEFT", x + 40, -266)
  f.place = line("GameFontHighlightSmall", -286, nil, { 0.72, 0.70, 0.66 })

  local book = UI.GoldButton(f, L["All fights"], 150, 24, nil, 12); book:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -5, 14)
  book:SetScript("OnClick", function() f:Hide(); B.Open(f.id) end)
  local close = UI.GoldButton(f, CLOSE or L["Close"], 150, 24, nil, 12); close:SetPoint("BOTTOMLEFT", f, "BOTTOM", 5, 14)
  close:SetScript("OnClick", function() f:Hide() end)

  if f.CreateAnimationGroup then -- fades in
    local ag = f:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.35)
    f.fade = ag
  end
  f:Hide()
  frame, K._frame = f, f
  return f
end

local function box(c, label, value, note, r, g, b)
  c.label:SetText(label); c.value:SetText(value); c.note:SetText(note or ""); c.value:SetTextColor(FLT.TextC(r or 1, g or 1, b or 1))
end

-- p, id: the person of the book; w: when and where (Detect.lua); events: the recap; without w: opened by hand from the book
function K.Show(p, id, w, events)
  local f = frame or build()
  local unit = D.UnitOf(id)
  local c, now = cards[id] or {}, unit and K.Read(unit) or {}
  for k, v in pairs(now) do if c[k] == nil then c[k] = v end end -- (the health at the moment of death wins)
  local live = B.Ganking(p)
  f.id, f.dead = id, w ~= nil
  f.title:SetText(live and L["GANKING YOU"] or w and L["YOU WERE KILLED BY"] or L["YOUR KILLER"])
  f.title:SetTextColor(FLT.TextC(unpack(RED)))

  f.name:SetText(B.Label(p))
  f.who:SetText((p.lv and string.format(L["Level %d"], p.lv) or L["Level ??"]) .. (c.race and (" " .. c.race) or "") .. (p.c and (" " .. FLT.Ess.ClassName(p.c)) or ""))
  local guild = c.guild or p.gu
  f.guild:SetText(guild and ("<" .. guild .. ">" .. (c.guildRank and ("  |cffb8b2a6" .. c.guildRank .. "|r") or "")) or "|cff8c877d" .. L["No guild known"] .. "|r")
  f.rank:SetText(c.rank or "")

  -- the model needs the player in sight; else the class picture
  local seen = unit and True(Call(UnitIsVisible, unit)) and pcall(f.model.SetUnit, f.model, unit) or false
  f.resetModel()
  f.model:SetShown(seen); f.class:SetShown(not seen)
  f.class:SetTexture(p.c and ("Interface\\Icons\\ClassIcon_" .. p.c:sub(1, 1) .. p.c:sub(2):lower()) or "Interface\\Icons\\INV_Misc_QuestionMark")

  local fight = K.Fight(w and events, id, w and w.flag)
  local my = w and w.my or Num(Call(UnitLevel, "player"))
  local diff = p.lv and my and p.lv - my
  if not diff then box(f.box[1], L["Level"], p.lv or "??")
  elseif diff > 0 then box(f.box[1], L["Level"], p.lv, string.format(L["%d above you"], diff), 1, 0.45, 0.35)
  elseif diff < 0 then box(f.box[1], L["Level"], p.lv, string.format(L["%d below you"], -diff), 0.5, 0.85, 0.5)
  else box(f.box[1], L["Level"], p.lv, L["same as you"]) end
  box(f.box[2], L["Health left"], c.hp and (c.hp .. "%") or "-", c.maxhp and string.format(L["of %s"], BreakUpLargeNumbers and BreakUpLargeNumbers(c.maxhp) or c.maxhp))
  box(f.box[3], L["Damage to you"], fight.hits > 0 and fight.total or "-", fight.hits > 0 and string.format(fight.hits == 1 and L["last hit"] or L["last %d hits"], fight.hits))
  box(f.box[4], L["Killed you / you killed"], "|cffff5242" .. (p.lost or 0) .. "|r / |cff66d166" .. (p.won or 0) .. "|r",
    (p.lost or 0) == 1 and (p.won or 0) == 0 and L["first time"] or "")

  local blow = fight.spell and w
  f.icon:SetShown(blow and true or false); f.blow:SetShown(blow and true or false)
  if blow then
    f.icon:SetTexture(fight.icon or "Interface\\Icons\\INV_Sword_04")
    f.blow:SetText(string.format(L["Killing blow: %s"], "|cffffd133" .. fight.spell .. "|r") .. (fight.amount and ("  |cffff5242" .. fight.amount .. "|r") or "")
      .. (fight.crit and (" " .. L["critical"]) or "") .. (fight.over and ("  |cffb8b2a6(" .. string.format(L["%d overkill"], fight.over) .. ")|r") or ""))
  end
  local help, more = fight.help, #fight.help - K.HELPERS
  f.help:SetText(#help > 0 and (string.format(L["Helped by %s"], table.concat(help, ", ", 1, math.min(#help, K.HELPERS))) .. (more > 0 and (" +" .. more) or ""))
    or blow and w.flag and L["The killing blow was a pet's."] or blow and L["Nobody else in the last hits"] or "")
  if w then
    local place = w.sub and w.zone and w.sub ~= w.zone and (w.sub .. ", " .. w.zone) or w.zone or L["Unknown place"]
    f.place:SetText(place .. "  ·  " .. date("%H:%M", w.t))
  else f.place:SetText(p.last and string.format(L["Last fight: %s"], FLT.Ess.Ago(p.last)) or "") end

  f:Show()
  if f.fade then f.fade:Stop(); f.fade:Play() end
end

-- called for every death that went into the book
function K.Killed(p, id, w, events)
  if not K.On() then return end
  K.Show(p, id, w, events)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function() -- (PLAYER_ALIVE also comes when the spirit is released)
  if frame and frame.dead and frame:IsShown() and not True(Call(UnitIsDeadOrGhost, "player")) then frame:Hide() end
end)
