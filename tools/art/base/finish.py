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
FLAT = 0.6  # how tall a circle on the ground is against its width, in every picture
# How wide each building's foundation is, in the units of buildings/info.gd, the color it is known by,
# and what glows in it.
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


def building(name: str, picture: Path, out: Path, wide: dict[str, int], drop: dict[str, int]) -> list[float]:
    """Returns where it glows the most, in units from the middle of its foot."""
    kind = name.rsplit("_", 1)[0]
    b = BUILDINGS[kind]
    accent = np.array(b["color"])
    shape = cut(picture)
    big = b.get("px", 1.85) * wide[kind]
    px = big / wide[kind]
    w = round(b["units"] * px)
    h = round(shape.height * w / shape.width)
    shape = shape.resize((w, h), Image.LANCZOS)
    below = round((wide[kind] / 2 - drop[kind] - b["units"] / 2 * FLAT) * px)  # from its foundation down to the canvas's edge
    full = Image.new("RGBA", (round(big / 4) * 4, h + max(0, below) + round(8 * px)))
    foot = full.height - below - b["units"] / 2 * FLAT * px  # the row its foot's middle is on
    full.paste(shape, ((full.width - w) // 2, full.height - below - h))
    a = np.asarray(full, float) / 255
    alpha = a[..., 3]
    rgb = grade(a[..., :3], alpha, 0.29)
    rows = np.arange(full.height)[:, None]
    standing = np.clip((foot - b["units"] / 2 * FLAT * px * 0.98 - rows) / (8 * px), 0, 1)  # above its foundation
    rgb = rimmed(rgb, alpha, accent, max(2, round(1.7 * px)), standing * 0.8 + 0.12)
    Image.fromarray((np.dstack([rgb, alpha]) * 255).astype(np.uint8)).save(out / f"{name}.webp", quality=88, method=6, alpha_quality=92)
    top, floor = rgb.max(2), rgb.min(2)
    shine = blur(np.clip((top - 0.6) / 0.3, 0, 1) * np.clip((top - floor - 0.2) / 0.3, 0, 1) * alpha, 11 * px)
    y, x = np.unravel_index(int(shine.argmax()), shine.shape)
    return [round((x - full.width / 2) / px), round((y - foot) / px)]


def period(grey: np.ndarray, axis: int, low: int, high: int) -> int:
    """How far apart the pattern repeats itself."""
    a = grey - grey.mean()
    return max(range(low, high), key=lambda d: float((a[d:] * a[:-d]).mean() if axis == 0 else (a[:, d:] * a[:, :-d]).mean()))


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


def tone(image: Image.Image, middle: float, warmth: float = 0.0) -> Image.Image:
    a = np.asarray(image.convert("RGB"), float) / 255
    a = a ** (np.log(middle) / np.log(np.median(a.mean(2))))
    grey = a.mean(2, keepdims=True)
    lights = np.clip((a.max(2, keepdims=True) - a.min(2, keepdims=True) - 0.22) / 0.2, 0, 1)
    a = a * lights + (grey + (a - grey) * 0.45) * (1 - lights)  # the metal without its olive, its lights as they are
    a *= np.array([1 + warmth, 1.0, 1 - warmth])
    return Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8))


def ground(pictures: Path, out: Path) -> None:
    deck = Image.open(pictures / "deck.png").convert("RGB")
    deck = repeats(repeats(deck, True, False, pattern=True), False, True, pattern=True)
    print("the deck repeats every", deck.size)
    tone(deck.resize((1024, 720), Image.LANCZOS), 0.34, -0.05).save(out / "deck.webp", quality=88, method=6)
    cliff = Image.open(pictures / "cliff.png").convert("RGB")
    tone(repeats(cliff.resize((1160, round(1160 * cliff.height / cliff.width)), Image.LANCZOS), True, False), 0.26, -0.05).resize((1024, 512), Image.LANCZOS).save(out / "cliff.webp", quality=88, method=6)
    wall = Image.open(pictures / "wall.png").convert("RGB").crop((0, 236, 3061, 1163))  # its rail's top to its foot
    two = 2 * period(np.asarray(wall.convert("L"), float), 1, 600, 900)
    tone(wall.crop((380, 0, 380 + two, wall.height)).resize((512, 320), Image.LANCZOS), 0.34, -0.05).save(out / "wall.webp", quality=90, method=6)
    tone(repeats(Image.open(pictures / "abyss.png"), True, True, 0.2), 0.13, -0.06).save(out / "abyss.webp", quality=82, method=6)
    rift = np.asarray(Image.open(pictures / "rift.png").convert("RGB").resize((512, 512), Image.LANCZOS), float) / 255
    y, x = np.mgrid[-1:1:512j, -1:1:512j]
    rift *= np.clip((1.0 - np.hypot(x, y)) / 0.12, 0, 1)[..., None]
    Image.fromarray((np.clip(rift - 0.03, 0, 1) * 255).astype(np.uint8)).save(out / "rift.webp", quality=85, method=6)
    for name, wide in (("bridge_far", 448), ("bridge_side", 1024)):  # painted_ground.gd cuts them into ends and middle
        shape = prop(Image.open(pictures / f"{name}.png").convert("RGBA"), wide, 0.36)
        print(name, shape.size)
        shape.save(out / f"{name}.webp", quality=88, method=6)
    kit(pictures, out)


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
    "trooper": ("life", 4, 2, 0, 30), "trooper_away": ("life", 4, 2, 1, 30), "walker": ("life", 4, 2, 2, 130), "walker_away": ("life", 4, 2, 3, 130),
    "drone": ("life", 4, 2, 7, 70), "cells": ("props", 4, 2, 0, 100), "hatch": ("props", 4, 2, 1, 130), "conduit": ("props", 4, 2, 2, 110), "broken": ("props", 4, 2, 3, 150),
    "barrier": ("props", 4, 2, 4, 130), "mast": ("props", 4, 2, 5, 64), "tanks": ("props", 4, 2, 6, 120), "beacon": ("props", 4, 2, 7, 60),
}


def kit(pictures: Path, out: Path) -> None:
    shapes = {}
    for name, (sheet, columns, rows, cell, wide, *more) in KIT.items():
        whole = Image.open(pictures / f"{sheet}.png").convert("RGBA")
        w, h = whole.width / columns, whole.height / rows
        x, y = cell % columns, cell // columns
        shapes[name] = prop(whole.crop((round((x + (more or [0, 0])[0]) * w), round(y * h), round((x + 1 + (more or [0, 0])[1]) * w), round((y + 1) * h))), wide, 0.27 if wide > 40 else 0.3, 2 if wide > 180 else 1)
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


def main(pictures: Path) -> None:
    wide, drop = info("WIDE"), info("DROP")
    (ART / "base").mkdir(exist_ok=True)
    ground(pictures, ART / "base")
    glows = {}
    for path in sorted(pictures.glob("*_[0-9]*.png")):
        glows[path.stem] = building(path.stem, path, ART / "buildings", wide, drop)
    lines = "".join(f'\t"{n}": Vector2({x}, {y}),\n' for n, (x, y) in glows.items())
    (ART / "base" / "glows.gd").write_text(f"""extends RefCounted
## Generated by tools/art/base/finish.py. Don't edit.

## Where each painted building glows the most, from the middle of its foot, in the units of buildings/info.gd.
const AT := {{
{lines}}}
""", encoding="utf-8")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
