"""The pictures of the looks (UI/Looks.lua), all white (the addon colours them).
Corners, 128 x 128, nine-sliced at a quarter (a corner drawn c px big is c px round / cut):
  look_fill, look_thin   Grove: a filled round square and its outline
  look_cut, look_cutring Onyx: corners cut off straight
look_trees (512 x 64): the treeline along the bottom of Grove's window; icon_look (64 x 64): the painter's palette on Settings > Appearance.
look_shadow (128 x 128, sliced at three eighths): the windows' soft shadow, empty where the window is.
Usage: python tools/art/look_round.py"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "addons", "Essential", "Assets")
N, K, R = 128, 8, 32


def save(mask, name, size):
    mask = mask.resize(size, Image.LANCZOS)
    im = Image.new("RGBA", size, (255, 255, 255, 0))
    im.putalpha(mask)
    im.save(os.path.join(OUT, name + ".tga"))


def square(line, cut):
    """line: the outline's thickness (0 = filled); cut: straight corners."""
    m = Image.new("L", (N * K, N * K), 0)
    d = ImageDraw.Draw(m)
    e = N * K - 1

    def shape(i, fill):
        if cut:  # (so the slope's line is as thick as the straight ones)
            c = R * K - i * (2 - math.sqrt(2))
            a, b = i, e - i
            d.polygon([(a + c, a), (b - c, a), (b, a + c), (b, b - c), (b - c, b), (a + c, b), (a, b - c), (a, a + c)], fill=fill)
        else:
            d.rounded_rectangle((i, i, e - i, e - i), R * K - i, fill=fill)
    shape(0, 255)
    if line:
        shape(int(line * K), 0)
    return m


def trees():
    w, h, k = 512, 64, 4
    rnd = random.Random(7)
    out = Image.new("L", (w * k, h * k), 0)
    for depth, (alpha, low, high) in enumerate(((95, 26, 50), (170, 16, 38), (255, 8, 24))):
        layer = Image.new("L", out.size, 0)
        d = ImageDraw.Draw(layer)
        x = -10
        while x < w + 10:
            th = rnd.uniform(low, high)
            half = th * rnd.uniform(0.20, 0.27)
            for px in (x, x - w, x + w):  # the ends fit together
                for i in range(4):  # a fir: four skirts
                    top, bot = h - th + th * i * 0.20, h - th + th * (0.38 + i * 0.22)
                    s = half * (0.45 + i * 0.20)
                    d.polygon([(px * k, top * k), ((px + s) * k, bot * k), ((px - s) * k, bot * k)], fill=alpha)
            x += rnd.uniform(6, 15)
        out = ImageChops.lighter(out, layer)
    return out


def palette():
    n = 64 * K
    m = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(m)
    s = n / 64
    d.ellipse((3 * s, 8 * s, 61 * s, 56 * s), fill=255)
    d.ellipse((36 * s, 38 * s, 66 * s, 66 * s), fill=0)  # the bite at the lower right
    d.ellipse((33 * s, 36 * s, 45 * s, 48 * s), fill=0)
    for x, y, r in ((15, 31, 5.2), (24, 19, 5.2), (39, 17, 5.2), (51, 27, 5.2)):  # the paints
        d.ellipse(((x - r) * s, (y - r) * s, (x + r) * s, (y + r) * s), fill=0)
    return m


def shadow():
    box, r = (24, 24, N - 25, N - 25), 24
    m = Image.new("L", (N, N), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    soft = m.filter(ImageFilter.GaussianBlur(9)).point(lambda v: min(255, int(v * 1.7)))
    edge = Image.linear_gradient("L").resize((N, N))  # fades to nothing at the picture's edge
    edge = ImageChops.darker(ImageChops.darker(edge, edge.rotate(180)), ImageChops.darker(edge.rotate(90), edge.rotate(270)))
    soft = ImageChops.multiply(soft, edge.point(lambda v: min(255, v * 6)))
    return ImageChops.multiply(soft, ImageChops.invert(m))


if __name__ == "__main__":
    save(square(0, False), "look_fill", (N, N))
    save(square(2.6, False), "look_thin", (N, N))
    save(square(0, True), "look_cut", (N, N))
    save(square(4.4, True), "look_cutring", (N, N))
    save(trees(), "look_trees", (512, 64))
    save(palette(), "icon_look", (64, 64))
    save(shadow(), "look_shadow", (N, N))
