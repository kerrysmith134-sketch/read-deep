#!/usr/bin/env python3
"""Generate the 1024px app icon: paper field, vermilion seal, white 透."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "ReadDeep" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"
SONGTI = "/System/Library/Fonts/Supplemental/Songti.ttc"

S = 1024
img = Image.new("RGB", (S, S), "#F4EFE4")

# Faint vignette for a paper-like field.
v = Image.new("L", (S, S), 0)
ImageDraw.Draw(v).ellipse((-260, -260, S + 260, S + 260), fill=10)
v = v.filter(ImageFilter.GaussianBlur(180))
img = Image.composite(Image.new("RGB", (S, S), "#EDE5D5"), img, v.point(lambda x: int(x * 0.9)))

# Very light grain.
noise = Image.effect_noise((S, S), 18).convert("L").filter(ImageFilter.GaussianBlur(0.4))
grain = Image.new("RGB", (S, S), "#F4EFE4")
grain.putalpha(noise.point(lambda x: int(abs(x - 128) * 0.10)))
img = Image.alpha_composite(img.convert("RGBA"), grain)

# Seal.
w = 600
x0 = (S - w) // 2
y0 = (S - w) // 2
seal = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(seal)
sd.rounded_rectangle([x0, y0, x0 + w, y0 + w], radius=120, fill="#A93E28")
sd.rounded_rectangle(
    [x0 + 28, y0 + 28, x0 + w - 28, y0 + w - 28],
    radius=94,
    outline=(255, 248, 240, 110),
    width=3,
)
img = Image.alpha_composite(img, seal)

d = ImageDraw.Draw(img)
font = ImageFont.truetype(SONGTI, 400, index=6)  # Songti SC Regular
ch = "透"
bbox = d.textbbox((0, 0), ch, font=font)
cw, chh = bbox[2] - bbox[0], bbox[3] - bbox[1]
tx = x0 + (w - cw) // 2 - bbox[0]
ty = y0 + (w - chh) // 2 - bbox[1] - 6
d.text((tx, ty), ch, font=font, fill="#FFF8F0")

img.convert("RGB").save(OUT)
print("wrote", OUT)
