"""The CurseForge zip, built here: dist/Essential-<version>.zip with the same rules as the packager (.pkgmeta).

Only git-tracked files go in. Each "move-folders" entry becomes a top folder of the zip; "ignore" paths are left out;
"@project-version@" in the .toc files becomes `git describe --tags --always`.
    python -I tools/package.py            -> prints the zip's path
"""
import fnmatch
import os
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def git(*a):
    return subprocess.run(["git", "-C", ROOT, *a], capture_output=True, text=True, check=True).stdout


def read_pkgmeta(path):
    """package-as, move-folders {source: target} and ignore [paths] - the part of the packager's YAML this repo uses."""
    meta, section = {"move-folders": {}, "ignore": []}, None
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.split("#", 1)[0].rstrip()
            if not line:
                continue
            if not line.startswith(" "):
                key, _, val = line.partition(":")
                section = key.strip()
                if val.strip():
                    meta[section] = val.strip()
            elif section == "move-folders":
                src, _, dst = line.strip().partition(":")
                meta["move-folders"][src.strip()] = dst.strip()
            elif section == "ignore":
                meta["ignore"].append(line.strip().lstrip("-").strip())
    return meta


def build(out_dir=None, version=None):
    meta = read_pkgmeta(os.path.join(ROOT, ".pkgmeta"))
    version = version or git("describe", "--tags", "--always").strip()
    prefix = meta["package-as"] + "/"
    moves = {src[len(prefix):] + "/": dst for src, dst in meta["move-folders"].items()}
    out_dir = out_dir or os.path.join(ROOT, "dist")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, f"{meta['package-as']}-{version}.zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for rel in git("ls-files", "-z").split("\0"):
            if not rel or any(rel == i or rel.startswith(i + "/") or fnmatch.fnmatch(rel, i) for i in meta["ignore"]):
                continue
            src = next((s for s in moves if rel.startswith(s)), None)
            if src is None:
                continue  # (not in a moved folder: the repo's own files)
            name = moves[src] + "/" + rel[len(src):]
            with open(os.path.join(ROOT, rel), "rb") as fh:
                data = fh.read()
            if rel.endswith(".toc"):
                data = data.replace(b"@project-version@", version.encode())
            z.writestr(name, data)
    return out


if __name__ == "__main__":
    print(build(version=sys.argv[1] if len(sys.argv) > 1 else None))
