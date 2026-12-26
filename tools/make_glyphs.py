"""Draws the addon's own white glyphs that no icon set gave: Media/goal.tga (the arrow has arrived), Media/glyphs/paw.tga, person.tga.

Usage: python tools/make_glyphs.py   (needs Pillow)
"""
from pathlib import Path

from PIL import Image, ImageDraw

MEDIA = Path(__file__).resolve().parent.parent / "OpenGuide" / "Media"
S = 8  # drawn this much larger, then scaled down


def save(size, draw, path):
    m = Image.new("L", (size * S, size * S), 0)
    draw(ImageDraw.Draw(m))
    m = m.resize((size, size), Image.LANCZOS)
    im = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    im.putalpha(m)
    im.save(path)


def dot(d, x, y, rx, ry=None, fill=255):
    ry = ry or rx
    d.ellipse(((x - rx) * S, (y - ry) * S, (x + rx) * S, (y + ry) * S), fill=fill)


def goal(d):
    """a ring around a dot"""
    dot(d, 64, 64, 58)
    dot(d, 64, 64, 46, fill=0)
    dot(d, 64, 64, 20)


def paw(d):
    dot(d, 14, 29, 6, 8)
    dot(d, 25, 15, 6.5, 9)
    dot(d, 39, 15, 6.5, 9)
    dot(d, 50, 29, 6, 8)
    dot(d, 32, 40, 12, 10)
    dot(d, 23, 48, 8, 7.5)
    dot(d, 41, 48, 8, 7.5)
    d.rectangle((23 * S, 44 * S, 41 * S, 53 * S), fill=255)


def person(d):
    dot(d, 32, 19, 13)
    dot(d, 32, 19, 8, fill=0)
    dot(d, 32, 60, 25, 22)
    dot(d, 32, 60, 20, 17, fill=0)
    d.rectangle((0, 56 * S, 64 * S, 64 * S), fill=0)
    d.rounded_rectangle((7 * S, 52 * S, 12.4 * S, 58 * S), 2.5 * S, fill=255)
    d.rounded_rectangle((51.6 * S, 52 * S, 57 * S, 58 * S), 2.5 * S, fill=255)


save(128, goal, MEDIA / "goal.tga")
save(64, paw, MEDIA / "glyphs" / "paw.tga")
save(64, person, MEDIA / "glyphs" / "person.tga")
