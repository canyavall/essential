"""The offline preview (tools/preview): the whole addon loads in it, every tab opens and draws, clicks reach the frames."""
import json
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402


class PreviewTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = P.Game([], None, None, (1920, 1080))  # a new install: no saved data

    def state(self):
        return json.loads(self.g.state(True))

    def test_loads_and_opens_the_window(self):
        s = self.state()
        self.assertEqual([e["msg"] for e in s["errors"]], [])
        self.assertGreater(len(s["draw"]), 100)
        self.assertTrue(self.g.lua.execute("return OneForAllFrame ~= nil and OneForAllFrame:IsVisible()"))

    def test_every_tab_opens_without_errors(self):
        keys = self.g.lua.execute("local o = {} for _, s in ipairs(Essential.UI.panels) do o[#o + 1] = s.key end return table.concat(o, ' ')")
        for key in keys.split():
            self.g.lua.execute("PV.Try(Essential.OpenPanel, Essential, ...)", key)
            self.g.pv.Tick(0.1)
            s = self.state()
            self.assertEqual([e["msg"] for e in s["errors"]], [], key)
            self.assertGreater(len(s["draw"]), 50, key)

    def test_dungeon_head_buttons_leave_the_views(self):
        """Worth it? and Statistics lie over the dungeon page: every other head button closes them and shows its own page."""
        r = self.g.lua.execute("""
          local E = Essential; E:OpenPanel("dungeons")
          local d; for _, x in ipairs(E.DUNGEONS) do if x.name == "Scholomance" then d = x end end
          E.UI.OpenDungeon(d); PV.Tick(0.1)
          local by = {}
          local function walk(f) for _, c in ipairs({ f:GetChildren() }) do
            if c._label and c:IsVisible() then by[c._label:GetText() or ""] = by[c._label:GetText() or ""] or c end; walk(c) end end
          walk(OneForAllFrame)
          local row = by["Bosses & Loot"]:GetParent(); by = {} -- (the side menu has a "Quests" and a "Statistics" too)
          walk(row)
          local bad, n = {}, 0
          for _, view in ipairs({ "Worth it?", "Statistics" }) do
            for _, page in ipairs({ "Bosses & Loot", "Quests", "Key", "Map" }) do
              if by[page] then
                n = n + 1
                by[view]:Click(); PV.Tick(0.1)
                if not E.Ess.HeadOverlayShown() then bad[#bad + 1] = view .. " did not open" end
                by[page]:Click(); PV.Tick(0.1)
                if E.Ess.HeadOverlayShown() then bad[#bad + 1] = view .. " stays over " .. page end
              end
            end
          end
          by["Worth it?"]:Click(); by["Statistics"]:Click(); local other = E.Ess.HeadOverlayShown()
          E.UI.OpenDungeon(d, d.bosses[2].name)
          return n, table.concat(bad, ", "), other, E.Ess.HeadOverlayShown()
        """)
        self.assertGreaterEqual(r[0], 6)
        self.assertEqual(r[1:], ("", True, False))
        self.assertEqual([e["msg"] for e in self.state()["errors"]], [])

    def test_trying_on_an_item_changes_the_numbers(self):
        """Armory: pointing at an item shows its change, a click keeps it on, another click or Reset takes it off again."""
        r = self.g.lua.execute("""
          local E = Essential; E:OpenPanel("armory"); PV.Tick(0.1)
          local P, box
          local function walk(f) for _, c in ipairs({ f:GetChildren() }) do if c.paintSlots then P = c end; if c.Fit then box = c end; walk(c) end end
          walk(OneForAllFrame)
          P.SelectTab("bis"); PV.Tick(0.3)
          local rows = {}
          local function find(f) for _, c in ipairs({ f:GetChildren() }) do if c.e and c.val and c:IsVisible() then rows[#rows + 1] = c end; find(c) end end
          -- (the list is made in portions of a few milliseconds a frame: more frames on a busy computer)
          for _ = 1, 200 do find(P); if rows[2] then break end; rows = {}; PV.Tick(0.05) end; PV.Tick(0.3); rows = {}; find(P)
          local function changes() local n = 0; for _, c in ipairs({ box:GetChildren() }) do if c.diff and c:IsShown() and (c.diff:GetText() or "") ~= "" then n = n + 1 end end return n end
          local row, out = rows[1], {}
          out[1] = changes()
          row:GetScript("OnEnter")(row); out[2] = changes() > 0
          row:GetScript("OnLeave")(row); out[3] = changes()
          row:Click(); out[4] = changes() > 0 and P.triedOn(row.e.id)
          row:Click(); out[5] = changes()
          row:Click("RightButton"); P:Refresh(true); out[6] = changes() > 0
          for _, c in ipairs({ row, rows[2] }) do c:Click() end
          P.tryOn(rows[2].e.id); out[7] = changes()
          return box:IsShown(), unpack(out)
        """)
        self.assertEqual(r, (True, 0, True, 0, True, 0, True, 0))
        self.assertEqual([e["msg"] for e in self.state()["errors"]], [])

    def test_blocked_actions_are_saved(self):
        """The game's "blocked from an action" popup is no Lua error: Ess/Debug.lua saves it from its event."""
        r = self.g.lua.execute("""
          PV.FireEvent("ADDON_ACTION_BLOCKED", "SomeAddon", "Frame:Hide()")
          PV.FireEvent("ADDON_ACTION_BLOCKED", "SomeAddon", "Frame:Hide()")
          local e = Essential.Ess.Debug.Log()[1]
          return e.msg, e.n
        """)
        self.assertEqual(r, ("ADDON_ACTION_BLOCKED: SomeAddon called Frame:Hide()", 2))

    def test_a_click_runs_the_button(self):
        g = self.g
        g.lua.execute("""
          PV_CLICKED = nil
          local b = CreateFrame("Button", nil, UIParent); b:SetSize(40, 20); b:SetPoint("TOPLEFT", 10, -10)
          b:SetFrameStrata("TOOLTIP"); b:SetScript("OnClick", function(_, btn) PV_CLICKED = btn end)
        """)
        g.pv.MouseMove(20, 15); g.pv.MouseDown(20, 15, "LeftButton"); g.pv.MouseUp(20, 15, "LeftButton")
        self.assertEqual(g.lua.globals().PV_CLICKED, "LeftButton")

    def test_anchors_and_text(self):
        g = self.g
        r = g.lua.execute("""
          local f = CreateFrame("Frame", nil, UIParent); f:SetSize(200, 100); f:SetPoint("CENTER")
          local c = CreateFrame("Frame", nil, f); c:SetPoint("TOPLEFT", 10, -10); c:SetPoint("BOTTOMRIGHT", -10, 10)
          local fs = c:CreateFontString(nil, "OVERLAY", "GameFontNormal"); fs:SetPoint("TOPLEFT"); fs:SetWidth(60); fs:SetText("one two three four five")
          return c:GetWidth(), c:GetHeight(), f:GetLeft(), fs:GetStringHeight() > 14
        """)
        self.assertEqual(r[:3], (180, 80, 860))
        self.assertTrue(r[3])  # the text wraps into more lines

    def test_resize_windows(self):
        """Quality of Life > Resize Blizzard windows: Ctrl + right drag, remembered, normal size again when switched off."""
        r = self.g.lua.execute("""
          local Q, down, key, oldDown = Essential.QoL, true, PV.mods, IsMouseButtonDown
          local mx, my = PV.mx, PV.my
          IsMouseButtonDown = function() return down end
          MacroFrame = CreateFrame("Frame", "MacroFrame", UIParent); local f = MacroFrame
          f:SetSize(300, 300); f:SetPoint("TOPLEFT", 200, -200)
          local press, release = function() f:GetScript("OnMouseDown")(f, "RightButton") end, function() f:GetScript("OnMouseUp")(f, "RightButton") end
          local function drag(dx) PV.mx, PV.my = 300, 300; press(); PV.mx = 300 + dx; PV.Tick(0.05); release(); return math.floor(f:GetScale() * 100 + 0.5) end
          Q.Set("resizeWindows", true)
          PV.mods = {}; local plain = drag(80)
          PV.mods = { ctrl = true }
          local left = f:GetLeft() * f:GetScale()
          local bigger = drag(80)
          local moved = math.abs(f:GetLeft() * f:GetScale() - left)
          local limit = drag(900)
          f:Hide(); Q.Set("resizeWindows", false); local off = f:GetScale()
          local ignored = drag(-80)
          Q.Set("resizeWindows", true); local again = f:GetScale()
          -- a moved window stays where it is on the screen when its size goes back to normal
          Q.Set("moveWindows", true); f:Show(); drag(-160)
          local function at() return f:GetLeft() * f:GetScale(), f:GetTop() * f:GetScale() end
          local x1, y1 = at(); local small = f:GetScale()
          Q.ResetWindowSizes(); local reset = f:GetScale()
          local x2, y2 = at(); f:Hide(); f:Show(); local x3, y3 = at()
          local stays = small ~= 1 and math.abs(x1 - x2) < 2 and math.abs(y1 - y2) < 2 and math.abs(x1 - x3) < 2 and math.abs(y1 - y3) < 2
          Q.Set("moveWindows", nil)
          Q.Set("resizeWindows", nil); IsMouseButtonDown, PV.mods, PV.mx, PV.my = oldDown, key, mx, my
          return plain, bigger, moved < 1, limit, off, ignored, again, reset, stays
        """)
        self.assertEqual(r, (100, 120, True, 150, 1, 100, 1.5, 1, True))
        self.assertEqual([e["msg"] for e in self.state()["errors"]], [])

    def test_rares_on_the_map(self):
        """Quality of Life > World Map > Rare creatures: skulls with names, spots shared, switched off, other maps, your side's left out."""
        r = self.g.lua.execute("""
          local w, MR, Q = WorldMapFrame, Essential.MapRares, Essential.QoL
          local oldMap, oldText = w.GetMapID, Essential.RARE_SPAWNS
          Essential.RARE_SPAWNS = [[
901|1|One|10|10|||50.0,50.0;20.0,20.0
901|2|Two|11|12|e||50.2,50.0
901|3|Ours|9|9||A|70,70
901|4|Theirs|9|9||H|80,80
9011|5|Else|1|1|||5,5
]]
          local side = UnitFactionGroup; UnitFactionGroup = function() return "Alliance" end
          w:SetSize(1000, 660); w:ClearAllPoints(); w:SetPoint("TOPLEFT", 50, -50)
          w.ScrollContainer:SetAllPoints(w); w.ScrollContainer.Child:SetAllPoints(w.ScrollContainer)
          local map = 901; w.GetMapID = function() return map end; w:Show(); MR.Refresh()
          local t, names = MR._pins(), {}
          for i, p in ipairs(t) do names[i] = p.text:GetText() or "" end
          t[1]:GetScript("OnEnter")(t[1]); local glow = t[1].glow:IsShown() and t[2].glow:IsShown() and not t[3].glow:IsShown()
          local lines = GameTooltip:NumLines()
          t[1]:GetScript("OnLeave")(t[1]); local dark = not t[1].glow:IsShown()
          local n = #t
          Q.Set("mapRares", false); local off = #MR._pins()
          Q.Set("mapRares", nil); MR.Refresh(); local again = #MR._pins()
          map = 902; MR.Refresh(); local other = #MR._pins()
          w:Hide(); w.GetMapID, Essential.RARE_SPAWNS, UnitFactionGroup = oldMap, oldText, side
          return n, table.concat(names, "|"), glow, dark, lines, off, again, other
        """)
        self.assertEqual(r, (4, "One|||Theirs", True, True, 6, 0, 4, 0))
        self.assertEqual([e["msg"] for e in self.state()["errors"]], [])

    def test_quests_on_the_map_you_can_and_cannot_take(self):
        """Yellow: can be taken; red (own switch): level, earlier quest or not offered by the giver; gone: its next quest is done."""
        r = self.g.lua.execute("""
          local E = Essential
          local w, MQ, Q, D = WorldMapFrame, E.MapQuests, E.QoL, E.Ess.Quests
          local mapID, get, isDone, best, name = w.GetMapID, D.Get, E.IsQuestDoneReal, C_Map.GetBestMapForUnit, UnitName
          local lv, NL = UnitLevel("player"), string.char(10)
          local function q(id, req, pre, n) return id .. "|" .. lv .. "|" .. req .. "|0|||0|" .. pre .. "||||" .. n .. NL end
          E.QUEST_PINS[902] = "!10,10,Giver" .. NL .. q(990001, 1, "", "Now") .. q(990002, 1, "", "Old step")
            .. "!20,20,Later" .. NL .. q(990003, lv + 2, "", "High") .. q(990004, 1, "990001", "Second") .. q(990005, lv + 9, "", "Far")
            .. "!30,30,Child" .. NL .. q(990006, 1, "", "Part")
          D.Get = function(id) if id == 990002 then return { nx = 990010 } elseif id == 990006 then return { par = 990011 } end end
          E.IsQuestDoneReal = function(_, id) return id == 990010 end
          C_Map.GetBestMapForUnit = function() return 902 end
          UnitName = function(u) if u == "npc" then return "Giver" end return name(u) end
          w:SetSize(1000, 600); w:ClearAllPoints(); w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50, -50); w.ScrollContainer:SetAllPoints(w); w.ScrollContainer.Child:SetAllPoints(w.ScrollContainer)
          w.GetMapID = function() return 902 end; w:Hide(); w:Show()
          local function now()
            MQ.Refresh()
            local out, spots, pool = {}, MQ._spots()
            for i, s in ipairs(spots) do
              local a = {}
              for _, x in ipairs(s.avail) do a[#a + 1] = x.name end
              for _, x in ipairs(s.locked) do a[#a + 1] = "-" .. x.name end
              local _, g = pool[i].tex:GetVertexColor()
              out[i] = table.concat(a, ",") .. (g < 0.5 and " red" or "")
            end
            return table.concat(out, "; ")
          end
          local out = { now() }
          Q.Set("mapQuestsLocked", true); out[2] = now()
          Q.Set("mapQuestGivers", false); out[3] = now(); Q.Set("mapQuestGivers", nil)
          MQ.Learn({}); out[4] = now()
          MQ.Learn({ [990001] = true }); out[5] = now()
          Q.Set("mapQuestsLocked", nil); MQ.Learn({}); out[6] = now()
          OneForAllCharDB.questRefused.level = lv - 1; out[7] = now()
          OneForAllCharDB.questRefused = nil
          w:Hide(); w.GetMapID, D.Get, E.IsQuestDoneReal, C_Map.GetBestMapForUnit, UnitName = mapID, get, isDone, best, name
          E.QUEST_PINS[902] = nil
          return table.concat(out, " / ")
        """)
        rest = "-High,-Second red; -Part red"
        self.assertEqual(r.split(" / "), ["Now", "Now; " + rest, rest, "-Now red; " + rest, "Now; " + rest, "", "Now"])
        self.assertEqual([e["msg"] for e in self.state()["errors"]], [])

    def test_the_bar_under_the_map(self):
        """Kinds and single nodes on / off, "only this" and back, its place under the map or on the full screen map's edge, the option."""
        r = self.g.lua.execute("""
          local E = Essential
          local w, MB, Q, P, G = WorldMapFrame, E.MapBar, E.QoL, E.Ess.GatherPins, E.Ess.Gather
          local oldMap, spots = w.GetMapID, G.DB().spots
          G.DB().spots = { [901] = { { x = .1, y = .1, node = "Peacebloom", k = "herb" }, { x = .2, y = .1, node = "Peacebloom", k = "herb" },
            { x = .3, y = .1, node = "Silverleaf", k = "herb" }, { x = .4, y = .1, node = "Copper Vein", k = "mine" } } }
          w:SetSize(1000, 600); w:ClearAllPoints(); w:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50, -50)
          w.ScrollContainer:SetAllPoints(w); w.ScrollContainer.Child:SetAllPoints(w.ScrollContainer)
          w.GetMapID = function() return 901 end; w:Hide(); w:Show(); MB.Refresh()
          local it = {}
          for _, i in ipairs(MB.ITEMS) do it[i.key] = i end
          local function n() return P._placed.world end
          local out = { n() }
          MB.Toggle(it.herb); out[#out + 1] = n(); MB.Toggle(it.herb); out[#out + 1] = n()
          P.ShowNode("Peacebloom", false); P.RefreshWorld(); out[#out + 1] = n()
          local list = P.NodesOn(901, "herb"); out[#out + 1] = #list .. list[1].name .. list[1].count .. tostring(list[1].hidden)
          P.ShowNode("Peacebloom", true)
          MB.Toggle(it.quests); local quests = Q.Get("mapQuests")
          MB.Only(it.rares)
          out[#out + 1] = n(); out[#out + 1] = tostring(Q.Get("mapRares")) .. tostring(Q.Get("mapLandmarks"))
          MB.Only(it.rares)
          out[#out + 1] = n(); out[#out + 1] = tostring(Q.Get("mapLandmarks")) .. tostring(Q.Get("mapQuests") == quests)
          MB.Toggle(it.quests)
          P.Settings().world = false; MB.Toggle(it.mine); out[#out + 1] = n(); P.Settings().noKind = nil
          local b = MB._bar()
          local under = b:GetTop() <= w:GetBottom()
          w.IsMaximized = function() return true end; MB.Place(); local inside = b:GetBottom() >= w:GetBottom(); w.IsMaximized = nil
          Q.Set("mapBar", false); local off = b:IsShown(); Q.Set("mapBar", nil); MB.Refresh(); local on = b:IsShown()
          w:Hide(); w.GetMapID = oldMap; G.DB().spots = spots; P.RefreshWorld()
          for i, v in ipairs(out) do out[i] = tostring(v) end
          return table.concat(out, " "), under, inside, off, on
        """)
        self.assertEqual(r, ("4 1 4 2 2Peacebloom2true 0 truefalse 4 truetrue 1", True, True, False, True))
        self.assertEqual([e["msg"] for e in self.state()["errors"]], [])


if __name__ == "__main__":
    unittest.main()
