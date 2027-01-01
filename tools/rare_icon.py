"""The rare creatures' mark on the world map: a small skull (addons/Essential/Assets/landmark_rare.tga), our own drawing.

16 px, the size it is shown at (see tools/gather_icons.py). White, coloured in game: silver = rare, gold = rare elite.
Usage: python tools/rare_icon.py     (needs Pillow)
"""
import os

from PIL import Image, ImageDraw, ImageFilter

DST = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "addons", "Essential", "Assets", "landmark_rare.tga")
BIG = 256
shape = Image.new("L", (BIG, BIG), 0)
d = ImageDraw.Draw(shape)
d.ellipse((38, 20, 218, 184), fill=255)
d.rounded_rectangle((78, 140, 178, 232), 18, fill=255)
holes = Image.new("L", (BIG, BIG), 0)
h = ImageDraw.Draw(holes)
h.ellipse((62, 84, 120, 142), fill=255)
h.ellipse((136, 84, 194, 142), fill=255)
h.polygon([(128, 138), (110, 172), (146, 172)], fill=255)
for x in (102, 128, 154):
    h.rectangle((x - 5, 194, x + 5, 232), fill=255)
edge = shape.filter(ImageFilter.MaxFilter(25))
img = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
img.paste((14, 12, 10, 255), (0, 0), edge)
img.paste((255, 255, 255, 255), (0, 0), shape)
img.paste((14, 12, 10, 255), (0, 0), holes)
img.resize((16, 16), Image.LANCZOS).save(DST)
