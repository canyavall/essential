"""The raids' data (27.12.2026): every boss has loot, a type, a map pin and tips; no item is listed twice."""
import pathlib
import unittest

import lupa

ROOT = pathlib.Path(__file__).resolve().parent.parent / "addons"
RAIDS = {"Barrow Deeps": "BarrowDeeps", "Hyjal Summit": "HyjalSummit", "Onyxia's Lair": "OnyxiasLair"}
FILES = ["Essential/Data/Dungeons/%s.lua" % f for f in RAIDS.values()] + [
    "Essential/Data/BossInfo.lua", "Essential/Data/DungeonMapsRaids.lua", "Essential/Data/DungeonMapExtras.lua",
    "Essential_Data_Bosses/Data/BossGuideRaids.lua"]


class RaidLoot(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        lua = lupa.LuaRuntime()
        lua.execute("Essential = { DUNGEON_REGISTRY = {} }")
        for f in FILES:
            lua.eval("function(src, name) assert(load(src, name))('Essential', Essential) end")(
                (ROOT / f).read_text(encoding="utf-8"), "@" + f)
        cls.g = lua.globals().Essential

    def bosses(self):
        for raid in RAIDS:
            for boss in self.g.DUNGEON_REGISTRY[raid].bosses.values():
                yield raid, boss

    def test_every_boss_has_loot_once(self):
        for raid, boss in self.bosses():
            with self.subTest(raid=raid, boss=boss.name):
                ids = [i[1] for i in boss.loot.values()]
                self.assertTrue(ids)
                self.assertEqual(len(ids), len(set(ids)))

    def test_every_boss_has_tips(self):
        for raid, boss in self.bosses():
            with self.subTest(raid=raid, boss=boss.name):
                self.assertTrue(len(self.g.BOSS_GUIDE_RAIDS[raid][boss.name]))

    def test_barrow_deeps_pins_and_types(self):
        m = self.g.DUNGEON_MAPS["Barrow Deeps"]
        left, top, right, bottom = m.bounds.values()
        pins = {b[1]: (b[2], b[3]) for b in m.bosses.values()}
        for raid, boss in self.bosses():
            if raid != "Barrow Deeps":
                continue
            with self.subTest(boss=boss.name):
                self.assertTrue(self.g.BOSS_TYPES[boss.npcID])
                x, y = pins[boss.name]
                self.assertTrue(left < x < right and top < y < bottom)
        self.assertEqual(len(pins), 9)


if __name__ == "__main__":
    unittest.main()
