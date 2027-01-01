"""The looks of the addon's windows (UI/Looks.lua): each of the five draws every page, colours are turned right, the choice is saved;
Settings > Appearance (UI/Appearance.lua): palettes, own colours per look, transparency, shadow, the sample."""
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402


def game(look):
    saved = 'OneForAllDB = { window = { look = "%s" } }' % look if look else None
    return P.Game([], None, saved, (1920, 1080))


class LooksTest(unittest.TestCase):
    def errors(self, g):
        return [e["msg"] for e in json.loads(g.state(True))["errors"]]

    def test_ember_has_a_low_head_without_the_back_button(self):
        for look, back in (("ember", False), ("onyx", True)):
            g = game(look)
            r = g.lua.execute("""
              Essential:OpenPanel("armory"); Essential:OpenPanel("talents")
              local U = Essential.UI
              return U.backButton ~= nil, U.GoBack(), U.ActiveTab()""")
            self.assertEqual(r, (back, True, "armory"), look)
            self.assertEqual(self.errors(g), [])
        r = game("ember").lua.execute("local l = Essential.Look; return l.headH <= 64, l.menuTop - l.headH, l.contentTop - l.headH")
        self.assertEqual(r, (True, 4, 4))  # menu and page start at the same height

    def every_page(self, look):
        g = game(look)
        run = g.lua.execute
        self.assertEqual(run("return Essential.Looks.current"), look)
        for key in run("local o = {} for _, s in ipairs(Essential.UI.panels) do o[#o + 1] = s.key end return table.concat(o, ' ')").split():
            run("PV.Try(Essential.OpenPanel, Essential, ...)", key)
            g.pv.Tick(0.1)
            self.assertEqual(self.errors(g), [], key)
        run("Essential.UI.Confirm('Sure?', function() end, 'Yes')")
        self.assertEqual(self.errors(g), [])
        return g

    def test_ember(self):
        self.every_page("ember")

    def test_classic_uses_the_games_art(self):
        g = self.every_page("classic")
        r = g.lua.execute("""
          local E = Essential; local b = E.UI.GoldButton(UIParent, "Go", 80, 22)
          local red, border = false, false
          for _, t in ipairs({ b:GetRegions() }) do if t.GetTexture and t:GetTexture() == E.UI.ART.button then red = true end end
          local function look(f) for _, t in ipairs({ f:GetRegions() }) do if t.GetTexture and t:GetTexture() == E.UI.ART.window then border = true end end end
          look(OneForAllFrame); for _, c in ipairs({ OneForAllFrame:GetChildren() }) do look(c) end
          return red, border
        """)
        self.assertEqual(r, (True, True))

    def appearance(self, look):
        g = game(look)
        g.lua.execute("""PV.Try(Essential.OpenPanel, Essential, "settings"); PV.Try(Essential.UI.ShowSettingsPage, "appearance")""")
        self.assertEqual(self.errors(g), [])
        return g

    def test_appearance_shows_every_look_and_palette(self):
        g = self.appearance("ember")
        g.lua.execute("""
          local E = Essential; local L, A = E.Looks, E.UI.Appearance
          for _, key in ipairs(L.ORDER) do
            PV.Try(A.Pick, key)
            assert(#L.PALETTES[key] == 5 and L.HasPalette(key, L.PALETTES[key][1]))
            for i, p in ipairs(L.PALETTES[key]) do
              L.UsePalette(key, p); PV.Try(A.Refresh)
              assert(L.HasPalette(key, p) and L.Changed(key) == not (i == 1 and key == "ember"), key .. i)
            end
            L.UsePalette(key, L.PALETTES[key][1])
          end
          assert(E.Look == E.Look and L.current == "ember" and next(OneForAllDB.window.colors) == nil)
        """)
        self.assertEqual(self.errors(g), [])

    def test_own_colours_belong_to_one_look(self):
        """The sample has them at once, the windows after a reload, the other looks never."""
        g = self.appearance("ember")
        r = g.lua.execute("""
          local E = Essential; local L = E.Looks; local before = E.Look.accent[1]
          L.SetColor("ember", "accent", 0.1, 0.2, 0.9); L.SetColor("ember", "back", 0.05, 0.02, 0.10)
          local d = L.Draft("ember")
          local out = { E.Look.accent[1] == before, d.accent[3], L.Changed("ember"), L.Draft("grove").accent[3] }
          L.Use("ember") -- (what the reload does)
          local r, gr, b = E.SkinC(0.065, 0.058, 0.048)
          out[5], out[6], out[7] = E.SkinC(1, 0.82, 0.2), b > r and r > gr, L.Changed("ember")
          return unpack(out, 1, 7)
        """)
        self.assertEqual(r, (True, 0.9, True, 0.46, 0.1, True, False))
        self.assertEqual(self.errors(g), [])

    def test_a_bright_background_stays_dark(self):
        r = game("onyx").lua.execute("""
          local L = Essential.Looks; L.SetColor("onyx", "back", 1, 1, 1); L.Use("onyx"); return (Essential.SkinC(0.17, 0.165, 0.16))
        """)
        self.assertLess(r, 0.56)

    def test_colour_picker_cancel_keeps_the_original(self):
        g = self.appearance("grove")
        r = g.lua.execute("""
          local E = Essential; local L, pick = E.Looks, nil
          E.UI.PickColor = function(old, fn) pick = fn end
          E.UI.Appearance.swatches[1]:GetScript("OnClick")(nil, "LeftButton")
          pick(1, 0, 0); local during = L.Colors("grove").accent[1]
          pick(0.80, 0.89, 0.46, true)
          return during, next(L.Colors("grove")) == nil, L.Changed("grove")
        """)
        self.assertEqual(r, (1, True, False))

    def test_the_old_background_and_text_colour_move_to_the_look(self):
        g = P.Game([], None, 'OneForAllDB = { window = { look = "grove", bgColor = { 0.1, 0.02, 0.02 }, textColor = { 0.5, 1, 0.5 } } }', (1920, 1080))
        r = g.lua.execute("""
          local w = OneForAllDB.window
          return w.bgColor == nil and w.textColor == nil, w.colors.grove.back[1], w.colors.grove.white[1], Essential.Look.white[1]
        """)
        self.assertEqual(r, (True, 0.1, 0.5, 0.5))

    def test_transparency_and_shadow(self):
        g = self.appearance("ember")
        r = g.lua.execute("""
          local UI = Essential.UI; local a, s = UI.GetShadow()
          UI.SetWindowAlpha(0.2); UI.SaveShadow(0, 30)
          local shown = OneForAllFrame._shadow[1]:IsShown(); UI.SaveShadow(0.8, 30)
          return a, s, UI.GetWindowAlpha(), shown, OneForAllFrame._shadow[1]:IsShown(), OneForAllFrame._shadow[1]:GetWidth(), OneForAllDB.window.shadow
        """)
        self.assertEqual(r, (0.5, 18, 0.4, False, True, 60, 0.8))

    def test_modules_are_three_boxes_in_a_row(self):
        for look in ("ember", "grove", "onyx", "classic"):
            g = game(look)
            r = g.lua.execute("""
              PV.Try(Essential.Ess.ModuleManager.Open); PV.Tick(0.1)
              local MM = Essential.Ess.ModuleManager; local c = MM._panel.cards
              local per, bad = 0, {}
              for i, b in ipairs(c) do
                if math.abs(b:GetTop() - c[1]:GetTop()) < 1 then per = per + 1 end
                local text = b.deps:IsShown() and b.deps or b.desc
                if text:GetBottom() < b.toggle:GetTop() or b:GetRight() > MM._panel:GetRight() then bad[#bad + 1] = b.name:GetText() end
              end
              return per, #c == #MM.LIST, table.concat(bad, ", ")
            """)
            self.assertEqual(r, (3, True, ""), look)
            self.assertEqual(self.errors(g), [])

    def test_the_tools_are_modules(self):
        """Info bar, Dungeon tracker ... (2026-12-26, were Quality of Life > Tools): boxes among the modules, on and off at once,
        their options on the Modules page; the addon's search and the settings' search still find them."""
        g = game("ember")
        r = g.lua.execute("""
          local E = Essential; local UI, MM, Q = E.UI, E.Ess.ModuleManager, E.QoL
          MM.Open(); PV.Tick(0.1)
          local P, box = MM._panel, nil
          for i, m in ipairs(MM.LIST) do if m.key == "lootfeed" then box = P.cards[i] end end
          local out = {}
          local function note(...) for i = 1, select("#", ...) do out[#out + 1] = (select(i, ...)) end end
          Q.Set("lootFeed", true); P:Refresh()
          note(box.toggle._label:GetText(), box.open._label:GetText())
          local waits = MM.Pending(); box.toggle:Click(); note(Q.Get("lootFeed"), box.toggle._label:GetText(), MM.Pending() ~= waits)
          local function rows() -- the option rows on the page
            local n, bad = 0, 0
            local function walk(f) for _, c in ipairs({ f:GetChildren() }) do
              if c.rightW and c:IsVisible() then n = n + 1; if c:GetRight() > P.sf:GetRight() + 1 then bad = bad + 1 end end
              walk(c)
            end end
            walk(P.child); return n, bad
          end
          note((rows())); box.open:Click(); PV.Tick(0.1)
          local n, bad = rows(); note(n >= 5, bad, P.back:IsShown(), box:IsShown())
          P.back:Click(); note((rows())); note(box:IsShown())
          -- every one of them has options
          local empty = 0
          for _, m in ipairs(MM.LIST) do if m.setting then MM.OpenOptions(m.key); PV.Tick(0.1); if rows() == 0 then empty = empty + 1 end end end
          note(empty)
          UI.QoLShow("Show loot feed"); PV.Tick(0.1); note(P.view, UI.ActiveTab())
          E:OpenPanel("qol"); UI.QoLSearch("weapon skill-ups"); PV.Tick(0.1)
          local found = 0
          local function look(f) for _, c in ipairs({ f:GetChildren() }) do if c.name == "Show weapon skill-ups" and c.rightW and c:IsVisible() then found = found + 1 end look(c) end end
          look(UI.EnsurePanel("qol")); note(found)
          UI.QoLSearch(""); MM.OpenOptions("lootfeed"); PV.Tick(0.1); n = rows(); note(n >= 5)
          return unpack(out)
        """)
        self.assertEqual(r, ("Turn off", "Options", False, "Turn on", False, 0, True, 0, True, False, 0, True, 0, "lootfeed", "settings", 1, True))
        self.assertEqual(self.errors(g), [])

    def test_the_search_opens_the_right_settings_page(self):
        g = game("ember")
        r = g.lua.execute("""
          local UI = Essential.UI; Essential:OpenPanel("settings")
          return UI.settingsPageOf["Colours"], UI.settingsPageOf["Modules"], UI.settingsPageOf["Profiles"]
        """)
        self.assertEqual(r, ("appearance", "modules", None))

    def places(self, g):
        """The open page and every menu entry shown: left and right edges, and the window's."""
        return g.lua.execute("""
          local E, f = Essential, OneForAllFrame; E:OpenPanel("essquests"); PV.Tick(0.1)
          local page = E.UI.EnsurePanel("essquests")
          local l, r, n, words = 1e9, 0, 0, 0
          local function walk(x) for _, c in ipairs({ x:GetChildren() }) do
            if c.glyph and c._label and c:IsVisible() then
              n = n + 1; l, r = math.min(l, c:GetLeft()), math.max(r, c:GetRight()); if c._label:IsShown() then words = words + 1 end
            end
            if c ~= page then walk(c) end
          end end
          walk(f)
          return { n = n, words = words, menuL = l, menuR = r, pageL = page:GetLeft(), pageR = page:GetRight(), L = f:GetLeft(), R = f:GetRight() }
        """)

    def test_grove_has_its_menu_on_the_right(self):
        p = self.places(self.every_page("grove"))
        self.assertGreater(p["n"], 10)
        self.assertGreaterEqual(p["menuL"], p["pageR"])
        self.assertLessEqual(p["menuR"], p["R"])

    def test_the_menu_can_be_on_either_side(self):
        for look, other in (("ember", "right"), ("grove", "left"), ("onyx", "right")):
            g = P.Game([], None, 'OneForAllDB = { window = { look = "%s", side = { %s = "%s" } } }' % (look, look, other), (1920, 1080))
            p = self.places(g)
            self.assertEqual(self.errors(g), [], look)
            self.assertGreater(p["n"], 10)
            if other == "right":
                self.assertGreaterEqual(p["menuL"], p["pageR"], look)
                self.assertLessEqual(p["menuR"], p["R"], look)
            else:
                self.assertLessEqual(p["menuR"], p["pageL"], look)
                self.assertGreaterEqual(p["menuL"], p["L"], look)

    def test_the_side_is_chosen_per_look(self):
        g = self.appearance("ember")
        r = g.lua.execute("""
          local E = Essential; local L, A = E.Looks, E.UI.Appearance
          local function press(s) A.sides[s]:GetScript("OnClick")(A.sides[s]) end
          local out = { A.sides.left:IsShown(), L.Changed("ember") }
          press("right"); out[3], out[4], out[5] = L.Side("ember"), L.Changed("ember"), L.Side("onyx")
          L.UsePalette("ember", L.PALETTES.ember[2]); L.UsePalette("ember", L.PALETTES.ember[1]); out[6] = L.Side("ember")
          press("left"); out[7], out[8] = L.Changed("ember"), OneForAllDB.window.side == nil
          for _, k in ipairs({ "classic", "grove" }) do A.Pick(k); out[#out + 1] = A.sides.right:IsShown() end
          return unpack(out, 1, 10)""")
        self.assertEqual(r, (True, False, "right", True, "left", "right", False, True, False, True))
        self.assertEqual(self.errors(g), [])

    def test_onyx_has_a_rail_of_icons(self):
        p = self.places(self.every_page("onyx"))
        self.assertGreater(p["n"], 10)
        self.assertEqual(p["words"], 0)
        self.assertLess(p["menuR"] - p["L"], 70)
        self.assertGreaterEqual(p["pageL"], p["menuR"])

    def test_a_pages_entries_are_a_side_list(self):
        """2026-12-31: the pages' entries are a list on the side again in every look (2026-12-28 to 12-31 they were tabs).
        Professions keeps its list on the side in every look (user, 2026-12-29)."""
        for look in ("ember", "grove", "onyx", "classic"):
            g = P.Game([], None, 'OneForAllDB = { window = { look = "%s" } }' % look, (1920, 1080))
            r = g.lua.execute("""
              local E, out = Essential, {}
              local UI = E.UI
              for _, key in ipairs({ "armory", "talents", "dungeons", "qol", "essguild", "essinspect" }) do E:OpenPanel(key) end
              local before = #UI.navEntries; E:OpenPanel("professions")
              local strips, rows, over, side, prof = {}, 0, 0, 0, 0
              for i, b in ipairs(UI.navEntries) do
                local nav = b:GetParent()
                if nav.tabs then
                  if not strips[nav] then strips[nav] = true; rows = math.max(rows, nav:GetHeight()) end
                  if b:IsShown() and b:GetRight() > nav:GetRight() + 0.5 then over = over + 1 end
                elseif i > before then prof = prof + 1
                else side = side + 1 end
              end
              local n = 0; for _ in pairs(strips) do n = n + 1 end
              return n, rows, over, side > 0, E.Ess.Guild._tab ~= nil, prof""")
            n, rows, over, side, guild, prof = r
            self.assertGreater(prof, 10, look)
            self.assertTrue(guild)
            self.assertEqual(over, 0, look)
            # 2026-12-31 (user: "go back to sidebar for armory, talents, statistics, dungeons and raids, collections"): a list in every look;
            # the same day the Armory alone got tabs across the top ("the whole left side disappears") - the one strip, in one row
            self.assertEqual((n, side), (1, True), look)
            self.assertLessEqual(rows, 30, look)

    def test_guild_recipes_show_their_reagents_and_open_in_professions(self):
        """2026-12-28, user: "on hover let me see the required items and then on click open profession on the proper recipe"."""
        g = P.Game([], None, 'OneForAllDB = { window = { look = "ember" } }', (1920, 1080))
        r = g.lua.execute("""
          local E = Essential
          IsInGuild = function() return true end; GetGuildInfo = function() return "Night Watch" end
          GetNumGuildMembers = function() return 1 end
          GetGuildRosterInfo = function() return "Ann Smith", "Member", 3, 60, "PRIEST", "Orgrimmar", "", "", true, 0, "PRIEST", 0, 0, false, false, 0, "g-1" end
          E.GuildProfessionsOf = function() return { Alchemy = { skill = 275, line = 171 } } end
          local G, all, want = E.Ess.Guild, { t = time(), Alchemy = {} }, 0
          for _, r in ipairs(E.PROFESSION_RECIPES.Alchemy) do all.Alchemy[r.s] = true; want = want + 1 end
          G.Shared = function() return all end
          PV.FireEvent("GUILD_ROSTER_UPDATE"); G.Open("ann"); PV.Tick(0.3)
          local d = G._detail; d.page = "profs"; d:Refresh()
          local list, cards = d._recipes()
          local n, first = #list, cards[1].e
          local lines, add = {}, GameTooltip.AddDoubleLine
          GameTooltip.AddDoubleLine = function(tt, a, ...) lines[#lines + 1] = a; return add(tt, a, ...) end
          cards[1]:GetScript("OnEnter")(cards[1]); GameTooltip.AddDoubleLine = add
          local shown, all_there = 0, #lines == #first.r.r + 1
          for _, c in ipairs(cards) do if c:IsShown() then shown = shown + 1 end end
          d.recipeBox:SetText("dreamfoil"); d.recipeBox:GetScript("OnTextChanged")(d.recipeBox)
          local found, bad = d._recipes(), 0
          for _, e in ipairs(found) do
            local has = e.r.n:lower():find("dreamfoil", 1, true)
            for _, rg in ipairs(e.r.r) do if (rg[3] or ""):lower():find("dreamfoil", 1, true) then has = true end end
            if not has then bad = bad + 1 end
          end
          local prof, spell
          E.UI.EnsurePanel("professions")
          local open = E.ShowRecipeInProfessions
          E.ShowRecipeInProfessions = function(p, s) prof, spell = p, s; return open(p, s) end
          local picked = cards[2].e.r.s
          cards[2]:Click(); PV.Tick(0.2)
          return n == want, shown > 5 and shown < 60, all_there, #found > 0 and #found < n, bad, prof, spell == picked, d:IsVisible()""")
        self.assertEqual(tuple(r), (True, True, True, True, 0, "Alchemy", True, False))

    def test_first_start_and_old_names(self):
        self.assertEqual(game(None).lua.execute("return Essential.Looks.current"), "ember")
        for old, now in (("ellesmere", "ember"), ("gold", "ember"), ("grove", "grove")):
            self.assertEqual(game(old).lua.execute("return Essential.Looks.current"), now, old)

    def test_texts_keep_the_looks_font(self):
        """Also a text whose font object is changed later (list heads)."""
        r = game("onyx").lua.execute("""
          local fs = Essential.NewFS(UIParent, nil, "OVERLAY", "GameFontNormal"); local a = fs:GetFont()
          fs:SetFontObject("GameFontHighlightSmall"); return a, (fs:GetFont())
        """)
        self.assertIn("ARIALN", r[0])
        self.assertIn("ARIALN", r[1])

    def test_colours(self):
        """Golds and greys become the look's; item quality, class and status colours stay; the 5th value (chosen row) goes through."""
        for look in ("ember", "grove", "onyx", "classic"):
            g = game(look)
            r = g.lua.execute("""
              local E, bad = Essential, {}
              for name, c in pairs({ legendary = { 1, 0.5, 0 }, epic = { 0.64, 0.21, 0.93 }, rare = { 0, 0.44, 0.87 }, green = { 0.12, 1, 0 },
                red = { 1, 0.13, 0.13 }, druid = { 1, 0.49, 0.04 }, warrior = { 0.78, 0.61, 0.43 } }) do
                local r, g, b = E.SkinC(c[1], c[2], c[3])
                if r ~= c[1] or g ~= c[2] or b ~= c[3] then bad[#bad + 1] = name end
                r, g, b = E.Look.Ink(c[1], c[2], c[3])
                if r ~= c[1] or g ~= c[2] or b ~= c[3] then bad[#bad + 1] = name .. " text" end
              end
              local r = E.SkinC(1, 0.82, 0.2)
              local _, _, _, a, on = E.SkinC(0.22, 0.155, 0.055, 0.98, true)
              return table.concat(bad, ", "), r == E.Look.accent[1], a, on
            """)
            self.assertEqual(r, ("", True, 0.98, True), look)

    def test_aurora_is_gone(self):
        """2026-12-31, user: "remove aurora theme" - a saved aurora opens as ember."""
        g = game("aurora")
        self.assertEqual(g.lua.execute("return Essential.Looks.Saved(), Essential.Looks.list.aurora"), ("ember", None))

    def test_the_choice_is_saved(self):
        g = game(None)
        r = g.lua.execute("""
          local L = Essential.Looks
          L.Slash("onyx"); local a = OneForAllDB.window.look
          L.Slash("nonsense"); local b = OneForAllDB.window.look
          L.Slash("ember")
          return a, b, OneForAllDB.window.look, L.Saved(), L.current
        """)
        self.assertEqual(r, ("onyx", "onyx", "ember", "ember", "ember"))
        self.assertEqual(self.errors(g), [])


if __name__ == "__main__":
    unittest.main()
