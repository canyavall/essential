"""Gathering statistics: gathers seen from the gathering spell + loot window (or fishing loot), items from the loot
chat lines, sessions split by pauses, zone rates, values at auction prices, and the Gathering tab."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_auction import make_env as auction_env  # noqa: E402

GAME = r"""
CLOCK = 100
GetTime = function() return CLOCK end
GetSpellInfo = function(id) local n = ({ [2366] = "Herb Gathering", [2575] = "Mining" })[id]; return n end
FISHING = false
IsFishingLoot = function() return FISHING end
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
FLT.QoL = { Money = function(c) return c .. "c" end }
GatherMate2HerbDB = { [1451] = { [1] = 1, [2] = 1, [3] = 1 } }
ForeverFishingDB = { fishingLocations = { ["Silithus: Cenarion Hold"] = 5, ["Silithus"] = 2, ["Tanaris: Gadgetzan"] = 4 } }
C_Map = { GetMapInfo = function(id) return { name = id == 1451 and "Silithus" or "Elsewhere" } end }
local G
function GATHER(node, items, spell)
  G = FLT.Ess.Gather
  G.OnEvent("UNIT_SPELLCAST_SENT", "player", node, "guid", spell or 2366)
  CLOCK = CLOCK + 2
  G.OnEvent("LOOT_READY")
  G.OnEvent("LOOT_OPENED")
  for _, it in ipairs(items or {}) do
    local link = "|cffffffff|Hitem:" .. it[1] .. "::::::::60:::::|h[" .. it[2] .. "]|h|r"
    G.OnEvent("CHAT_MSG_LOOT", it[3] and ("You receive loot: " .. link .. "x" .. it[3] .. ".") or ("You receive loot: " .. link .. "."))
  end
  G.OnEvent("LOOT_CLOSED")
  CLOCK = CLOCK + 10
end
"""


def make_env():
    env = auction_env()
    env.run(GAME)
    for f in ("TrackerWindow", "Creatures", "Gather", "Farm", "GatherPins", "GatherUI", "GatherTracker"):
        env.load("Ess/%s.lua" % f)
    return env


class GatherTest(unittest.TestCase):
    def setUp(self):
        self.env = make_env()

    def test_herbs_items_and_totals(self):
        r = self.env.run("""
          GATHER("Peacebloom", { { 2447, "Peacebloom", 3 } })
          NOW = NOW + 60
          GATHER("Peacebloom", { { 2447, "Peacebloom", 2 }, { 765, "Silverleaf" } })
          local db = FLT.Ess.Gather.DB()
          local nd = db.nodes.Peacebloom
          return nd.n, nd.kind, nd.items[2447], nd.items[765], nd.zones.Silithus, #db.sessions, db.sessions[1].n,
                 db.zones.Silithus.herb.secs, db.items[2447].name
        """)
        self.assertEqual(r, (2, "herb", 5, 1, 2, 1, 2, 60, "Peacebloom"))

    def test_loot_without_gather_spell_ignored(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          G.OnEvent("LOOT_READY")                       -- a mob's corpse
          G.OnEvent("CHAT_MSG_LOOT", "You receive loot: |Hitem:4306::|h[Silk Cloth]|h.")
          G.OnEvent("LOOT_CLOSED")
          G.OnEvent("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "g", 2575)
          CLOCK = CLOCK + 30                            -- cast long ago, then a corpse
          G.OnEvent("LOOT_READY")
          local n = 0 for _ in pairs(G.DB().nodes) do n = n + 1 end
          return n, #G.DB().sessions
        """)
        self.assertEqual(r, (0, 0))

    def test_fishing_mining_sessions_and_value(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          FLT.Ess.Auction.Record({ [2770] = { 50, 1, "Copper Ore" }, [6303] = { 10, 1, "Raw Slitherskin Mackerel" } })
          GATHER("Copper Vein", { { 2770, "Copper Ore", 4 } }, 2575)
          NOW = NOW + 300
          FISHING = true
          GATHER(nil, { { 6303, "Raw Slitherskin Mackerel" } }, 0)
          FISHING = false
          NOW = NOW + G.IDLE + 1                        -- long pause: new session
          GATHER("Copper Vein", { { 2770, "Copper Ore" } }, 2575)
          G.EndSession()
          NOW = NOW + 10
          GATHER("Copper Vein", {}, 2575)
          local s = G.DB().sessions
          local v, missing = G.Value(s[1].items)
          return #s, s[1].kinds.mine, s[1].kinds.fish, v, missing, G.DB().nodes.Fishing.n, G.DB().nodes["Copper Vein"].n
        """)
        self.assertEqual(r, (3, 1, 1, 200, 0, 1, 3))  # (210 less the auction house's 5 %)

    def test_new_session_on_zone_change(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          G.AddGather("herb", "Peacebloom", "Elwynn Forest", 1000)
          G.AddGather("herb", "Peacebloom", "Elwynn Forest", 1060)
          G.AddGather("herb", "Silverleaf", "Westfall", 1120)    -- other zone: new session
          G.AddGather("herb", "Silverleaf", "Westfall", 1180)
          local s = G.DB().sessions
          return #s, s[1].n, s[2].n, s[2].zone
        """)
        self.assertEqual(r, (2, 2, 2, "Westfall"))

    def test_parse_loot(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          local a, b, c = G.ParseLoot("You receive loot: |cff1eff00|Hitem:13463::::|h[Dreamfoil]|h|rx2.")
          local d = G.ParseLoot("Xeenaa receives loot: |Hitem:1::|h[x]|h.")
          return a, b, c, d
        """)
        self.assertEqual(r, (13463, "Dreamfoil", 2, None))

    def test_history_and_tab(self):
        r = self.env.run("""
          GatherMate2 = { GetNameForNode = function() return "Peacebloom" end }
          FLT.Ess.Gather.ImportGM2()
          GatherMate2 = nil
          GATHER("Peacebloom", { { 2447, "Peacebloom", 3 } })
          local known, fished = FLT.Ess.Gather.KnownNodes(), FLT.Ess.Gather.FishingHistory()
          local GUI = FLT.Ess.GatherUI
          GUI.Open("zones")
          local zsel = GUI._state.selected
          GUI.Open("totals")
          local tsel = GUI._state.selected
          GUI.Open("sessions")
          return known.Silithus.herb, fished.Silithus, fished.Tanaris, zsel, tsel, GUI._state.selected
        """)
        self.assertEqual(r, (3, 7, 4, "Silithus", "Peacebloom", 1))

    def test_node_items_for_pin_prices(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          local old = FLT.Ess.Auction
          FLT.Ess.Auction = { OnUpdate = function() end, Each = function() return pairs({ [2770] = { p = 50, n = "Copper Ore" }, [10620] = { p = 900, n = "Thorium Ore" }, [765] = { p = 10, n = "Silverleaf" } }) end }
          G.AddGather("herb", "Peacebloom", "Elwynn Forest", 1000)
          G.AddItem("Peacebloom", 2447, "Peacebloom", 2)
          G.AddItem("Peacebloom", 765, "Silverleaf", 1)
          local a, b, c, d = G.NodeItems("Peacebloom"), G.NodeItems("Rich Thorium Vein"), G.NodeItems("Silverleaf"), G.NodeItems("Floating Wreckage")
          FLT.Ess.Auction = old
          return a[1], a[2], b[1], c[1], #d
        """)
        self.assertEqual(tuple(r), (2447, 765, 10620, 765, 0))

    def test_pin_tooltip_lines_once(self):
        r = self.env.run("""
          local pin = { zone = 1451, coords = 5000500000, title = "Peacebloom" }
          local tt = GameTooltip
          tt._lines = {}
          tt.GetOwner = function() return pin end
          tt.NumLines = function(self) return #self._lines end
          tt:Show(); tt:Show(); tt:Show()
          local once = #tt._lines
          tt._lines = {}                         -- a new SetText: filled again
          tt:Show()
          tt.GetOwner = nil
          return once, #tt._lines
        """)
        self.assertEqual(tuple(r), (1, 1))

    def test_pin_tooltip_once_when_lines_added_between_shows(self):
        # the minimap: another addon adds a line and shows the tooltip again (the line count changed); ours stay once
        r = self.env.run("""
          local pin = { zone = 1451, coords = 5000500000, title = "Peacebloom" }
          local tt = GameTooltip
          tt._lines = {}
          tt.GetOwner = function() return pin end
          tt.NumLines = function(self) return #self._lines end
          tt.GetName = function() return "GameTooltip" end
          for i = 1, 10 do _G["GameTooltipTextLeft" .. i] = { GetText = function() return tt._lines[i] end } end
          tt:Show()
          tt:AddLine("from another addon")
          tt:Show(); tt:Show()
          local n = 0
          for _, l in ipairs(tt._lines) do if l == "Never picked here" then n = n + 1 end end
          tt.GetOwner, tt.GetName = nil, nil
          for i = 1, 10 do _G["GameTooltipTextLeft" .. i] = nil end
          return n, #tt._lines
        """)
        self.assertEqual(tuple(r), (1, 2))

    def test_import_gathermate2_once(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          GatherMate2MineDB = { [1451] = { [5000500000] = 5, [9000900000] = 5, [1000100000] = 99 } }
          local NAMES = { ["Herb Gathering"] = { [1] = "Peacebloom" }, Mining = { [5] = "Copper Vein" } }
          G.AddSpot("Copper Vein", 1451, 0.5, 0.5, 50)      -- picked by you: the import doesn't double it
          local none = G.ImportGM2()                        -- GatherMate2 not loaded: nothing, retried next login
          GatherMate2 = { GetNameForNode = function(_, t, id) return NAMES[t] and NAMES[t][id] end }
          local n = G.ImportGM2()
          local again = G.ImportGM2()
          GatherMate2 = nil
          local list, grey = G.DB().spots[1451], 0
          for _, s in ipairs(list) do if s.n == 0 then grey = grey + 1 end end
          local k = G.KnownNodes().Silithus
          return none, n, again, #list, grey, k.herb, k.mine, G.SpotStats(1451, 0.9, 0.9, "Copper Vein")
        """)
        self.assertEqual(tuple(r), (None, 4, None, 5, 4, 3, 1, 0, None))  # (the own spot: no gather record here, so no kind)

    def test_pins_on_world_map(self):
        r = self.env.run("""
          local G, P = FLT.Ess.Gather, FLT.Ess.GatherPins
          local added = {}
          local lib = { AddWorldMapIconMap = function(_, ref, f, map, x, y) added[#added + 1] = f end,
            RemoveAllWorldMapIcons = function() added = {} end, AddMinimapIconMap = function() end, RemoveAllMinimapIcons = function() end }
          LibStub = function(name) return name == "HereBeDragons-Pins-2.0" and lib or nil end
          WorldMapFrame = { IsShown = function() return true end, GetMapID = function() return 1451 end }
          G.AddSpot("Peacebloom", 1451, 0.25, 0.5, 50)
          G.AddSpot("Silverleaf", 1451, 0.75, 0.5, 50)
          G.AddSpot("Silverleaf", 1, 0.75, 0.5, 50)
          local n = P.RefreshWorld()
          local f = added[1]
          GameTooltip._lines = {}
          GameTooltip.GetOwner = function() return f end
          GameTooltip.NumLines = function(self) return #self._lines end
          GameTooltip:Show()
          local tip = GameTooltip._lines[1]
          GameTooltip.GetOwner = nil
          P.Settings().world = false
          local off = P.RefreshWorld()
          GatherMate2 = {}; P.Settings().world = true
          local gm = P.RefreshWorld()
          GatherMate2, LibStub, WorldMapFrame = nil, nil, nil
          return n, #added, f.title, f.zone, f.coords, off, gm
        """)
        self.assertEqual(tuple(r), (2, 0, "Peacebloom", 1451, 2500500000, 0, 0))

    def test_layer_logged_with_picked_herb(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          local POS = { GetXY = function() return 0.25, 0.5 end }
          C_Map.GetBestMapForUnit = function() return 1451 end
          C_Map.GetPlayerMapPosition = function() return POS end
          GATHER("Peacebloom")                                  -- layer not known: nothing written
          local before = #G.DB().layers
          FLT.Ess.Layers = { Layer = function() return "5123", "1" end }
          GATHER("Peacebloom")
          FLT.Ess.Layers = nil
          local e = G.DB().layers[1]
          return before, #G.DB().layers, e.layer, e.cont, e.map, e.x, e.node, e.kind
        """)
        self.assertEqual(tuple(r), (0, 1, "5123", "1", 1451, 0.25, "Peacebloom", "herb"))

    def test_minimap_pin_near_turns_ring(self):
        r = self.env.run("""
          local G, P = FLT.Ess.Gather, FLT.Ess.GatherPins
          FLT.Ess.TrackRing = { Yards = function() return 100 end }
          local DIST = {}
          local lib = { AddMinimapIconMap = function(_, ref, f) DIST[f] = DIST[f] or 500 end, RemoveAllMinimapIcons = function() end,
            AddWorldMapIconMap = function() end, RemoveAllWorldMapIcons = function() end,
            GetVectorToIcon = function(_, f) return 0, DIST[f] end }
          LibStub = function(name) return name == "HereBeDragons-Pins-2.0" and lib
            or name == "HereBeDragons-2.0" and { GetPlayerZonePosition = function() return 0.5, 0.5, 1451 end } or nil end
          G.AddSpot("Peacebloom", 1451, 0.25, 0.5, 50)       -- picked long ago
          local n = P.RefreshMinimap()
          local f
          for k in pairs(DIST) do f = k end
          P.NearTick()
          local far = f.near
          DIST[f] = 80
          P.NearTick()
          local near = f.near
          DIST[f] = 95                                       -- still within the ring (100)
          local cnt, best = P.NearTick()
          LibStub, FLT.Ess.TrackRing = nil, nil
          return n, far, near, f.near, cnt, best
        """)
        self.assertEqual(tuple(r), (1, False, True, True, 1, 95))

    def test_pins_stay_put_while_farming(self):
        # 2026-12-24, user: "yellow squares blinking like crazy": every kill took the pins off and on again
        r = self.env.run("""
          local G, P, F = FLT.Ess.Gather, FLT.Ess.GatherPins, FLT.Ess.Farm
          FLT.Ess.TrackRing = { Yards = function() return 100 end }
          local FAR, drawn, last = 80, 0, nil
          local lib = { AddMinimapIconMap = function(_, ref, f) drawn = drawn + 1; last = f end, RemoveAllMinimapIcons = function() end,
            AddWorldMapIconMap = function() end, RemoveAllWorldMapIcons = function() end, GetVectorToIcon = function() return 0, FAR end }
          LibStub = function(name) return name == "HereBeDragons-Pins-2.0" and lib
            or name == "HereBeDragons-2.0" and { GetPlayerZonePosition = function() return 0.5, 0.5, 1451 end } or nil end
          G.DB().spots[1451] = { { x = 0.2, y = 0.2, node = "Peacebloom", n = 0, k = "herb" } }
          P.RefreshMinimap()
          local first, ring = drawn, last.near                -- a ring at once, not an icon first
          P.RefreshMinimap(true); P.RefreshMinimap(true)                    -- the same spots: nothing taken off
          local same = drawn
          local told = {}
          G.OnUpdate(function(what) told[#told + 1] = tostring(what) end)
          for i = 1, 6 do F.AddKill(100, "Silithus") end
          local kill = told[#told]
          G.AddGather("herb", "Peacebloom", "Silithus")
          FAR = 103; P.NearTick(); local edge = last.near     -- just past the edge it stays a ring
          FAR = 120; P.NearTick(); local out = last.near
          G.DB().spots[1451][2] = { x = 0.4, y = 0.2, node = "Copper Vein", n = 0, k = "mine" }
          P.RefreshMinimap(true)
          LibStub, FLT.Ess.TrackRing = nil, nil
          return first, ring, same, kill, told[#told], edge, out, drawn
        """)
        self.assertEqual(tuple(r), (1, True, 1, "nil", "nodes", True, False, 3))

    def test_near_check_sees_the_same_as_every_pin_one_by_one(self):
        # 2026-12-24: the check reads the player's place once and leaves the far pins alone; walking about must show the same rings
        # as asking the map library for each pin
        r = self.env.run("""
          local G, P = FLT.Ess.Gather, FLT.Ess.GatherPins
          FLT.Ess.TrackRing = { Yards = function() return 100 end }
          local T, px, py, asked = 1000, 0, 0, 0
          GetTime = function() return T end
          local at = {}
          local lib = { AddMinimapIconMap = function(_, ref, f, map, x, y) at[f] = { x * 2000, y * 2000 } end, RemoveAllMinimapIcons = function() end,
            AddWorldMapIconMap = function() end, RemoveAllWorldMapIcons = function() end,
            GetVectorToIcon = function(_, f) asked = asked + 1; return 0, math.sqrt((at[f][1] - px) ^ 2 + (at[f][2] - py) ^ 2) end }
          local hbd = { GetPlayerZonePosition = function() return px / 2000, py / 2000, 1451 end,
            GetPlayerWorldPosition = function() return px, py, 1 end,
            GetWorldCoordinatesFromZone = function(_, x, y) return x * 2000, y * 2000, 1 end }
          LibStub = function(name) return name == "HereBeDragons-Pins-2.0" and lib or hbd end
          local spots = {}
          for i = 0, 99 do spots[i + 1] = { x = (i % 10) / 10, y = math.floor(i / 10) / 10, node = "Peacebloom", n = 0, k = "herb" } end
          G.DB().spots[1451] = spots
          P.RefreshMinimap()
          local want, bad, rings = {}, 0, 0
          for step = 1, 200 do
            if step % 3 > 0 then px, py = (step * 37) % 2000, (step * 11) % 2000 end      -- (every third look: standing still)
            T = T + 0.25
            local near = P.NearTick()
            local n = 0
            for f, p in pairs(at) do
              local d = math.sqrt((p[1] - px) ^ 2 + (p[2] - py) ^ 2)
              want[f] = d <= 100 * (want[f] and P.NEAR_KEEP or 1)
              if d <= 100 then n = n + 1 end
              if want[f] ~= f.near then bad = bad + 1 end
              if f.near then rings = rings + 1 end
            end
            if n ~= near then bad = bad + 1 end
          end
          LibStub, FLT.Ess.TrackRing = nil, nil
          return bad, rings > 100, asked
        """)
        self.assertEqual(tuple(r), (0, True, 0))

    def test_icons_without_background(self):
        self.env.load("Ess/GatherIcons.lua")
        r = self.env.run("""
          local G, P = FLT.Ess.Gather, FLT.Ess.GatherPins
          C_Item = C_Item or {}
          local old, items = C_Item.GetItemIconByID, G.NodeItems
          C_Item.GetItemIconByID = function(id) return 1000 + id end
          G.NodeItems = function(node) return { node == "Peacebloom" and 2447 or 5 } end
          local a, b = P.Icon({ node = "Peacebloom" }), P.Icon({ node = "Some new herb" })
          C_Item.GetItemIconByID, G.NodeItems = old, items
          local names = {}
          for _, n in pairs(FLT.Ess.GatherIcons) do names[#names + 1] = n end
          return a, b, table.concat(names, " ")
        """)
        self.assertEqual(r[0], "Interface\\AddOns\\Essential_Gathering\\Ess\\icons\\inv_misc_flower_02")
        self.assertEqual(r[1], 1005)  # (no picture of ours: the game's icon)
        icons = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "Essential_Gathering", "Ess", "icons")
        for name in set(r[2].split()) | {"inv_misc_flower_02", "inv_ore_copper_01", "inv_misc_fish_02"}:
            with open(os.path.join(icons, name + ".tga"), "rb") as fh:
                data = fh.read()
            self.assertEqual((data[2], data[16], data[12], data[14]), (2, 32, 16, 16), name)  # (uncompressed, with alpha)
            self.assertEqual(min(data[21:18 + 16 * 16 * 4:4]), 0, name)

    def test_ring_image_is_a_circle(self):
        path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "Essential_Gathering", "Ess", "gather_ring.tga")
        with open(path, "rb") as fh:
            data = fh.read()[18:]
        alpha = [data[i] for i in range(3, len(data), 4)]
        at = lambda x, y: alpha[y * 32 + x]  # noqa: E731
        self.assertEqual((at(16, 16), at(2, 2), at(29, 2)), (0, 0, 0))         # hollow, no corners
        self.assertEqual((at(16, 3), at(3, 16), at(7, 7)), (255, 255, 255))  # the same width all round

    def test_pin_tooltip_counts_picks(self):
        r = self.env.run("""
          local G = FLT.Ess.Gather
          POS = { 1451, 0.5000, 0.5000 }
          LibStub = function() return { GetPlayerZonePosition = function() return POS[2], POS[3], POS[1] end,
            GetZoneDistance = function(_, m, x1, y1, _, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) * 4000 end } end
          GATHER("Peacebloom", {})
          NOW = NOW + 3600
          POS = { 1451, 0.5010, 0.5000 }               -- 4 yards away: same node
          GATHER("Peacebloom", {})
          POS = { 1451, 0.6, 0.6 }                     -- another node
          GATHER("Peacebloom", {})
          FISHING = true; GATHER(nil, {}, 0); FISHING = false   -- fishing has no node
          NOW = NOW + 7200
          local function tip(coords, title)
            local tt = { lines = {}, AddLine = function(self, t) self.lines[#self.lines + 1] = t end,
              GetOwner = function() return { zone = 1451, coords = coords, title = title } end }
            local ok = G.OnPinTooltip(tt)
            return ok and tt.lines[1]
          end
          local spots = 0 for _ in pairs(G.DB().spots[1451]) do spots = spots + 1 end
          return spots, tip(5000500000, "Peacebloom"), tip(5000500000, "Silverleaf"),
                 G.OnPinTooltip({ GetOwner = function() return {} end })
        """)
        self.assertEqual(r[0], 2)
        self.assertIn("Picked 2 times", r[1])
        self.assertIn("2 h ago", r[1])
        self.assertEqual(r[2], "Never picked here")
        self.assertFalse(r[3])

    def test_slash(self):
        self.env.load("Ess/Modules.lua")
        r = self.env.run("""
          local opened
          FLT.OpenPanel = function(_, k) opened = k end
          SlashCmdList.ESSENTIAL("gather")
          return opened
        """)
        self.assertEqual(r, "essgather")


    def test_stop_session(self):
        r = self.env.run("""local G = FLT.Ess.Gather
          GATHER("Peacebloom", { { 2447, "Peacebloom" } })
          local running = G.Running() ~= nil
          local stopped = G.EndSession()
          local after = G.Running()
          local again = G.EndSession()                       -- nothing running: nothing to stop
          GATHER("Peacebloom", { { 2447, "Peacebloom" } })   -- the next gather starts a new session
          local n = #G.DB().sessions
          NOW = NOW + G.IDLE + 1                             -- idle too long: not running any more
          return running, stopped.n, after, again, n, G.Running() == nil
        """)
        self.assertEqual(r, (True, 1, None, None, 2, True))

    def test_slash_gather_stop(self):
        self.env.load("Ess/Modules.lua")
        r = self.env.run("""local said = {}
          FLT.Msg = function(t) said[#said + 1] = t end
          FLT.Ess.GatherUI = FLT.Ess.GatherUI or { Open = function() end }
          GATHER("Peacebloom", { { 2447, "Peacebloom" } })
          SlashCmdList.ESSENTIAL("gather stop")
          SlashCmdList.ESSENTIAL("gather stop")
          return said[1], said[2]
        """)
        self.assertEqual(r, ("Farming session stopped: 0 kills, 1 gathers.", "No farming session is running."))


class NodeCountsTest(unittest.TestCase):
    def test_items_with_their_nodes(self):
        """2026-12-22: "7 x Dreamfoil (3 nodes)" - each node counts for the item it gives most; gems and fishing get none."""
        env = make_env()
        r = env.run("""
          local G = FLT.Ess.Gather
          local db = G.DB()
          db.nodes["Dreamfoil"] = { kind = "herb", n = 3, zones = {}, items = { [13463] = 7 } }
          db.nodes["Mithril Deposit"] = { kind = "mine", n = 2, zones = {}, items = { [3858] = 6, [7909] = 1 } }
          db.nodes["Fishing"] = { kind = "fish", n = 4, zones = {}, items = { [6362] = 4 } }
          db.nodes["Sungrass"] = { kind = "herb", n = 1, zones = {}, items = { [8838] = 1 } }
          local s = { nodes = { Dreamfoil = 3, ["Mithril Deposit"] = 2, Fishing = 4, Sungrass = 1 },
                      items = { [13463] = 7, [3858] = 6, [7909] = 1, [6362] = 4 } }
          local per, rest = G.NodeCounts(s)
          return per[13463], per[3858], per[7909], per[6362], #rest, rest[1] and rest[1].name
        """)
        self.assertEqual(r, (3, 2, None, None, 1, "Sungrass"))

if __name__ == "__main__":
    unittest.main()
