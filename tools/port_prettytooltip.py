"""Port PrettyTooltip (MIT, (c) 2026 FallenShard) into Essential as the module addons/Essential_Tooltips.

The user wants its look and nothing else (2026-12-23: "I dont need the options, only that the tooltip looks better, nothing
else"), so only the panels are copied. Left out: the style editor, options page, /ptip commands, captures and reports, tooltips
following the cursor, the Shift details (disenchant results, gathering contents, spell power rows, IDs) and their data.
Changed in the copied files:
  - the art path -> Interface\\AddOns\\Essential_Tooltips\\art
  - SavedVariables PrettyTooltipDB -> ns.db, which nothing sets: every setting is its default, set in DEFAULTS below
  - each language file starts with a check of the client's language (upstream does it in its .toc)
  - PATCHES: "Hide appearance not collected" (Quality of Life) works on the panels too
  - art/glow.tga is hollow, so a see-through panel is not filled by its own shadow
Ess/PrettyTips.lua starts it: the one switch, opacity, padding and border shadow (Quality of Life > Tooltips). Re-run with a newer release to update.

Usage: python -I tools/port_prettytooltip.py <PrettyTooltip folder>
"""
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DST = os.path.join(ROOT, "addons", "Essential_Tooltips")
LANGS = {"deDE": ("deDE",), "esES": ("esES",), "esMX": ("esMX",), "frFR": ("frFR",), "Portuguese": ("ptBR", "ptPT")}
FILES = """Core/Util Core/Palette Core/Settings Core/TooltipPlacement Locale/Locale Locale/English
Locale/deDE Locale/esES Locale/esMX Locale/frFR Locale/Portuguese
Game/Game Game/TooltipData Data/Schools Data/Stats Data/Imbues Panel/Layout Panel/Render
Tooltips/Item Tooltips/Spell Tooltips/Object Tooltips/Unit Tooltips/Aura Tooltips/Imbue Tooltips/Quest Tooltips/Macro
Tooltips/PetAction Tooltips/Collection Tooltips/Minimap Tooltips/FlightPath Tooltips/Mail
Integration/Native Integration/Placement Integration/Hooks""".split()
# settings that are not the author's default
DEFAULTS = {
    "cursorObjects": "false", "showIDs": "false", "disenchant": "false", "gatheringLoot": "false",
    "spellPower": "false", "spellRates": "false", "detailsKey": '"NONE"', "dialogueBackdrop": "false",
    "backdropStyle": '"native"',  # the ornate frame (upstream: a flat one next to EllesmereUI)
}
PATCHES = {"Tooltips/Item": [
    ("        add(item.footerLeft, left, right)\n        item.footerLeft[#item.footerLeft].color = rgb(line.leftColor)\n"
     "        item.appearanceShown = true",
     "        item.appearanceShown = true\n        if not (ns.hidesAppearance and ns.hidesAppearance()) then -- Essential\n"
     "            add(item.footerLeft, left, right)\n            item.footerLeft[#item.footerLeft].color = rgb(line.leftColor)\n"
     "        end"),
]}
HEADER = ("-- Ported into Essential from PrettyTooltip %s (MIT, (c) 2026 FallenShard, see LICENSE) by\n"
          "-- tools/port_prettytooltip.py. Do not edit here: change the port script and run it again.\n")


def port(name, text, version):
    text = text.replace("Interface\\\\AddOns\\\\PrettyTooltip\\\\", "Interface\\\\AddOns\\\\Essential_Tooltips\\\\")
    text = re.sub(r"\bPrettyTooltipDB\b", "ns.db", text)
    if name == "Core/Settings":
        for key, value in DEFAULTS.items():
            text, n = re.subn(r"(?m)^    %s = [^\n]+,$" % key, "    %s = %s, -- Essential" % (key, value), text, count=1)
            if n != 1:
                raise SystemExit("default not found: " + key)
    for old, new in PATCHES.get(name, ()):
        if text.count(old) != 1:
            raise SystemExit("patch does not fit %s: %r" % (name, old[:60]))
        text = text.replace(old, new)
    head = HEADER % version
    lang = LANGS.get(name.split("/")[1]) if name.startswith("Locale/") else None
    if lang:
        head += "if %s then return end\n" % " and ".join('GetLocale() ~= "%s"' % c for c in lang)
    return head + text


def hollow(tga):
    """The glow without its middle: only what lies outside the panel (its edge is 16 pixels in) and under its border stays."""
    if tga[2] != 2 or tga[16] != 32:
        raise SystemExit("glow.tga is not an uncompressed 32 bit picture")
    out, w, h = bytearray(tga), tga[12] + tga[13] * 256, tga[14] + tga[15] * 256
    for y in range(h):
        for x in range(w):
            if min(x, y, w - 1 - x, h - 1 - y) >= 19:
                out[18 + tga[0] + (y * w + x) * 4 + 3] = 0
    return bytes(out)


def main():
    src = sys.argv[1]
    read = lambda rel: open(os.path.join(src, rel), encoding="utf-8-sig").read()  # noqa: E731
    version = re.search(r"(?m)^## Version: (\S+)", read("PrettyTooltip_Camelot.toc")).group(1)
    for d in sorted({f.split("/")[0] for f in FILES} | {"art"}):
        shutil.rmtree(os.path.join(DST, d), ignore_errors=True)
        os.makedirs(os.path.join(DST, d))
    code = ""
    for f in FILES:
        text = port(f, read(f + ".lua"), version)
        code += text
        with open(os.path.join(DST, f + ".lua"), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(text)
    for a in sorted(os.listdir(os.path.join(src, "art"))):
        if a.endswith((".blp", ".tga")) and a != "logo.tga":
            shutil.copyfile(os.path.join(src, "art", a), os.path.join(DST, "art", a))
    glow = os.path.join(DST, "art", "glow.tga")
    with open(glow, "rb") as fh:
        ring = hollow(fh.read())
    with open(glow, "wb") as fh:
        fh.write(ring)
    shutil.copyfile(os.path.join(src, "LICENSE"), os.path.join(DST, "LICENSE"))
    toc = ["## Interface: 16001", "## Title: |cff66ccffEssential|r: Tooltips",
           "## Notes: Item, spell, player and creature tooltips as clear, coloured panels.",
           "## Author: FallenShard (PrettyTooltip, MIT); Essential",
           "## IconTexture: Interface\\AddOns\\Essential\\Assets\\minimap_icon", "## Version: 1.0.0", "## Group: Essential",
           "## Dependencies: Essential", "## OptionalDeps: Questie, EllesmereUI, LibSharedMedia-3.0",
           "## X-Essential-Module: Tooltips", ""]
    toc += [f.replace("/", "\\") + ".lua" for f in FILES] + ["Ess\\PrettyTips.lua", ""]
    with open(os.path.join(DST, "Essential_Tooltips.toc"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(toc))
    print("PrettyTooltip %s: %d files, %d KB of code" % (version, len(FILES), len(code) // 1024))


if __name__ == "__main__":
    main()
