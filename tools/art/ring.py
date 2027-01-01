"""Essential's minimap tracking ring (Ess/TrackRing.lua).

Writes addons/Essential/Assets/track_ring.tga, 256x256 RGBA: a white disc (tinted and faded in game, TR.ALPHA).
Drawn at 4x and scaled down for a smooth edge.
"""
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "addons", "Essential", "Assets", "track_ring.tga")
SIZE, SCALE = 256, 4


def ring():
    s = SIZE * SCALE
    im = Image.new("RGBA", (s, s), (255, 255, 255, 0))
    d = ImageDraw.Draw(im)
    c = s / 2
    r = c - SCALE
    d.ellipse((c - r, c - r, c + r, c + r), fill=(255, 255, 255, 255))
    return im.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    ring().save(OUT)


if __name__ == "__main__":
    main()
