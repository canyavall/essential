"""Dump QuestieDB Forever (with its corrections applied) to plain Python structures / JSON.

Usage: python -I dump.py <QuestieDB dir> <out.json>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from qdb_runtime import QuestieRuntime  # noqa: E402


def plain(v):
    if hasattr(v, "items") and not isinstance(v, (str, bytes, dict)):
        d = {k: plain(x) for k, x in v.items()}
        if d and all(isinstance(k, int) for k in d) and sorted(d) == list(range(1, len(d) + 1)):
            return [d[i] for i in range(1, len(d) + 1)]
        return d
    return v


def pos(x):
    """Positional Lua array (list, or dict when it had holes) -> {1-based index: value}."""
    if isinstance(x, list):
        return {i + 1: v for i, v in enumerate(x)}
    if isinstance(x, dict):
        return {int(k): v for k, v in x.items()}
    return {}


def first(entry):
    """Objective / giver entry: bare id, [id, text...] or {1: id, ...} -> id."""
    if isinstance(entry, (int, float)):
        return int(entry)
    p = pos(entry)
    return int(p[1]) if 1 in p else None


QUEST_FIELDS = ["name", "startedBy", "finishedBy", "requiredLevel", "questLevel", "requiredRaces",
                "requiredClasses", "objectivesText", "triggerEnd", "objectives", "sourceItemId",
                "preQuestGroup", "preQuestSingle", "childQuests", "exclusiveTo", "zoneOrSort",
                "requiredSkill", "requiredSourceItems", "nextQuestInChain", "specialFlags",
                "parentQuest", "reputationReward", "breadcrumbForQuestId", "requiredMaxLevel"]

KIND = {1: "npc", 2: "object", 3: "item"}  # questgivers/objectives positions


def zone_tables(qdb_dir, rt):
    """areaId -> uiMapId from QuestieDB's Forever support file (+ its override table)."""
    path = os.path.join(qdb_dir, "support", "Forever", "Zones", "areaIdToUiMapId.lua")
    with open(path, encoding="utf-8") as fh:
        src = fh.read()
    out = {}
    for name in ("areaIdToUiMapId", "areaIdToUiMapIdOverride"):
        marker = "ZoneDB.private." + name + " = [["
        start = src.index(marker) + len(marker)
        body = src[start:src.index("]]", start)]
        tbl = rt.lua.globals().loadstring(body)()
        out.update({int(k): int(v) for k, v in plain(tbl).items()} if isinstance(plain(tbl), dict)
                   else {i + 1: int(v) for i, v in enumerate(plain(tbl))})
    return out


def dump(qdb_dir):
    rt = QuestieRuntime(qdb_dir)
    Q, N, O, I = (rt.entity(n) for n in ("Quest", "Npc", "Object", "Item"))
    quests = {}
    for qid in plain(Q.GetAllIds()):
        row = {}
        for f in QUEST_FIELDS:
            v = plain(getattr(Q, f)(qid))
            if v not in (None, 0, [], {}, ""):
                row[f] = v
        quests[int(qid)] = row

    want = {"npc": set(), "object": set(), "item": set()}
    for q in quests.values():
        for fld in ("startedBy", "finishedBy", "objectives"):
            for idx, entries in pos(q.get(fld)).items():
                kind = KIND.get(idx)
                if not kind:
                    continue
                for e in (entries if isinstance(entries, list) else pos(entries).values()):
                    i = first(e)
                    if i:
                        want[kind].add(i)
        want["item"].update(int(i) for i in (q.get("requiredSourceItems") or []))
        if q.get("sourceItemId"):
            want["item"].add(int(q["sourceItemId"]))

    npcs = {i: {"name": plain(N.name(i)), "spawns": plain(N.spawns(i)), "zone": plain(N.zoneID(i))}
            for i in sorted(want["npc"]) if N.Exists(i)}
    objs = {i: {"name": plain(O.name(i)), "spawns": plain(O.spawns(i)), "zone": plain(O.zoneID(i))}
            for i in sorted(want["object"]) if O.Exists(i)}
    items = {i: {"name": plain(I.name(i)), "npcDrops": plain(I.npcDrops(i)), "objectDrops": plain(I.objectDrops(i))}
             for i in sorted(want["item"]) if I.Exists(i)}
    # objective mobs that drop quest items also need names
    for it in items.values():
        for n in (it.get("npcDrops") or [])[:5]:
            n = int(n)
            if n not in npcs and N.Exists(n):
                npcs[n] = {"name": plain(N.name(n)), "spawns": plain(N.spawns(n)), "zone": plain(N.zoneID(n))}
    return {"quests": quests, "npcs": npcs, "objects": objs, "items": items,
            "areaToMap": zone_tables(qdb_dir, rt)}


if __name__ == "__main__":
    data = dump(sys.argv[1])
    with open(sys.argv[2], "w", encoding="utf-8") as fh:
        json.dump(data, fh)
    print({k: len(v) for k, v in data.items()})
