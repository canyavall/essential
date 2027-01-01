"""The Tooltips module (addons/Essential_Tooltips, ported by tools/port_prettytooltip.py): real tooltips captured in the
Forever client are read and drawn, only the look is there (no IDs, no details), and the one switch turns it on and off."""
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lupa import lua51  # noqa: E402

from wowenv import ROOT, Env  # noqa: E402

MOD = os.path.join(ROOT, "addons", "Essential_Tooltips")
DATA = os.path.join(ROOT, "tests", "pretty")


def read(*parts):
    with open(os.path.join(*parts), encoding="utf-8") as fh:
        return fh.read()


def toc_files():
    lines = [ln.strip().replace("\\", "/") for ln in read(MOD, "Essential_Tooltips.toc").splitlines()]
    return [ln for ln in lines if ln and not ln.startswith("#")]


FILES = toc_files()
PORTED = [f for f in FILES if not f.startswith("Ess/")]
SOURCES = {f: read(MOD, f) for f in PORTED}


def draw(name, extra="", settings=None):
    """What the module's panel reads and draws of a captured tooltip, as text; settings = the panels' own options."""
    sources = dict(SOURCES)
    sources["Core/Settings.lua"] += "".join("\nns.setOption(%r, %s)" % kv for kv in (settings or {}).items())
    lua = lua51.LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    load = lua.eval("function(s, n) local c, p = loadstring(s, '@' .. n); if not c then error(p) end return c() end")
    h = {n: load(read(DATA, n + ".lua"), n) for n in ("serialize", "wow", "main")}
    strings = lua.table_from({s: read(DATA, "strings", s + ".lua") for s in ("enUS", "esES")})
    world = lua.eval("function(make, s) return function(f, e, r) return make(f, e, r, s) end end")(h["wow"], strings)
    fixture = load(read(DATA, "fixtures", name + ".lua"), name)
    enums = fixture.enums or load(read(DATA, "enums.lua"), "enums")
    if extra:
        lua.execute(extra)
    text = h["main"].fixture(fixture, enums, lua.table_from(dict(enumerate(PORTED, 1))), lua.table_from(sources),
                             h["serialize"], world, lua.table())[0]
    return text


def texts(out):
    drawn = out[out.index(" render\n"):]
    drawn = re.sub(r"\|c%x{8}|\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t ?", "", drawn.replace("\\\\", "\\"))
    return re.sub(r" +", " ", drawn)


class PanelTest(unittest.TestCase):
    def test_item(self):
        out = draw("verigans-fist")
        t = texts(out)
        for want in ("VERIGAN'S FIST", "Mace · Two-Hand", "25.6 Damage per Second", "+6 Intellect", "+10 Spirit", "iLvl 31",
                     "Press F6 to submit"):  # the last one: a line of another addon
            self.assertIn(want, t)
        for gone in ("Item ID", "Small Glowing Shard", "Disenchant"):
            self.assertNotIn(gone, t)
        self.assertIn("AddOns\\\\Essential_Tooltips\\\\art\\\\", out)
        self.assertNotIn("PrettyTooltip", out)

    def test_padding(self):
        for name in ("verigans-fist", "holy-light-r5", "npc"):
            size = {}
            for p in (8, 19, 30):
                out = draw(name, settings={"padding": p})
                size[p] = [float(v) for v in re.search(r"(?m)^panel ([\d.]+) x ([\d.]+)", out).groups()]
            with self.subTest(name):
                self.assertLess(size[8][1], size[19][1])
                self.assertLess(size[19][1], size[30][1])
                self.assertLessEqual(size[8][0], size[30][0])

    def test_shadow_is_hollow(self):
        with open(os.path.join(MOD, "art", "glow.tga"), "rb") as fh:
            tga = fh.read()
        alpha = [tga[18 + (32 * 64 + x) * 4 + 3] for x in range(64)]
        self.assertGreater(alpha[16], 0)
        self.assertEqual(set(alpha[19:45]), {0})

    def test_other_language(self):
        self.assertIn("+6 intelecto", texts(draw("puno-de-verigan")))

    def test_spell_without_details(self):
        t = texts(draw("holy-light-r5"))
        self.assertIn("HOLY LIGHT", t)
        self.assertNotIn("Spell ID", t)
        self.assertNotIn("per mana", t.lower())

    def test_every_other_kind_draws(self):
        for name in ("npc", "schematic-eng", "quest-deepfury"):
            with self.subTest(name):
                self.assertIn(" render\n", draw(name))

    def test_a_protected_line_is_only_shown(self):  # (reading it would raise an error, in the stand-in as in the game)
        self.assertIn("<secret>", draw("elune-combat"))


class ModuleTest(unittest.TestCase):
    def test_files(self):
        self.assertEqual(FILES[-1], "Ess/PrettyTips.lua")
        self.assertIn("Copyright (c) 2026 FallenShard", read(MOD, "LICENSE"))
        used = set()
        for src in SOURCES.values():
            self.assertNotIn("PrettyTooltipDB", src)
            self.assertNotIn("AddOns\\\\PrettyTooltip", src)
            used |= set(re.findall(r'ART \.\. "([a-z-]+)', src))
        art = {os.path.splitext(f)[0] for f in os.listdir(os.path.join(MOD, "art"))}
        self.assertTrue(used)
        for name in used:
            self.assertTrue(any(a == name or a.startswith(name) for a in art), name)

    def switch(self, on):
        env = Env()
        env.run("""FLT.Ess = FLT.Ess or {}; FLT.SafeCall = function(_, fn) fn() end
          SET = { prettyTips = %s }; WATCH = {}
          FLT.QoL = { Get = function(k) return SET[k] end, On = function(k, fn) WATCH[k] = fn end }
          SET.prettyOpacity = 45; SET.prettyPadding = 10; SET.prettyShadow = 50
          CALLS = {}; NS = {}; OPT = {}; NS.setOption = function(k, v) OPT[k] = v end
          NS.Hooks = { install = function() CALLS[#CALLS + 1] = "install" end,
            setSuspended = function(s) CALLS[#CALLS + 1] = s and "off" or "on"; NS.suspended = s and true or nil end }""" % on)
        env.lua.globals().SRC = read(MOD, "Ess", "PrettyTips.lua")
        env.run("""loadstring(SRC)("Essential_Tooltips", NS)
          local f = CREATED[#CREATED]; f._scripts.OnEvent(f, "PLAYER_LOGIN")""")
        return env

    def test_switch(self):
        env = self.switch("true")
        self.assertEqual(env.run("return table.concat(CALLS, ' ')"), "install on")
        self.assertEqual(env.run("""SET.prettyTips = false; WATCH.prettyTips(false); SET.prettyTips = true; WATCH.prettyTips(true)
          return table.concat(CALLS, ' ')"""), "install on off on")

    def test_look(self):
        env = self.switch("true")
        look = "return ('%.2f %.2f %.2f %d %.1f'):format(OPT.backdropAlpha, OPT.headerTopAlpha, OPT.armorTextureAlpha, OPT.padding, OPT.glowAlpha)"
        self.assertEqual(env.run(look), "0.45 0.48 0.25 10 0.5")
        self.assertEqual(env.run("SET.prettyOpacity = 90; WATCH.prettyOpacity(90); SET.prettyPadding = 19; WATCH.prettyPadding(19) "
                                 "SET.prettyShadow = 100; WATCH.prettyShadow(100) " + look), "0.90 0.96 0.50 19 1.0")  # the panels' own

    def test_off_hooks_nothing(self):
        env = self.switch("false")
        self.assertEqual(env.run("return #CALLS"), 0)
        self.assertEqual(env.run("return FLT.Ess.PrettyTips.On()"), False)


if __name__ == "__main__":
    unittest.main()
