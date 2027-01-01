"""Generate two small core data files from the databases the other tools use:

  python tools/questdb/extras.py <QuestieDB dir (Forever build)> <ClassicDB_*.sql(.gz)> <version text>

- addons/Essential/Data/DungeonRep.lua: the reputation of our dungeons. Per quest: QuestieDB Forever (GPL-3), Forever's own
  values. Per kill: CMaNGOS classic-db (GPL-2/3), Classic's values (Forever's new dungeons are not in it).
- addons/Essential/Data/RareSpawns.lua: every rare creature outside dungeons with the places it can appear at (QuestieDB Forever).
Needs: pip install lupa cbor2.
"""
import glob
import gzip
import importlib.util
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DATA = os.path.join(ROOT, "addons", "Essential", "Data")
sys.path.insert(0, HERE)
# headings of the reputation list (Alliance, Horde, Steamwheedle Cartel, Horde / Alliance Forces): nothing is bought there
HEADINGS = {67, 469, 169, 891, 892}
RARE = (2, 4)      # creature ranks: rare elite, rare
NEAR = 4.0         # places closer than this (percent of the map) are one
MAX_PLACES = 12    # the most used places kept per rare and map


def dropdb():
    spec = importlib.util.spec_from_file_location("dropgen", os.path.join(ROOT, "tools", "dropdb", "gen.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def num(v):
    return ("%.2f" % float(v)).rstrip("0").rstrip(".")


def our_dungeons():
    """(quest ids, boss npc ids) of the dungeon data."""
    quests, npcs = set(), set()
    for f in glob.glob(os.path.join(DATA, "Dungeons", "*.lua")):
        with open(f, encoding="utf-8") as fh:
            src = fh.read()
        quests.update(int(x) for x in re.findall(r"\n {12}id = (\d+)", src))
        npcs.update(int(x) for x in re.findall(r"npcID\s*=\s*(\d+)", src))
    return quests, npcs


def reputation(rt, sql, plain):
    G, Q = dropdb(), rt.entity("Quest")
    quests, bosses = our_dungeons()
    qrep = []
    for q in sorted(quests):
        if Q.Exists(q):
            v = plain(Q.reputationReward(q)) or []
            pairs = [p if isinstance(p, list) else [p[k] for k in sorted(p)] for p in (v if isinstance(v, list) else v.values())]
            pairs = [f"{int(p[0])}:{num(p[1])}" for p in pairs if int(p[0]) not in HEADINGS]
            if pairs:
                qrep.append(f"{q}=" + ",".join(pairs))
    where = {}
    for r in G.rows(sql, "creature"):
        where.setdefault(int(r[1]), set()).add(int(r[2]))
    cols = G.columns(sql, "creature_onkill_reputation")
    at = {c: cols.index(c) for c in cols}
    kill, trash = [], {}
    with open(os.path.join(ROOT, "addons", "Essential", "DungeonData.lua"), encoding="utf-8") as fh:
        ours = {int(x) for x in re.findall(r"instanceID=(\d+)", fh.read())}
    for r in G.rows(sql, "creature_onkill_reputation"):
        n = int(r[0])
        for i in "12":
            f, amount = int(r[at["RewOnKillRepFaction" + i]]), int(r[at["RewOnKillRepValue" + i]])
            if not f or amount <= 0:
                continue
            cap = int(r[at["MaxStanding" + i]]) + 1  # the game's own standing numbers: 4 = Neutral ... 8 = Exalted
            if n in bosses:
                kill.append((n, f, amount, cap))
            else:
                for m in where.get(n, ()):
                    if m in ours:
                        t = trash.setdefault((m, f, cap), [amount, amount])
                        t[0], t[1] = min(t[0], amount), max(t[1], amount)
    return qrep, sorted(kill), sorted((*k, *v) for k, v in trash.items())


def merged(points):
    """Places closer than NEAR become one (their middle), the most used first."""
    groups = []
    for x, y in points:
        for g in groups:
            if (g[0] / g[2] - x) ** 2 + (g[1] / g[2] - y) ** 2 < NEAR ** 2:
                g[0], g[1], g[2] = g[0] + x, g[1] + y, g[2] + 1
                break
        else:
            groups.append([x, y, 1])
    groups.sort(key=lambda g: -g[2])
    return [(g[0] / g[2], g[1] / g[2]) for g in groups[:MAX_PLACES]]


def rares(rt, areas, plain):
    N, out = rt.entity("Npc"), []
    for n in sorted(int(i) for i in plain(N.GetAllIds())):
        rank = int(plain(N.rank(n)) or 0)
        low, high = int(plain(N.minLevel(n)) or 0), int(plain(N.maxLevel(n)) or 0)
        if rank not in RARE or not 0 < low <= high < 100:  # (unused creatures have level 9999)
            continue
        spawns, maps = plain(N.spawns(n)) or {}, {}
        for area, pts in (spawns.items() if isinstance(spawns, dict) else enumerate(spawns, 1)):
            mp = areas.get(int(area))
            for p in pts if mp else ():
                if p and p[0] > 0 and p[1] > 0:
                    maps.setdefault(mp, []).append((float(p[0]), float(p[1])))
        name = re.sub(r"[|\r\n]", " ", str(plain(N.name(n))))
        for mp, pts in sorted(maps.items()):
            out.append((mp, n, f"{mp}|{n}|{name}|{low}|{high}|{'e' if rank == 2 else ''}|"
                        f"{plain(N.friendlyToFaction(n)) or ''}|"
                        + ";".join(f"{x:.1f},{y:.1f}" for x, y in merged(pts))))
    return [o[2] for o in sorted(out)]


def main():
    from dump import plain, zone_tables
    from qdb_runtime import QuestieRuntime
    qdb, sql_path, version = sys.argv[1:4]
    with open(sql_path, "rb") as fh:
        raw = fh.read()
    sql = (gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw).decode("utf-8", "replace")
    rt = QuestieRuntime(qdb)
    qrep, kill, trash = reputation(rt, sql, plain)
    lines = rares(rt, zone_tables(qdb, rt), plain)
    head = f"local _, FLT = ...\n-- {version} (tools/questdb/extras.py). Generated, do not edit.\n"
    with open(os.path.join(DATA, "DungeonRep.lua"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(head + "-- Reputation of the dungeons (Ess/DungeonWorth.lua). quests: QuestieDB Forever; kill, trash: CMaNGOS classic-db (Classic's\n"
                 "-- values). Both GPL, see THIRD_PARTY_LICENSES.txt.\n"
                 "FLT.DUNGEON_REP = {\n  -- one line per quest: quest=faction:amount,...\n  quests = [[\n" + "\n".join(qrep) + "\n]],\n"
                 "  -- [boss npcID] = { faction, amount, the last standing it still counts in (5 = Friendly ... 8 = Exalted) }\n  kill = {\n"
                 + "".join(f"    [{n}] = {{ {f}, {a}, {c} }},\n" for n, f, a, c in kill)
                 + "  },\n  -- normal enemies: { instanceID, faction, last standing, least, most }\n  trash = {\n"
                 + "".join("    { %d, %d, %d, %d, %d },\n" % t for t in trash) + "  },\n}\n")
    with open(os.path.join(DATA, "RareSpawns.lua"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(head + "-- Rare creatures on the world map (MapRares.lua). QuestieDB Forever (GPL-3, see THIRD_PARTY_LICENSES.txt).\n"
                 "-- uiMapID|npc|name|lowest level|highest level|e = elite|friendly to A / H|x,y;x,y... (where it can appear, most used first)\n"
                 "FLT.RARE_SPAWNS = [[\n" + "\n".join(lines) + "\n]]\n")
    print(f"{len(qrep)} quests, {len(kill)} bosses, {len(trash)} trash rows, {len(lines)} rare rows")


if __name__ == "__main__":
    main()
