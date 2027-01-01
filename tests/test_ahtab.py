"""The auction house's Essential tab (UI/AHTab.lua): only the scan button, its status and links into Essential's window."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wowenv import Env  # noqa: E402

GAME = r"""
NOW = 1797400000
time = function() return NOW end
GetRealmName = function() return "Larriane" end
FLT.UI = {}
FS = {}
FLT.NewFS = function(parent) local fs = parent:CreateFontString(); FS[#FS + 1] = fs; return fs end
FLT.SafeCall = function(_, fn, ...) return fn(...) end
OneForAllDB = { ahScan = { ["Larriane-Alliance"] = { t = NOW - 3600, fixed = {} } } }
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame")
AuctionHouseFrame.Tabs = { CreateFrame("Button") }
OPENED = {}
FLT.OpenPanel = function(_, key) OPENED[#OPENED + 1] = "panel:" .. key end
FLT.UI.ArmoryCheapUpgrades = function() OPENED[#OPENED + 1] = "cheap" end
FLT.Ess = { AuctionUI = { Open = function() OPENED[#OPENED + 1] = "auction" end } }
"""


class AHTabTest(unittest.TestCase):
    def setUp(self):
        self.env = Env()
        self.env.run(GAME)
        self.env.load("AHScan.lua")
        self.env.load("UI/AHTab.lua")
        ev = None
        for f in self.env.g.CREATED.values():
            if f._events and f._events["AUCTION_HOUSE_SHOW"] and f._scripts and f._scripts["OnEvent"]:
                ev = f  # the last one made is the tab's (AHScan.lua's comes first)
        self.env.g.TABEV = ev
        self.env.run('TABEV._scripts.OnEvent(TABEV, "AUCTION_HOUSE_SHOW")')

    def buttons(self):
        return self.env.run("""
          local out = {}
          for _, f in ipairs(CREATED) do if f._kind == "Button" and f._text then out[#out + 1] = f._text end end
          return table.concat(out, "|")
        """).split("|")

    def test_page_has_scan_and_links_only(self):
        b = self.buttons()
        self.assertIn("Scan auction", b)
        self.assertIn("Auction prices", b)
        self.assertIn("Armory: Cheap Upgrades", b)
        self.assertNotIn("Buy", b)  # the old item list and its buy button are gone

    def test_links_open_essential(self):
        r = self.env.run("""
          for _, f in ipairs(CREATED) do
            if f._kind == "Button" and (f._text == "Auction prices" or f._text == "Armory: Cheap Upgrades") then f._scripts.OnClick(f) end
          end
          return table.concat(OPENED, ",")
        """)
        self.assertEqual(r, "auction,panel:armory,cheap")

    def test_status_shows_the_last_scan(self):
        r = self.env.run("""
          for _, f in ipairs(FS) do
            local t = rawget(f, "_text")
            if type(t) == "string" and t:find("Last scan here") then return t end
          end
        """)
        self.assertIsNotNone(r)


if __name__ == "__main__":
    unittest.main()
