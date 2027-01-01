"""Offline cost check: loads every Essential addon in the game's file order under Lua 5.1 (lupa, the tests' mock game) and
measures what each file costs to load - memory kept after a full garbage collection, and load time - plus timed runs of
hot functions (tools/bench_cases.lua). No WoW needed.

  python tools/bench.py                 # report: memory per addon and the heaviest files, then the hot functions
  python tools/bench.py --top 40        # more files
  python tools/bench.py --json out.json # also the raw numbers (to compare two versions)
  python tools/bench.py --compare       # exit 1 when an addon, the login or a hot function costs more than the baseline (also a test)
  python tools/bench.py --save "why"    # the numbers of now become the baseline (kept as a history in tools/bench_baseline.json)
  python tools/bench.py --check         # exit 1 when an addon goes over its budget in tools/bench_budget.json

The numbers are close to the game's for data (the same Lua 5.1 tables and strings) and indicative for time (another
machine, no game drawing). A file the mock game can not run fully is still counted up to where it stopped, marked "partial".
"""
import argparse
import json
import os
import re
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tests"))
from wowenv import Env  # noqa: E402

ADDONS = os.path.join(ROOT, "addons")
BUDGET = os.path.join(ROOT, "tools", "bench_budget.json")
CASES = os.path.join(ROOT, "tools", "bench_cases.lua")

# the game's extra functions the files use at load time, beyond the tests' mock
EXTRA = r"""
local function noop() end
debugprofilestop = BENCH_CLOCK
time = time or os.time
date = date or os.date
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
strsplit = strsplit or function(sep, s, n)
  local out, pos = {}, 1
  while true do
    local a, b = s:find(sep, pos, true)
    if not a or (n and #out == n - 1) then out[#out + 1] = s:sub(pos); break end
    out[#out + 1] = s:sub(pos, a - 1); pos = b + 1
  end
  return unpack(out)
end
strtrim = strtrim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
tinsert, tremove = tinsert or table.insert, tremove or table.remove
format = format or string.format
-- every item is a cloth chest piece (Cheap Upgrades and the planner ask before they list an item)
C_Item = C_Item or {}
C_Item.GetItemInfoInstant = C_Item.GetItemInfoInstant or function(id) return tonumber(id), "Armor", "Cloth", "INVTYPE_CHEST", 134400, 4, 1 end
C_Item.GetItemInfo = C_Item.GetItemInfo or function() end -- (nothing loaded yet)
-- timers wait in a queue (the mock runs them at once: a timer that starts itself again would never end)
BENCH_TIMERS = {}
C_Timer.After = function(_, fn) BENCH_TIMERS[#BENCH_TIMERS + 1] = fn end
C_Timer.NewTicker = function(_, fn) BENCH_TIMERS[#BENCH_TIMERS + 1] = fn; return { Cancel = noop, IsCancelled = function() return false end } end
C_Timer.NewTimer = C_Timer.NewTicker

-- one event to every frame that registered it; kept memory (after a full collect) per handler's file
local function kb() collectgarbage('collect'); collectgarbage('collect'); return collectgarbage('count') end
local function srcOf(fn)
  local info = debug.getinfo(fn, "S")
  return (info and info.source or "?"):gsub("^@", "")
end
function BENCH_ADD(out, key, used, ms, err)
  local e = out[key] or { kb = 0, ms = 0, n = 0, errors = 0, err = nil }
  out[key] = e
  e.kb, e.ms, e.n = e.kb + used, e.ms + ms, e.n + 1
  if err then e.errors = e.errors + 1; e.err = e.err or tostring(err):sub(1, 160) end
end
function BENCH_FIRE(out, ev, ...)
  local list = {}
  for _, f in ipairs(CREATED) do
    local evs, sc = rawget(f, "_events"), rawget(f, "_scripts")
    if evs and evs[ev] and sc and sc.OnEvent then list[#list + 1] = f end
  end
  for _, f in ipairs(list) do
    local fn = f._scripts.OnEvent
    local before, t0 = kb(), BENCH_CLOCK()
    local ok, err = pcall(fn, f, ev, ...)
    local ms = BENCH_CLOCK() - t0
    BENCH_ADD(out, srcOf(fn), kb() - before, ms, not ok and err or nil)
  end
  return #list
end
function BENCH_TIMERS_RUN(out, rounds)
  local ran = 0
  for _ = 1, rounds do
    local q = BENCH_TIMERS
    if #q == 0 then break end
    BENCH_TIMERS = {}
    for _, fn in ipairs(q) do
      local before, t0 = kb(), BENCH_CLOCK()
      local ok, err = pcall(fn)
      local ms = BENCH_CLOCK() - t0
      BENCH_ADD(out, srcOf(fn), kb() - before, ms, not ok and err or nil)
      ran = ran + 1
    end
  end
  return ran
end
-- the size of a SavedVariables table, key by key: each key is dropped and the memory that goes with it counted (a
-- throwaway Lua: the table is empty afterwards). Returns the total and the biggest keys.
function BENCH_SIZE_KEYS(name, top)
  local t, out, total = _G[name], {}, 0
  if type(t) ~= "table" then return out, 0 end
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  for _, k in ipairs(keys) do
    local with = kb()
    t[k] = nil
    local d = with - kb()
    total = total + d
    out[#out + 1] = { key = tostring(k), kb = d }
  end
  table.sort(out, function(a, b) return a.kb > b.kb end)
  for i = #out, (top or 10) + 1, -1 do out[i] = nil end
  return out, total
end
"""


def toc_files(addon_dir):
    name = os.path.basename(addon_dir)
    out = []
    toc = os.path.join(addon_dir, name + ".toc")
    for line in open(toc, encoding="utf-8-sig"):
        line = line.strip()
        if line and not line.startswith("#"):
            out.extend(expand(addon_dir, line.replace("\\", "/")))
    return out


def expand(addon_dir, rel):
    if not rel.lower().endswith(".xml"):
        return [rel]
    path = os.path.join(addon_dir, rel)
    if not os.path.exists(path):
        return []
    base = os.path.dirname(rel)
    out = []
    for f in re.findall(r'<(?:Script|Include)\s+file="([^"]+)"', open(path, encoding="utf-8-sig").read()):
        out.extend(expand(addon_dir, (base + "/" + f.replace("\\", "/")).lstrip("/")))
    return out


def on_demand():
    """The addons the game reads only when the code asks (LoadOnDemand: languages, page data, drop list)."""
    out = []
    for n in sorted(os.listdir(ADDONS)):
        toc = os.path.join(ADDONS, n, n + ".toc")
        if os.path.exists(toc) and re.search(r"^## LoadOnDemand: *1", open(toc, encoding="utf-8-sig").read(), re.M):
            out.append(n)
    return out


def addon_order():
    """The addons of a login, in the game's order."""
    later = on_demand()
    names = sorted(n for n in os.listdir(ADDONS) if os.path.exists(os.path.join(ADDONS, n, n + ".toc")))
    return ["Essential"] + [n for n in names if n != "Essential" and n not in later]


def addon_sources(addon):
    """[(file, text)] of an addon's Lua files, in its order."""
    d = os.path.join(ADDONS, addon)
    return [(r, open(os.path.join(d, r), encoding="utf-8-sig").read()) for r in toc_files(d)
            if r.endswith(".lua") and os.path.exists(os.path.join(d, r))]


def allow_on_demand(lua, run):
    """C_AddOns.LoadAddOn as in the game, for the LoadOnDemand addons: run(addon, file, text) for each file, then ADDON_LOADED.
    Returns the names loaded so far, in order (and a function that loads one)."""
    loaded, known = [], on_demand()

    def load(name, *_):
        if name not in known:
            return None, "MISSING"
        if name not in loaded:
            loaded.append(name)
            for rel, text in addon_sources(name):
                run(name, rel, text)
            fire = lua.globals().BENCH_FIRE
            if fire:
                fire(lua.table(), "ADDON_LOADED", name)
        return True

    lua.execute("C_AddOns = C_AddOns or {}")
    lua.globals().C_AddOns.LoadAddOn = load
    return loaded, load


DEFAULT_WTF = r"C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account"


def find_saved(wtf):
    """The newest account folder's Essential.lua / Essential_Inspect.lua and the newest character's Essential.lua."""
    if not wtf or not os.path.isdir(wtf):
        return []
    found = []
    for root, _, fs in os.walk(wtf):
        if os.path.basename(root) == "SavedVariables":
            for f in fs:
                if f.startswith("Essential") and f.endswith(".lua"):
                    found.append(os.path.join(root, f))
    acc = [p for p in found if os.path.basename(os.path.dirname(os.path.dirname(p))) != "SavedVariables"
           and len(os.path.relpath(p, wtf).split(os.sep)) == 3]
    chars = [p for p in found if len(os.path.relpath(p, wtf).split(os.sep)) == 5]
    out = acc
    if chars:
        out.append(max(chars, key=os.path.getmtime))
    return out


def saved_parts(saved):
    """Each SavedVariables table's size and its biggest keys, in a Lua of its own (nothing else holds them there)."""
    if not saved:
        return []
    side = Env()
    side.g.BENCH_CLOCK = lambda: time.perf_counter() * 1000
    side.lua.execute(EXTRA)
    out = []
    for p in saved:
        side.g.loadstring(open(p, encoding="utf-8-sig", errors="replace").read())()
        for g in re.findall(r"^(\w+) = ", open(p, encoding="utf-8-sig", errors="replace").read(), re.M):
            keys, total = side.g.BENCH_SIZE_KEYS(g, 8)
            out.append({"global": g, "file": os.path.basename(os.path.dirname(os.path.dirname(p))), "kb": total,
                        "keys": [{"key": keys[i].key, "kb": keys[i].kb} for i in range(1, len(keys) + 1)]})
    return out


BASELINE = os.path.join(ROOT, "tools", "bench_baseline.json")


def client_texts(lua):
    """The client's own texts that the tooltip panels read as they load (tests/pretty)."""
    with open(os.path.join(ROOT, "tests", "pretty", "strings", "enUS.lua"), encoding="utf-8") as fh:
        lua.eval("function(s) for k, v in pairs(loadstring(s)()) do if _G[k] == nil then _G[k] = v end end end")(fh.read())


def count():
    """What each addon costs, in numbers that are the same on every run and machine (time is not): the source size, the memory
    its files keep and the Lua instructions (thousands) they run; the same for the login and the hot functions. No SavedVariables."""
    env = Env()
    lua = env.lua
    env.g.BENCH_CLOCK = lambda: 0
    lua.execute(EXTRA)
    client_texts(lua)
    lua.execute("BENCH_N = 0; debug.sethook(function() BENCH_N = BENCH_N + 1 end, '', 1000)")
    g = lua.globals()
    kb = lua.eval("function() collectgarbage('collect'); collectgarbage('collect'); return collectgarbage('count') end")
    loader = lua.eval("function(src, chunk, addon, ns) local fn = loadstring(src, chunk); if fn then pcall(fn, addon, ns) end end")
    out = {}

    def step(name, src_kb, fn):
        k0, n0 = kb(), g.BENCH_N
        fn()
        n = g.BENCH_N - n0
        out[name] = {"src_kb": round(src_kb), "kept_kb": round(kb() - k0), "kinstr": n}

    handlers = lua.table()
    _, load = allow_on_demand(lua, lambda a, r, t: loader(t, "@" + a + "/" + r, a, lua.table()))
    for addon in addon_order():
        ns = env.flt if addon == "Essential" else lua.table()
        src = addon_sources(addon)
        step(addon, sum(len(t.encode()) for _, t in src) / 1024,
             lambda: [loader(t, "@" + addon + "/" + r, addon, ns) for r, t in src] and None)
        step("login: ADDON_LOADED " + addon, 0, lambda: g.BENCH_FIRE(handlers, "ADDON_LOADED", addon))
    step("login: PLAYER_LOGIN", 0, lambda: g.BENCH_FIRE(handlers, "PLAYER_LOGIN"))
    step("login: PLAYER_ENTERING_WORLD", 0, lambda: g.BENCH_FIRE(handlers, "PLAYER_ENTERING_WORLD", True, False))
    step("login: timers", 0, lambda: g.BENCH_TIMERS_RUN(handlers, 5))
    for addon in on_demand():  # (each before the hot functions: those would load them inside their own numbers)
        step(addon, sum(len(t.encode()) for _, t in addon_sources(addon)) / 1024, lambda: load(addon) and None)
    cases = env.g.loadstring("local FLT = ...\n" + open(CASES, encoding="utf-8-sig").read(), "@bench_cases.lua")(env.flt)
    for i in range(1, len(cases) + 1):
        c = cases[i]
        if c.setup:
            c.setup()
        step("case: " + c.name, 0, c.run)
    return out


# a rise counts when it is over 5 % and over this much
SMALL = {"src_kb": 50, "kept_kb": 100, "kinstr": 100}


def worse(old, new):
    """What costs more than in the baseline: lines to print (empty = fine)."""
    out = []
    for name, n in new.items():
        o = old.get(name, {"src_kb": 0, "kept_kb": 0, "kinstr": 0})
        for k, small in SMALL.items():
            if n[k] > o[k] * 1.05 and n[k] - o[k] > small:
                out.append(f"{name}: {k} {o[k]} -> {n[k]}" + ("" if name in old else " (new)"))
    return out


def load_baseline():
    return json.load(open(BASELINE, encoding="utf-8")) if os.path.exists(BASELINE) else []


def measure(top=25, saved=()):
    env = Env()
    lua = env.lua
    env.g.BENCH_CLOCK = lambda: time.perf_counter() * 1000  # ms, fine-grained (os.clock is 1 ms on Windows)
    lua.execute(EXTRA)
    client_texts(lua)
    kb = lua.eval("function() collectgarbage('collect'); collectgarbage('collect'); return collectgarbage('count') end")
    start_kb = kb()
    loader = lua.eval("""function(src, chunk, addon, ns)
      local fn, err = loadstring(src, chunk)
      if not fn then return false, err end
      local ok, e = pcall(fn, addon, ns)
      return ok, e
    end""")
    handlers = lua.table()
    files, addons, phases, sv = [], {}, [], []

    def run_later(addon, rel, src):
        total = addons.setdefault(addon, {"kb": 0.0, "ms": 0.0, "files": 0, "partial": 0, "later": True})
        before, t0 = kb(), time.perf_counter()
        ok, err = loader(src, "@" + addon + "/" + rel, addon, lua.table())
        ms = (time.perf_counter() - t0) * 1000
        used = kb() - before
        files.append({"addon": addon, "file": rel, "kb": used, "ms": ms, "src_kb": len(src.encode()) / 1024,
                      "ok": bool(ok), "err": None if ok else str(err)[:160]})
        total["kb"] += used
        total["ms"] += ms
        total["files"] += 1
        total["partial"] += 0 if ok else 1

    at_login, load = allow_on_demand(lua, run_later)
    for addon in addon_order():
        d = os.path.join(ADDONS, addon)
        ns = env.flt if addon == "Essential" else lua.table()
        total = {"kb": 0.0, "ms": 0.0, "files": 0, "partial": 0}
        for rel in toc_files(d):
            path = os.path.join(d, rel)
            if not path.endswith(".lua") or not os.path.exists(path):
                continue
            src = open(path, encoding="utf-8-sig").read()
            before = kb()
            t0 = time.perf_counter()
            ok, err = loader(src, "@" + addon + "/" + rel, addon, ns)
            ms = (time.perf_counter() - t0) * 1000
            used = kb() - before
            files.append({"addon": addon, "file": rel, "kb": used, "ms": ms, "src_kb": len(src.encode()) / 1024,
                          "ok": bool(ok), "err": None if ok else str(err)[:160]})
            total["kb"] += used
            total["ms"] += ms
            total["files"] += 1
            total["partial"] += 0 if ok else 1
        addons[addon] = total
        if addon == "Essential" and saved:
            # the game reads the SavedVariables after the addon's files, before its ADDON_LOADED
            for p in saved:
                before = kb()
                ok, err = loader(open(p, encoding="utf-8-sig", errors="replace").read(), "@" + os.path.basename(p), addon, ns)
                sv.append({"file": p, "kb": kb() - before, "ok": bool(ok), "err": None if ok else str(err)[:160]})
        before = kb()
        lua.globals().BENCH_FIRE(handlers, "ADDON_LOADED", addon)
        phases.append({"phase": "ADDON_LOADED " + addon, "kb": kb() - before})
    sv_parts = saved_parts(saved)
    for ev, args in (("PLAYER_LOGIN", ()), ("PLAYER_ENTERING_WORLD", (True, False))):
        before = kb()
        lua.globals().BENCH_FIRE(handlers, ev, *args)
        phases.append({"phase": ev, "kb": kb() - before})
    before = kb()
    ran = lua.globals().BENCH_TIMERS_RUN(handlers, 5)
    phases.append({"phase": f"timers ({ran} run)", "kb": kb() - before})
    hs = []
    for k in handlers.keys():
        h = handlers[k]
        hs.append({"source": k, "kb": h.kb, "ms": h.ms, "n": h.n, "errors": h.errors, "err": h.err})
    total_kb, read = kb() - start_kb, list(at_login)
    for addon in on_demand():
        load(addon)
    cases = run_cases(env) if os.path.exists(CASES) else []
    return {"start_kb": start_kb, "total_kb": total_kb, "read_at_login": read, "addons": addons, "files": files, "cases": cases,
            "saved": sv, "saved_parts": sv_parts, "phases": phases, "handlers": hs}


def run_cases(env):
    """tools/bench_cases.lua returns { {name=, setup=fn?, run=fn, n=?}, ... }; each run is timed n times (median)."""
    src = open(CASES, encoding="utf-8-sig").read()
    fn = env.g.loadstring("local FLT = ...\n" + src, "@bench_cases.lua")
    if isinstance(fn, tuple):
        return [{"name": "bench_cases.lua", "err": str(fn[1])}]
    cases = fn(env.flt)
    timer = env.lua.eval("""function(c)
      local ok, err = true, nil
      if c.setup then ok, err = pcall(c.setup) end
      if not ok then return nil, nil, tostring(err) end
      local n, times = c.n or 5, {}
      collectgarbage('collect')
      local kb0 = collectgarbage('count')
      for i = 1, n do
        local t0 = BENCH_CLOCK()
        local ok2, e2 = pcall(c.run)
        if not ok2 then return nil, nil, tostring(e2) end
        times[i] = BENCH_CLOCK() - t0
      end
      local garbage = (collectgarbage('count') - kb0) / n
      table.sort(times)
      return times[math.ceil(n / 2)], garbage, nil
    end""")
    out = []
    for i in range(1, len(cases) + 1):
        c = cases[i]
        ms, garbage, err = timer(c)
        out.append({"name": c.name, "ms": ms, "garbage_kb": garbage, "budget_ms": c.budget_ms, "err": err})
    return out


def report(r, top):
    print("Memory to load the files (full GC), per addon; 'on demand' ones are not read at the login:")
    for name, a in sorted(r["addons"].items(), key=lambda kv: -kv[1]["kb"]):
        part = f"  ({a['partial']} partial)" if a["partial"] else ""
        part += "  on demand" + (", read at the login" if name in r["read_at_login"] else "") if a.get("later") else ""
        print(f"  {name:24} {a['kb'] / 1024:8.2f} MB  {a['ms']:8.1f} ms  {a['files']:3d} files{part}")
    print(f"  {'all, after login':24} {r['total_kb'] / 1024:8.2f} MB  (files + SavedVariables + login)")
    if r.get("saved"):
        print("\nSavedVariables (read before Essential's ADDON_LOADED; the game counts them as Essential's memory):")
        for s in r["saved"]:
            flag = "" if s["ok"] else "  error: " + (s["err"] or "")[:80]
            print(f"  {s['kb'] / 1024:7.2f} MB  {s['file']}{flag}")
        for p in sorted(r["saved_parts"], key=lambda p: -p["kb"]):
            if p["kb"] < 50:
                continue
            keys = ", ".join(f"{k['key']} {k['kb'] / 1024:.2f}" for k in p["keys"][:6] if k["kb"] >= 20)
            print(f"    {p['global']:24} {p['kb'] / 1024:7.2f} MB   {keys}   ({p['file']})")
    if r.get("phases"):
        print("\nLogin, step by step (memory kept after each):")
        for p in r["phases"]:
            if abs(p["kb"]) >= 50:
                print(f"  {p['kb'] / 1024:7.2f} MB  {p['phase']}")
        print("\nEvent handlers and timers by file (memory kept, time, calls, errors in the mock game):")
        for h in sorted(r["handlers"], key=lambda h: -h["kb"])[:top]:
            e = f"  {h['errors']} err: {(h['err'] or '')[:70]}" if h["errors"] else ""
            print(f"  {h['kb'] / 1024:7.2f} MB  {h['ms']:7.1f} ms  {h['n']:4d}x  {h['source']}{e}")
    print(f"\nHeaviest files (kept memory; source size for comparison):")
    for f in sorted(r["files"], key=lambda f: -f["kb"])[:top]:
        flag = "" if f["ok"] else "  partial: " + (f["err"] or "")[:80]
        print(f"  {f['kb'] / 1024:7.2f} MB  {f['src_kb'] / 1024:6.2f} MB src  {f['ms']:7.1f} ms  {f['addon']}/{f['file']}{flag}")
    if r["cases"]:
        print("\nHot functions (median of n runs; garbage = KB made per run):")
        for c in r["cases"]:
            if c["err"]:
                print(f"  {c['name']:40} error: {c['err'][:100]}")
                continue
            over = "  OVER BUDGET" if c["budget_ms"] and c["ms"] > c["budget_ms"] else ""
            b = f" / {c['budget_ms']} ms" if c["budget_ms"] else ""
            print(f"  {c['name']:40} {c['ms']:8.2f} ms{b}  {c['garbage_kb']:8.1f} KB{over}")


def check(r):
    budget = json.load(open(BUDGET, encoding="utf-8")) if os.path.exists(BUDGET) else {}
    bad = []
    for name, mb in budget.get("addon_mb", {}).items():
        a = r["addons"].get(name)
        if a and a["kb"] / 1024 > mb:
            bad.append(f"{name}: {a['kb'] / 1024:.1f} MB > {mb} MB")
    for c in r["cases"]:
        if c["err"]:
            bad.append(f"{c['name']}: {c['err'][:100]}")
        elif c["budget_ms"] and c["ms"] > c["budget_ms"]:
            bad.append(f"{c['name']}: {c['ms']:.1f} ms > {c['budget_ms']} ms")
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--top", type=int, default=25)
    ap.add_argument("--json")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--wtf", default=DEFAULT_WTF, help="the WTF/Account folder (your SavedVariables); --wtf '' for none")
    ap.add_argument("--compare", action="store_true", help="against tools/bench_baseline.json; exit 1 when something costs more")
    ap.add_argument("--save", metavar="NOTE", help="add the numbers of now to the baseline, with the reason")
    a = ap.parse_args()
    if a.compare or a.save:
        base, now = load_baseline(), count()
        bad = worse(base[-1]["numbers"], now) if base else []
        for b in bad:
            print("MORE:", b)
        for e in base[-8:] + [{"date": "now", "note": "", "numbers": now}]:
            t = {k: sum(v[k] for v in e["numbers"].values()) for k in SMALL}
            print(f"  {e['date']:10}  source {t['src_kb'] / 1024:6.1f} MB  kept {t['kept_kb'] / 1024:6.1f} MB  "
                  f"{t['kinstr'] / 1000:7.1f} M instructions  {e['note']}")
        if a.save:
            base.append({"date": time.strftime("%Y-%m-%d"), "note": a.save, "numbers": now})
            json.dump(base, open(BASELINE, "w", encoding="utf-8", newline="\n"), indent=1)
            print("saved to", os.path.relpath(BASELINE, ROOT))
            return
        sys.exit(1 if bad else 0)
    r = measure(a.top, find_saved(a.wtf))
    report(r, a.top)
    if a.json:
        json.dump(r, open(a.json, "w"), indent=1)
    if a.check:
        bad = check(r)
        for b in bad:
            print("OVER:", b)
        sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
