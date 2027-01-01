"""Generate addons/Essential_DropData/DropData.lua: which mobs drop an item, with the chance (Mobs module, Items page).

  python tools/dropdb/gen.py <QuestieDB dir (Forever build)> <ClassicDB_*.sql(.gz)> addons/Essential_DropData/DropData.lua <version text>

QuestieDB Forever (GPL-3): the mobs, their levels and places, item names, and which mob drops what (also Forever's new items),
but no chances. CMaNGOS classic-db (GPL-2/3): Classic's chances, and drops QuestieDB leaves out (cloth, world drops).
Needs: pip install lupa cbor2.
"""
import gzip
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools", "questdb"))

MAX_PACK = 30     # mobs with a chance kept per item and faction, best first (the full number is kept too) ...
MAX_SINGLE = 20   # ... and bosses, rares and mobs with only one or two spawns
MAX_UNKNOWN = 25  # mobs without a known chance
TOKEN = re.compile(r"'((?:[^'\\]|\\.|'')*)'|([^,()]+)")
ROW = re.compile(r"\(((?:'(?:[^'\\]|\\.|'')*'|[^'()])*)\)")


def rows(sql, table):
    """Every row of a table's INSERT statements: lists of strings."""
    head = f"INSERT INTO `{table}` VALUES"
    i = sql.find(head)
    while i >= 0:
        end = sql.find(";\n", i)
        end = len(sql) if end < 0 else end
        for m in ROW.finditer(sql, i + len(head), end):
            yield [a if a or not b else b for a, b in TOKEN.findall(m.group(1))]
        i = sql.find(head, end)


def columns(sql, table):
    body = re.search(r"CREATE TABLE `%s` \((.*?)\n\)" % table, sql, re.S).group(1)
    return re.findall(r"^\s*`(\w+)`", body, re.M)


def loot_table(sql, table):
    """entry -> [(item, chance, group, mincountOrRef, maxcount)]"""
    out = {}
    for r in rows(sql, table):
        out.setdefault(int(r[0]), []).append((int(r[1]), float(r[2]), int(r[3]), int(r[4]), int(r[5])))
    return out


def chances(entries, refs, depth=0):
    """One loot table's items: { item: (chance 0..1, quest only) }. In a group, a chance of 0 means an equal share of what the
    group's other rows leave; a negative mincountOrRef rolls a reference table maxcount times; a negative chance = quest drop."""
    left, free = {}, {}
    for _item, ch, group, _ref, _n in entries:
        if group:
            left[group] = left.get(group, 100.0) - abs(ch)
            free[group] = free.get(group, 0) + (1 if ch == 0 else 0)
    out = {}

    def add(item, p, quest):
        old, oldq = out.get(item, (0.0, True))
        out[item] = (1 - (1 - old) * (1 - p), oldq and quest)

    for item, ch, group, ref, n in entries:
        pct = abs(ch) if ch or not group else max(0.0, left[group]) / free[group]
        p = min(1.0, pct / 100)
        if ref < 0:
            if depth < 6 and -ref in refs:
                for it, (q, quest) in chances(refs[-ref], refs, depth + 1).items():
                    add(it, 1 - (1 - p * q) ** max(1, n) if p < 1 else 1 - (1 - q) ** max(1, n), quest)
        else:
            add(item, p, ch < 0)
    return out


def fmt(p):
    """0..1 -> percent text, short"""
    v = p * 100
    s = f"{v:.0f}" if v >= 10 else f"{v:.1f}" if v >= 1 else f"{v:.2f}"
    return (s.rstrip("0").rstrip(".") if "." in s else s) or "0"


def pick(drops, friend, single):
    """[(npc, chance or None)] -> (kept, best first; then the unknown ones), number of all. friend(npc) = "A" / "H" / "AH" / "":
    who cannot attack it (mobs nobody can attack only when there is no other), single(npc) = boss, rare or one of a kind."""
    drops = [d for d in drops if friend(d[0]) != "AH"] or drops
    known = sorted((d for d in drops if d[1] is not None), key=lambda d: (-d[1], d[0]))
    keep = set()
    for side in "AH":
        mine = [d for d in known if side not in friend(d[0])] or known
        keep.update([d[0] for d in mine if not single(d[0])][:MAX_PACK])
        keep.update([d[0] for d in mine if single(d[0])][:MAX_SINGLE])
    unknown = sorted(d for d in drops if d[1] is None)
    return [d for d in known if d[0] in keep] + unknown[:MAX_UNKNOWN], len(drops)


def clean(s):
    return re.sub(r"[\t\r\n]|\]=*\]", " ", str(s))


def build(qdb_dir, sql):
    from dump import plain, zone_tables
    from gen import location
    from qdb_runtime import QuestieRuntime
    rt = QuestieRuntime(qdb_dir)
    item_db, npc_db = rt.entity("Item"), rt.entity("Npc")
    area_map = zone_tables(qdb_dir, rt)

    places, by_item, quest_only = {}, {}, {}

    def place(n):
        if n not in places:
            places[n] = None
            if npc_db.Exists(n):
                spawns, rank = plain(npc_db.spawns(n)) or {}, int(plain(npc_db.rank(n)) or 0)
                loc = location(spawns, area_map)
                count = sum(len(v) for v in (spawns.values() if isinstance(spawns, dict) else spawns))
                # (mobs inside a dungeon have one entry without coordinates, whatever their number)
                places[n] = (loc, rank, bool(spawns), rank >= 2 or (loc is not None and count < 3),
                             plain(npc_db.friendlyToFaction(n)) or "")
        return places[n]

    refs, loot = loot_table(sql, "reference_loot_template"), loot_table(sql, "creature_loot_template")
    cols = columns(sql, "creature_template")
    c_entry, c_loot = cols.index("Entry"), cols.index("LootId")
    cache = {}
    for r in rows(sql, "creature_template"):
        n, lid = int(r[c_entry]), int(r[c_loot])
        if lid not in loot:
            continue
        pl = place(n)
        if not pl or not (pl[2] or pl[1] in (1, 2, 3)):
            continue  # not in Forever, or a mob that never appears in the world
        if lid not in cache:
            cache[lid] = chances(loot[lid], refs)
        for item, (p, quest) in cache[lid].items():
            if p >= 0.00005:
                by_item.setdefault(item, {})[n] = p
                quest_only[item] = quest_only.get(item, True) and quest
    names = {}
    for i in (int(x) for x in plain(item_db.GetAllIds())):
        names[i] = plain(item_db.name(i))
        v = plain(item_db.npcDrops(i))
        for n in (v.values() if isinstance(v, dict) else v or []):
            if place(int(n)):
                by_item.setdefault(i, {}).setdefault(int(n), None)

    items, used = [], set()
    for i in sorted(by_item):
        if not names.get(i):
            continue
        kept, total = pick(list(by_item[i].items()), lambda n: places[n][4], lambda n: places[n][3])
        used.update(n for n, _ in kept)
        items.append("\t".join([str(i), clean(names[i]), "q" if quest_only.get(i) else "", str(total),
                                ",".join(str(n) if p is None else f"{n}:{fmt(p)}" for n, p in kept)]))
    npcs = []
    for n in sorted(used):
        loc, rank, _, single, friend = places[n]
        mp, area, x, y = loc or (0, int(plain(npc_db.zoneID(n)) or 0), "", "")
        npcs.append("\t".join(str(v) for v in (n, clean(plain(npc_db.name(n))), int(plain(npc_db.minLevel(n)) or 0),
                                               int(plain(npc_db.maxLevel(n)) or 0), rank, area, mp or 0, x, y,
                                               "s" if single else "", friend)))
    return items, npcs


def main():
    qdb, sql_path, out, version = sys.argv[1:5]
    with open(sql_path, "rb") as fh:
        raw = fh.read()
    sql = (gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw).decode("utf-8", "replace")
    items, npcs = build(qdb, sql)
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("local FLT = Essential\n"
                 f"-- {version} (tools/dropdb/gen.py). Generated, do not edit.\n"
                 "-- Mobs, places, items: QuestieDB Forever; Classic drop chances: CMaNGOS classic-db (both GPL, see Essential's\n"
                 "-- THIRD_PARTY_LICENSES.txt). Loaded on the first search of the Items page only (LoadOnDemand).\n"
                 "-- DROP_ITEMS lines: item, name, q = quest drop, number of mobs, \"npc:percent,...\" (best first; no percent = not known)\n"
                 "-- DROP_NPCS lines: npc, name, lowest, highest level, rank, areaID, uiMapID, x, y, s = one of a kind, friendly to A / H\n"
                 "FLT.DROP_ITEMS = [==[\n" + "\n".join(items) + "\n]==]\n"
                 "FLT.DROP_NPCS = [==[\n" + "\n".join(npcs) + "\n]==]\n")
    print(f"{len(items)} items, {len(npcs)} mobs, {os.path.getsize(out) / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
