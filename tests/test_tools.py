"""Fork rename + deploy script, run against throwaway copies (never the real game folder)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "tools", "fork"))
import deploy  # noqa: E402
import rename  # noqa: E402


class RenameTest(unittest.TestCase):
    def make_ofa(self, d):
        os.makedirs(os.path.join(d, "UI"))
        with open(os.path.join(d, "OneForAll.toc"), "w", newline="\n") as fh:
            fh.write("## Interface: 16001\n## Title: OneForAll\n## Notes: Companion.\n"
                     "## IconTexture: Interface\\AddOns\\OneForAll\\Assets\\minimap_icon\n"
                     "## SavedVariables: OneForAllDB\n\nCore.lua\n")
        with open(os.path.join(d, "Core.lua"), "w", newline="\n") as fh:
            fh.write('local a = "Interface\\\\AddOns\\\\OneForAll\\\\Assets\\\\x"\n'
                     'local v = GetAddOnMetadata("OneForAll", "Version")\n'
                     'FLT.DISPLAY_NAME = FLT.DISPLAY_NAME or "OneForAll"\n'
                     'local prefix = "OneForAll" -- addon message prefix must stay\n')

    def test_rename_and_idempotent(self):
        with tempfile.TemporaryDirectory() as d:
            self.make_ofa(d)
            rename.main(d)
            with open(os.path.join(d, "Essential.toc")) as fh:
                toc = fh.read()
            with open(os.path.join(d, "Core.lua")) as fh:
                core = fh.read()
            self.assertFalse(os.path.exists(os.path.join(d, "OneForAll.toc")))
            self.assertIn("## Group: Essential", toc)
            self.assertIn("## Title: |cff66ccffEssential|r", toc)
            self.assertIn("Interface\\AddOns\\Essential\\Assets", toc)
            self.assertTrue(toc.rstrip().endswith("Ess\\Ess.xml"))
            self.assertIn("SavedVariables: OneForAllDB", toc)
            self.assertIn("AddOns\\\\Essential\\\\Assets", core)
            self.assertIn('GetAddOnMetadata("Essential"', core)
            self.assertIn('or "Essential"', core)
            self.assertIn('local prefix = "OneForAll"', core)
            rename.main(d)
            with open(os.path.join(d, "Essential.toc")) as fh:
                self.assertEqual(fh.read(), toc)


class DeployTest(unittest.TestCase):
    def test_patch_toc(self):
        t = "## Interface: 16001\n## Title: Auctionator\n\nx.lua\n"
        p = deploy.patch_toc(t)
        self.assertIn("## Group: Essential\n## Interface: 16001", p)
        self.assertIn("## Title: Essential: Auctionator", p)
        self.assertEqual(deploy.patch_toc(p), p)
        g = deploy.patch_toc("## Interface: 1\n## Group: GatherMate2\r\n## Title: GM\r\n")
        self.assertIn("## Group: Essential", g)
        self.assertNotIn("GatherMate2\r", g.split("## Title")[0].replace("## Group: Essential", ""))

    def test_running_game_only_stops_a_deploy_into_a_game_folder(self):
        with tempfile.TemporaryDirectory() as wow:
            self.assertFalse(deploy.is_game(wow))
            open(os.path.join(wow, "Wow.exe"), "w").close()
            self.assertTrue(deploy.is_game(wow))
        self.assertTrue(deploy.is_game(deploy.DEFAULT_WOW))
        self.assertTrue(deploy.is_game(deploy.DEFAULT_WOW.replace("\\", "/").upper() + "/"))

    def test_live_deploy_copies_code_only_and_says_when_to_restart(self):
        with tempfile.TemporaryDirectory() as wow:
            addons = os.path.join(wow, "Interface", "AddOns")
            os.makedirs(os.path.join(addons, "Essential"))
            char = os.path.join(wow, "WTF", "Account", "1", "Realm", "Char")
            os.makedirs(char)
            with open(os.path.join(char, "AddOns.txt"), "w") as fh:
                fh.write("EllesmereUIQoL: disabled\n")
            run = lambda: subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "deploy.py"), "--wow", wow, "--live"],
                                         capture_output=True, text=True)
            r = run()
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("RESTART", r.stdout)                    # the module folders are new, and Essential had no .toc
            self.assertTrue(os.path.exists(os.path.join(addons, "Essential_Quests", "Ess", "QuestsUI.lua")))
            with open(os.path.join(char, "AddOns.txt")) as fh:
                self.assertEqual(fh.read(), "EllesmereUIQoL: disabled\n")   # left alone
            r = run()                                             # the same code again: a /reload is enough
            self.assertIn("/reload", r.stdout)
            self.assertNotIn("RESTART", r.stdout)

    def test_full_deploy_into_fake_wow(self):
        with tempfile.TemporaryDirectory() as wow:
            addons = os.path.join(wow, "Interface", "AddOns")
            os.makedirs(os.path.join(addons, "OneForAll"))
            os.makedirs(os.path.join(addons, "QuestieDB"))
            os.makedirs(os.path.join(addons, "EllesmereUI"))
            os.makedirs(os.path.join(addons, "Auctionator"))
            os.makedirs(os.path.join(addons, "DeathNote"))
            char = os.path.join(wow, "WTF", "Account", "1", "Realm", "Char")
            os.makedirs(os.path.join(char, "SavedVariables"))
            os.makedirs(os.path.join(wow, "WTF", "Account", "1", "SavedVariables"))
            for sv in (os.path.join(char, "SavedVariables"), os.path.join(wow, "WTF", "Account", "1", "SavedVariables")):
                with open(os.path.join(sv, "OneForAll.lua"), "w") as fh:
                    fh.write("OneForAllDB = { x = 1 }\n")
            acct_sv = os.path.join(wow, "WTF", "Account", "1", "SavedVariables")
            with open(os.path.join(acct_sv, "DeathNote.lua"), "w", newline="") as fh:
                fh.write('\r\nDeathNoteDB = {\r\n["enemies"] = {\r\n},\r\n}\r\n')
            with open(os.path.join(acct_sv, "ForeverLootSparkles_Coloring.lua"), "w", newline="") as fh:
                fh.write('\r\nForeverLootSparklesColoringDB = {\r\n["sparkleOre"] = false,\r\n}\r\n')
            with open(os.path.join(char, "AddOns.txt"), "w") as fh:
                fh.write("EllesmereUIQoL: enabled\nAuctionator: enabled\n")
            r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "deploy.py"), "--wow", wow],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertTrue(os.path.exists(os.path.join(addons, "Essential", "Essential.toc")))
            self.assertTrue(os.path.exists(os.path.join(addons, "Essential_Quests", "Ess", "QuestsUI.lua")))   # a module
            self.assertTrue(os.path.exists(os.path.join(addons, "Essential_Bank", "Essential_Bank.toc")))
            self.assertFalse(os.path.exists(os.path.join(addons, "OneForAll")))
            self.assertFalse(os.path.exists(os.path.join(addons, "QuestieDB")))
            self.assertTrue(os.path.exists(os.path.join(addons, "EllesmereUI")))     # untouched
            retired = os.listdir(os.path.join(wow, "Interface", "AddOns_retired"))
            self.assertEqual(len(retired), 1)
            for name in ("OneForAll", "Auctionator", "DeathNote"):
                self.assertTrue(os.path.exists(os.path.join(wow, "Interface", "AddOns_retired", retired[0], name)), name)
                self.assertFalse(os.path.exists(os.path.join(addons, name)), name)
            for mod in os.listdir(os.path.join(ROOT, "modules")):
                if not os.path.isdir(os.path.join(ROOT, "modules", mod)):
                    continue
                tocs = [f for f in os.listdir(os.path.join(addons, mod)) if f.endswith(".toc")]
                self.assertTrue(tocs, mod)
                for t in tocs:
                    with open(os.path.join(addons, mod, t), encoding="utf-8") as fh:
                        self.assertIn("## Group: Essential", fh.read(), mod + "/" + t)
            self.assertTrue(os.path.exists(os.path.join(char, "SavedVariables", "Essential.lua")))
            self.assertTrue(os.path.exists(os.path.join(wow, "WTF", "Account", "1", "SavedVariables", "Essential.lua")))
            with open(os.path.join(acct_sv, "Essential.lua"), encoding="utf-8") as fh:
                ess = fh.read()
            self.assertIn("OneForAllDB = { x = 1 }", ess)                     # settings kept
            self.assertNotIn("DeathNoteDB", ess)
            self.assertTrue(os.path.exists(os.path.join(acct_sv, "DeathNote.lua")))                # its saved data stays
            with open(os.path.join(char, "AddOns.txt")) as fh:
                txt = fh.read()
            self.assertIn("EllesmereUIQoL: enabled", txt)
            self.assertIn("EllesmereUIDataBars: disabled", txt)
            self.assertIn("Essential: enabled", txt)
            self.assertIn("Auctionator: enabled", txt)
            self.assertIn("Essential_Quests: enabled", txt)                    # new modules start on
            # the player turned one off (Essential > Modules): the next deploy keeps it off
            with open(os.path.join(char, "AddOns.txt"), "w") as fh:
                fh.write(txt.replace("Essential_Mobs: enabled", "Essential_Mobs: disabled"))
            # second deploy must not overwrite migrated settings
            with open(os.path.join(char, "SavedVariables", "Essential.lua"), "w") as fh:
                fh.write("OneForAllDB = { mine = true }\n")
            subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "deploy.py"), "--wow", wow],
                           capture_output=True, text=True, check=True)
            with open(os.path.join(char, "SavedVariables", "Essential.lua")) as fh:
                self.assertIn("mine", fh.read())
            with open(os.path.join(acct_sv, "Essential.lua"), encoding="utf-8") as fh:
                ess = fh.read()
            self.assertEqual(ess.count("EssSparklesDB = {"), 1)               # sparkle settings too
            self.assertNotIn("ForeverLootSparklesColoringDB", ess)
            with open(os.path.join(char, "AddOns.txt")) as fh:
                txt = fh.read()
            self.assertIn("Essential_Mobs: disabled", txt)
            self.assertEqual(txt.count("Essential_Mobs:"), 1)


class PackageTest(unittest.TestCase):
    def test_curseforge_zip(self):
        import package
        import zipfile
        moved = set(package.read_pkgmeta(os.path.join(ROOT, ".pkgmeta"))["move-folders"].values())
        self.assertEqual(moved, {n for n in os.listdir(os.path.join(ROOT, "addons")) if os.path.isdir(os.path.join(ROOT, "addons", n))})
        with tempfile.TemporaryDirectory() as d:
            with zipfile.ZipFile(package.build(d, "v9.9")) as z:
                names = z.namelist()
                toc = z.read("Essential/Essential.toc").decode("utf-8-sig")
        self.assertIn("## Version: v9.9", toc)
        self.assertNotIn("@project-version@", toc)
        self.assertIn("Essential_Quests/Essential_Quests.toc", names)
        self.assertFalse([n for n in names if n.startswith(("tests/", "tools/", "modules/")) or "LayerSwap" in n or "/tests/" in n])


if __name__ == "__main__":
    unittest.main()


class TextRenameTest(unittest.TestCase):
    def test_shown_texts_only(self):
        src = ('local a = L["Open in OneForAll"]\nlocal b = L["Shift-click: open in OFA"]\n'
               'local c = CreateFrame("Frame", "OneForAllMapPin")\nif type(OneForAllDB) == "table" then end\n'
               'local d = N" and type(OneForAllDB) == "\nlocal e = "OFA1:%s"\nprint("|cff33ccffOneForAll|r " .. x)\n')
        out = rename.rename_texts(src)
        self.assertIn('L["Open in Essential"]', out)
        self.assertIn('L["Shift-click: open in Essential"]', out)
        self.assertIn('"OneForAllMapPin"', out)
        self.assertIn("type(OneForAllDB)", out)
        self.assertIn('N" and type(OneForAllDB) == "', out)
        self.assertIn('"OFA1:%s"', out)
        self.assertIn('"|cff33ccffEssential|r "', out)
        self.assertEqual(rename.rename_texts(out), out)
