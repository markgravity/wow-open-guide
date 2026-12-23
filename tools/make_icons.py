"""python3 tools/make_icons.py: draws the step icons OpenGuide/Media/icons/<name>.tga (64x64) and a preview sheet.

One style for all, meant to sit next to the game's own gossip / quest icons (the yellow "!", the talk bubble, the sword):
modelled volume instead of flat fills (a bevel light from the top left, warm shadows, small speculars, a contact shadow
where one part lies on another), muted colours with warm golds and steels, a thin soft dark edge tinted by the shape it
surrounds (no black stroke, no drop shadow), and compact shapes with no detail finer than ~4 px so they read at 16-18 px.
Every shape is drawn here in code (no art of anyone else): run it again after a change, then /reload in game.
"""
import pathlib, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageMath

S = 8                     # supersample
N = 64
W = N * S
OUT = pathlib.Path(__file__).resolve().parent.parent / "OpenGuide" / "Media" / "icons"


def P(x, y):
    return (x * S, y * S)


def mask():
    return Image.new("L", (W, W), 0)


def poly(pts, m=None):
    m = m or mask()
    ImageDraw.Draw(m).polygon([P(*p) for p in pts], fill=255)
    return m


def ell(x0, y0, x1, y1, m=None):
    m = m or mask()
    ImageDraw.Draw(m).ellipse((x0 * S, y0 * S, x1 * S, y1 * S), fill=255)
    return m


def rrect(x0, y0, x1, y1, r, m=None):
    m = m or mask()
    ImageDraw.Draw(m).rounded_rectangle((x0 * S, y0 * S, x1 * S, y1 * S), r * S, fill=255)
    return m


def line(pts, w, m=None):
    m = m or mask()
    d = ImageDraw.Draw(m)
    d.line([P(*p) for p in pts], fill=255, width=int(w * S), joint="curve")
    for p in (pts[0], pts[-1]):
        d.ellipse((p[0] * S - w * S / 2, p[1] * S - w * S / 2, p[0] * S + w * S / 2, p[1] * S + w * S / 2), fill=255)
    return m


def union(*ms):
    out = mask()
    for m in ms:
        out = ImageChops.lighter(out, m)
    return out


def minus(a, b):
    return ImageChops.subtract(a, b)


def both(a, b):
    return ImageChops.darker(a, b)


def grow(m, px):
    k = int(px * S) * 2 + 1
    return m.filter(ImageFilter.MaxFilter(k)) if k > 1 else m


def blur(m, px):
    return m.filter(ImageFilter.GaussianBlur(px * S)) if px > 0 else m


class F:
    """a float image (Pillow mode "F") with arithmetic, so the shading needs nothing but Pillow"""

    def __init__(self, im):
        self.im = im

    @staticmethod
    def of(v):
        return v if isinstance(v, F) else F(Image.new("F", (W, W), float(v)))

    def _op(self, o, fn):
        return F(ImageMath.lambda_eval(lambda a: fn(a["x"], a["y"]), x=self.im, y=F.of(o).im))

    def __add__(self, o): return self._op(o, lambda x, y: x + y)
    def __sub__(self, o): return self._op(o, lambda x, y: x - y)
    def __mul__(self, o): return self._op(o, lambda x, y: x * y)
    def __truediv__(self, o): return self._op(o, lambda x, y: x / y)
    def __rsub__(self, o): return F.of(o) - self
    __radd__ = __add__
    __rmul__ = __mul__

    def max(self, o):
        return F(ImageMath.lambda_eval(lambda a: a["max"](a["x"], a["y"]), x=self.im, y=F.of(o).im))

    def min(self, o):
        return F(ImageMath.lambda_eval(lambda a: a["min"](a["x"], a["y"]), x=self.im, y=F.of(o).im))

    def clip(self, lo=0.0, hi=1.0):
        return self.max(lo).min(hi)

    def roll(self, dx, dy):
        """moved by (dx, dy) icon px (the shapes keep clear of the border, so the wrap never shows)"""
        return F(ImageChops.offset(self.im, int(round(dx * S)), int(round(dy * S))))

    def L(self, k=255.0):
        return (self * k).clip(0, 255).im.convert("L")


def A(m):
    return F(m.convert("F")) * (1 / 255.0)


def mix(a, b, k):
    return a + (b - a) * k


HI = (255.0, 246.0, 214.0)        # the light: a pale warm yellow
SH = (0.30, 0.22, 0.27)           # shadows: the fill times this (dark, a little warm-violet)


class Icon:
    """ops are painted in order: fill = a modelled part, paint = a soft mark (highlight, crease, seam) clipped to what is
    already there, glow = a soft light behind everything"""

    def __init__(self, seed=1, rot=0):
        self.ops = []
        self.glows = []
        self.seed = seed
        self.rot = rot

    def fill(self, m, rgb, bevel=1.0, r=2.6, broad=0.5, cast=0.45, gloss=0.0):
        """bevel = edge light strength, r = how round the part is (px), broad = the top-left to bottom-right falloff,
        cast = the shadow it drops on the parts under it, gloss = extra hard light on the lit edge (metal, glass)"""
        self.ops.append(("fill", m, rgb, bevel, r, broad, cast, gloss))
        return self

    def paint(self, m, rgb, a=0.6, soft=0.8, clip=None):
        self.ops.append(("paint", m, rgb, a, soft, clip))
        return self

    def hi(self, m, a=0.7, soft=0.8, clip=None):
        return self.paint(m, (255, 250, 232), a, soft, clip)

    def lo(self, m, a=0.5, soft=0.8, clip=None):
        return self.paint(m, (24, 12, 10), a, soft, clip)

    def glow(self, m, rgb, a=0.55, soft=4.0):
        self.glows.append((m, rgb, a, soft))
        return self

    def render(self):
        rgb = [F.of(0), F.of(0), F.of(0)]
        al = F.of(0)
        gx = A(Image.linear_gradient("L").rotate(90))          # 0 left .. 1 right (256 px, resized per part)
        gy = A(Image.linear_gradient("L"))                     # 0 top .. 1 bottom
        for op in self.ops:
            if op[0] == "paint":
                _, m, col, a, soft, clip = op
                k = A(blur(m, soft)) * a
                if clip is not None:
                    k = k * A(clip)
                rgb = [mix(c, col[n], k) for n, c in enumerate(rgb)]
                continue
            _, m, col, bevel, r, broad, cast, gloss = op
            ma = A(blur(m, 0.12))
            h = A(blur(m, r))
            lt = (h.roll(-r * 0.7, -r * 0.7) - h.roll(r * 0.7, r * 0.7)) * bevel       # + on the top left edges
            x0, y0, x1, y1 = m.getbbox() or (0, 0, W, W)
            t = Image.new("F", (W, W), 0.5)                     # 0 top left .. 1 bottom right of the part
            t.paste((gx * 0.4 + gy * 0.6).im.resize((max(1, x1 - x0), max(1, y1 - y0)), Image.BILINEAR), (x0, y0))
            lt = lt + (0.42 - F(t)) * broad
            occ = ((1 - A(blur(m, 1.3))) * 2.0 - 0.15).clip() * 0.5                    # darker just inside its edge
            up = (lt * 1.0).clip(0, 0.92)
            dn = (occ - lt).clip()
            g = ((lt - 0.38) * 4).clip() * gloss if gloss else None
            if cast:
                s = 1 - A(blur(grow(m, 0.6), 1.4)).roll(0.9, 1.4) * cast * (1 - ma)
                rgb = [c * s for c in rgb]
            for n in range(3):
                c = mix(F.of(col[n]), HI[n], up)
                c = mix(c, col[n] * SH[n], dn)
                if g is not None:
                    c = mix(c, 255.0, g)
                rgb[n] = mix(rgb[n], c, ma)
            al = al.max(ma)
        # a little paint texture: slow blotches + a fine grain (fixed seed: the same bytes on every run)
        rng = random.Random(self.seed)
        lowf = Image.frombytes("L", (9, 9), bytes(rng.randrange(256) for _ in range(81))).resize((W, W), Image.BICUBIC)
        fine = Image.frombytes("L", (N, N), bytes(rng.randrange(256) for _ in range(N * N))).resize((W, W), Image.BICUBIC)
        tex = 1 + (A(lowf) - 0.5) * 0.16 + (A(fine) - 0.5) * 0.07
        rgb = [((c * tex - 118) * 1.16 + 122).clip(0, 255) for c in rgb]                # and a bit more contrast
        # the edge: thin, soft, a dark tint of the colour next to it
        allm = al.L()
        near_a = A(blur(allm, 2.0)).max(1e-3)
        edge_a = A(blur(grow(allm, 1.25), 0.45)) * 0.86
        ea = (1 - al) * edge_a
        out_a = al + ea
        out = []
        for n, c in enumerate(rgb):
            near = (A(blur((c * al).L(1.0), 2.0)) * 255 / near_a).clip(0, 255)
            out.append((c * al + (near * 0.20 + (10, 6, 6)[n]) * ea) / out_a.max(1e-3))
        for m, col, a, soft in self.glows:
            ga = A(blur(m, soft)) * a * (1 - out_a)
            na = out_a + ga
            out = [(c * out_a + ga * col[n]) / na.max(1e-3) for n, c in enumerate(out)]
            out_a = na
        img = Image.merge("RGBA", [c.L(1.0) for c in out] + [out_a.L()])
        if self.rot:
            img = img.rotate(self.rot, Image.BICUBIC)
        return img.convert("RGBa").resize((N, N), Image.LANCZOS).convert("RGBA")


GOLD, GOLD_D, GOLD_L = (222, 172, 52), (176, 118, 30), (244, 212, 110)
WOOD, WOOD_D, WOOD_L = (146, 98, 56), (104, 66, 38), (186, 142, 92)
CLOTH, STEEL, STEEL_D, PAPER = (176, 132, 84), (170, 176, 186), (96, 100, 112), (226, 208, 164)
RED, BLUE, GREEN = (178, 46, 38), (56, 84, 148), (98, 178, 82)


def coin_flat(i, x0, y, x1, th=5.0, hgt=11.0):
    """one coin lying down, seen from a little above: a dark rim under a bright top"""
    side = union(ell(x0, y + th, x1, y + th + hgt), ell(x0, y, x1, y + hgt), rrect(x0, y + hgt / 2, x1, y + th + hgt / 2, 0))
    i.fill(side, GOLD_D, bevel=0.6, r=1.6, broad=0.5)
    i.fill(ell(x0, y, x1, y + hgt), GOLD, bevel=0.9, r=1.6, broad=0.5, cast=0, gloss=0.5)
    i.hi(ell(x0 + 5, y + 1.5, x0 + 19, y + 5.5), 0.5, 1.2)


def loot():
    """a tied cloth sack with gold coins spilled in front of it"""
    i = Icon(1)
    frill = poly([(19, 13), (26, 7), (33, 10), (40, 6), (47, 12), (41, 26), (25, 26)])
    i.fill(frill, (138, 98, 60), r=2.2)
    i.lo(ell(26, 10, 40, 20), 0.45, 2.0)                                       # the dark mouth of the sack
    body = union(ell(7, 24, 51, 61), poly([(24, 20), (42, 20), (48, 40), (14, 40)]))
    i.fill(body, CLOTH, bevel=1.0, r=5.0, broad=0.75)
    i.lo(line([(27, 29), (22, 46)], 2.4), 0.28, 1.6); i.lo(line([(37, 29), (40, 44)], 2.4), 0.24, 1.6)   # folds
    i.hi(ell(13, 29, 26, 42), 0.42, 2.4)
    i.fill(rrect(22, 20.5, 44, 26.5, 3), (92, 56, 30), bevel=0.8, r=1.4, broad=0.3)                      # the cord
    back = ell(27, 46, 45, 61); front = ell(37, 39, 59, 61)
    i.fill(back, GOLD_D, r=2.0, gloss=0.4)
    i.fill(front, GOLD, bevel=1.0, r=2.4, broad=0.6, gloss=0.7)
    i.lo(minus(ell(41.5, 43.5, 54.5, 56.5), ell(43.5, 45.5, 52.5, 54.5)), 0.42, 0.5)
    i.hi(ell(41, 42, 49, 48), 0.55, 1.2)
    return i


def buy():
    """a stack of gold coins with one standing behind it"""
    i = Icon(2)
    up = ell(26, 4, 60, 38)
    i.fill(up, GOLD, bevel=1.1, r=3.0, broad=0.7, gloss=0.6)
    i.lo(minus(ell(31, 9, 55, 33), ell(34, 12, 52, 30)), 0.45, 0.6)            # the stamped ring
    i.hi(ell(38.5, 16.5, 47.5, 25.5), 0.35, 1.2)
    i.lo(ell(40.5, 18.5, 45.5, 23.5), 0.30, 0.6)
    i.hi(ell(30, 8, 42, 16), 0.5, 1.6)
    for y in (45, 36, 27):
        coin_flat(i, 5, y, 43)
    return i


def item():
    """a strapped wooden crate (have an item in the bags)"""
    i = Icon(3)
    top = poly([(6, 21), (32, 9), (58, 21), (32, 33)])
    left = poly([(6, 21), (32, 33), (32, 60), (6, 47)])
    right = poly([(32, 33), (58, 21), (58, 47), (32, 60)])
    i.fill(left, WOOD, bevel=0.5, r=1.6, broad=0.35, cast=0)
    i.fill(right, (98, 62, 36), bevel=0.4, r=1.6, broad=0.35, cast=0)
    i.fill(top, WOOD_L, bevel=0.5, r=1.6, broad=0.3, cast=0)
    # iron straps round the middle and over the lid
    i.fill(poly([(6, 30.5), (32, 43), (32, 50), (6, 37.5)]), (112, 114, 124), bevel=0.7, r=1.2, broad=0.3, cast=0.5, gloss=0.3)
    i.fill(poly([(32, 43), (58, 30.5), (58, 37.5), (32, 50)]), (66, 68, 80), bevel=0.5, r=1.2, broad=0.3, cast=0.5)
    i.fill(poly([(15.5, 16.6), (22.5, 13.4), (48.5, 25.4), (41.5, 28.6)]), (152, 156, 166), bevel=0.7, r=1.2, broad=0.3, cast=0.4,
           gloss=0.3)
    i.hi(line([(7, 21.3), (32, 32.8)], 1.6), 0.45, 0.5); i.hi(line([(32, 33), (32, 59)], 1.4), 0.22, 0.5)   # lit front edges
    i.lo(line([(14, 28), (14, 49)], 1.2), 0.20, 0.5); i.lo(line([(23, 32), (23, 54)], 1.2), 0.20, 0.5)     # plank gaps
    return i


def use():
    """a round flask of red potion"""
    i = Icon(4)
    glass = (168, 190, 200)
    i.fill(rrect(26.5, 4, 37.5, 13, 2.2), (150, 104, 62), r=1.6)               # cork
    i.fill(rrect(27, 11, 37, 26, 1), glass, bevel=0.7, r=1.8, broad=0.3, gloss=0.5)
    i.fill(rrect(23.5, 11, 40.5, 16, 2.4), glass, bevel=0.9, r=1.4, broad=0.3, gloss=0.6)   # lip
    bulb = ell(9, 19, 55, 62)
    i.fill(bulb, glass, bevel=0.9, r=4.0, broad=0.5, gloss=0.3)
    inner = ell(12.5, 22.5, 51.5, 58.5)
    liquid = both(inner, rrect(0, 37, 64, 64, 0))
    i.fill(liquid, RED, bevel=0.9, r=4.0, broad=0.8, cast=0)
    i.fill(ell(13.5, 32.5, 50.5, 42), (214, 96, 80), bevel=0.5, r=1.6, broad=0.4, cast=0)   # the surface of the potion
    i.hi(ell(16, 25, 25, 37), 0.85, 1.0)                                       # glint
    i.hi(ell(19, 45, 24, 51), 0.35, 1.0)
    i.paint(minus(ell(12, 22, 52, 59), ell(8, 16, 48, 55)), (255, 170, 150), 0.40, 1.2, clip=bulb)   # light through the glass
    return i


def shield_shape(cx, top, hw, hgt):
    pts = [(cx - hw, top + 2.5), (cx - hw * 0.5, top + 0.6), (cx, top + 2.5), (cx + hw * 0.5, top + 0.6), (cx + hw, top + 2.5)]
    side = [(hw * (1 - (k / 24) ** 2.3), top + 2.5 + (hgt - 2.5) * k / 24) for k in range(1, 25)]
    pts += [(cx + w, y) for w, y in side] + [(cx - w, y) for w, y in reversed(side)]
    return poly(pts)


def equip():
    """a steel-rimmed heater shield, blue with a gold bend"""
    i = Icon(5)
    i.fill(shield_shape(32, 4, 25, 57), STEEL, bevel=1.1, r=2.2, broad=0.7, gloss=0.6)
    field = shield_shape(32, 9.5, 19.5, 45.5)
    i.fill(field, BLUE, bevel=-0.5, r=2.0, broad=0.9, cast=0)                  # sunk: lit from the far side
    i.paint(poly([(32, 9), (52, 9), (52, 40), (32, 56)]), (16, 20, 50), 0.30, 0.3, clip=field)   # the far half in shade
    bend = both(poly([(8, 12), (17, 6), (50, 44), (41, 50)]), field)           # a gold bend across the field
    i.fill(bend, GOLD, bevel=1.0, r=1.6, broad=0.6, cast=0.5, gloss=0.5)
    i.hi(ell(12, 8, 24, 16), 0.45, 1.6)                                        # the rim catching the light
    return i


def target():
    """a red reticle"""
    i = Icon(6)
    ring = minus(ell(8, 8, 56, 56), ell(16.5, 16.5, 47.5, 47.5))
    ticks = union(poly([(28.6, 1.5), (35.4, 1.5), (34, 25), (30, 25)]), poly([(28.6, 62.5), (35.4, 62.5), (34, 39), (30, 39)]),
                  poly([(1.5, 28.6), (1.5, 35.4), (25, 34), (25, 30)]), poly([(62.5, 28.6), (62.5, 35.4), (39, 34), (39, 30)]))
    i.fill(union(ring, ticks), RED, bevel=1.3, r=2.0, broad=0.7, gloss=0.35)
    i.fill(ell(27, 27, 37, 37), (206, 70, 52), bevel=1.2, r=2.0, broad=0.5, gloss=0.5)
    i.hi(line([(15.5, 22), (22, 15.5)], 2.0), 0.35, 1.0)
    return i


def open_():
    """an open chest, gold inside"""
    i = Icon(7)
    lid = union(rrect(8, 5, 56, 30, 9), rrect(8, 16, 56, 30, 2))
    i.fill(lid, WOOD_D, bevel=0.9, r=2.6, broad=0.5)
    i.lo(rrect(12, 14, 52, 30, 4), 0.55, 1.6)                                  # the dark inside of the lid
    for x in (14, 44):
        i.fill(rrect(x, 5.5, x + 6, 30, 1), GOLD_D, bevel=0.8, r=1.2, broad=0.6, cast=0.3, gloss=0.3)
    i.fill(ell(11, 20, 53, 42), GOLD, bevel=1.1, r=3.0, broad=0.5, cast=0.5, gloss=0.7)    # the gold
    i.hi(ell(17, 22, 37, 29), 0.55, 1.6)
    i.fill(rrect(5, 32, 59, 59, 3), WOOD, bevel=0.9, r=2.6, broad=0.7, cast=0.6)            # the box
    i.lo(line([(22.5, 40), (22.5, 57)], 1.3), 0.25, 0.5); i.lo(line([(41.5, 40), (41.5, 57)], 1.3), 0.25, 0.5)
    i.fill(rrect(4.5, 31, 59.5, 38.5, 1.8), GOLD_D, bevel=1.0, r=1.5, broad=0.6, cast=0.5, gloss=0.4)   # the brass rim
    for x in (9, 49):
        i.fill(rrect(x, 37, x + 6, 59, 1), GOLD_D, bevel=0.8, r=1.2, broad=0.6, cast=0.3, gloss=0.3)
    i.fill(rrect(26.5, 33, 37.5, 47, 2.4), GOLD_L, bevel=1.1, r=1.8, broad=0.6, cast=0.6, gloss=0.6)    # the lock
    i.lo(union(ell(30, 37, 34, 41), rrect(31, 39, 33, 44, 0.5)), 0.8, 0.3)
    return i


def buff():
    """a green arrow up with a soft glow"""
    i = Icon(8)
    arrow = poly([(32, 4), (56, 31), (43, 31), (43, 54), (40, 58), (24, 58), (21, 54), (21, 31), (8, 31)])
    i.glow(grow(arrow, 2.0), (120, 226, 110), 0.55, 3.2)
    i.fill(arrow, GREEN, bevel=1.3, r=3.4, broad=0.9, gloss=0.3)
    i.hi(line([(31, 11), (16, 28)], 2.4), 0.60, 1.0)
    i.hi(line([(25, 33), (25, 52)], 2.0), 0.22, 1.2)
    return i


def note():
    """a sheet of parchment with a curled corner"""
    i = Icon(9, rot=7)
    page = poly([(12, 6), (52, 6), (52, 45), (39, 59), (12, 59)])
    i.fill(page, PAPER, bevel=0.6, r=2.4, broad=0.6)
    i.lo(poly([(52, 45), (39, 59), (45, 60), (54, 52)]), 0.25, 1.5, clip=page)
    i.fill(poly([(52, 45), (39, 59), (38, 46)]), (172, 146, 102), bevel=0.8, r=1.6, broad=0.4, cast=0.6)   # the curl
    i.fill(rrect(10.5, 4.5, 53.5, 10.5, 3), (240, 226, 188), bevel=0.8, r=1.6, broad=0.4, cast=0.4)       # rolled top edge
    for y, x1 in ((19.5, 45), (28.5, 45), (37.5, 45), (46.5, 33)):
        i.paint(line([(19, y), (x1, y)], 3.2), (104, 78, 50), 0.62, 0.4)
    return i


ICONS = {"loot": loot, "buy": buy, "item": item, "use": use, "equip": equip, "target": target, "open": open_, "buff": buff,
         "note": note}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    names = sys.argv[1:] or list(ICONS)
    imgs = []
    for n in names:
        im = ICONS[n]().render()
        im.save(OUT / f"{n}.tga")
        imgs.append((n, im))
    # preview: each icon at 64 and 18 px on the tracker's dark card and on a light map
    sheet = Image.new("RGBA", (len(imgs) * 80 + 10, 200), (20, 22, 28, 255))
    ImageDraw.Draw(sheet).rectangle((0, 100, sheet.width, 200), fill=(200, 170, 100, 255))
    d = ImageDraw.Draw(sheet)
    for k, (n, im) in enumerate(imgs):
        x = 10 + k * 80
        sheet.alpha_composite(im, (x, 8))
        sheet.alpha_composite(im.resize((18, 18), Image.LANCZOS), (x + 23, 76))
        sheet.alpha_composite(im, (x, 108))
        d.text((x, 180), n, fill=(0, 0, 0, 255))
    sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST).save("/tmp/og-icons-preview.png")
    print("wrote", ", ".join(n for n, _ in imgs), "->", OUT)
