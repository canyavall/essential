"""Dungeon maps from the game client's own files (2026-12-31, user: Tarolg's All-Rights-Reserved map data out of the package;
"if data comes from them, let's pick it from public sources").

Reads the WoW Forever client's files through wago.tools (public DB2 tables and CASC file downloads, build BUILD):
  Map.WdtFileDataID -> the map's WDT: MAID (per map square: its ADT files and minimap picture) and, for a map that is one WMO, MODF
  the ADT obj0 files: MODF (where each WMO stands: position, turn, scale)
  each WMO root: MOHD.wmoID and MOGI (every room group's bounding box)
  WMOMinimapTexture (WMOID, group, block x / y -> the room picture's FileDataID); the picture's size from its BLP header
A room picture covers 2 pixels per yard from the corner of its group's bounding box (block x / y: 128 yards further); turned and
moved by the WMO's placement it gives our canvas yards (u = placement x, v = placement z; a WDT placement is 32 map squares off).
The heights of a room are its group's lowest / highest point. Checked against every map in Data/DungeonMaps.lua: same positions
(within 0.1 yard), sizes, turns and heights.

Usage: python tools/dungeon-maps/client_maps.py   (needs Pillow)
  writes the rooms, outdoor squares, bounds and masks of the REBUILD maps, and the room heights (tiles fields 8 / 9) of every map,
  into addons/Essential/Data/DungeonMaps.lua and addons/Essential/Assets/Maps/<map>_mask.tga. Downloads are cached in the system
  temp folder (essential-casc); wago.tools limits how fast one may ask, so the first run takes a while.
"""
import csv
import io
import math
import os
import re
import struct
import sys
import tempfile
import time
import urllib.error
import urllib.request

BUILD = "1.60.1.71619"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DATA = os.path.join(ROOT, "addons", "Essential", "Data", "DungeonMaps.lua")
MASKS = os.path.join(ROOT, "addons", "Essential", "Assets", "Maps")
CACHE = os.path.join(tempfile.gettempdir(), "essential-casc")
C = 17066.666  # 32 map squares of 533.33 yards
# maps whose rooms were taken from Forever Simple World Map 0.60.2 / 0.79.3: built here from the client instead
REBUILD = {48: "Blackfathom Deeps", 2970: "The Drowned City", 2974: "Blackmaw Hold", 2994: "Alcaz Prison",
           3001: "Shaper's Terrace", 3039: "Krol'dok Stronghold"}
PROP = 10  # a WMO placed this often is scenery (rocks, wrecks), not a room of the dungeon


def fetch(url, path):
    if not os.path.exists(path):
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        for k in range(10):
            try:
                data = urllib.request.urlopen(req, timeout=120).read()
                break
            except urllib.error.HTTPError as e:
                if e.code != 429:
                    raise
                time.sleep(5 * (k + 1))
        else:
            raise RuntimeError("wago.tools keeps saying: too many requests")
        with open(path, "wb") as fh:
            fh.write(data)
        time.sleep(0.6)
    with open(path, "rb") as fh:
        return fh.read()


def get(fdid):
    return fetch("https://wago.tools/api/casc/%d?version=%s" % (fdid, BUILD), os.path.join(CACHE, str(fdid)))


def table(name):
    raw = fetch("https://wago.tools/db2/%s/csv?build=%s" % (name, BUILD), os.path.join(CACHE, name + ".csv"))
    return list(csv.DictReader(io.StringIO(raw.decode("utf-8"))))


def chunks(b):
    i, out = 0, []
    while i + 8 <= len(b):
        n = struct.unpack_from("<I", b, i + 4)[0]
        out.append((b[i:i + 4][::-1].decode("latin1"), b[i + 8:i + 8 + n]))
        i += 8 + n
    return out


def maid(wdt):
    for tag, d in chunks(wdt):
        if tag == "MAID":
            return {i: struct.unpack_from("<8I", d, i * 32) for i in range(len(d) // 32) if any(struct.unpack_from("<8I", d, i * 32))}
    return {}


def modf(b, wdt=False):
    out = []
    for tag, d in chunks(b):
        if tag == "MODF":
            for i in range(len(d) // 64):
                nid, uid = struct.unpack_from("<2I", d, i * 64)
                pos = list(struct.unpack_from("<3f", d, i * 64 + 8))
                if wdt:
                    pos[0] += C; pos[2] += C
                out.append({"nid": nid, "uid": uid, "pos": pos, "roty": struct.unpack_from("<f", d, i * 64 + 24)[0],
                            "scale": struct.unpack_from("<H", d, i * 64 + 62)[0] / 1024})
    return out


def wmo_root(fdid):
    out = {"groups": []}
    for tag, d in chunks(get(fdid)):
        if tag == "MOHD":
            out["wmoID"] = struct.unpack_from("<I", d, 32)[0]
        elif tag == "MOGI":
            out["groups"] = [struct.unpack_from("<6f", d, i * 32 + 4) for i in range(len(d) // 32)]
            out["flags"] = [struct.unpack_from("<I", d, i * 32)[0] for i in range(len(d) // 32)]
    return out


def picture(fdid):
    """(width, height) in yards, or None for a missing or fully transparent picture."""
    b = get(fdid)
    if len(b) < 20:
        return None
    from PIL import Image
    im = Image.open(io.BytesIO(b)).convert("RGBA")
    if im.getchannel("A").getextrema()[1] <= 10:
        return None
    return im.width / 2, im.height / 2


class Client:
    def __init__(self):
        os.makedirs(CACHE, exist_ok=True)
        self.wdt = {int(r["ID"]): int(r["WdtFileDataID"]) for r in table("Map")}
        self.mmt = {}
        for r in table("WMOMinimapTexture"):
            self.mmt.setdefault(int(r["WMOID"]), []).append((int(r["GroupNum"]), int(r["BlockX"]), int(r["BlockY"]), int(r["FileDataID"])))

    def map(self, mapid, every=False):
        """(squares {cell: minimap FileDataID}, rooms [dict]); every: also the empty and outdated pictures"""
        wdt = get(self.wdt[mapid])
        cells = maid(wdt)
        placed = {e["uid"]: e for e in modf(wdt, True)}
        for v in cells.values():
            if v[1]:
                for e in modf(get(v[1])):
                    placed[e["uid"]] = e
        count = {}
        for e in placed.values():
            count[e["nid"]] = count.get(e["nid"], 0) + 1
        rooms = []
        for e in placed.values():
            root = wmo_root(e["nid"])
            for g, bx, by, fid in self.mmt.get(root.get("wmoID"), []):
                if g >= len(root["groups"]):
                    continue  # a row of an older version of the WMO
                x0, y0, z0, x1, y1, z1 = root["groups"][g]
                if not every and (bx * 128 >= x1 - x0 or by * 128 >= y1 - y0):
                    continue  # a block past the room's edge (older version: the picture belongs to another room)
                wh = picture(fid)
                if not wh and not every:
                    continue
                w, h = wh or (128, 128)
                a, sc = math.radians(90 - e["roty"]), e["scale"]
                lx, ly = (x0 + bx * 128 + w / 2) * sc, -(y0 + by * 128 + h / 2) * sc
                rooms.append({"fid": fid, "u": e["pos"][0] + lx * math.cos(a) - ly * math.sin(a),
                              "v": e["pos"][2] + lx * math.sin(a) + ly * math.cos(a), "w": w, "h": h, "ang": -a,
                              "lo": z0 * sc + e["pos"][1], "hi": z1 * sc + e["pos"][1], "prop": count[e["nid"]] >= PROP,
                              "outdoor": root["flags"][g] & 0x8 != 0})
        return {c: v[7] for c, v in cells.items() if v[7]}, rooms


def corners(r):
    hw, hh, ca, sa = r["w"] / 2, r["h"] / 2, math.cos(r["ang"]), math.sin(r["ang"])
    return [(r["u"] + x * ca - y * sa, r["v"] + x * sa + y * ca) for x, y in ((-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh))]


def num(x):
    s = "%.1f" % x
    return s[:-2] if s.endswith(".0") else s


def sublevels(rooms):
    """lower rooms get lower drawing sublevels (-7 to 7), by their lowest point"""
    los = sorted({round(r["lo"]) for r in rooms})
    for r in rooms:
        i = los.index(round(r["lo"]))
        r["sub"] = round(-7 + 14 * i / max(1, len(los) - 1)) if len(los) > 1 else 0


def make_mask(mapid, rooms, bounds, ground, size=256):
    """our own soft mask: the rooms grown by 40 yards and blurred; where the outdoor ground is the dungeon (ground), all of it with
    soft edges"""
    from PIL import Image, ImageDraw, ImageFilter
    u1, v1, u2, v2 = bounds
    sx, sy = size / (u2 - u1), size / (v2 - v1)
    im = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(im)
    grow = max(1, int(40 * min(sx, sy)))
    if ground:
        d.rectangle([grow * 2, grow * 2, size - 1 - grow * 2, size - 1 - grow * 2], fill=255)
    for r in rooms:
        d.polygon([((u - u1) * sx, (v - v1) * sy) for u, v in corners(r)], fill=255)
    im = im.filter(ImageFilter.MaxFilter(grow * 2 + 1)).filter(ImageFilter.GaussianBlur(grow))
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(im)
    out.save(os.path.join(MASKS, "%d_mask.tga" % mapid))


def rebuild(client, mapid, old):
    cells, rooms = client.map(mapid)
    rooms = [r for r in rooms if not r["prop"]]
    sublevels(rooms)
    pts = [p for r in rooms for p in corners(r)]
    pad = 24
    bounds = (min(p[0] for p in pts) - pad, min(p[1] for p in pts) - pad, max(p[0] for p in pts) + pad, max(p[1] for p in pts) + pad)
    tiles = ", ".join("{%d,%s,%s,%s,%s,%s,%d%s}" % (r["fid"], num(r["u"]), num(r["v"]), num(r["w"]), num(r["h"]), "%.4f" % r["ang"],
                      r["sub"], "" if r["outdoor"] else ",%s,%s" % (num(r["lo"]), num(r["hi"]))) for r in rooms)
    lines = ["    tiles = { %s }," % tiles]
    if "terrain" in old:  # the outdoor squares under the rooms, seen through our mask
        t = 1600 / 3
        near = {c: f for c, f in cells.items()
                if (c % 64 + 1) * t > bounds[0] and c % 64 * t < bounds[2] and (c // 64 + 1) * t > bounds[1] and c // 64 * t < bounds[3]}
        lines.append("    terrain = { %s }," % ", ".join("[%d]=%d" % kv for kv in sorted(near.items())))
        lines.append("    mask = { %s }," % ", ".join(num(x) for x in bounds))
        make_mask(mapid, rooms, bounds, "ground = true" in old)
    if "ground = true" in old:
        lines.append("    ground = true,")
    lines.append("    own = true,")
    return "\n".join(lines) + "\n", bounds, len(rooms)


def main():
    client = Client()
    src = open(DATA, encoding="utf-8").read()
    report = []
    for mapid in sorted(set(int(m) for m in re.findall(r"\n  \[(\d+)\] = \{", src))):
        m = re.search(r"(\n  \[%d\] = \{[^\n]*\n)(.*?)(\n  \},)" % mapid, src, re.S)
        head, body = m.group(1), m.group(2) + "\n"
        if mapid in REBUILD:
            body, bounds, n = rebuild(client, mapid, body)
            head = re.sub(r" \(.*?\)\n$", "\n", head)  # (the old note on where the rooms came from)
            name = REBUILD[mapid]
            if mapid != 48:  # (the new dungeons: their boss pins were read off Tarolg's maps; Blackfathom's are 0.30.2's, MIT)
                src = re.sub(r'(\["%s"\] = \{ map = %d, )bounds = \{[^}]*\}[^\n]*' % (re.escape(name), mapid),
                             lambda x: '%sbounds = { %s }, bosses = {} },' % (x.group(1), ", ".join(num(b) for b in bounds)), src)
            report.append("%d %s: %d rooms" % (mapid, name, n))
        else:  # the heights of the rooms only
            _, rooms = client.map(mapid, every=True)
            def fix(t):
                # the room at the picture's place and size (not by the picture's ID: Stratholme's and Dalaran's table rows name
                # pictures of an older version of the WMO); an outdoor group (WMO flag 0x8: streets, courtyards) gets no heights, so it
                # stays bright on every floor
                p = t.group(1).split(",")
                u, v, w, h = (float(x) for x in p[1:5])
                same = [r for r in rooms if r["w"] == w and r["h"] == h and (r["u"] - u) ** 2 + (r["v"] - v) ** 2 < 4 ** 2]
                near = min(same, key=lambda r: (r["fid"] != int(p[0]), (r["u"] - u) ** 2 + (r["v"] - v) ** 2), default=None)
                keep = near and not near["outdoor"]
                return "{" + ",".join(p[:7] + ([num(near["lo"]), num(near["hi"])] if keep else [])) + "}"
            body = re.sub(r"\{(\d[^{}]*)\}", fix, body)  # (the rooms; not the squares, mask or pictures)
            report.append("%d: heights" % mapid)
        src = src[:m.start()] + head + body.rstrip("\n") + m.group(3) + src[m.end():]
    with open(DATA, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(src)
    print("\n".join(report))


if __name__ == "__main__":
    main()
