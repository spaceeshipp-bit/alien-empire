#!/usr/bin/env python3
"""Lays the painted terraces and the buildings that stand on them out for the game (docs/ART.md, "The base").

  python3 tools/art/base/stand.py <painted terraces> <their depth from terraces.py> <sheet of cut-out buildings> <type_look,...>

Needs pillow and numpy."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from finish import ART, BUILDINGS, blur, grade, rimmed
from PIL import Image

OUT = ART / "base" / "built"
PX = 1.25  # pixels to a unit of the base, for buildings
# How wide each building stands, in the base's units, and how much of that its ground is deep.
WIDE = {"command_nexus": (492, 0.30), "barracks": (352, 0.24), "warehouse": (306, 0.29), "hospital": (352, 0.27), "vehicle_factory": (348, 0.30), "relay_hall": (322, 0.29), "research_lab": (356, 0.27), "watchtower": (270, 0.28)}


def ground(picture: str, deep: str) -> None:
    a = np.asarray(Image.open(picture).convert("RGB"), float) / 255
    h, w = a.shape[:2]
    keep = np.asarray(Image.open(deep).convert("L").resize((w, h), Image.BICUBIC), float) / 255
    keep = blur(keep, 5) ** 0.8
    luck = np.random.default_rng(5)
    mist = np.zeros((h, w))
    for cells, share in ((3, 0.36), (6, 0.26), (13, 0.18), (28, 0.12), (60, 0.08)):  # banks of fog, wider than tall
        mist += share * np.asarray(Image.fromarray((luck.random((round(cells * 2.6), cells)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), float) / 255
    mist = np.clip((mist - 0.36) / 0.30, 0, 1) ** 1.3
    y, x = np.mgrid[0:h, 0:w]
    x, y = x / w, y / h
    fire = np.zeros((h, w))
    for cx, cy, r in ((0.17, 0.30, 0.14), (0.84, 0.33, 0.13), (0.17, 0.12, 0.10), (0.80, 0.10, 0.11), (0.02, 0.62, 0.10), (0.985, 0.60, 0.09), (0.30, 0.985, 0.15), (0.76, 0.97, 0.13)):  # light far down, in places
        fire += np.exp(-(((x - cx) / r) ** 2 + ((y - cy) / r) ** 2 * 1.2))
    fog = np.array([0.020, 0.018, 0.036]) + mist[..., None] * np.array([0.050, 0.044, 0.085]) + (fire * (0.10 + 0.90 * mist))[..., None] * np.array([0.17, 0.055, 0.32])
    violet = np.clip((a[..., 2] - a[..., 1] - 0.10) / 0.1, 0, 1) * (keep < 0.6)  # the model's straight fissures
    keep = keep * (1 - blur(violet, 14).clip(0, 0.3) / 0.3)
    a = np.clip(a * 1.0, 0, 1) ** 0.86  # what stands on it is lit as well
    grey = a.mean(2, keepdims=True)
    a = np.clip((grey + (a - grey) * 1.12) * np.array([0.93, 1.0, 1.07]), 0, 1)
    a = a + (a * a * (3 - 2 * a) - a) * 0.45  # wet: dark darker, shine brighter
    a = a * keep[..., None] + fog * (1 - keep[..., None])
    edge = np.clip(np.minimum(np.minimum(x, 1 - x) / 0.13, np.minimum(y, 1 - y) / 0.10), 0, 1)
    edge = (edge * edge * (3 - 2 * edge))[..., None]
    edge = edge + (1 - edge) * (keep[..., None] * np.clip(np.minimum(y, 1 - y) / 0.05, 0, 1)[..., None])  # the rock itself stays to the sides
    a = a * edge + np.array([0.032, 0.030, 0.058]) * (1 - edge)  # built_ground.gd's VOID
    Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8)).save(OUT / "town.webp", quality=90, method=6)


def moved(a: np.ndarray, how: tuple) -> np.ndarray:
    im = Image.fromarray((a * 255).astype(np.uint8))
    return np.asarray(im.transform(im.size, Image.AFFINE, how, Image.BILINEAR), float) / 255


def building(cell: Image.Image, type_: str, look: str) -> str:
    rgba = np.asarray(cell.convert("RGBA"), float)
    rgba[..., 3] = np.clip((rgba[..., 3] - 24) / 215, 0, 1) * 255
    body = Image.fromarray(rgba.astype(np.uint8))
    body = body.crop(body.getchannel("A").point(lambda v: 255 if v > 90 else 0).getbbox())
    wide, deep = WIDE[type_]
    k = wide * PX / body.width
    body = body.resize((round(body.width * k), round(body.height * k)), Image.LANCZOS)
    side, low = round(wide * PX * 0.30), round(wide * PX * 0.12)
    full = Image.new("RGBA", (body.width + side * 2, body.height + low + 8))
    full.paste(body, (side, 8))
    a = np.asarray(full, float) / 255
    alpha = a[..., 3]
    foot = 8 + body.height - deep * wide * PX  # the row of its ground's middle
    h, w = alpha.shape
    y, x = np.mgrid[0:h, 0:w]
    spread = np.hypot((x - w / 2) / (body.width * 0.54), (y - foot) / (body.width * 0.54 * 0.62))
    under = np.clip((1.12 - spread) / 0.42, 0, 1) ** 1.4 * 0.62  # deep below it
    near = blur(moved(alpha, (1, 0, -5 * PX, 0, 1, -5 * PX)), 3.2 * PX) * np.clip((y - foot + body.width * 0.12) / (body.width * 0.1), 0, 1) * 0.85  # at every foot
    # its shadow over the ground, away from the light: a point h above the ground falls h * 0.5 to the right
    fall, flat = 0.55, 0.30
    cast = moved(alpha, (1, fall / flat, -fall / flat * foot, 0, 1 / flat, foot - foot / flat))
    cast = blur(moved(cast, (1, 0, 0, 0, -1, 2 * foot)), 4 * PX) * np.clip((y - foot + 2) / 12, 0, 1) * 0.0 + blur(cast, 5 * PX) * 0.45
    shade = 1 - (1 - under) * (1 - near.clip(0, 1)) * (1 - cast.clip(0, 1))
    for edge in (x, w - 1 - x, h - 1 - y):
        shade *= np.clip(edge / (10 * PX), 0, 1)
    accent = np.array(BUILDINGS[type_]["color"], float)
    accent = accent / (255 if accent.max() > 1 else 1)
    metal = grade(a[..., :3], alpha, 0.25)
    colored = np.clip((metal.max(2) - metal.min(2) - 0.12) / 0.14, 0, 1)[..., None]
    metal *= np.array([0.90, 1.0, 1.13]) * (1 - colored) + colored  # as cool as the ground
    metal = metal + (metal * metal * (3 - 2 * metal) - metal) * 0.35
    rgb = rimmed(metal, alpha, accent, max(2, round(1.3 * PX)), np.full(alpha.shape, 0.55))
    out = alpha + shade * (1 - alpha)
    rgb = rgb * (alpha / np.maximum(out, 1e-4))[..., None]
    Image.fromarray((np.dstack([rgb, out]).clip(0, 1) * 255).astype(np.uint8)).save(OUT / f"{type_}_{look}.webp", quality=90, method=6, alpha_quality=92)
    return f'\t"{type_}_{look}": Vector2({w / 2:.0f}, {foot:.0f}),'


def main() -> None:
    picture, deep, sheet, names = sys.argv[1:5]
    OUT.mkdir(exist_ok=True)
    ground(picture, deep)
    whole = Image.open(sheet)
    n = whole.width // 3
    rows = [building(whole.crop((i % 3 * n, i // 3 * n, i % 3 * n + n, i // 3 * n + n)), *name.rsplit("_", 1)) for i, name in enumerate(names.split(","))]
    (OUT / "feet.gd").write_text("extends RefCounted\n## Made by tools/art/base/stand.py: where the middle of each building's ground is on its picture, in pixels.\n\n"
                                 f"const PX := {PX}  # pixels to a unit of the base\nconst AT := {{\n" + "\n".join(rows) + "\n}\n", encoding="utf-8")


if __name__ == "__main__":
    main()
