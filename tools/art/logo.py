"""Essential's logo: a cut crystal (the "essence") in a gold ring with four compass points, like the window's emblems. The
crystal has the colour picked under Quality of Life (2026-12-23, user: "design a new one"; before: a gold "E").

Writes addons/Essential/Assets/logo_round_<color>.tga, logo_card_<color>.tga (the colours FLT.LogoTexture knows) and
minimap_icon.tga (round, teal), 64x64 RGBA, drawn at 16x and scaled down.
Usage: python tools/art/logo.py [preview.png]
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "addons", "Essential", "Assets")
S = 1024         # drawing size
SIZE = 64        # file size (the game shrinks larger files roughly at minimap size)
COLORS = {       # crystal: light, middle, dark
    "teal": ((196, 255, 246), (28, 186, 190), (4, 62, 78)),
    "red": ((255, 206, 186), (226, 44, 40), (84, 6, 14)),
    "blue": ((200, 226, 255), (46, 116, 240), (10, 24, 100)),
    "green": ((216, 255, 196), (54, 190, 66), (8, 70, 22)),
    "violet": ((240, 212, 255), (158, 72, 232), (52, 12, 98)),
    "black": ((236, 236, 244), (112, 114, 126), (22, 22, 28)),
}
GOLD_HI, GOLD, GOLD_LO = (255, 236, 160), (224, 168, 58), (110, 66, 16)

# the crystal's corners (x right, y down, 1 = its half height) and its facets with their light (-1 dark .. 1 light)
P = {"T": (0, -1), "RU": (.60, -.42), "RL": (.60, .30), "B": (0, 1), "LL": (-.60, .30), "LU": (-.60, -.42),
     "t": (0, -.56), "ru": (.29, -.26), "rl": (.29, .18), "b": (0, .54), "ll": (-.29, .18), "lu": (-.29, -.26)}
FACETS = [(("T", "t", "lu", "LU"), .85), (("T", "RU", "ru", "t"), .30), (("LU", "lu", "ll", "LL"), .35), (("RU", "RL", "rl", "ru"), -.45),
          (("LL", "ll", "b", "B"), -.40), (("RL", "B", "b", "rl"), -.90), (("t", "b", "ll", "lu"), .55), (("t", "ru", "rl", "b"), -.02)]


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def shade(color, v):
    light, mid, dark = COLORS[color]
    return mix(mid, light, v) if v >= 0 else mix(mid, dark, -v)


def vgrad(top, bottom):
    g = Image.new("RGB", (1, 256))
    for y in range(256):
        g.putpixel((0, y), mix(top, bottom, y / 255))
    return g.resize((S, S))


def solid(c):
    return Image.new("RGBA", (S, S), c + (255,))


def gold_layer(mask):
    """mask filled with a bevelled gold: light from the top left."""
    body = Image.blend(vgrad(GOLD_HI, GOLD_LO), Image.new("RGB", (S, S), GOLD), 0.35)
    blur, o = mask.filter(ImageFilter.GaussianBlur(S / 110)), S // 100
    light = ImageChops.subtract(blur, ImageChops.offset(blur, o, o))
    dark = ImageChops.subtract(blur, ImageChops.offset(blur, -o, -o))
    body = Image.composite(Image.new("RGB", (S, S), (255, 250, 214)), body, light.point(lambda v: min(255, v * 3)))
    body = Image.composite(Image.new("RGB", (S, S), (64, 36, 8)), body, dark.point(lambda v: min(255, v * 3)))
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(body, (0, 0), mask)
    return out


def frame_mask(kind, inset, points=False):
    """the badge's outline: a disc (with four points) or a card; inset in parts of S"""
    m = Image.new("L", (S, S), 0)
    d, c, i = ImageDraw.Draw(m), S / 2, S * inset
    if kind == "round":
        r = S * 0.455 - i
        d.ellipse((c - r, c - r, c + r, c + r), fill=255)
        if points:
            for k in range(4):
                a = math.pi / 2 * k
                tip, w = S * 0.497 - i, S * 0.085 - i * 0.6
                ux, uy = math.cos(a), math.sin(a)
                base = S * 0.36
                d.polygon([(c + ux * tip, c + uy * tip), (c + ux * base - uy * w, c + uy * base + ux * w),
                           (c + ux * base + uy * w, c + uy * base - ux * w)], fill=255)
    else:  # card (the collector button shows the middle 46 of 64)
        w, h = S * 0.36 - i, S * 0.485 - i
        d.rounded_rectangle((c - w, c - h, c + w, c + h), radius=max(1, S * 0.10 - i), fill=255)
    return m


def crystal(kind, color):
    """the crystal on its own layer, with gold-free dark edges, and its mask"""
    half = S * (0.355 if kind == "round" else 0.385)
    pt = {k: (S / 2 + x * half, S / 2 + y * half) for k, (x, y) in P.items()}
    lay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    for names, v in FACETS:
        d.polygon([pt[n] for n in names], fill=shade(color, v) + (255,))
    edge = shade(color, .8)
    for names, _ in FACETS:                       # the cuts catch the light
        q = [pt[n] for n in names]
        d.line(q + [q[0]], fill=edge + (255,), width=S // 150, joint="curve")
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon([pt[n] for n in ("T", "RU", "RL", "B", "LL", "LU")], fill=255)
    return lay, mask, pt, half


def badge(kind, color):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    img.paste(solid((18, 10, 4)), (0, 0), frame_mask(kind, 0, True))
    img.alpha_composite(gold_layer(frame_mask(kind, 0.012, True)))
    img.paste(solid((44, 24, 6)), (0, 0), frame_mask(kind, 0.072))
    ground = frame_mask(kind, 0.084)
    img.paste(vgrad((40, 36, 34), (12, 10, 11)).convert("RGBA"), (0, 0), ground)
    # the crystal's glow on the dark ground
    lay, mask, pt, half = crystal(kind, color)
    glow = mask.filter(ImageFilter.GaussianBlur(S / 14)).point(lambda v: int(v * 0.75))
    img.paste(solid(COLORS[color][1]), (0, 0), ImageChops.multiply(glow, ground))
    # a dark line around the crystal keeps it apart from its glow
    rim = mask.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(2))
    img.paste(solid(mix(COLORS[color][2], (0, 0, 0), .6)), (0, 0), rim)
    img.alpha_composite(lay)
    # a glint on the upper left cut
    g = Image.new("L", (S, S), 0)
    gd, (gx, gy) = ImageDraw.Draw(g), pt["lu"]
    r = half * 0.34
    gd.polygon([(gx + math.cos(math.pi / 4 * k - math.pi / 2) * (r if k % 2 == 0 else r * .16),
                 gy + math.sin(math.pi / 4 * k - math.pi / 2) * (r if k % 2 == 0 else r * .16)) for k in range(8)], fill=255)
    halo = g.filter(ImageFilter.GaussianBlur(S / 60))
    img.paste(solid((255, 255, 255)), (0, 0), ImageChops.lighter(halo.point(lambda v: v // 2), g))
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def main(preview=None):
    made = []
    for kind in ("round", "card"):
        for color in COLORS:
            im = badge(kind, color)
            im.save(os.path.join(OUT, f"logo_{kind}_{color}.tga"))
            made.append(im)
    made[0].save(os.path.join(OUT, "minimap_icon.tga"))
    print(f"wrote {len(made) + 1} files to {OUT}")
    if preview:  # large, and at the size of a minimap button
        sheet = Image.new("RGBA", (6 * 136, 2 * 184), (58, 62, 66, 255))
        for i, im in enumerate(made):
            x, y = (i % 6) * 136 + 4, (i // 6) * 184 + 4
            sheet.alpha_composite(im.resize((128, 128), Image.LANCZOS), (x, y))
            for k, w in enumerate((32, 24, 18)):
                sheet.alpha_composite(im.resize((w, w), Image.LANCZOS), (x + k * 40 + 6, y + 134))
        sheet.save(preview)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else None)
