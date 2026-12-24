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
from PIL import Image, ImageFilter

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


def prop(picture: Image.Image, wide: int, middle: float = 0.3, thick: int = 1) -> Image.Image:
    rgba = np.asarray(picture.convert("RGBA"), float)
    alpha = np.clip((rgba[..., 3] - 24) / 215, 0, 1)
    solid = Image.fromarray((alpha * 255).astype(np.uint8)).point(lambda v: 255 if v > 60 else 0)
    shape = Image.fromarray(np.dstack([rgba[..., :3], alpha * 255]).astype(np.uint8)).crop(solid.getbbox())
    shape = shape.resize((wide, round(wide * shape.height / shape.width)), Image.LANCZOS)
    a = np.asarray(shape, float) / 255
    rgb = rimmed(grade(a[..., :3], a[..., 3], middle), a[..., 3], np.array([0.3, 0.7, 0.8]), thick, 1.0 if thick > 1 else 0.3)
    return Image.fromarray((np.dstack([rgb, a[..., 3]]) * 255).astype(np.uint8))


# What stands or moves on the ground, all on one sheet: from which picture (columns, rows), which cell, how many pixels wide,
# and how far beyond its cell it reaches left and right.
KIT = {
    "gate": ("gate", 1, 1, 0, 560), "barge": ("craft", 3, 1, 2, 250, -0.06, 0), "craft": ("craft", 3, 1, 0, 210), "craft_away": ("craft", 3, 1, 1, 210, 0, -0.06),
    "turret": ("parts", 2, 2, 0, 200), "crystal": ("parts", 2, 2, 2, 190), "post": ("parts", 2, 2, 3, 84),
    "trooper": ("life", 4, 2, 0, 48), "trooper_away": ("life", 4, 2, 1, 48), "walker": ("life", 4, 2, 2, 150), "walker_away": ("life", 4, 2, 3, 150),
    "drone": ("life", 4, 2, 7, 70), "cells": ("props", 4, 2, 0, 100), "hatch": ("props", 4, 2, 1, 130), "conduit": ("props", 4, 2, 2, 110), "broken": ("props", 4, 2, 3, 150),
    "barrier": ("props", 4, 2, 4, 130), "mast": ("props", 4, 2, 5, 64), "tanks": ("props", 4, 2, 6, 120), "beacon": ("props", 4, 2, 7, 60),
}


def kit(pictures: Path, out: Path) -> None:
    shapes = {}
    for name, (sheet, columns, rows, cell, wide, *more) in KIT.items():
        whole = Image.open(pictures / f"{sheet}.png").convert("RGBA")
        w, h = whole.width / columns, whole.height / rows
        x, y = cell % columns, cell // columns
        shapes[name] = prop(whole.crop((round((x + (more or [0, 0])[0]) * w), round(y * h), round((x + 1 + (more or [0, 0])[1]) * w), round((y + 1) * h))), wide, *((0.40, 2) if sheet == "life" else (0.27, 2 if wide > 180 else 1)))
    r = np.hypot(*np.mgrid[-1:1:96j, -1:1:96j])
    shapes["shade"] = Image.fromarray((np.dstack([np.zeros((96, 96, 3)), np.clip((1 - r) / 0.5, 0, 1) ** 1.5]) * 255).astype(np.uint8))
    shapes["light"] = Image.fromarray((np.dstack([np.ones((96, 96, 3)), np.clip(1 - r, 0, 1) ** 1.6]) * 255).astype(np.uint8))
    sheet = Image.new("RGBA", (1024, 1024))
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
