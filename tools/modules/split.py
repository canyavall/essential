"""One-time move (2026-12-20): Essential's features into module addons addons/Essential_<Name>/ that the player can turn off
(a turned off module is not loaded at all). Files keep their path inside the module folder (Ess/Gather.lua ->
addons/Essential_Gathering/Ess/Gather.lua), are moved with git mv and get the core's namespace through the global Essential
(Data.lua: _G.Essential = FLT) instead of the addon's own `...`; their addon name stays the module's, so ADDON_LOADED and
EventUtil.ContinueOnAddOnLoaded wait for the module's own load. The module list with what each needs is MODULES in
addons/Essential/Ess/Modules.lua (the in-game Modules page); here only the files.

Usage: python -I tools/modules/split.py [--dry-run]
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ESS = os.path.join(ROOT, "addons", "Essential")
INTERFACE = "16001"

# folder suffix, title, notes, files (core paths, in load order as the core had them), hard dependencies (other folders),
# optional dependencies (load after them when they are on)
MODULES = [
    ("Quests", "Quests", "The Quests tab: every quest, chains, items, quest items in bags, attunements; quest lines on item tooltips.",
     ["Ess/Data/QuestDB.lua", "Ess/QuestCore.lua", "Ess/QuestTags.lua", "Ess/QuestsUI.lua", "Ess/QuestTips.lua"], [], []),
    ("Auction", "Auction", "Auction prices from scans: the Auction tab, the auction house's Essential tab, prices on tooltips.",
     ["AHScan.lua", "UI/AHTab.lua", "Ess/Auction.lua", "Ess/AuctionUI.lua"], [], []),
    ("Gathering", "Gathering", "Gathering: herb, ore and fish nodes on the map and minimap, the Gathering tab, the tracking ring.",
     ["Ess/Gather.lua", "Ess/GatherPins.lua", "Ess/GatherUI.lua", "Ess/TrackRing.lua"], [], ["Auction"]),
    ("Mobs", "Mobs", "The Mobs tab: what the mobs you kill drop and are worth.",
     ["Ess/Mobs.lua", "Ess/MobsUI.lua"], [], ["Auction"]),
    ("Sparkles", "Loot sparkles", "Sparkles on quest items, herbs, ore, lootable and skinnable corpses.",
     ["Ess/SparklesGlue.lua", "Ess/Sparkles/Coloring.lua", "Ess/Sparkles/IconHider.lua", "Ess/Sparkles/Sparkles.lua"], [], []),
    ("Fishing", "Fishing", "One-button fishing and the automatic lure.",
     ["Ess/Fishing.lua"], [], []),
    ("Books", "Library Books", "The Library Books tab.",
     ["UI/Books.lua"], [], []),
]
EXTRA = {  # files that go along without being in the load list
    "Sparkles": ["Ess/Sparkles/flare.tga", "Ess/Sparkles/LICENSE"],
}

HEADER = re.compile(r"^(local\s+[A-Za-z_]\w*\s*,\s*[A-Za-z_]\w*\s*=\s*)\.\.\.(\s*(?:--.*)?)$", re.M)


def rewrite(text, folder):
    text = HEADER.sub(lambda m: m.group(1) + "..., Essential" + m.group(2), text)
    text = text.replace('"Essential", select(2, ...)', "..., Essential")
    text = text.replace("select(2, ...)", "Essential")
    text = text.replace("Interface\\\\AddOns\\\\Essential\\\\Ess\\\\Sparkles\\\\", "Interface\\\\AddOns\\\\" + folder + "\\\\Ess\\\\Sparkles\\\\")
    return text


def git(*args, dry):
    if dry:
        print("git", *args)
        return
    subprocess.run(["git", *args], cwd=ROOT, check=True)


def main():
    dry = "--dry-run" in sys.argv
    toc_path = os.path.join(ESS, "Essential.toc")
    xml_path = os.path.join(ESS, "Ess", "Ess.xml")
    toc = open(toc_path, encoding="utf-8", newline="").read()
    xml = open(xml_path, encoding="utf-8", newline="").read()
    nl = "\r\n" if "\r\n" in toc else "\n"
    for suffix, title, notes, files, needs, opt in MODULES:
        folder = "Essential_" + suffix
        dst = os.path.join(ROOT, "addons", folder)
        moves = EXTRA.get(suffix, []) + list(files)  # (a whole folder first, then the files not in it)
        for rel in moves:
            src = os.path.join(ESS, rel)
            if not os.path.exists(src):
                continue  # (already moved with its folder)
            target = os.path.join(dst, rel)
            if not dry:
                os.makedirs(os.path.dirname(target), exist_ok=True)
            git("mv", os.path.relpath(src, ROOT), os.path.relpath(target, ROOT), dry=dry)
        if not dry:
            for dirpath, _, names in os.walk(dst):
                for n in names:
                    if n.endswith(".lua"):
                        p = os.path.join(dirpath, n)
                        t = open(p, encoding="utf-8", newline="").read()
                        t2 = rewrite(t, folder)
                        if t2 != t:
                            open(p, "w", encoding="utf-8", newline="").write(t2)
        deps = ", ".join(["Essential"] + ["Essential_" + n for n in needs])
        lines = ["## Interface: " + INTERFACE, "## Title: |cff66ccffEssential|r: " + title, "## Notes: " + notes,
                 "## Author: Essential", "## Version: 1.0.0", "## Group: Essential", "## Dependencies: " + deps]
        if opt:
            lines.append("## OptionalDeps: " + ", ".join("Essential_" + n for n in opt))
        lines.append("## X-Essential-Module: " + suffix)
        lines.append("")
        lines += [f.replace("/", "\\") for f in files]
        if not dry:
            open(os.path.join(dst, folder + ".toc"), "w", encoding="utf-8", newline="").write(nl.join(lines) + nl)
        # out of the core's load lists
        for f in files:
            win = f.replace("/", "\\")
            toc = re.sub(r"^" + re.escape(win) + r"\r?\n", "", toc, flags=re.M)
            if f.startswith("Ess/"):
                inner = f[4:].replace("/", "\\")
                xml = re.sub(r'^\s*<(?:Script|Include) file="' + re.escape(inner) + r'"/>\r?\n', "", xml, flags=re.M)
        print(folder, len(files), "files")
    if not dry:
        open(toc_path, "w", encoding="utf-8", newline="").write(toc)
        open(xml_path, "w", encoding="utf-8", newline="").write(xml)


if __name__ == "__main__":
    main()
