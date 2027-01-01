"""Install the Essential suite into the WoW Forever AddOns folder.

- addons/Essential  -> AddOns/Essential (clean replace)
- addons/Essential_<Module> -> AddOns/Essential_<Module> (clean replace; the modules the player turns on and off in game,
  Settings > Modules - deploy never turns one off, and turns one on only when AddOns.txt does not name it yet)
- modules/<Name>    -> AddOns/<Name>, TOC patched: "## Group: Essential" + title prefix
- Retired folders (OneForAll, GatherMate2Storage_*, the addons Essential replaced, and modules it dropped) are MOVED to
  Interface/AddOns_retired/<timestamp>/ (WoW does not scan it; move back to undo).
- WTF AddOns.txt: Essential enabled, unused EllesmereUI modules disabled (ADDONS_TXT).
- WTF SavedVariables: OneForAll.lua copied to Essential.lua (once), so settings carry over.
  Saved data of replaced addons (IMPORTS) is appended to Essential.lua once under Essential's names.
  LFG Forever is its own addon again (2026-12-22): the data Essential kept for it goes back to LFGForever.lua (hand_back_lfg).

Usage: python -I tools/deploy.py [--wow "<_forever_ dir>"] [--dry-run]
"""
import argparse
import datetime
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_WOW = r"C:\Program Files (x86)\World of Warcraft\_forever_"
GROUP = "Essential"
RETIRE = ["OneForAll", "GatherMate2Storage_Dragonflight", "GatherMate2Storage_Midnight",
          "GatherMate2Storage_TheWarWithin", "QuestieDB", "DungeonJourney", "Curator",
          # replaced by Essential (Auction tab, loot sparkles) or dropped (2026-12-16)
          "Auctionator", "Decursive", "ForeverLootSparkles",
          "ForeverLootSparkles_Coloring", "ItemTooltipProfessionIcons",
          # the Group finder module (LFG Forever ported in) is gone: install LFG Forever itself (2026-12-22)
          "Essential_GroupFinder",
          "Essential_NextSteps",  # removed (2026-12-23)
          # replaced by Essential's fishing and gathering pins, their data imported (2026-12-23); while loaded they switch ours off
          "ForeverFishing", "GatherMate2",
          # the Revenge Book: replaced by Essential's PvP tab, its data taken over (2026-12-25)
          "DeathNote"]
# (merge plan v3: EllesmereUIQoL on again until Essential has its loot roll window / combat alert; unused Ellesmere modules off)
ADDONS_TXT = {"EllesmereUIQoL": "enabled", "EllesmereUIAuraBuffReminders": "disabled", "EllesmereUIDataBars": "disabled",
              "EllesmereUIQuickdraw": "disabled", "EllesmereUIGroupFinder": "disabled", "Essential": "enabled"}
# on when AddOns.txt has no line for them yet (a new install); after that the player's choice (Settings > Modules) stays
DEFAULT_ON = ["LayerSwap"]


def module_folders():
    """addons/Essential_<Module> folders (each its own addon)."""
    base = os.path.join(ROOT, "addons")
    return sorted(n for n in os.listdir(base) if n.startswith("Essential_") and os.path.isdir(os.path.join(base, n)))


def patch_toc(text, title_prefix="Essential: "):
    nl = "\r\n" if "\r\n" in text else "\n"
    if re.search(r"^## Group:.*$", text, flags=re.M):
        text = re.sub(r"^## Group:.*$", "## Group: " + GROUP, text, flags=re.M)
    else:
        text = re.sub(r"^(## Interface:)", "## Group: " + GROUP + nl + r"\1", text, count=1, flags=re.M)
    if title_prefix not in text:
        text = re.sub(r"^## Title: ?(.*)$", lambda m: "## Title: " + title_prefix + m.group(1), text, count=1, flags=re.M)
    return text


def build_id():
    """The installed commit ("4fbf960", with "+" for changes not committed): the logins in the game are compared by it."""
    def git(*a):
        try:
            return subprocess.run(["git", "-C", ROOT, *a], capture_output=True, text=True).stdout.strip()
        except OSError:
            return ""
    h = git("rev-parse", "--short", "HEAD")
    return (h + ("+" if git("status", "--porcelain", "--", "addons", "modules") else "")) if h else "?"


def stamp_version(folder, build):
    """The tocs say "## Version: @project-version@" for the CurseForge packager (.pkgmeta); an install from here gets the build."""
    for f in os.listdir(folder):
        if f.endswith(".toc"):
            p = os.path.join(folder, f)
            with open(p, encoding="utf-8-sig", newline="") as fh:
                t = fh.read()
            if "@project-version@" in t:
                with open(p, "w", encoding="utf-8", newline="") as fh:
                    fh.write(t.replace("@project-version@", build))


def stamp_build(toc, build):
    with open(toc, encoding="utf-8-sig", newline="") as fh:
        t = fh.read()
    nl = "\r\n" if "\r\n" in t else "\n"
    t = re.sub(r"^(## Version:[^\r\n]*)", lambda m: m.group(1) + nl + "## X-Build: " + build, t, count=1, flags=re.M)
    with open(toc, "w", encoding="utf-8", newline="") as fh:
        fh.write(t)


def wow_running():
    try:
        out = subprocess.run(["tasklist"], capture_output=True, text=True).stdout.lower()
    except OSError:
        return False
    return "wow.exe" in out


def is_game(wow):
    """A folder the running game may belong to: the usual one, or any with a game exe (only a test's fake one has none)."""
    same = os.path.normcase(os.path.realpath(wow)) == os.path.normcase(os.path.realpath(DEFAULT_WOW))
    return same or os.path.exists(os.path.join(wow, "Wow.exe"))


def copy_tree(src, dst, dry):
    if dry:
        print(f"  would copy {src} -> {dst}")
        return
    if os.path.exists(dst):
        shutil.rmtree(dst)
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "tests"))


def set_addons_txt(wtf, dry):
    for root, _d, files in os.walk(os.path.join(wtf, "Account")):
        if "AddOns.txt" not in files:
            continue
        path = os.path.join(root, "AddOns.txt")
        with open(path, encoding="utf-8") as fh:
            lines = fh.read().splitlines()
        seen = set()
        for i, line in enumerate(lines):
            name = line.split(":", 1)[0].strip()
            if name in ADDONS_TXT:
                lines[i] = f"{name}: {ADDONS_TXT[name]}"
                seen.add(name)
        lines += [f"{n}: {s}" for n, s in ADDONS_TXT.items() if n not in seen]
        named = {line.split(":", 1)[0].strip() for line in lines}
        new_on = [n for n in DEFAULT_ON + module_folders() if n not in named]
        lines += [f"{n}: enabled" for n in new_on]
        print(f"  AddOns.txt {os.path.relpath(path, wtf)}: {ADDONS_TXT}" + (f", new modules on: {new_on}" if new_on else ""))
        if not dry:
            with open(path, "w", encoding="utf-8", newline="\r\n") as fh:
                fh.write("\n".join(lines) + "\n")


def migrate_saved_variables(wtf, dry):
    """WoW names SavedVariables files after the addon folder: copy OneForAll.lua -> Essential.lua once."""
    copied = 0
    for root, _d, files in os.walk(os.path.join(wtf, "Account")):
        if os.path.basename(root) != "SavedVariables" or "OneForAll.lua" not in files:
            continue
        dst = os.path.join(root, "Essential.lua")
        if os.path.exists(dst):
            continue
        print(f"  saved settings {os.path.relpath(root, wtf)}: OneForAll.lua -> Essential.lua")
        if not dry:
            shutil.copy2(os.path.join(root, "OneForAll.lua"), dst)
        copied += 1
    return copied


# (saved file of a replaced addon, its variable, the name it gets in Essential.lua, names that mean "already imported")
IMPORTS = [
    ("ForeverLootSparkles_Coloring.lua", "ForeverLootSparklesColoringDB", "EssSparklesDB", ("EssSparklesDB",)),
]

# a top-level variable of a SavedVariables file: from its "Name = " line to the next one
TOP = re.compile(r"^[A-Za-z_]\w* = ", re.M)


def sv_blocks(text):
    """{ name: its whole block } of a SavedVariables file, in file order."""
    starts = [m.start() for m in TOP.finditer(text)] + [len(text)]
    return {text[a:b].split(" = ", 1)[0]: text[a:b] for a, b in zip(starts, starts[1:])}


def hand_back_lfg(wtf, dry, stamp):
    """LFG Forever is its own addon again (2026-12-22): the data Essential kept for it (LFGForeverDB, LFGForeverCharDB in
    Essential.lua) becomes LFGForever.lua again (an older LFGForever.lua is kept as .bak-<stamp>)."""
    done = 0
    for root, _d, files in os.walk(os.path.join(wtf, "Account")):
        if os.path.basename(root) != "SavedVariables" or "Essential.lua" not in files:
            continue
        path = os.path.join(root, "Essential.lua")
        with open(path, encoding="utf-8", newline="") as fh:
            text = fh.read()
        blocks = sv_blocks(text)
        mine = [blocks[n] for n in ("LFGForeverDB", "LFGForeverCharDB") if n in blocks]
        if not mine:
            continue
        print(f"  hand back {os.path.relpath(root, wtf)}: LFG Forever's data -> LFGForever.lua")
        done += 1
        if dry:
            continue
        dst = os.path.join(root, "LFGForever.lua")
        if os.path.exists(dst):
            shutil.copy2(dst, dst + ".bak-" + stamp)
        with open(dst, "w", encoding="utf-8", newline="") as fh:
            fh.write("".join(b if b.endswith("\n") else b + "\n" for b in mine))
        first = TOP.search(text)
        out = [text[:first.start()]]
        for name, b in blocks.items():
            if name not in ("LFGForeverDB", "LFGForeverCharDB"):
                out.append(b)
        with open(path, "w", encoding="utf-8", newline="") as fh:
            fh.write("".join(out))
    return done


def import_saved_data(wtf, dry):
    """Append saved data of replaced addons (account SavedVariables) to Essential.lua under Essential's names, once."""
    return sum(import_saved(wtf, dry, *imp) for imp in IMPORTS)


def import_saved(wtf, dry, src_file, src_var, dst_var, done_vars):
    done = 0
    for root, _d, files in os.walk(os.path.join(wtf, "Account")):
        if os.path.basename(root) != "SavedVariables" or src_file not in files:
            continue
        dst = os.path.join(root, "Essential.lua")
        old = ""
        if os.path.exists(dst):
            with open(dst, encoding="utf-8", newline="") as fh:
                old = fh.read()
        # already appended (waiting for the next login) or already converted in game
        if re.search(r"^(%s) = \{" % "|".join(done_vars), old, flags=re.M):
            continue
        with open(os.path.join(root, src_file), encoding="utf-8", newline="") as fh:
            src = fh.read()
        new, n = re.subn(r"^%s = " % src_var, dst_var + " = ", src, count=1, flags=re.M)
        if n != 1:
            print(f"  skip import {os.path.relpath(root, wtf)}: no {src_var} in {src_file}")
            continue
        print(f"  import {os.path.relpath(root, wtf)}: {src_file} -> Essential.lua ({dst_var})")
        if not dry:
            nl = "\r\n" if "\r\n" in (old or new) else "\n"
            sep = nl if old and not old.endswith("\n") else ""
            with open(dst, "w", encoding="utf-8", newline="") as fh:
                fh.write(old + sep + new)
        done += 1
    return done


def toc_files_of(folder):
    """The files a folder's .toc lists (what a /reload can not add: new ones need the game restarted)."""
    out = set()
    if not os.path.isdir(folder):
        return None
    for f in os.listdir(folder):
        if f.endswith(".toc"):
            with open(os.path.join(folder, f), encoding="utf-8-sig") as fh:
                out |= {ln.strip() for ln in fh if ln.strip() and not ln.startswith("#")}
    return out


def live(args):
    """2026-12-31, user: "cant you prepare it as a mod so only reload is needed?" - the code of Essential and its modules while the
    game runs (it reads them again on /reload); AddOns.txt and SavedVariables are left alone (the game rewrites them on exit).
    A new addon folder or a new file in a .toc is only seen after a restart: said at the end."""
    addons = os.path.join(args.wow, "Interface", "AddOns")
    if not os.path.isdir(addons):
        sys.exit(f"not found: {addons}")
    restart = []
    for name in ["Essential"] + module_folders():
        src, dst = os.path.join(ROOT, "addons", name), os.path.join(addons, name)
        before, after = toc_files_of(dst), toc_files_of(src)
        if before is None:
            restart.append(f"{name} (new addon)")
        elif after - before:
            restart.append(f"{name} (new files: {', '.join(sorted(after - before))})")
        print(f"install {name}")
        copy_tree(src, dst, args.dry_run)
        if not args.dry_run:
            stamp_version(dst, build_id())
    if not args.dry_run:
        stamp_build(os.path.join(addons, "Essential", "Essential.toc"), build_id())
    if restart:
        print("RESTART WoW (a /reload does not see these):", "; ".join(restart))
    else:
        print("done: type /reload in game.")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wow", default=DEFAULT_WOW)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--live", action="store_true", help="only the addon code, allowed while WoW runs: /reload in game loads it")
    args = ap.parse_args()
    if args.live:
        return live(args)
    if not args.dry_run and is_game(args.wow) and wow_running():
        sys.exit("WoW is running: close it first (it rewrites AddOns.txt and SavedVariables on exit).")
    addons = os.path.join(args.wow, "Interface", "AddOns")
    if not os.path.isdir(addons):
        sys.exit(f"not found: {addons}")

    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    retired = os.path.join(args.wow, "Interface", "AddOns_retired", stamp)
    for name in RETIRE:
        src = os.path.join(addons, name)
        if os.path.isdir(src):
            print(f"retire {name} -> {retired}")
            if not args.dry_run:
                os.makedirs(retired, exist_ok=True)
                shutil.move(src, os.path.join(retired, name))

    print("install Essential")
    copy_tree(os.path.join(ROOT, "addons", "Essential"), os.path.join(addons, "Essential"), args.dry_run)
    if not args.dry_run:
        stamp_version(os.path.join(addons, "Essential"), build_id())
        stamp_build(os.path.join(addons, "Essential", "Essential.toc"), build_id())
    for name in module_folders():
        print(f"install {name}")
        copy_tree(os.path.join(ROOT, "addons", name), os.path.join(addons, name), args.dry_run)
        if not args.dry_run:
            stamp_version(os.path.join(addons, name), build_id())

    mods = os.path.join(ROOT, "modules")
    for name in sorted(os.listdir(mods)):
        src = os.path.join(mods, name)
        if not os.path.isdir(src):
            continue
        dst = os.path.join(addons, name)
        print(f"install module {name}")
        copy_tree(src, dst, args.dry_run)
        if args.dry_run:
            continue
        for f in os.listdir(dst):
            if f.endswith(".toc"):
                p = os.path.join(dst, f)
                with open(p, encoding="utf-8-sig", newline="") as fh:
                    t = fh.read()
                with open(p, "w", encoding="utf-8", newline="") as fh:
                    fh.write(patch_toc(t))

    migrate_saved_variables(os.path.join(args.wow, "WTF"), args.dry_run)
    hand_back_lfg(os.path.join(args.wow, "WTF"), args.dry_run, stamp)
    import_saved_data(os.path.join(args.wow, "WTF"), args.dry_run)
    set_addons_txt(os.path.join(args.wow, "WTF"), args.dry_run)
    print("done. In CurseForge: uninstall OneForAll so it is not reinstalled.")


if __name__ == "__main__":
    main()
