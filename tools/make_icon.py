"""Draws the app icon: a rooster in front of the sun. Our own drawing."""
import pathlib
from PIL import Image, ImageDraw

S = 4096
im = Image.new("RGB", (S, S))
d = ImageDraw.Draw(im)
for y in range(S):  # dawn sky
    k = y / S
    d.line([(0, y), (S, y)], fill=tuple(int(a + (b - a) * k) for a, b in zip((38, 50, 92), (255, 178, 120))))
u = S / 100


def e(x, y, r, c, ry=None):
    ry = ry or r
    d.ellipse([(x - r) * u, (y - ry) * u, (x + r) * u, (y + ry) * u], fill=c)


def poly(pts, c):
    d.polygon([(x * u, y * u) for x, y in pts], fill=c)


e(50, 60, 38, (255, 209, 102))
red, cream, beak, ink = (214, 58, 38), (255, 248, 236), (255, 159, 28), (34, 37, 43)
for x, y, r in [(37, 27, 8), (48, 20, 9.5), (59, 25, 8)]:
    e(x, y, r, red)
poly([(24, 100), (29, 45), (69, 45), (82, 100)], cream)
e(49, 45, 20.3, cream)
poly([(65, 38), (87, 47), (65, 56)], beak)
poly([(65, 47), (87, 47), (65, 56)], (232, 130, 10))
e(66, 62, 5.2, red, 8)
e(54, 41, 4.6, ink)
e(55.6, 39.4, 1.5, cream)
out = pathlib.Path(__file__).resolve().parent.parent / "App/Assets.xcassets/AppIcon.appiconset/icon.png"
im.resize((1024, 1024), Image.LANCZOS).save(out)
