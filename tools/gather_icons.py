"""The gathering pins' pictures: the game's item icons without their painted background (addons/Essential_Gathering/Ess/icons).

An item icon is a full square, mostly the plant or ore on black: on the map that square is all one sees (user 2026-12-24). Here
the dark area reaching in from the edges is made see-through, and a thin dark outline keeps the plant readable on any map.
Items without a picture here keep the game's icon. Writes the .tga files and the table Ess/GatherIcons.lua.

Usage: python tools/gather_icons.py [sheet.png]     (needs Pillow; loads the icons from the wowhead icon CDN)
"""
import collections
import io
import os
import sys
import urllib.request

from PIL import Image, ImageChops, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DST = os.path.join(ROOT, "addons", "Essential_Gathering", "Ess")
SIZE, BIG = 16, 256  # the file's size, and the size it is cut at. A pin gets 12 - 15 real pixels (1080p, UI scale 0.6): from 32 px the
# game mixed the 16 and 8 px versions, which looked blurred (user 2026-12-24); 16 px is shown nearly as it is
ITEMS = """765 inv_misc_herb_10|785 inv_jewelry_talisman_03|2447 inv_misc_flower_02|2449 inv_misc_herb_07|2450 inv_misc_root_01
2452 inv_misc_herb_04|2453 inv_misc_herb_01|2770 inv_ore_copper_01|2771 inv_ore_tin_01|2772 inv_ore_iron_01|2775 inv_stone_16
2776 inv_ore_copper_01|2835 inv_stone_06|2836 inv_stone_09|2838 inv_stone_12|3355 inv_misc_flower_01|3356 inv_misc_herb_03
3357 inv_misc_root_02|3358 inv_misc_herb_08|3369 inv_misc_dust_02|3818 inv_misc_herb_12|3819 inv_misc_flower_03
3820 inv_misc_herb_11|3821 inv_misc_herb_15|3858 inv_ore_mithril_02|4625 inv_misc_herb_19|6358 inv_misc_monsterhead_04
6359 inv_misc_monsterhead_01|6522 inv_misc_monsterhead_01|7911 inv_ore_truesilver_01|7912 inv_stone_10|8153 inv_misc_herb_03
8831 inv_misc_herb_17|8836 inv_misc_herb_13|8838 inv_misc_herb_18|8839 inv_misc_herb_14|8845 inv_mushroom_08
8846 inv_misc_herb_16|10620 inv_ore_thorium_02|11370 inv_ore_mithril_01|13422 inv_misc_fish_11|13463 inv_misc_herb_dreamfoil
13464 inv_misc_herb_sansamroot|13465 inv_misc_herb_mountainsilversage|13466 inv_misc_herb_plaguebloom
13467 inv_misc_herb_icecap|13468 inv_misc_herb_blacklotus|13757 inv_misc_fish_12|19726 inv_misc_herb_09
21071 inv_misc_fish_20|21153 inv_misc_fish_21|248821 inv_misc_herb_heartblossom|248823 item_herbc
0 inv_misc_fish_02"""
# how bright (0 - 255) the background may be where it is not black
DARK = {"inv_misc_herb_mountainsilversage": 135, "inv_misc_herb_icecap": 110, "inv_misc_herb_dreamfoil": 95,
        "inv_misc_herb_plaguebloom": 95, "inv_misc_herb_14": 85, "inv_ore_mithril_02": 125, "inv_ore_thorium_02": 85,
        "inv_ore_copper_01": 70, "inv_ore_truesilver_01": 110, "inv_ore_tin_01": 28, "inv_ore_iron_01": 45, "inv_ore_mithril_01": 40}
DEFAULT_DARK = 60


def load(name):
    req = urllib.request.Request("https://wow.zamimg.com/images/wow/icons/large/%s.jpg" % name, headers={"User-Agent": "essential-tools"})
    return Image.open(io.BytesIO(urllib.request.urlopen(req, timeout=20).read())).convert("RGB")


def vivid(im, body):
    """Brighter and more colourful: the game's art is dark, and at 14 pixels on a map the herbs all looked alike (user 2026-12-24).
    The plant's own light parts go up to full brightness, its middle tones are lifted, then the colours are strengthened."""
    light = im.convert("HSV").split()[2]
    hist, total, n = light.histogram(body.point(lambda v: 255 if v > 128 else 0)), 0, 0
    for top in range(255, 0, -1):
        n += hist[top]
        if n > sum(hist) * 0.04:
            break
    top = max(top, 110)
    h, s, v = im.convert("HSV").split()
    v = v.point(lambda x: round(255 * min(1, x / top) ** 0.6))
    s = s.point(lambda x: min(255, round(x * 1.25)))
    return Image.merge("HSV", (h, s, v)).convert("RGB")


def cut(im, dark):
    im = im.crop((2, 2, im.width - 2, im.height - 2)).resize((BIG, BIG), Image.LANCZOS)
    r, g, b = im.split()
    light = ImageChops.lighter(ImageChops.lighter(r, g), b).filter(ImageFilter.GaussianBlur(2))
    px = light.load()
    outside = Image.new("L", (BIG, BIG), 0)
    out = outside.load()
    edge = [(i, j) for i in range(BIG) for j in (0, BIG - 1)] + [(j, i) for i in range(BIG) for j in (0, BIG - 1)]
    todo = collections.deque(p for p in edge if px[p] < dark)
    for p in todo:
        out[p] = 255
    while todo:
        x, y = todo.popleft()
        for p in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= p[0] < BIG and 0 <= p[1] < BIG and not out[p] and px[p] < dark:
                out[p] = 255
                todo.append(p)
    body = ImageChops.invert(outside).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))  # (specks go)
    body = body.filter(ImageFilter.GaussianBlur(2))
    im = vivid(im, body)
    # room for the outline
    m = BIG // 24
    small = BIG - 2 * m
    full, alpha = Image.new("RGB", (BIG, BIG)), Image.new("L", (BIG, BIG), 0)
    full.paste(im.resize((small, small), Image.LANCZOS), (m, m))
    alpha.paste(body.resize((small, small), Image.LANCZOS), (m, m))
    line = alpha.filter(ImageFilter.MaxFilter(2 * (m // 2) + 1)).filter(ImageFilter.GaussianBlur(3)).point(lambda v: v * 60 // 100)
    # (full colour out to the edge: only the outline itself is black)
    rgb = Image.composite(full, Image.new("RGB", (BIG, BIG)), alpha.point(lambda v: min(255, v * 2)))
    res = rgb.convert("RGBA")
    res.putalpha(ImageChops.lighter(alpha, line))
    return crisp(res.resize((SIZE, SIZE), Image.LANCZOS))


def crisp(im):
    """Sharpened at its final size: the plant's lines and its edge."""
    alpha = im.getchannel("A").point(lambda v: max(0, min(255, round((v - 128) * 1.35 + 128))))
    res = im.convert("RGB").filter(ImageFilter.UnsharpMask(0.8, 90, 0)).convert("RGBA")
    res.putalpha(alpha)
    return res


def main():
    items = [e.split() for e in ITEMS.replace("\n", "|").split("|")]
    os.makedirs(os.path.join(DST, "icons"), exist_ok=True)
    done = {}
    for name in sorted({n for _, n in items}):
        done[name] = (load(name), cut(load(name), DARK.get(name, DEFAULT_DARK)))
        done[name][1].save(os.path.join(DST, "icons", name + ".tga"))
    with open(os.path.join(DST, "GatherIcons.lua"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("-- Generated by tools/gather_icons.py, do not edit: item -> its picture without background (Ess/icons), for the map pins.\n"
                 "Essential.Ess.GatherIcons = {\n%s}\n" % "".join('  [%s] = "%s",\n' % (i, n) for i, n in items if i != "0"))
    if len(sys.argv) > 1:
        cols = 13
        sheet = Image.new("RGB", (cols * 92, (len(done) // cols + 1) * 130), (122, 118, 84))
        for i, (raw, pic) in enumerate(done.values()):
            x, y = i % cols * 92, i // cols * 130
            big, tiny = pic.resize((88, 88), Image.BICUBIC), pic.resize((20, 20), Image.BILINEAR)
            sheet.paste(big, (x, y), big)
            sheet.paste(tiny, (x + 4, y + 96), tiny)
            sheet.paste(raw.resize((20, 20), Image.LANCZOS), (x + 40, y + 96))
        sheet.save(sys.argv[1])
    print("%d pictures: %s" % (len(done), " ".join("%d:%s" % p for p in enumerate(done))))


if __name__ == "__main__":
    main()
