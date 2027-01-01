"""Port Forever Loot Sparkles - Herbs & Ores (GPL-3.0-or-later, by Sven) into Essential.

Copies Coloring.lua, IconHider.lua, Sparkles.lua and the flare texture into addons/Essential_Sparkles/Ess/Sparkles/ (the Loot sparkles module),
changing only what ties them to their own addon folder:
  - `local ADDON_NAME, ns = ...` / `local _, ns = ...` -> Essential's sparkle namespace (FLT.Ess.SparkleNS)
  - the flare texture path -> Interface\\AddOns\\Essential_Sparkles\\Ess\\Sparkles\\flare
  - SavedVariables ForeverLootSparklesColoringDB -> EssSparklesDB
  - PATCHES: the raised nameplate distance kept standing still; sparkles in combat too; more, bigger, higher glints with
    a stronger colour; herbs blue-violet
Their options panel (Options.lua, Translate.lua, Locales) is not ported: Essential's QoL tab drives them
(Ess/SparklesGlue.lua). Re-run with a newer release folder to update.

Usage: python -I tools/port_sparkles.py <ForeverLootSparkles_Coloring folder>
"""
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DST = os.path.join(ROOT, "addons", "Essential_Sparkles", "Ess", "Sparkles")
FILES = ["Coloring.lua", "IconHider.lua", "Sparkles.lua"]
HEADER = ("-- Ported into Essential from Forever Loot Sparkles - Herbs & Ores (GPL-3.0-or-later, by Sven) by\n"
          "-- tools/port_sparkles.py. Do not edit here: change the port script and run it again.\n")
NS = 'local ADDON_NAME, ns = ..., Essential.Ess.SparkleNS;'


def port(text, name):
    text, n = re.subn(r"^local (?:ADDON_NAME|_), ns = \.\.\.;", NS, text, count=1, flags=re.M)
    if n != 1:
        raise SystemExit("namespace line not found")
    text = text.replace('"Interface\\\\AddOns\\\\" .. ADDON_NAME .. "\\\\Textures\\\\flare"',
                        '"Interface\\\\AddOns\\\\Essential_Sparkles\\\\Ess\\\\Sparkles\\\\flare"')
    text = text.replace("ForeverLootSparklesColoringDB", "EssSparklesDB")
    return HEADER + patch(text, name)


# Essential's changes per file, (old, new) each: applied once, skipped when already in
PATCHES = {"Sparkles.lua": [
    # the nameplate distance stays raised standing still too (user 2026-12-17: "sometimes I need to be really close to see them")
    ("\tif PlayerMoving() then\n\t\tstoppedAt = nil;\n\t\tRaisePlateDistance();",
     "\tdo -- Essential: raised standing still too, not only while moving\n\t\tstoppedAt = nil;\n\t\tRaisePlateDistance();"),
    # sparkles in combat too (user 2026-12-17: "in combat, on"; db.sparkleInCombat, on unless switched off): cvars can't
    # change in combat, so the nameplate gate is opened and the raised distance kept as the fight starts, and no pause
    ("function handlers.PLAYER_REGEN_DISABLED()\n\tRestorePlateDistance(); -- the player's own value in combat\n\tif ready and IsActive() then",
     "function handlers.PLAYER_REGEN_DISABLED()\n\tif db.sparkleInCombat ~= false then\n\t\tif ready and IsActive() then\n\t\t\tSetGate(true); -- Essential: sparkles in combat too\n\t\tend\n\t\treturn;\n\tend\n\tRestorePlateDistance(); -- the player's own value in combat\n\tif ready and IsActive() then"),
    ("\tif InCombatLockdown() then\n\t\tRelease(); -- nothing sparkles in combat (see PLAYER_REGEN_DISABLED)",
     "\tif InCombatLockdown() and db.sparkleInCombat == false then\n\t\tRelease(); -- nothing sparkles in combat (see PLAYER_REGEN_DISABLED)"),
    ("\t\tif InCombatLockdown() then\n\t\t\tif sparkle.anchor then",
     "\t\tif InCombatLockdown() and db.sparkleInCombat == false then\n\t\t\tif sparkle.anchor then"),
    # easier to see (user 2026-12-17: "more sparkles, higher and maybe blue or violet, sometimes can't distinguish with grass"):
    # more and bigger glints, spread wider, higher over the object, a stronger colour layer (saved 30 % moves to the new 60 %)
    ("local OFFSET_Y = -45;", "local OFFSET_Y = -25;      -- Essential: higher (was -45)"),
    ("local SPREAD = 46;", "local SPREAD = 56;         -- Essential: wider (was 46)"),
    ("local GLINT_SIZE = 34;", "local GLINT_SIZE = 40; -- Essential: bigger (was 34)"),
    ("local GLINT_COUNT = 7;", "local GLINT_COUNT = 12; -- Essential: more (was 7)"),
    ("local TINT_DEFAULT = 30;", "local TINT_DEFAULT = 60; -- Essential: stronger colour (was 30)"),
    ("\t\tdb.tintDefault30 = true;\n\tend\n",
     "\t\tdb.tintDefault30 = true;\n\tend\n\tif not db.tintDefault60 then -- Essential: the old default 30 % moves to 60 %\n\t\tif db.tintStrength == 30 then\n\t\t\tdb.tintStrength = nil;\n\t\tend\n\t\tdb.tintDefault60 = true;\n\tend\n"),
],
    "Coloring.lua": [
    # herbs blue-violet instead of green (grass); a saved old green default moves along
    ("\therb = { 0.35, 1.00, 0.35 },", "\therb = { 0.45, 0.55, 1.00 }, -- Essential: blue-violet, green was lost in grass"),
    ("\tdb.colors = db.colors or {};\n",
     "\tdb.colors = db.colors or {};\n\tlocal herb = db.colors.herb; -- Essential: the old green default moves to the new one\n\tif type(herb) == \"table\" and herb[1] == 0.35 and herb[2] == 1 and herb[3] == 0.35 then\n\t\tdb.colors.herb = nil;\n\tend\n"),
]}


def patch(text, name):
    text = text.replace("\r\n", "\n")
    for old, new in PATCHES.get(name, []):
        if new not in text:
            if old not in text:
                raise SystemExit("patch target not found: " + old[:50])
            text = text.replace(old, new, 1)
    return text


def main(src):
    os.makedirs(DST, exist_ok=True)
    for f in FILES:
        with open(os.path.join(src, f), encoding="utf-8-sig", newline="") as fh:
            out = port(fh.read(), f)
        with open(os.path.join(DST, f), "w", encoding="utf-8", newline="") as fh:
            fh.write(out)
    tex = os.path.join(src, "Textures", "flare.tga")
    shutil.copy2(tex if os.path.exists(tex) else os.path.join(src, "flare.tga"), os.path.join(DST, "flare.tga"))
    shutil.copy2(os.path.join(src, "LICENSE"), os.path.join(DST, "LICENSE"))
    print("ported", ", ".join(FILES), "->", DST)


if __name__ == "__main__":
    main(sys.argv[1])
