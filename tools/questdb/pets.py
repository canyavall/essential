"""The companion pets of WoW Forever with the item that teaches each and where it comes from (Collections > Pets).

Usage: python tools/questdb/pets.py <QuestieDB dir (Forever build)> <folder with the client's tables> [<version text>]
Writes addons/Essential_Books/Data/Pets.lua. The tables, as csv files from https://wago.tools/db2/<name>/csv?product=wowf :
BattlePetSpecies, ItemEffect, ItemXItemEffect, SpellEffect, ItemSparse. Needs: pip install lupa cbor2.
"""
import csv
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
# the client's tables do not tell it (species -> item), or QuestieDB does not (item -> sources)
ITEM = {5004: 11110}  # Prairie Chicken: the Chicken Egg
MORE = {19450: ["e~Darkmoon Faire"]}
GIFTS = {"Welcome!"}  # quests of the collector's editions: not a place to get a pet
MAX = 3  # sources kept of each kind


def rows(folder, name):
    with open(os.path.join(folder, name + ".csv"), encoding="utf-8") as fh:
        yield from csv.DictReader(fh)


def clean(s):
    return re.sub(r"[|~;\r\n\]]", " ", str(s))


def crafted():
    out = {}
    for path in glob.glob(os.path.join(ROOT, "addons", "Essential", "Data", "Professions", "*.lua")):
        name = None
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                m = re.match(r'FLT\.PROFESSION_RECIPES\["([^"]+)"\]', line)
                name = m[1] if m else name
                m = re.search(r"\{s=\d+, i=(\d+),.*?\breq=(\d+)", line)
                if m and name:
                    out.setdefault(int(m[1]), (name, m[2]))
    return out


def main():
    from dump import plain, first, pos, zone_tables
    from qdb_runtime import QuestieRuntime
    qdb, folder = sys.argv[1:3]
    rt = QuestieRuntime(qdb)
    I, N, O, Q = (rt.entity(n) for n in ("Item", "Npc", "Object", "Quest"))
    areas, recipes = zone_tables(qdb, rt), crafted()

    species = {int(r["ID"]): int(r["SummonSpellID"]) for r in rows(folder, "BattlePetSpecies")}
    summon = set(species.values())
    teach = {int(r["SpellID"]): int(r["EffectTriggerSpell"]) for r in rows(folder, "SpellEffect")
             if int(r["EffectTriggerSpell"] or 0) in summon}
    effect = {int(r["ID"]): int(r["SpellID"]) for r in rows(folder, "ItemEffect")}
    item_of = {}
    for r in rows(folder, "ItemXItemEffect"):
        spell = effect.get(int(r["ItemEffectID"]))
        spell = spell if spell in summon else teach.get(spell)
        if spell:
            item_of.setdefault(spell, []).append(int(r["ItemID"]))
    names = {int(r["ID"]): r["Display_lang"] for r in rows(folder, "ItemSparse")}

    def place(E, i):
        """area~uiMapID~x~y of where most of its spawns are (area alone: inside a dungeon)."""
        spawns, best = plain(E.spawns(i)) or {}, None
        for area, pts in (spawns.items() if isinstance(spawns, dict) else enumerate(spawns, 1)):
            pts = [p for p in pts or () if p and p[0] > 0 and p[1] > 0]
            mp = areas.get(int(area))
            if pts and mp and (best is None or len(pts) > best[0]):
                mx, my = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
                x, y = min(pts, key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2)[:2]  # a real spawn, near the middle
                best = (len(pts), f"{int(area)}~{mp}~{x:.1f}~{y:.1f}")
        return best[1] if best else str(int(plain(E.zoneID(i)) or 0))

    def sources(item):
        out = []
        if item in recipes:
            out.append("c~%s~%s" % recipes[item])
        if I.Exists(item):
            for kind, field, E in (("v", "vendors", N), ("d", "npcDrops", N), ("o", "objectDrops", O)):
                ids = [int(x) for x in plain(getattr(I, field)(item)) or [] if E.Exists(int(x))]
                out += [f"{kind}~{clean(E.name(i))}~{place(E, i)}" for i in ids[:MAX]]
            seen = set()
            for q in plain(I.questRewards(item)) or []:
                q = int(q)
                name = clean(Q.name(q)) if Q.Exists(q) else ""
                if not name or name in GIFTS or name in seen:
                    continue
                seen.add(name)
                npc = next((first(e) for e in pos(pos(Q.startedBy(q) and plain(Q.startedBy(q))).get(1)).values()), None)
                out.append(f"q~{name}~{place(N, npc) if npc and N.Exists(npc) else 0}")
            out += [f"i~{clean(I.name(int(x)))}~{int(x)}" for x in (plain(I.itemDrops(item)) or [])[:MAX] if I.Exists(int(x))]
        return out + MORE.get(item, [])

    out = []
    for kind, spell in sorted(species.items()):
        items = sorted(item_of.get(spell, [])) or ([ITEM[kind]] if kind in ITEM else [])
        for item in items:
            name = names.get(item) or (I.Exists(item) and I.name(item)) or ""
            if name:
                out.append(f"{kind}|{item}|{clean(name)}|" + ";".join(sources(item)))
                break
    path = os.path.join(ROOT, "addons", "Essential_Books", "Data", "Pets.lua")
    with open(path, "w", encoding="utf-8", newline="\r\n") as fh:
        fh.write("local _, FLT = ..., Essential\n"
                 "-- The companion pets of WoW Forever and the item that teaches each. Generated by tools/questdb/pets.py, do not edit.\n"
                 f"-- {sys.argv[3] if len(sys.argv) > 3 else 'QuestieDB Forever'}. Pets and items: the client's tables; where from: QuestieDB Forever\n"
                 "-- (GPL-3, see THIRD_PARTY_LICENSES.txt). One line each: pet (species)|item|its name|source;source...\n"
                 "-- source: v vendor, d drop, o object, q quest: kind~name~area~uiMapID~x~y (area alone: no place on a map);\n"
                 "-- c crafted: c~profession~skill; i in an item: i~name~item; e event: e~name\n"
                 "FLT.PET_ITEMS = [[\n" + "\n".join(out) + "\n]]\n")
    print(len(out), "pets, without a source:", [r.split("|")[2] for r in out if r.endswith("|")])


if __name__ == "__main__":
    main()
