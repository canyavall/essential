"""Generate addons/Essential_Quests/Ess/Data/QuestDB.lua (the Quests module) from a QuestieDB dump (dump.py).

Usage: python -I gen.py <qdb.json> <out.lua> [<QuestieDB version label>]
"""
import json
import statistics
import sys

ALLIANCE_BITS = 0x4D | (1 << 32)   # Human, Dwarf, Night Elf, Gnome + Forever's extra Alliance race bit
HORDE_BITS = 0xB2 | (1 << 33)      # Orc, Undead, Tauren, Troll + Forever's extra Horde race bit

SORT_NAMES = {
    -1: "Epic", -22: "Seasonal", -24: "Herbalism", -41: "Day of the Dead", -61: "Warlock", -81: "Warrior",
    -82: "Shaman", -101: "Fishing", -121: "Blacksmithing", -141: "Paladin", -161: "Mage", -162: "Rogue",
    -181: "Alchemy", -182: "Leatherworking", -201: "Engineering", -221: "Treasure Map", -261: "Hunter",
    -262: "Priest", -263: "Druid", -264: "Tailoring", -284: "Special", -304: "Cooking", -324: "First Aid",
    -344: "Legendary", -364: "Darkmoon Faire", -365: "Ahn'Qiraj War", -366: "Lunar Festival",
    -367: "Reputation", -368: "Invasion", -369: "Midsummer", -370: "Brewfest", -374: "Noblegarden",
    -375: "Pilgrim's Bounty", -376: "Love is in the Air",
}
PROFESSION_SORTS = {-24, -101, -121, -181, -182, -201, -264, -304, -324}
CLASS_SORTS = {-61, -81, -82, -141, -161, -162, -261, -262, -263}
KIND = {1: "n", 2: "o", 3: "i"}
# a quest's fields in the order of its line (the reader: FIELDS in Ess/QuestCore.lua); empty ones at the end are left out
FIELDS = ["n", "lv", "rl", "side", "cls", "z", "txt", "st", "fi", "ob", "pre", "preg", "ex", "ch", "rsi", "nx", "src", "par",
          "bc", "ml", "sk", "tag"]
BLOCK = 300  # entries per Lua function, keeps each function's constant table small


def pos(x):
    if isinstance(x, list):
        return {i + 1: v for i, v in enumerate(x)}
    if isinstance(x, dict):
        return {int(k): v for k, v in x.items()}
    return {}


def first(entry):
    if isinstance(entry, (int, float)):
        return int(entry)
    p = pos(entry)
    return int(p[1]) if 1 in p else None


def lua_str(s):
    s = str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\r", "").replace("\n", "\\n")
    return '"' + s + '"'


def line(values):
    """values as one text with a tab between; what is None or empty at the end is left out"""
    out = ["" if v is None else str(v).replace("\r", "").replace("\t", " ") for v in values]
    while len(out) > 1 and out[-1] == "":
        out.pop()
    return "\t".join(out)


def quest_line(f):
    unknown = set(f) - set(FIELDS)
    if unknown:
        raise ValueError(f"fields the reader does not know: {sorted(unknown)}")
    return line(f.get(k) for k in FIELDS)


def side_of(mask):
    mask = int(mask or 0)
    if mask == 0:
        return ""
    a, h = bool(mask & ALLIANCE_BITS), bool(mask & HORDE_BITS)
    return "A" if a and not h else "H" if h and not a else ""


def refs(givers):
    out = []
    for idx, entries in sorted(pos(givers).items()):
        kind = KIND.get(idx)
        if not kind:
            continue
        for e in (entries if isinstance(entries, list) else pos(entries).values()):
            i = first(e)
            if i:
                out.append(f"{kind}{i}")
    return ",".join(out)


def ids(lst):
    return ",".join(str(int(i)) for i in (lst if isinstance(lst, list) else pos(lst).values()) if i)


def location(spawns, area_to_map):
    """Most populated area -> (uiMapID or 0, areaID, x, y) at the median spawn."""
    best = None
    for area, pts in pos(spawns).items():
        pts = [p for p in (pts if isinstance(pts, list) else pos(pts).values())
               if isinstance(p, list) and len(p) >= 2 and p[0] >= 0]
        if pts and (best is None or len(pts) > len(best[1])):
            best = (area, pts)
    if not best:
        return None
    area, pts = best
    x = statistics.median(p[0] for p in pts)
    y = statistics.median(p[1] for p in pts)
    return area_to_map.get(area, 0), area, round(x, 1), round(y, 1)


def quest_fields(qid, q):
    f = {}
    sort = int(q.get("zoneOrSort") or 0)
    tags = []
    if sort in CLASS_SORTS or int(q.get("requiredClasses") or 0):
        tags.append("C")
    if sort in PROFESSION_SORTS or q.get("requiredSkill"):
        tags.append("P")
    if int(q.get("specialFlags") or 0) & 1:
        tags.append("R")
    if q.get("breadcrumbForQuestId"):
        tags.append("B")
    if sort in (-22, -41, -364, -366, -369, -370, -374, -375, -376):
        tags.append("E")
    txt = q.get("objectivesText")
    if isinstance(txt, (list, dict)):
        txt = " ".join(str(t) for t in pos(txt).values() if t)
    f["n"] = q.get("name") or f"Quest {qid}"
    f["lv"] = int(q.get("questLevel") or 0)
    f["rl"] = int(q.get("requiredLevel") or 0)
    f["side"] = side_of(q.get("requiredRaces"))
    f["cls"] = int(q.get("requiredClasses") or 0) or None
    f["z"] = sort or None
    f["txt"] = txt
    for key, fld in (("st", "startedBy"), ("fi", "finishedBy"), ("ob", "objectives")):
        r = refs(q.get(fld))
        if r:
            f[key] = r
    for key, fld in (("pre", "preQuestSingle"), ("preg", "preQuestGroup"), ("ex", "exclusiveTo"),
                     ("ch", "childQuests"), ("rsi", "requiredSourceItems")):
        r = ids(q.get(fld) or [])
        if r:
            f[key] = r
    for key, fld in (("nx", "nextQuestInChain"), ("src", "sourceItemId"), ("par", "parentQuest"),
                     ("bc", "breadcrumbForQuestId"), ("ml", "requiredMaxLevel")):
        if int(q.get(fld) or 0):
            f[key] = int(q[fld])
    sk = pos(q.get("requiredSkill"))
    if sk.get(1):
        f["sk"] = f"{int(sk[1])},{int(sk.get(2) or 0)}"
    if tags:
        f["tag"] = "".join(tags)
    return f


def blocks(name, rows):
    out = [f"FLT.{name} = FLT.{name} or {{}}"]
    for i in range(0, len(rows), BLOCK):
        out.append(f"add(FLT.{name}, function() return {{")
        out.extend(r + "," for r in rows[i:i + BLOCK])
        out.append("} end)")
    return out


def emit(quests, ents, sorts, area_map, label):
    """The file: quests {id: fields}, ents {"n" | "o" | "i": {id: [name, ...]}}, sorts {sort: name}, area_map {area: map}."""
    out = [
        "local _, FLT = ..., Essential",  # (the Quests module: the core's namespace through the global Essential)
        f"-- QuestieDB {label} (tools/questdb/gen.py). Generated, do not edit.",
        "-- Source: QuestieDB Forever (GPL-3, see THIRD_PARTY_LICENSES.txt), Forever corrections applied.",
        "-- One line of text per entry, a tab between its fields (read by Ess/QuestCore.lua: Q.Get, Q.Ent), empty ones at the end left out.",
        "-- QUEST_DB[questID] = " + " ".join(FIELDS),
        "--   n=name, lv=level, rl=required level, side=A|H, cls=class mask, z=areaID (>0) or sort (<0), txt=objectives text,",
        "--   st/fi=starters/finishers n<npc>,o<object>,i<item>, ob=objectives n<mob>,o<object>,i<item>, pre=one-of prereqs,",
        "--   preg=all-of prereqs, ex=exclusive with, ch=child quests, rsi=required source items, nx=next in chain, src=source item,",
        "--   par=parent, bc=breadcrumb for, ml=max level, sk=skillID,value, tag: C class P profession R repeatable B breadcrumb E event",
        "-- QUEST_ENT.n[npcID] / .o[objectID] = name uiMapID areaID x y;  QUEST_ENT.i[itemID] = name dropNpcIds",
        "local function add(t, f) for k, v in pairs(f()) do t[k] = v end end",
    ]
    out += blocks("QUEST_DB", [f"[{i}]={lua_str(quest_line(quests[i]))}" for i in sorted(quests)])
    out.append("FLT.QUEST_ENT = FLT.QUEST_ENT or {}")
    for kind in "noi":
        out += blocks("QUEST_ENT." + kind, [f"[{i}]={lua_str(line(ents[kind][i]))}" for i in sorted(ents[kind])])
    out.append("FLT.QUEST_SORTS = {" + ",".join(f"[{z}]={lua_str(sorts[z])}" for z in sorted(sorts)) + "}")
    out += blocks("QUEST_AREA_MAP", [f"[{a}]={area_map[a]}" for a in sorted(area_map)])
    return "\n".join(out) + "\n"


def generate(data, label):
    a2m = {int(k): int(v) for k, v in data["areaToMap"].items()}
    raw = {int(k): v for k, v in data["quests"].items()}
    ents = {"n": {}, "o": {}, "i": {}}
    for kind, key in (("n", "npcs"), ("o", "objects")):
        for k, e in data[key].items():
            ents[kind][int(k)] = [e.get("name") or "?", *(location(e.get("spawns"), a2m) or ())]
    for k, e in data["items"].items():
        ents["i"][int(k)] = [e.get("name") or "?", ",".join(str(int(n)) for n in (e.get("npcDrops") or [])[:5])]
    zones = {int(q.get("zoneOrSort") or 0) for q in raw.values()}
    return emit({qid: quest_fields(qid, q) for qid, q in raw.items()}, ents,
                {z: SORT_NAMES[z] for z in zones if z < 0 and z in SORT_NAMES}, {a: m for a, m in a2m.items() if m}, label)


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as fh:
        data = json.load(fh)
    lua = generate(data, sys.argv[3] if len(sys.argv) > 3 else "?")
    with open(sys.argv[2], "w", encoding="utf-8", newline="\n") as fh:
        fh.write(lua)
    print(f"wrote {sys.argv[2]}: {len(lua) // 1024} KB")
