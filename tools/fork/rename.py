"""Turn a pristine OneForAll folder into the Essential fork, in place.

Mechanical and idempotent, so every upstream drop gets the same treatment and merges into
`main` without conflicts on these lines. Usage: python -I rename.py <addon folder>
"""
import os
import re
import sys

OLD, NEW = "OneForAll", "Essential"

# (pattern, replacement) applied to every .lua/.xml/.toc file
SUBS = [
    (re.compile(r"(Interface\\{1,2}AddOns\\{1,2})OneForAll(\\{1,2})"), r"\g<1>Essential\g<2>"),
    (re.compile(r'GetAddOnMetadata\("OneForAll"'), 'GetAddOnMetadata("Essential"'),
    (re.compile(r'GetAddOnCPUUsage\("OneForAll"\)'), 'GetAddOnCPUUsage("Essential")'),
    (re.compile(r'FLT\.DISPLAY_NAME = FLT\.DISPLAY_NAME or "OneForAll"'), 'FLT.DISPLAY_NAME = FLT.DISPLAY_NAME or "Essential"'),
    # the auction house tab's label (its ID "OneForAll" stays)
    (re.compile(r'lib:CreateTab\("OneForAll", content, "OFA", "OneForAll"\)'), 'lib:CreateTab("OneForAll", content, "Essential", "Essential")'),
    (re.compile(r'tab:SetText\("OFA"\)'), 'tab:SetText("Essential")'),
]

TOC_EXTRA = "Ess\\Ess.xml"

# Shown texts: a "..." literal with a space in it is text, not an ID. The whole word only, so
# OneForAllDB, OneForAllCharDB, frame names and message prefixes keep working.
STRING = re.compile(r'"(?:[^"\\\n]|\\.)*"')
# whole word, or right after a colour code ("|cff33ccffOneForAll|r")
WORDS = re.compile(r"(?:(?<=\|c[0-9a-fA-F]{8})|(?<![A-Za-z0-9_]))(?:OneForAll|OFA)(?![A-Za-z0-9_])")


def rename_texts(src):
    return STRING.sub(lambda m: WORDS.sub("Essential", m.group(0)) if " " in m.group(0) else m.group(0), src)


def rewrite(path):
    with open(path, encoding="utf-8", newline="") as fh:
        src = fh.read()
    out = src
    for pat, rep in SUBS:
        out = pat.sub(rep, out)
    if path.endswith(".lua"):
        out = rename_texts(out)
    if out != src:
        with open(path, "w", encoding="utf-8", newline="") as fh:
            fh.write(out)
        return True
    return False


def fix_toc(folder):
    old = os.path.join(folder, OLD + ".toc")
    new = os.path.join(folder, NEW + ".toc")
    if os.path.exists(old):
        os.replace(old, new)
    with open(new, encoding="utf-8", newline="") as fh:
        toc = fh.read()
    nl = "\r\n" if "\r\n" in toc else "\n"
    toc = re.sub(r"^## Title: .*$", "## Title: |cff66ccffEssential|r", toc, count=1, flags=re.M)
    if "Private fork of OneForAll" not in toc:
        toc = re.sub(r"^## Notes: (.*)$", r"## Notes: Private fork of OneForAll (GPL-3). \1", toc, count=1, flags=re.M)
    if "## Group:" not in toc:
        toc = toc.replace("## Interface:", "## Group: Essential" + nl + "## Interface:", 1)
    if TOC_EXTRA not in toc:
        toc = toc.rstrip("\r\n") + nl + TOC_EXTRA + nl
    with open(new, "w", encoding="utf-8", newline="") as fh:
        fh.write(toc)


def main(folder):
    changed = 0
    for root, _dirs, files in os.walk(folder):
        if os.sep + "Ess" in root[len(folder):]:
            continue  # our own code
        for f in files:
            if f.endswith((".lua", ".xml", ".toc")):
                changed += rewrite(os.path.join(root, f))
    fix_toc(folder)
    print(f"rename: {changed} files rewritten")


if __name__ == "__main__":
    main(os.path.abspath(sys.argv[1]))
