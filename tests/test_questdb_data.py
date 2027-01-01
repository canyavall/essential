"""The generated Ess/Data/QuestDB.lua and the generator's helpers."""
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "tools", "questdb"))
import gen  # noqa: E402
from wowenv import Env  # noqa: E402


class GeneratorTest(unittest.TestCase):
    def test_side(self):
        self.assertEqual(gen.side_of(0), "")
        self.assertEqual(gen.side_of(4294967373), "A")   # Alliance races + Forever's extra Alliance bit
        self.assertEqual(gen.side_of(8589934770), "H")
        self.assertEqual(gen.side_of(0x4D | 0xB2), "")

    def test_refs_and_location(self):
        self.assertEqual(gen.refs([[197], [12]]), "n197,o12")
        self.assertEqual(gen.refs({"3": [{"1": 8593, "3": 0}]}), "i8593")
        self.assertEqual(gen.location({"12": [[10, 20], [30, 40], [20, 30]]}, {12: 1429}), (1429, 12, 20, 30))
        self.assertIsNone(gen.location({}, {}))

    def test_lua_escaping(self):
        self.assertEqual(gen.lua_str('a "b"\\\n'), '"a \\"b\\"\\\\\\n"')


    def test_a_dump_comes_out_as_the_reader_gives_it(self):
        """gen.py's line of text through QuestCore: every field, an empty one stays nil (2026-12-24)"""
        dump = {"areaToMap": {"12": 1429}, "npcs": {"3": {"name": 'A "b"', "spawns": {"12": [[10, 20.5]]}}, "4": {"name": "Nowhere"}},
                "objects": {"3": {"name": "Box"}}, "items": {"9": {"name": "Fang", "npcDrops": [3, 4]}, "10": {"name": "Pelt"}},
                "quests": {"7": {"name": "All\tof it", "questLevel": 5, "requiredLevel": 3, "requiredRaces": 77, "requiredClasses": 128,
                                 "zoneOrSort": -82, "objectivesText": ["Do it.", "Now."], "startedBy": [[3], [3]], "finishedBy": [[4]],
                                 "objectives": {"3": [9]}, "preQuestSingle": [8], "preQuestGroup": [8, 7], "exclusiveTo": [1], "childQuests": [2],
                                 "requiredSourceItems": [10], "nextQuestInChain": 8, "sourceItemId": 9, "parentQuest": 6,
                                 "breadcrumbForQuestId": 5, "requiredMaxLevel": 20, "requiredSkill": [185, 40], "specialFlags": 1},
                           "8": {"name": "Bare"}}}
        env = Env()
        env.run("Essential = FLT")
        env.g.loadstring(gen.generate(dump, "x"))()
        env.load("Ess/QuestCore.lua")
        q = env.flt.Ess.Quests
        a = dict(q.Get(7).items())
        sk = a.pop("sk")
        self.assertEqual((sk[1], sk[2]), (185, 40))
        self.assertEqual(a, {"n": "All of it", "lv": 5, "rl": 3, "side": "A", "cls": 128, "z": -82, "txt": "Do it. Now.", "st": "n3,o3",
                             "fi": "n4", "ob": "i9", "pre": "8", "preg": "8,7", "ex": "1", "ch": "2", "rsi": "10", "nx": 8, "src": 9,
                             "par": 6, "bc": 5, "ml": 20, "tag": "CPRB"})
        self.assertEqual(dict(q.Get(8).items()), {"n": "Bare", "lv": 0, "rl": 0})
        self.assertEqual(q.Ent("n", 3), ('A "b"', 1429, 12, 10, 20.5))
        self.assertEqual((q.Ent("n", "4")[0], q.Ent("o", 3)[0], q.Ent("i", 9)), ("Nowhere", "Box", ("Fang", "3,4")))
        self.assertIsNone(q.Ent("n", 99))
        self.assertIsNone(q.Get(99))
        roles = env.run("""local Q, o = FLT.Ess.Quests, {}
          for _, id in ipairs({ 9, 10 }) do for _, e in ipairs(Q.ItemQuests(id)) do o[#o + 1] = id .. e.role .. e.qid end end
          table.sort(o); return table.concat(o, " "), Q.ItemQuests(3)""")
        self.assertEqual(roles, ("10provided7 9objective7 9provided7", None))

    def test_index_in_parts(self):
        """The item index built bit by bit (QoL.WarmTips) or at once is the same."""
        env = Env()
        env.load("Ess/Data/QuestDB.lua")
        out = []
        for part in (700, None):
            env.load("Ess/QuestCore.lua")
            env.g.PART = part
            out.append(env.run("""local Q, n = FLT.Ess.Quests, 0
              while not Q.IndexItems(PART) do n = n + 1 end
              local o = {}
              for id in pairs(FLT.QUEST_ENT.i) do for _, e in ipairs(Q.ItemQuests(id) or {}) do o[#o + 1] = id .. e.role .. e.qid end end
              table.sort(o); return n, #o, table.concat(o, " ")"""))
        self.assertEqual((out[0][0], out[1][0]), (8, 0))
        self.assertGreater(out[0][1], 3000)
        self.assertEqual(out[0][1:], out[1][1:])


class DataTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.env = Env()
        cls.env.load("Ess/Data/QuestDB.lua")
        cls.env.load("Ess/QuestCore.lua")
        q = cls.env.flt.Ess.Quests
        cls.ids = list(cls.env.flt.QUEST_DB.keys())
        cls.db = {i: q.Get(i) for i in cls.ids}
        cls.ent = lambda _, kind, n: q.Ent(kind, int(n))

    def test_size_and_shape(self):
        ids = self.ids
        self.assertGreater(len(ids), 6000)
        for qid in ids:
            q = self.db[qid]
            self.assertTrue(q.n, qid)
            self.assertIsInstance(q.lv, int)

    def test_links_resolve(self):
        total = ok = 0
        for qid in self.ids:
            q = self.db[qid]
            for f in ("nx",):
                if q[f]:
                    total += 1
                    ok += q[f] in self.db
            for f in ("pre", "preg"):
                for n in re.findall(r"\d+", q[f] or ""):
                    total += 1
                    ok += int(n) in self.db
        self.assertGreater(ok / total, 0.95, f"{ok}/{total} chain links resolve")

    def test_entities_resolve(self):
        total = ok = 0
        for qid in self.ids:
            q = self.db[qid]
            for f in ("st", "fi", "ob"):
                for kind, n in re.findall(r"([noi])(\d+)", q[f] or ""):
                    total += 1
                    ok += self.ent(kind, n) is not None
        self.assertGreater(ok / total, 0.95, f"{ok}/{total} entities resolve")


if __name__ == "__main__":
    unittest.main()
