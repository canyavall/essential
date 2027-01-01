"""Collections: the tabs, the writs (delivered once), pets and mounts from the game's journals."""
import json
import os
import re
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "preview"))
import preview as P  # noqa: E402

JOURNALS = """
local MO = { { 6, "Brown Horse", 458, true, false, "|cFFFFD200Vendor:|r Katie Hunter|n|cFFFFD200Zone:|r Elwynn Forest" },
  { 7, "Black Wolf", 459, false, true, "|cFFFFD200Vendor:|r Ogunaro Wolfrunner" },
  { 8, "Deathcharger", 17481, false, false, "|cFFFFD200Drop:|r Baron Rivendare|n|cFFFFD200Zone:|r Stratholme" } }
C_MountJournal = { GetMountIDs = function() return { 8, 6, 7 } end,
  GetMountInfoByID = function(id) for _, m in ipairs(MO) do if m[1] == id then return m[2], m[3], 132261, false, true, 1, false, false, nil, m[5], m[4], id end end end,
  GetMountInfoExtraByID = function(id) for _, m in ipairs(MO) do if m[1] == id then return 1, "A mount.", m[6] end end end }
local PE = { [40] = { "Bombay Cat", "|cFFFFD200Vendor:|r Donni Anthania" }, [41] = { "Cornish Rex Cat", "|cFFFFD200Vendor:|r Donni Anthania" },
  [68] = { "Smolderweb Hatchling", "|cFFFFD200Quest:|r En-Ay-Es-Tee-Why" } }
PETS_OPEN, PETS_SHOWN = true, { 40, 41, 68 }
C_PetJournal = { IsUsingDefaultFilters = function() return PETS_OPEN end, GetSearchFilter = function() return "" end, GetNumPets = function() return #PETS_SHOWN, 1 end,
  GetPetInfoByIndex = function(i) return nil, PETS_SHOWN[i], false end, GetOwnedPetIDs = function() return { "a" } end,
  GetPetInfoTableByPetID = function() return { speciesID = 41 } end, GetNumCollectedInfo = function(k) return k == 41 and 1 or 0, 1 end,
  GetPetInfoBySpeciesID = function(k) local p = PE[k]; if p then return p[1], 132599, 1, 1, p[2], "A pet." end end }
"""


class CollectionsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = P.Game([], None, None, (1920, 1080))
        cls.lua = cls.g.lua
        cls.lua.execute(JOURNALS)

    def errors(self):
        return [e["msg"] for e in json.loads(self.g.state(True))["errors"]]

    def test_every_writ_has_all_it_needs(self):
        with open(os.path.join(ROOT, "addons", "Essential_Books", "Data", "Writs.lua"), encoding="utf-8") as fh:
            rows = re.findall(r"^(\d+\|.*)$", fh.read(), re.M)
        self.assertEqual(len(rows), 150)
        for r in rows:
            self.assertNotIn("\\", r)
            self.assertRegex(r, r"^\d+\|\d+\|\d+\|[A-Z][a-z]+\|\d+\|[^|]+\|[^|]+\|\d+\|[\d.]+\|[\d.]+$")

    def test_tabs_and_their_counts(self):
        r = self.lua.execute("""
          local CO = Essential.Ess.Collections
          Essential:OpenPanel("books"); PV.Tick(0.1)
          local out, page = {}, CO._page
          for _, v in ipairs(CO.VIEWS) do
            CO.Show(v.key); PV.Tick(0.1)
            local shown = {}
            for k, f in pairs(page.views) do if f:IsShown() then shown[#shown + 1] = k end end
            out[#out + 1] = table.concat(shown, "+") .. "=" .. page.tabs[v.key]._label:GetText()
          end
          return table.concat(out, "; ")
        """)
        self.assertEqual(r, "books=Library Books  0/40; writs=Writs  0/150; pets=Pets  1/66; mounts=Mounts  1/2")
        self.assertEqual(self.errors(), [])

    def test_writs(self):
        r = self.lua.execute("""
          local E = Essential; local CO, W = E.Ess.Collections, E.Who
          E:OpenPanel("books")
          local done, log, count = E.IsQuestDone, E.EachLogQuest, W.ItemCount
          E.IsQuestDone = function(_, id) return id == 94004 end
          E.EachLogQuest = function(fn) fn(94212, "a", false); fn(94213, "b", true) end
          W.ItemCount = function(id) return id == 264014 and 1 or 0 end
          CO.Show("writs")
          local f, by = CO._page.views.writs, {}
          for _, e in ipairs(f.all) do by[e.w.quest] = e.state end
          f.state.show = "got"; f:Draw(); local got = #f.list
          f.state.show = "missing"; f.state.group = "Tailoring"; f:Draw(); local tailor = #f.list
          f.state.show, f.state.group = "all", nil
          CO._page.box:SetText("tuxedo jacket"); local found = #f.list; CO._page.box:SetText("")
          local all = #f.list
          E.IsQuestDone, E.EachLogQuest, W.ItemCount = done, log, count
          return by[94004], by[94212], by[94213], by[94214], by[94215], got, tailor, found, all, f.rows[1]:IsShown(), #f.rows < 40
        """)
        self.assertEqual(r, ("done", "log", "ready", "bag", "missing", 1, 30, 1, 150, True, True))
        self.assertEqual(self.errors(), [])

    def test_a_writ_opens_its_recipe(self):
        r = self.lua.execute("""
          local E = Essential; local CO = E.Ess.Collections
          E:OpenPanel("professions"); E:OpenPanel("books"); CO.Show("writs") -- (the professions page makes the function)
          local show, seen = E.ShowRecipeInProfessions, nil
          E.ShowRecipeInProfessions = function(p, s) seen = p .. s end
          local r = CO._page.views.writs.rows[1]; local w = r.e.w
          r:Click(); for _ = 1, 5 do PV.Tick(0.1) end
          E.ShowRecipeInProfessions = show
          local want; for _, x in ipairs(E.PROFESSION_RECIPES[w.prof]) do if x.i == w.item then want = w.prof .. x.s; break end end
          return seen == want and want ~= nil, E.UI.ActiveTab()
        """)
        self.assertEqual(r, (True, "professions"))

    def test_journals(self):
        """Where from is read out of the journal's text; mounts of the other faction are left out; a filtered pet journal is no loss."""
        r = self.lua.execute("""
          local CO = Essential.Ess.Collections
          local function text(list) local o = {}; for i, e in ipairs(list) do o[i] = e.name .. "/" .. e.group .. "/" .. tostring(e.got) end; return table.concat(o, ", ") end
          local kept = Essential.Ess.Sub("collections", {})
          local items = CO._pets(); local saved = {}
          for k, p in pairs(items) do saved[k] = p; items[k] = nil end -- (the journal alone)
          kept.pets = nil; PETS_OPEN = false
          local a, partly = CO.Pets()
          PETS_OPEN = true; local b, partly2 = CO.Pets()
          PETS_OPEN, PETS_SHOWN = false, {}; local c, partly3 = CO.Pets()
          PETS_OPEN, PETS_SHOWN = true, { 40, 41, 68 }
          for k, p in pairs(saved) do items[k] = p end
          return text(CO.Mounts()), CO.Mounts()[1].where, text(a), tostring(partly), text(b), tostring(partly2), text(c) == text(b), tostring(partly3)
        """)
        pets = "Bombay Cat/Vendor/false, Cornish Rex Cat/Vendor/true, Smolderweb Hatchling/Quest/false"
        self.assertEqual(r, ("Brown Horse/Vendor/true, Deathcharger/Drop/false", "Vendor: Katie Hunter  \u00b7  Zone: Elwynn Forest",
                             "Cornish Rex Cat/Vendor/true", "true", pets, "false", True, "false"))

    def test_pets_the_journal_leaves_out(self):
        """Pets with a known source or an auction price are added, with their place and price; the others are not."""
        r = self.lua.execute("""
          local E = Essential; local CO, A = E.Ess.Collections, E.Ess.Auction
          local price = A.Price
          A.Price = function(id) return id == 23713 and 5000000 or id == 8485 and 79900 or nil end
          E:OpenPanel("books"); CO.Show("pets")
          local f, by, crocs = CO._page.views.pets, {}, 0
          for _, e in ipairs(f.all) do by[e.id] = e; if e.item == 282047 then crocs = crocs + 1 end end
          f.state.show = "sold"; f:Draw(); local sold = #f.list; f.state.show = "missing"; f:Draw(); local missing = #f.list
          f.state.show = "all"; CO._page.box:SetText("donni"); local donni = #f.list; CO._page.box:SetText("")
          local seen; local show = E.ShowOnMap
          E.ShowOnMap = function(_, t) seen = t.name .. t.mapID end
          for _, row in ipairs(f.rows) do if row.e and row.e.id == 40 then row.map:Click() end end
          for _, row in ipairs(f.rows) do if row.e then row:GetScript("OnEnter")(row) end end
          E.ShowOnMap, A.Price = show, price
          return by[40].name, by[40].price, by[41].got, by[39].group, by[130].group, by[92] == nil, crocs, sold, missing == #f.all - 1, donni, seen, #f.all
        """)
        self.assertEqual(r[:11], ("Bombay Cat", 79900, True, "Crafted", "Auction house", True, 1, 2, True, 4, "Donni Anthania1429"))
        self.assertGreater(r[11], 60)
        self.assertEqual(self.errors(), [])

    def test_pet_list_is_well_formed(self):
        with open(os.path.join(ROOT, "addons", "Essential_Books", "Data", "Pets.lua"), encoding="utf-8") as fh:
            rows = re.findall(r"^(\d+\|.*)$", fh.read(), re.M)
        self.assertGreater(len(rows), 90)
        for r in rows:
            for s in filter(None, r.split("|")[3].split(";")):
                self.assertRegex(s, r"^([vdoq]~[^~]+~\d+(~\d+~[\d.]+~[\d.]+)?|c~[A-Z][a-z]+~\d+|i~[^~]+~\d+|e~[^~]+)$")

    def test_a_book_from_the_map_opens_its_tab(self):
        r = self.lua.execute("""
          local E = Essential; local CO = E.Ess.Collections
          E:OpenPanel("books"); CO.Show("mounts")
          E.UI.ShowBook(E.BOOKS[3]); PV.Tick(0.1)
          return CO.tab, CO._page.views.books:IsShown(), CO._page.views.mounts:IsShown()
        """)
        self.assertEqual(r, ("books", True, False))
        self.assertEqual(self.errors(), [])

    def test_a_game_without_journals(self):
        r = self.lua.execute("""
          local CO, m, p = Essential.Ess.Collections, C_MountJournal, C_PetJournal
          C_MountJournal, C_PetJournal = nil, {}
          local a, b = #CO.Mounts(), #CO.Pets()
          C_MountJournal, C_PetJournal = m, p
          return a, b
        """)
        self.assertEqual(r, (0, 0))


if __name__ == "__main__":
    unittest.main()
