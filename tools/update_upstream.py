"""Bring a new OneForAll release into the Essential fork.

Usage: python -I tools/update_upstream.py <OneForAll folder or .zip>

1. On branch `upstream`: replace addons/Essential with the new release, apply tools/fork/rename.py, commit.
2. Back on `main`: merge `upstream`. Our code lives in addons/Essential/Ess (+ one hook line in UI/Dungeons.lua),
   so the merge is normally clean. On a conflict the script stops; fix it, then `git commit`.
Then run the tests (python -m unittest discover tests) and tools/deploy.py.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = os.path.join(ROOT, "addons", "Essential")


def git(*args, check=True):
    return subprocess.run(["git", "-c", "core.autocrlf=false", *args], cwd=ROOT, check=check,
                          capture_output=True, text=True)


def find_release(src, tmp):
    if zipfile.is_zipfile(src):
        with zipfile.ZipFile(src) as z:
            z.extractall(tmp)
        src = tmp
    for root, _d, files in os.walk(src):
        if "OneForAll.toc" in files:
            return root
    sys.exit("no OneForAll.toc found in " + src)


def main(src):
    if git("status", "--porcelain").stdout.strip():
        sys.exit("working tree not clean: commit or stash first")
    with tempfile.TemporaryDirectory() as tmp:
        release = find_release(os.path.abspath(src), tmp)
        with open(os.path.join(release, "OneForAll.toc"), encoding="utf-8") as fh:
            m = re.search(r"^## Version: (.+)$", fh.read(), flags=re.M)
        version = m.group(1).strip() if m else "?"
        # tools/ only exists on main: keep a copy of the rename script outside the work tree
        renamer = os.path.join(tmp, "rename.py")
        shutil.copy2(os.path.join(ROOT, "tools", "fork", "rename.py"), renamer)
        git("checkout", "-q", "upstream")
        try:
            shutil.rmtree(TARGET)
            shutil.copytree(release, TARGET)
            subprocess.run([sys.executable, "-I", renamer, TARGET], check=True)
            git("add", "-A", "addons/Essential")
            git("commit", "-q", "-m", f"upstream: OneForAll {version} (renamed)", check=False)
        except BaseException:
            # started from a clean tree: drop the half-done copy on the upstream branch
            git("reset", "-q", "--hard")
            git("clean", "-fdq", "addons/Essential")
            raise
        finally:
            git("checkout", "-q", "main")
    r = git("merge", "--no-edit", "upstream", check=False)
    print(r.stdout + r.stderr)
    if r.returncode != 0:
        sys.exit("merge conflict: resolve the files git lists, then `git commit`. Our code is only in Ess/ "
                 "and the FLT.Ess.OnDungeonQuest line in UI/Dungeons.lua.")
    print(f"merged OneForAll {version}. Next: python -m unittest discover tests; python -I tools/deploy.py")


if __name__ == "__main__":
    main(sys.argv[1])
