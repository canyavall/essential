-- Essential: the Guild tab (2026-12-21). Left the members (search over names, classes, zones, notes, professions and recipe
-- names; online only; the order), right the picked member in tabs (2026-12-23, user: "as it is in the armory, with stats at the
-- end, and talents, as the talent simulator, with all 3 branches"): Armory and Talents (Essential/Ess/Sheet.lua, the Inspect tab's too), Reputation (your own characters only: the game sends nobody else's), Professions (notes and every shared recipe).
-- The data: Guild.lua.
local _, FLT = ..., Essential
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local G = FLT.Ess.Guild

local LIST_W, ICON = 300, 14
local SORT_LABEL = { online = N"Online first", level = N"By level", rank = N"By rank", name = N"By name" }

local classHex = FLT.Ess.ClassHex
local function ago(secs) return FLT.Ess.Ago and FLT.Ess.Ago((time and time() or 0) - (secs or 0)) or "" end
local function itemIcon(id)
  return id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))) or nil
end
-- "Online · Stormwind" / "last online 3 days ago"
function G.WhereText(m)
  if m.online then return "|cff40ff40" .. L["Online"] .. "|r" .. (m.zone and m.zone ~= "" and ("  ·  " .. m.zone) or "") end
  if m.seen then return string.format(L["last online %s"], ago(m.seen)) end
  return L["Offline"]
end
local function specText(rec)
  local p = rec and rec.talents and rec.talents.pts
  return p and string.format("%d/%d/%d", p[1] or 0, p[2] or 0, p[3] or 0) or nil
end

-- the picked member ------------------------------------------------------------------------------------------------------------
local function newDetail(parent, nav)
  local sf, d
  d = FLT.Ess.NewSheet(parent, { short = true, nav = nav, right = nav and 180, pages = { { "profs", N"Professions", 100 }, { "rep", N"Reputation", 90 } },
    frame = function() return sf end, onPage = function() sf:SetVerticalScroll(0) end })
  -- actions
  local whisper = UI.GoldButton(d, L["Whisper"], 80, 22, nil, 11); whisper:SetPoint("TOPRIGHT", -12, nav and -12 or -72 + d.up)
  local invite = UI.GoldButton(d, L["Invite"], 70, 22, nil, 11); invite:SetPoint("RIGHT", whisper, "LEFT", -4, 0)
  whisper:SetScript("OnClick", function()
    local m = d.m; if not m then return end
    if ChatFrame_SendTell then ChatFrame_SendTell(m.name) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. m.name .. " ") end
  end)
  invite:SetScript("OnClick", function()
    local m = d.m; if not m then return end
    local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if fn then pcall(fn, m.name) end
  end)
  -- overview: a scrolling list of lines
  sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, d, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 8, -102 + d.up); sf:SetPoint("BOTTOMRIGHT", -28, 6)
  UI.PlaceScrollBar(sf)
  if UI.WheelStep then UI.WheelStep(sf, 20 * 4) end
  local child = CreateFrame("Frame", nil, sf); child:SetSize(300, 1); sf:SetScrollChild(child)
  local professions -- (below)
  sf:SetScript("OnSizeChanged", function(_, w)
    child:SetWidth(math.max(200, w or 300))
    if d.m and d.page == "profs" then professions(d.m) end -- (its two columns)
  end)
  local lines = {}
  local function line(i)
    local r = lines[i]
    if r then return r end
    r = CreateFrame("Frame", nil, child); r:SetHeight(20)
    r.track = r:CreateTexture(nil, "BACKGROUND"); r.track:SetPoint("BOTTOMLEFT", 0, 2); r.track:SetPoint("BOTTOMRIGHT", 0, 2); r.track:SetHeight(2)
    r.track:SetColorTexture(1, 1, 1, 0.10); r.track:Hide()
    r.bar = r:CreateTexture(nil, "BORDER"); r.bar:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(16, 16); r.icon:SetPoint("LEFT", 4, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(true)
    r.right = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.right:SetPoint("RIGHT", -6, 0); r.right:SetJustifyH("RIGHT")
    r.right:SetTextColor(0.72, 0.70, 0.66)
    lines[i] = r
    return r
  end
  local n, y
  local colY = {} -- the height of the two columns (opts.col 0 / 1)
  -- kind: "head" (gold, a gap above), "prof" (a profession over its column, its skill as a line under it), "text", "dim", "rep"
  local function add(kind, text, opts)
    opts = opts or {}
    n = n + 1
    local r = line(n)
    if kind == "head" and n > 1 and not opts.col then y = y + 8 end
    r.text:SetFontObject((kind == "head" or kind == "prof") and "GameFontNormal" or (kind == "dim" and "GameFontDisableSmall" or "GameFontHighlight"))
    r.icon:SetShown(opts.icon ~= nil)
    if opts.icon then FLT.SetTex(r.icon, opts.icon) end
    r.text:ClearAllPoints(); r.text:SetPoint("LEFT", opts.icon and 24 or 6, 0); r.text:SetPoint("RIGHT", opts.right and -(opts.rightW or 60) or -6, 0)
    r.text:SetWordWrap(kind == "text" or kind == "dim")
    r.text:SetText(text or "")
    r.right:SetText(opts.right or "")
    r.bar:SetShown(opts.fill ~= nil); r.track:SetShown(kind == "prof")
    r.bar:ClearAllPoints(); r.bar:SetPoint("BOTTOMLEFT", 0, kind == "prof" and 2 or 1)
    if kind == "prof" then r.bar:SetHeight(2) else r.bar:SetPoint("TOPLEFT", 0, -1) end
    if opts.fill then
      local c = opts.color or { r = 0.6, g = 0.5, b = 0.2 }
      r.bar:SetColorTexture(c.r, c.g, c.b, kind == "prof" and 0.9 or 0.28)
      r.bar:SetWidth(math.max(1, (opts.col and math.floor((child:GetWidth() or 300) / 2) - 10 or child:GetWidth() or 300) * math.min(1, opts.fill)))
    end
    r:ClearAllPoints()
    if opts.col then
      local w = math.floor((child:GetWidth() or 300) / 2)
      r:SetPoint("TOPLEFT", opts.col * w, -colY[opts.col]); r:SetWidth(w - 10)
    else r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", child, "RIGHT", 0, 0) end
    local h = kind == "prof" and 28 or 20
    if kind == "text" or kind == "dim" then h = math.max(18, (r.text:GetStringHeight() or 14) + 4) end
    r:SetHeight(h); r:Show()
    if opts.col then colY[opts.col] = colY[opts.col] + h else y = y + h end
  end

  -- the recipes (2026-12-28, user: "on hover let me see the required items and then on click open profession on the proper recipe"):
  -- cards like the Professions page's, with the reagents as small icons. Only those in view are drawn: a member can know hundreds
  local RH, RSTEP, MAX_ICONS = 26, 28, 6
  local recipes, cards = {}, {} -- { { r = recipe, prof, col, y }, ... }, the frames
  local over, again = nil, 0
  local function tip(self)
    local e = self.e
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if e.r.i and GameTooltip.SetItemByID then GameTooltip:SetItemByID(e.r.i)
    elseif e.r.s and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(e.r.s) end
    if FLT.AddReagentLines then FLT.AddReagentLines(GameTooltip, e.r) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Click: open it in Professions"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end
  local function openRecipe(e)
    UI.PrepareWindow("professions", function()
      FLT:OpenPanel("professions"); UI.EnsurePanel("professions")
      if FLT.ShowRecipeInProfessions then FLT.ShowRecipeInProfessions(e.prof, e.r.s) end
    end)
  end
  local function linkRecipe(r)
    local info, link = (C_Item and C_Item.GetItemInfo) or GetItemInfo, nil
    if r.i then link = info and select(2, info(r.i))
    else link = (C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(r.s)) or (GetSpellLink and GetSpellLink(r.s)) end
    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
  end
  local function card(i)
    local b = cards[i]
    if b then return b end
    b = CreateFrame("Button", nil, child); b:SetHeight(RH)
    if UI.CardRow then b.card = UI.CardRow(b) end
    b.qbar = b:CreateTexture(nil, "BORDER"); b.qbar:SetPoint("TOPLEFT", 2, -3); b.qbar:SetPoint("BOTTOMLEFT", 2, 3); b.qbar:SetWidth(2)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(20, 20); b.icon:SetPoint("LEFT", 7, 0); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.lvl = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); b.lvl:SetPoint("RIGHT", -6, 0); b.lvl:SetWidth(24); b.lvl:SetJustifyH("RIGHT")
    b.lvl:SetTextColor(0.72, 0.70, 0.66)
    b.name = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); b.name:SetPoint("LEFT", 32, 0); b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
    b.mats = {}
    b:HookScript("OnEnter", function(self) over, again = self, 0; tip(self) end)
    b:HookScript("OnLeave", function() over = nil; GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
      if not self.e then return end
      if IsModifiedClick and IsModifiedClick("CHATLINK") then linkRecipe(self.e.r) else GameTooltip:Hide(); openRecipe(self.e) end
    end)
    cards[i] = b
    return b
  end
  local function mat(b, k)
    local t = b.mats[k]
    if t then return t end
    t = { icon = b:CreateTexture(nil, "ARTWORK"), n = FLT.NewFS(b, nil, "OVERLAY", "NumberFontNormalSmall") }
    t.icon:SetSize(18, 18); t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t.n:SetPoint("BOTTOMRIGHT", t.icon, "BOTTOMRIGHT", 1, -1)
    b.mats[k] = t
    return t
  end
  local function drawRecipes()
    local off, high = sf:GetVerticalScroll() or 0, sf:GetHeight() or 0
    if high < 50 then high = 900 end -- (not laid out yet)
    local w = math.floor((child:GetWidth() or 300) / 2)
    local room = math.max(0, math.min(MAX_ICONS, math.floor((w - 10 - 32 - 34 - 130) / 20))) -- (130: the name)
    local k = 0
    for _, e in ipairs(recipes) do
      if e.y + RSTEP > off and e.y < off + high then
        k = k + 1
        local b, r = card(k), e.r
        if b.e ~= e or b.w ~= w then
          b.e, b.w = e, w
          b:ClearAllPoints(); b:SetPoint("TOPLEFT", e.col * w, -e.y); b:SetWidth(w - 10)
          local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[r.q or 1]
          b.qbar:SetColorTexture(c and c.r or 1, c and c.g or 1, c and c.b or 1, 0.9)
          FLT.SetTex(b.icon, FLT.RecipeIcon and FLT.RecipeIcon(r) or itemIcon(r.i))
          b.name:SetText((c and c.hex or "|cffffffff") .. (FLT.RecipeName and FLT.RecipeName(r) or r.n or "?") .. "|r")
          b.lvl:SetText((r.req or 0) > 0 and tostring(r.req) or "")
          local list = r.r or {}
          local shown = #list <= room and #list or 0 -- (all or none: half a list would mislead; the tooltip has them all)
          for i = 1, math.max(shown, #b.mats) do
            local rg = i <= shown and list[i]
            local t = mat(b, i)
            t.icon:SetShown(rg and true or false); t.n:SetShown(rg and (rg[2] or 1) > 1 or false)
            if rg then
              t.icon:ClearAllPoints(); t.icon:SetPoint("RIGHT", -34 - (shown - i) * 20, 0)
              FLT.SetTex(t.icon, itemIcon(rg[1]) or "Interface\\Icons\\INV_Misc_QuestionMark"); t.n:SetText(rg[2] or 1)
            end
          end
          b.name:SetWidth(math.max(40, w - 10 - 32 - 38 - shown * 20))
        end
        b:Show()
      end
    end
    for i = k + 1, #cards do cards[i]:Hide(); cards[i].e = nil end
    if over and over.e and over:IsVisible() and GameTooltip.IsOwned and GameTooltip:IsOwned(over) and over.shown ~= over.e then tip(over) end
    if over then over.shown = over.e end
  end
  sf:HookScript("OnVerticalScroll", drawRecipes)
  d._recipes = function() return recipes, cards end
  -- names and items not loaded yet: the tooltip is filled again when they come (the game's refresh drops our lines)
  local loaded = CreateFrame("Frame", nil, child)
  for _, e in ipairs({ "TOOLTIP_DATA_UPDATE", "GET_ITEM_INFO_RECEIVED" }) do pcall(loaded.RegisterEvent, loaded, e) end
  local due = false
  loaded:SetScript("OnEvent", function()
    if not over or due or again >= 8 or not (C_Timer and C_Timer.After) then return end
    due, again = true, again + 1
    C_Timer.After(0.1, function() due = false; if over and over:IsVisible() then FLT.SafeCall("Guild", tip, over) end end)
  end)

  -- a member's recipes by name or reagent
  local find = ""
  local box = FLT.SkinBlizz(CreateFrame("EditBox", nil, child, "InputBoxTemplate"))
  box:SetSize(170, 20); box:SetAutoFocus(false); box:Hide()
  local hint = FLT.NewFS(box, nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("LEFT", 4, 0); hint:SetText(L["Recipe or reagent..."])
  box:SetScript("OnTextChanged", function(self)
    local t = (self:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    hint:SetShown((self:GetText() or "") == "")
    if t == find then return end
    find = t
    if d.m and d.page == "profs" then sf:SetVerticalScroll(0); professions(d.m) end
  end)
  box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  d.recipeBox = box
  local function matches(r)
    if find == "" then return true end
    local name = (FLT.RecipeName and FLT.RecipeName(r) or r.n or ""):lower()
    return name:find(find, 1, true) ~= nil or (r.n or ""):lower():find(find, 1, true) ~= nil
      or (FLT.RecipeReagentText and FLT.RecipeReagentText(r):find(find, 1, true) ~= nil) or false
  end

  -- the recipes of members online come by themselves (FLT.AutoGuildRecipes); the button asks again, and for members offline
  local load = UI.GoldButton(child, "", 150, 22, nil, 11); load:Hide()
  load:SetScript("OnClick", function(self)
    if self.list and not FLT.LoadMemberRecipes(self.name, self.guid, self.list) and FLT.Msg then FLT.Msg(L["The recipes can not be loaded right now. Try again after the fight."]) end
    d:Refresh()
  end)
  load:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Ask again"], 1, 0.82, 0)
    GameTooltip:AddLine(L["The recipes of members who are online load by themselves, once a day. This asks the game for this member's again now."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  load:SetScript("OnLeave", function() GameTooltip:Hide() end)
  d.loadRecipes = load

  -- two columns (user 2026-12-26: "2 columns with a list of recipes by level and text color by rarity"): the main professions side by
  -- side, the others below. Recipes not known yet are asked for while the page is open, a profession at a time.
  local function reading() return d:IsVisible() and d.page == "profs" end
  professions = function(m)
    n, y = 0, 0
    recipes = {}
    local any = false
    if m.note or m.onote then
      add("head", L["Notes"])
      if m.note then add("text", m.note) end
      if m.onote then add("text", "|cffff9933" .. L["Officer note:"] .. "|r " .. m.onote) end
    end
    local profs = G.Professions(m)
    add("head", L["Professions"])
    local headY = y - 20
    if #profs == 0 then
      add("dim", L["No profession known: the game's guild list shows none for this member."])
    end
    local mine = UnitGUID and m.guid and UnitGUID("player") == m.guid
    local asking = nil
    for _, p in ipairs(profs) do
      if not mine and p.line and not asking and FLT.ScanGuildRecipes and FLT.ScanGuildRecipes(p.prof, nil, reading) then asking = p.prof end
    end
    -- the button on the heading's line
    local want = {}
    if not mine then for _, p in ipairs(profs) do
      if p.line and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[p.prof] then want[#want + 1] = { prof = p.prof, line = p.line } end
    end end
    local at, of, whose = nil, nil, nil
    if FLT.MemberRecipesLoading then at, of, whose = FLT.MemberRecipesLoading() end
    local who = m.short or m.name
    load.name, load.guid, load.list = who, m.guid, want
    load:SetShown(#want > 0 and m.guid ~= nil and FLT.LoadMemberRecipes ~= nil)
    load:ClearAllPoints(); load:SetPoint("TOPRIGHT", child, "TOPRIGHT", -10, -headY + 1)
    load:SetLabel(at and string.format(L["Loading %d of %d..."], at, of) or L["Ask again"]); load:SetEnabled(not at)
    box:ClearAllPoints(); box:SetPoint("TOPRIGHT", child, "TOPRIGHT", load:IsShown() and -172 or -10, -headY)
    if #profs > 0 then y = y + 8 end
    for i, p in ipairs(profs) do
      local col = (i - 1) % 2
      if col == 0 then
        if i > 1 then y = math.max(colY[0], colY[1]) + 16 end
        colY[0], colY[1] = y, y
      end
      local right = (p.skill or 0) > 0 and tostring(p.skill) or ""
      if p.n > 0 then right = (right ~= "" and right .. "  ·  " or "") .. string.format(L["%d recipes"], p.n) end
      add("prof", (L[p.prof] or p.prof), { col = col, icon = G.ProfessionIcon(p.prof), right = right, rightW = 130,
        fill = (p.skill or 0) > 0 and p.skill / 300 or nil, color = { r = 0.90, g = 0.66, b = 0.30 } })
      local list = G.Recipes(m, p.prof)
      local st = FLT.GuildScanState and FLT.GuildScanState(p.prof)
      if type(st) == "table" then add("dim", string.format(L["Reading recipes: %d of %d"], st[1], st[2]), { col = col })
      elseif #list == 0 then
        local none = FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[p.prof]
        local failed = FLT.MemberRecipesFailed and FLT.MemberRecipesFailed(who, p.prof)
        add("dim", not none and L["This profession has no recipes."] or at and whose == who and L["Loading..."]
          or failed and L["The game sent no recipes. Try again when this member is online."]
          or load:IsShown() and (m.online and L["Not loaded yet."] or L["Not loaded yet: this member is offline. They load by themselves when you are both online."]) or L["No recipes known."], { col = col })
      elseif #list < 10 and (p.skill or 0) >= 75 and not mine then -- (from asking the game recipe by recipe)
        add("dim", L["Only some are known so far."], { col = col })
      end
      any = any or #list > 0
      local first = #recipes
      for _, r in ipairs(list) do
        if matches(r) then
          recipes[#recipes + 1] = { r = r, prof = p.prof, col = col, y = colY[col] + 2 }
          colY[col] = colY[col] + RSTEP
        end
      end
      if #list > 0 and #recipes == first then add("dim", L["No recipe found."], { col = col }) end
    end
    box:SetShown(any)
    if #profs > 0 then y = math.max(colY[0], colY[1]) end
    for i = n + 1, #lines do lines[i]:Hide() end
    child:SetHeight(math.max(1, y))
    drawRecipes()
  end

  -- reputation: your own characters (saved at their last login)
  local function reputation(rec)
    n, y = 0, 0
    recipes = {}; box:Hide(); load:Hide()
    local head
    for _, r in ipairs(rec and rec.rep or {}) do
      if r.h ~= head then head = r.h; if head then add("head", head) end end
      local st = r.st or 4
      local label = _G["FACTION_STANDING_LABEL" .. st]
      local m = r.m or 0
      add("rep", r.n, { fill = m > 0 and (r.v or 0) / m or 1, color = type(FACTION_BAR_COLORS) == "table" and FACTION_BAR_COLORS[st] or nil, rightW = 190,
        right = (type(label) == "string" and label or tostring(st)) .. (m > 0 and string.format("  %d / %d", r.v or 0, m) or "") })
    end
    if n == 0 then add("dim", L["No reputation saved for this character yet."]) end
    for i = n + 1, #lines do lines[i]:Hide() end
    child:SetHeight(math.max(1, y))
    drawRecipes()
  end

  function d:SetMember(m)
    if find ~= "" and not (self.m and m and self.m.name == m.name) then find = ""; box:SetText("") end -- (another one: all of his)
    self.m = m; self:Refresh()
  end
  function d:Refresh()
    local m = self.m
    whisper:SetShown(m ~= nil); invite:SetShown(m ~= nil)
    if not m then
      self.empty:SetText(G.Name() and L["Pick a guild member on the left."] or L["You are not in a guild."])
      self:Draw(nil)
      return
    end
    whisper:SetEnabled(m.online); invite:SetEnabled(m.online)
    local rec = G.Record(m)
    local when = rec and not rec.mine and rec.t and string.format(rec.own and L["saved %s"] or L["inspected %s"], FLT.Ess.Ago and FLT.Ess.Ago(rec.t) or "")
    local page = self:Draw({ rec = rec, unit = rec and (rec.mine and "player" or G.UnitOf(m)) or nil, hide = { rep = not (rec and rec.own) },
      -- (level) name title; the name's colour is the class (user 2026-12-26: one line less)
      name = "|cffb8b2a8(" .. (m.lv or 0) .. ")|r " .. classHex(m.class) .. (m.name and G.Short(m.name) or "?") .. "|r"
        .. ((m.rank or "") ~= "" and "  |cffb8b2a8" .. m.rank .. "|r" or ""),
      line2 = G.WhereText(m) .. (specText(rec) and ("  ·  " .. specText(rec)) or "") .. (when and ("  ·  " .. when) or ""),
      missing = L["Not seen yet. The game sends gear and talents only for players near you: they are read by themselves when this member is near."] })
    if FLT.AutoGuildRecipes then FLT.AutoGuildRecipes(m.short or m.name, function() return d:IsVisible() end) end
    if page == "profs" then professions(m) elseif page == "rep" then reputation(rec) end
  end
  return d
end

-- the tab ------------------------------------------------------------------------------------------------------------------------
local function createPanel(parent)
  local f = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(f, parent)
  local st = G.Settings()
  local text = ""
  local head = UI.PageHeader(f, { x = 0, y = 0, right = 46, placeholder = L["Name, class, zone, profession, recipe..."],
    onSearch = function(t) text = t or ""; if f.Refresh then f:Refresh() end end })

  local swap = UI.GoldButton(f, L["Swap layer"], 96, 22, nil, 11); swap:SetPoint("RIGHT", head.box, "LEFT", -16, 0)
  swap:SetScript("OnClick", function() FLT.Ess.Layers.Toggle() end)
  -- Stats (GuildStats.lua, user 2026-12-31): the guild by class, profession and raid attunement in place of the member
  local statsOn = false
  local statsBtn = UI.GoldButton(f, L["Stats"], 70, 22, nil, 11); statsBtn:SetPoint("RIGHT", swap, "LEFT", -6, 0)
  statsBtn:SetScript("OnClick", function() statsOn = not statsOn; f:Refresh() end)

  -- the member's pages across the top, his guild below them on the left (UI.PageNav)
  local nav = UI.NAV_TABS and UI.TabStrip(f, -56) or nil
  local down = nav and 32 or 0
  local onlineBtn = UI.GoldButton(f, L["Online only"], nav and 84 or 100, 22, nil, 11); onlineBtn:SetPoint("TOPLEFT", 8, -62 - down)
  onlineBtn:SetScript("OnClick", function() st.online = not st.online or nil; f:Refresh() end)
  local sortBtn = UI.GoldButton(f, "", nav and 90 or 110, 22, nil, 11); sortBtn:SetPoint("LEFT", onlineBtn, "RIGHT", 6, 0)
  sortBtn:SetScript("OnClick", function()
    local i = 1
    for k, s in ipairs(G.SORTS) do if s == st.sort then i = k end end
    st.sort = G.SORTS[i % #G.SORTS + 1]; f:Refresh()
  end)
  local count = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); count:SetPoint("LEFT", sortBtn, "RIGHT", 8, 0)
  if nav then count:SetWidth(LIST_W + 26 - 198); count:SetJustifyH("LEFT"); count:SetWordWrap(false) end -- (the name is beside it)
  count:SetTextColor(0.72, 0.70, 0.66)
  local host = CreateFrame("Frame", nil, f); host:SetPoint("TOPLEFT", LIST_W + 32, nav and -84 or -86); host:SetPoint("BOTTOMRIGHT", -6, 4)
  local detail = newDetail(host, nav)
  local stats = G.NewStats(host)

  local selected
  -- what a member's card has besides name and line: his professions
  local function addToCard(r)
    r.name:SetPoint("RIGHT", -70, 0)
    r.profs = {}
    for k = 1, 4 do
      local t = r:CreateTexture(nil, "ARTWORK"); t:SetSize(ICON, ICON); t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      t:SetPoint("TOPRIGHT", -8 - (k - 1) * (ICON + 2), -5)
      r.profs[k] = t
    end
  end
  local people = FLT.Ess.PlayerList(f, { top = -94 - down, w = LIST_W, subY = -20, wheel = 3, make = addToCard, onClick = function(self) f.Select(self.key) end })
  local empty = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisable"); empty:SetPoint("TOPLEFT", people.sf, "TOPLEFT", 10, -12)
  empty:SetWidth(LIST_W - 20); empty:SetJustifyH("LEFT"); empty:SetWordWrap(true)

  function f:Refresh()
    local gname = G.Name()
    head:Set("Interface\\Icons\\INV_Shirt_GuildTabard_01", gname and ("<" .. gname .. ">") or L["Guild"],
      L["Your guild: who plays what, where, their professions and recipes, and the gear and talents of those you inspected."])
    if onlineBtn.SetActive then onlineBtn:SetActive(st.online and true or false) end
    sortBtn:SetLabel(L[SORT_LABEL[st.sort] or SORT_LABEL.online])
    local list = gname and G.List(text, st.online, st.sort) or {}
    local found
    for i, m in ipairs(list) do
      local r = people.row(i); r.key = m.name
      local rec = G.Record(m)
      r.name:SetText(classHex(m.class) .. G.Short(m.name) .. "|r  |cff9d9d9d" .. (m.lv or "?") .. "|r"
        .. (specText(rec) and ("  |cff8fb3ff" .. specText(rec) .. "|r") or ""))
      local sub = m.hit and ("|cffffd100" .. (m.hit.n or "") .. "|r") or ((m.rank or "") .. "  ·  " .. G.WhereText(m))
      r.sub:SetText(sub)
      local profs = G.Professions(m)
      for k, t in ipairs(r.profs) do
        local p = profs[k]
        t:SetShown(p ~= nil)
        if p then FLT.SetTex(t, G.ProfessionIcon(p.prof)) end
      end
      r:SetAlpha(m.online and 1 or 0.75)
      if r.card then r.card:SetSelected(m.name == selected) end
      if m.name == selected then found = m end
    end
    people.done(#list)
    if not found and list[1] and not selected then selected = list[1].name; return self:Refresh() end
    local online = 0
    for _, m in ipairs(list) do if m.online then online = online + 1 end end
    count:SetText(string.format(L["%d members, %d online"], #list, online))
    empty:SetShown(#list == 0)
    empty:SetText(not gname and L["You are not in a guild."] or (text ~= "" and L["Nothing matches the search."]) or L["The guild roster is loading..."])
    detail:SetMember(found)
    if statsBtn.SetActive then statsBtn:SetActive(statsOn) end
    detail:SetShown(not statsOn); stats:SetShown(statsOn)
    if statsOn then stats:Set(list) end
  end
  function f.Select(key) selected = key; statsOn = false; f:Refresh() end

  -- a new roster or inspect: drawn again a moment later
  local due = false
  G.OnChange(function(recipes)
    if due or not f:IsShown() then return end
    if recipes and text == "" then detail:Refresh() return end -- (the list has none of it; with a search it may)
    due = true
    C_Timer.After(0.5, function() due = false; if f:IsShown() then f:Refresh() end end)
  end)
  f:SetScript("OnShow", function(self)
    G.Request()
    if FLT.RequestGuildCrafters then FLT.RequestGuildCrafters() end
    self:Refresh()
  end)
  G._tab, G._detail = f, detail
  f:Hide()
  return f
end

UI.RegisterPanel({ key = "essguild", glyph = "Interface\\Icons\\INV_Shirt_GuildTabard_01", label = N"Guild", order = 15, tabWidth = 80, create = createPanel })

-- /ess guild [name]: the tab, on that member when given
function G.Open(who)
  FLT:OpenPanel("essguild")
  if who and G._tab then
    for _, m in ipairs(G.List(who:lower())) do G._tab.Select(m.name); break end
  end
end
