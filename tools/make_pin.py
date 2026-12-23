"""python3 tools/make_pin.py: draws OpenGuide/Media/pin.tga (64x64, the map pin of the spot picker and the Spot button)."""
import math, pathlib
from PIL import Image, ImageDraw, ImageFilter

S = 8                                   # supersample
W = 64 * S
def pin_points(cx, cy, r, tip):
    d = tip - cy
    a = math.acos(r / d)                # angle (from straight down) of the tangent points
    pts = []
    # go around the circle the long way, from the right tangent point over the top to the left one
    t0 = -math.pi / 2 + a               # angles measured in screen space, y down: point = (cx + r cos t, cy - r sin t)
    t1 = 3 * math.pi / 2 - a
    for i in range(181):
        t = t0 + (t1 - t0) * i / 180
        pts.append((cx + r * math.cos(t), cy - r * math.sin(t)))
    pts.append((cx, tip))
    return pts

img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
cx, cy, r, tip = 32 * S, 22 * S, 17 * S, 61 * S
# soft shadow
sh = Image.new("RGBA", (W, W), (0, 0, 0, 0))
ImageDraw.Draw(sh).polygon(pin_points(cx + 1.5 * S, cy + 1.5 * S, r, tip + 1 * S), fill=(0, 0, 0, 150))
sh = sh.filter(ImageFilter.GaussianBlur(2 * S))
img.alpha_composite(sh)
d = ImageDraw.Draw(img)
d.polygon(pin_points(cx, cy, r, tip), fill=(40, 8, 6, 255))                         # dark outline
d.polygon(pin_points(cx, cy, r - 2.5 * S, tip - 4 * S), fill=(214, 38, 28, 255))      # red body
# light from the top left
hi = Image.new("RGBA", (W, W), (0, 0, 0, 0))
ImageDraw.Draw(hi).ellipse((cx - r * .75, cy - r * .85, cx + r * .2, cy - r * .05), fill=(255, 140, 120, 120))
hi = hi.filter(ImageFilter.GaussianBlur(2 * S))
mask = Image.new("L", (W, W), 0)
ImageDraw.Draw(mask).polygon(pin_points(cx, cy, r - 2.5 * S, tip - 4 * S), fill=255)
img.paste(Image.alpha_composite(img, hi), (0, 0), mask)
d = ImageDraw.Draw(img)
ri = 6.5 * S                                                                          # the hole
d.ellipse((cx - ri - 1.5 * S, cy - ri - 1.5 * S, cx + ri + 1.5 * S, cy + ri + 1.5 * S), fill=(90, 14, 10, 255))
d.ellipse((cx - ri, cy - ri, cx + ri, cy + ri), fill=(255, 246, 228, 255))
out = img.resize((64, 64), Image.LANCZOS)
p = pathlib.Path(__file__).resolve().parent.parent / "OpenGuide" / "Media" / "pin.tga"
out.save(p)
out.resize((256, 256), Image.NEAREST).save("/tmp/pin_preview.png")
print(p)
