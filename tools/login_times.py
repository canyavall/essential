"""The logins and /reloads Essential measured in the game (addons/Essential/LoadTimes.lua), per installed build.

  python tools/login_times.py            # the median of each build, newest build last, and what got slower
  python tools/login_times.py --all      # every login too

Reads the SavedVariables (written at a /reload or logout). A number is called slower when its median rose by over 20 % and
100 ms against the build before; with fewer than 3 measurements per build it only says so (one slow login proves nothing).
"""
import argparse
import os
import statistics

import sys

from lupa import lua51

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bench import DEFAULT_WTF, find_saved  # noqa: E402

KEYS = ["total", "before", "files", "saved", "others", "world", "hitch", "worst"]
MIN_RUNS, MIN_RISE, MIN_MS = 3, 1.2, 100


def read_logins(paths):
    """[ { kind, build, at, <KEYS> ... } ], oldest first."""
    out = []
    for p in paths:
        lua = lua51.LuaRuntime()
        lua.execute(open(p, encoding="utf-8-sig", errors="replace").read())
        node = lua.globals().OneForAllDB
        for k in ("ess", "debug", "logins"):
            node = node[k] if node is not None else None
        for e in (node.values() if node is not None else []):
            out.append({k: e[k] for k in KEYS + ["kind", "build", "at"]})
    return sorted(out, key=lambda e: e["at"] or "")


def by_build(logins, kind):
    """{ build: [login ...] } in the order the builds came."""
    out = {}
    for e in logins:
        if e["kind"] == kind:
            out.setdefault(e["build"], []).append(e)
    return out


def median(rows, key):
    v = [r[key] for r in rows if r[key] is not None]
    return statistics.median(v) if v else None


def slower(old, new):
    """[(key, old median, new median)] of what rose."""
    out = []
    for k in KEYS:
        a, b = median(old, k), median(new, k)
        if a is not None and b is not None and b > a * MIN_RISE and b - a > MIN_MS:
            out.append((k, a, b))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wtf", default=DEFAULT_WTF)
    ap.add_argument("--all", action="store_true")
    a = ap.parse_args()
    logins = read_logins(p for p in find_saved(a.wtf) if os.path.basename(p) == "Essential.lua")
    if not logins:
        sys.exit("No logins measured yet: play with this build, then /reload or log out.")
    fmt = lambda v: "      -" if v is None else f"{v:7.0f}"
    for kind in ("reload", "login"):
        builds = by_build(logins, kind)
        if not builds:
            continue
        print(f"\n{kind} (ms, median){'':12} runs " + " ".join(f"{k:>7}" for k in KEYS))
        prev = None
        for b, rows in builds.items():
            print(f"  {b:28} {len(rows):4} " + " ".join(fmt(median(rows, k)) for k in KEYS))
            if a.all:
                for r in rows:
                    print(f"    {r['at']:31} " + " ".join(fmt(r[k]) for k in KEYS))
            for k, x, y in slower(prev, rows) if prev else []:
                sure = "SLOWER" if min(len(prev), len(rows)) >= MIN_RUNS else "maybe slower (too few runs)"
                print(f"      {sure}: {k} {x:.0f} -> {y:.0f} ms")
            prev = rows


if __name__ == "__main__":
    main()
