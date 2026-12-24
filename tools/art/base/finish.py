#!/usr/bin/env python3
"""Turns the painted pictures of what stands and moves in the base (prompts.json) into the game's sheet,
and holds what stand.py shares with it: the light and the grading all of them get (docs/ART.md, "The base").

  python3 tools/art/base/finish.py <folder with the pictures, named as in prompts.json>

Needs pillow and numpy."""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
ART = HERE.parents[2] / "client" / "art"
# How wide each building's foundation is, in the units of buildings/info.gd, the color it is known by,
# and what glows in it.
BUILDINGS = json.loads((HERE / "prompts.json").read_text(encoding="utf-8"))["buildings"]


def blur(a: np.ndarray, r: float) -> np.ndarray:
    return np.asarray(Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), float) / 255


def grade(rgb: np.ndarray, solid: np.ndarray, middle: float = 0.225) -> np.ndarray:
    """All of them at the same brightness, by the metal and not by the lights."""
    grey = rgb.mean(2)
    metal = np.median(grey[(solid > 0.9) & (grey < 0.55)])
    cool = grey[..., None] + (rgb - grey[..., None]) * 0.5
    tinted = np.clip((rgb.max(2) - rgb.min(2) - 0.14) / 0.14, 0, 1)[..., None]
    rgb = rgb * tinted + cool * np.array([0.95, 1.0, 1.06]) * (1 - tinted)  # the metal without its olive
    return np.clip(rgb ** (np.log(middle) / np.log(max(0.05, min(0.6, metal)))), 0, 1)


def shifted(a: np.ndarray, right: int, down: int) -> np.ndarray:
    out = np.zeros_like(a)
    h, w = a.shape
    out[max(0, down):min(h, h + down), max(0, right):min(w, w + right)] = a[max(0, -down):min(h, h - down), max(0, -right):min(w, w - right)]
    return out


def rimmed(rgb: np.ndarray, alpha: np.ndarray, accent: np.ndarray, thick: int, weight: np.ndarray | float = 1.0) -> np.ndarray:
    """Light along the edges toward the sun, and the building's own color along the others."""
    sun = blur(np.clip(alpha - shifted(alpha, thick, thick + 1), 0, 1), thick * 0.45)
    own = blur(np.clip(alpha - shifted(alpha, -thick, -thick // 2), 0, 1), thick * 0.45)
    return np.clip(rgb + (sun * weight)[..., None] * np.array([0.42, 0.54, 0.66]) + (own * weight)[..., None] * accent * 0.45, 0, 1)


def rift(pictures: Path, out: Path) -> None:
    a = np.asarray(Image.open(pictures / "rift.png").convert("RGB").resize((512, 512), Image.LANCZOS), float) / 255
    y, x = np.mgrid[-1:1:512j, -1:1:512j]
    a *= np.clip((1.0 - np.hypot(x, y)) / 0.12, 0, 1)[..., None]
    Image.fromarray((np.clip(a - 0.03, 0, 1) * 255).astype(np.uint8)).save(out / "rift.webp", quality=85, method=6)


def prop(picture: Image.Image, wide: int, middle: float = 0.3, thick: int = 1, rim: float = 1.0) -> Image.Image:
    rgba = np.asarray(picture.convert("RGBA"), float)
    alpha = np.clip((rgba[..., 3] - 24) / 215, 0, 1)
    solid = Image.fromarray((alpha * 255).astype(np.uint8)).point(lambda v: 255 if v > 60 else 0)
    shape = Image.fromarray(np.dstack([rgba[..., :3], alpha * 255]).astype(np.uint8)).crop(solid.getbbox())
    shape = shape.resize((wide, round(wide * shape.height / shape.width)), Image.LANCZOS)
    a = np.asarray(shape, float) / 255
    rgb = rimmed(grade(a[..., :3], a[..., 3], middle), a[..., 3], np.array([0.3, 0.7, 0.8]), thick, rim if thick > 1 else 0.3)
    return Image.fromarray((np.dstack([rgb, a[..., 3]]) * 255).astype(np.uint8))


# What stands or moves on the ground, all on one sheet: from which picture (columns, rows), which cell, how many pixels wide,
# and how far beyond its cell it reaches left and right.
TURRET_PX = 236  # how wide a cell of the turrets' sheet gets
KIT = {
    "barge": ("craft", 3, 1, 2, 180, -0.06, 0), "craft": ("craft", 3, 1, 0, 176), "craft_away": ("craft", 3, 1, 1, 176, 0, -0.06),
    "trooper": ("life", 4, 2, 0, 48), "trooper_away": ("life", 4, 2, 1, 48), "walker": ("life", 4, 2, 2, 150), "walker_away": ("life", 4, 2, 3, 150), "drone": ("life", 4, 2, 7, 70),
}


TURRETS = ["pulse_turret", "flak_battery", "railgun", "ion_disruptor", "plasma_torch", "sensor_beacon"]


def turrets(pictures: Path) -> dict:
    """The six kinds of tower, painted on white: the white around them goes, and what glows into it stays as light."""
    sheet = Image.open(pictures / "turrets.png").convert("RGB")
    w, h = sheet.width // 3, sheet.height // 2
    out = {}
    for i, name in enumerate(TURRETS):
        cell = sheet.crop((i % 3 * w, i // 3 * h, (i % 3 + 1) * w, (i // 3 + 1) * h))
        cell = cell.resize((w // 2, h // 2), Image.LANCZOS)
        a = np.asarray(cell, float) / 255
        dark = a.min(2)
        grounds = Image.fromarray(np.where((dark > 0.62) & (a[..., 2] >= a[..., 0] - 0.05), 255, 0).astype(np.uint8)).copy()
        ImageDraw.floodfill(grounds, (2, 2), 128)
        for y, x in np.argwhere((np.asarray(grounds) == 255) & (dark > 0.965))[::40]:  # white seen through it
            if name not in ("ion_disruptor", "railgun", "pulse_turret") and grounds.getpixel((int(x), int(y))) == 255:
                ImageDraw.floodfill(grounds, (int(x), int(y)), 128)
        outside = np.asarray(grounds.filter(ImageFilter.MaxFilter(3))) == 128
        outside |= np.asarray(grounds) == 128
        edge = blur(outside.astype(float), 0.8)
        alpha = np.where(outside, np.clip((1 - dark - 0.03) * 1.1, 0, 1), 1 - edge * 0.5)
        clear = np.where(outside[..., None], np.clip((a - (1 - alpha[..., None])) / np.maximum(alpha[..., None], 0.02), 0, 1), a)
        whole = Image.fromarray((np.dstack([clear, alpha]) * 255).astype(np.uint8))
        box = Image.fromarray((alpha * 255).astype(np.uint8)).point(lambda v: 255 if v > 40 else 0).getbbox()
        whole = whole.crop(box)
        k = TURRET_PX / (w / 2)
        shape = np.asarray(whole.resize((round(whole.width * k), round(whole.height * k)), Image.LANCZOS), float) / 255
        rgb = rimmed(grade(shape[..., :3], shape[..., 3], 0.27), shape[..., 3], np.array([0.3, 0.7, 0.8]), 1, 0.7)
        out[name] = Image.fromarray((np.dstack([rgb, shape[..., 3]]) * 255).astype(np.uint8))
    return out


def kit(pictures: Path, out: Path) -> None:
    shapes = turrets(pictures)
    for name, (sheet, columns, rows, cell, wide, *more) in KIT.items():
        whole = Image.open(pictures / f"{sheet}.png").convert("RGBA")
        w, h = whole.width / columns, whole.height / rows
        x, y = cell % columns, cell // columns
        shapes[name] = prop(whole.crop((round((x + (more or [0, 0])[0]) * w), round(y * h), round((x + 1 + (more or [0, 0])[1]) * w), round((y + 1) * h))), wide, *((0.44, 2, 1.7) if sheet == "life" else (0.27, 1)))
    r = np.hypot(*np.mgrid[-1:1:96j, -1:1:96j])
    shapes["shade"] = Image.fromarray((np.dstack([np.zeros((96, 96, 3)), np.clip((1 - r) / 0.5, 0, 1) ** 1.5]) * 255).astype(np.uint8))
    shapes["light"] = Image.fromarray((np.dstack([np.ones((96, 96, 3)), np.clip(1 - r, 0, 1) ** 1.6]) * 255).astype(np.uint8))
    sheet = Image.new("RGBA", (1024, 512))
    x = y = row = 0
    cells = {}
    for name, shape in sorted(shapes.items(), key=lambda kv: -kv[1].height):
        if x + shape.width > sheet.width:
            x, y, row = 0, y + row + 8, 0
        sheet.paste(shape, (x, y))
        cells[name] = (x, y, shape.width, shape.height)
        x, row = x + shape.width + 8, max(row, shape.height)
    print("the kit fills", y + row, "rows of", sheet.height)
    assert y + row <= sheet.height
    sheet.save(out / "kit.webp", quality=90, method=6)
    lines = "".join(f'\t"{n}": Rect2({x}, {y}, {w}, {h}),\n' for n, (x, y, w, h) in sorted(cells.items()))
    (out / "kit.gd").write_text(f"""extends RefCounted
## Generated by tools/art/base/finish.py. Don't edit.

## Where each thing is on kit.webp.
const CELLS := {{
{lines}}}
""", encoding="utf-8")


if __name__ == "__main__":
    rift(Path(sys.argv[1]), ART / "base")
    kit(Path(sys.argv[1]), ART / "base")
