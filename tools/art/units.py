"""Turns the AI-made pictures of the player's units (units_prompts.json) into the game's portraits in client/art/portraits/.

python tools/art/units.py <folder of pictures, one <unit id>.png each>

Each is cut to its machine, lifted out of the dark so that it reads at 45 pixels, and set into a square. The plate behind
it is made here, and so is no part of the pictures. The game turns the cyan of the lights into a side's color.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "client/art/portraits"
SIDE = 320
## What part of a picture is shown, where it runs out of the frame. The others stand whole in it.
FRAMES = {"trooper_squad": (0.04, 0.0, 0.96, 0.86), "bulwark_mech": (0.05, 0.0, 0.95, 0.88), "breacher_titan": (0.03, 0.0, 0.97, 1.0)}
## The same small, on one sheet for the signs of the map's armies (client/game/region/marks.gd), in this order.
BADGES = ["trooper_squad", "aegis_walker", "bulwark_mech", "breacher_titan", "ghost_infiltrator", "hornet_gunship"]
BADGE, ROOM = 72, 4
MARGIN = 0.03


def lift(picture: Image.Image) -> Image.Image:
    """Brighter steel, the lights left as they are, and crisp once small."""
    a = np.asarray(picture.convert("RGBA"), float) / 255
    rgb, alpha = a[..., :3], a[..., 3:]
    light = rgb.max(2, keepdims=True)
    glow = np.clip((np.minimum(rgb[..., 1:2], rgb[..., 2:3]) - rgb[..., :1]) * 4 - 0.4, 0, 1)
    seen = light[alpha > 0.5]
    top = np.percentile(seen, 97)
    steel = np.clip(light / top, 0, 1) ** 0.64
    out = rgb * np.where(glow > 0.02, 1 + (steel / np.maximum(light, 0.01) - 1) * (1 - glow), steel / np.maximum(light, 0.01))
    out = np.clip(out + glow * rgb * 0.25, 0, 1)
    return Image.fromarray((np.concatenate([out, alpha], 2) * 255).astype(np.uint8))


def portrait(unit: str, picture: Image.Image) -> Image.Image:
    picture = picture.convert("RGBA")
    picture = picture.crop(picture.getchannel("A").point(lambda v: 255 * (v > 24)).getbbox())
    x0, y0, x1, y1 = FRAMES.get(unit, (0, 0, 1, 1))
    w, h = picture.size
    picture = lift(picture.crop((int(x0 * w), int(y0 * h), int(x1 * w), int(y1 * h))))
    whole = unit not in FRAMES
    room = int(SIDE * (1 - 2 * MARGIN)) if whole else SIDE
    size = room / max(picture.size)
    # Premultiplied, or the clear pixels' color would bleed into the edge
    picture = picture.convert("RGBa").resize((round(picture.width * size), round(picture.height * size)), Image.LANCZOS).convert("RGBA")
    picture = picture.filter(ImageFilter.UnsharpMask(1.6, 70, 2))
    out = Image.new("RGBA", (SIDE, SIDE))
    out.paste(picture, ((SIDE - picture.width) // 2, (SIDE - picture.height) // 2 if whole else SIDE - picture.height))
    return out


def plate() -> Image.Image:
    """Dust in cold light: pale behind the shoulders, dark toward the rim."""
    y, x = np.mgrid[0:SIDE, 0:SIDE] / (SIDE - 1.0)
    glow = np.exp(-(((x - 0.46) / 0.42) ** 2 + ((y - 0.36) / 0.40) ** 2))
    rng = np.random.default_rng(3)
    drift = sum(np.asarray(Image.fromarray(rng.random((n, n)).astype(np.float32)).resize((SIDE, SIDE), Image.BICUBIC)) / n for n in (4, 8, 16)) / 0.4375
    glow = glow * (0.75 + 0.5 * drift)
    color = np.array([0.035, 0.05, 0.08]) + glow[..., None] * np.array([0.14, 0.19, 0.27])
    color += np.clip(y - 0.62, 0, 1)[..., None] * np.array([0.16, 0.11, 0.06])
    return Image.fromarray((np.clip(color, 0, 1) * 255).astype(np.uint8))


def badges(back: Image.Image) -> Image.Image:
    out = Image.new("RGBA", ((BADGE + ROOM * 2) * len(BADGES), BADGE + ROOM * 2))
    for i, unit in enumerate(BADGES):
        one = Image.alpha_composite(back.convert("RGBA"), Image.open(OUT / (unit + ".webp")).convert("RGBA")).crop((14, 14, SIDE - 14, SIDE - 14))
        out.paste(one.resize((BADGE, BADGE), Image.LANCZOS), ((BADGE + ROOM * 2) * i + ROOM, ROOM))
    return out


def main(folder: Path) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    back = plate()
    back.save(OUT / "plate.webp", quality=88)
    for file in sorted(folder.glob("*.png")):
        portrait(file.stem, Image.open(file)).save(OUT / (file.stem + ".webp"), quality=90, method=6)
    badges(back).save(OUT / "badges.webp", quality=92, method=6)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
