"""Dungeon map data (Data/DungeonMaps.lua): 2026-12-31 the All-Rights-Reserved parts of Forever Simple World Map went; the rooms of
six maps and every room height come from the game client (tools/dungeon-maps/client_maps.py)."""
import os
import re
import unittest

ESS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "Essential")
REBUILT = (48, 2970, 2974, 2994, 3001, 3039)


class DungeonMapDataTest(unittest.TestCase):
    def setUp(self):
        with open(os.path.join(ESS, "Data", "DungeonMaps.lua"), encoding="utf-8") as fh:
            self.src = fh.read()
        self.maps = {int(i): body for i, body in re.findall(r"\n  \[(\d+)\] = \{[^\n]*\n(.*?)\n  \},", self.src, re.S)}

    def test_rooms_are_well_formed(self):
        for mapid, body in self.maps.items():
            tiles = re.search(r"tiles = \{ (.*?) \},", body)
            for t in re.findall(r"\{([^{}]*)\}", tiles.group(1) if tiles else ""):
                p = t.split(",")
                self.assertIn(len(p), (7, 9), "%d: %s" % (mapid, t))
                if len(p) == 9:
                    self.assertLessEqual(float(p[7]), float(p[8]), "%d: %s" % (mapid, t))

    def test_rebuilt_maps_are_the_clients(self):
        for mapid in REBUILT:
            self.assertIn("own = true", self.maps[mapid], mapid)
            self.assertNotIn("Forever Simple World Map", re.search(r"\n  \[%d\] = \{([^\n]*)" % mapid, self.src).group(1))
        for name in ("The Drowned City", "Blackmaw Hold", "Alcaz Prison", "Shaper's Terrace", "Krol'dok Stronghold"):
            line = re.search(r'\["%s"\] = \{[^\n]*' % re.escape(name), self.src).group(0)
            self.assertIn("bosses = {} }", line)   # (their pins were read off Tarolg's 0.79.3)

    def test_every_mask_has_its_picture(self):
        for mapid, body in self.maps.items():
            if "mask = {" in body:
                there = [f for f in ("%d_mask.blp" % mapid, "%d_mask.tga" % mapid) if os.path.exists(os.path.join(ESS, "Assets", "Maps", f))]
                self.assertEqual(len(there), 1, mapid)
        for f in re.findall(r'"(w\d+)"', self.src):
            self.assertTrue(os.path.exists(os.path.join(ESS, "Assets", "Maps", f + ".blp")), f)


if __name__ == "__main__":
    unittest.main()
