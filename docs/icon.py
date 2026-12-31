"""Draws App.icns and docs/icon.png: a voice that becomes a text cursor. Needs Pillow."""
from pathlib import Path

from PIL import Image, ImageDraw

S = 4096   # drawn large, scaled down smooth
here = Path(__file__).parent
top, bottom = (32, 40, 58), (13, 17, 27)
grade = Image.new("RGB", (1, S))
for y in range(S):
    grade.putpixel((0, y), tuple(round(a + (b - a) * y / S) for a, b in zip(top, bottom)))
grade = grade.resize((S, S))
mask = Image.new("L", (S, S))
edge = S * 100 // 1024   # Apple's icon grid: the shape is 824 of 1024
ImageDraw.Draw(mask).rounded_rectangle((edge, edge, S - edge, S - edge), radius=S * 185 // 1024, fill=255)
icon = Image.new("RGBA", (S, S))
icon.paste(grade, (0, 0), mask)
d = ImageDraw.Draw(icon)
u = S / 1024
for x, h in ((268, 120), (352, 270), (436, 400), (520, 230), (604, 110)):
    d.rounded_rectangle(((x - 24) * u, (512 - h / 2) * u, (x + 24) * u, (512 + h / 2) * u), radius=24 * u, fill=(255, 158, 66))
d.rounded_rectangle((728 * u, 302 * u, 752 * u, 722 * u), radius=12 * u, fill=(245, 247, 250))
for y in (302, 698):
    d.rounded_rectangle((694 * u, y * u, 786 * u, (y + 24) * u), radius=12 * u, fill=(245, 247, 250))
big = icon.resize((1024, 1024), Image.LANCZOS)
big.save(here.parent / "App.icns", sizes=[(n, n) for n in (16, 32, 64, 128, 256, 512, 1024)])
big.resize((256, 256), Image.LANCZOS).save(here / "icon.png")
