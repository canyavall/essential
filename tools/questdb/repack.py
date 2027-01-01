"""Write Ess/Data/QuestDB.lua again from its own data, in the format gen.py emits now - without the QuestieDB dump (2026-12-24: from
one table per quest to one line of text). Reads both forms and stops when anything would come out different.

Usage: python -B tools/questdb/repack.py
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402

FILE = os.path.join(os.path.dirname(os.path.dirname(HERE)), "addons", "Essential_Quests", "Ess", "Data", "QuestDB.lua")
NUMBERS = {"lv", "rl", "cls", "z", "nx", "src", "par", "bc", "ml"}


def number(v):
    return int(float(v)) if float(v) == int(float(v)) else float(v)


def read(text):
    """(quests {id: fields}, ents {kind: {id: values}}, sorts, area map) of a QuestDB.lua, values as gen.emit takes them"""
    import lupa.lua51 as lupa
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    lua.execute("Essential = {}")
    lua.execute(text)
    core = lua.globals().Essential
    quests, ents = {}, {"n": {}, "o": {}, "i": {}}
    for qid, q in core.QUEST_DB.items():
        if isinstance(q, str):
            f = {k: v for k, v in zip(gen.FIELDS, q.split("\t")) if v != ""}
            f = {k: number(v) if k in NUMBERS else v for k, v in f.items()}
        else:
            f = {k: f"{v[1]},{v[2]}" if k == "sk" else v for k, v in q.items() if v != ""}
        quests[qid] = f
    for key, e in core.QUEST_ENT.items():
        if key in ents:
            for i, s in e.items():
                v = s.split("\t")
                ents[key][i] = v if key == "i" else v[:1] + [number(x) for x in v[1:]]
        else:
            v = [e[i] for i in range(1, len(e) + 1)]
            ents[key[0]][int(key[1:])] = v if key[0] == "i" else v[:1] + [number(x) for x in v[1:]]
    return quests, ents, dict(core.QUEST_SORTS.items()), dict(core.QUEST_AREA_MAP.items())


def main():
    with open(FILE, encoding="utf-8") as fh:
        old = fh.read()
    label = re.search(r"^-- QuestieDB (.*) \(tools/questdb/gen\.py\)", old, re.M).group(1)
    data = read(old)
    new = gen.emit(*data, label)
    if read(new) != data:
        sys.exit("the new file would not hold the same data - nothing written")
    with open(FILE, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(new)
    print(f"{len(data[0])} quests, {sum(len(e) for e in data[1].values())} names: {len(old) // 1024} -> {len(new) // 1024} KB")


if __name__ == "__main__":
    main()
