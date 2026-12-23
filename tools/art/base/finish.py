#!/usr/bin/env python3
"""Turns the painted pictures of the base (prompts.json) into the game's files: buildings cut
out, graded alike and stood on the canvas the base expects, each with its shadow and its lights;
and the ground's textures made to repeat (docs/ART.md, "The base").

  python3 tools/art/base/finish.py <folder with the pictures, named as in prompts.json>

Needs pillow and numpy."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
ART = HERE.parents[2] / "client" / "art"
KY = 0.8  # how much the slant squeezes the ground, as in the game
# How wide each building is, in the units of buildings/info.gd, how deep its foot is as a share of
# that, and how many pixels wide its canvas is.
DECK_ROWS = [0, 167, 340, 510, 670, 823, 972]  # where the plates of deck.png meet
BUILDINGS = json.loads((HERE / "prompts.json").read_text(encoding="utf-8"))["buildings"]


def info(name: str) -> dict[str, int]:
    text = (ART / "buildings" / "info.gd").read_text(encoding="utf-8")
    return {k: int(v) for k, v in re.findall(r'"(\w+)": (\d+)', text.split(f"const {name} := {{")[1].split("}")[0])}


def blur(a: np.ndarray, r: float) -> np.ndarray:
    return np.asarray(Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), float) / 255


def cut(path: Path) -> Image.Image:
    """The picture without the veil a transparent background leaves, down to what it shows."""
    rgba = np.asarray(Image.open(path).convert("RGBA"), float)
    alpha = np.clip((rgba[..., 3] - 24) / 215, 0, 1)
    solid = Image.fromarray((alpha * 255).astype(np.uint8))
    box = solid.point(lambda v: 255 if v > 60 else 0).getbbox()
    return Image.fromarray(np.dstack([rgba[..., :3], alpha * 255]).astype(np.uint8)).crop(box)


def grade(rgb: np.ndarray, solid: np.ndarray, middle: float = 0.225) -> np.ndarray:
    """All of them at the same brightness, by the metal and not by the lights."""
    grey = rgb.mean(2)
    metal = np.median(grey[(solid > 0.9) & (grey < 0.55)])
    cool = grey[..., None] + (rgb - grey[..., None]) * 0.5
    tinted = np.clip((rgb.max(2) - rgb.min(2) - 0.14) / 0.14, 0, 1)[..., None]
    rgb = rgb * tinted + cool * np.array([0.95, 1.0, 1.06]) * (1 - tinted)  # the metal without its olive
    return np.clip(rgb ** (np.log(middle) / np.log(max(0.05, min(0.6, metal)))), 0, 1)


def building(name: str, picture: Path, out: Path, wide: dict[str, int], drop: dict[str, int]) -> None:
    kind = name.rsplit("_", 1)[0]
    b = BUILDINGS[kind]
    shape = cut(picture)
    px = b["px"] / wide[kind]  # pixels a unit
    w = round(b["units"] * px)
    h = round(shape.height * w / shape.width)
    shape = shape.resize((w, h), Image.LANCZOS)
    foot = wide[kind] / 2 - drop[kind]  # from the footprint's middle down to the canvas's edge
    below = round((foot - b["units"] / 2 * KY * b["depth"]) * px)
    full = Image.new("RGBA", (b["px"], h + below + round(10 * px)))
    at = ((b["px"] - w) // 2, full.height - below - h)
    full.paste(shape, at)
    a = np.asarray(full, float) / 255
    alpha = a[..., 3]
    rgb = grade(a[..., :3], alpha)
    low = np.clip((np.arange(full.height) - (full.height - below - h * 0.22)) / (h * 0.22), 0, 1)[:, None, None]
    rgb = rgb * (1 - 0.35 * low)  # darker toward the ground it stands on
    Image.fromarray((np.dstack([rgb, alpha]) * 255).astype(np.uint8)).save(out / f"{name}.webp", quality=88, method=6, alpha_quality=92)

    # Its lights: what shines in the picture, and a soft halo, to be added over it
    top, floor = rgb.max(2), rgb.min(2)
    shine = np.clip((top - 0.52) / 0.3, 0, 1) * np.clip((top - floor - 0.16) / 0.25, 0, 1) * alpha
    small = (full.width // 2, full.height // 2)
    lit = np.asarray(Image.fromarray((rgb * shine[..., None] * 255).astype(np.uint8)).resize(small, Image.LANCZOS), float) / 255
    glow = lit * 0.5 + np.dstack([blur(lit[..., i], 3) for i in range(3)]) * 0.8 + np.dstack([blur(lit[..., i], 12) for i in range(3)]) * 1.4
    Image.fromarray((glow.clip(0, 1) * 255).astype(np.uint8)).save(out / f"{name}_light.webp", quality=80, method=6)

    # Its shadow: dark where it meets the ground, and thrown to the lower right
    quarter = (full.width // 4, full.height // 4)
    mask = Image.fromarray((alpha * 255).astype(np.uint8)).resize(quarter, Image.LANCZOS)
    ground = (full.height - below - w / 2 * KY * b["depth"] * 0.9) / 4  # the row the middle of its foot is on
    thrown = mask.transform(quarter, Image.AFFINE, (1, -2.2, 2.2 * ground, 0, -6.25, 7.25 * ground), Image.BILINEAR)
    contact = mask.transform(quarter, Image.AFFINE, (1 / 1.06, 0, quarter[0] * 0.03, 0, 1, -3), Image.BILINEAR)
    m, t = np.asarray(contact, float) / 255, np.asarray(thrown, float) / 255
    rows = np.arange(quarter[1])[:, None]
    m = m * np.clip((rows - (ground - h / 4 * 0.12)) / (h / 4 * 0.12), 0, 1)
    x = np.linspace(-1, 1, quarter[0])[None, :]
    y = np.arange(quarter[1])[::-1][:, None]
    dark = np.maximum(blur(m, 3) * 0.85, blur(t, 4) * 0.5) * np.clip((1 - abs(x)) / 0.12, 0, 1) * np.clip(y / 8, 0, 1)  # never cut off
    Image.fromarray((np.dstack([np.zeros((*dark.shape, 3)), dark]) * 255).astype(np.uint8)).save(out / f"{name}_shadow.webp", quality=70, method=6)


def period(grey: np.ndarray, axis: int, low: int, high: int) -> int:
    """How far apart the pattern repeats itself."""
    a = grey - grey.mean()
    best, at = -9.0, low
    for d in range(low, high):
        x, y = (a[d:], a[:-d]) if axis == 0 else (a[:, d:], a[:, :-d])
        score = float((x * y).mean())
        if score > best:
            best, at = score, d
    return at


def repeats(image: Image.Image, across: bool, down: bool, seam: float = 0.12, pattern: bool = False) -> Image.Image:
    """Cross-fades the far edges over the near ones. pattern: cuts where the picture fits itself best first."""
    a = np.asarray(image.convert("RGB"), float)
    for axis, wanted in ((1, across), (0, down)):
        if not wanted:
            continue
        a = np.moveaxis(a, axis, 0)
        n = a.shape[0]
        fade = int(n * (0.05 if pattern else seam))
        keep = n - fade
        if pattern:
            keep = min(range(n // 2, n - fade), key=lambda d: float(((a[:fade] - a[d:d + fade]) ** 2).mean()))
        t = np.linspace(0, 1, fade).reshape(-1, 1, 1)
        t = t * t * (3 - 2 * t)
        head = a[:fade] * t + a[keep:keep + fade] * (1 - t)
        a = np.moveaxis(np.concatenate([head, a[fade:keep]]), 0, axis)
    return Image.fromarray(a.astype(np.uint8))


def even(image: Image.Image, rows: list[int]) -> Image.Image:
    """The rows of a pattern drawn a little in perspective, made equally tall."""
    a = np.asarray(image, float)
    tall = 160
    at = np.interp(np.arange(tall * (len(rows) - 1)), np.arange(len(rows)) * tall, rows)
    low = at.astype(int)
    part = (at - low)[:, None, None]
    return Image.fromarray((a[low] * (1 - part) + a[np.minimum(low + 1, len(a) - 1)] * part).astype(np.uint8))


def tone(image: Image.Image, middle: float, warmth: float = 0.0) -> Image.Image:
    a = np.asarray(image.convert("RGB"), float) / 255
    a = a ** (np.log(middle) / np.log(np.median(a.mean(2))))
    grey = a.mean(2, keepdims=True)
    lights = np.clip((a.max(2, keepdims=True) - a.min(2, keepdims=True) - 0.22) / 0.2, 0, 1)
    a = a * lights + (grey + (a - grey) * 0.45) * (1 - lights)  # the metal without its olive, its lights as they are
    a *= np.array([1 + warmth, 1.0, 1 - warmth])
    return Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8))


def ground(pictures: Path, out: Path) -> None:
    deck = Image.open(pictures / "deck.png").convert("RGB").resize((1024, 1024), Image.LANCZOS)
    deck = repeats(even(deck, DECK_ROWS), True, False, pattern=True)
    deck = repeats(deck, False, True, seam=1 / 6)  # five rows of plates, the sixth fades into the first
    tone(deck, 0.235, -0.06).save(out / "deck.webp", quality=90, method=6)
    cliff = Image.open(pictures / "cliff.png").convert("RGB")
    tone(repeats(cliff.resize((1160, round(1160 * cliff.height / cliff.width)), Image.LANCZOS), True, False), 0.23, -0.05).resize((1024, 512), Image.LANCZOS).save(out / "cliff.webp", quality=88, method=6)
    wall = cut(pictures / "wall.png")
    wall = wall.crop((0, 0, wall.width, wall.height)).convert("RGB")
    third = period(np.asarray(wall.convert("L"), float), 1, wall.width // 5, wall.width // 3)
    wall = wall.crop((third // 2, 0, third // 2 + third * 2, wall.height)).resize((1024, 192), Image.LANCZOS)
    tone(wall, 0.27, -0.05).save(out / "wall.webp", quality=90, method=6)
    bridge = Image.open(pictures / "bridge.png").convert("RGB")
    tone(repeats(bridge, False, True, 0.06).resize((512, 512), Image.LANCZOS), 0.27, -0.05).save(out / "bridge.webp", quality=88, method=6)
    tone(repeats(Image.open(pictures / "abyss.png"), True, True, 0.2), 0.055, -0.1).save(out / "abyss.webp", quality=80, method=6)
    parts = Image.open(pictures / "parts.png").convert("RGBA")
    half = parts.width // 2
    for name, box, wide in (("turret", (0, 0, half, half), 320), ("crystal", (0, half, half, parts.height), 256), ("post", (half, half, parts.width, parts.height), 96)):
        parts.crop(box).save("/tmp/part.png")
        prop(Path("/tmp/part.png"), out / f"{name}.webp", wide)
    prop(pictures / "gate.png", out / "gate.webp", 640)
    rift = np.asarray(Image.open(pictures / "rift.png").convert("RGB").resize((512, 512), Image.LANCZOS), float) / 255
    y, x = np.mgrid[-1:1:512j, -1:1:512j]
    rift *= np.clip((1.0 - np.hypot(x, y)) / 0.12, 0, 1)[..., None]
    Image.fromarray((np.clip(rift - 0.03, 0, 1) * 255).astype(np.uint8)).save(out / "rift.webp", quality=85, method=6)


def prop(picture: Path, to: Path, wide: int) -> None:
    shape = cut(picture)
    shape = shape.resize((wide, round(wide * shape.height / shape.width)), Image.LANCZOS)
    a = np.asarray(shape, float) / 255
    Image.fromarray((np.dstack([grade(a[..., :3], a[..., 3], 0.225), a[..., 3]]) * 255).astype(np.uint8)).save(to, quality=88, method=6)


def main(pictures: Path) -> None:
    wide, drop = info("WIDE"), info("DROP")
    (ART / "base").mkdir(exist_ok=True)
    ground(pictures, ART / "base")
    for path in sorted(pictures.glob("*_[0-9]*.png")):
        building(path.stem, path, ART / "buildings", wide, drop)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
