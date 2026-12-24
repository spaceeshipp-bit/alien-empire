#!/usr/bin/env python3
"""Lays the painted terraces and the buildings that stand on them out for the game (docs/ART.md, "The base").

  python3 tools/art/base/stand.py ground <folder>      p_back.png, p_mid.png and p_front.png painted over terraces.py's
                                                       frames, and its f_depth.png and f_owner.png
  python3 tools/art/base/stand.py buildings <folder>   c0.png.. of cut-out buildings, three by three, named in sheets.json

Needs pillow and numpy."""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from finish import ART, BUILDINGS, blur, grade, rimmed
from PIL import Image, ImageFilter

OUT = ART / "base"
PX = 1.25  # pixels to a unit of the base
WHOLE = (-130, -250, 2560, 4800)  # as in terraces.py
FRAMES = {"back": (-130, -250, 2560, 1920), "mid": (-130, 1330, 2560, 1920), "front": (-130, 2000, 2560, 2560)}
# violet light down in the gaps: where, how wide, how strong
GLOW = ((985, 1330, 150, 1.0), (1320, 1010, 140, 0.8), (1330, 1700, 140, 0.9), (955, 1760, 110, 0.7), (20, 1720, 130, 0.8), (2300, 1660, 110, 0.7), (610, 330, 90, 0.7), (1690, 250, 90, 0.7), (330, 2720, 120, 1.0), (1985, 2690, 120, 0.9),
        (760, 3600, 130, 0.9), (1560, 3580, 130, 0.9), (390, 4120, 170, 0.9), (1920, 4180, 170, 0.8), (40, 3450, 140, 0.5), (2280, 3550, 140, 0.5))
# How wide each building stands at its last look, in the base's units, and how much of that its ground is deep.
WIDE = {"command_nexus": (492, 0.30), "rift_gate": (480, 0.17), "alloy_extractor": (304, 0.31), "fusion_reactor": (306, 0.28), "barracks": (352, 0.24), "warehouse": (306, 0.29), "hospital": (352, 0.27), "vehicle_factory": (348, 0.30),
        "relay_hall": (306, 0.29), "research_lab": (322, 0.27), "watchtower": (286, 0.27), "airfield": (408, 0.32), "resonance_chamber": (344, 0.30)}


def ground(pictures: Path) -> None:
    """Three painted pictures and what terraces.py says of them (depth, owner) become one ground, in tiles."""
    left, top, wide, tall = WHOLE
    w, h = round(wide * PX), round(tall * PX)
    flat = lambda name: np.asarray(Image.open(pictures / name).convert("RGB").resize((w, h), Image.BICUBIC), np.float32) / 255
    y, x = np.mgrid[0:h, 0:w].astype(np.float32) / PX
    x, y = x + left, y + top
    owner = np.stack([ndi(c, 2.0) for c in np.moveaxis(flat("f_owner.png"), 2, 0)], 2)
    owner = np.clip((owner - 0.25) * 2, 0, 1)
    ramp = lambda a, b: np.clip((y - a) / (b - a), 0, 1)
    reach = {"back": 1 - ramp(1440, 1650), "mid": ramp(1340, 1420) * (1 - ramp(3160, 3240)), "front": ramp(2010, 2090)}
    open_ = {"back": 1 - ramp(1420, 1590), "mid": ramp(1420, 1590) * (1 - ramp(2640, 2900)), "front": ramp(2640, 2900)}
    rest = {"back": owner[..., 2] * 0, "front": owner[..., 2] * 0}  # where a painting ends, its neighbor shows the same cliff
    rest["mid"] = owner[..., 0] * (1 - reach["back"]) + owner[..., 2] * (1 - reach["front"])
    rest["back"] = owner[..., 1] * (1 - reach["mid"]) * (y < 1500)
    rest["front"] = owner[..., 1] * (1 - reach["mid"]) * (y > 3000)
    total, weight, seen = np.zeros((h, w, 3), np.float32), np.zeros((h, w), np.float32), None
    for i, name in ((1, "mid"), (0, "back"), (2, "front")):
        fl, ft, fw, ft2 = FRAMES[name]
        shown = Image.open(pictures / f"p_{name}.png").convert("RGB").resize((round(fw * PX), round(ft2 * PX)), Image.LANCZOS)
        full = np.zeros((h, w, 3), np.float32)
        oy = round((ft - top) * PX)
        part = np.asarray(shown, np.float32)[: h - oy] / 255
        full[oy:oy + part.shape[0]] = part
        if name == "mid":
            seen = full
        else:  # each was painted by itself: bring it to the light of the middle one, by the ground both show
            both = (y > (1380 if name == "back" else 2060)) & (y < (1640 if name == "back" else 3200)) & (owner.sum(2) > 0.5)
            full = np.clip(full * np.clip(seen[both].mean(0) / full[both].mean(0), 0.75, 1.33) * (0.9 if name == "back" else 1.0), 0, 1)
        mine = (owner[..., i] * reach[name] + rest[name] + (1 - owner.sum(2).clip(0, 1)) * open_[name] * reach[name]) + 1e-5
        total += full * mine[..., None]
        weight += mine
    a = total / np.maximum(weight, 1e-4)[..., None]
    keep = ndi(np.asarray(Image.open(pictures / "f_depth.png").convert("L").resize((w, h), Image.BICUBIC), np.float32) / 255, 4) ** 0.85
    luck = np.random.default_rng(5)
    mist = np.zeros((h, w), np.float32)
    for cells, share in ((3, 0.34), (6, 0.26), (13, 0.18), (28, 0.13), (60, 0.09)):  # banks of fog, wider than tall
        mist += share * np.asarray(Image.fromarray((luck.random((round(cells * 3.4), cells)) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255
    mist = np.clip((mist - 0.34) / 0.30, 0, 1) ** 1.2
    fire = np.zeros((h, w), np.float32)
    for cx, cy, r, strong in GLOW:  # light low in the gaps
        fire += strong * np.exp(-(((x - cx) / r) ** 2 + ((y - cy) / (r * 1.5)) ** 2))
    a = np.clip(a, 0, 1) ** 0.86  # what stands on it is lit as well
    grey = a.mean(2, keepdims=True)
    a = np.clip((grey + (a - grey) * 1.12) * np.array([0.93, 1.0, 1.07], np.float32), 0, 1)
    a = a + (a * a * (3 - 2 * a) - a) * 0.45  # wet: dark darker, shine brighter
    deep = 1 - keep
    hot = ndi(np.clip((np.minimum(a[..., 0], a[..., 2]) - a[..., 1] - 0.06) / 0.08, 0, 1), 6)[..., None] * deep[..., None]  # what glows down there glows through fog
    a = a * (1 - hot) + np.stack([ndi(c, 60) for c in np.moveaxis(a, 2, 0)], 2) * hot
    end = np.clip((y - 4290) / 230, 0, 1) * 0.85 + np.clip((-60 - y) / 190, 0, 1) * 0.6  # the way out and the far cliffs go under in it
    thick = np.clip(deep * (0.12 + 0.34 * mist), 0, 0.94)
    thick = 1 - (1 - thick) * (1 - np.clip(end, 0, 0.9))
    fog = np.array([0.036, 0.034, 0.060], np.float32) + mist[..., None] * np.array([0.082, 0.080, 0.125], np.float32)
    a = a * (1 - thick[..., None]) + fog * thick[..., None]
    a += (deep * fire * (0.35 + 0.65 * mist))[..., None] * np.array([0.13, 0.045, 0.24], np.float32)
    a += (luck.random((h, w, 1), np.float32) - 0.5) * 0.012  # or the dark would show bands
    whole = Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8))
    whole.save(pictures / "whole.png")
    tw, th = w // 2, h // 4
    for i in range(8):  # each reaches a little under the next, so that no seam shows
        cx, cy = i % 2 * tw, i // 2 * th
        whole.crop((cx, cy, min(w, cx + tw + 8), min(h, cy + th + 8))).save(OUT / f"ground_{i}.webp", quality=88, method=6)
    whole.resize((w // 2, h // 2), Image.LANCZOS).save(OUT / "ground_low.webp", quality=88, method=6)
    Image.fromarray((ndi(deep, 12) * 255).clip(0, 255).astype(np.uint8)).resize((160, 300), Image.LANCZOS).save(OUT / "deep.png")


def ndi(a: np.ndarray, r: float) -> np.ndarray:
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r)), np.float32) / 255


def moved(a: np.ndarray, how: tuple) -> np.ndarray:
    im = Image.fromarray((a * 255).astype(np.uint8))
    return np.asarray(im.transform(im.size, Image.AFFINE, how, Image.BILINEAR), float) / 255


def body_of(cell: Image.Image) -> tuple[Image.Image, tuple]:
    """The building, and the box its body fills without the cables that trail off it."""
    rgba = np.asarray(cell.convert("RGBA"), float)
    rgba[..., 3] = np.clip((rgba[..., 3] - 24) / 215, 0, 1) * 255
    out = Image.fromarray(rgba.astype(np.uint8))
    out = out.crop(out.getchannel("A").point(lambda v: 255 if v > 90 else 0).getbbox())
    solid = np.asarray(out)[..., 3] > 90
    across, down = np.flatnonzero(solid.sum(0) > solid.shape[0] * 0.075), np.flatnonzero(solid.sum(1) > solid.shape[1] * 0.10)
    return out, (across[0], down[0], across[-1] + 1, down[-1] + 1)


def building(cell: Image.Image, type_: str, look: str, share: float) -> str:
    body, box = body_of(cell)
    wide, deep = WIDE[type_][0] * share, WIDE[type_][1]
    k = wide * PX / (box[2] - box[0])
    body = body.resize((round(body.width * k), round(body.height * k)), Image.LANCZOS)
    middle, bottom = (box[0] + box[2]) / 2 * k, box[3] * k
    side, low = round(wide * PX * 0.30), round(wide * PX * 0.12)
    reach = round(max(middle, body.width - middle, wide * PX / 2 + side))
    low = max(low, 0)
    full = Image.new("RGBA", (math.ceil(reach * 2 / 4) * 4, math.ceil((body.height + low + 8) / 4) * 4))
    full.paste(body, (round(full.width / 2 - middle), 8))
    a = np.asarray(full, float) / 255
    alpha = a[..., 3]
    foot = 8 + bottom - deep * wide * PX  # the row of its ground's middle
    h, w = alpha.shape
    y, x = np.mgrid[0:h, 0:w]
    spread = np.hypot((x - w / 2) / (wide * PX * 0.54), (y - foot) / (wide * PX * 0.54 * 0.62))
    under = np.clip((1.12 - spread) / 0.42, 0, 1) ** 1.4 * 0.62  # deep below it
    near = blur(moved(alpha, (1, 0, -5 * PX, 0, 1, -5 * PX)), 3.2 * PX) * np.clip((y - foot + wide * PX * 0.12) / (wide * PX * 0.1), 0, 1) * 0.85  # at every foot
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
    Image.fromarray((np.dstack([rgb, out]).clip(0, 1) * 255).astype(np.uint8)).save(ART / "buildings" / f"{type_}_{look}.webp", quality=90, method=6, alpha_quality=92)
    shine = blur(np.clip((rgb.max(2) - 0.6) / 0.3, 0, 1) * np.clip((rgb.max(2) - rgb.min(2) - 0.2) / 0.3, 0, 1) * alpha, 11 * PX)
    gy, gx = np.unravel_index(int(shine.argmax()), shine.shape)
    return f'\t"{type_}_{look}": [Vector2({w / 2:.0f}, {foot:.0f}), Vector2({(gx - w / 2) / PX:.0f}, {(gy - foot) / PX:.0f}), {(foot - 8) / PX:.0f}, {wide:.0f}],'


def buildings(pictures: Path) -> None:
    cells = {}
    for i, names in enumerate(json.loads((pictures / "sheets.json").read_text())):
        whole = Image.open(pictures / f"c{i}.png")
        n = whole.width // 3
        for k, name in enumerate(names):
            cells[name] = whole.crop((k % 3 * n, k // 3 * n, k % 3 * n + n, k // 3 * n + n))
    rows = []
    for name in sorted(cells):
        type_, look = name.rsplit("_", 1)
        own = shares(pictures, name, cells) / shares(pictures, type_ + "_15", cells)
        share = max(0.66, min(1.0, own)) ** 0.7
        tall = {n: (lambda b: (b[3] - b[1]) / (b[2] - b[0]))(body_of(cells[n])[1]) for n in (name, type_ + "_15")}
        rows.append(building(cells[name], type_, look, min(share, 0.92 * tall[type_ + "_15"] / tall[name]) if look == "1" else share))  # the first stage is never the tallest
    (OUT / "feet.gd").write_text("extends RefCounted\n## Made by tools/art/base/stand.py. For each painted building: the middle of its ground on its picture in pixels,\n"
                                 "## and in the base's units from there: where it glows the most, how high it reaches, how wide it is.\n\n"
                                 f"const PX := {PX}  # pixels to a unit of the base\nconst AT := {{\n" + "\n".join(rows) + "\n}\n", encoding="utf-8")


def shares(pictures: Path, name: str, cells: dict) -> float:
    """How wide its body is against the round ground it was first painted on, which was the same for all its looks."""
    _, box = body_of(cells[name])
    disc = Image.open(pictures / "set" / f"{name}.png").getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox()
    k = min(920 / (disc[2] - disc[0]), 920 / (disc[3] - disc[1])) * cells[name].width / 1024
    return (box[2] - box[0]) / ((disc[2] - disc[0]) * k)


if __name__ == "__main__":
    {"ground": ground, "buildings": buildings}[sys.argv[1]](Path(sys.argv[2]))
